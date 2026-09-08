import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/store/database.dart';
import 'package:voortgang/store/database_encryption.dart';
import 'package:voortgang/store/database_file.dart';

/// The on-disk half of the store, which every earlier test avoided.
///
/// `AppDatabase.memory()` proves the schema is valid sqlite; it cannot prove
/// the thing this phase is actually for, which is that a snapshot written by
/// one process is still there for the next one. That is a claim only a real
/// file can settle, and the failure it guards against — a database that opens
/// but writes nowhere — looks exactly like success in an in-memory test.
///
/// `appDatabaseFile()` itself is deliberately not exercised: it needs the
/// `path_provider` platform channel, which no host test can answer honestly.
/// Everything below it is.
void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('studygo_db_test');
  });

  tearDown(() async {
    if (directory.existsSync()) await directory.delete(recursive: true);
  });

  test('the file is named inside the directory it is given', () {
    final file = databaseFileIn(directory);

    expect(file.path, endsWith(appDatabaseFileName));
    expect(File(file.path).parent.path, directory.path);
  });

  test('a directory that does not exist yet is created by opening', () async {
    // The real support directory usually exists, but on a first launch after
    // install it may not — and drift creating it is a behaviour of drift's
    // that this app relies on rather than implements.
    final nested = Directory.fromUri(directory.uri.resolve('not/created/yet/'));
    expect(nested.existsSync(), isFalse);

    final database = openAppDatabaseAt(databaseFileIn(nested));
    addTearDown(database.close);
    await database.customSelect('select 1').getSingle();

    expect(nested.existsSync(), isTrue);
  });

  test('a snapshot survives closing and reopening the database', () async {
    final file = databaseFileIn(directory);
    const body = '{"topic":{"last_practiced_at":"2026-08-25T09:00:00Z"}}';

    final first = openAppDatabaseAt(file);
    await SnapshotStore(first).record(RawResponse(
      endpoint: 'https://api.studygo.com/api/v3/public/topics/1620',
      statusCode: 200,
      body: body,
      fetchedAt: DateTime.now(),
    ));
    await first.close();

    // A second, entirely separate connection: this is the assertion that the
    // bytes reached the filesystem rather than a page cache the first handle
    // owned.
    final second = openAppDatabaseAt(file);
    addTearDown(second.close);
    final stored = await SnapshotStore(second)
        .latestFor('https://api.studygo.com/api/v3/public/topics/1620');

    expect(stored, isNotNull);
    expect(stored!.raw, body);
    // The generated projection is evaluated by the reopened database, so this
    // also proves JSON1 is present in the build that reopened the file.
    expect(stored.topicLastPracticedAt, '2026-08-25T09:00:00Z');
  });

  test('the reported size counts the file and any sqlite sidecar', () async {
    final file = databaseFileIn(directory);

    expect(await databaseBytesOnDisk(file), 0,
        reason: 'before the first write there is no file, and 0 is the '
            'honest answer rather than an error');

    final database = openAppDatabaseAt(file);
    addTearDown(database.close);
    await SnapshotStore(database).record(RawResponse(
      endpoint: 'https://api.studygo.com/api/v3/get_user_data',
      statusCode: 200,
      body: '{"user":{"streak":3}}',
      fetchedAt: DateTime.now(),
    ));

    final total = await databaseBytesOnDisk(file);
    expect(total, greaterThanOrEqualTo(await file.length()));
    expect(total, greaterThan(0));
  });

  group('deleting a store that cannot be opened', () {
    test('takes the sidecars with it', () async {
      // Not tidiness. A `-wal` left beside a deleted database is found by
      // sqlite on the next open and replayed into a file that no longer has
      // the pages it refers to.
      final dir = Directory.systemTemp.createTempSync('voortgang_delete');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = databaseFileIn(dir);

      final db = openAppDatabaseAt(file);
      await db.customStatement('create table t(x)');
      await db.customStatement('insert into t values (1)');
      await db.close();

      // Closing checkpoints the log and unlinks it, so a cleanly-closed store
      // has no sidecars at all — which is not the state this function is for.
      // It runs on a store that could not be *opened*, and the interesting
      // version of that is one a killed process left a log beside.
      File('${file.path}-wal').writeAsBytesSync(List.filled(64, 0));
      File('${file.path}-shm').writeAsBytesSync(List.filled(32, 0));
      expect(
        databaseParts(file).where((f) => f.existsSync()).length,
        3,
        reason: 'the fixture is only meaningful with sidecars present',
      );

      deleteAppDatabase(file);

      for (final part in databaseParts(file)) {
        expect(part.existsSync(), isFalse, reason: '${part.path} survived');
      }
    });

    test('a store that is already gone is not an error', () {
      // The path a second tap takes, and the one a crash between the delete
      // and the reopen leaves behind.
      final dir = Directory.systemTemp.createTempSync('voortgang_delete');
      addTearDown(() => dir.deleteSync(recursive: true));
      expect(() => deleteAppDatabase(databaseFileIn(dir)), returnsNormally);
    });

    test('the store can be opened again afterwards', () async {
      final dir = Directory.systemTemp.createTempSync('voortgang_delete');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = databaseFileIn(dir);

      final first = openAppDatabaseAt(file);
      await first.customStatement('create table t(x)');
      await first.close();
      deleteAppDatabase(file);

      // The whole point of offering it: what follows is a working store.
      final second = openAppDatabaseAt(file);
      expect(await second.customSelect('select 1').getSingle(), isNotNull);
      expect(await second.select(second.snapshots).get(), isEmpty);
      await second.close();
    });

    test('the size reader and the deleter agree on what the store is', () {
      // These were two hand-written lists and they had already drifted: the
      // deleter named `-journal` last, the size reader named it second, and
      // an earlier draft of the deleter omitted it. One list now.
      final dir = Directory.systemTemp.createTempSync('voortgang_delete');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = databaseFileIn(dir);

      expect(databaseParts(file).map((f) => f.path), [
        file.path,
        '${file.path}-journal',
        '${file.path}-wal',
        '${file.path}-shm',
      ]);
    });

    test('a stale backup is deleted but not counted as store size', () {
      // The distinction the list split exists for, and it was nearly lost:
      // folding backups into `databaseParts` made the deleter right and the
      // size reader wrong, because that figure is one a parent reads. A
      // plaintext leftover is not part of how big their history is.
      final dir = Directory.systemTemp.createTempSync('voortgang_backup');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = databaseFileIn(dir);

      file.writeAsStringSync('0123456789'); // 10 bytes of "store"
      final backup =
          File('${file.path}${DatabaseEncryption.backupSuffix}')
            ..writeAsStringSync('0123456789012345678901234567890123456789');

      expect(databaseParts(file).map((f) => f.path), isNot(contains(backup.path)),
          reason: 'a backup is not part of what the store occupies');

      deleteAppDatabase(file);
      expect(backup.existsSync(), isFalse,
          reason: 'but it must still be deleted with the store');
      expect(file.existsSync(), isFalse);
    });

  });
}
