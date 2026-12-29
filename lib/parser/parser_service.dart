import 'dart:convert';

import 'package:drift/drift.dart';

import '../store/database.dart';
import 'events.dart';
import 'parsers.dart';

/// The version of the parsing *logic*, and the reason a parser bug is fixable
/// rather than permanent.
///
/// ## Bumping this is the thing you must not forget
///
/// Every derived row is stamped with the version that produced it, and
/// [ParserService.parseNew] decides what to parse by asking which snapshots
/// have no record *at the current version*. So a bump is not bookkeeping: it
/// is the trigger. Fix a parser without bumping and the fix never runs against
/// the history it was written for — the wrong events stay on disk, the charts
/// stay wrong, and nothing anywhere says so.
///
/// Forgetting it is made hard rather than merely discouraged.
/// `test/parser/parser_service_test.dart` fingerprints `parsers.dart` and
/// `events.dart` and fails when either changes, printing the new hash and this
/// question: does the change alter what a parser produces? Answer yes by
/// bumping [current]; answer no by pasting the hash. Either way the question
/// was asked, which is the part a comment cannot enforce.
///
/// The fingerprint covers the two files that decide what an event *is*. A
/// change to the codec in this file changes the stored form too and deserves
/// the same bump; that one is guarded by the codec's round-trip test instead,
/// which fails the moment encode and decode stop agreeing.
///
/// Bumping is cheap and safe by design: the next `parseNew()` sees that every
/// row is stale and rebuilds all of them from `Snapshots.raw`, which was never
/// modified and never will be.
abstract final class ParserVersion {
  /// Version 1: the six parsers introduced in Phase 3, Task 2.
  ///
  /// Version 7 (2026-12-29): the topic of each question is carried.
  ///
  /// v1-v6 dropped it, so a chapter test was one count over a whole chapter.
  /// The replay splits the tests already stored as well.
  ///
  /// Version 6 (2026-12-22): chapter tests are read, and a target grade that
  /// arrives as a number.
  ///
  /// v1-v5 took a target grade only as text, so an attempt that had one was
  /// stored without it. No chapter test was ever fetched before this version;
  /// the replay is for the grades.
  ///
  /// Version 5 (2026-12-22): suggested chapters are read.
  ///
  /// StudyGo had moved its `to_practice` list from topics to chapters, which
  /// v1-v4 skipped, so the suggestions card said nothing was waiting. The
  /// answer that stands now is already stored and marked as read, so without
  /// a replay the chapters would wait for StudyGo to change its list.
  ///
  /// Version 4 (2026-08-29): given answers are kept apart.
  ///
  /// v1-v3 joined `given_answers[].answer_text` into one string.
  /// `Question::MultipleChoiceMultipleAnswers` returns one entry per box
  /// ticked, so "4mm, 40" arrived downstream as a single value that no option
  /// could ever equal — and the screen that names which option was chosen
  /// silently named none, on the one question type where the options are the
  /// whole content. Joining is a display decision and now happens at display
  /// time.
  ///
  /// Version 3 (2026-08-29): the question itself is carried.
  ///
  /// v1 and v2 read `given_answers` for two booleans and dropped the rest of
  /// the payload on the floor — the body StudyGo posed the question in, and
  /// every answer it offered but the first correct one. Counting a wrong
  /// answer needs neither. Explaining one needs both: "4mm where the answer
  /// was 40" is a units slip a parent can act on, and "1 wrong" is not.
  ///
  /// A replay recovers all of it without a single request. The bodies have
  /// been on disk since the first sync; only the derivation was throwing them
  /// away.
  ///
  /// Version 2 (2026-08-26): `given_answers` may hold more than one entry.
  /// A live corpus showed `Question::MultipleChoiceMultipleAnswers` returning
  /// one entry per box ticked, which v1 treated as an unknown shape — reading
  /// only the first and recording a failure. That scored a question right
  /// where he had ticked one correct box and one incorrect one. v2 requires
  /// every entry to be correct, and a replay corrects the history v1 wrote.
  static const int current = 7;
}

/// What one run of [ParserService.parseNew] or [ParserService.replayAll] did.
///
/// Carries [elapsed] because Task 4 puts these numbers on the debug screen and
/// a run that quietly takes ninety seconds is the kind of thing you only find
/// out about if something is counting.
class ParseRunSummary {
  /// Snapshots the run looked at. Includes the ones it deliberately produced
  /// nothing from — a `recent_items` body, a response that never came back
  /// 2xx — because "looked at and skipped" and "never reached" are different
  /// facts and only one of them is a problem.
  final int snapshotsParsed;

  final int eventsWritten;
  final int failuresRecorded;

  /// The version stamped on everything this run wrote.
  final int parserVersion;

  /// Whether the run rebuilt the whole derivation rather than adding to it.
  /// True for every [ParserService.replayAll], and also for a `parseNew()`
  /// that found output from a different parser version and had no honest
  /// choice but to replay.
  final bool wasReplay;

  final Duration elapsed;

  const ParseRunSummary({
    required this.snapshotsParsed,
    required this.eventsWritten,
    required this.failuresRecorded,
    required this.parserVersion,
    required this.wasReplay,
    required this.elapsed,
  });

  @override
  String toString() => 'ParseRunSummary(v$parserVersion, '
      '${wasReplay ? 'replay' : 'incremental'}, $snapshotsParsed snapshots, '
      '$eventsWritten events, $failuresRecorded failures, '
      '${elapsed.inMilliseconds}ms)';
}

/// Turns stored snapshots into stored events, and can throw all of it away and
/// rebuild it from `raw`.
///
/// ## The two entry points, and why they differ in atomicity
///
/// [parseNew] is incremental and chunk-transactional: it commits every couple
/// of hundred snapshots, so an interruption costs the current chunk and the
/// next run picks up exactly where it stopped. That is right because it is
/// *adding* to a consistent set — nothing already on disk is at risk, so
/// resumability is worth more than all-or-nothing.
///
/// [replayAll] is one transaction for the whole corpus, because it begins by
/// deleting everything it is about to rebuild. Chunk-committing that would
/// mean an interrupted replay leaves a partial history that looks exactly like
/// a complete one — a dashboard showing three weeks of a three-month account,
/// with nothing to say which. A single transaction makes the failure mode
/// "nothing happened" instead, and rolls back to the stale-but-complete state
/// it started from.
///
/// The corpus this is sized against is a full backfill: about 105 topics plus
/// per-exercise fetches, so low thousands of snapshots and tens of thousands
/// of events. Reads are still paged inside that one transaction ([chunkSize] a
/// time) so a replay never holds every raw body in memory at once, but the
/// commit is single. SQLite handles a write transaction of that size without
/// complaint, and this is a single-user local database where nothing else is
/// waiting on the lock.
///
/// A [parseNew] that discovers rows from a different parser version delegates
/// to [replayAll], because at that moment it is not adding to a consistent set
/// — it is replacing one. That also means there is exactly one code path that
/// rebuilds history, with one atomicity story to reason about.
///
/// ## What it never does
///
/// It never writes to [Snapshots]. `raw` is append-only and that guarantee is
/// what makes every replay above possible; a service that normalised a body
/// while reparsing it would destroy the evidence on the first run and nobody
/// would find out until the second.
///
/// It never lets a payload abort a batch. A parser that throws — which by
/// contract it does not, but contracts are not compilers — is caught and
/// recorded as a failure naming the exception's *type* and nothing else. Not
/// its message: `jsonDecode`'s own `FormatException` embeds an excerpt of its
/// input, so a truncated questions body would carry the answers it was
/// truncated in the middle of.
class ParserService {
  /// Snapshots read per page. Big enough that the per-statement overhead
  /// disappears, small enough that a page of raw bodies is a few megabytes
  /// rather than all of them.
  static const int chunkSize = 200;

  final AppDatabase _db;
  final ParsedEventStore _events;

  /// The version stamped on everything this service writes, and the version it
  /// treats every other as stale.
  final int version;

  /// The registry this service dispatches through, and the registry's own
  /// answer to "is a missing parser a decision or a gap".
  ///
  /// Both default to the real thing and are injectable for one reason, and it
  /// is not general configurability: the claim spec §5.1 makes is that *a
  /// fixed parser produces corrected events from unchanged snapshots*, and the
  /// only honest way to test that is to parse with a broken parser, fix it,
  /// and replay. Editing `parsers.dart` mid-test is the one thing such a test
  /// must not do — the whole point is that the stored bodies were enough — so
  /// the seam is here instead.
  final SnapshotParser? Function(String endpoint) parserFor;
  final bool Function(String endpoint) isDeliberatelyUnparsed;

  ParserService(
    this._db, {
    this.version = ParserVersion.current,
    this.parserFor = Parsers.parserFor,
    this.isDeliberatelyUnparsed = Parsers.isDeliberatelyUnparsed,
  }) : _events = ParsedEventStore(_db);

  /// Parses every snapshot not yet parsed at [version].
  ///
  /// Idempotent: a second run finds nothing to do and writes nothing, because
  /// every snapshot it touched — including the ones that legitimately produced
  /// no events — left a row in [SnapshotParses].
  ///
  /// Delegates to [replayAll] if the database holds output from another parser
  /// version. See the class doc for why that is the only correct response.
  Future<ParseRunSummary> parseNew() async {
    final clock = Stopwatch()..start();

    if (await _hasOutputFromAnotherVersion()) return replayAll();

    var totals = const _Totals();
    while (true) {
      final chunk = await _unparsedChunk();
      if (chunk.isEmpty) break;
      totals += await _db.transaction(() => _parseChunk(chunk));
    }

    return _summary(totals, clock, wasReplay: false);
  }

  /// Discards every derived row and reparses every snapshot from `raw`.
  ///
  /// This is the mechanism spec §5.1 promises — *"a bug in an existing metric
  /// can be applied retroactively across all history"* — and the proof that
  /// nothing is stored only in the derived tables. Running it on a healthy
  /// database is a no-op in effect: the same bodies through the same parsers
  /// give the same events.
  ///
  /// One transaction. See the class doc.
  Future<ParseRunSummary> replayAll() async {
    final clock = Stopwatch()..start();

    final totals = await _db.transaction(() async {
      await _db.delete(_db.parsedEvents).go();
      await _db.delete(_db.parseFailures).go();
      await _db.delete(_db.snapshotParses).go();

      var running = const _Totals();
      var after = 0;
      while (true) {
        // Paged by id rather than by "not yet parsed": inside a transaction
        // both work, but a monotonic cursor cannot be confused by anything
        // this loop is concurrently inserting.
        final chunk = await (_db.select(_db.snapshots)
              ..where((s) => s.id.isBiggerThanValue(after))
              ..orderBy([(s) => OrderingTerm.asc(s.id)])
              ..limit(chunkSize))
            .get();
        if (chunk.isEmpty) break;
        after = chunk.last.id;
        running += await _parseChunk(chunk);
      }
      return running;
    });

    return _summary(totals, clock, wasReplay: true);
  }

  ParseRunSummary _summary(_Totals totals, Stopwatch clock,
          {required bool wasReplay}) =>
      ParseRunSummary(
        snapshotsParsed: totals.snapshots,
        eventsWritten: totals.events,
        failuresRecorded: totals.failures,
        parserVersion: version,
        wasReplay: wasReplay,
        elapsed: clock.elapsed,
      );

  /// Whether anything on disk was produced by a parser other than [version].
  ///
  /// [SnapshotParses] is the complete index of what has been parsed — every
  /// write puts a row there, including the ones that produced nothing — so one
  /// row of a foreign version is enough to know the derivation is stale.
  Future<bool> _hasOutputFromAnotherVersion() async {
    final row = await (_db.select(_db.snapshotParses)
          ..where((p) => p.parserVersion.equals(version).not())
          ..limit(1))
        .getSingleOrNull();
    return row != null;
  }

  /// The next page of snapshots with no [SnapshotParses] row at [version].
  ///
  /// No cursor: each chunk writes its own bookkeeping, so the same query
  /// returns the next page on the next call and returns empty when there is
  /// nothing left. That is also what makes an interrupted [parseNew] resume
  /// correctly with no state to carry.
  Future<List<Snapshot>> _unparsedChunk() {
    return (_db.select(_db.snapshots)
          ..where((s) => notExistsQuery(_db.select(_db.snapshotParses)
            ..where((p) =>
                p.snapshotId.equalsExp(s.id) &
                p.parserVersion.equals(version))))
          ..orderBy([(s) => OrderingTerm.asc(s.id)])
          ..limit(chunkSize))
        .get();
  }

  /// Parses one page and writes its events, failures and bookkeeping.
  ///
  /// Always called inside a transaction — by [parseNew] one per chunk, by
  /// [replayAll] one for the whole run.
  Future<_Totals> _parseChunk(List<Snapshot> chunk) async {
    final succeeded = await _successfullyFetched(chunk);
    final at = DateTime.now();

    final events = <ParsedEventsCompanion>[];
    final failures = <ParseFailuresCompanion>[];
    final runs = <SnapshotParsesCompanion>[];

    for (final snapshot in chunk) {
      final result = _parseOne(snapshot, succeeded.contains(snapshot.id));

      for (final event in result.events) {
        events.add(EventCodec.toCompanion(event,
            snapshotId: snapshot.id, parserVersion: version));
      }
      for (final failure in result.failures) {
        failures.add(ParseFailuresCompanion.insert(
          snapshotId: snapshot.id,
          parserVersion: version,
          endpoint: failure.endpoint,
          path: failure.path,
          reason: failure.reason,
        ));
      }
      runs.add(SnapshotParsesCompanion.insert(
        snapshotId: snapshot.id,
        parserVersion: version,
        // A wall-clock read, and the only one in this file. It is bookkeeping
        // — "when did we last look at this" — not evidence, so it does not
        // have to be reproducible the way an event's observedAt does.
        parsedAt: at,
        eventCount: result.events.length,
        failureCount: result.failures.length,
      ));
    }

    await _db.batch((batch) {
      batch.insertAll(_db.parsedEvents, events);
      batch.insertAll(_db.parseFailures, failures);
      batch.insertAll(_db.snapshotParses, runs);
    });

    return _Totals(
      snapshots: chunk.length,
      events: events.length,
      failures: failures.length,
    );
  }

  /// One snapshot, parsed or deliberately not, but never thrown from.
  ///
  /// Three of the four branches produce nothing, and the distinctions between
  /// them are the point:
  ///
  /// - **Never came back 2xx.** Not a parse failure. The session expiring is
  ///   not the parser being surprised, and `Observations` already records the
  ///   401 with a status code and a time — a better answer to "why is there no
  ///   data for that week" than a JSON path would be. Recording it here would
  ///   put a permanent entry on the debug screen and teach its reader that
  ///   failures are noise.
  /// - **Deliberately unparsed.** `recent_items` is fetched for cheap change
  ///   detection and has no event type by decision, not by omission — see
  ///   `Parsers.deliberatelyUnparsed`. Same argument as above.
  /// - **No parser at all.** This one *is* a failure. An endpoint nobody
  ///   routes is a gap, and a gap the app knows about is recoverable while one
  ///   it does not is not.
  ParseResult _parseOne(Snapshot snapshot, bool succeeded) {
    if (!succeeded) return _nothing;
    if (isDeliberatelyUnparsed(snapshot.endpoint)) return _nothing;

    // Outside the guard below on purpose. The registry is a match over an
    // endpoint string and cannot throw; if it ever did, that would be a broken
    // program rather than a surprising payload, and the totality guarantee is
    // about payloads. Letting that abort — and roll back — is the right
    // response to a parser table that cannot answer.
    final parser = parserFor(snapshot.endpoint);
    if (parser == null) {
      return ParseResult(events: const [], failures: [
        ParseFailure(
          endpoint: snapshot.endpoint,
          path: '(endpoint)',
          reason: 'no parser is registered for this endpoint',
        )
      ]);
    }

    try {
      return parser(snapshot.raw, snapshot.firstFetchedAt,
          endpoint: snapshot.endpoint);
    } catch (error) {
      // The type and nothing else. An exception's message can quote the input
      // that produced it, and this input is a child's exercise answers.
      return ParseResult(events: const [], failures: [
        ParseFailure(
          endpoint: snapshot.endpoint,
          path: '(body)',
          reason: 'the parser threw ${error.runtimeType}',
        )
      ]);
    }
  }

  /// Which of [chunk] were ever observed with a 2xx.
  ///
  /// One query per page rather than one per snapshot: `Observations` is the
  /// only place a status code lives, so this cannot be read off the snapshot
  /// itself.
  Future<Set<int>> _successfullyFetched(List<Snapshot> chunk) async {
    final column = _db.observations.snapshotId;
    final query = _db.selectOnly(_db.observations, distinct: true)
      ..addColumns([column])
      ..where(column.isIn([for (final s in chunk) s.id]) &
          _db.observations.statusCode.isBetweenValues(200, 299));
    final rows = await query.map((row) => row.read(column)!).get();
    return rows.toSet();
  }

  /// Reads the events this service wrote. Exposed so a caller that only wants
  /// to look does not have to construct a second object.
  ParsedEventStore get events => _events;

  /// Shared because [ParseResult] is immutable and this one carries nothing.
  static final ParseResult _nothing = ParseResult(events: const []);
}

/// Every event, and when each standing one was last confirmed — see
/// [ParsedEventStore.allEventsWithCurrent].
typedef EventsWithCurrent = ({
  List<StudyGoEvent> events,
  Map<StudyGoEvent, DateTime> current,
});

/// Reads [ParsedEvents] back out as typed events.
///
/// Deliberately not a method on `SnapshotStore`: that class documents itself
/// as the append-only archive, and this one reads a table that is rebuilt from
/// scratch on every replay. It also lives here rather than in
/// `database.dart` because decoding needs `events.dart`, and a store layer
/// that imported the parser layer would have layer 3 depending on layer 4.
class ParsedEventStore {
  final AppDatabase _db;

  ParsedEventStore(this._db);

  /// Every stored event, oldest row first.
  ///
  /// The whole table, because Phase 4 is specified as pure functions over
  /// events and computes in memory. Measured against the real store on macOS,
  /// best of five, the larger sizes reached by duplicating its rows:
  ///
  /// |    rows | payload | allEvents |
  /// |--------:|--------:|----------:|
  /// |     981 |  580 KB |    7.2 ms |
  /// |   3,924 |  2.3 MB |   23.2 ms |
  /// |   7,848 |  4.5 MB |   46.7 ms |
  /// |  15,696 |  9.1 MB |   95.3 ms |
  ///
  /// Linear, about 6 µs a row, nearly all of it `jsonDecode` on the calling
  /// isolate — `createInBackground` runs the statement elsewhere and then
  /// hands the rows here to decode. That store grew 981 rows in 84 days, so
  /// the bottom of the table is roughly three years away, and a phone should
  /// be assumed several times slower than these numbers.
  ///
  /// **[eventsInRange] is not the narrowing that replaces this.** An earlier
  /// version of this comment said it was, and following that would have
  /// emptied two screens without erroring: a question outcome carries no time
  /// of its own, every one of the 684 in the real store has a null
  /// `occurredAt`, and so no range returns any of them — while `weakSpots`
  /// and `practiceBreakdown` both read every outcome for its `wasCorrect`
  /// and `wasSkipped`. The rows are all needed. It is the *fields* that are
  /// not.
  ///
  /// Which is where the narrowing actually is, when one is wanted: question
  /// outcomes are 83% of the stored bytes (483 KB of 580 KB), and
  /// `questionBody` and `options` are 52% of *that* — 254 KB, 44% of the
  /// whole store, decoded on every dashboard load and read by nothing but the
  /// questions screen. Moving them out of the payload column would leave the
  /// hot path about 44% less to decode. The architecture is already built for
  /// it: a `ParserVersion` bump replays every event from the stored
  /// snapshots, so the change costs a codec and a version, not a migration.
  ///
  /// At 7.2 ms none of that is worth doing. Around 8,000 events — where the
  /// load crosses ~50 ms, on the order of two years out — it starts to be.
  Future<List<StudyGoEvent>> allEvents() async =>
      [for (final row in await _rowsInOrder(_db)) EventCodec.decode(row)];

  /// Whether a topic or an exercise result fetched since [since] had a shape no
  /// parser here knows, and has not been read well since.
  ///
  /// One that was counted all the same is not among them: a failure is written
  /// down for an odd grade as well, beside an attempt that has everything else.
  ///
  /// A failure is written down for a screen no parent opens, so a field StudyGo
  /// renamed took practice off the dashboard and the day looked empty. Only
  /// what an attempt is made of counts: a lesson that cannot be read is no
  /// missing practice. And only lately: one odd exercise from last spring must
  /// not hold a warning up for good.
  Future<bool> practiceUnreadSince(DateTime since) async {
    final read = _db.selectOnly(_db.parsedEvents)
      ..addColumns([_db.parsedEvents.snapshotId])
      ..where(_db.parsedEvents.type.isIn(
          [_EventType.topicSnapshot.name, _EventType.exerciseAttempt.name]));
    final failed = await (_db.selectOnly(_db.parseFailures, distinct: true)
          ..addColumns([_db.parseFailures.snapshotId])
          ..where((_db.parseFailures.endpoint.like('%/public/topics/%') |
                  _db.parseFailures.endpoint
                      .like('%/public/exercises/%/results%')) &
              _db.parseFailures.snapshotId.isNotInQuery(read)))
        .map((row) => row.read(_db.parseFailures.snapshotId)!)
        .get();
    final served = await SnapshotStore(_db).latestSuccessfulAmong(failed);
    return served.values.any((at) => !at.isBefore(since));
  }

  /// Every stored event's row, in the order they were written.
  static Future<List<ParsedEventRow>> _rowsInOrder(AppDatabase db) =>
      (db.select(db.parsedEvents)..orderBy([(e) => OrderingTerm.asc(e.id)]))
          .get();

  /// Every event, as [allEvents] returns them, and which of the ones that
  /// describe how things stand now are still current.
  ///
  /// [standsNow] says which events those are — a streak count, a booking, an
  /// offer, a suggestion — and is passed in because the metrics layer owns
  /// the answer and this layer may not import it. Such an event is current
  /// when its snapshot is what its endpoint served at its latest successful
  /// answer; `current` maps each to the time of that answer (identity, not
  /// equality: two equal events from two answers are two facts). Everything
  /// else — attempts, outcomes, topics — is a record of what happened and
  /// never stops being true, so it is not in the map and not filtered.
  ///
  /// **Decoded off the UI isolate where the store has one of its own.** This
  /// runs after every sync, and decoding is the cost: 6.5–13 ms for 1,160
  /// events on the UI isolate and 54–109 ms at ten times that, against
  /// 2–4.5 ms and 4–7 ms decoded elsewhere — what is left is the copy back.
  /// `computeWithDatabase` reuses the store's one connection rather than
  /// opening a second, so the one-connection rule holds. See
  /// [AppDatabase.hasOwnIsolate] for why an in-memory store stays inline.
  Future<EventsWithCurrent> allEventsWithCurrent(
          bool Function(StudyGoEvent) standsNow) async =>
          await _db.hasOwnIsolate
              ? _readElsewhere(_db, standsNow)
              : _readWithCurrent(_db, standsNow);

  /// [_readWithCurrent] on a short-lived isolate. Static, so the closure it
  /// sends carries [standsNow] and nothing else: one made in an instance
  /// method could carry this store, and a database cannot be sent.
  static Future<EventsWithCurrent> _readElsewhere(
          AppDatabase db, bool Function(StudyGoEvent) standsNow) =>
          db.computeWithDatabase(
            connect: AppDatabase.new,
            computation: (db) => _readWithCurrent(db, standsNow),
          );

  static Future<EventsWithCurrent> _readWithCurrent(
      AppDatabase db, bool Function(StudyGoEvent) standsNow) async {
    final events = <StudyGoEvent>[];
    final standingBySnapshot = <int, List<StudyGoEvent>>{};
    for (final row in await _rowsInOrder(db)) {
      final event = EventCodec.decode(row);
      events.add(event);
      if (standsNow(event)) {
        (standingBySnapshot[row.snapshotId] ??= []).add(event);
      }
    }

    final current = Map<StudyGoEvent, DateTime>.identity();
    final confirmed =
        await SnapshotStore(db).latestSuccessfulAmong(standingBySnapshot.keys);
    for (final MapEntry(key: snapshotId, value: at) in confirmed.entries) {
      // UTC, as the parser stamps every event: drift hands a stored time
      // back local, and a streak dated by this one is printed as ISO 8601.
      final utc = at.toUtc();
      for (final event in standingBySnapshot[snapshotId]!) {
        current[event] = utc;
      }
    }
    return (events: events, current: current);
  }

  /// Events whose own time falls in `[from, to]` — plus, possibly, a few just
  /// outside it.
  ///
  /// **A guaranteed superset, never a subset.** The column this filters on is
  /// a `DateTimeColumn`, which drift stores as unix *seconds*, so a stored
  /// time can sit up to a second before the real one. The bounds are therefore
  /// widened by a second at each end: a prefilter that occasionally hands back
  /// one event too many costs Phase 4 a comparison it was going to make
  /// anyway, while one that dropped a match at a day boundary would silently
  /// lose a day of practice.
  ///
  /// Events with no time of their own — a streak count, a suggestion, a
  /// question outcome — are never returned by any range. See
  /// [ParsedEvents.occurredAt].
  Future<List<StudyGoEvent>> eventsInRange(DateTime from, DateTime to) async {
    const slack = Duration(seconds: 1);
    final rows = await (_db.select(_db.parsedEvents)
          ..where((e) => e.occurredAt
              .isBetweenValues(from.subtract(slack), to.add(slack)))
          ..orderBy([(e) => OrderingTerm.asc(e.id)]))
        .get();
    return [for (final row in rows) EventCodec.decode(row)];
  }

  /// Every recorded parse failure, oldest first. The loud-failure surface
  /// spec §10 asks for; Task 4 puts it on screen.
  Future<List<StoredParseFailure>> failures() {
    return (_db.select(_db.parseFailures)
          ..orderBy([(f) => OrderingTerm.asc(f.id)]))
        .get();
  }

  /// Event counts keyed by [ParsedEvents.type], for the debug screen.
  Future<Map<String, int>> countsByType() async {
    final type = _db.parsedEvents.type;
    final total = _db.parsedEvents.id.count();
    final query = _db.selectOnly(_db.parsedEvents)
      ..addColumns([type, total])
      ..groupBy([type]);
    final rows = await query.get();
    return {for (final row in rows) row.read(type)!: row.read(total)!};
  }
}

/// The one place an event becomes bytes and comes back.
///
/// Its natural home is `events.dart`, beside the types it serialises. It is
/// here because Task 3's scope forbids editing that file, and the cost of the
/// separation is that adding a field to an event does not automatically add it
/// to the stored form. Two things hold that line: the encode side switches
/// over a *sealed* hierarchy, so a seventh event type is a compile error
/// rather than a silent omission, and the round-trip test constructs one of
/// every subtype with every field populated and asserts value equality, so a
/// field the codec forgets fails immediately.
///
/// ## Why the payload is JSON rather than columns
///
/// Because a `DateTimeColumn` is unix seconds in local time and an event's
/// timestamps are not. `StudyGoEvent.observedAt` documents the requirement
/// that reparsing an old snapshot reproduce its original value, and a column
/// would quietly round `2026-08-23T15:59:20.123Z` to a local 15:59:20 —
/// making a replay produce events that are not equal to the ones they
/// replaced, on a type whose `==` compares the timezone flag too. JSON text
/// round-trips the instant, the sub-second part and the zone flag exactly.
abstract final class EventCodec {
  /// A row ready to insert, with the two projections Phase 4 filters on
  /// promoted out of the payload.
  static ParsedEventsCompanion toCompanion(
    StudyGoEvent event, {
    required int snapshotId,
    required int parserVersion,
  }) =>
      ParsedEventsCompanion.insert(
        snapshotId: snapshotId,
        parserVersion: parserVersion,
        type: _typeOf(event).name,
        occurredAt: Value(_occurredAt(event)),
        subjectId: Value(_subjectId(event)),
        payload: jsonEncode(_encode(event)),
      );

  static StudyGoEvent decode(ParsedEventRow row) {
    final type = _byName[row.type];
    if (type == null) {
      // Loud and local. The table holds exactly one parser version's output
      // and this code wrote it, so an unrecognised discriminator means a type
      // name was renamed without a replay. The fix is `replayAll()`, and
      // saying so beats returning null and letting a chart go quietly empty.
      throw StateError('no decoder for event type "${row.type}"; if a type '
          'was renamed, run ParserService.replayAll()');
    }
    final json = jsonDecode(row.payload) as Map<String, Object?>;
    final observedAt = _time(json['observedAt'])!;

    return switch (type) {
      _EventType.exerciseAttempt => ExerciseAttempt(
          exerciseId: json['exerciseId']! as int,
          topicId: json['topicId'] as int?,
          topicTitle: json['topicTitle'] as String?,
          chapterId: json['chapterId'] as int?,
          chapterTitle: json['chapterTitle'] as String?,
          subjectId: json['subjectId']! as int,
          subjectName: json['subjectName']! as String,
          finishedAt: _time(json['finishedAt'])!,
          elapsedSeconds: json['elapsedSeconds']! as int,
          questionsTotal: json['questionsTotal']! as int,
          correctCount: json['correctCount']! as int,
          incorrectCount: json['incorrectCount']! as int,
          percentage: json['percentage']! as int,
          localizedGrade: json['localizedGrade'] as String?,
          targetGrade: json['targetGrade'] as String?,
          observedAt: observedAt,
        ),
      _EventType.questionOutcome => QuestionOutcome(
          exerciseId: json['exerciseId']! as int,
          questionId: json['questionId']! as int,
          questionType: json['questionType']! as String,
          title: json['title']! as String,
          wasCorrect: json['wasCorrect']! as bool,
          wasSkipped: json['wasSkipped']! as bool,
          // A v3 row stored one joined string; a v4 row stores the entries.
          //
          // The legacy branch keeps the joined string as a single entry rather
          // than splitting on ", ". The join is lossy — an answer may contain
          // a comma — and inventing a split would corrupt one to rescue
          // another. Such a row is readable, not repaired; the version bump
          // replays it from the stored body, which is where the entries still
          // exist separately.
          givenAnswers: switch (json['givenAnswers']) {
            final List entries => [for (final e in entries) e as String],
            _ => switch (json['givenAnswer']) {
                final String joined => [joined],
                _ => const <String>[],
              },
          },
          expectedAnswer: json['expectedAnswer'] as String?,
          questionBody: json['questionBody'] as String?,
          // Absent on rows a v2 parser wrote. They decode as an empty list
          // rather than failing, and a replay — which a version bump forces —
          // fills them in.
          options: [
            for (final option in (json['options'] as List?) ?? const [])
              QuestionOption(
                display: (option as Map)['display']! as String,
                isCorrect: option['isCorrect']! as bool,
              ),
          ],
          topicTitle: json['topicTitle'] as String?,
          observedAt: observedAt,
        ),
      _EventType.topicSnapshot => TopicSnapshot(
          topicId: json['topicId']! as int,
          title: json['title']! as String,
          subjectId: json['subjectId']! as int,
          subjectName: json['subjectName']! as String,
          bookName: json['bookName'] as String?,
          chapterId: json['chapterId'] as int?,
          chapterTitle: json['chapterTitle'] as String?,
          lastPracticedAt: _time(json['lastPracticedAt']),
          isDifficult: json['isDifficult']! as bool,
          timeEstimateSeconds: json['timeEstimateSeconds'] as int?,
          exerciseIds: [
            for (final id in json['exerciseIds']! as List<Object?>) id! as int
          ],
          observedAt: observedAt,
        ),
      _EventType.profileSnapshot => ProfileSnapshot(
          userId: json['userId']! as int,
          streakCount: json['streakCount']! as int,
          streakActive: json['streakActive']! as bool,
          formattedGrade: json['formattedGrade'] as String?,
          observedAt: observedAt,
        ),
      _EventType.plannedLesson => PlannedLesson(
          lessonId: json['lessonId']! as int,
          scheduledLessonId: json['scheduledLessonId'] as int?,
          title: json['title']! as String,
          subjectId: json['subjectId']! as int,
          subjectName: json['subjectName']! as String,
          startTime: _time(json['startTime']),
          isPlanned: json['isPlanned']! as bool,
          upcomingCount: json['upcomingCount']! as int,
          observedAt: observedAt,
        ),
      _EventType.availableLesson => AvailableLesson(
          lessonId: json['lessonId']! as int,
          title: json['title']! as String,
          subjectId: json['subjectId']! as int,
          subjectName: json['subjectName']! as String,
          durationMinutes: json['durationMinutes']! as int,
          lessonType: json['lessonType']! as String,
          startTime: _time(json['startTime']),
          upcomingCount: json['upcomingCount']! as int,
          observedAt: observedAt,
        ),
      _EventType.practiceSuggestion => PracticeSuggestion(
          topicId: json['topicId']! as int,
          title: json['title']! as String,
          subjectId: json['subjectId']! as int,
          subjectName: json['subjectName']! as String,
          estimateMinutes: json['estimateMinutes'] as int?,
          remainingMinutes: json['remainingMinutes'] as int?,
          observedAt: observedAt,
        ),
      _EventType.chapterSuggestion => ChapterSuggestion(
          chapterId: json['chapterId']! as int,
          title: json['title']! as String,
          subjectId: json['subjectId']! as int,
          subjectName: json['subjectName']! as String,
          finishedTopics: json['finishedTopics'] as int?,
          totalTopics: json['totalTopics'] as int?,
          observedAt: observedAt,
        ),
    };
  }

  /// Exhaustive over the sealed hierarchy, which is what makes a seventh event
  /// type a compile error here.
  static _EventType _typeOf(StudyGoEvent event) => switch (event) {
        ExerciseAttempt() => _EventType.exerciseAttempt,
        QuestionOutcome() => _EventType.questionOutcome,
        TopicSnapshot() => _EventType.topicSnapshot,
        ProfileSnapshot() => _EventType.profileSnapshot,
        PlannedLesson() => _EventType.plannedLesson,
        PracticeSuggestion() => _EventType.practiceSuggestion,
        ChapterSuggestion() => _EventType.chapterSuggestion,
        AvailableLesson() => _EventType.availableLesson,
      };

  /// The event's own time, or null where the type describes no moment. See
  /// [ParsedEvents.occurredAt] for why null is a statement rather than a gap.
  static DateTime? _occurredAt(StudyGoEvent event) => switch (event) {
        ExerciseAttempt(:final finishedAt) => finishedAt,
        TopicSnapshot(:final lastPracticedAt) => lastPracticedAt,
        PlannedLesson(:final startTime) => startTime,
        // The next session of a lesson nobody has booked is still a moment,
        // and filing it as one is what lets `eventsInRange` reach it. It is
        // in the *future*, unlike almost everything else here — the same
        // exception `PlannedLesson` already makes.
        AvailableLesson(:final startTime) => startTime,
        QuestionOutcome() => null,
        ProfileSnapshot() => null,
        PracticeSuggestion() => null,
        ChapterSuggestion() => null,
      };

  /// Null for the two types that name no subject. `QuestionOutcome`'s absence
  /// is the surprising one and is documented on [ParsedEvents.subjectId].
  static int? _subjectId(StudyGoEvent event) => switch (event) {
        ExerciseAttempt(:final subjectId) => subjectId,
        TopicSnapshot(:final subjectId) => subjectId,
        PlannedLesson(:final subjectId) => subjectId,
        PracticeSuggestion(:final subjectId) => subjectId,
        ChapterSuggestion(:final subjectId) => subjectId,
        AvailableLesson(:final subjectId) => subjectId,
        QuestionOutcome() => null,
        ProfileSnapshot() => null,
      };

  static Map<String, Object?> _encode(StudyGoEvent event) => switch (event) {
        ExerciseAttempt() => {
            'exerciseId': event.exerciseId,
            'topicId': event.topicId,
            'topicTitle': event.topicTitle,
            'chapterId': event.chapterId,
            'chapterTitle': event.chapterTitle,
            'subjectId': event.subjectId,
            'subjectName': event.subjectName,
            'finishedAt': _iso(event.finishedAt),
            'elapsedSeconds': event.elapsedSeconds,
            'questionsTotal': event.questionsTotal,
            'correctCount': event.correctCount,
            'incorrectCount': event.incorrectCount,
            'percentage': event.percentage,
            'localizedGrade': event.localizedGrade,
            'targetGrade': event.targetGrade,
            'observedAt': _iso(event.observedAt),
          },
        QuestionOutcome() => {
            'exerciseId': event.exerciseId,
            'questionId': event.questionId,
            'questionType': event.questionType,
            'title': event.title,
            'wasCorrect': event.wasCorrect,
            'wasSkipped': event.wasSkipped,
            'givenAnswers': event.givenAnswers,
            'expectedAnswer': event.expectedAnswer,
            'questionBody': event.questionBody,
            'options': [
              for (final option in event.options)
                {'display': option.display, 'isCorrect': option.isCorrect},
            ],
            'topicTitle': event.topicTitle,
            'observedAt': _iso(event.observedAt),
          },
        TopicSnapshot() => {
            'topicId': event.topicId,
            'title': event.title,
            'subjectId': event.subjectId,
            'subjectName': event.subjectName,
            'bookName': event.bookName,
            'chapterId': event.chapterId,
            'chapterTitle': event.chapterTitle,
            'lastPracticedAt': _iso(event.lastPracticedAt),
            'isDifficult': event.isDifficult,
            'timeEstimateSeconds': event.timeEstimateSeconds,
            'exerciseIds': event.exerciseIds,
            'observedAt': _iso(event.observedAt),
          },
        ProfileSnapshot() => {
            'userId': event.userId,
            'streakCount': event.streakCount,
            'streakActive': event.streakActive,
            'formattedGrade': event.formattedGrade,
            'observedAt': _iso(event.observedAt),
          },
        PlannedLesson() => {
            'lessonId': event.lessonId,
            'scheduledLessonId': event.scheduledLessonId,
            'title': event.title,
            'subjectId': event.subjectId,
            'subjectName': event.subjectName,
            'startTime': _iso(event.startTime),
            'isPlanned': event.isPlanned,
            'upcomingCount': event.upcomingCount,
            'observedAt': _iso(event.observedAt),
          },
        AvailableLesson() => {
            'lessonId': event.lessonId,
            'title': event.title,
            'subjectId': event.subjectId,
            'subjectName': event.subjectName,
            'durationMinutes': event.durationMinutes,
            'lessonType': event.lessonType,
            'startTime': _iso(event.startTime),
            'upcomingCount': event.upcomingCount,
            'observedAt': _iso(event.observedAt),
          },
        PracticeSuggestion() => {
            'topicId': event.topicId,
            'title': event.title,
            'subjectId': event.subjectId,
            'subjectName': event.subjectName,
            'estimateMinutes': event.estimateMinutes,
            'remainingMinutes': event.remainingMinutes,
            'observedAt': _iso(event.observedAt),
          },
        ChapterSuggestion() => {
            'chapterId': event.chapterId,
            'title': event.title,
            'subjectId': event.subjectId,
            'subjectName': event.subjectName,
            'finishedTopics': event.finishedTopics,
            'totalTopics': event.totalTopics,
            'observedAt': _iso(event.observedAt),
          },
      };

  /// ISO-8601 round-trips the instant, the microseconds *and* the UTC flag,
  /// which `DateTime.==` compares. All three matter: an event whose zone flag
  /// changed under a replay would not equal the one it replaced.
  static String? _iso(DateTime? value) => value?.toIso8601String();

  static DateTime? _time(Object? value) =>
      value == null ? null : DateTime.parse(value as String);

  static final Map<String, _EventType> _byName = _EventType.values.asNameMap();
}

/// The discriminator written into [ParsedEvents.type].
///
/// An enum rather than bare strings so that both sides of the codec switch
/// exhaustively — one over the sealed event hierarchy, one over these — and
/// neither can quietly grow a hole. The *names* are an on-disk format: the
/// codec's test pins the exact set, because renaming a case is otherwise a
/// one-character change that orphans every row already written.
enum _EventType {
  exerciseAttempt,
  questionOutcome,
  topicSnapshot,
  profileSnapshot,
  plannedLesson,
  practiceSuggestion,
  availableLesson,
  chapterSuggestion,
}

/// Running counts across chunks. A record would do; a small class keeps the
/// `+` readable at the two call sites that use it.
class _Totals {
  final int snapshots;
  final int events;
  final int failures;

  const _Totals({this.snapshots = 0, this.events = 0, this.failures = 0});

  _Totals operator +(_Totals other) => _Totals(
        snapshots: snapshots + other.snapshots,
        events: events + other.events,
        failures: failures + other.failures,
      );
}
