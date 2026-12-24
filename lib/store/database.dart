import 'dart:convert';

// Prefixed because [Snapshots] has a column called `sha256` too, and an
// unprefixed `sha256.convert(...)` inside this library would read as if it
// were referring to that column.
import 'package:crypto/crypto.dart' as crypto;

import 'package:drift/drift.dart';

import 'package:drift/extensions/json1.dart';
import 'package:drift/isolate.dart';
import 'package:drift/native.dart';

import '../api/endpoints.dart';
import '../api/studygo_client.dart';
import '../metrics/goal.dart';
import '../metrics/time_buckets.dart';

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
///
/// Indexed by snapshot because sync asks for one endpoint's observations once
/// per listed topic and twice per exercise of a parent topic, and every one of
/// those read the whole log. Measured on a made-up school year of hourly syncs:
/// 1.3 to 2.4 s of a sync with no news, and 0.06 s with the index.
@TableIndex(name: 'observations_snapshot', columns: {#snapshotId})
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

/// Typed events derived from [Snapshots], one row per event.
///
/// **This table is derived data and is therefore disposable.** Everything in
/// it can be rebuilt by reparsing [Snapshots.raw], which is exactly what
/// `ParserService.replayAll()` does and exactly what spec §5.1 promises: a
/// parser bug is fixable retroactively across all history rather than baked
/// into the past forever. Nothing may ever be stored *only* here.
///
/// ## Why one table with a discriminator rather than one table per event type
///
/// Six typed tables would give typed columns and a foreign key per id, and
/// they were rejected for three reasons that all come from what Phase 4
/// actually does with this data.
///
/// - Phase 4's headline metrics do not respect type boundaries. "Practised
///   today" and "streak" are defined over *any* activity event, so the query
///   underneath them is a date-range scan across the whole event stream. Over
///   six tables that is a six-way UNION that has to be rewritten every time a
///   seventh event type appears; over one table it is one indexed range scan.
/// - A seventh event type is a migration here and six-plus-one migrations
///   there. `events.dart` is a sealed hierarchy precisely so that adding a
///   type is a compile error everywhere it matters — the schema should not be
///   the one place it is also a schema change.
/// - Phase 4 is specified as *pure functions over events*, which means it
///   reads events into memory and computes there. The database's job is to
///   select the right rows, not to compute over their fields, so per-field
///   columns would buy query power nobody is going to use.
///
/// ## What [payload] is, and what the other columns are not
///
/// [payload] is the event, JSON-encoded, and it is the only authority. The
/// columns beside it are *projections* promoted out of it so that the two
/// selections Phase 4 needs — a date range and a subject — are index seeks
/// rather than a scan that decodes every row. They are lossy on purpose: a
/// `DateTimeColumn` is unix **seconds** in local time, so a promoted
/// timestamp has lost its sub-second part and its UTC flag, while the copy
/// inside [payload] has not. Anything comparing instants must read the
/// payload; the columns are for narrowing, and `ParsedEventStore.eventsInRange`
/// widens its bounds by a second so that narrowing can never *drop* a match.
///
/// The projections are written from Dart rather than declared as generated
/// columns like [Snapshots.topicLastPracticedAt], because a generated column
/// would extract an ISO-8601 *string* out of the JSON while drift reads a
/// `DateTimeColumn` as an integer — the column would be unreadable through
/// its own accessor. The generated-column trick fits a foreign payload whose
/// shape we do not control; here we write the payload, so we write the
/// projection too.
@UseRowClass(ParsedEventRow)
@TableIndex(name: 'parsed_events_occurred_at', columns: {#occurredAt})
@TableIndex(name: 'parsed_events_subject', columns: {#subjectId})
@TableIndex(name: 'parsed_events_snapshot', columns: {#snapshotId})
class ParsedEvents extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// The snapshot this event was read out of. **This is what makes replay
  /// possible** — without it a reparse cannot find its input, and an event
  /// that cannot be traced to a body is an assertion with no evidence behind
  /// it.
  IntColumn get snapshotId => integer().references(Snapshots, #id)();

  /// The parser version that produced this row. Rows of another version are
  /// stale by definition; see [SnapshotParses] for the invariant that keeps
  /// this table single-versioned and why mixing two would be worse than
  /// useless.
  IntColumn get parserVersion => integer()();

  /// Which subtype of `StudyGoEvent` [payload] holds, as the name of the
  /// codec's enum case — `exerciseAttempt`, `questionOutcome`, and so on.
  ///
  /// These strings are an on-disk format. Renaming one without a replay
  /// leaves rows nothing can decode, which is why the codec's test pins the
  /// exact set rather than deriving it.
  TextColumn get type => text()();

  /// The event's *own* time, where the event has one: an attempt's
  /// `finishedAt`, a topic's `lastPracticedAt`, a lesson's `startTime`.
  ///
  /// Null is not "unknown", it is "this kind of event describes no moment" —
  /// a streak count and a practice suggestion happened at no particular time,
  /// and a question outcome's time belongs to the attempt that contains it.
  /// Flattening those into `observedAt` would let a Phase 4 day bucket count
  /// the fetch as if it were the practice.
  DateTimeColumn get occurredAt => dateTime().nullable()();

  /// The subject this event belongs to, where it names one.
  ///
  /// **Null does not mean "no subject".** `QuestionOutcome` carries no subject
  /// id at all — its subject is its exercise's — so a query that filtered on
  /// this column alone would silently exclude every answered question from a
  /// per-subject accuracy figure. The column narrows; it does not classify.
  IntColumn get subjectId => integer().nullable()();

  /// The whole event as JSON. The authority for every field, including the
  /// ones promoted above.
  TextColumn get payload => text()();
}

/// Everything a parse met and could not turn into an event.
///
/// Recorded and versioned for the same reason the events are. A snapshot that
/// failed at version 1 must be retried at version 2, because the bump may be
/// precisely the fix for it; a service that remembered "this one is broken"
/// without remembering *which parser* thought so would make its own fix
/// unreachable.
///
/// [endpoint] duplicates the snapshot's, deliberately. It is the value the
/// parser recorded in its `ParseFailure`, and keeping it means the debug
/// screen can list failures without a join. Neither form can carry a
/// credential: StudyGo authenticates by header.
///
/// No column ever holds a value from the payload — see `ParseFailure`, whose
/// three fields these mirror exactly.
///
/// Renamed away from drift's default `ParseFailure` because that is the name
/// of the parser's own in-memory failure type, and `parser_service.dart` has
/// to hold both at once: one is what a parser returned, the other is what was
/// written down about it.
@DataClassName('StoredParseFailure')
class ParseFailures extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get snapshotId => integer().references(Snapshots, #id)();
  IntColumn get parserVersion => integer()();
  TextColumn get endpoint => text()();
  TextColumn get path => text()();
  TextColumn get reason => text()();
}

/// One row per (snapshot, parser version): proof that this snapshot was looked
/// at by this parser.
///
/// The table exists because "has this been parsed" cannot be answered from
/// [ParsedEvents]. A snapshot that legitimately yields nothing — an empty
/// `to_practice` array, a `recent_items` body nobody parses, a body that never
/// came back 2xx — produces no event and no failure, and without a row here
/// `parseNew()` would reparse it on every single run. Idempotency is this
/// table.
///
/// It is also the retry mechanism, for free. `parseNew()` looks for snapshots
/// with no row *at the current version*, so bumping the version makes every
/// row stale and every snapshot unparsed again, failures included. No separate
/// invalidation step, and nothing to forget.
///
/// **Invariant: all three derived tables hold exactly one parser version at a
/// time.** `ParserService` maintains it by rebuilding rather than accumulating
/// when the version changes. Keeping several versions would mean every Phase 4
/// query needed a version filter, and a query that forgot one would not fail —
/// it would double-count, quietly, which is the failure mode this whole design
/// exists to avoid.
class SnapshotParses extends Table {
  IntColumn get snapshotId => integer().references(Snapshots, #id)();
  IntColumn get parserVersion => integer()();
  DateTimeColumn get parsedAt => dateTime()();
  IntColumn get eventCount => integer()();
  IntColumn get failureCount => integer()();

  @override
  Set<Column> get primaryKey => {snapshotId, parserVersion};
}

/// The day of a test at school, one per chapter, as a parent entered it.
///
/// A decision like [Preferences], in a table of its own because there can be
/// several. The chapter's name is not here: the events have it.
class TestDates extends Table {
  IntColumn get chapterId => integer()();

  /// The local day, `yyyy-mm-dd`.
  TextColumn get day => text()();

  @override
  Set<Column> get primaryKey => {chapterId};
}

/// How the last sync ended.
///
/// On disk because the app can be quit in the middle of one. What had arrived
/// by then looks like any other answer, so the next launch took the numbers
/// for fresh ones and did not ask again until they had grown old.
enum LastSync {
  /// It began and never reported back.
  started,

  /// It reported back without everything.
  incomplete,

  /// StudyGo could not be reached, or stopped answering.
  unreachable,

  /// It got everything, and what it got was read.
  complete,
}

/// What the user chose, as opposed to what StudyGo said.
///
/// With [TestDates], the only table here that is not a record of an
/// observation, and the only one that is updated in place. Everything else in
/// this file is append-only because it is evidence and evidence does not
/// change; a preference is a decision, and a decision that could not be
/// changed would not be one.
///
/// **A settings file was the alternative and was not taken.** Preferences are
/// not relational and a JSON file beside the database would need no
/// migration, which is the strongest argument for it: a migration touches the
/// one file in this project that cannot be re-fetched. Against that, a second
/// persistence mechanism is a second thing to open, a second failure mode on
/// launch, and a second place to look — and the migration machinery here is
/// already exercised by a test that builds a real old database and upgrades
/// it. One mechanism won.
///
/// Exactly one row, enforced by a constant primary key rather than by
/// convention. A settings table that can hold two rows will eventually hold
/// two rows, and then the question of which one is live has no answer.
@DataClassName('Preference')
class Preferences extends Table {
  /// Always [Preferences.singletonId].
  IntColumn get id => integer()();

  /// Days per week the child is meant to practise, or null for no goal.
  ///
  /// Nullable rather than zero-for-none: zero days is not a goal anybody set,
  /// and storing the absence of a goal as a number invites arithmetic on it.
  /// The range is validated on the way out by `PracticeGoal.fromStored`, not
  /// by a constraint here — a database edited by hand should yield "no goal"
  /// rather than a crash on launch.
  IntColumn get practiceDaysPerWeek => integer().nullable()();

  /// The language the interface is in, as a BCP-47 tag, or null to follow the
  /// device.
  ///
  /// Null is the default and means "whatever the device says", which on a
  /// Dutch machine means Dutch. It is stored as a tag rather than as an enum
  /// so that adding a third language is an ARB file and a menu entry rather
  /// than a migration.
  ///
  /// Validated on the way out rather than here, for the same reason
  /// `practiceDaysPerWeek` is: a tag this build does not support should read
  /// back as "follow the device" rather than crash a launch.
  TextColumn get languageTag => text().nullable()();

  /// Where the household's Nestwatch answers, as `host:port`, or null when
  /// this app has never been paired with one.
  ///
  /// Stored beside the goal rather than in the keystore because it is not a
  /// secret — it is the same address every device on the LAN can see — and a
  /// preferences row is readable by the settings dialog without a keystore
  /// round-trip. The thing that *is* a secret, the session cookie the pairing
  /// produced, lives in the keystore under [DatabaseKeyStore]'s neighbour and
  /// never here.
  TextColumn get nestwatchAuthority => text().nullable()();

  /// The SHA-256 of Nestwatch's certificate, uppercase hex colon-separated —
  /// byte-identical to what `nestwatch install` prints and the pairing QR
  /// carries, so there is one spelling of a fingerprint across both projects.
  ///
  /// Null exactly when [nestwatchAuthority] is null: an authority without a
  /// pin would mean connecting unpinned, which the client refuses to do.
  TextColumn get nestwatchFingerprint => text().nullable()();

  /// Questions that must be honestly practised today before bonus time is
  /// pushed, or null for the default. "Honestly" is the pace floor in
  /// `nestwatch/earned.dart`, not a raw count — a raw count is a minute of
  /// clicking.
  IntColumn get earnQuestions => integer().nullable()();

  /// Bonus minutes one crossed threshold is worth, or null for the default.
  IntColumn get earnMinutes => integer().nullable()();

  /// The local day (`yyyy-mm-dd`) a grant last succeeded, or null.
  ///
  /// The *server's* once-per-day latch is the authority; this is what lets
  /// the app skip a doomed push and tell the parent "already granted today"
  /// without a network round-trip.
  TextColumn get earnGrantedOn => text().nullable()();

  /// How the last sync ended, as a [LastSync] name, or null before the first.
  TextColumn get lastSync => text().nullable()();

  /// The id of the one row.
  static const int singletonId = 0;

  @override
  Set<Column> get primaryKey => {id};
}

/// A [ParsedEvents] row, with a `toString` that will not read a child's
/// answers out loud.
///
/// The only reason this class is hand-written instead of generated. Drift's
/// generated data classes print every column, and [ParsedEvents.payload]
/// holds, among other things, the free text a child typed into an exercise.
/// `QuestionOutcome.toString()` already redacts exactly that, for exactly this
/// reason — a `toString` ends up in a log line, a crash report or a pasted bug
/// thread — and a row class that printed the same text would reintroduce it
/// one layer down, on the paths nobody reads.
///
/// The answers are still *stored*: they are the difference between a units
/// slip and a misunderstanding, which is the whole point of collecting them.
/// Storing and printing are different acts.
class ParsedEventRow {
  final int id;
  final int snapshotId;
  final int parserVersion;
  final String type;
  final DateTime? occurredAt;
  final int? subjectId;
  final String payload;

  const ParsedEventRow({
    required this.id,
    required this.snapshotId,
    required this.parserVersion,
    required this.type,
    required this.occurredAt,
    required this.subjectId,
    required this.payload,
  });

  @override
  String toString() => 'ParsedEventRow(id: $id, snapshotId: $snapshotId, '
      'parserVersion: $parserVersion, type: $type, occurredAt: $occurredAt, '
      'subjectId: $subjectId, payload redacted)';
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
        _isJson(source),
        then: source.jsonExtract<String>(path),
      ),
    ]);

Expression<bool> _isJson(Expression<String> source) =>
    FunctionCallExpression<bool>('json_valid', [source]);

/// Whether [source] is JSON with an object or a list under [key].
///
/// Guarded as [_jsonOrNull] is, and for its reason.
Expression<bool> _holds(Expression<String> source, String key) =>
    CaseWhenExpression<bool>(
      cases: [
        CaseWhen(
          _isJson(source),
          then: FunctionCallExpression<String>(
              'json_type', [source, Constant('\$.$key')]).isIn(
              const ['object', 'array']),
        ),
      ],
      orElse: const Constant(false),
    );

@DriftDatabase(tables: [
  Snapshots,
  Observations,
  TopicStates,
  ParsedEvents,
  ParseFailures,
  SnapshotParses,
  Preferences,
  TestDates,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// In-memory database. Still exercises the native library, so it is a
  /// genuine linkage test while needing no filesystem or path_provider.
  AppDatabase.memory() : super(NativeDatabase.memory());

  /// The layout this build reads and writes.
  static const int currentSchema = 7;

  @override
  int get schemaVersion => currentSchema;

  /// Whether this connection already lives on a drift isolate: true of the
  /// store `openAppDatabaseAt` opens, false of an in-memory one.
  ///
  /// The question to ask before `computeWithDatabase`. On such a connection
  /// the short-lived isolate talks to that isolate directly; on any other,
  /// drift starts a server *here* and every statement goes through the
  /// calling isolate after all. And fake time cannot wait for an isolate, so
  /// the in-memory stores every widget test uses have to answer no.
  Future<bool> get hasOwnIsolate async =>
      (await connection.connectionData) is DriftIsolate;

  /// v1 → v2 adds [TopicStates]. v2 → v3 adds the three derived tables.
  /// v3 → v4 adds [Preferences]. v4 → v5 adds its language column, v5 → v6
  /// what Nestwatch needs, v6 → v7 how the last sync ended and an index.
  ///
  /// No v1 database ever reached a disk — every opener up to Task 7 was
  /// `AppDatabase.memory()` — so that step still has nothing to run against.
  /// It is kept anyway because the alternative is a bare version bump that
  /// works only for as long as that stays true.
  ///
  /// The v3 step is different: Task 7 opens a real file, so by the time
  /// anyone runs this there will be a v2 database on a disk with a history in
  /// it that cannot be re-fetched. `test/parser/parser_service_test.dart`
  /// therefore builds an actual v2 database from v2 DDL, upgrades it, and
  /// asserts both that the old rows survived and that the upgraded schema is
  /// identical to a fresh one — including the indexes, which `createTable`
  /// does not create and which a migration is very easy to forget.
  /// Two pragmas that have to be issued per connection, and were not.
  ///
  /// **Foreign keys.** Four tables here declare `references(Snapshots, #id)`.
  /// sqlite parses those, stores them in the schema, and enforces none of
  /// them unless `foreign_keys` is on — and it is off by default, per
  /// connection, every time. drift does not turn it on for you: the only
  /// occurrences in the whole package are in its migrator, which saves the
  /// setting, forces it off while tables are recreated, and restores whatever
  /// it found. Since nothing here ever turned it on, what it restored was off.
  ///
  /// Measured on the real store before this existed, then exercised both
  /// ways rather than reasoned about:
  ///
  /// ```
  /// pragma foreign_keys;                        -> 0
  /// insert into parsed_events(snapshot_id, …)
  ///   values (999999999, …);                    -> accepted
  /// pragma foreign_keys = ON;
  /// insert … values (888888888, …);             -> FOREIGN KEY constraint failed
  /// ```
  ///
  /// So the constraint was a claim in the schema that was not true at
  /// runtime, which is the defect class the guards in `test/` exist for. The
  /// exposure was never large — the store is append-only, has no `update` and
  /// no `delete`, and `pragma foreign_key_check` on the live file came back
  /// empty — but "nothing has violated it yet" is not the same property as
  /// "it cannot be violated", and only one of those is worth having written
  /// down in the schema.
  ///
  /// [beforeOpen] rather than [MigrationStrategy.onUpgrade] because it is per connection, not
  /// per version: a database that needs no migration still opens with the
  /// pragma off. It runs after any migration, which is the order drift's own
  /// documentation asks for — the migrator needs foreign keys down while it
  /// recreates tables, and would fight anything that turned them on earlier.
  ///
  /// **WAL.** The store was in `delete` mode, where a writer blocks readers.
  /// That costs nothing at the four-request steady state and quite a lot
  /// during a first backfill: minutes of sustained writing, while the
  /// dashboard reads `allEvents()` and a parent watches an elapsed counter to
  /// decide whether the app has hung. WAL also survives a mid-write kill
  /// better, which matters for the one table this project treats as
  /// irreplaceable. Its cost is two sidecar files, which
  /// [databaseBytesOnDisk] already anticipates and sums.
  ///
  /// Both are issued through `customStatement` rather than a `setup` callback
  /// because `setup` runs on the background isolate and has to be
  /// transferable; these do not need to be, and belong with the migration
  /// they are ordered against.
  @override
  MigrationStrategy get migration => MigrationStrategy(
        beforeOpen: (details) async {
          // Order matters between these two only in that neither may sit
          // inside a transaction. `customStatement` issues them directly.
          await customStatement('pragma foreign_keys = ON;');
          await customStatement('pragma journal_mode = WAL;');
          // Wait for a lock rather than failing on it. sqlite's default
          // `busy_timeout` is **zero**: a second connection touching this
          // file returns `SQLITE_BUSY` immediately rather than waiting the
          // few milliseconds the first one needs to finish.
          //
          // That matters because the failure does not degrade gracefully.
          // `SnapshotStore.record` sits outside the try that wraps the fetch,
          // and `sync()` catches only its own two sentinels, so a busy error
          // unwinds past `_traverse` entirely and `draft.build()` never runs
          // — no report at all, where a StudyGo 500 would have produced a
          // partial one. A local hiccup degraded worse than a remote failure.
          //
          // Five seconds is far longer than any write here takes and far
          // shorter than a person's patience. It cannot mask a real deadlock:
          // nothing in this app holds a write transaction open across an
          // await, so a lock that outlives this is a second process, which is
          // the case the wait exists for.
          await customStatement('pragma busy_timeout = 5000;');
        },
        onUpgrade: (m, from, to) async {
          // drift calls this for a lower version too, and stamps the file with
          // it afterwards. The newer build then ran steps the file already had
          // and could never open it again.
          if (from > to) throw const StoreFromNewerVersion();
          if (from < 2) await m.createTable(topicStates);
          if (from < 3) {
            await m.createTable(parsedEvents);
            await m.createTable(parseFailures);
            await m.createTable(snapshotParses);
            await m.createIndex(parsedEventsOccurredAt);
            await m.createIndex(parsedEventsSubject);
            await m.createIndex(parsedEventsSnapshot);
          }
          // v4 adds one table and touches nothing that exists, so the
          // irreplaceable half of this file cannot be affected by it. The
          // step is still covered by the migration test, because "cannot be
          // affected" is a claim and the test is what makes it one.
          if (from < 4) await m.createTable(preferences);
          // **`from >= 4`, not just `from < 5`.** `createTable` emits
          // *today's* definition, so a database coming from v3 has just been
          // given a `preferences` table that already has this column — and
          // adding it again is `duplicate column name`. Only a database that
          // already had the v4 table needs the v5 column.
          //
          // The existing v3 → v4 test caught this on the first run, which is
          // the whole reason it builds a real old database rather than
          // asserting that today equals today.
          //
          // Either way the irreplaceable half is untouched: this adds one
          // nullable column to the settings table. A null language means
          // "follow the device", which is what every existing row reads back
          // as.
          if (from >= 4 && from < 5) {
            await m.addColumn(preferences, preferences.languageTag);
          }
          // Same guard shape as v5, same reason: a database arriving from
          // v3 was just handed today's table and already has these. All
          // five are nullable, and null means what an unpaired install
          // means everywhere else — no Nestwatch, default thresholds,
          // nothing granted yet.
          if (from >= 4 && from < 6) {
            await m.addColumn(preferences, preferences.nestwatchAuthority);
            await m.addColumn(preferences, preferences.nestwatchFingerprint);
            await m.addColumn(preferences, preferences.earnQuestions);
            await m.addColumn(preferences, preferences.earnMinutes);
            await m.addColumn(preferences, preferences.earnGrantedOn);
          }
          if (from >= 4 && from < 7) {
            await m.addColumn(preferences, preferences.lastSync);
          }
          if (from < 7) await m.createTable(testDates);
          // On a table every version has had.
          if (from < 7) await m.createIndex(observationsSnapshot);
        },
      );
}

/// The store was written by a newer version of this app.
///
/// Its own type because its remedy is its own: nothing is wrong with the file,
/// and the newer version opens it. Deleting it — the way out of a store that
/// cannot be read — would lose the history for nothing.
final class StoreFromNewerVersion implements Exception {
  const StoreFromNewerVersion();

  @override
  String toString() => 'StoreFromNewerVersion';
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

  /// When this app last fetched anything from StudyGo, or null if it never
  /// has.
  ///
  /// **The cheapest honest answer to "is the store worth refreshing".** It
  /// reads one column and decodes nothing, where the freshness the header
  /// shows is derived from every event's `observedAt` — which lives inside
  /// the payload JSON and so cannot be reached without decoding the whole
  /// table. On the launch path that difference is the whole point. It is
  /// still a scan of that column: `fetched_at` has no index, and the table
  /// grows by a few rows a sync.
  ///
  /// Observations rather than snapshots, for the reason [latestFor] gives:
  /// a fetch that found nothing new writes an observation and no snapshot,
  /// and it is still a fetch. Asking snapshots would report a store as stale
  /// precisely because nothing had changed in it.
  ///
  /// **Failures count.** A run StudyGo answered with a 401 is a fetch too —
  /// [record] stores it, and this reads it — so a refused session makes the
  /// store *fresh*, not stale. That is what keeps the launch-and-resume rule
  /// at one request an hour against a dead token rather than one per app
  /// switch; narrowing this to successful observations would turn it into
  /// the hammer `SyncService` stops within a run. `composition_root_test`
  /// pins the composed behaviour.
  ///
  /// Null means the store has never been synced, which is a different state
  /// from "synced long ago" and the caller must not collapse the two: the
  /// first sync is a backfill of about a hundred requests, and starting one
  /// because somebody opened the app is not the same bargain as topping up
  /// four.
  Future<DateTime?> lastFetchedAt() async {
    final newest = _db.observations.fetchedAt.max();
    final row = await (_db.selectOnly(_db.observations)..addColumns([newest]))
        .getSingleOrNull();
    return row?.read(newest);
  }

  /// When StudyGo last sent the list of practice, or null if it never has.
  ///
  /// What the header ages and what makes a day a checked one, where
  /// [lastFetchedAt] is what the resume rule ages, and they differ on purpose.
  /// A run that was refused, failed or cut off before the list has looked at
  /// no practice, whatever else it brought, and must leave the screen saying
  /// how old its numbers are. A run that found nothing new must not: a body
  /// StudyGo had sent before writes an observation and no snapshot, so no event
  /// moves, and aged by the events the header said "Synced 3 days ago" a minute
  /// after a sync that worked.
  Future<DateTime?> lastPracticeListAt() async {
    final answers = await _successesOf(
        [StudyGoClient.addressOf(Endpoints.recentItems)]);
    // Newest first, and one body at a time: the first is nearly always it.
    for (final (:snapshotId, :at, endpoint: _) in answers.reversed) {
      final list = await (_db.selectOnly(_db.snapshots)
            ..addColumns([_db.snapshots.id])
            ..where(_db.snapshots.id.equals(snapshotId) &
                _holds(_db.snapshots.raw, 'recent_items')))
          .getSingleOrNull();
      if (list != null) return at;
    }
    return null;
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

  /// The body [endpoint] last returned with a success, or null if it never
  /// did.
  ///
  /// [latestFor] with the failures left out: a topic whose last fetch was a
  /// 500 still has the body it served before, and that is the one worth
  /// reading. Sync reads stored topic bodies through this, so that what a run
  /// cut short had already learned is not lost to the next one.
  ///
  /// [after] is an observation id, and leaves out what was served before it.
  ///
  /// [holding] names the object a real answer has at its top. A maintenance
  /// page arrives with a success status too, and is stored like the rest: read
  /// as the answer, it was the last time that body was ever asked for.
  Future<Snapshot?> latestSuccessfulFor(String endpoint,
      {required String holding, int after = 0}) {
    return (_selectObservationsOf(endpoint)
          ..where(_db.observations.statusCode.isBetweenValues(200, 299) &
              _holds(_db.snapshots.raw, holding) &
              _db.observations.id.isBiggerThanValue(after))
          ..orderBy([
            OrderingTerm.desc(_db.observations.fetchedAt),
            OrderingTerm.desc(_db.observations.id),
          ])
          ..limit(1))
        .map((row) => row.readTable(_db.snapshots))
        .getSingleOrNull();
  }

  /// Which of [snapshotIds] are what their endpoint served at its latest
  /// successful answer, each with the time of that answer.
  ///
  /// The question "does this still stand" asks, and one the snapshot table
  /// cannot answer alone: snapshots are content-addressed, so a body StudyGo
  /// serves again writes an observation and no snapshot, and the newest
  /// snapshot is not what the endpoint serves now. Ordered by observation, as
  /// [latestFor] is, with failures left out — and a page that is no answer,
  /// which would otherwise end everything the answer before it said.
  ///
  /// Endpoints first, then only their successful observations, with the
  /// columns this needs and not the bodies — a join that read `raw` would
  /// carry a whole profile body per observation. Only the latest body of each
  /// is looked into, and an older one when that was no answer.
  Future<Map<int, DateTime>> latestSuccessfulAmong(
      Iterable<int> snapshotIds) async {
    final ids = snapshotIds.toSet();
    if (ids.isEmpty) return const {};
    final endpoints = await (_db.selectOnly(_db.snapshots, distinct: true)
          ..addColumns([_db.snapshots.endpoint])
          ..where(_db.snapshots.id.isIn(ids)))
        .map((row) => row.read(_db.snapshots.endpoint)!)
        .get();

    final answers = await _successesOf(endpoints);
    while (true) {
      final latest = {for (final answer in answers) answer.endpoint: answer};
      final pages = await _notJson({
        for (final answer in latest.values) answer.snapshotId,
      });
      if (pages.isEmpty) {
        return {
          for (final (:snapshotId, :at, endpoint: _) in latest.values)
            if (ids.contains(snapshotId)) snapshotId: at,
        };
      }
      answers.removeWhere((answer) => pages.contains(answer.snapshotId));
    }
  }

  /// Every answer with a success status to any of [endpoints], oldest first,
  /// without the bodies.
  Future<List<({String endpoint, int snapshotId, DateTime at})>> _successesOf(
      List<String> endpoints) {
    final query = _db.selectOnly(_db.observations).join([
      innerJoin(
        _db.snapshots,
        _db.snapshots.id.equalsExp(_db.observations.snapshotId),
        useColumns: false,
      ),
    ])
      ..addColumns([
        _db.snapshots.endpoint,
        _db.observations.snapshotId,
        _db.observations.fetchedAt,
      ])
      ..where(_db.snapshots.endpoint.isIn(endpoints) &
          _db.observations.statusCode.isBetweenValues(200, 299))
      ..orderBy([
        OrderingTerm.asc(_db.observations.fetchedAt),
        // Ties within a second broken by insertion order, as [latestFor] does.
        OrderingTerm.asc(_db.observations.id),
      ]);
    return query
        .map((row) => (
              endpoint: row.read(_db.snapshots.endpoint)!,
              snapshotId: row.read(_db.observations.snapshotId)!,
              at: row.read(_db.observations.fetchedAt)!,
            ))
        .get();
  }

  /// Which of [snapshotIds] are no JSON: a maintenance page, say, which can
  /// arrive with a success status.
  Future<Set<int>> _notJson(Set<int> snapshotIds) async => {
        ...await (_db.selectOnly(_db.snapshots)
              ..addColumns([_db.snapshots.id])
              ..where(_db.snapshots.id.isIn(snapshotIds) &
                  _isJson(_db.snapshots.raw).not()))
            .map((row) => row.read(_db.snapshots.id)!)
            .get(),
      };

  /// The bodies [endpoint] served with a success, oldest first, each with the
  /// id of the observation that brought it.
  ///
  /// One entry per change: a body served again straight after itself adds
  /// nothing. The ids are in the order of asking, so they say what came before
  /// what where two times in the same second cannot.
  Future<List<({int observation, String raw})>> successfulAnswersOf(
      String endpoint) async {
    final query = _db.selectOnly(_db.observations).join([
      innerJoin(
        _db.snapshots,
        _db.snapshots.id.equalsExp(_db.observations.snapshotId),
        useColumns: false,
      ),
    ])
      ..addColumns([_db.observations.id, _db.observations.snapshotId])
      ..where(_db.snapshots.endpoint.equals(endpoint) &
          _db.observations.statusCode.isBetweenValues(200, 299))
      ..orderBy([OrderingTerm.asc(_db.observations.id)]);
    final changes = <(int, int)>[];
    for (final row in await query.get()) {
      final snapshotId = row.read(_db.observations.snapshotId)!;
      if (changes.isEmpty || changes.last.$2 != snapshotId) {
        changes.add((row.read(_db.observations.id)!, snapshotId));
      }
    }

    // The bodies apart from the observations, so that one served many times is
    // read once.
    final bodies = {
      for (final snapshot in await (_db.select(_db.snapshots)
            ..where((row) => row.endpoint.equals(endpoint)))
          .get())
        snapshot.id: snapshot.raw,
    };
    return [
      for (final (observation, snapshotId) in changes)
        (observation: observation, raw: bodies[snapshotId]!),
    ];
  }

  /// How long [endpoint] has answered without what [holding] names: with a 404,
  /// or with JSON that has no such thing in it. From the first since it last
  /// had it, at or after [since] when it is given, to the latest. Zero for one
  /// such answer, or none.
  ///
  /// StudyGo's items expire with a 404 (see `Endpoints`), and sync reads this
  /// to stop asking for one that has gone — rather than keeping its topic
  /// open, and the run "incomplete", for good. An answer in between is proof
  /// that the item had not gone, so what came before it counts for nothing.
  ///
  /// A page that is not JSON is StudyGo being down, and says nothing about the
  /// item.
  Future<Duration> withoutAnswerFor(String endpoint,
      {required String holding, DateTime? since}) async {
    final succeeded = _db.observations.statusCode.isBetweenValues(200, 299);
    final served = await (_selectObservationsOf(endpoint)
          ..where(succeeded & _holds(_db.snapshots.raw, holding))
          ..orderBy([OrderingTerm.desc(_db.observations.id)])
          ..limit(1))
        .map((row) => row.readTable(_db.observations).id)
        .getSingleOrNull();
    final query = _selectObservationsOf(endpoint)
      ..where((_db.observations.statusCode.equals(404) |
              succeeded & _isJson(_db.snapshots.raw)) &
          _db.observations.id.isBiggerThanValue(served ?? 0));
    if (since != null) {
      query.where(_db.observations.fetchedAt.isBiggerOrEqualValue(since));
    }
    final at = [
      for (final row in await query.get())
        row.readTable(_db.observations).fetchedAt,
    ]..sort();
    return at.isEmpty ? Duration.zero : at.last.difference(at.first);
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
  ///
  /// [holding] is [latestSuccessfulFor]'s, and for its reason.
  Future<bool> hasSuccessfulObservationOf(String endpoint,
          {required String holding}) async =>
      await latestSuccessfulFor(endpoint, holding: holding) != null;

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

/// Reads and writes the one [Preferences] row.
///
/// The only store here with a setter. See the note on [Preferences] for why
/// that does not contradict the append-only rule the rest of this file holds
/// to: a preference is a decision rather than evidence.
class PreferencesStore {
  final AppDatabase _db;

  PreferencesStore(this._db);

  /// The practice goal, or null when none is set.
  ///
  /// Also null when the stored value is out of range, because
  /// `PracticeGoal.fromStored` validates rather than asserts — asserts do not
  /// run in release, and a hand-edited database should degrade to "no goal"
  /// rather than to a crash on launch.
  Future<PracticeGoal?> practiceGoal() async =>
      PracticeGoal.fromStored((await _row())?.practiceDaysPerWeek);

  /// The stored language tag, or null to follow the device.
  ///
  /// A `String?`, not a `Locale`. `Locale` lives in `dart:ui`, and importing
  /// it here would put Flutter into the one layer that has none of it —
  /// drift's builder could not analyse the file, which is how this was found.
  /// Whether a tag is one this build can render is a question for the layer
  /// that owns the bundles; this one stores what it was given.
  Future<String?> languageTag() async {
    final row = await (_db.select(_db.preferences)
          ..where((p) => p.id.equals(Preferences.singletonId)))
        .getSingleOrNull();
    return row?.languageTag;
  }

  /// Sets the interface language, or clears it to follow the device.
  Future<void> setLanguageTag(String? tag) => _db
      .into(_db.preferences)
      .insertOnConflictUpdate(PreferencesCompanion.insert(
        id: const Value(Preferences.singletonId),
        languageTag: Value(tag),
      ));

  /// Sets the practice goal, or clears it when [goal] is null.
  ///
  /// Upsert on the constant id, so there is exactly one row however many
  /// times this is called. Clearing writes a row with a null value rather
  /// than deleting: "somebody turned the goal off" and "nobody has been to
  /// this screen" are different states, and only the second should be able to
  /// show a first-run prompt.
  Future<void> setPracticeGoal(PracticeGoal? goal) {
    return _db.into(_db.preferences).insertOnConflictUpdate(
          PreferencesCompanion.insert(
            id: Value(Preferences.singletonId),
            practiceDaysPerWeek: Value(goal?.daysPerWeek),
          ),
        );
  }

  /// The paired Nestwatch, or null when there has never been one.
  ///
  /// Authority and fingerprint travel as one value because they are only
  /// meaningful together: the client pins or it does not connect.
  Future<({String authority, String fingerprint})?> nestwatchPairing() async {
    final row = await _row();
    final authority = row?.nestwatchAuthority;
    final fingerprint = row?.nestwatchFingerprint;
    if (authority == null || fingerprint == null) return null;
    return (authority: authority, fingerprint: fingerprint);
  }

  /// Records a pairing, or clears it when [authority] is null.
  ///
  /// Clearing also clears the fingerprint and the granted-on day: they
  /// describe the server being walked away from, and a later pairing with a
  /// different machine must not inherit either.
  Future<void> setNestwatchPairing({
    String? authority,
    String? fingerprint,
  }) {
    assert((authority == null) == (fingerprint == null),
        'an authority without a pin would mean connecting unpinned');
    return _db.into(_db.preferences).insertOnConflictUpdate(
          PreferencesCompanion.insert(
            id: const Value(Preferences.singletonId),
            nestwatchAuthority: Value(authority),
            nestwatchFingerprint: Value(fingerprint),
            earnGrantedOn: const Value(null),
          ),
        );
  }

  /// Questions required before a push, or null when the default applies.
  Future<int?> earnQuestions() async => (await _row())?.earnQuestions;

  /// Minutes a crossed threshold is worth, or null when the default applies.
  Future<int?> earnMinutes() async => (await _row())?.earnMinutes;

  /// Sets the earning rule. Null resets a field to its default.
  /// Sets the daily question bar, leaving the reward alone.
  ///
  /// **Two setters, because one with two optional parameters wrote both
  /// columns whatever you passed.** `setEarnRule(questions: 15)` set the
  /// minutes to null, and `setEarnRule(minutes: 30)` set the bar to null —
  /// silently, because Dart cannot tell an omitted optional parameter from one
  /// passed as null, so `Value(minutes)` was `Value(null)` either way.
  ///
  /// It never bit: nothing wrote the minutes until nestwatch began reporting
  /// the PC's reward, and the first call to do so would have wiped a
  /// household's bar on the next pairing check. Measured before splitting it —
  /// questions went 15 -> null.
  ///
  /// Separate methods rather than a sentinel, so the mistake cannot be written
  /// rather than merely being documented as available.
  Future<void> setEarnQuestions(int? questions) =>
      _db.into(_db.preferences).insertOnConflictUpdate(
            PreferencesCompanion.insert(
              id: const Value(Preferences.singletonId),
              earnQuestions: Value(questions),
            ),
          );

  /// Records the reward the PC reports, leaving the bar alone.
  ///
  /// Nestwatch's figure, never this app's — the reward is configured on the PC
  /// per integration, and this is a cached copy of what `GET /session` last
  /// said so the dashboard can state the rule without a request.
  Future<void> setEarnMinutes(int? minutes) =>
      _db.into(_db.preferences).insertOnConflictUpdate(
            PreferencesCompanion.insert(
              id: const Value(Preferences.singletonId),
              earnMinutes: Value(minutes),
            ),
          );

  /// The local day a grant last succeeded (`yyyy-mm-dd`), or null.
  Future<String?> earnGrantedOn() async => (await _row())?.earnGrantedOn;

  /// Records that a grant succeeded on [day].
  Future<void> setEarnGrantedOn(String? day) =>
      _db.into(_db.preferences).insertOnConflictUpdate(
            PreferencesCompanion.insert(
              id: const Value(Preferences.singletonId),
              earnGrantedOn: Value(day),
            ),
          );

  /// How the last sync ended, or null when there has not been one.
  Future<LastSync?> lastSync() async =>
      LastSync.values.asNameMap()[(await _row())?.lastSync];

  Future<void> setLastSync(LastSync state) =>
      _db.into(_db.preferences).insertOnConflictUpdate(
            PreferencesCompanion.insert(
              id: const Value(Preferences.singletonId),
              lastSync: Value(state.name),
            ),
          );

  /// The tests at school a parent entered, by chapter id.
  Future<Map<int, CalendarDay>> testDates() async => {
        for (final row in await _db.select(_db.testDates).get())
          row.chapterId: ?CalendarDay.tryParse(row.day),
      };

  /// Sets the day of the test on a chapter, or removes it when [day] is null.
  Future<void> setTestDate(int chapterId, CalendarDay? day) => day == null
      ? (_db.delete(_db.testDates)
            ..where((row) => row.chapterId.equals(chapterId)))
          .go()
      : _db.into(_db.testDates).insertOnConflictUpdate(
          TestDatesCompanion.insert(chapterId: Value(chapterId), day: '$day'));

  /// Everything one screen reads from this row, in one query.
  ///
  /// **The row is a singleton, and reading it field by field fetches it four
  /// times to build one frame.** `practiceGoal`, `earnQuestions`,
  /// `earnMinutes` and `nestwatchPairing` each run the same
  /// `where id = singleton` select, so `DashboardLoader.load` would make four
  /// sequential round-trips for four fields of the same record — on every
  /// load, every pull-to-refresh, and after every completed sync.
  ///
  /// Sequential, not merely plural: drift runs these on a background isolate,
  /// so each is a real message round-trip and `Future.wait` would only
  /// overlap them. Reading the row once removes three outright, which is why
  /// this is a new method rather than a rewrite of the call site.
  ///
  /// The single-field accessors stay. They are the honest shape for a caller
  /// that wants one thing — `PracticePush` reads `earnGrantedOn` and nothing
  /// else — and a screen that wants four now has a way to say so.
  Future<
      ({
        PracticeGoal? goal,
        int? earnQuestions,
        int? earnMinutes,
        bool nestwatchLinked,
      })> dashboardSettings() async {
    final row = await _row();
    return (
      goal: PracticeGoal.fromStored(row?.practiceDaysPerWeek),
      earnQuestions: row?.earnQuestions,
      earnMinutes: row?.earnMinutes,
      // The same rule `nestwatchPairing` applies: an authority without a pin
      // would mean connecting unpinned, so both are required for "linked".
      nestwatchLinked:
          row?.nestwatchAuthority != null && row?.nestwatchFingerprint != null,
    );
  }

  Future<Preference?> _row() => (_db.select(_db.preferences)
        ..where((p) => p.id.equals(Preferences.singletonId)))
      .getSingleOrNull();
}
