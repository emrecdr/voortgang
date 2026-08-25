import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/api/studygo_client.dart';
import 'package:studygo_tracker/store/database.dart';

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
}
