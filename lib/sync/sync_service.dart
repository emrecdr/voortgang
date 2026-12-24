import 'dart:async' show TimeoutException;
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:http/http.dart' show ClientException;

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
/// fetch. Steady state is the account's own calls and the practice list:
/// about eleven requests while that list holds 105 items, one more per twenty
/// items it grows by — see [_readAllRecentItems] — and one for each chapter
/// StudyGo suggests.
///
/// ```
/// 1. userData, itemsOverview, scheduledLessons   3 calls, always
///    publicLessons, recommended lessons          1 each, when the profile
///                                                names a year and an id
/// 2. recentItems, a page at a time               total ÷ 20 calls (6 at 105)
/// 3. topic(id)      for each recent item whose last_touched advanced
/// 4. results(id), questions(id)  for each exercise id not already stored
/// 5. chapter(id)    for each chapter StudyGo suggests, and once more for one
///                   that has left the suggestions; then step 4 for its last
///                   finished test
/// ```
///
/// Steps 3 and 4 are the only unbounded parts and both are gated on change.
/// They are also paced and capped rather than issued as fast as the network
/// allows — see [defaultRequestInterval] and [defaultMaxRequests] — because a
/// first backfill is the one run where "gated on change" gates nothing.
///
/// Nothing here interprets a response for meaning. It reads only the fields
/// that decide the next request: `recent_items[].link.{type,id}`,
/// `last_touched.timestamp`, `total_count`, `topic.exercises[].id`,
/// `to_practice[].{type,id}` and `chapter.finished_diagnostic_exercise_id`.
/// Everything else stays raw in [SnapshotStore] for the parser in Phase 3,
/// which is what keeps an upstream format change from corrupting stored
/// history.
class SyncService {
  /// Gap left between one request and the next.
  ///
  /// A first backfill is ~105 topic calls plus two per exercise. Issued back
  /// to back that is a burst no human browsing StudyGo could produce, which
  /// makes it both rude and the most conspicuous thing this app does all
  /// week. 250 ms holds it to four requests a second — under what opening a
  /// single StudyGo page fans out to — while still finishing a full page of
  /// `recent_items` in well under a minute.
  static const Duration defaultRequestInterval = Duration(milliseconds: 250);

  /// Requests one run may issue before it stops and reports incomplete.
  ///
  /// A ceiling on the *run*, not on the work: the next run resumes from the
  /// bookmarks this one wrote, so the cap costs a delay, never data. It is
  /// here so that a bug in the traversal — a topic list that cycles, a
  /// bookmark that never advances, a fan-out nobody predicted — costs 150
  /// requests and a visible [SyncReport.budgetExhausted] instead of running
  /// unbounded against someone else's server.
  ///
  /// 150 clears a first backfill of the one page `recent_items` returns (4
  /// fixed + 20 topics + two per exercise) at the fan-out observed on
  /// 2026-08-25. A heavier page does not fail, it takes two runs.
  ///
  /// A ceiling of roughly six or below can livelock: the four fixed calls
  /// plus one topic body consume it, leaving nothing for that topic's
  /// exercises, so no bookmark is ever written and every run repeats the same
  /// requests. The exact floor depends on how many exercises hang off the
  /// widest topic, which is why nothing enforces it — only that the ceiling
  /// is positive at all.
  static const int defaultMaxRequests = 150;

  /// Transport failures in a row before the run gives up on the network.
  ///
  /// A separate ceiling from [defaultMaxRequests] because it bounds a
  /// different thing: that one bounds how much this app asks of StudyGo, and
  /// this one bounds how long a parent watches a spinner for a run that
  /// cannot succeed.
  ///
  /// **Without it a dead connection costs the full budget.** A transport
  /// failure is recorded and the traversal continues to the next request, so
  /// with the Wi-Fi off, or a connection that accepts and never answers,
  /// every one of the 150 requests is attempted. At `StudyGoClient`'s 20
  /// second timeout that is fifty minutes of "Sync now" before the report
  /// arrives, and the report says only that everything failed — which was
  /// knowable after the third attempt.
  ///
  /// Three, and *consecutive*, so one flaky endpoint cannot end a healthy
  /// run: each request in the traversal addresses a different path, so three
  /// in a row failing at the transport is the network and not the resource.
  /// The counter resets on any response that answers, including a 500 — a
  /// server that answers with an error is a server that can be reached.
  ///
  /// A success without the object that was asked for counts as no answer. It is
  /// a maintenance page, or a field StudyGo renamed — and since nothing is
  /// bookmarked on one, a rename would have the whole list asked for again on
  /// every sync.
  static const int maxConsecutiveUnanswered = 3;

  /// How many pages of `recent_items` one run will walk.
  ///
  /// Ten, against a page of 20 and an observed `total_count` of 105 — six
  /// pages covers that with room for the list to grow. The cap exists for the
  /// case where it is not paging at all: an `offset` StudyGo chooses to
  /// ignore hands back page one indefinitely, and without a ceiling the walk
  /// would spend every request the run is allowed re-reading the same twenty
  /// topics. Deduplication makes that harmless; the cap makes it cheap.
  static const int _maxRecentItemsPages = 10;

  final StudyGoClient _client;
  final SnapshotStore _snapshots;
  final TopicStateStore _topicStates;
  final Duration _requestInterval;
  final int _maxRequests;
  final Future<void> Function(Duration) _delay;

  /// Asked before each request, so a run can be stopped without waiting for
  /// it to finish.
  ///
  /// **Cooperative, because nothing else works.** A `CancelableOperation`
  /// cannot abort a future already parked on an `await` — it stops the caller
  /// listening and leaves the work running — and the one other lever,
  /// closing the `http.Client`, would break the client this app shares across
  /// every later request. A dependency exists that threads cancellation
  /// through the socket; it is not worth adding for a button, when the
  /// traversal already stops at a boundary of its own every 250 ms.
  ///
  /// The cost is honest and bounded: a request already in flight is still
  /// waited for, so stopping takes up to one `StudyGoClient` timeout.
  final bool Function() _shouldCancel;

  /// [delay] exists to be replaced. A paced backfill spends tens of seconds
  /// asleep, and a test suite that spent them is a suite nobody runs — so
  /// tests pass a recorder that returns immediately and assert on *what was
  /// awaited*, which is both faster and a stronger claim than a stopwatch
  /// could make. It is the pause that is injected, not the clock, because the
  /// thing worth asserting on is where the traversal chose to wait.
  // Named parameters that differ from the private field names, and therefore
  // plain assignment rather than initializing formals — the same trade
  // `StudyGoClient` makes for the same reason. An initializing formal has to
  // reuse the field's name, so `this._snapshots` would give callers outside
  // this library a parameter they cannot name.
  SyncService({
    required StudyGoClient client,
    required SnapshotStore snapshots,
    required TopicStateStore topicStates,
    Duration requestInterval = defaultRequestInterval,
    int maxRequests = defaultMaxRequests,
    Future<void> Function(Duration) delay = _sleep,
    bool Function() shouldCancel = _never,
  })  : assert(maxRequests > 0, 'a run that may issue no requests is not a run'),
        // ignore: prefer_initializing_formals
        _client = client,
        // ignore: prefer_initializing_formals
        _snapshots = snapshots,
        // ignore: prefer_initializing_formals
        _topicStates = topicStates,
        // ignore: prefer_initializing_formals
        _requestInterval = requestInterval,
        // ignore: prefer_initializing_formals
        _maxRequests = maxRequests,
        // ignore: prefer_initializing_formals
        _delay = delay,
        // ignore: prefer_initializing_formals
        _shouldCancel = shouldCancel;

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
    } on _Refused {
      // Recorded like an expiry rather than rethrown, and for the same
      // reason: the counters from before it happened are worth as much as the
      // flag. `incomplete` is the honest summary — the run stopped early and
      // the store has a gap — and the refusing path is already in the failure
      // list with its status beside it.
      draft.incomplete = true;
    } on _Cancelled {
      // Recorded, not rethrown, like every other stop: the parent pressed
      // Stop on a run that had already fetched and stored things, and those
      // counters are the answer to "what did I get before I stopped it".
      draft.cancelled = true;
      draft.incomplete = true;
    } on _NetworkLost {
      // Recorded like a refusal, not rethrown, and for the reason each of the
      // three above gives: whatever was fetched before the connection went is
      // stored and bookmarked, and the counters describing it are worth as
      // much as the flag. The transport failures are already in the failure
      // list with their messages, which is where "the Wi-Fi is off" and
      // "StudyGo stopped answering" are told apart.
      draft.unreachable = true;
      draft.incomplete = true;
    } on _BudgetExhausted {
      // Not a failure and not an error: the run did exactly as much as it was
      // allowed to and stopped on a boundary it chose. Everything fetched
      // before this point is stored and bookmarked, so the flag means "call
      // sync again", not "something went wrong".
      draft.budgetExhausted = true;
      draft.incomplete = true;
    }
    return draft.build();
  }

  Future<void> _traverse(_ReportDraft draft) async {
    // Step 1. Cheap, fixed, and none of them gates anything below, so a
    // failure here costs its own data and nothing else.
    final profile = await _fetchAndRecord(Endpoints.userData, draft);
    await _fetchAndRecord(Endpoints.itemsOverview, draft, optional: true);
    await _fetchAndRecord(Endpoints.scheduledLessons, draft, optional: true);

    // Step 1b. The tutoring catalogue — what the child *could* book, as
    // opposed to what `scheduled_lessons` says is booked or suggested.
    //
    // It hangs off the profile because its path is filtered by school year,
    // and the year comes from `get_user_data`'s `formatted_grade` rather than
    // from anything this app decides. So this is the one step 1 request that
    // is not fixed, and the only one that can be skipped: no readable year
    // means no request. Asking with a guessed year would return a full,
    // plausible catalogue belonging to somebody else's child.
    //
    // Its failure costs nothing else, like the rest of step 1.
    final year = profile == null ? null : schoolYearFrom(profile.body);
    if (year != null) {
      await _fetchAndRecord(
        Endpoints.publicLessons(
          schoolTrack: year.schoolTrack,
          gradeNumber: year.gradeNumber,
        ),
        draft,
        optional: true,
      );
    }

    // Step 1c. The account's own recommendations, which are **not** the ones
    // `scheduled_lessons` returns — see `Endpoints.recommendedLessonsFor`.
    // Same shape as step 1b: it hangs off the profile because the id is in
    // its path, and no id means no request rather than a guessed one.
    final userId = profile == null ? null : userIdFrom(profile.body);
    if (userId != null) {
      await _fetchAndRecord(Endpoints.recommendedLessonsFor(userId), draft,
          optional: true);
    }

    await _syncTopics(draft);

    // Step 5. Chapter tests, which no topic lists. After the topics, which
    // carry the practice: a run that stops early should stop here.
    await _syncChapterTests(draft);
  }

  /// The topics practised since the last run, and their exercises.
  Future<void> _syncTopics(_ReportDraft draft) async {
    // Step 2. The pages the rest of the traversal depends on.
    final items = await _readAllRecentItems(draft);
    if (items == null) {
      // Without the topic list there is nothing to be incremental *about*.
      // Stopping is not a degraded mode: re-walking stored topic ids would
      // spend a hundred requests to learn what one call would have said.
      draft.incomplete = true;
      return;
    }
    final bookmarks = await _topicStates.lastTouchedByTopic();

    // Topic ids named by a response but absent from the recent list. Filled
    // as the traversal goes and drained afterwards, so a parent named by the
    // last topic is still reached.
    final discovered = <int>{};

    // Steps 3 and 4.
    for (final item in items) {
      final bookmark = bookmarks[item.topicId];
      if (bookmark != null && bookmark >= item.lastTouched) {
        // The only line in this file that produces the steady state the whole
        // design rests on. `>=` rather than `>` because a clock that went
        // backwards upstream is not evidence of practice.
        draft.topicsSkipped++;
        draft.skipped++;
        // Its parents, from the body already stored. The bookmark is written
        // before the parents are followed, so a run cut short in between —
        // the budget, Stop, a 401, the network — left every later run
        // skipping this topic and never naming them again. A store read, not
        // a request.
        final stored = await _snapshots.latestSuccessfulFor(
            _client.urlFor(Endpoints.topic(item.topicId)).toString(),
            holding: 'topic');
        if (stored != null) discovered.addAll(_readParentTopicIds(stored.raw));
        continue;
      }

      // Gone, unless it has been touched since: practice after the refusals is
      // evidence that the topic is back.
      if (await _isGone(
        Endpoints.topic(item.topicId),
        holding: 'topic',
        since: DateTime.fromMillisecondsSinceEpoch(item.lastTouched * 1000),
      )) {
        draft.topicsSkipped++;
        draft.skipped++;
        continue;
      }

      final topic = await _fetchAndRecord(Endpoints.topic(item.topicId), draft,
          holding: 'topic');
      if (topic == null) {
        // No bookmark is written, so the next run retries this topic. That is
        // the entire retry mechanism: absence of a bookmark, not a queue.
        draft.incomplete = true;
        continue;
      }
      draft.topicsFetched++;

      var complete = true;
      for (final exerciseId in _readExerciseIds(topic.body)) {
        if (!await _syncExercise(exerciseId, draft)) complete = false;
      }

      // Topics this one names as its parents. Following them is how the
      // traversal reaches practice `recent_items` never mentions — its first
      // page is 20 of 105 and the parameter for the rest has never been
      // observed, so without this the record stops at whatever is recent.
      //
      // This is link-following, not enumeration. The id came out of StudyGo's
      // own response and `topics/{id}` is an endpoint their client calls;
      // nothing here invents an address, which is the line spec §3.2 draws.
      // Guessing `?page=2` would cross it. This does not.
      discovered.addAll(_readParentTopicIds(topic.body));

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

    await _followDiscovered(discovered, items, draft);
  }

  /// Fetches topics the responses named but the recent list did not.
  ///
  /// Deliberately shallower than the main loop: it takes the topic detail,
  /// which carries `last_practiced_at`, `correctness_percentage` and the
  /// exercise ids, and it follows the exercises — but it does not recurse
  /// into *their* parents. One hop keeps the work bounded and predictable,
  /// and a second hop would be discovering topics two removes from anything
  /// the child has touched recently.
  ///
  /// No bookmark is written. A discovered topic has no `last_touched` to
  /// bookmark against — that number only exists in `recent_items` — so the
  /// next run would have nothing to compare and would refetch it. The
  /// already-stored check on its exercises is what keeps that cheap.
  Future<void> _followDiscovered(
    Set<int> discovered,
    List<_RecentTopic> alreadyWalked,
    _ReportDraft draft,
  ) async {
    final walked = {for (final item in alreadyWalked) item.topicId};
    for (final topicId in discovered) {
      if (walked.contains(topicId)) continue;

      // A body already stored is read rather than fetched — and read, not
      // skipped: this pass used to `continue` here, so an exercise left
      // behind by a run that got the body and not the exercise was stranded
      // for good, and every later run reported clean. The exercise check
      // below costs no request for what is already stored.
      final url = _client.urlFor(Endpoints.topic(topicId)).toString();
      final stored =
          await _snapshots.latestSuccessfulFor(url, holding: 'topic');
      final String body;
      if (stored != null) {
        draft.skipped++;
        body = stored.raw;
      } else if (await _isGone(Endpoints.topic(topicId), holding: 'topic')) {
        draft.skipped++;
        continue;
      } else {
        final topic = await _fetchAndRecord(Endpoints.topic(topicId), draft,
            holding: 'topic');
        if (topic == null) {
          draft.incomplete = true;
          continue;
        }
        draft.topicsFetched++;
        draft.topicsDiscovered++;
        body = topic.body;
      }

      // The same completeness roll-up the main loop does. Dropping it here
      // was worse than untidy: this pass gates on
      // `hasSuccessfulObservationOf` the *topic body*, so once that lands the
      // topic is skipped on every later run. An exercise whose questions
      // endpoint failed was therefore stranded permanently, and the run
      // reported clean. A discovered topic has no `last_touched` to bookmark
      // against, so `incomplete` is the only signal available — and saying
      // so is what makes the next run's retry visible rather than silent.
      var complete = true;
      for (final exerciseId in _readExerciseIds(body)) {
        if (!await _syncExercise(exerciseId, draft)) complete = false;
      }
      if (!complete) draft.incomplete = true;
    }
  }

  /// Fetches the last finished test of each chapter StudyGo has suggested.
  ///
  /// A suggested chapter is asked for on every run, because nothing else says
  /// that a test was finished: `recent_items` never carries a chapter. StudyGo
  /// names the last test only, so an earlier one is on record here when a sync
  /// ran between the two.
  ///
  /// One that has left the suggestions is asked for until it has answered
  /// once: finishing the test can be what takes it off the list. After that
  /// its stored body still names a test a cut-short run did not get.
  Future<void> _syncChapterTests(_ReportDraft draft) async {
    const testKey = 'finished_diagnostic_exercise_id';
    // Null until a chapter has answered in this run.
    bool? testKeySeen;
    var failedInARow = 0;

    for (final (:chapterId, :leftAt) in await _suggestedChapters()) {
      final path = Endpoints.chapter(chapterId);
      final settled = leftAt == null
          ? null
          : await _snapshots.latestSuccessfulFor(
              _client.urlFor(path).toString(),
              holding: 'chapter',
              after: leftAt);

      final Object? chapter;
      if (settled != null) {
        draft.skipped++;
        chapter = _at(_decoded(settled.raw), 'chapter');
      } else if (await _isGone(path, holding: 'chapter')) {
        draft.skipped++;
        continue;
      } else {
        final response = await _fetchAndRecord(path, draft,
            holding: 'chapter', optional: true);
        if (response == null) {
          draft.incomplete = true;
          // One the account may not open costs itself. All of them would cost
          // a request each on every sync, since nothing settles a refusal. A
          // 404 is about its own chapter and settles itself.
          failedInARow =
              draft.failures.last.statusCode == 404 ? 0 : failedInARow + 1;
          if (failedInARow == maxConsecutiveUnanswered) return;
          continue;
        }
        failedInARow = 0;
        chapter = _at(_decoded(response.body), 'chapter');
        testKeySeen = (testKeySeen ?? false) ||
            (chapter is Map && chapter.containsKey(testKey));
      }

      switch (_at(chapter, testKey)) {
        case null:
          break;
        case final int testId:
          if (!await _syncExercise(testId, draft)) draft.incomplete = true;
        default:
          draft.incomplete = true;
      }
    }

    // StudyGo leaves some empty fields out, so one chapter without this one
    // says nothing. None of them having it means it is called something else
    // now, and tests are being missed where no other check would notice.
    if (testKeySeen == false) draft.incomplete = true;
  }

  /// Every chapter StudyGo has suggested, the ones it suggests now first.
  ///
  /// `leftAt` is the observation that first listed the suggestions without the
  /// chapter, or null while it is still among them. Read from every stored
  /// list rather than the last two: a run that stored the new list and did not
  /// get to the chapter would otherwise be the last to know of it.
  Future<List<({int chapterId, int? leftAt})>> _suggestedChapters() async {
    final leftAt = <int, int?>{};
    for (final answer in await _snapshots.successfulAnswersOf(
        _client.urlFor(Endpoints.itemsOverview).toString())) {
      final suggested = _readSuggestedChapterIds(answer.raw);
      if (suggested == null) continue;
      leftAt.updateAll((chapterId, left) =>
          suggested.contains(chapterId) ? null : left ?? answer.observation);
      for (final chapterId in suggested) {
        leftAt.putIfAbsent(chapterId, () => null);
      }
    }
    final chapters = [
      for (final MapEntry(:key, :value) in leftAt.entries)
        (chapterId: key, leftAt: value),
    ];
    return [
      ...chapters.where((chapter) => chapter.leftAt == null),
      ...chapters.where((chapter) => chapter.leftAt != null),
    ];
  }

  /// The chapters in an `items_overview` body, or null when it holds no list
  /// of suggestions. Its topics are left alone: they are reached through
  /// `recent_items` once there is practice on them.
  Set<int>? _readSuggestedChapterIds(String body) {
    final suggested = _at(_decoded(body), 'to_practice');
    if (suggested is! List) return null;
    return {
      for (final entry in suggested)
        if (_at(entry, 'type') == 'chapter')
          if (_at(entry, 'id') case final int id) id,
    };
  }

  /// [body] as JSON, or null when it is not JSON.
  static Object? _decoded(String body) {
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  /// The `parent_topics[].id` values in a topic-detail body.
  ///
  /// Reads nothing else and fails silently on a shape it does not recognise.
  /// A discovery pass that aborted a sync because one topic listed its
  /// parents oddly would trade data it has for data it might have got.
  /// Uses [_at] like the file's other two readers. It was written with a
  /// bare cast wrapped in `catch (_)`, which absorbed the very failure the
  /// cast admitted was possible — the thing [_at] exists to make impossible.
  Set<int> _readParentTopicIds(String body) {
    final parents = _at(_at(_decoded(body), 'topic'), 'parent_topics');
    if (parents is! List) return const {};
    return {
      for (final parent in parents)
        if (_at(parent, 'id') case final int id) id,
    };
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
    for (final (path, holding) in [
      (Endpoints.exerciseResults(exerciseId), 'exercise'),
      (Endpoints.exerciseQuestions(exerciseId), 'questions'),
    ]) {
      final url = _client.urlFor(path).toString();
      // A *successful* observation, not merely any observation: `record`
      // stores failures too, so the weaker test would retire an endpoint the
      // first time it errored. See SnapshotStore.hasSuccessfulObservationOf.
      if (await _snapshots.hasSuccessfulObservationOf(url, holding: holding)) {
        draft.skipped++;
        continue;
      }
      // Settled, not missing: asking every sync after kept the topic — and
      // the "did not get everything" warning — open for good.
      if (await _isGone(path, holding: holding)) {
        draft.skipped++;
        continue;
      }
      fetchedAnything = true;
      if (await _fetchAndRecord(path, draft, holding: holding) == null) {
        complete = false;
      }
    }

    if (fetchedAnything) {
      draft.exercisesFetched++;
    } else {
      draft.exercisesSkipped++;
    }
    draft.exerciseOutcomes[exerciseId] = complete;
    return complete;
  }

  /// How far apart two such answers must be to mean that an item has gone: an
  /// evening and the next morning. Closer together they can be one bad hour at
  /// StudyGo with Sync pressed twice, and giving up is for good.
  static const _settled = Duration(hours: 12);

  /// Whether [path] has gone, or never had what [holding] names: StudyGo's own
  /// answer over [_settled], with nothing better after it.
  ///
  /// Without this a topic that had gone was asked for on every sync,
  /// because the only thing that stops the asking is a bookmark or a stored
  /// body, and a 404 leaves neither. The answers stay in the store, so a
  /// version of this app that knows [holding] by another name finds it there.
  /// [since] leaves out the ones before a moment that would make them out of
  /// date.
  Future<bool> _isGone(String path,
          {required String holding, DateTime? since}) async =>
      await _snapshots.withoutAnswerFor(_client.urlFor(path).toString(),
          holding: holding, since: since) >=
      _settled;

  /// Issues one request, stores whatever came back, and returns it only if it
  /// was a 2xx with an answer in it. Null means "counted as a failure, carry
  /// on".
  ///
  /// [holding] names the object or list the answer must have at its top;
  /// without it, any JSON will do. A maintenance page can arrive as a 200.
  ///
  /// [optional] is for a part of StudyGo an account may not have. Refused, it
  /// costs itself; refused anywhere else, the run ends.
  ///
  /// Every response is recorded before it is judged, including the failures.
  /// A 401 is evidence about when the session expired and a 500 is evidence
  /// about when StudyGo was down; both answer "why is there no data for that
  /// week", and dropping them turns a knowable gap into a mystery.
  Future<RawResponse?> _fetchAndRecord(
    String path,
    _ReportDraft draft, {
    String? holding,
    bool optional = false,
  }) async {
    // Tested before the request is issued rather than after, and that ordering
    // is load-bearing: the throw always lands on the call that would have been
    // *next*, so a topic whose final exercise just succeeded still reaches its
    // `markSynced` in [_traverse]. Checking afterwards would let the budget
    // expire in the gap between the last exercise and the bookmark, and the
    // next run would re-fetch a topic it had in fact finished.
    if (draft.requested >= _maxRequests) throw const _BudgetExhausted();

    // Beside the budget check and before the request, which buys the same
    // guarantee its comment above describes: the throw lands on the call that
    // would have been next, so a topic whose last exercise just succeeded
    // still reaches its `markSynced` and is not re-fetched by the next run.
    if (_shouldCancel()) throw const _Cancelled();

    // Paced here, on the single line in this file that touches the network,
    // rather than in the traversal loops. A skipped topic and an exercise
    // already on disk never reach this method at all, so the steady-state
    // sync — a handful of requests against tens of skips — waits only for
    // the requests it makes, however many topics are on disk.
    //
    // Before the request, not after: a trailing wait would add a quarter
    // second to the end of every run for nobody's benefit. So the first
    // request of a run goes immediately and N requests cost N-1 intervals.
    if (draft.requested > 0) await _delay(_requestInterval);

    draft.requested++;

    final RawResponse response;
    try {
      response = await _client.fetch(path);
    } catch (error) {
      // A transport failure produced no body, so there is nothing to store —
      // the request is only visible in the report. Recorded as a path plus a
      // message for the three types that describe the network and nothing
      // else, and as a type for anything else.
      //
      // redaction-ok: the whole message for those three, deliberately, and
      // the only such place in the app. `SocketException` and
      // `TimeoutException` differ in ways a type alone loses, and telling
      // "the Wi-Fi is off" from "StudyGo stopped answering" is the whole
      // value of the failure list this feeds. **Not for anything else**: this
      // said no header could reach here, and dart:io's header check throws a
      // `FormatException` quoting the whole header — the Cookie header held
      // the token.
      //
      // redaction-ok: the three transport types only, for the reason above.
      draft.fail(
        path,
        null,
        error is SocketException ||
                error is TimeoutException ||
                error is ClientException
            ? error.toString()
            : '${error.runtimeType}',
      );
      draft.unanswered(endsRun: true);
      return null;
    }

    await _snapshots.record(response);

    if (response.isSuccess) {
      final answer = _decoded(response.body);
      final found = holding == null ? answer : _at(answer, holding);
      if (holding == null ? found == null : found is! Map && found is! List) {
        draft.fail(path, response.statusCode,
            holding == null ? 'not JSON' : 'no $holding in the answer');
        // Counted for a part this account may not have as well, and left to
        // the next request to end the run. The lesson pages are three in a
        // row before the practice list, and are not StudyGo.
        draft.unanswered(endsRun: !optional);
        return null;
      }
    }

    // Reset on any answer rather than on a 2xx: a server that answers with an
    // error can be reached, so whatever was wrong with the connection is over.
    draft.consecutiveUnanswered = 0;

    if (response.statusCode == 401) {
      draft.fail(path, 401, 'session expired');
      throw const _SessionExpired();
    }
    // **A refusal stops the run, the same way an expiry does.**
    //
    // Only 401 used to. Everything else was recorded and the loop went on to
    // the next request — and because a rejected topic never reaches
    // `markSynced`, no bookmark advances, so the next "Sync now" repeats the
    // identical climb. Up to 150 requests, back to back, against a server
    // that has already said no, with no growth in the interval between
    // attempts and nothing telling the parent that pressing again is
    // counter-productive.
    //
    // That is the one place this app's own constraint — access stays at "one
    // family reading their own data" — had a hole: a single account-level
    // refusal became a standing, repeatable full-budget hammer.
    //
    // **403 and 429 only, and 404 deliberately not.** These two mean the
    // server is refusing *this client*, so every later request in the run is
    // answered before it is sent. A 404 means one resource is gone — a topic
    // deleted since it was last listed — which is ordinary, affects nothing
    // else, and stopping on it would let one missing topic abort every sync
    // forever. 5xx stays per-request for the same reason: it is transient and
    // usually specific to what was asked for.
    //
    // A 403 for a part this account may not have is about that part. The
    // practice list comes after the lesson pages, so one refused page ended
    // every run before any practice was read.
    if (response.statusCode == 403 || response.statusCode == 429) {
      draft.fail(path, response.statusCode, 'refused');
      if (optional && response.statusCode == 403) return null;
      throw const _Refused();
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
  /// Every page of `recent_items`, or null if the first one failed.
  ///
  /// The first page reports `total_count`; each subsequent request asks for
  /// the next `offset`. `offset` is not a guess — StudyGo's own client was
  /// observed sending it (see [Endpoints.recentItemsFrom]); only the values
  /// are ours, and they are arithmetic on what the response itself reports.
  ///
  /// Four things stop the walk, and the belt-and-braces matters because the
  /// alternative is a loop against someone else's server:
  ///
  /// 1. enough items to satisfy `total_count`;
  /// 2. a page that returns nothing, which is the real end whatever the count
  ///    claimed;
  /// 3. a page that fails, which leaves the run `incomplete` rather than
  ///    pretending the walk finished;
  /// 4. a hard page cap, so a `total_count` that never arrives — or an
  ///    `offset` StudyGo quietly ignores, handing back page one forever —
  ///    costs a bounded number of requests instead of every request the run
  ///    is allowed.
  ///
  /// Failing (3) rather than continuing is deliberate: a hole in the middle
  /// of the list would silently under-report practice, and an incomplete run
  /// that says so is recoverable where a complete-looking one is not.
  Future<List<_RecentTopic>?> _readAllRecentItems(_ReportDraft draft) async {
    final all = <_RecentTopic>[];
    final seenTopicIds = <int>{};

    for (var page = 0; page < _maxRecentItemsPages; page++) {
      // Not `all.isEmpty ? 0 : …`. That looked like a guard for the first
      // page and was wrong in the only case it fired: `all` holds *topic*
      // entries while `recentItemsReceived` counts *every* entry, so a first
      // page of twenty non-topic items left `all` empty and asked for
      // offset 0 again. `returned` stayed twenty, the empty-page break never
      // fired, and the walk burned all ten pages re-reading page one —
      // against someone else's server. `recentItemsReceived` is zero before
      // the first page anyway, so the branch bought nothing.
      final offset = draft.recentItemsReceived;
      final response =
          await _fetchAndRecord(Endpoints.recentItemsFrom(offset), draft,
              holding: 'recent_items');

      if (response == null) {
        if (page == 0) return null;
        draft.incomplete = true;
        break;
      }

      final before = draft.recentItemsReceived;
      final items = _readRecentItems(response.body, draft);
      final returned = draft.recentItemsReceived - before;

      // Deduplicated because an ignored `offset` returns page one again, and
      // walking the same twenty topics five times would look like progress
      // while being none.
      for (final item in items) {
        if (seenTopicIds.add(item.topicId)) all.add(item);
      }

      if (returned == 0) break;
      if (draft.recentItemsTotal > 0 &&
          draft.recentItemsReceived >= draft.recentItemsTotal) {
        break;
      }
    }

    if (draft.recentItemsTotal > draft.recentItemsReceived) {
      draft.incomplete = true;
    }
    return all;
  }

  /// Reads one page. [_readAllRecentItems] walks the rest.
  ///
  /// `recentItemsReceived` accumulates across pages rather than being set, so
  /// the report counts what the whole walk saw and not just its last request.
  List<_RecentTopic> _readRecentItems(String body, _ReportDraft draft) {
    final decoded = _decoded(body);
    final items = _at(decoded, 'recent_items');
    if (items is! List) {
      draft.incomplete = true;
      return const [];
    }

    draft.recentItemsReceived += items.length;
    final total = _at(decoded, 'total_count');
    if (total is int) draft.recentItemsTotal = total;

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
          final kind = _kindName(type);
          draft.nonTopicKinds[kind] = (draft.nonTopicKinds[kind] ?? 0) + 1;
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
  /// has no results to fetch yet.
  ///
  /// **The cost of following it is expected, not measured.** This said the
  /// two requests would come back "a pair of 404s" until 2026-09-09, which
  /// read as an observation and is not one — nothing in this repository
  /// records that request ever being made. The only 404 on record is
  /// `PHASE1-HANDOVER.md`'s, and it is about the 2016 WRTS `/results` and
  /// `/lists` paths, which are a different question entirely. What is
  /// actually known is the shape of the capture: in `topic_detail.json` the
  /// topic carrying `exercise_id: 409016547` has no matching entry in
  /// `exercises`, so there is no `finished_at` for it and nothing for the
  /// results endpoint to describe.
  ///
  /// Settling it costs one request against a live account with an exercise
  /// part-finished. Until somebody makes it, the reason to skip the id is
  /// that an unfinished attempt has no result worth two requests a topic —
  /// not that the server has been seen refusing.
  static List<int> _readExerciseIds(String body) {
    final exercises = _at(_at(_decoded(body), 'topic'), 'exercises');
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

  /// A `link.type` as it may be repeated in a report: StudyGo's own enum
  /// value when it looks like one, and `other` when it does not — so a field
  /// that ever carried a title or an id could not be echoed onto a screen
  /// that gets copied.
  static String _kindName(Object? type) =>
      type is String && _enumValue.hasMatch(type) ? type : 'other';

  static final RegExp _enumValue = RegExp(r'^[a-z][a-z0-9_]{0,39}$');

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

/// The account's own id, read out of `get_user_data`.
///
/// `Endpoints.recommendedLessonsFor` puts it in a path, so it has to come
/// from the response rather than from anywhere this app decides. Null when
/// the body cannot be read or the field is missing or not an int — and null
/// means *do not ask*, for the same reason [schoolYearFrom] does: a request
/// built around a guessed id either 404s or, worse, answers about somebody
/// else.
Map<Object?, Object?>? _decodedMap(String raw) {
  try {
    final body = jsonDecode(raw);
    return body is Map ? body : null;
  } on FormatException {
    // Swallowed rather than reported, and the message never travels with it:
    // a `FormatException` from `jsonDecode` quotes the text that failed to
    // parse, which here is a response body. See `redaction_guard_test.dart`.
    return null;
  }
}

int? userIdFrom(String rawUserData) {
  final body = _decodedMap(rawUserData);
  if (body == null) return null;
  final id = body['id'];
  return id is int ? id : null;
}

/// The school year a child is in, read out of `get_user_data`.
///
/// `Endpoints.publicLessons` needs a school track and a year number, and
/// neither is ours to pick: StudyGo reports `formatted_grade` — "1 havo" —
/// and this is the one place that string is turned into the two values the
/// path takes.
///
/// Top-level and pure for the same reason `observableEndpoint` is: it is
/// string work with rules worth testing, and testing it through a sync run
/// would mean standing up a fake server to assert a split on a space.
///
/// **Order-independent.** One sample is not a format. The number is whichever
/// token parses as one and the track is whichever does not, so "havo 1" reads
/// the same as "1 havo" — a cheap insurance against the one thing about this
/// field that has been observed exactly once.
///
/// Null when the body cannot be read, when the field is absent, or when it
/// does not hold both parts. Null means *do not ask*: a catalogue fetched for
/// a guessed year would come back full of lessons for somebody else's child,
/// which reads as an answer rather than as a failure. `formatted_grade` is
/// already nullable in [ProfileSnapshot] because the same response carries
/// `needs_to_fill_education_details`.
({int gradeNumber, String schoolTrack})? schoolYearFrom(String rawUserData) {
  final body = _decodedMap(rawUserData);
  if (body == null) return null;
  final grade = body['formatted_grade'];
  if (grade is! String) return null;

  int? number;
  String? track;
  for (final token in grade.trim().split(RegExp(r'\s+'))) {
    if (token.isEmpty) continue;
    final asNumber = int.tryParse(token);
    if (asNumber != null) {
      number ??= asNumber;
    } else {
      track ??= token.toLowerCase();
    }
  }
  if (number == null || track == null) return null;
  return (gradeNumber: number, schoolTrack: track);
}

/// StudyGo refused this client, rather than this request.
///
/// Its own type rather than reusing [_SessionExpired]: telling a parent the
/// session expired when the server said 403 sends them to re-sign-in for a
/// fault that signing in will not fix, and an expiry has a remedy they can
/// apply while a refusal does not.
class _Refused implements Exception {
  const _Refused();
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

/// Thrown when the caller's [SyncService._shouldCancel] said to stop.
///
/// An exception rather than a `break`, for the reason [_BudgetExhausted]
/// gives: unwinding skips the `markSynced` of the topic in progress, so the
/// next run finishes it rather than trusting a bookmark for work that was
/// interrupted.
class _Cancelled implements Exception {
  const _Cancelled();
}

/// Thrown when [SyncService.maxConsecutiveUnanswered] requests in a row got no
/// answer: no server, or one that said nothing this app asked for.
///
/// An exception rather than a flag checked by the loops, for the reason
/// [_BudgetExhausted] gives: unwinding skips the `markSynced` of the topic in
/// progress, so a run cut off mid-topic leaves it unbookmarked and the next
/// run finishes it. A `break` would have to decide what a half-traversed
/// topic means; not arriving there cannot get that wrong.
class _NetworkLost implements Exception {
  const _NetworkLost();
}

/// Thrown when a run has issued as many requests as it was allowed.
///
/// An exception for the same reason [_SessionExpired] is one: the ceiling can
/// only be enforced where requests are issued, and a sentinel return would
/// make that enforcement depend on every loop above remembering to check it.
///
/// Unwinding rather than breaking out of the loops is also what keeps the stop
/// safe. It skips the `markSynced` of the topic in progress, so a run that
/// stopped halfway through a topic's exercises leaves that topic unbookmarked
/// and the next run finishes it. Breaking cleanly out to the end of
/// [SyncService._traverse] would have to decide what to do about a
/// half-traversed topic; not arriving there at all cannot get that wrong.
class _BudgetExhausted implements Exception {
  const _BudgetExhausted();
}

/// The real pause between requests, and the default for `SyncService.delay`.
///
/// A top-level function rather than a closure because a default value has to
/// be a constant expression, and a tear-off is one.
Future<void> _sleep(Duration duration) => Future<void>.delayed(duration);

/// The default for `SyncService.shouldCancel`: nothing ever asks it to stop.
///
/// A top-level function for the reason [_sleep] is one — a default value has
/// to be a constant expression, and a tear-off is one.
bool _never() => false;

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

  /// Of [topicsFetched], how many were reached by following an id a response
  /// named rather than by reading the recent list. Worth counting separately:
  /// it is the number that says how much of the record exists only because
  /// the traversal follows links, which matters while `recent_items`
  /// pagination is unavailable.
  int topicsDiscovered = 0;
  int exercisesFetched = 0;
  int exercisesSkipped = 0;
  final nonTopicKinds = <String, int>{};
  int unreadableItems = 0;
  int recentItemsReceived = 0;
  int recentItemsTotal = 0;

  /// Requests since the last one that was answered. See
  /// [SyncService.maxConsecutiveUnanswered].
  ///
  /// Not on the report: it is scaffolding for one decision during the run,
  /// and after the run the failure list says everything about it that is
  /// true afterwards.
  int consecutiveUnanswered = 0;

  /// Counts a request nothing answered, and ends the run at the last one it
  /// allows when [endsRun].
  void unanswered({required bool endsRun}) {
    consecutiveUnanswered++;
    if (endsRun &&
        consecutiveUnanswered >= SyncService.maxConsecutiveUnanswered) {
      throw const _NetworkLost();
    }
  }

  bool incomplete = false;
  bool sessionExpired = false;
  bool budgetExhausted = false;
  bool cancelled = false;
  bool unreachable = false;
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
        budgetExhausted: budgetExhausted,
        cancelled: cancelled,
        unreachable: unreachable,
        recentItemsReceived: recentItemsReceived,
        recentItemsTotal: recentItemsTotal,
        topicsFetched: topicsFetched,
        topicsDiscovered: topicsDiscovered,
        topicsSkipped: topicsSkipped,
        exercisesFetched: exercisesFetched,
        exercisesSkipped: exercisesSkipped,
        nonTopicKinds: nonTopicKinds,
        unreadableItems: unreadableItems,
        failures: failures,
        startedAt: startedAt,
        finishedAt: DateTime.now(),
      );
}
