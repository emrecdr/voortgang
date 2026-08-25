import 'dart:convert';

// Prefixed because [Snapshots] has a column called `sha256` too, and an
// unprefixed `sha256.convert(...)` inside this library would read as if it
// were referring to that column.
import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/drift.dart';
import 'package:drift/extensions/json1.dart';
import 'package:drift/native.dart';

import '../api/studygo_client.dart';

part 'database.g.dart';

/// Deduplicated response bodies. One row per distinct (endpoint, body).
///
/// [raw] is written once and never updated, by anything, ever. Every later
/// phase — parsing, metrics, charts — is a *derivation* of this column, so if
/// one of them reads StudyGo's payload wrongly the evidence needed to redo it
/// is still on disk. That guarantee is the whole point of the table and is
/// worth nothing the moment some code path starts rewriting rows.
///
/// Deduplication is by content, not by time: polling the same topic hourly
/// while the student does not practise stores one body, not twenty-four.
/// What each poll *did* establish — that the topic was unchanged at that
/// moment — lives in [Observations].
class Snapshots extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get endpoint => text()();
  TextColumn get sha256 => text()();
  TextColumn get raw => text()(); // never modified
  DateTimeColumn get firstFetchedAt => dateTime()();

  /// Projections of the raw JSON, not copies of it. Null for endpoints that
  /// do not carry the field, which is most of them. Changing what is
  /// extracted re-projects all history — see spec section 5.2.
  ///
  /// The `json_valid` guard is not defensive decoration. `json_extract`
  /// *raises* `malformed JSON` rather than returning null when handed a
  /// non-JSON string, and sqlite evaluates a generated column during INSERT
  /// even when the column is VIRTUAL. An unguarded projection therefore makes
  /// it impossible to insert a body that is not JSON — which is precisely the
  /// HTML error page a 401 returns, the one response this store is most
  /// required to keep. Confirmed against sqlite 3.51 on 2026-08-25: both the
  /// STORED and the VIRTUAL form fail the insert outright.
  TextColumn get topicLastPracticedAt => text()
      .nullable()
      .generatedAs(_jsonOrNull(raw, r'$.topic.last_practiced_at'))();
  TextColumn get exerciseFinishedAt =>
      text().nullable().generatedAs(_jsonOrNull(raw, r'$.exercise.finished_at'))();

  @override
  List<Set<Column>> get uniqueKeys => [
        // Keyed on the pair, not on the hash alone: two different topics that
        // both currently return `[]` are two facts about two topics.
        {endpoint, sha256},
      ];
}

/// Append-only log of every fetch, including ones that changed nothing.
/// A topic whose body changed between two observations was practised in
/// between; this table is what makes that recoverable.
///
/// Rows are recorded for failures too. A 401 is evidence about when the
/// session expired and a 500 is evidence about when StudyGo was down; both
/// are answers to "why is there no data for that week", and discarding them
/// would turn a knowable gap into an unexplained one.
class Observations extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get snapshotId => integer().references(Snapshots, #id)();
  IntColumn get statusCode => integer()();
  DateTimeColumn get fetchedAt => dateTime()();
}

/// Drives incremental sync: what we already know about each topic.
///
/// The one mutable table in this database, and deliberately so. Everything in
/// [Snapshots] and [Observations] is evidence and is never rewritten; this is
/// a *bookmark*, holding no facts of its own that the snapshots do not already
/// contain. Losing the whole table costs one expensive backfill, not one byte
/// of history — which is exactly why it is safe for it to be the mutable one.
///
/// [lastTouched] is epoch **seconds**, copied verbatim from
/// `recent_items[].last_touched.timestamp` rather than converted to a
/// [DateTime]. The comparison sync makes is "is the number StudyGo is showing
/// me now larger than the one it showed me last time", and doing that on the
/// integers they sent removes every timezone and precision question from the
/// most important decision in the traversal.
///
/// A row appears only after a topic *and* everything reachable from it were
/// fetched successfully. A half-finished topic simply has no bookmark, so the
/// next sync redoes it — see `SyncService`.
class TopicStates extends Table {
  IntColumn get topicId => integer()();
  IntColumn get lastTouched => integer()(); // epoch seconds, from recent_items
  DateTimeColumn get lastSyncedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {topicId};
}

/// `json_extract(source, path)`, yielding null instead of raising when
/// [source] does not hold JSON. See [Snapshots.topicLastPracticedAt] for why
/// the guard is load-bearing.
///
/// `CASE WHEN` rather than `iif` because drift models the former directly,
/// and both short-circuit in sqlite, so the extract never runs on a body that
/// would make it throw.
Expression<String> _jsonOrNull(Expression<String> source, String path) =>
    CaseWhenExpression(cases: [
      CaseWhen(
        FunctionCallExpression<bool>('json_valid', [source]),
        then: source.jsonExtract<String>(path),
      ),
    ]);

@DriftDatabase(tables: [Snapshots, Observations, TopicStates])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// In-memory database. Still exercises the native library, so it is a
  /// genuine linkage test while needing no filesystem or path_provider.
  AppDatabase.memory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 2;

  /// v1 → v2 adds [TopicStates].
  ///
  /// No v1 database has ever reached a disk — every opener so far is
  /// `AppDatabase.memory()` — so this migration has nothing to run against
  /// today. It is written anyway because the alternative is a bare version
  /// bump that works only for as long as that stays true, and the first
  /// on-disk database will be opened by Task 7, not by a test that would
  /// catch the omission.
  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, from, to) async {
          if (from < 2) await m.createTable(topicStates);
        },
      );
}

/// Writes responses into [Snapshots] and [Observations], and reads them back.
///
/// Every method here is append-or-read. There is deliberately no `update` and
/// no `delete`: see the note on [Snapshots].
class SnapshotStore {
  final AppDatabase _db;

  SnapshotStore(this._db);

  /// Persists [response] and returns the id of the snapshot holding its body.
  ///
  /// Two writes in one transaction because the pair is one fact. A snapshot
  /// with no observation claims a body was never fetched, and an observation
  /// with no snapshot points at nothing; a crash between the two inserts must
  /// not be able to leave either behind.
  ///
  /// The response is stored whatever its status code. A non-2xx body is data
  /// about the session or the service, not an error to swallow.
  Future<int> record(RawResponse response) {
    final digest = crypto.sha256.convert(utf8.encode(response.body)).toString();

    return _db.transaction(() async {
      // Looked up rather than relying on the unique index and an upsert,
      // because an upsert that touched an existing row would rewrite `raw`
      // and `firstFetchedAt` — exactly what this table promises never happens.
      final existing = await (_db.select(_db.snapshots)
            ..where((s) =>
                s.endpoint.equals(response.endpoint) & s.sha256.equals(digest))
            ..limit(1))
          .getSingleOrNull();

      final snapshotId = existing?.id ??
          await _db.into(_db.snapshots).insert(SnapshotsCompanion.insert(
                endpoint: response.endpoint,
                sha256: digest,
                raw: response.body,
                firstFetchedAt: response.fetchedAt,
              ));

      await _db.into(_db.observations).insert(ObservationsCompanion.insert(
            snapshotId: snapshotId,
            statusCode: response.statusCode,
            fetchedAt: response.fetchedAt,
          ));

      return snapshotId;
    });
  }

  /// The body [endpoint] returned when it was last fetched, or null if it
  /// never was.
  ///
  /// Ordered by *observation*, not by snapshot. If a topic went A → B → A,
  /// the newest snapshot is B but what the endpoint currently serves is A,
  /// and callers deciding whether something changed need the latter.
  Future<Snapshot?> latestFor(String endpoint) {
    return (_selectObservationsOf(endpoint)
          ..orderBy([
            OrderingTerm.desc(_db.observations.fetchedAt),
            // A DateTimeColumn is stored as unix seconds, so a backfill
            // recording several responses inside one second produces ties.
            // Ids are handed out in insertion order, which is observation
            // order, so they break the tie the way the clock would have.
            OrderingTerm.desc(_db.observations.id),
          ])
          ..limit(1))
        .map((row) => row.readTable(_db.snapshots))
        .getSingleOrNull();
  }

  /// Whether [endpoint] has ever returned a 2xx that was stored.
  ///
  /// Distinct from `latestFor(endpoint) != null`, and the distinction is the
  /// point. [record] stores failures too, so "we have a row for this URL" is
  /// true the moment a 500 comes back — and a caller using that as its
  /// "already have it" test would never retry anything that failed once.
  /// Sync asks this question about exercise endpoints, which are immutable
  /// once written and therefore fetched exactly once *successfully*, however
  /// many times they were attempted.
  Future<bool> hasSuccessfulObservationOf(String endpoint) async {
    final row = await (_selectObservationsOf(endpoint)
          ..where(_db.observations.statusCode.isBetweenValues(200, 299))
          ..limit(1))
        .getSingleOrNull();
    return row != null;
  }

  /// Every fetch of [endpoint], oldest first — including the ones that
  /// changed nothing, which is what makes repeat practice recoverable.
  Future<List<Observation>> observationsFor(String endpoint) {
    return (_selectObservationsOf(endpoint)
          ..orderBy([
            OrderingTerm.asc(_db.observations.fetchedAt),
            OrderingTerm.asc(_db.observations.id),
          ]))
        .map((row) => row.readTable(_db.observations))
        .get();
  }

  /// Observations joined to their snapshot, filtered to one endpoint.
  ///
  /// The endpoint lives on the snapshot rather than the observation, so
  /// neither read can filter without this join.
  JoinedSelectStatement<HasResultSet, dynamic> _selectObservationsOf(
    String endpoint,
  ) {
    return _db.select(_db.observations).join([
      innerJoin(
        _db.snapshots,
        _db.snapshots.id.equalsExp(_db.observations.snapshotId),
      ),
    ])
      ..where(_db.snapshots.endpoint.equals(endpoint));
  }
}

/// Reads and writes the [TopicStates] bookmarks that make sync incremental.
///
/// Deliberately not a method on [SnapshotStore]. That class documents itself
/// as append-or-read with no update and no delete, and this one exists to
/// overwrite a row every time a topic is re-synced. Bolting a mutating writer
/// onto the store whose entire value proposition is immutability would make
/// that promise unverifiable by reading the class.
class TopicStateStore {
  final AppDatabase _db;

  TopicStateStore(this._db);

  /// Every bookmark, as topic id → the `last_touched` we last completed.
  ///
  /// Returned whole rather than queried per topic: a `recent_items` page is
  /// tens of entries and the table is bounded by the account's topic count,
  /// so one read beats N round-trips through the same connection.
  Future<Map<int, int>> lastTouchedByTopic() async {
    final rows = await _db.select(_db.topicStates).get();
    return {for (final row in rows) row.topicId: row.lastTouched};
  }

  /// Records that [topicId] is fully synced as of [lastTouched].
  ///
  /// Called only once everything reachable from the topic has been stored, so
  /// the presence of a row means "nothing left to fetch here", not merely
  /// "the topic body arrived".
  Future<void> markSynced(int topicId, int lastTouched, DateTime at) {
    return _db.into(_db.topicStates).insertOnConflictUpdate(
          TopicStatesCompanion.insert(
            topicId: Value(topicId),
            lastTouched: lastTouched,
            lastSyncedAt: at,
          ),
        );
  }
}
