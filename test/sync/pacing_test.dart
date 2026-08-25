import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/api/endpoints.dart';
import 'package:studygo_tracker/api/studygo_client.dart';
import 'package:studygo_tracker/session/session_cookies.dart';
import 'package:studygo_tracker/store/database.dart';
import 'package:studygo_tracker/sync/sync_service.dart';

// The fake and the body builders come from the traversal suite rather than
// being copied here. Two fakes would drift, and the moment they did, a pacing
// test would be proving something about a StudyGo that the traversal tests
// never face. `show` keeps that file's `main` out of this one.
import 'sync_service_test.dart' show FakeStudyGo, recentItemsBody, topicBody;

/// Stands in for the wall-clock wait, and records what it was asked to wait.
///
/// Asserting on the recorded durations rather than on elapsed time is not a
/// convenience: a stopwatch can only show that *some* time passed, while this
/// shows exactly how many gaps were left and how long each was, and it does
/// so in microseconds. A real 250 ms pause would put a single backfill test
/// at half a minute, which is how suites stop being run.
class RecordedDelays {
  final List<Duration> calls = [];

  /// 1-based index of the wait that dies instead of returning, standing in for
  /// the process being killed between two requests — the interruption a
  /// resumable backfill has to survive. Wait *n* happens immediately before
  /// request *n + 1*, because the first request of a run is never paced.
  int? interruptAt;

  Future<void> record(Duration duration) async {
    calls.add(duration);
    if (calls.length == interruptAt) throw const ProcessKilled();
  }
}

/// What the injected delay throws to simulate the app dying mid-backfill.
/// Deliberately not something `SyncService` catches: a killed process does not
/// get to write a [SyncReport].
class ProcessKilled implements Exception {
  const ProcessKilled();
}

void main() {
  late AppDatabase db;
  late SnapshotStore snapshots;
  late TopicStateStore topicStates;
  late FakeStudyGo api;
  late RecordedDelays delays;

  const baseUrl = 'https://api.studygo.test';

  setUp(() {
    db = AppDatabase.memory();
    snapshots = SnapshotStore(db);
    topicStates = TopicStateStore(db);
    api = FakeStudyGo();
    delays = RecordedDelays();
    api.serve(Endpoints.userData, '{"streak":{"count":13}}');
    api.serve(Endpoints.itemsOverview, '{"to_practice":[]}');
    api.serve(Endpoints.scheduledLessons, '{"scheduled_lessons":[]}');
  });

  tearDown(() => db.close());

  SyncService buildService({Duration? interval, int? maxRequests}) =>
      SyncService(
        client: StudyGoClient(
          httpClient: api.client,
          session: const SessionCookies({
            StudyGoClient.authCookieName: 'tok-fake',
          }),
          baseUrl: baseUrl,
        ),
        snapshots: snapshots,
        topicStates: topicStates,
        requestInterval: interval ?? SyncService.defaultRequestInterval,
        maxRequests: maxRequests ?? SyncService.defaultMaxRequests,
        delay: delays.record,
      );

  const fixedCalls = [
    Endpoints.userData,
    Endpoints.itemsOverview,
    Endpoints.scheduledLessons,
    Endpoints.recentItems,
  ];

  /// A backfill of two topics with two exercises each: 4 + 2 + 8 requests.
  void serveTwoTopicsWithExercises({required int lastTouched}) {
    api.serve(
      Endpoints.recentItems,
      recentItemsBody({1620: lastTouched, 1618: lastTouched}),
    );
    api.serve(Endpoints.topic(1620), topicBody(1620, [409016402, 409016403]));
    api.serve(Endpoints.topic(1618), topicBody(1618, [409016404, 409016405]));
    for (final id in [409016402, 409016403, 409016404, 409016405]) {
      api.serve(Endpoints.exerciseResults(id), '{"exercise":{"id":$id}}');
      api.serve(Endpoints.exerciseQuestions(id), '{"questions":[]}');
    }
  }

  group('pacing', () {
    test('waits between requests but not before the first', () async {
      api.serve(Endpoints.recentItems, recentItemsBody({}));

      await buildService().sync();

      expect(api.requests, fixedCalls);
      expect(delays.calls, hasLength(api.requests.length - 1),
          reason: 'N requests leave N-1 gaps; a trailing wait helps nobody');
      expect(delays.calls,
          everyElement(SyncService.defaultRequestInterval));
    });

    test('waits the interval it was given', () async {
      api.serve(Endpoints.recentItems, recentItemsBody({}));

      await buildService(interval: const Duration(milliseconds: 40)).sync();

      expect(delays.calls, everyElement(const Duration(milliseconds: 40)));
    });

    test('defaults to a quarter second and a ceiling of 150', () {
      // Asserted as literals, like the endpoint catalogue, so that changing
      // either — the two numbers spec §3.2 is judged on — has to be deliberate.
      expect(SyncService.defaultRequestInterval,
          const Duration(milliseconds: 250));
      expect(SyncService.defaultMaxRequests, 150);
    });

    test('paces the whole of a backfill, request by request', () async {
      serveTwoTopicsWithExercises(lastTouched: 1787500000);

      final report = await buildService().sync();

      expect(report.requested, 14);
      expect(delays.calls, hasLength(13));
    });

    test('a steady-state sync waits only for the four calls it makes',
        () async {
      // The point of putting the wait on the request path: skipping gets
      // cheaper as the store grows, and pausing per *item* would have made it
      // steadily more expensive instead.
      serveTwoTopicsWithExercises(lastTouched: 1787500000);
      await buildService().sync();

      api.requests.clear();
      delays.calls.clear();
      final second = await buildService().sync();

      expect(api.requests, fixedCalls);
      expect(delays.calls, hasLength(3));
      expect(second.skipped, greaterThan(0),
          reason: 'the skips are what must not have been waited for');
    });

    test('still paces after a request that failed', () async {
      // A dropped connection crossed the network just as far as a 200 did, so
      // the next request is no more entitled to go out immediately.
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1620: 1787500000, 1618: 1787400000}),
      );
      api.throwFor.add(Endpoints.topic(1620));
      api.serve(Endpoints.topic(1618), topicBody(1618, []));

      final report = await buildService().sync();

      expect(api.requests, hasLength(6));
      expect(delays.calls, hasLength(5));
      expect(report.failed, 1);
    });
  });

  group('the per-run request ceiling', () {
    test('stops on the ceiling and reports why', () async {
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1620: 1787500000, 1618: 1787400000, 1610: 1787300000}),
      );
      for (final id in [1620, 1618, 1610]) {
        api.serve(Endpoints.topic(id), topicBody(id, []));
      }

      final report = await buildService(maxRequests: 6).sync();

      expect(api.requests, [...fixedCalls, Endpoints.topic(1620),
        Endpoints.topic(1618)]);
      expect(report.requested, 6);
      expect(report.budgetExhausted, isTrue);
      expect(report.incomplete, isTrue);
      expect(report.failed, 0,
          reason: 'stopping on a boundary is not a failure of anything');
      expect(report.topicsFetched, 2);
    });

    test('the next run carries on from where the ceiling stopped it',
        () async {
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1620: 1787500000, 1618: 1787400000, 1610: 1787300000}),
      );
      for (final id in [1620, 1618, 1610]) {
        api.serve(Endpoints.topic(id), topicBody(id, []));
      }

      await buildService(maxRequests: 6).sync();
      api.requests.clear();
      final second = await buildService().sync();

      expect(api.requests, [...fixedCalls, Endpoints.topic(1610)],
          reason: 'the two topics the capped run finished are bookmarked');
      expect(second.topicsSkipped, 2);
      expect(second.topicsFetched, 1);
      expect(second.budgetExhausted, isFalse);
      expect(second.isClean, isTrue);
    });

    test('counts requests, not the work it skipped', () async {
      // 14 units of work under a ceiling of 6, because ten of them cost
      // StudyGo nothing. Counting skips would make the ceiling tighten as the
      // store filled up, and eventually a fully-backfilled account issuing
      // four requests would report itself incomplete forever.
      serveTwoTopicsWithExercises(lastTouched: 1787500000);
      await buildService().sync();

      // Both topics move on, so both bodies are re-fetched — but every
      // exercise under them is already stored.
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1620: 1787600000, 1618: 1787600000}),
      );
      api.requests.clear();
      final second = await buildService(maxRequests: 6).sync();

      expect(second.requested, 6);
      expect(second.skipped, 8, reason: 'two endpoints per stored exercise');
      expect(second.exercisesSkipped, 4);
      expect(second.budgetExhausted, isFalse);
      expect(second.incomplete, isFalse);
    });

    test('counts a request that failed, because it still crossed the network',
        () async {
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1620: 1787500000, 1618: 1787400000}),
      );
      api.serve(Endpoints.topic(1620), 'internal error', status: 500);
      api.serve(Endpoints.topic(1618), topicBody(1618, []));

      final report = await buildService(maxRequests: 5).sync();

      expect(api.requests, [...fixedCalls, Endpoints.topic(1620)]);
      expect(report.failed, 1);
      expect(report.budgetExhausted, isTrue);
    });

    test('leaves no bookmark for the topic it stopped inside', () async {
      // The property that makes the ceiling safe. A bookmark written here
      // would claim the second exercise had landed, and nothing would ever
      // fetch it again: `last_touched` does not move for a topic the student
      // has finished with.
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [409016402]));
      api.serve(
          Endpoints.exerciseResults(409016402), '{"exercise":{"id":409016402}}');
      api.serve(Endpoints.exerciseQuestions(409016402), '{"questions":[]}');

      final report = await buildService(maxRequests: 6).sync();

      expect(api.requests, [
        ...fixedCalls,
        Endpoints.topic(1620),
        Endpoints.exerciseResults(409016402),
      ]);
      expect(report.budgetExhausted, isTrue);
      expect(await topicStates.lastTouchedByTopic(), isEmpty);
    });

    test('strands no exercise: the next run fetches exactly the missing half',
        () async {
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [409016402]));
      api.serve(
          Endpoints.exerciseResults(409016402), '{"exercise":{"id":409016402}}');
      api.serve(Endpoints.exerciseQuestions(409016402), '{"questions":[]}');

      await buildService(maxRequests: 6).sync();
      api.requests.clear();
      final second = await buildService().sync();

      expect(api.requests, [
        ...fixedCalls,
        // Re-fetched because no bookmark was written, and it has to be: the
        // stored body cannot be shown to still match `last_touched`.
        Endpoints.topic(1620),
        Endpoints.exerciseQuestions(409016402),
      ]);
      expect(second.exercisesFetched, 1);
      expect(second.isClean, isTrue);
      expect(await topicStates.lastTouchedByTopic(), {1620: 1787500000});
    });

    test('bookmarks a topic whose last exercise landed on the last request',
        () async {
      // The boundary the ceiling is tested *before* each request for. Had it
      // been tested after, the budget would expire in the gap between the
      // final exercise and `markSynced`, and the next run would re-fetch a
      // topic that was in fact complete.
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1620: 1787500000, 1618: 1787400000}),
      );
      api.serve(Endpoints.topic(1620), topicBody(1620, [409016402]));
      api.serve(Endpoints.topic(1618), topicBody(1618, []));
      api.serve(
          Endpoints.exerciseResults(409016402), '{"exercise":{"id":409016402}}');
      api.serve(Endpoints.exerciseQuestions(409016402), '{"questions":[]}');

      // 4 fixed + topic + both exercise halves = 7, and the eighth request
      // would have been the second topic.
      final report = await buildService(maxRequests: 7).sync();

      expect(report.requested, 7);
      expect(report.budgetExhausted, isTrue);
      expect(await topicStates.lastTouchedByTopic(), {1620: 1787500000},
          reason: 'the finished topic must not be re-walked next run');
    });
  });

  group('resuming an interrupted backfill', () {
    test('a run killed mid-backfill resumes at the first unbookmarked topic',
        () async {
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1620: 1787500000, 1618: 1787400000, 1610: 1787300000}),
      );
      for (final id in [1620, 1618, 1610]) {
        api.serve(Endpoints.topic(id), topicBody(id, []));
      }

      // Dies in the gap after the fifth request — the first topic — so that
      // topic is bookmarked and the other two are not.
      delays.interruptAt = 5;
      await expectLater(
          buildService().sync(), throwsA(isA<ProcessKilled>()));
      expect(api.requests, [...fixedCalls, Endpoints.topic(1620)]);

      delays.interruptAt = null;
      api.requests.clear();
      final second = await buildService().sync();

      expect(api.requests,
          [...fixedCalls, Endpoints.topic(1618), Endpoints.topic(1610)],
          reason: 'a dropped connection costs one topic, not the backfill');
      expect(second.topicsSkipped, 1);
      expect(second.topicsFetched, 2);
    });

    test('resume does not re-fetch an exercise the killed run had stored',
        () async {
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [409016402, 409016403]));
      for (final id in [409016402, 409016403]) {
        api.serve(Endpoints.exerciseResults(id), '{"exercise":{"id":$id}}');
        api.serve(Endpoints.exerciseQuestions(id), '{"questions":[]}');
      }

      // Seven requests land — through the first exercise's questions — and the
      // eighth never goes out.
      delays.interruptAt = 7;
      await expectLater(
          buildService().sync(), throwsA(isA<ProcessKilled>()));
      expect(api.requests, hasLength(7));

      delays.interruptAt = null;
      api.requests.clear();
      final second = await buildService().sync();

      expect(api.requests, [
        ...fixedCalls,
        Endpoints.topic(1620),
        Endpoints.exerciseResults(409016403),
        Endpoints.exerciseQuestions(409016403),
      ]);
      expect(second.exercisesSkipped, 1);
      expect(second.exercisesFetched, 1);
    });

    test('a resumed backfill reaches the four-request steady state', () async {
      // The claim the whole phase rests on, made about an interrupted run
      // rather than a clean one: resuming has to *finish*, not merely restart.
      serveTwoTopicsWithExercises(lastTouched: 1787500000);

      delays.interruptAt = 6;
      await expectLater(
          buildService().sync(), throwsA(isA<ProcessKilled>()));

      delays.interruptAt = null;
      await buildService().sync();
      api.requests.clear();
      final third = await buildService().sync();

      expect(api.requests, fixedCalls);
      expect(third.requested, 4);
      expect(third.topicsSkipped, 2);
      expect(third.isClean, isTrue);
    });

    test('an expired session resumes rather than restarts once renewed',
        () async {
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1620: 1787500000, 1618: 1787400000, 1610: 1787300000}),
      );
      api.serve(Endpoints.topic(1620), topicBody(1620, []));
      api.serve(Endpoints.topic(1618), topicBody(1618, []));
      api.serve(Endpoints.topic(1610), 'Unauthorized', status: 401);

      final first = await buildService().sync();
      expect(first.sessionExpired, isTrue);

      // Same token, renewed upstream — the only thing that changes is that the
      // request now succeeds.
      api.serve(Endpoints.topic(1610), topicBody(1610, []));
      api.requests.clear();
      final second = await buildService().sync();

      expect(api.requests, [...fixedCalls, Endpoints.topic(1610)],
          reason: 'the two topics fetched before the 401 are bookmarked');
      expect(second.topicsSkipped, 2);
      expect(second.isClean, isTrue);
    });
  });
}
