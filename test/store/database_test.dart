import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/metrics/goal.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/store/database.dart';

void main() {
  late AppDatabase db;
  late SnapshotStore store;

  setUp(() {
    db = AppDatabase.memory();
    store = SnapshotStore(db);
  });

  tearDown(() => db.close());

  // Timestamps are explicit in every test rather than DateTime.now(): drift
  // stores a DateTimeColumn as unix *seconds*, so two responses recorded in
  // the same second are indistinguishable by time alone and any assertion
  // about ordering would be testing luck.
  //
  // Local, not UTC, because that is what `RawResponse.fetchedAt` carries
  // (`DateTime.now()`) and what a round-trip returns — see the storage-fidelity
  // test below.
  final t0 = DateTime(2026, 8, 25, 9);
  RawResponse response(
    String endpoint,
    String body, {
    int status = 200,
    DateTime? at,
  }) =>
      RawResponse(
        endpoint: endpoint,
        statusCode: status,
        body: body,
        fetchedAt: at ?? t0,
      );

  group('SnapshotStore.record', () {
    test('stores the body and returns the snapshot id', () async {
      final id = await store.record(response('/topics/1', '{"a":1}'));

      final rows = await db.select(db.snapshots).get();
      expect(rows, hasLength(1));
      expect(rows.single.id, id);
      expect(rows.single.endpoint, '/topics/1');
      expect(rows.single.raw, '{"a":1}');
      expect(rows.single.firstFetchedAt, t0);
    });

    test('records one snapshot but two observations for an unchanged body',
        () async {
      final first = await store.record(response('/topics/1', '{"a":1}'));
      final second = await store.record(
          response('/topics/1', '{"a":1}', at: t0.add(const Duration(days: 1))));

      expect(second, first, reason: 'the same body is the same snapshot');
      expect(await db.select(db.snapshots).get(), hasLength(1));
      expect(await db.select(db.observations).get(), hasLength(2));
    });

    test('records a second snapshot when the body changes', () async {
      await store.record(response('/topics/1', '{"a":1}'));
      await store.record(
          response('/topics/1', '{"a":2}', at: t0.add(const Duration(days: 1))));

      final rows = await db.select(db.snapshots).get();
      expect(rows, hasLength(2));
      expect(rows.map((s) => s.raw), containsAll(['{"a":1}', '{"a":2}']));
      expect(await db.select(db.observations).get(), hasLength(2));
    });

    test('keeps identical bodies from different endpoints apart', () async {
      // The unique key is (endpoint, sha256), not sha256 alone: two topics
      // that happen to return `[]` are two facts, not one.
      await store.record(response('/topics/1', '[]'));
      await store.record(response('/topics/2', '[]'));

      expect(await db.select(db.snapshots).get(), hasLength(2));
    });

    test('records non-2xx responses rather than swallowing them', () async {
      await store.record(response('/user', 'nope', status: 401));

      final observations = await db.select(db.observations).get();
      expect(observations.single.statusCode, 401);
      expect((await db.select(db.snapshots).get()).single.raw, 'nope');
    });

    test('never rewrites the raw body of an existing snapshot', () async {
      final id = await store.record(response('/topics/1', '{"a":1}'));
      await store.record(
          response('/topics/1', '{"a":2}', at: t0.add(const Duration(days: 1))));
      await store.record(
          response('/topics/1', '{"a":1}', at: t0.add(const Duration(days: 2))));

      final original = await (db.select(db.snapshots)
            ..where((s) => s.id.equals(id)))
          .getSingle();
      expect(original.raw, '{"a":1}');
      expect(original.firstFetchedAt, t0,
          reason: 're-observing must not restamp the first fetch');
    });

    test('preserves the instant of a timestamp but not its precision or zone',
        () async {
      // Pinned deliberately rather than worked around. A DateTimeColumn is a
      // unix-seconds integer by default, so a stored timestamp comes back as
      // the same *instant* rendered in the local zone, with milliseconds
      // truncated. Nothing downstream may assume `isUtc` survived, and
      // anything needing sub-second ordering has to use the row id.
      final precise = DateTime.utc(2026, 8, 25, 9, 0, 0, 750);
      await store.record(response('/topics/1', '{"a":1}', at: precise));

      final stored = (await db.select(db.snapshots).get()).single.firstFetchedAt;
      expect(stored.isUtc, isFalse);
      expect(stored.toUtc(), DateTime.utc(2026, 8, 25, 9));
    });
  });

  group('SnapshotStore projections', () {
    test('projects topic.last_practiced_at out of the raw JSON', () async {
      await store.record(response(
        '/topics/1',
        '{"topic":{"last_practiced_at":"2026-08-20T10:00:00Z"}}',
      ));

      final row = (await db.select(db.snapshots).get()).single;
      expect(row.topicLastPracticedAt, '2026-08-20T10:00:00Z');
      expect(row.exerciseFinishedAt, isNull);
    });

    test('projects exercise.finished_at out of the raw JSON', () async {
      await store.record(response(
        '/exercises/7/results',
        '{"exercise":{"finished_at":"2026-08-21T09:00:00Z"}}',
      ));

      final row = (await db.select(db.snapshots).get()).single;
      expect(row.exerciseFinishedAt, '2026-08-21T09:00:00Z');
      expect(row.topicLastPracticedAt, isNull);
    });

    test('leaves the projections null for a body that is not JSON', () async {
      // A 401 arrives as an HTML error page. json_extract raises `malformed
      // JSON` on such a body and would abort the INSERT, so the projections
      // must be guarded — see the note on Snapshots.
      await store.record(response(
        '/user',
        '<html><body>Unauthorized</body></html>',
        status: 401,
      ));

      final row = (await db.select(db.snapshots).get()).single;
      expect(row.topicLastPracticedAt, isNull);
      expect(row.exerciseFinishedAt, isNull);
      expect(row.raw, '<html><body>Unauthorized</body></html>');
    });
  });

  group('SnapshotStore.lastPracticeListAt', () {
    // What the header ages and what makes a day a checked one. The list of
    // practice is what says whether there was any, so only a good one counts.
    final list = StudyGoClient.addressOf(Endpoints.recentItems);
    final later = t0.add(const Duration(days: 3));

    test('is null before StudyGo has ever sent one', () async {
      expect(await store.lastPracticeListAt(), isNull);
      await store.record(response(list, 'denied', status: 401));
      expect(await store.lastPracticeListAt(), isNull);
    });

    test('moves when an unchanged list comes back', () async {
      // An observation and no snapshot: the case aging by events missed.
      await store.record(response(list, '{"recent_items":[]}'));
      await store.record(response(list, '{"recent_items":[]}', at: later));

      expect(await store.lastPracticeListAt(), later);
    });

    for (final (what, path, status, body) in [
      ('a refusal', Endpoints.recentItems, 401, 'denied'),
      ('a maintenance page', Endpoints.recentItems, 200, '<p>onderhoud</p>'),
      ('an error in JSON', Endpoints.recentItems, 200, '{"error":"later"}'),
      ('the profile', Endpoints.userData, 200, '{"streak":{"count":1}}'),
    ]) {
      test('does not move for $what', () async {
        await store.record(response(list, '{"recent_items":[]}'));
        await store.record(response(StudyGoClient.addressOf(path), body,
            status: status, at: later));

        expect(await store.lastPracticeListAt(), t0);
        expect(await store.lastFetchedAt(), later,
            reason: 'which is what keeps a dead token to one request an hour');
      });
    }
  });

  group('SnapshotStore.latestSuccessfulAmong', () {
    test('is what the endpoint served last, a page that is no answer aside',
        () async {
      // A maintenance page can arrive with a success status. Taken for the
      // latest answer, it emptied the lesson lists and the streak.
      final first = await store.record(response('/lessons', '{"a":1}'));
      final second = await store.record(response('/lessons', '{"a":2}',
          at: t0.add(const Duration(days: 1))));
      final page = await store.record(response('/lessons', '<p>onderhoud</p>',
          at: t0.add(const Duration(days: 2))));

      expect(await store.latestSuccessfulAmong([first, second, page]),
          {second: t0.add(const Duration(days: 1))});
    });

    test('is nothing for an endpoint that never answered', () async {
      final page = await store.record(response('/lessons', '<p>onderhoud</p>'));

      expect(await store.latestSuccessfulAmong([page]), isEmpty);
    });
  });

  group('SnapshotStore.latestFor', () {
    test('returns null for an endpoint that was never fetched', () async {
      expect(await store.latestFor('/topics/1'), isNull);
    });

    test('returns the most recently observed body', () async {
      await store.record(response('/topics/1', '{"a":1}'));
      await store.record(
          response('/topics/1', '{"a":2}', at: t0.add(const Duration(days: 1))));

      expect((await store.latestFor('/topics/1'))?.raw, '{"a":2}');
    });

    test('returns a re-observed older body, not the newest snapshot',
        () async {
      // A → B → A. The newest *snapshot* is B, but the newest *observation*
      // is of A, and what the endpoint currently returns is A.
      await store.record(response('/topics/1', '{"a":1}'));
      await store.record(
          response('/topics/1', '{"a":2}', at: t0.add(const Duration(days: 1))));
      await store.record(
          response('/topics/1', '{"a":1}', at: t0.add(const Duration(days: 2))));

      expect((await store.latestFor('/topics/1'))?.raw, '{"a":1}');
    });

    test('does not leak another endpoint\'s snapshot', () async {
      await store.record(response('/topics/1', '{"a":1}'));
      await store.record(
          response('/topics/2', '{"a":2}', at: t0.add(const Duration(days: 1))));

      expect((await store.latestFor('/topics/1'))?.raw, '{"a":1}');
    });
  });

  group('SnapshotStore.observationsFor', () {
    test('returns every fetch of that endpoint, oldest first', () async {
      await store.record(response('/topics/1', '{"a":1}'));
      await store.record(response('/topics/1', '{"a":2}',
          status: 500, at: t0.add(const Duration(days: 1))));
      await store.record(
          response('/topics/1', '{"a":1}', at: t0.add(const Duration(days: 2))));
      await store.record(response('/topics/2', '{"a":9}'));

      final observations = await store.observationsFor('/topics/1');
      expect(observations, hasLength(3));
      expect(observations.map((o) => o.statusCode), [200, 500, 200]);
      expect(observations.map((o) => o.fetchedAt), [
        t0,
        t0.add(const Duration(days: 1)),
        t0.add(const Duration(days: 2)),
      ]);
    });

    test('returns nothing for an endpoint that was never fetched', () async {
      await store.record(response('/topics/1', '{"a":1}'));

      expect(await store.observationsFor('/topics/2'), isEmpty);
    });
  });

  // -------------------------------------------------- schema v3 -> v4

  group('schema v3 -> v4', () {
    /// Exactly the DDL drift emitted for schema 3, captured verbatim rather
    /// than derived from today's table definitions — the rule
    /// `parser_service_test.dart` states for the v2 fixture, and for the same
    /// reason: a migration test built from the current schema asserts that
    /// today equals today.
    ///
    /// This one is not hypothetical. Phases 2 through 7 ran at schema 3, so
    /// there is a real database on a real disk holding a backfill that took
    /// ~105 requests to build, and v4 is the first migration that will meet
    /// it.
    const v3Ddl = [
      'CREATE TABLE "snapshots" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          '"endpoint" TEXT NOT NULL, "sha256" TEXT NOT NULL, "raw" TEXT NOT NULL, '
          '"first_fetched_at" INTEGER NOT NULL, '
          '"topic_last_practiced_at" TEXT NULL GENERATED ALWAYS AS '
          '(CASE WHEN json_valid("raw") THEN json_extract("raw", '
          '\'\$.topic.last_practiced_at\') END) VIRTUAL, '
          '"exercise_finished_at" TEXT NULL GENERATED ALWAYS AS '
          '(CASE WHEN json_valid("raw") THEN json_extract("raw", '
          '\'\$.exercise.finished_at\') END) VIRTUAL, '
          'UNIQUE ("endpoint", "sha256"))',
      'CREATE TABLE "observations" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          '"snapshot_id" INTEGER NOT NULL REFERENCES snapshots (id), '
          '"status_code" INTEGER NOT NULL, "fetched_at" INTEGER NOT NULL)',
      'CREATE TABLE "topic_states" ("topic_id" INTEGER NOT NULL, '
          '"last_touched" INTEGER NOT NULL, "last_synced_at" INTEGER NOT NULL, '
          'PRIMARY KEY ("topic_id"))',
      'CREATE TABLE "parsed_events" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          '"snapshot_id" INTEGER NOT NULL REFERENCES snapshots (id), '
          '"parser_version" INTEGER NOT NULL, "type" TEXT NOT NULL, '
          '"occurred_at" INTEGER NULL, "subject_id" INTEGER NULL, '
          '"payload" TEXT NOT NULL)',
      'CREATE INDEX parsed_events_occurred_at ON parsed_events (occurred_at)',
      'CREATE INDEX parsed_events_subject ON parsed_events (subject_id)',
      'CREATE INDEX parsed_events_snapshot ON parsed_events (snapshot_id)',
      'CREATE TABLE "parse_failures" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          '"snapshot_id" INTEGER NOT NULL REFERENCES snapshots (id), '
          '"parser_version" INTEGER NOT NULL, "endpoint" TEXT NOT NULL, '
          '"path" TEXT NOT NULL, "reason" TEXT NOT NULL)',
      'CREATE TABLE "snapshot_parses" ("snapshot_id" INTEGER NOT NULL '
          'REFERENCES snapshots (id), "parser_version" INTEGER NOT NULL, '
          '"parsed_at" INTEGER NOT NULL, "event_count" INTEGER NOT NULL, '
          '"failure_count" INTEGER NOT NULL, '
          'PRIMARY KEY ("snapshot_id", "parser_version"))',
    ];

    AppDatabase upgraded() => AppDatabase(NativeDatabase.memory(setup: (raw) {
          for (final statement in v3Ddl) {
            raw.execute(statement);
          }
          raw.execute(
            'INSERT INTO snapshots (endpoint, sha256, raw, first_fetched_at) '
            "VALUES ('/api/v3/get_user_data', 'abc', '{\"a\":1}', 1000)",
          );
          raw.execute(
            'INSERT INTO parsed_events (snapshot_id, parser_version, type, '
            "payload) VALUES (1, 4, 'exercise_attempt', '{}')",
          );
          raw.userVersion = 3;
        }));

    test('adds preferences and leaves the irreplaceable half alone', () async {
      final migrated = upgraded();
      addTearDown(migrated.close);

      // Forces the migration: drift runs it lazily on first use.
      expect(await migrated.select(migrated.preferences).get(), isEmpty);

      final kept = await migrated.select(migrated.snapshots).getSingle();
      expect(kept.raw, '{"a":1}',
          reason: 'a migration that rewrote raw would break replay forever');
      expect(await migrated.select(migrated.parsedEvents).get(), hasLength(1));
    });

    test('a fresh v4 database and a migrated one have the same schema',
        () async {
      final migrated = upgraded();
      addTearDown(migrated.close);
      await migrated.select(migrated.preferences).get();

      Future<Set<String>> schemaOf(AppDatabase target) async {
        final rows = await target
            .customSelect("SELECT sql FROM sqlite_master WHERE sql IS NOT NULL")
            .get();
        return rows.map((r) => r.read<String>('sql')).toSet();
      }

      final fresh = AppDatabase(NativeDatabase.memory());
      addTearDown(fresh.close);
      await fresh.select(fresh.preferences).get();

      expect(await schemaOf(migrated), await schemaOf(fresh));
    });
  });

  /// The `observations` table as every version before v7 had it, for the
  /// fixtures below that carry only the table their own step touches: v7 puts
  /// an index on it, and no real store is without it.
  const observationsDdl =
      'CREATE TABLE "observations" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"snapshot_id" INTEGER NOT NULL REFERENCES snapshots (id), '
      '"status_code" INTEGER NOT NULL, "fetched_at" INTEGER NOT NULL)';

  // -------------------------------------------------- schema v4 -> v5

  group('schema v4 -> v5', () {
    /// The v4 `preferences` table, captured verbatim.
    ///
    /// Only this table, because v5 touches only this table — and a fixture
    /// carrying the other six would assert nothing extra while going stale
    /// six ways.
    const v4Preferences =
        'CREATE TABLE "preferences" ("id" INTEGER NOT NULL, '
        '"practice_days_per_week" INTEGER NULL, PRIMARY KEY ("id"))';

    AppDatabase upgraded() => AppDatabase(NativeDatabase.memory(setup: (raw) {
          raw.execute(observationsDdl);
          raw.execute(v4Preferences);
          raw.execute('INSERT INTO preferences (id, practice_days_per_week) '
              'VALUES (0, 4)');
          raw.userVersion = 4;
        }));

    test('the chosen goal survives, and the language starts unset', () async {
      // The state a real database is in: somebody set an aim at v4, and the
      // upgrade must not cost them it.
      final migrated = upgraded();
      addTearDown(migrated.close);
      final store = PreferencesStore(migrated);

      expect(await store.practiceGoal(), const PracticeGoal(4));
      expect(await store.languageTag(), isNull,
          reason: 'no language chosen means follow the device');
    });

    test('a database arriving from v3 is not given the column twice',
        () async {
      // The bug this migration shipped with for one test run. `createTable`
      // emits *today's* definition, so a v3 database receives a `preferences`
      // table that already has `language_tag` — and the v5 step then failed
      // with `duplicate column name`. The v3 fixture above covers the same
      // ground; this names the reason so the guard is not deleted as
      // redundant.
      final fromV3 = AppDatabase(NativeDatabase.memory(setup: (raw) {
        raw.execute(observationsDdl);
        raw.userVersion = 3;
      }));
      addTearDown(fromV3.close);
      expect(await PreferencesStore(fromV3).languageTag(), isNull);
    });

    test('a fresh v5 database and a migrated one have the same schema',
        () async {
      final migrated = upgraded();
      addTearDown(migrated.close);
      await migrated.select(migrated.preferences).get();

      Future<String?> preferencesSql(AppDatabase target) async {
        final rows = await target
            .customSelect("SELECT sql FROM sqlite_master "
                "WHERE name = 'preferences'")
            .get();
        return rows.single.read<String>('sql');
      }

      final fresh = AppDatabase(NativeDatabase.memory());
      addTearDown(fresh.close);
      await fresh.select(fresh.preferences).get();

      expect(await preferencesSql(migrated), await preferencesSql(fresh));
    });
  });

  // -------------------------------------------------- schema v5 -> v6

  group('schema v5 -> v6', () {
    /// The v5 `preferences` table, captured verbatim — goal + language, no
    /// Nestwatch columns yet.
    const v5Preferences =
        'CREATE TABLE "preferences" ("id" INTEGER NOT NULL, '
        '"practice_days_per_week" INTEGER NULL, '
        '"language_tag" TEXT NULL, PRIMARY KEY ("id"))';

    AppDatabase upgraded() => AppDatabase(NativeDatabase.memory(setup: (raw) {
          raw.execute(observationsDdl);
          raw.execute(v5Preferences);
          raw.execute('INSERT INTO preferences '
              '(id, practice_days_per_week, language_tag) '
              "VALUES (0, 4, 'nl')");
          raw.userVersion = 5;
        }));

    test('the goal and language survive, and pairing starts unset', () async {
      final migrated = upgraded();
      addTearDown(migrated.close);
      final store = PreferencesStore(migrated);

      expect(await store.practiceGoal(), const PracticeGoal(4));
      expect(await store.languageTag(), 'nl');
      expect(await store.nestwatchPairing(), isNull);
      expect(await store.earnQuestions(), isNull,
          reason: 'no rule set means the default applies');
      expect(await store.earnGrantedOn(), isNull);
    });

    test('setting one half of the earn rule leaves the other alone', () async {
      // **This was one method with two optional parameters and it wrote both
      // columns whatever you passed.** Dart cannot tell an omitted optional
      // from one passed as null, so `Value(minutes)` was `Value(null)` on a
      // call that never mentioned minutes.
      //
      // It never bit, because nothing wrote the minutes until nestwatch began
      // reporting the PC's reward — and the first call to do so would have
      // wiped the household's question bar on the next pairing check, silently
      // and on a screen showing "3 of 20".
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final store = PreferencesStore(database);

      await store.setEarnQuestions(15);
      await store.setEarnMinutes(30);

      expect(await store.earnQuestions(), 15,
          reason: 'writing the reward must not clear the bar');
      expect(await store.earnMinutes(), 30);

      // And the other order, because a bug that only runs one way is a bug
      // waiting for the other.
      await store.setEarnQuestions(25);

      expect(await store.earnMinutes(), 30,
          reason: 'writing the bar must not clear the reward');
      expect(await store.earnQuestions(), 25);
    });

    test('a database arriving from v3 is not given the columns twice',
        () async {
      // Same guard shape as v5, same failure it prevents: `createTable` emits
      // today's definition, so a v3 database already has these columns and a
      // blind `addColumn` would be `duplicate column name`.
      final fromV3 = AppDatabase(NativeDatabase.memory(setup: (raw) {
        raw.execute(observationsDdl);
        raw.userVersion = 3;
      }));
      addTearDown(fromV3.close);
      expect(await PreferencesStore(fromV3).nestwatchPairing(), isNull);
    });

    test('a fresh v6 database and a migrated one have the same schema',
        () async {
      final migrated = upgraded();
      addTearDown(migrated.close);
      await migrated.select(migrated.preferences).get();

      Future<String?> preferencesSql(AppDatabase target) async {
        final rows = await target
            .customSelect("SELECT sql FROM sqlite_master "
                "WHERE name = 'preferences'")
            .get();
        return rows.single.read<String>('sql');
      }

      final fresh = AppDatabase(NativeDatabase.memory());
      addTearDown(fresh.close);
      await fresh.select(fresh.preferences).get();

      expect(await preferencesSql(migrated), await preferencesSql(fresh));
    });
  });

  // -------------------------------------------------- schema v6 -> v7

  group('schema v6 -> v7', () {
    /// The v6 tables v7 touches, captured verbatim.
    const v6Ddl = [
      'CREATE TABLE "preferences" ("id" INTEGER NOT NULL, '
          '"practice_days_per_week" INTEGER NULL, '
          '"language_tag" TEXT NULL, "nestwatch_authority" TEXT NULL, '
          '"nestwatch_fingerprint" TEXT NULL, "earn_questions" INTEGER NULL, '
          '"earn_minutes" INTEGER NULL, "earn_granted_on" TEXT NULL, '
          'PRIMARY KEY ("id"))',
      observationsDdl,
    ];

    AppDatabase upgraded() => AppDatabase(NativeDatabase.memory(setup: (raw) {
          for (final statement in v6Ddl) {
            raw.execute(statement);
          }
          raw.execute('INSERT INTO preferences '
              '(id, practice_days_per_week, earn_questions) VALUES (0, 4, 15)');
          raw.userVersion = 6;
        }));

    test('what was chosen survives, and no sync is on record yet', () async {
      final migrated = upgraded();
      addTearDown(migrated.close);
      final store = PreferencesStore(migrated);

      expect(await store.practiceGoal(), const PracticeGoal(4));
      expect(await store.earnQuestions(), 15);
      expect(await store.lastSync(), isNull);
      expect(await store.testDates(), isEmpty);
    });

    test('a test date is kept, replaced and removed, one per chapter',
        () async {
      final migrated = upgraded();
      addTearDown(migrated.close);
      final store = PreferencesStore(migrated);

      await store.setTestDate(1, CalendarDay(2026, 12, 30));
      await store.setTestDate(2, CalendarDay(2027, 1, 8));
      await store.setTestDate(1, CalendarDay(2027, 1, 4));
      expect(await store.testDates(),
          {1: CalendarDay(2027, 1, 4), 2: CalendarDay(2027, 1, 8)});

      await store.setTestDate(1, null);
      expect(await store.testDates(), {2: CalendarDay(2027, 1, 8)});
    });

    test('a fresh v7 database and a migrated one have the same schema',
        () async {
      Future<Set<String?>> schemaOf(AppDatabase target) async {
        await target.select(target.preferences).get();
        final rows = await target
            .customSelect("SELECT sql FROM sqlite_master "
                "WHERE tbl_name IN "
                "('preferences', 'observations', 'test_dates')")
            .get();
        return {for (final row in rows) row.read<String?>('sql')};
      }

      final migrated = upgraded();
      addTearDown(migrated.close);
      final fresh = AppDatabase(NativeDatabase.memory());
      addTearDown(fresh.close);

      final wanted = await schemaOf(fresh);
      expect(wanted.join(), contains('test_dates'));
      expect(await schemaOf(migrated), wanted);
    });

    test('one endpoint is looked up without reading the whole log', () async {
      // A sync does this for every listed topic, and it read every observation
      // there has ever been each time.
      final plan = await db
          .customSelect('EXPLAIN QUERY PLAN SELECT o.id FROM observations o '
              'JOIN snapshots s ON s.id = o.snapshot_id '
              "WHERE s.endpoint = 'x'")
          .get();

      expect(plan.map((row) => row.read<String>('detail')).join(' | '),
          isNot(contains('SCAN')));
    });
  });

  // -------------------------------------------- a store from a newer build

  group('a store a newer build wrote', () {
    test('is refused, and keeps the version it was stamped with', () async {
      // drift calls `onUpgrade` for any difference, a lower one included. No
      // branch matched, and it then stamped the file with this build's
      // version — so the newer build ran its last step again on a store that
      // had it, and never opened that store any more.
      final dir = Directory.systemTemp.createTempSync('voortgang_newer');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/store.sqlite');
      final today = AppDatabase(NativeDatabase(file));
      await today.select(today.preferences).get();
      await today.close();

      int version([int? stamp]) {
        final raw = sqlite3.open(file.path);
        try {
          if (stamp != null) raw.userVersion = stamp;
          return raw.userVersion;
        } finally {
          raw.close();
        }
      }

      const newer = AppDatabase.currentSchema + 1;
      version(newer);

      final older = AppDatabase(NativeDatabase(file));
      await expectLater(older.select(older.preferences).get(),
          throwsA(isA<StoreFromNewerVersion>()));
      await older.close();

      expect(version(), newer);
    });
  });

  // ------------------------------------------------------ preferences

  group('the one preferences row', () {
    test('starts with no goal at all', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      expect(await PreferencesStore(db).practiceGoal(), isNull);
    });

    test('round-trips a goal', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = PreferencesStore(db);
      await store.setPracticeGoal(const PracticeGoal(4));
      expect(await store.practiceGoal(), const PracticeGoal(4));
    });

    test('starts with no language, meaning follow the device', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      expect(await PreferencesStore(db).languageTag(), isNull);
    });

    test('round-trips a language, and clearing it means follow again',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = PreferencesStore(db);

      await store.setLanguageTag('nl');
      expect(await store.languageTag(), 'nl');

      // Null is a choice — "follow the device" — and has to be storable, not
      // only the absence of a write.
      await store.setLanguageTag(null);
      expect(await store.languageTag(), isNull);
    });

    test('the language and the goal do not overwrite each other', () async {
      // Both live in the one row, so each setter is an upsert over the same
      // primary key. A setter that wrote a whole companion rather than one
      // column would silently clear the other.
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = PreferencesStore(db);

      await store.setPracticeGoal(const PracticeGoal(4));
      await store.setLanguageTag('nl');

      expect(await store.practiceGoal(), const PracticeGoal(4),
          reason: 'setting the language must not clear the aim');
      expect(await store.languageTag(), 'nl');

      await store.setPracticeGoal(const PracticeGoal(5));
      expect(await store.languageTag(), 'nl',
          reason: 'and setting the aim must not clear the language');
    });

    test('setting it twice leaves one row, not two', () async {
      // The reason the primary key is a constant. A settings table that can
      // hold two rows eventually holds two, and then "which is live" has no
      // answer.
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = PreferencesStore(db);
      await store.setPracticeGoal(const PracticeGoal(3));
      await store.setPracticeGoal(const PracticeGoal(6));
      expect(await db.select(db.preferences).get(), hasLength(1));
      expect(await store.practiceGoal(), const PracticeGoal(6));
    });

    test('clearing keeps the row so the choice is remembered', () async {
      // "Somebody turned the aim off" and "nobody has been to this screen"
      // are different states, and only the second may ever prompt.
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = PreferencesStore(db);
      await store.setPracticeGoal(const PracticeGoal(4));
      await store.setPracticeGoal(null);
      expect(await store.practiceGoal(), isNull);
      expect(await db.select(db.preferences).get(), hasLength(1));
    });

    test('a value outside the range reads back as no goal', () async {
      // Written past the store, as a hand-edited database would be.
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db.customStatement(
          'INSERT INTO preferences (id, practice_days_per_week) '
          'VALUES (0, 99)');
      expect(await PreferencesStore(db).practiceGoal(), isNull);
    });
  });

  group('dashboardSettings', () {
    // Four fields of one singleton row were fetched by four accessors, each
    // running its own `where id = singleton` select — four sequential
    // round-trips to drift's background isolate to build one frame.
    //
    // These assert the *values* rather than the query count, because the
    // count is not observable from here and the values are what a wrong
    // consolidation would get wrong: reading four fields off one row is
    // exactly where a mis-mapped field goes unnoticed.

    late AppDatabase db;
    late PreferencesStore prefs;
    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      prefs = PreferencesStore(db);
    });
    tearDown(() => db.close());

    test('agrees with the single-field accessors it replaces', () async {
      await prefs.setPracticeGoal(PracticeGoal.fromStored(4));
      await prefs.setEarnQuestions(20);
      await prefs.setEarnMinutes(25);
      await prefs.setNestwatchPairing(authority: 'pc:8443', fingerprint: 'ab');

      final settings = await prefs.dashboardSettings();

      expect(settings.goal, await prefs.practiceGoal());
      expect(settings.earnQuestions, await prefs.earnQuestions());
      expect(settings.earnMinutes, await prefs.earnMinutes());
      expect(settings.nestwatchLinked, await prefs.nestwatchPairing() != null);
    });

    test('an untouched store reads as nothing set, not as zero', () async {
      final settings = await prefs.dashboardSettings();

      expect(settings.goal, isNull);
      expect(settings.earnQuestions, isNull);
      expect(settings.earnMinutes, isNull);
      expect(settings.nestwatchLinked, isFalse);
    });

    test('an authority without a pin is not linked', () async {
      // The rule `nestwatchPairing` applies, restated here because this
      // method derives the boolean itself rather than calling it: an
      // authority without a fingerprint would mean connecting unpinned.
      await prefs.setNestwatchPairing(authority: 'pc:8443', fingerprint: 'ab');
      await prefs.setNestwatchPairing(authority: null, fingerprint: null);

      final settings = await prefs.dashboardSettings();
      expect(settings.nestwatchLinked, isFalse);
    });
  });

}
