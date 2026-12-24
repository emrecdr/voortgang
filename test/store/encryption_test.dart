import 'dart:io';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/store/database.dart';
import 'package:voortgang/store/database_encryption.dart';
import 'package:voortgang/store/database_file.dart';
import 'package:voortgang/store/database_key.dart';
import 'package:voortgang/store/open_store.dart';

import '../support/fake_secure_storage.dart';

/// That the store is actually encrypted, decided by looking at the bytes.
///
/// **Every assertion here that matters greps the file.** A pragma that
/// reports a cipher, a connection that accepts a key, a library that exports
/// the right symbols — none of those establish that a child's answer is not
/// sitting in the file in ASCII. Only reading the file back and failing to
/// find it does. The first probe written for this feature asked
/// `pragma cipher_version`, got an empty result, and concluded encryption was
/// not working; the pragma was SQLCipher's rather than SQLite3MultipleCiphers'
/// and the conclusion was wrong in both directions.
///
/// The suite links the same library the app does. `pubspec.yaml` selects
/// `source: sqlite3mc` through a build hook, and build hooks run for the host
/// target too, so these tests are not exercising a plaintext stand-in.
void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('voortgang_crypt'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// A key that is fixed, so a failure is reproducible.
  const key =
      '00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff';

  /// Whether [needle] appears anywhere in the file, as bytes.
  bool leaks(File file, String needle) =>
      String.fromCharCodes(file.readAsBytesSync()).contains(needle);

  /// A stand-in for the thing this feature exists to protect.
  const answer = 'de-afstand-van-een-punt';

  group('the library that is linked', () {
    test('can encrypt at all', () {
      // Guards every other test in this file. If the build hook regressed to
      // plain sqlite3 the rest would fail in ways that look like bugs in the
      // migration, so this says which it is.
      final path = '${dir.path}/probe.db';
      final db = sqlite3.open(path);
      db.execute("pragma hexkey = '$key';");
      db.execute('create table t(x text)');
      db.execute("insert into t values ('$answer')");
      db.close();

      expect(leaks(File(path), 'SQLite format 3'), isFalse,
          reason: 'an encrypted database has no plaintext header. If this '
              'fails, pubspec.yaml has lost `source: sqlite3mc`');
      expect(leaks(File(path), answer), isFalse);
    });
  });

  group('a new store', () {
    test('is born encrypted, and the answers are not in the file', () async {
      final file = databaseFileIn(dir);
      final db = openAppDatabaseAt(file, key: key);
      await SnapshotStore(db).record(RawResponse(
        endpoint: '/topics/1',
        statusCode: 200,
        body: '{"answer":"$answer"}',
        fetchedAt: DateTime(2026, 8, 25, 9),
      ));
      await db.close();

      expect(leaks(file, answer), isFalse,
          reason: 'the raw body is the thing most worth protecting: it holds '
              'what the child typed, verbatim');
      expect(leaks(file, 'SQLite format 3'), isFalse);
    });

    test('reads back under the same key and not under another', () async {
      final file = databaseFileIn(dir);
      final first = openAppDatabaseAt(file, key: key);
      await SnapshotStore(first).record(RawResponse(
        endpoint: '/topics/1',
        statusCode: 200,
        body: '{"a":1}',
        fetchedAt: DateTime(2026, 8, 25, 9),
      ));
      await first.close();

      final again = openAppDatabaseAt(file, key: key);
      expect(await again.select(again.snapshots).get(), hasLength(1));
      await again.close();

      final wrong = openAppDatabaseAt(file, key: 'ff' * 32);
      await expectLater(
        wrong.select(wrong.snapshots).get(),
        throwsA(isA<Exception>()),
        reason: 'a wrong key must fail loudly rather than read as empty',
      );
      await wrong.close();
    });

    test('is unreadable without a key at all', () async {
      final file = databaseFileIn(dir);
      final db = openAppDatabaseAt(file, key: key);
      await db.customStatement('create table t(x)');
      await db.close();

      final none = openAppDatabaseAt(file);
      await expectLater(
        none.customSelect('select 1 from sqlite_master').get(),
        throwsA(isA<Exception>()),
      );
      await none.close();
    });
  });

  group('converting a store that already exists', () {
    /// A plaintext database holding one recognisable answer.
    Future<File> plaintextStore() async {
      final file = databaseFileIn(dir);
      final db = openAppDatabaseAt(file);
      await SnapshotStore(db).record(RawResponse(
        endpoint: '/topics/1',
        statusCode: 200,
        body: '{"answer":"$answer"}',
        fetchedAt: DateTime(2026, 8, 25, 9),
      ));
      await db.close();
      return file;
    }

    test('a plaintext file is recognised, an encrypted one is not', () async {
      final file = await plaintextStore();
      expect(DatabaseEncryption.needsEncrypting(file), isTrue);
      expect(leaks(file, answer), isTrue,
          reason: 'the premise of this whole file: before conversion, the '
              'answer really is sitting there in the clear');

      DatabaseEncryption.encryptInPlace(file, key);
      expect(DatabaseEncryption.needsEncrypting(file), isFalse);
    });

    test('every row survives, and the answer stops being findable', () async {
      final file = await plaintextStore();
      DatabaseEncryption.encryptInPlace(file, key);

      expect(leaks(file, answer), isFalse);
      final db = openAppDatabaseAt(file, key: key);
      final rows = await db.select(db.snapshots).get();
      expect(rows, hasLength(1));
      expect(rows.single.raw, contains(answer),
          reason: 'encrypted at rest, unchanged when read');
      await db.close();
    });

    test('running twice is not an error and does not double-encrypt',
        () async {
      final file = await plaintextStore();
      DatabaseEncryption.encryptInPlace(file, key);
      // The second call is what happens on every launch after the first.
      DatabaseEncryption.encryptInPlace(file, key);

      final db = openAppDatabaseAt(file, key: key);
      expect(await db.select(db.snapshots).get(), hasLength(1));
      await db.close();
    });

    test('a file that does not exist is left alone', () {
      final file = databaseFileIn(dir);
      expect(file.existsSync(), isFalse);
      expect(() => DatabaseEncryption.encryptInPlace(file, key),
          returnsNormally);
      expect(file.existsSync(), isFalse,
          reason: 'nothing should be created; the first open does that');
    });

    test('no plaintext backup is left behind once it worked', () async {
      final file = await plaintextStore();
      DatabaseEncryption.encryptInPlace(file, key);

      final backup = File('${file.path}${DatabaseEncryption.backupSuffix}');
      expect(backup.existsSync(), isFalse,
          reason: 'a surviving plaintext copy beside the encrypted file is '
              'the largest hole this feature exists to close');
    });

    test('a failed conversion leaves the readable file where it was',
        () async {
      final file = await plaintextStore();
      final before = file.lengthSync();

      // An invalid key: `hexrekey` rejects a non-hex string, so this fails
      // inside the try and takes the restore path.
      expect(
        () => DatabaseEncryption.encryptInPlace(file, 'not-hex-at-all'),
        throwsA(isA<Object>()),
      );

      // The point of the backup. The store is still plaintext and still
      // complete, which is the state a caller catching this must be in.
      expect(DatabaseEncryption.needsEncrypting(file), isTrue);
      expect(file.lengthSync(), before);
      final db = openAppDatabaseAt(file);
      expect(await db.select(db.snapshots).get(), hasLength(1));
      await db.close();
    });
  });

  group('the two ways this could have destroyed data', () {
    // Both were found by re-reading the code after it shipped, and both were
    // confirmed by exercising them before anything was changed. Neither is
    // hypothetical: the first returned a valid-looking key that had not been
    // stored, and the second made every subsequent launch fail once one had.

    test('a keystore whose write silently does nothing is refused', () async {
      // The one failure in this feature that destroys data rather than
      // reporting a problem. A key that was generated but not stored encrypts
      // the store into something no later launch can open — the next call
      // generates a *different* key, and the history is gone.
      //
      // Not hypothetical on this platform: `SecureSessionStore.clear`
      // documents the macOS keychain raising -34018 where it should quietly
      // succeed, which is the same API behaving unlike its contract.
      await expectLater(
        DatabaseKeyStore(storage: _DroppingSecureStorage()).loadOrCreate(),
        throwsA(isA<StateError>()),
        reason: 'returning an unstored key is worse than failing to open',
      );
    });

    test('refusing a key leaves the store unencrypted and intact', () async {
      // The consequence that makes throwing the right failure: the migration
      // is never handed a key, so it never runs, so the data stays readable.
      final file = databaseFileIn(dir);
      final db = openAppDatabaseAt(file);
      await SnapshotStore(db).record(RawResponse(
        endpoint: '/topics/1',
        statusCode: 200,
        body: '{"answer":"$answer"}',
        fetchedAt: DateTime(2026, 8, 25, 9),
      ));
      await db.close();

      await expectLater(
        DatabaseKeyStore(storage: _DroppingSecureStorage()).loadOrCreate(),
        throwsA(isA<StateError>()),
      );

      expect(DatabaseEncryption.needsEncrypting(file), isTrue);
      final reopened = openAppDatabaseAt(file);
      expect(await reopened.select(reopened.snapshots).get(), hasLength(1));
      await reopened.close();
    });

    test('a crash-left write-ahead log is folded in, not choked on', () async {
      // Since `beforeOpen` sets WAL, a store that fails to convert is opened
      // in WAL mode by the very next launch — so the *second* attempt meets a
      // plaintext database with a hot `-wal`. That combination used to throw
      // "file is not a database", which made one failure permanent.
      //
      // The row below exists ONLY in the log at the moment the copy is taken.
      // Its survival is the whole assertion: it proves the checkpoint runs
      // before the backup, and therefore that the backup is complete.
      final live = Directory.systemTemp.createTempSync('voortgang_wal_live');
      final source = '${live.path}/s.db';
      final writer = sqlite3.open(source)
        ..execute('pragma journal_mode = WAL;')
        ..execute('create table t(x text)')
        ..execute("insert into t values ('$answer')");

      // Copied while the writer still holds them, which is what a killed
      // process leaves behind: a hot log and no lock.
      for (final name in ['s.db', 's.db-wal', 's.db-shm']) {
        final from = File('${live.path}/$name');
        if (from.existsSync()) from.copySync('${dir.path}/$name');
      }
      writer.close();
      live.deleteSync(recursive: true);

      final crashed = File('${dir.path}/s.db');
      expect(File('${dir.path}/s.db-wal').existsSync(), isTrue,
          reason: 'the fixture is only meaningful with a hot log present');
      expect(DatabaseEncryption.needsEncrypting(crashed), isTrue);

      DatabaseEncryption.encryptInPlace(crashed, key);

      expect(DatabaseEncryption.needsEncrypting(crashed), isFalse);
      expect(leaks(crashed, answer), isFalse);

      final reopened = sqlite3.open(crashed.path);
      reopened.execute("pragma hexkey = '$key';");
      expect(reopened.select('select x from t').single['x'], answer,
          reason: 'this row was never in the main file — only in the log');
      reopened.close();
    });
  });

  group('the key itself', () {
    /// A keystore backed by a map, so no platform channel is needed.
    DatabaseKeyStore storeWith(Map<String, String> backing, {int? seed}) =>
        DatabaseKeyStore(
          storage: FakeSecureStorage(backing),
          random: seed == null ? null : Random(seed),
        );

    test('is 256 bits of hex', () async {
      final backing = <String, String>{};
      final generated = await storeWith(backing).loadOrCreate();
      expect(generated, hasLength(64));
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(generated), isTrue,
          reason: 'hex only, so it can never need escaping in the pragma');
    });

    test('the same key comes back on the second call', () async {
      final backing = <String, String>{};
      final store = storeWith(backing);
      expect(await store.loadOrCreate(), await store.loadOrCreate());
    });

    test('two stores do not generate the same key', () async {
      // A key drawn from a clock-seeded generator would collide here. This is
      // the property that makes `Random.secure()` load-bearing rather than
      // decorative.
      expect(await storeWith({}).loadOrCreate(),
          isNot(await storeWith({}).loadOrCreate()));
    });

    test('a truncated stored value is replaced rather than used', () async {
      // The failure this guards is silent and total: a short key is still a
      // valid argument to `pragma hexkey`, so the store would open under a
      // different key than it was written with and present as empty.
      final backing = {'voortgang_db_key_v1': 'abcd'};
      final replaced = await storeWith(backing).loadOrCreate();
      expect(replaced, hasLength(64));
      expect(replaced, isNot('abcd'));
    });

    test('exists() does not create one by asking', () async {
      // The migration asks this to decide whether it is a first run. If
      // asking created the key, every run would look like the first.
      final backing = <String, String>{};
      final store = storeWith(backing);
      expect(await store.exists(), isFalse);
      expect(backing, isEmpty);

      await store.loadOrCreate();
      expect(await store.exists(), isTrue);
    });
  });

  group('the whole sequence, as the app runs it', () {
    test('key, convert, open — on a store with real history in it', () async {
      // What `_openDatabase` does, in order, against a database that already
      // has rows. The order is the part worth testing: converting after
      // opening would try to re-key a file drift already holds, and opening
      // before converting would hand a key to a plaintext file.
      final file = databaseFileIn(dir);
      final before = openAppDatabaseAt(file);
      for (var i = 0; i < 5; i++) {
        await SnapshotStore(before).record(RawResponse(
          endpoint: '/topics/$i',
          statusCode: 200,
          body: '{"answer":"$answer-$i"}',
          fetchedAt: DateTime(2026, 8, 25, 9, i),
        ));
      }
      await before.close();
      expect(leaks(file, '$answer-3'), isTrue);

      // **Through `openEncryptedStore`, which is what `main.dart` calls.**
      // This used to re-type the three steps, which pinned an order that
      // happened to match the app's rather than the app's own — the test
      // whose comment says "the order is the part worth testing" could not
      // have seen `_openDatabase` reorder them.
      final after = await openEncryptedStore(
        file,
        keys: DatabaseKeyStore(storage: FakeSecureStorage({})),
      );

      expect(await after.select(after.snapshots).get(), hasLength(5));
      expect(leaks(file, '$answer-3'), isFalse);

      // And the pragmas from the other half of this phase still apply: the
      // key is set in `setup`, which runs before `beforeOpen`, so neither can
      // have displaced the other.
      final fk = await after.customSelect('pragma foreign_keys;').getSingle();
      expect('${fk.data.values.first}', '1');
      final journal =
          await after.customSelect('pragma journal_mode;').getSingle();
      expect('${journal.data.values.first}', 'wal');
      await after.close();
    });

    test('a key store that cannot answer is named as such, and nothing is '
        'touched', () async {
      // Its own type because its remedy is its own: a key store that was busy
      // for a moment answers the next time it is asked, where a store that
      // cannot be read under a key it was given never will.
      final file = databaseFileIn(dir);
      final before = openAppDatabaseAt(file);
      await SnapshotStore(before).record(RawResponse(
        endpoint: '/topics/1',
        statusCode: 200,
        body: '{"answer":"$answer"}',
        fetchedAt: DateTime(2026, 8, 25, 9),
      ));
      await before.close();

      await expectLater(
        openEncryptedStore(file, keys: DatabaseKeyStore(storage: _Refusing())),
        throwsA(isA<KeystoreUnavailable>()),
      );

      expect(DatabaseEncryption.needsEncrypting(file), isTrue,
          reason: 'never handed a key, so never converted');
    });

    test('a store a newer build wrote is named as such', () async {
      // The migration runs behind drift's isolate, which wraps what it throws.
      // The screen has to be able to tell this apart: deleting the file is the
      // remedy for every other store that will not open, and never for this.
      final file = databaseFileIn(dir);
      final keys = DatabaseKeyStore(storage: FakeSecureStorage({}));
      final today = await openEncryptedStore(file, keys: keys);
      await today.customStatement(
          'pragma user_version = ${AppDatabase.currentSchema + 1};');
      await today.close();

      await expectLater(openEncryptedStore(file, keys: keys),
          throwsA(isA<StoreFromNewerVersion>()));
    });
  });

  group('a backup an earlier run left behind', () {
    // The file that was still on disk when this was written.
    //
    // Application Support held `studygo_snapshots.sqlite.pre-encryption-
    // backup`: 3.1 MB, mode 644, magic `SQLite format 3` — a complete
    // plaintext copy of the history including the child's typed answers,
    // sitting beside a store that was correctly encrypted.
    //
    // It survived because the suffix had been renamed. `backupSuffix` became
    // `.plaintext-backup`, and the delete inside `encryptInPlace` only ever
    // removes the backup its own run created — so nothing in the tree could
    // name the old file again. Encryption at rest was working perfectly and
    // being bypassed by a file next to it.
    const historical = '.pre-encryption-backup';

    late Directory dir;
    late File store;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('sweep');
      store = databaseFileIn(dir);
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('is removed even under a suffix no current code writes', () {
      final stale = File('${store.path}$historical')
        ..writeAsStringSync('SQLite format 3');

      expect(DatabaseEncryption.sweepStaleBackups(store), 1);
      expect(stale.existsSync(), isFalse);
    });

    test('is removed under the current suffix too', () {
      final stale = File('${store.path}${DatabaseEncryption.backupSuffix}')
        ..writeAsStringSync('SQLite format 3');

      expect(DatabaseEncryption.sweepStaleBackups(store), 1);
      expect(stale.existsSync(), isFalse);
    });

    test('the store itself is never touched', () {
      // The negative control. A sweep that deleted the database would satisfy
      // every assertion above just as well.
      store.writeAsStringSync('the encrypted store');
      File('${store.path}$historical').writeAsStringSync('plaintext');

      DatabaseEncryption.sweepStaleBackups(store);

      expect(store.existsSync(), isTrue);
      expect(store.readAsStringSync(), 'the encrypted store');
    });

    test('a store with nothing beside it loses nothing', () {
      store.writeAsStringSync('the encrypted store');
      expect(DatabaseEncryption.sweepStaleBackups(store), 0);
      expect(store.existsSync(), isTrue);
    });

    test('every historical suffix is swept, not just the current one', () {
      // The guard on the list itself: adding a name to `backupSuffixes` and
      // forgetting to sweep it is the same defect one level up.
      for (final suffix in DatabaseEncryption.backupSuffixes) {
        File('${store.path}$suffix').writeAsStringSync('plaintext');
      }

      expect(DatabaseEncryption.sweepStaleBackups(store),
          DatabaseEncryption.backupSuffixes.length);

      for (final suffix in DatabaseEncryption.backupSuffixes) {
        expect(File('${store.path}$suffix').existsSync(), isFalse,
            reason: suffix);
      }
    });

    test('discarding an unreadable store takes the plaintext copy with it',
        () {
      // The inversion this closes. `databaseParts` listed the database and
      // sqlite's three sidecars and no backup, so "Delete the local copy and
      // start again" — the remedy a parent is offered when the store cannot
      // be opened — removed the encrypted file and left the readable one.
      store.writeAsStringSync('encrypted');
      File('${store.path}-wal').writeAsStringSync('wal');
      final plaintext = File('${store.path}$historical')
        ..writeAsStringSync('SQLite format 3');

      deleteAppDatabase(store);

      expect(store.existsSync(), isFalse);
      expect(plaintext.existsSync(), isFalse,
          reason: 'the readable copy must not outlive the encrypted one');
    });
  });

}

/// The keystore, as a map.
///
/// `flutter_secure_storage` needs a platform channel this suite has no answer
/// for, and `DatabaseKeyStore` only ever reads and writes one string. Faking
/// the whole plugin would be testing the plugin; this fakes the two calls the
/// class actually makes.

/// A keystore whose writes complete and store nothing.
///
/// The failure that matters. A *throwing* write is already safe — the
/// exception reaches `_openDatabase` before any conversion is attempted — so
/// the case worth faking is the one that looks like success.
class _DroppingSecureStorage implements FlutterSecureStorage {
  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      null;

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

/// A keystore that refuses every call, as an Android key store does when
/// its own encryption cannot start, or a macOS keychain whose prompt was
/// dismissed.
class _Refusing implements FlutterSecureStorage {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      Future<Never>.error(Exception('refused'));
}
