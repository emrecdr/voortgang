import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/api/studygo_client.dart';
import 'package:studygo_tracker/store/database.dart';
import 'package:studygo_tracker/store/database_file.dart';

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
}
