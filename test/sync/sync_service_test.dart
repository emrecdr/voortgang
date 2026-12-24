import 'dart:convert';

import 'package:drift/drift.dart'
    show DateTimeExpressions, DateTimeModifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/session/session_cookies.dart';
import 'package:voortgang/store/database.dart';
import 'package:voortgang/sync/sync_service.dart';

/// A stand-in for StudyGo that answers only paths it was explicitly told
/// about, and remembers every request in order.
///
/// Everything else 404s on purpose. The traversal is meant to call seven
/// known paths and nothing else, so a request for an unregistered path is a
/// bug this fake should surface rather than absorb — and `requests` is what
/// the "exactly four calls" assertion reads.
class FakeStudyGo {
  final List<String> requests = [];
  final Map<String, http.Response> _routes = {};

  /// Paths that raise instead of answering, i.e. a dropped connection rather
  /// than an HTTP error. The two travel different code paths and both have to
  /// leave the sync running.
  final Set<String> throwFor = {};

  /// Answers any path matching a predicate, for the cases where the point is
  /// that *every* variant returns the same thing — an `offset` the server
  /// ignores, for one.
  final List<(bool Function(String), http.Response)> _patterns = [];

  void serve(String path, String body, {int status = 200}) {
    _routes[path] = http.Response(body, status);
  }

  void serveStatus(String path, int status) =>
      serve(path, '{"error":"$status"}', status: status);

  void serveAll(bool Function(String path) matches, String body,
          {int status = 200}) =>
      _patterns.add((matches, http.Response(body, status)));

  http.Client get client => MockClient((request) async {
        final url = request.url;
        final path =
            url.hasQuery ? '${url.path}?${url.query}' : url.path;
        requests.add(path);
        if (throwFor.contains(path)) {
          throw http.ClientException('connection closed', url);
        }
        final exact = _routes[path];
        if (exact != null) return exact;
        for (final (matches, response) in _patterns) {
          if (matches(path)) return response;
        }
        return http.Response('{"error":"unregistered"}', 404);
      });
}

/// The shape confirmed live on 2026-08-25 (spec §4), reduced to the fields
/// the traversal actually reads. The extra keys are kept because the real
/// payload has them and nothing here may depend on their absence.
String recentItemsBody(
  Map<int, int> lastTouchedByTopic, {
  int? totalCount,
  List<Object?> alsoInclude = const [],
}) {
  final items = <Object?>[
    for (final entry in lastTouchedByTopic.entries)
      {
        'link': {'type': 'topic', 'id': entry.key},
        'title': 'Topic ${entry.key}',
        'item_count_display': '3 vragen',
        'subject': {'id': 28, 'name': 'Wiskunde'},
        'added_on_category': 'Deze week',
        'last_touched': {'timestamp': entry.value, 'display': '24 aug'},
      },
    ...alsoInclude,
  ];
  return jsonEncode({
    'recent_items': items,
    'total_count': totalCount ?? items.length,
  });
}

String topicBody(
  int id,
  List<int> exerciseIds, {
  List<int> parentTopicIds = const [],
}) =>
    jsonEncode({
      'topic': {
        'id': id,
        'title': 'Topic $id',
        if (parentTopicIds.isNotEmpty)
          'parent_topics': [
            for (final parentId in parentTopicIds)
              {
                'id': parentId,
                'title': 'Topic $parentId',
                'last_practiced_at': '2026-08-23T15:57:00.000Z',
                'correctness_percentage': 100,
              },
          ],
        'exercises': [
          for (final exerciseId in exerciseIds)
            {'id': exerciseId, 'finished_at': '2026-08-23T15:59:20.000Z'},
        ],
        'last_practiced_at': '2026-08-23T15:59:20.000Z',
        // Present in the real payload and deliberately *not* followed: it is
        // the next, unfinished attempt, so it has no results to fetch.
        'exercise_id': 409016547,
        'difficult': false,
      },
    });

void main() {
  late AppDatabase db;
  late SnapshotStore snapshots;
  late TopicStateStore topicStates;
  late FakeStudyGo api;

  const baseUrl = 'https://api.studygo.test';

  setUp(() {
    db = AppDatabase.memory();
    snapshots = SnapshotStore(db);
    topicStates = TopicStateStore(db);
    api = FakeStudyGo();
    // The three unconditional calls succeed unless a test says otherwise, so
    // that every assertion below is about the *conditional* part.
    api.serve(Endpoints.userData, '{"streak":{"count":13}}');
    api.serve(Endpoints.itemsOverview, '{"to_practice":[]}');
    api.serve(Endpoints.scheduledLessons, '{"scheduled_lessons":[]}');
  });

  tearDown(() => db.close());

  SyncService buildService() => SyncService(
        client: StudyGoClient(
          httpClient: api.client,
          session: SessionCookies({
            StudyGoClient.authCookieName: 'tok-fake',
          }),
          baseUrl: baseUrl,
        ),
        snapshots: snapshots,
        topicStates: topicStates,
        // Pacing is exercised in pacing_test.dart, where the wait is recorded
        // and asserted on. Here the real 250 ms interval would only buy 37
        // seconds of sleeping — every assertion in this file is about which
        // requests were issued and in what order, and not one of them is
        // about time.
        delay: (_) async {},
      );

  /// Moves everything stored so far a day into the past.
  Future<void> aDayPasses() => db.update(db.observations).write(
        ObservationsCompanion.custom(
          fetchedAt: db.observations.fetchedAt
              .modify(const DateTimeModifier.days(-1)),
        ),
      );

  /// The three fixed calls plus `recent_items`, in traversal order. Steady
  /// state is exactly this list and nothing more.
  const fixedCalls = [
    Endpoints.userData,
    Endpoints.itemsOverview,
    Endpoints.scheduledLessons,
    Endpoints.recentItems,
  ];

  group('the tutoring catalogue', () {
    // The one step-1 request that is not unconditional: its path is filtered
    // by school year, and the year comes from `get_user_data`. So it is
    // fetched only when the profile actually said which year the child is in.
    const catalogue =
        '/api/v3/tutoring/public/lessons?school_track_name=havo&grade_number=1';

    test('is fetched, filtered by the year the profile reported', () async {
      api.serve(Endpoints.userData,
          '{"streak":{"count":13},"formatted_grade":"1 havo"}');
      api.serve(catalogue, '{"results":[]}');
      api.serve(Endpoints.recentItems, recentItemsBody({}));

      final report = await buildService().sync();

      expect(api.requests, contains(catalogue));
      // Both filters, spelled as observed. `school_track_name` alone came
      // back with lessons for years 2 and 3 — a catalogue for the wrong child
      // that reads exactly like a catalogue for the right one.
      expect(report.failed, 0);
      expect(report.requested, 5);
    });

    test('is skipped when the profile does not say which year', () async {
      // The default profile in `setUp` carries no `formatted_grade`, which is
      // the state an account with unfilled education details is in. Guessing
      // a year would return a full, plausible catalogue belonging to somebody
      // else's child — a wrong answer that cannot be told from a right one.
      api.serve(Endpoints.recentItems, recentItemsBody({}));

      final report = await buildService().sync();

      expect(api.requests.where((r) => r.contains('public/lessons')), isEmpty);
      expect(report.requested, 4);
      expect(report.failed, 0,
          reason: 'not asking is not a failure');
    });

    test('a failure that is not the network is recorded by its type alone',
        () async {
      // The message stays for transport failures, where "the Wi-Fi is off"
      // and "StudyGo stopped answering" are the difference worth seeing.
      // Anything else may quote what it choked on: dart:io's header check
      // quotes the whole header, and the Cookie header held the token.
      final service = SyncService(
        client: StudyGoClient(
          httpClient: MockClient((_) async => throw const FormatException(
              'Invalid HTTP header field value: "token=live-secret"')),
          session: SessionCookies({StudyGoClient.authCookieName: 'tok-fake'}),
          baseUrl: baseUrl,
        ),
        snapshots: snapshots,
        topicStates: topicStates,
        delay: (_) async {},
      );

      final report = await service.sync();

      expect(report.failures, isNotEmpty);
      for (final failure in report.failures) {
        expect(failure.reason, isNot(contains('live-secret')));
        expect(failure.reason, contains('FormatException'));
      }
    });

    test('a profile that failed to fetch costs only itself', () async {
      // Step 1's contract: none of it gates anything below. The catalogue
      // hangs off the profile, so it is the one call that *can* be gated —
      // and it must cost nothing but itself.
      api.serve(Endpoints.userData, 'nope', status: 500);
      api.serve(Endpoints.recentItems, recentItemsBody({}));

      final report = await buildService().sync();

      expect(api.requests.where((r) => r.contains('public/lessons')), isEmpty);
      expect(report.failed, 1, reason: 'the profile, and only the profile');
      expect(api.requests, contains(Endpoints.itemsOverview),
          reason: 'the rest of step 1 still runs');
      expect(api.requests, contains(Endpoints.recentItems),
          reason: 'and so does the traversal');
    });

    test('its own failure costs nothing else', () async {
      api.serve(Endpoints.userData,
          '{"streak":{"count":13},"formatted_grade":"1 havo"}');
      api.serve(catalogue, 'nope', status: 500);
      api.serve(Endpoints.recentItems, recentItemsBody({}));

      final report = await buildService().sync();

      expect(report.failed, 1);
      expect(api.requests, contains(Endpoints.recentItems));
      expect(report.incomplete, isFalse,
          reason: 'a missing catalogue is not a gap in the practice history');
    });
  });

  group('the unconditional head of the traversal', () {
    test('always fetches the four fixed endpoints, in order', () async {
      api.serve(Endpoints.recentItems, recentItemsBody({}));

      final report = await buildService().sync();

      expect(api.requests, fixedCalls);
      expect(report.requested, 4);
      expect(report.fetched, 4);
      expect(report.failed, 0);
      expect(report.incomplete, isFalse);
    });

    test('records every response in the snapshot store', () async {
      api.serve(Endpoints.recentItems, recentItemsBody({}));

      await buildService().sync();

      for (final path in fixedCalls) {
        expect(await snapshots.latestFor('$baseUrl$path'), isNotNull,
            reason: '$path was fetched but not stored');
      }
    });

    test('carries on when one of the three fixed calls fails', () async {
      // None of the three gates anything downstream, so a 500 on one must not
      // cost the traversal the topic it was about to discover.
      api.serve(Endpoints.itemsOverview, 'upstream exploded', status: 500);
      api.serve(Endpoints.recentItems, recentItemsBody({1780: 1787590467}));
      api.serve(Endpoints.topic(1780), topicBody(1780, []));

      final report = await buildService().sync();

      expect(api.requests, [...fixedCalls, Endpoints.topic(1780)]);
      expect(report.failed, 1);
      expect(report.topicsFetched, 1);
      expect(report.failures.single.endpoint, Endpoints.itemsOverview);
      expect(report.failures.single.statusCode, 500);
    });

    test('stops after recent_items fails, having nothing left to traverse',
        () async {
      api.serve(Endpoints.recentItems, 'gateway timeout', status: 504);

      final report = await buildService().sync();

      expect(api.requests, fixedCalls);
      expect(report.failed, 1);
      expect(report.incomplete, isTrue,
          reason: 'the topic list is unknown, so the sync is not complete');
    });
  });

  group('topic traversal', () {
    test('a first sync fetches every topic in recent_items', () async {
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1780: 1787590467, 1620: 1787500000}),
      );
      api.serve(Endpoints.topic(1780), topicBody(1780, []));
      api.serve(Endpoints.topic(1620), topicBody(1620, []));

      final report = await buildService().sync();

      expect(api.requests, [
        ...fixedCalls,
        Endpoints.topic(1780),
        Endpoints.topic(1620),
      ]);
      expect(report.topicsFetched, 2);
      expect(report.topicsSkipped, 0);
    });

    test('a second sync with unchanged last_touched issues exactly 4 requests',
        () async {
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1780: 1787590467, 1620: 1787500000}),
      );
      api.serve(Endpoints.topic(1780), topicBody(1780, [409016402]));
      api.serve(Endpoints.topic(1620), topicBody(1620, [409016403]));
      for (final id in [409016402, 409016403]) {
        api.serve(Endpoints.exerciseResults(id), '{"exercise":{"id":$id}}');
        api.serve(Endpoints.exerciseQuestions(id), '{"questions":[]}');
      }

      await buildService().sync();
      api.requests.clear();
      final second = await buildService().sync();

      expect(api.requests, fixedCalls,
          reason: 'steady state is the four fixed calls and nothing else');
      expect(second.requested, 4);
      expect(second.topicsFetched, 0);
      expect(second.topicsSkipped, 2);
      expect(second.failed, 0);
    });

    test('re-fetches only the topic whose last_touched advanced', () async {
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1780: 1787590467, 1620: 1787500000}),
      );
      api.serve(Endpoints.topic(1780), topicBody(1780, []));
      api.serve(Endpoints.topic(1620), topicBody(1620, []));

      await buildService().sync();

      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1780: 1787590467, 1620: 1787600000}),
      );
      api.requests.clear();
      final second = await buildService().sync();

      expect(api.requests, [...fixedCalls, Endpoints.topic(1620)]);
      expect(second.topicsFetched, 1);
      expect(second.topicsSkipped, 1);
    });

    test('a single topic failing does not abort the rest of the sync',
        () async {
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1780: 1787590467, 1620: 1787500000, 1618: 1787400000}),
      );
      api.serve(Endpoints.topic(1780), topicBody(1780, []));
      api.serve(Endpoints.topic(1620), 'internal error', status: 500);
      api.serve(Endpoints.topic(1618), topicBody(1618, []));

      final report = await buildService().sync();

      expect(api.requests, [
        ...fixedCalls,
        Endpoints.topic(1780),
        Endpoints.topic(1620),
        Endpoints.topic(1618),
      ]);
      expect(report.topicsFetched, 2);
      expect(report.failed, 1);
      expect(report.failures.single.endpoint, Endpoints.topic(1620));
      expect(report.incomplete, isTrue,
          reason: 'the dashboard reads this flag and not the count, so without '
              'it the practice was missing under a sync that looked clean');
    });

    test('a dropped connection on one topic is a failure, not a crash',
        () async {
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1780: 1787590467, 1620: 1787500000}),
      );
      api.throwFor.add(Endpoints.topic(1780));
      api.serve(Endpoints.topic(1620), topicBody(1620, []));

      final report = await buildService().sync();

      expect(report.topicsFetched, 1);
      expect(report.failed, 1);
      expect(report.failures.single.statusCode, isNull,
          reason: 'the request never produced a response');
    });

    test('three dropped connections in a row stop the run', () async {
      // **The fifty-minute spinner.** A transport failure is recorded and the
      // traversal moves on, so before this ceiling existed a connection that
      // was gone — Wi-Fi off, a captive portal swallowing packets — cost the
      // entire 150-request budget at a 20 second timeout each before "Sync
      // now" gave anything back. The answer was knowable after three.
      api.throwFor.addAll([
        Endpoints.userData,
        Endpoints.itemsOverview,
        Endpoints.scheduledLessons,
      ]);
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));

      final report = await buildService().sync();

      expect(api.requests, [
        Endpoints.userData,
        Endpoints.itemsOverview,
        Endpoints.scheduledLessons,
      ], reason: 'the fourth request is the one that must never be issued');
      expect(report.failed, 3);
      expect(report.incomplete, isTrue);
      expect(report.budgetExhausted, isFalse,
          reason: 'the run stopped on the network, not on its own ceiling');
    });

    test('a response between failures resets the count', () async {
      // The half that makes the ceiling safe rather than merely strict. Two
      // failures either side of something that answered are not a dead
      // network, and a cumulative count would have ended this run at the
      // third failure with the store short of a topic it could have had.
      api.throwFor.addAll([Endpoints.userData, Endpoints.itemsOverview]);
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));
      api.throwFor.add(Endpoints.topic(1620));

      final report = await buildService().sync();

      expect(api.requests, [...fixedCalls, Endpoints.topic(1620)]);
      expect(report.failed, 3, reason: 'three failures, never three in a row');
    });

    test('and are told apart from any other sync that stopped short',
        () async {
      api.throwFor.addAll([
        Endpoints.userData,
        Endpoints.itemsOverview,
        Endpoints.scheduledLessons,
      ]);
      expect((await buildService().sync()).unreachable, isTrue);

      api.throwFor.clear();
      api.serveStatus(Endpoints.recentItems, 429);
      final refused = await buildService().sync();
      expect(refused.incomplete, isTrue, reason: 'the premise');
      expect(refused.unreachable, isFalse);
    });

    test('a server that answers with errors is not a dead network', () async {
      // 500s are responses. The counter resets on anything that came back,
      // because a server returning errors is one this app can still reach —
      // and treating five of them as a lost connection would abandon a run
      // that the per-request handling is designed to survive.
      api.serveStatus(Endpoints.userData, 500);
      api.serveStatus(Endpoints.itemsOverview, 500);
      api.serveStatus(Endpoints.scheduledLessons, 500);
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));
      api.serve(Endpoints.topic(1620), topicBody(1620, []));

      final report = await buildService().sync();

      expect(api.requests, [...fixedCalls, Endpoints.topic(1620)]);
      expect(report.topicsFetched, 1);
    });

    test('stops at the next request when asked to', () async {
      // **Cooperative, and this is what that buys.** Nothing can abort a
      // request already in flight -- `CancelableOperation` cannot stop a
      // future parked on an `await`, and closing the shared `http.Client`
      // would break every later request -- so the run stops at its own next
      // boundary instead. Asking after the first request means the second is
      // never issued.
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));
      api.serve(Endpoints.topic(1620), topicBody(1620, []));

      final report = await SyncService(
        client: StudyGoClient(
          httpClient: api.client,
          session: SessionCookies({StudyGoClient.authCookieName: 'tok-fake'}),
          baseUrl: baseUrl,
        ),
        snapshots: snapshots,
        topicStates: topicStates,
        delay: (_) async {},
        // True as soon as anything has been requested, so the check
        // before the second request is the one that stops the run.
        shouldCancel: () => api.requests.isNotEmpty,
      ).sync();

      expect(api.requests, [Endpoints.userData]);
      expect(report.cancelled, isTrue);
      expect(report.incomplete, isTrue,
          reason: 'the store does have a gap, whoever caused it');
      expect(report.budgetExhausted, isFalse);
    });

    test('a run nobody stops is not reported as cancelled', () async {
      // The control. `cancelled` defaults to false everywhere, so without
      // this the assertion above passes on a flag that is never cleared.
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));
      api.serve(Endpoints.topic(1620), topicBody(1620, []));

      final report = await buildService().sync();

      expect(report.cancelled, isFalse);
      expect(report.topicsFetched, 1);
    });

    test('a topic that failed is retried on the next sync', () async {
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));
      api.serve(Endpoints.topic(1620), 'internal error', status: 500);

      await buildService().sync();

      api.serve(Endpoints.topic(1620), topicBody(1620, []));
      api.requests.clear();
      final second = await buildService().sync();

      expect(api.requests, [...fixedCalls, Endpoints.topic(1620)]);
      expect(second.topicsFetched, 1);
    });
  });

  group('exercise traversal', () {
    test('fetches results and questions for each exercise of a new topic',
        () async {
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [409016402]));
      api.serve(
          Endpoints.exerciseResults(409016402), '{"exercise":{"id":409016402}}');
      api.serve(Endpoints.exerciseQuestions(409016402), '{"questions":[]}');

      final report = await buildService().sync();

      expect(api.requests, [
        ...fixedCalls,
        Endpoints.topic(1620),
        Endpoints.exerciseResults(409016402),
        Endpoints.exerciseQuestions(409016402),
      ]);
      expect(report.exercisesFetched, 1);
      expect(report.requested, 7);
    });

    test('does not re-fetch an exercise id already stored', () async {
      // The topic's last_touched advances — so the topic *is* re-fetched — but
      // the exercise underneath it was already captured and must not be.
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [409016402]));
      api.serve(
          Endpoints.exerciseResults(409016402), '{"exercise":{"id":409016402}}');
      api.serve(Endpoints.exerciseQuestions(409016402), '{"questions":[]}');

      await buildService().sync();

      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787600000}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [409016402, 409016999]));
      api.serve(
          Endpoints.exerciseResults(409016999), '{"exercise":{"id":409016999}}');
      api.serve(Endpoints.exerciseQuestions(409016999), '{"questions":[]}');
      api.requests.clear();
      final second = await buildService().sync();

      expect(api.requests, [
        ...fixedCalls,
        Endpoints.topic(1620),
        Endpoints.exerciseResults(409016999),
        Endpoints.exerciseQuestions(409016999),
      ]);
      expect(second.exercisesFetched, 1);
      expect(second.exercisesSkipped, 1);
    });

    test('retries only the half of an exercise that failed', () async {
      // results stored, questions 500. Re-fetching both would be waste;
      // re-fetching neither would lose the questions permanently.
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [409016402]));
      api.serve(
          Endpoints.exerciseResults(409016402), '{"exercise":{"id":409016402}}');
      api.serve(Endpoints.exerciseQuestions(409016402), 'boom', status: 500);

      await buildService().sync();

      api.serve(Endpoints.exerciseQuestions(409016402), '{"questions":[]}');
      api.requests.clear();
      final second = await buildService().sync();

      expect(api.requests, [
        ...fixedCalls,
        Endpoints.topic(1620),
        Endpoints.exerciseQuestions(409016402),
      ]);
      expect(second.failed, 0);
    });

    test('a failed exercise leaves the topic due for re-sync', () async {
      // The topic itself succeeded, so its state *could* be advanced — but
      // doing so would strand the failed exercise until last_touched moved
      // again, which for a finished topic may be never.
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [409016402]));
      api.serve(Endpoints.exerciseResults(409016402), 'boom', status: 500);
      api.serve(Endpoints.exerciseQuestions(409016402), '{"questions":[]}');

      await buildService().sync();

      api.requests.clear();
      final second = await buildService().sync();

      expect(api.requests, contains(Endpoints.topic(1620)));
      expect(second.topicsSkipped, 0);
    });

    test('fetches an exercise shared by two topics once per run', () async {
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1620: 1787500000, 1618: 1787400000}),
      );
      api.serve(Endpoints.topic(1620), topicBody(1620, [409016402]));
      api.serve(Endpoints.topic(1618), topicBody(1618, [409016402]));
      api.serve(
          Endpoints.exerciseResults(409016402), '{"exercise":{"id":409016402}}');
      api.serve(Endpoints.exerciseQuestions(409016402), '{"questions":[]}');

      await buildService().sync();

      expect(
        api.requests.where((p) => p == Endpoints.exerciseResults(409016402)),
        hasLength(1),
      );
    });
  });

  group('session expiry', () {
    test('a 401 mid-sync aborts rather than continuing to hammer', () async {
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1780: 1787590467, 1620: 1787500000, 1618: 1787400000}),
      );
      api.serve(Endpoints.topic(1780),
          '<html><body>Unauthorized</body></html>', status: 401);
      api.serve(Endpoints.topic(1620), topicBody(1620, []));
      api.serve(Endpoints.topic(1618), topicBody(1618, []));

      final report = await buildService().sync();

      expect(api.requests, [...fixedCalls, Endpoints.topic(1780)],
          reason: 'nothing may be requested after a 401');
      expect(report.sessionExpired, isTrue);
      expect(report.incomplete, isTrue);
      expect(report.failed, 1);
    });

    test('a 403 aborts the run, rather than spending the whole budget',
        () async {
      // **The etiquette hole, and the one place this app's own constraint had
      // one.** Only 401 stopped a run. A 403 was recorded and the loop went
      // on — and because a rejected topic never reaches `markSynced`, no
      // bookmark advances, so the next "Sync now" repeats the identical
      // climb: up to 150 requests back to back against a server that has
      // already said no, with nothing telling the parent that pressing again
      // is counter-productive.
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1780: 1787590467, 1620: 1787500000, 1618: 1787400000}),
      );
      api.serve(Endpoints.topic(1780), 'Forbidden', status: 403);
      api.serve(Endpoints.topic(1620), topicBody(1620, []));
      api.serve(Endpoints.topic(1618), topicBody(1618, []));

      final report = await buildService().sync();

      expect(api.requests, [...fixedCalls, Endpoints.topic(1780)],
          reason: 'nothing may be requested after a refusal');
      expect(report.incomplete, isTrue);
      expect(report.failed, 1);
      expect(report.sessionExpired, isFalse,
          reason: 'a refusal is not an expiry — signing in again fixes one '
              'and not the other');
    });

    test('a refused lesson page costs only itself', () async {
      // The practice list comes after these, so a 403 for a part of StudyGo
      // the account may not open ended every run before any practice.
      api.serve(Endpoints.userData,
          '{"id":7,"formatted_grade":"1 havo","streak":{"count":13}}');
      final catalogue = Endpoints.publicLessons(
          schoolTrack: 'havo', gradeNumber: 1);
      final recommended = Endpoints.recommendedLessonsFor(7);
      api.serve(catalogue, '{"results":[]}');
      api.serve(recommended, '{"results":[]}');
      api.serve(Endpoints.recentItems, recentItemsBody({}));

      for (final path in [
        Endpoints.itemsOverview,
        Endpoints.scheduledLessons,
        catalogue,
        recommended,
      ]) {
        api.requests.clear();
        api.serveStatus(path, 403);

        await buildService().sync();

        expect(api.requests, contains(Endpoints.recentItems), reason: path);
        api.serve(path, '{}');
      }
    });

    group('lesson pages that answer with nothing', () {
      setUp(() {
        api.serve(Endpoints.userData,
            '{"id":7,"formatted_grade":"1 havo","streak":{"count":13}}');
        for (final path in [
          Endpoints.scheduledLessons,
          Endpoints.publicLessons(schoolTrack: 'havo', gradeNumber: 1),
          Endpoints.recommendedLessonsFor(7),
        ]) {
          api.serve(path, '');
        }
      });

      test('cost only themselves', () async {
        // Three in a row, and all before the practice list.
        api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
        api.serve(Endpoints.topic(1620), topicBody(1620, []));

        final report = await buildService().sync();

        expect(report.topicsFetched, 1);
        expect(report.unreachable, isFalse);
      });

      test('are StudyGo being down when the practice list is no better',
          () async {
        api.serve(Endpoints.recentItems, '<html>onderhoud</html>');

        expect((await buildService().sync()).unreachable, isTrue);
      });
    });

    test('a 429 on a lesson page still ends the run', () async {
      // It is about how often this client asks, not about the page.
      api.serveStatus(Endpoints.scheduledLessons, 429);

      final report = await buildService().sync();

      expect(api.requests.last, Endpoints.scheduledLessons);
      expect(report.incomplete, isTrue);
    });

    test('a 429 aborts too, for the same reason', () async {
      api.serve(Endpoints.userData, 'Too Many Requests', status: 429);

      final report = await buildService().sync();

      expect(api.requests, [Endpoints.userData]);
      expect(report.incomplete, isTrue);
      expect(report.requested, 1);
    });

    test('a 404 does NOT abort — one missing topic is not a refusal',
        () async {
      // The control, and the reason the rule names two statuses rather than
      // "any 4xx". A topic deleted since it was last listed is ordinary and
      // affects nothing else; stopping on it would let one missing resource
      // abort every sync from then on.
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1780: 1787590467, 1620: 1787500000}),
      );
      api.serve(Endpoints.topic(1780), 'Not Found', status: 404);
      api.serve(Endpoints.topic(1620), topicBody(1620, []));

      final report = await buildService().sync();

      expect(api.requests, contains(Endpoints.topic(1620)),
          reason: 'the traversal must continue past a missing topic');
      expect(report.failed, 1);
    });

    test('a 401 on the very first call issues nothing else', () async {
      api.serve(Endpoints.userData, 'Unauthorized', status: 401);

      final report = await buildService().sync();

      expect(api.requests, [Endpoints.userData]);
      expect(report.sessionExpired, isTrue);
      expect(report.requested, 1);
    });

    test('the 401 body is still stored, because expiry is evidence', () async {
      api.serve(Endpoints.userData, 'Unauthorized', status: 401);

      await buildService().sync();

      final stored = await snapshots.latestFor('$baseUrl${Endpoints.userData}');
      expect(stored?.raw, 'Unauthorized');
      final observed =
          await snapshots.observationsFor('$baseUrl${Endpoints.userData}');
      expect(observed.single.statusCode, 401);
    });
  });

  group('walking every page of recent_items', () {
    test('follows offset until total_count is satisfied', () async {
      api.serve(Endpoints.recentItems,
          recentItemsBody({1: 100, 2: 99}, totalCount: 4));
      api.serve(Endpoints.recentItemsFrom(2),
          recentItemsBody({3: 98, 4: 97}, totalCount: 4));
      for (final id in [1, 2, 3, 4]) {
        api.serve(Endpoints.topic(id), topicBody(id, []));
      }

      final report = await buildService().sync();

      expect(api.requests, contains(Endpoints.recentItemsFrom(2)));
      expect(report.topicsFetched, 4);
      expect(report.incomplete, isFalse);
    });

    test('stops at a page that returns nothing, whatever the count claimed',
        () async {
      // The real end of the list beats the number the first page reported.
      api.serve(Endpoints.recentItems,
          recentItemsBody({1: 100}, totalCount: 99));
      api.serve(Endpoints.recentItemsFrom(1),
          recentItemsBody(const {}, totalCount: 99));
      api.serve(Endpoints.topic(1), topicBody(1, []));

      await buildService().sync();

      expect(api.requests.where((p) => p.startsWith(Endpoints.recentItems)),
          hasLength(2));
    });

    test('an ignored offset cannot loop, and does not double-count', () async {
      // If StudyGo hands back page one forever, dedup makes it harmless and
      // the page cap makes it cheap. Without both this walk would spend every
      // request the run is allowed re-reading the same topics.
      api.serveAll(
        (path) => path.startsWith(Endpoints.recentItems),
        recentItemsBody({1: 100}, totalCount: 99),
      );
      api.serve(Endpoints.topic(1), topicBody(1, []));

      final report = await buildService().sync();

      expect(report.topicsFetched, 1, reason: 'one topic, not one per page');
      expect(
        api.requests.where((p) => p.startsWith(Endpoints.recentItems)).length,
        lessThanOrEqualTo(10),
        reason: 'the page cap must bound an offset that is not honoured',
      );
      expect(report.incomplete, isTrue);
    });

    test('a failed later page leaves the run incomplete, not silently short',
        () async {
      // A hole in the middle would under-report practice while looking whole.
      api.serve(Endpoints.recentItems,
          recentItemsBody({1: 100}, totalCount: 50));
      api.serveStatus(Endpoints.recentItemsFrom(1), 500);
      api.serve(Endpoints.topic(1), topicBody(1, []));

      final report = await buildService().sync();

      expect(report.incomplete, isTrue);
      expect(report.topicsFetched, 1, reason: 'what it did get is still used');
    });

    test('a failed FIRST page stops the run, as before', () async {
      api.serveStatus(Endpoints.recentItems, 500);

      final report = await buildService().sync();

      expect(report.incomplete, isTrue);
      expect(report.topicsFetched, 0);
    });

    test('the first request carries no offset at all', () async {
      api.serve(Endpoints.recentItems, recentItemsBody({1: 100}, totalCount: 1));
      api.serve(Endpoints.topic(1), topicBody(1, []));

      await buildService().sync();

      expect(api.requests, contains(Endpoints.recentItems));
      expect(api.requests.any((p) => p.contains('offset=0')), isFalse);
    });
  });

  group('the recent_items pagination gap', () {
    test('reports incomplete when total_count exceeds the items received',
        () async {
      // The live account returns 20 of 105 and the page parameter has never
      // been observed, so the remaining 85 are unreachable by design.
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1780: 1787590467}, totalCount: 105),
      );
      api.serve(Endpoints.topic(1780), topicBody(1780, []));

      final report = await buildService().sync();

      expect(report.incomplete, isTrue);
      expect(report.recentItemsReceived, 1);
      expect(report.recentItemsTotal, 105);
    });

    test('is complete when the page holds everything total_count claims',
        () async {
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1780: 1787590467}, totalCount: 1),
      );
      api.serve(Endpoints.topic(1780), topicBody(1780, []));

      final report = await buildService().sync();

      expect(report.incomplete, isFalse);
    });

    test('sends only the parameter that was observed', () async {
      // The constraint was never "send no parameters" — it is "invent no
      // address". `offset` was seen coming from StudyGo's own client;
      // `page`, `limit` and `per_page` never were, and sending one to find
      // out would be probing.
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1780: 1787590467}, totalCount: 105),
      );
      api.serve(Endpoints.topic(1780), topicBody(1780, []));

      await buildService().sync();

      final recentCalls = api.requests
          .where((p) => p.startsWith(Endpoints.recentItems))
          .toList();
      expect(recentCalls, isNotEmpty);
      for (final call in recentCalls) {
        final query = Uri.parse(call).queryParameters.keys;
        expect(query.every((name) => name == 'offset'), isTrue,
            reason: 'only the observed parameter may be sent, got $call');
      }
    });
  });

  group('entries the traversal cannot use', () {
    test('skips a recent_items entry that is not a topic', () async {
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1780: 1787590467}, alsoInclude: [
          {
            'link': {'type': 'list', 'id': 55},
            'last_touched': {'timestamp': 1787590000, 'display': '24 aug'},
          },
        ]),
      );
      api.serve(Endpoints.topic(1780), topicBody(1780, []));

      final report = await buildService().sync();

      expect(api.requests, [...fixedCalls, Endpoints.topic(1780)],
          reason: 'a list id must never be requested as a topic id');
      expect(report.nonTopicItems, 1);
      expect(report.nonTopicKinds, {'list': 1});
      expect(report.topicsFetched, 1);
    });

    test('names a skipped kind only when it looks like StudyGo\'s enum', () async {
      // The kinds reach the Diagnostics screen, which gets copied. A `type`
      // that ever carried a title — or anything else free-form — is counted
      // as `other` and not repeated.
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1780: 1787590467}, alsoInclude: [
          for (final type in <Object?>['chapter_test', 'Planten & dieren', 42, null])
            {
              'link': {'type': type, 'id': 305},
              'last_touched': {'timestamp': 1787590000, 'display': '24 aug'},
            },
        ]),
      );
      api.serve(Endpoints.topic(1780), topicBody(1780, []));

      final report = await buildService().sync();

      expect(report.nonTopicKinds, {'chapter_test': 1, 'other': 3});
      expect(report.nonTopicItems, 4);
    });

    test('skips a malformed entry without aborting the sync', () async {
      api.serve(
        Endpoints.recentItems,
        recentItemsBody({1780: 1787590467}, alsoInclude: [
          {'link': {'type': 'topic'}}, // no id
          {'link': {'type': 'topic', 'id': 9}}, // no last_touched
          'not even an object',
        ]),
      );
      api.serve(Endpoints.topic(1780), topicBody(1780, []));

      final report = await buildService().sync();

      expect(api.requests, [...fixedCalls, Endpoints.topic(1780)]);
      expect(report.unreadableItems, 3);
      expect(report.incomplete, isTrue,
          reason: 'entries were dropped, so the picture is not complete');
    });

    test('survives a recent_items body that is not JSON at all', () async {
      api.serve(Endpoints.recentItems, '<html>maintenance</html>');

      final report = await buildService().sync();

      expect(api.requests, fixedCalls);
      expect(report.incomplete, isTrue);
    });

    test('a recent_items answer without the list is a failure', () async {
      api.serve(Endpoints.recentItems, '{"error":"temporarily unavailable"}');

      final report = await buildService().sync();

      expect(report.failures.single.endpoint, Endpoints.recentItems);
      expect(report.incomplete, isTrue);
    });

    for (final (what, body) in [
      ('a maintenance page', '<!doctype html><p>onderhoud</p>'),
      ('nothing', ''),
      ('an error in JSON', '{"error":"temporarily unavailable"}'),
    ]) {
      test('a topic answered with $what is asked for again', () async {
        // With a status of 200 it was taken for the topic, and bookmarked:
        // the practice was never fetched, and every later run said clean.
        api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));
        api.serve(Endpoints.topic(1620), body);

        expect((await buildService().sync()).incomplete, isTrue);
        expect(await topicStates.lastTouchedByTopic(), isEmpty);

        api.serve(Endpoints.topic(1620), topicBody(1620, []));
        final second = await buildService().sync();

        expect(second.topicsFetched, 1);
        expect(second.isClean, isTrue);
      });

      test('an exercise answered with $what is asked for again', () async {
        api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));
        api.serve(Endpoints.topic(1620), topicBody(1620, [77]));
        api.serve(Endpoints.exerciseResults(77), body);
        api.serve(Endpoints.exerciseQuestions(77), '{"questions":[]}');

        expect((await buildService().sync()).incomplete, isTrue);

        api.serve(Endpoints.exerciseResults(77), '{"exercise":{}}');
        api.requests.clear();
        final second = await buildService().sync();

        expect(api.requests, contains(Endpoints.exerciseResults(77)));
        expect(second.isClean, isTrue);
      });
    }

    test('three answers in a row that say nothing end the run', () async {
      // A field StudyGo renames would leave every topic unbookmarked, and the
      // whole list asked for again on every sync.
      api.serve(Endpoints.recentItems,
          recentItemsBody({for (var id = 1; id <= 20; id++) id: 1787500000}));
      api.serveAll((path) => path.startsWith('/api/v3/public/topics/'),
          '{"subject":{}}');

      final report = await buildService().sync();

      expect(report.requested, fixedCalls.length + 3);
      expect(report.incomplete, isTrue);
    });

    test('survives a topic body with no readable exercises', () async {
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787500000}));
      api.serve(Endpoints.topic(1620), '{"topic":{"id":1620}}');

      final report = await buildService().sync();

      expect(api.requests, [...fixedCalls, Endpoints.topic(1620)]);
      expect(report.topicsFetched, 1);
      expect(report.failed, 0);
    });
  });

  group('SyncReport', () {
    test('a clean run says so', () async {
      api.serve(Endpoints.recentItems, recentItemsBody({}));

      final report = await buildService().sync();

      expect(report.isClean, isTrue);
      expect(report.finishedAt.isBefore(report.startedAt), isFalse);
      expect(report.elapsed, isNotNull);
    });

    test('exposes an unmodifiable failure list', () async {
      api.serve(Endpoints.recentItems, recentItemsBody({}));

      final report = await buildService().sync();

      expect(
        () => report.failures.add(
            const SyncFailure(endpoint: '/x', statusCode: 1, reason: 'no')),
        throwsUnsupportedError,
      );
    });

    test('summarises itself without leaking anything secret', () async {
      api.serve(Endpoints.recentItems, recentItemsBody({}));

      final report = await buildService().sync();

      expect(report.toString(), contains('requested: 4'));
      expect(report.toString(), isNot(contains('tok-fake')));
    });
  });

  group('chapter tests', () {
    // Observed 2026-12-22: a chapter test is an ordinary exercise that no
    // topic lists, so nothing else here ever reached one. The chapter names
    // it, and StudyGo's suggestions name the chapters.
    String chapterPath(int id) => '/api/v3/public/chapters/$id';

    void suggest(List<int> chapterIds) => api.serve(
          Endpoints.itemsOverview,
          jsonEncode({
            'to_practice': [
              for (final id in chapterIds)
                {'type': 'chapter', 'id': id, 'title': 'Chapter $id'},
            ],
          }),
        );

    void serveChapter(int id, {int? finishedTest}) => api.serve(
          chapterPath(id),
          jsonEncode({
            'chapter': {
              'id': id,
              'title': 'Chapter $id',
              'finished_diagnostic_exercise_id': finishedTest,
            },
          }),
        );

    void serveExercise(int id) {
      api.serve(Endpoints.exerciseResults(id), '{"exercise":{}}');
      api.serve(Endpoints.exerciseQuestions(id), '{"questions":[]}');
    }

    setUp(() => api.serve(Endpoints.recentItems, recentItemsBody({})));

    test('the finished test of a suggested chapter is fetched', () async {
      suggest([501, 502]);
      serveChapter(501, finishedTest: 9001);
      serveChapter(502);
      serveExercise(9001);

      final report = await buildService().sync();

      expect(
        api.requests.where((path) => !fixedCalls.contains(path)),
        [
          chapterPath(501),
          Endpoints.exerciseResults(9001),
          Endpoints.exerciseQuestions(9001),
          chapterPath(502),
        ],
      );
      expect(report.exercisesFetched, 1);
      expect(report.isClean, isTrue);
    });

    test('a test already stored costs the chapter request and no more',
        () async {
      suggest([501]);
      serveChapter(501, finishedTest: 9001);
      serveExercise(9001);
      await buildService().sync();
      api.requests.clear();

      final report = await buildService().sync();

      expect(api.requests.where((path) => !fixedCalls.contains(path)),
          [chapterPath(501)]);
      expect(report.isClean, isTrue);
    });

    test('a suggested topic is not asked for as a chapter', () async {
      api.serve(
        Endpoints.itemsOverview,
        jsonEncode({
          'to_practice': [
            {'type': 'learning_path', 'topic_id': 1620, 'id': 77},
          ],
        }),
      );

      await buildService().sync();

      expect(api.requests, fixedCalls);
    });

    test('a chapter that left the suggestions is asked for once more',
        () async {
      // Finishing the test can be what takes the chapter off the list, and
      // then the list that names it is the one from the sync before.
      suggest([501]);
      serveChapter(501);
      await buildService().sync();
      suggest([]);
      serveChapter(501, finishedTest: 9001);
      serveExercise(9001);
      api.requests.clear();

      await buildService().sync();

      expect(api.requests, contains(Endpoints.exerciseResults(9001)));
      api.requests.clear();

      await buildService().sync();

      expect(api.requests, fixedCalls);
    });

    test('a chapter that left and answered is left alone until it is back',
        () async {
      suggest([501]);
      serveChapter(501);
      serveChapter(502);
      await buildService().sync();
      suggest([]);
      await buildService().sync();
      suggest([502]);
      api.requests.clear();

      await buildService().sync();

      expect(api.requests, isNot(contains(chapterPath(501))),
          reason: 'the list changed again, and the chapter did not');

      suggest([501]);
      await buildService().sync();
      expect(api.requests, contains(chapterPath(501)));
    });

    test('a chapter that left while it could not be read is asked for again',
        () async {
      suggest([501]);
      serveChapter(501);
      await buildService().sync();
      suggest([]);
      api.serveStatus(chapterPath(501), 500);
      expect((await buildService().sync()).incomplete, isTrue);
      serveChapter(501, finishedTest: 9001);
      serveExercise(9001);
      api.requests.clear();

      final report = await buildService().sync();

      expect(api.requests, contains(Endpoints.exerciseResults(9001)));
      expect(report.isClean, isTrue);
      api.requests.clear();

      await buildService().sync();

      expect(api.requests, fixedCalls);
    });

    test('a test that failed is retried after its chapter left', () async {
      suggest([501]);
      serveChapter(501);
      await buildService().sync();
      suggest([]);
      serveChapter(501, finishedTest: 9001);
      serveExercise(9001);
      api.serveStatus(Endpoints.exerciseResults(9001), 500);
      expect((await buildService().sync()).incomplete, isTrue);
      serveExercise(9001);
      api.requests.clear();

      final report = await buildService().sync();

      expect(api.requests.where((path) => !fixedCalls.contains(path)),
          [Endpoints.exerciseResults(9001)],
          reason: 'the stored chapter still names the test');
      expect(report.isClean, isTrue);
    });

    test('the chapters suggested now come before the ones that left',
        () async {
      suggest([501]);
      serveChapter(501);
      await buildService().sync();
      suggest([502]);
      serveChapter(502);
      api.requests.clear();

      await buildService().sync();

      expect(api.requests.where((path) => !fixedCalls.contains(path)),
          [chapterPath(502), chapterPath(501)]);
    });

    test('a refused chapter costs the practice nothing', () async {
      // A 403 stops the run. One for a chapter the account may not open would
      // stop every run, so the topics go first.
      suggest([501]);
      api.serveStatus(chapterPath(501), 403);
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [77]));
      serveExercise(77);

      final report = await buildService().sync();

      expect(report.exercisesFetched, 1);
      expect(report.incomplete, isTrue);
    });

    test('nor does it cost the chapters after it', () async {
      suggest([501, 502]);
      api.serveStatus(chapterPath(501), 403);
      serveChapter(502, finishedTest: 9001);
      serveExercise(9001);

      final report = await buildService().sync();

      expect(report.exercisesFetched, 1);
      expect(report.incomplete, isTrue);
    });

    test('and an account refused every chapter is not asked for them all',
        () async {
      // Nothing settles a refusal, so each sync would ask for every chapter
      // StudyGo has ever suggested.
      suggest([for (var id = 501; id <= 520; id++) id]);
      api.serveAll((path) => path.startsWith(chapterPath(5)),
          '{"error":"refused"}', status: 403);

      final report = await buildService().sync();

      expect(api.requests.where((path) => path.startsWith(chapterPath(5))),
          hasLength(3));
      expect(report.incomplete, isTrue);
    });

    test('nor are they all when StudyGo has renamed what a chapter is in',
        () async {
      suggest([for (var id = 501; id <= 520; id++) id]);
      api.serveAll((path) => path.startsWith(chapterPath(5)), '{"part":{}}');

      final report = await buildService().sync();

      expect(api.requests.where((path) => path.startsWith(chapterPath(5))),
          hasLength(3));
      expect(report.incomplete, isTrue);
      expect(report.unreachable, isFalse,
          reason: 'everything else has answered');
    });

    test('a chapter that left and answered with no chapter is asked for again',
        () async {
      suggest([501]);
      serveChapter(501);
      await buildService().sync();
      suggest([]);
      api.serve(chapterPath(501), '<html>onderhoud</html>');
      await buildService().sync();
      serveChapter(501);
      api.requests.clear();

      await buildService().sync();

      expect(api.requests, contains(chapterPath(501)));
    });

    test('a chapter that could not be read leaves the run incomplete',
        () async {
      suggest([501]);
      api.serveStatus(chapterPath(501), 500);

      final report = await buildService().sync();

      expect(report.incomplete, isTrue,
          reason: 'it may hold a finished test nobody has seen');
      expect(api.requests, contains(Endpoints.recentItems),
          reason: 'and it costs the topics nothing');
    });

    test('a test that could not be read leaves the run incomplete', () async {
      suggest([501]);
      serveChapter(501, finishedTest: 9001);
      serveExercise(9001);
      api.serveStatus(Endpoints.exerciseResults(9001), 500);

      final report = await buildService().sync();

      expect(report.incomplete, isTrue);
    });

    test('a chapter StudyGo no longer serves is asked for twice, then left',
        () async {
      suggest([501]);
      api.serveStatus(chapterPath(501), 404);
      await buildService().sync();
      await aDayPasses();
      await buildService().sync();
      api.requests.clear();

      final report = await buildService().sync();

      expect(api.requests, fixedCalls);
      expect(report.isClean, isTrue);
    });

    test('two 404s with an answer between them do not retire a chapter',
        () async {
      suggest([501]);
      for (var i = 0; i < 2; i++) {
        api.serveStatus(chapterPath(501), 404);
        await buildService().sync();
        serveChapter(501);
        await buildService().sync();
        await aDayPasses();
      }
      api.requests.clear();

      await buildService().sync();

      expect(api.requests, contains(chapterPath(501)));
    });

    for (final (what, body) in [
      ('no object', '{"chapter":"not an object"}'),
      ('no JSON', 'not json'),
      (
        'a test id of another type',
        '{"chapter":{"finished_diagnostic_exercise_id":"9001"}}'
      ),
      ('no word about a test', '{"chapter":{"id":501}}'),
    ]) {
      test('a chapter with $what is reported, and aborts nothing', () async {
        suggest([501]);
        api.serve(chapterPath(501), body);

        final report = await buildService().sync();

        expect(api.requests, contains(Endpoints.recentItems));
        expect(report.incomplete, isTrue,
            reason: 'a test may be named where nobody reads it');
      });
    }

    test('one chapter without the field says nothing while another has it',
        () async {
      // StudyGo leaves some empty fields out, and a warning on every sync
      // would be a warning nobody reads.
      suggest([501, 502]);
      serveChapter(501);
      api.serve(chapterPath(502), '{"chapter":{"id":502}}');

      expect((await buildService().sync()).isClean, isTrue);
    });
  });

  group('following topics the responses name', () {
    // recent_items returns 20 of 105 and the parameter for the rest has never
    // been observed. Following the ids other responses hand us is how the
    // record reaches practice the recent list never mentions — and it invents
    // no address, which is the line that separates it from enumeration.

    test('fetches a parent topic the recent list never mentioned', () async {
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [], parentTopicIds: [1618]));
      api.serve(Endpoints.topic(1618), topicBody(1618, []));

      final report = await buildService().sync();

      expect(api.requests, contains(Endpoints.topic(1618)));
      expect(report.topicsDiscovered, 1);
    });

    test('does not recurse into the parents of a discovered topic', () async {
      // One hop, deliberately. A second would be discovering topics two
      // removes from anything he has touched recently.
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [], parentTopicIds: [1618]));
      api.serve(Endpoints.topic(1618), topicBody(1618, [], parentTopicIds: [1616]));
      api.serve(Endpoints.topic(1616), topicBody(1616, []));

      await buildService().sync();

      expect(api.requests, isNot(contains(Endpoints.topic(1616))));
    });

    test('does not re-fetch a topic the recent list already walked', () async {
      api.serve(Endpoints.recentItems,
          recentItemsBody({1620: 1787501163, 1618: 1787501000}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [], parentTopicIds: [1618]));
      api.serve(Endpoints.topic(1618), topicBody(1618, []));

      await buildService().sync();

      expect(
        api.requests.where((p) => p == Endpoints.topic(1618)).length,
        1,
        reason: 'walked once from the recent list, not again as a parent',
      );
    });

    test('does not re-fetch a discovered topic already in the store', () async {
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [], parentTopicIds: [1618]));
      api.serve(Endpoints.topic(1618), topicBody(1618, []));

      await buildService().sync();
      final firstRun = api.requests.length;
      await buildService().sync();

      expect(
        api.requests.length - firstRun,
        lessThan(firstRun),
        reason: 'the second run should not redo the discovery',
      );
    });

    test('follows the exercises of a discovered topic', () async {
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [], parentTopicIds: [1618]));
      api.serve(Endpoints.topic(1618), topicBody(1618, [777]));
      api.serve(Endpoints.exerciseResults(777), '{"exercise":{}}');
      api.serve(Endpoints.exerciseQuestions(777), '{"questions":[]}');

      await buildService().sync();

      expect(api.requests, contains(Endpoints.exerciseResults(777)));
      expect(api.requests, contains(Endpoints.exerciseQuestions(777)));
    });

    test('a discovered topic with a failed exercise leaves the run incomplete',
        () async {
      // This pass gates on having the topic *body*, so once that lands the
      // topic is never revisited. Without the completeness roll-up, an
      // exercise whose questions endpoint failed was stranded for good and
      // the run reported clean.
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [], parentTopicIds: [1618]));
      api.serve(Endpoints.topic(1618), topicBody(1618, [777]));
      api.serve(Endpoints.exerciseResults(777), '{"exercise":{}}');
      api.serveStatus(Endpoints.exerciseQuestions(777), 500);

      final report = await buildService().sync();

      expect(report.topicsDiscovered, 1);
      expect(report.incomplete, isTrue,
          reason: 'a stranded exercise must not read as a clean run');
    });

    test('and the next run finishes that exercise, from the stored body',
        () async {
      // Saying "incomplete" was not enough: the body had landed, so every
      // later run skipped the topic, never saw the exercise again, and
      // reported clean. The stored body still names it.
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [], parentTopicIds: [1618]));
      api.serve(Endpoints.topic(1618), topicBody(1618, [777]));
      api.serve(Endpoints.exerciseResults(777), '{"exercise":{}}');
      api.serveStatus(Endpoints.exerciseQuestions(777), 500);
      await buildService().sync();

      api.serve(Endpoints.exerciseQuestions(777), '{"questions":[]}');
      api.requests.clear();
      final second = await buildService().sync();

      expect(api.requests, contains(Endpoints.exerciseQuestions(777)));
      expect(api.requests, isNot(contains(Endpoints.topic(1618))),
          reason: 'read from the store, not fetched again');
      expect(second.incomplete, isFalse);
    });

    test('a parent named by a topic bookmarked in a run cut short is followed',
        () async {
      // The child is bookmarked before its parents are followed, so a run
      // that stopped in between — the budget, Stop, a 401, the network —
      // left later runs skipping the child and never naming the parent.
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serve(
          Endpoints.topic(1620), topicBody(1620, [777], parentTopicIds: [1618]));
      api.serve(Endpoints.exerciseResults(777), '{"exercise":{}}');
      api.serve(Endpoints.exerciseQuestions(777), '{"questions":[]}');
      api.serve(Endpoints.topic(1618), topicBody(1618, []));

      // Three profile calls, the list, the child and its exercise: seven.
      // The eighth would have been the parent.
      final first = await SyncService(
        client: StudyGoClient(
          httpClient: api.client,
          session: SessionCookies({StudyGoClient.authCookieName: 'tok-fake'}),
          baseUrl: baseUrl,
        ),
        snapshots: snapshots,
        topicStates: topicStates,
        delay: (_) async {},
        maxRequests: 7,
      ).sync();
      expect(first.budgetExhausted, isTrue);
      expect(api.requests, isNot(contains(Endpoints.topic(1618))));

      api.requests.clear();
      await buildService().sync();

      expect(api.requests, isNot(contains(Endpoints.topic(1620))),
          reason: 'the child is bookmarked and stays skipped');
      expect(api.requests, contains(Endpoints.topic(1618)),
          reason: 'its parent, named by the stored body');
    });

    test('an exercise StudyGo no longer serves stops holding its topic open',
        () async {
      // The endpoint notes say items expire with a 404. One that does kept its
      // topic unbookmarked for good: two requests and "did not get
      // everything" on every sync after, which teaches a parent to ignore the
      // warning. A second 404 a day later settles it; one could be a blip.
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [777]));
      api.serve(Endpoints.exerciseResults(777), '{"exercise":{}}');
      api.serveStatus(Endpoints.exerciseQuestions(777), 404);

      expect((await buildService().sync()).incomplete, isTrue);
      await aDayPasses();
      expect((await buildService().sync()).incomplete, isTrue,
          reason: 'one more try, in case the first was a blip');

      api.requests.clear();
      final third = await buildService().sync();

      expect(api.requests, isNot(contains(Endpoints.exerciseQuestions(777))));
      expect(third.incomplete, isFalse);

      api.requests.clear();
      await buildService().sync();
      expect(api.requests, isNot(contains(Endpoints.topic(1620))),
          reason: 'the topic is bookmarked now');
    });

    test('nor does one StudyGo answers without questions', () async {
      // Not a 404, and no question list either. It would be asked for on every
      // sync after, and three of them in a row would end each of those early.
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [777]));
      api.serve(Endpoints.exerciseResults(777), '{"exercise":{}}');
      api.serve(Endpoints.exerciseQuestions(777), '{"kind":"other"}');

      expect((await buildService().sync()).incomplete, isTrue);
      await aDayPasses();
      expect((await buildService().sync()).incomplete, isTrue,
          reason: 'one more try, in case the first was a blip');

      api.requests.clear();
      final third = await buildService().sync();

      expect(api.requests, isNot(contains(Endpoints.exerciseQuestions(777))));
      expect(third.isClean, isTrue);
    });

    test('a maintenance page a day apart retires nothing', () async {
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [777]));
      api.serve(Endpoints.exerciseResults(777), '{"exercise":{}}');
      api.serve(Endpoints.exerciseQuestions(777), '<p>onderhoud</p>');
      await buildService().sync();
      await aDayPasses();
      await buildService().sync();
      api.requests.clear();

      await buildService().sync();

      expect(api.requests, contains(Endpoints.exerciseQuestions(777)));
    });

    test('two 404s within one bad hour do not retire anything', () async {
      // Syncing twice while StudyGo answered everything with a 404 gave an
      // exercise up for good, and nothing on screen ever said so.
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serve(Endpoints.topic(1620), topicBody(1620, [777]));
      api.serve(Endpoints.exerciseResults(777), '{"exercise":{}}');
      api.serveStatus(Endpoints.exerciseQuestions(777), 404);
      await buildService().sync();
      await buildService().sync();

      api.serve(Endpoints.exerciseQuestions(777), '{"questions":[]}');
      api.requests.clear();
      final report = await buildService().sync();

      expect(api.requests, contains(Endpoints.exerciseQuestions(777)));
      expect(report.incomplete, isFalse);
    });

    test('a listed topic StudyGo no longer serves is asked for twice, then left',
        () async {
      // The recent list can keep naming a topic that has gone, and with no
      // body there is never a bookmark to stop on: every sync asked again.
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serveStatus(Endpoints.topic(1620), 404);

      await buildService().sync();
      await aDayPasses();
      api.requests.clear();
      await buildService().sync();
      expect(api.requests, contains(Endpoints.topic(1620)),
          reason: 'one more try, in case the first was a blip');

      api.requests.clear();
      final third = await buildService().sync();

      expect(api.requests, isNot(contains(Endpoints.topic(1620))));
      expect(third.isClean, isTrue);
    });

    test('a topic that had gone is asked for again once it is touched again',
        () async {
      // Practice after the refusals is evidence the topic is back. Leaving it
      // out would hide work the child did.
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serveStatus(Endpoints.topic(1620), 404);
      await buildService().sync();
      await aDayPasses();
      await buildService().sync();

      final touchedLater = DateTime.now()
              .add(const Duration(days: 1))
              .millisecondsSinceEpoch ~/
          1000;
      api.serve(Endpoints.recentItems, recentItemsBody({1620: touchedLater}));
      api.serve(Endpoints.topic(1620), topicBody(1620, []));
      api.requests.clear();
      final report = await buildService().sync();

      expect(api.requests, contains(Endpoints.topic(1620)));
      expect(report.topicsFetched, 1);
    });

    test('a parent topic StudyGo no longer serves is asked for twice, then left',
        () async {
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serve(Endpoints.topic(1620), jsonEncode({
        'topic': {
          'id': 1620,
          'title': 'Topic 1620',
          'exercises': <Object?>[],
          'parent_topics': [
            {'id': 495},
          ],
        },
      }));
      api.serveStatus(Endpoints.topic(495), 404);

      await buildService().sync();
      await aDayPasses();
      api.requests.clear();
      await buildService().sync();
      expect(api.requests, contains(Endpoints.topic(495)),
          reason: 'one more try, in case the first was a blip');

      api.requests.clear();
      final third = await buildService().sync();

      expect(api.requests, isNot(contains(Endpoints.topic(495))));
      expect(third.isClean, isTrue);
    });

    test('a topic body with odd parents does not abort the sync', () async {
      api.serve(Endpoints.recentItems, recentItemsBody({1620: 1787501163}));
      api.serve(Endpoints.topic(1620), jsonEncode({
        'topic': {
          'id': 1620,
          'title': 'Topic 1620',
          'exercises': <Object?>[],
          'parent_topics': 'not a list at all',
        },
      }));

      final report = await buildService().sync();

      expect(report.sessionExpired, isFalse);
      expect(report.topicsFetched, 1);
    });
  });

}
