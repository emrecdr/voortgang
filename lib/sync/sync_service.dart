import 'dart:convert';

import '../api/endpoints.dart';
import '../api/studygo_client.dart';
import '../store/database.dart';
import 'sync_report.dart';

// [SyncService.sync] returns a [SyncReport], so nobody can call this file
// without the report's types. Re-exported so callers need one import, not two.
export 'sync_report.dart';

/// Fetches what changed since the last run, and nothing else.
///
/// Spec §4 measured a naive full sync at 1 + 1 + 105 + (attempts × 2)
/// requests. Running that on every app open would be both rude and
/// conspicuous, so incrementality here is a correctness requirement rather
/// than a performance tweak: the traversal is *defined* by what it refuses to
/// fetch. Steady state is four requests.
///
/// ```
/// 1. userData, itemsOverview, scheduledLessons   3 calls, always
/// 2. recentItems                                 1 call
/// 3. topic(id)      for each recent item whose last_touched advanced
/// 4. results(id), questions(id)  for each exercise id not already stored
/// ```
///
/// Steps 3 and 4 are the only unbounded parts and both are gated on change.
///
/// Nothing here interprets a response for meaning. It reads exactly four
/// fields — `recent_items[].link.{type,id}`, `last_touched.timestamp`,
/// `total_count` and `topic.exercises[].id` — because those are what decide
/// the next request. Everything else stays raw in [SnapshotStore] for the
/// parser in Phase 3, which is what keeps an upstream format change from
/// corrupting stored history.
class SyncService {
  final StudyGoClient _client;
  final SnapshotStore _snapshots;
  final TopicStateStore _topicStates;

  // Named parameters that differ from the private field names, and therefore
  // plain assignment rather than initializing formals — the same trade
  // `StudyGoClient` makes for the same reason. An initializing formal has to
  // reuse the field's name, so `this._snapshots` would give callers outside
  // this library a parameter they cannot name.
  SyncService({
    required StudyGoClient client,
    required SnapshotStore snapshots,
    required TopicStateStore topicStates,
  })  :
        // ignore: prefer_initializing_formals
        _client = client,
        // ignore: prefer_initializing_formals
        _snapshots = snapshots,
        // ignore: prefer_initializing_formals
        _topicStates = topicStates;

  /// Runs one sync and reports what it did.
  ///
  /// Never throws for anything StudyGo can do to it. A dropped connection, a
  /// 500, an HTML maintenance page where JSON was expected — all become
  /// counters on the [SyncReport], because the caller is a "Sync now" button
  /// and the useful answer to every one of them is the same partial result
  /// plus an honest [SyncReport.incomplete].
  Future<SyncReport> sync() async {
    final draft = _ReportDraft();
    try {
      await _traverse(draft);
    } on _SessionExpired {
      // The one condition that stops the whole run. Recorded on the draft
      // rather than rethrown: an expired session is a normal thing for a
      // ten-day token to do, and the caller needs the counters from before it
      // happened as much as it needs the flag.
      draft.sessionExpired = true;
      draft.incomplete = true;
    }
    return draft.build();
  }

  Future<void> _traverse(_ReportDraft draft) async {
    // Step 1. Cheap, fixed, and none of them gates anything below, so a
    // failure here costs its own data and nothing else.
    for (final path in const [
      Endpoints.userData,
      Endpoints.itemsOverview,
      Endpoints.scheduledLessons,
    ]) {
      await _fetchAndRecord(path, draft);
    }

    // Step 2. The one call the rest of the traversal depends on.
    final recentItems = await _fetchAndRecord(Endpoints.recentItems, draft);
    if (recentItems == null) {
      // Without the topic list there is nothing to be incremental *about*.
      // Stopping is not a degraded mode: re-walking stored topic ids would
      // spend a hundred requests to learn what one call would have said.
      draft.incomplete = true;
      return;
    }

    final items = _readRecentItems(recentItems.body, draft);
    final bookmarks = await _topicStates.lastTouchedByTopic();

    // Steps 3 and 4.
    for (final item in items) {
      final bookmark = bookmarks[item.topicId];
      if (bookmark != null && bookmark >= item.lastTouched) {
        // The only line in this file that produces the steady state the whole
        // design rests on. `>=` rather than `>` because a clock that went
        // backwards upstream is not evidence of practice.
        draft.topicsSkipped++;
        draft.skipped++;
        continue;
      }

      final topic = await _fetchAndRecord(Endpoints.topic(item.topicId), draft);
      if (topic == null) {
        // No bookmark is written, so the next run retries this topic. That is
        // the entire retry mechanism: absence of a bookmark, not a queue.
        continue;
      }
      draft.topicsFetched++;

      var complete = true;
      for (final exerciseId in _readExerciseIds(topic.body, draft)) {
        if (!await _syncExercise(exerciseId, draft)) complete = false;
      }

      // Bookmarked only when everything under the topic landed too. Writing it
      // after a failed exercise would strand that exercise until `last_touched`
      // moved again — and for a topic the student has finished with, that may
      // be never.
      if (complete) {
        await _topicStates.markSynced(
          item.topicId,
          item.lastTouched,
          DateTime.now(),
        );
      } else {
        draft.incomplete = true;
      }
    }
  }

  /// Fetches results and questions for [exerciseId] unless already stored.
  /// Returns whether everything for this exercise is now on disk.
  ///
  /// The two endpoints are checked independently rather than treating the
  /// exercise id as one unit. A run where results succeeded and questions
  /// 500'd should retry exactly the questions: re-fetching both wastes a
  /// request on an immutable body, re-fetching neither loses the questions
  /// permanently.
  Future<bool> _syncExercise(int exerciseId, _ReportDraft draft) async {
    // An exercise can be reachable from more than one topic in a single page.
    // Without this the second topic would re-issue both calls, and the store
    // would record two observations of a body that was fetched once.
    final seen = draft.exerciseOutcomes[exerciseId];
    if (seen != null) return seen;

    var complete = true;
    var fetchedAnything = false;
    for (final path in [
      Endpoints.exerciseResults(exerciseId),
      Endpoints.exerciseQuestions(exerciseId),
    ]) {
      final url = _client.urlFor(path).toString();
      // A *successful* observation, not merely any observation: `record`
      // stores failures too, so the weaker test would retire an endpoint the
      // first time it errored. See SnapshotStore.hasSuccessfulObservationOf.
      if (await _snapshots.hasSuccessfulObservationOf(url)) {
        draft.skipped++;
        continue;
      }
      fetchedAnything = true;
      if (await _fetchAndRecord(path, draft) == null) complete = false;
    }

    if (fetchedAnything) {
      draft.exercisesFetched++;
    } else {
      draft.exercisesSkipped++;
    }
    draft.exerciseOutcomes[exerciseId] = complete;
    return complete;
  }

  /// Issues one request, stores whatever came back, and returns it only if it
  /// was a 2xx. Null means "counted as a failure, carry on".
  ///
  /// Every response is recorded before it is judged, including the failures.
  /// A 401 is evidence about when the session expired and a 500 is evidence
  /// about when StudyGo was down; both answer "why is there no data for that
  /// week", and dropping them turns a knowable gap into a mystery.
  Future<RawResponse?> _fetchAndRecord(String path, _ReportDraft draft) async {
    draft.requested++;

    final RawResponse response;
    try {
      response = await _client.fetch(path);
    } catch (error) {
      // A transport failure produced no body, so there is nothing to store —
      // the request is only visible in the report. Recorded as a path plus a
      // message; no header, and therefore no token, can reach here.
      draft.fail(path, null, error.toString());
      return null;
    }

    await _snapshots.record(response);

    if (response.statusCode == 401) {
      draft.fail(path, 401, 'session expired');
      throw const _SessionExpired();
    }
    if (!response.isSuccess) {
      draft.fail(path, response.statusCode, 'HTTP ${response.statusCode}');
      return null;
    }

    draft.fetched++;
    return response;
  }

  /// Reads the topic ids and their `last_touched` out of one `recent_items`
  /// page, skipping anything it cannot use.
  ///
  /// Only one page is ever fetched. `recent_items` returned 20 entries of a
  /// `total_count` of 105 and **the pagination parameter has never been
  /// observed** — no capture of StudyGo's own client showed one. Guessing at
  /// `?page=`, `?offset=` or `?limit=` would mean probing their server for a
  /// parameter nobody has seen, which spec §3.2 rules out. The gap is
  /// therefore reported, not closed: see [SyncReport.recentItemsTotal]. When
  /// the parameter is eventually observed, this method is the only place that
  /// changes.
  List<_RecentTopic> _readRecentItems(String body, _ReportDraft draft) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      // A 200 that is not JSON: a maintenance page, or a shape change. The
      // body is already stored, so this is recoverable later; right now the
      // only honest thing to report is that nothing was traversed.
      draft.incomplete = true;
      return const [];
    }

    final items = _at(decoded, 'recent_items');
    if (items is! List) {
      draft.incomplete = true;
      return const [];
    }

    draft.recentItemsReceived = items.length;
    final total = _at(decoded, 'total_count');
    draft.recentItemsTotal = total is int ? total : items.length;
    if (draft.recentItemsTotal > draft.recentItemsReceived) {
      draft.incomplete = true;
    }

    final topics = <_RecentTopic>[];
    for (final item in items) {
      final link = _at(item, 'link');
      final type = _at(link, 'type');
      if (type != 'topic') {
        // The feed carries other kinds — lists, for one. Their ids live in a
        // different namespace, so requesting one as a topic id would be both
        // wrong and a request for a resource nobody observed being asked for
        // in that form. Counted and left alone.
        if (link == null) {
          // Not "a kind we skip" but "an entry we could not read at all" —
          // the item was not an object, or carried no link. Something real is
          // being missed, so the run is not complete.
          draft.unreadableItems++;
          draft.incomplete = true;
        } else {
          draft.nonTopicItems++;
        }
        continue;
      }

      final id = _at(link, 'id');
      final timestamp = _at(_at(item, 'last_touched'), 'timestamp');
      if (id is! int || timestamp is! int) {
        // A topic with no id cannot be fetched and a topic with no timestamp
        // cannot be compared, so either one would have to be fetched blindly
        // on every single sync. Dropped, and the run is marked incomplete
        // because something real is being missed.
        draft.unreadableItems++;
        draft.incomplete = true;
        continue;
      }
      topics.add(_RecentTopic(id, timestamp));
    }
    return topics;
  }

  /// Reads `topic.exercises[].id` — completed attempts — out of a topic body.
  ///
  /// `topic.exercise_id` sits next to this list and is deliberately not
  /// followed: spec §4 records it as the next or in-progress attempt, so it
  /// has no results to fetch and asking for them would spend two requests per
  /// topic per sync on a pair of 404s.
  List<int> _readExerciseIds(String body, _ReportDraft draft) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      draft.incomplete = true;
      return const [];
    }

    final exercises = _at(_at(decoded, 'topic'), 'exercises');
    if (exercises is! List) {
      // A topic with no exercises is ordinary — one never practised has none —
      // so this is not marked incomplete and not counted as a failure.
      return const [];
    }
    return [
      for (final exercise in exercises)
        if (_at(exercise, 'id') case final int id) id,
    ];
  }

  /// `source[key]`, or null if [source] is not a map. Keeps every read above
  /// total: StudyGo's payloads are not validated by anything, so a cast that
  /// could throw would turn a shape change into a crashed sync.
  static Object? _at(Object? source, String key) =>
      source is Map ? source[key] : null;
}

/// A topic id from `recent_items` and the epoch seconds beside it.
class _RecentTopic {
  final int topicId;
  final int lastTouched;

  const _RecentTopic(this.topicId, this.lastTouched);
}

/// Thrown on a 401 to unwind the whole traversal at once.
///
/// Control flow by exception, chosen deliberately over a sentinel return. A
/// 401 means every remaining request is guaranteed to fail, so continuing is
/// not degraded operation — it is hammering someone else's server with calls
/// that cannot succeed. A sentinel makes that correctness property depend on
/// every future caller of `_fetchAndRecord` remembering to check it; an
/// exception makes forgetting impossible.
class _SessionExpired implements Exception {
  const _SessionExpired();
}

/// Mutable accumulator behind the immutable [SyncReport].
///
/// Private, and never returned: the report a caller receives cannot be edited
/// after the fact, so a stored or displayed one always describes the run that
/// produced it.
class _ReportDraft {
  final DateTime startedAt = DateTime.now();

  int requested = 0;
  int fetched = 0;
  int skipped = 0;
  int topicsFetched = 0;
  int topicsSkipped = 0;
  int exercisesFetched = 0;
  int exercisesSkipped = 0;
  int nonTopicItems = 0;
  int unreadableItems = 0;
  int recentItemsReceived = 0;
  int recentItemsTotal = 0;
  bool incomplete = false;
  bool sessionExpired = false;
  final List<SyncFailure> failures = [];

  /// Per-run memo of exercises already handled, so an exercise reachable from
  /// two topics costs one pair of requests rather than two.
  final Map<int, bool> exerciseOutcomes = {};

  void fail(String endpoint, int? statusCode, String reason) {
    failures.add(SyncFailure(
      endpoint: endpoint,
      statusCode: statusCode,
      reason: reason,
    ));
  }

  SyncReport build() => SyncReport(
        requested: requested,
        fetched: fetched,
        skipped: skipped,
        // Derived rather than counted separately: every failure appends
        // exactly one entry, so two counters could only ever disagree.
        failed: failures.length,
        incomplete: incomplete,
        sessionExpired: sessionExpired,
        recentItemsReceived: recentItemsReceived,
        recentItemsTotal: recentItemsTotal,
        topicsFetched: topicsFetched,
        topicsSkipped: topicsSkipped,
        exercisesFetched: exercisesFetched,
        exercisesSkipped: exercisesSkipped,
        nonTopicItems: nonTopicItems,
        unreadableItems: unreadableItems,
        failures: failures,
        startedAt: startedAt,
        finishedAt: DateTime.now(),
      );
}
