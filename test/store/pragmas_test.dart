import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/store/database.dart';
import 'package:voortgang/store/database_file.dart';

/// The two settings that are per *connection* rather than per schema.
///
/// Everything else this store guarantees is written into the schema and is
/// therefore true of the file wherever it is opened. These two are not: they
/// are pragmas, they default to off, and sqlite resets them every time a
/// connection is made. A schema that declares four foreign keys and a runtime
/// that enforces none of them is exactly the two-representations-disagreeing
/// defect the rest of `test/` was written to catch, and it went unnoticed
/// because nothing here ever asked the *connection* a question.
///
/// Measured on the live store before this file existed: `pragma foreign_keys`
/// returned 0 and `pragma journal_mode` returned `delete`.
void main() {
  /// Reads a pragma back off the connection drift is actually using.
  ///
  /// Through `customSelect` rather than through any drift API, because the
  /// question is about the connection's state and not about drift's model of
  /// it — a wrapper that reported the value drift *intended* would pass this
  /// test while the database did something else.
  Future<String> pragma(AppDatabase db, String name) async {
    final row = await db.customSelect('pragma $name;').getSingleOrNull();
    return row == null ? '' : '${row.data.values.first}';
  }

  group('on an in-memory database', () {
    late AppDatabase db;

    setUp(() => db = AppDatabase.memory());
    tearDown(() => db.close());

    test('foreign keys are on', () async {
      expect(await pragma(db, 'foreign_keys'), '1');
    });

    test('a busy database is waited for, not failed on', () async {
      // sqlite's default `busy_timeout` is **zero**, so a second connection
      // touching the file returns SQLITE_BUSY at once rather than waiting the
      // milliseconds the first needs to finish.
      //
      // The failure does not degrade gracefully. `SnapshotStore.record` sits
      // outside the try that wraps the fetch, and `sync()` catches only its
      // own two sentinels, so a busy error unwinds past `_traverse` and
      // `draft.build()` never runs — no report at all, where a StudyGo 500
      // would still have produced a partial one. A local hiccup degraded
      // worse than a remote failure.
      expect(await pragma(db, 'busy_timeout'), '5000');
    });

    test('a row referencing a snapshot that does not exist is rejected',
        () async {
      // The property, rather than the setting that produces it. `beforeOpen`
      // could be present and wrong — issued inside a transaction, or against
      // a different connection than the one queries run on — and the pragma
      // read above would still say 1 on the connection that was asked.
      await expectLater(
        db.customStatement(
          'insert into parsed_events '
          '(snapshot_id, parser_version, type, occurred_at, subject_id, '
          'payload) values (999999999, 1, ?, null, null, ?)',
          ['questionOutcome', '{}'],
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('WAL is not claimed where it cannot apply', () async {
      // An in-memory database has no file to journal to, so sqlite ignores
      // the request and stays in `memory`. Asserted rather than skipped: if
      // this ever started throwing instead of being ignored it would take
      // every test in the suite with it, since `AppDatabase.memory()` is how
      // almost all of them open a database.
      expect(await pragma(db, 'journal_mode'), 'memory');
    });
  });

  group('on a real file', () {
    late Directory dir;
    late AppDatabase db;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('voortgang_pragmas');
      db = openAppDatabaseAt(databaseFileIn(dir));
    });

    tearDown(() async {
      await db.close();
      dir.deleteSync(recursive: true);
    });

    test('the journal is WAL', () async {
      expect(await pragma(db, 'journal_mode'), 'wal');
    });

    test('foreign keys survive the background isolate', () async {
      // `openAppDatabaseAt` uses `NativeDatabase.createInBackground`, so
      // statements run on an isolate that `beforeOpen` did not itself run on.
      // That is the configuration production uses and the one where a pragma
      // set on the wrong connection would be invisible.
      expect(await pragma(db, 'foreign_keys'), '1');
    });

    test('WAL leaves its sidecars where the size reader looks for them',
        () async {
      final file = databaseFileIn(dir);
      await db.customStatement('create table _probe(x)');
      await db.customStatement('insert into _probe values (1)');

      // `databaseBytesOnDisk` sums `-wal` and `-shm` alongside the database.
      // It was written before anything produced them; this is the first run
      // in which those files exist, so it is the first time that claim is
      // worth anything.
      expect(File('${file.path}-wal').existsSync(), isTrue,
          reason: 'WAL mode must produce a -wal file once written to');
      expect(await databaseBytesOnDisk(file),
          greaterThan(await file.length()),
          reason: 'the sidecars must be counted, not just the main file');
    });
  });


}
