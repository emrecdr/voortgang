import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/parser/parser_service.dart';
import 'package:voortgang/refresh.dart';
import 'package:voortgang/session/session_cookies.dart';
import 'package:voortgang/store/database.dart';
import 'package:voortgang/sync/sync_service.dart';

/// The dashboard's one button, which is two operations.
///
/// Served from the captured fixtures rather than from hand-written stubs,
/// because the thing under test is whether a fetch turns into something the
/// dashboard can read — and a stub carrying only the ids the *sync* follows
/// parses to nothing at all. That is not a hypothetical: the first version of
/// this file used the sync tests' fixtures and got seven snapshots, sixteen
/// parse failures and zero events, which looked exactly like a broken parse
/// step and was in fact a payload with no `title`, `subject` or `topic_id` in
/// it. The sync only ever needed the ids.
void main() {
  // Longer than the 30-second default, which these blew twice in about fifteen
  // runs. When it fired, the teardown closed the database under a still-running
  // sync, so the failure surfaced as "Can't re-open a database after closing
  // it" and hid the timeout that caused it.
  //
  // The cost is not the sync. Timing every request showed one stall of 11.9 s
  // between the first and the second, with every other gap at 1–7 ms — and the
  // first request is where the first response is written, which is where drift
  // opens the database. Timed on its own, with no HTTP and no parser at all,
  // `AppDatabase.memory()` costs 1 ms to construct and its *first query* costs
  // 184 ms, 195 ms, 205 ms, 271 ms, 6.4 s and 14.5 s across six runs. The
  // second query is always under a millisecond.
  //
  // So it is drift's lazy `ensureOpen` loading the native SQLite library,
  // charged to whichever test touches a database first, and varying by two
  // orders of magnitude with what the OS has cached. Nothing here can make
  // that faster; a timeout that survives the worst of it is the whole fix.
  const generous = Timeout(Duration(minutes: 2));

  final session = SessionCookies({StudyGoClient.authCookieName: 'token'});

  late AppDatabase database;
  setUp(() => database = AppDatabase.memory());
  tearDown(() => database.close());

  String fixture(String name) => File('test/fixtures/$name').readAsStringSync();
  http.Response ok(String body) => http.Response(body, 200);

  /// StudyGo as captured, answering by shape rather than by exact id.
  ///
  /// `recent_items.json` is the real first page: four items out of a stated
  /// 105. Later offsets answer empty so the paging walk terminates — re-serving
  /// page one would loop until the request budget stopped it, and the test
  /// would be measuring the budget.
  MockClient asCaptured([Map<String, http.Response> instead = const {}]) =>
      MockClient((request) async {
        final url = request.url;
        final path = url.path;
        if (instead.containsKey(path)) return instead[path]!;

        if (path == Endpoints.userData) return ok(fixture('get_user_data.json'));
        if (path == Endpoints.itemsOverview) {
          return ok(fixture('items_overview.json'));
        }
        if (path == Endpoints.scheduledLessons) {
          return ok(fixture('scheduled_lessons.json'));
        }
        if (path == Endpoints.recentItems) {
          final offset = int.tryParse(url.queryParameters['offset'] ?? '0') ?? 0;
          return ok(offset == 0
              ? fixture('recent_items.json')
              : '{"recent_items":[],"total_count":105}');
        }
        if (RegExp(r'^/api/v3/public/topics/\d+$').hasMatch(path)) {
          return ok(fixture('topic_detail.json'));
        }
        if (RegExp(r'^/api/v3/public/exercises/\d+/results$').hasMatch(path)) {
          return ok(fixture('exercise_results.json'));
        }
        if (RegExp(r'^/api/v3/public/exercises/\d+/questions$').hasMatch(path)) {
          return ok(fixture('exercise_questions.json'));
        }
        return http.Response('{"error":"unregistered"}', 404);
      });

  Future<int> storedEvents() async =>
      (await ParsedEventStore(database).allEvents()).length;

  StoreRefresh refreshing([Map<String, http.Response> instead = const {}]) =>
      StoreRefresh(
        session: session,
        database: database,
        httpClient: asCaptured(instead),
        // Zero rather than the real 250 ms. The pacing is for StudyGo's
        // benefit and is asserted on directly in test/sync/pacing_test.dart.
        requestInterval: Duration.zero,
      );

  test('a sync on its own leaves the dashboard nothing to read', () async {
    // The bug this class exists to prevent, demonstrated rather than
    // described. `SyncService` writes snapshots, the dashboard reads events,
    // and only the parser turns one into the other — so a button wired
    // straight to `sync()` would fetch a month of practice and change nothing
    // on screen.
    await SyncService(
      client: StudyGoClient(httpClient: asCaptured(), session: session),
      snapshots: SnapshotStore(database),
      topicStates: TopicStateStore(database),
      requestInterval: Duration.zero,
    ).sync();

    expect(await database.select(database.snapshots).get(), isNotEmpty,
        reason: 'the sync should have stored something');
    expect(await storedEvents(), isZero,
        reason: 'a sync alone cannot be expected to produce events');
  }, timeout: generous);

  test('a refresh derives what it fetched', () async {
    expect(await storedEvents(), isZero);

    final report = await refreshing().run();

    expect(report.sessionExpired, isFalse);
    expect(await storedEvents(), greaterThan(0),
        reason: 'the parse did not run, so the button would change nothing');
  }, timeout: generous);

  test('how it ended is on record, from its first request to its last read',
      () async {
    // The app can be quit in between, and then this record is all the next
    // launch has to tell half a sync from a whole one.
    final preferences = PreferencesStore(database);
    final during = <LastSync?>[];
    final captured = asCaptured();
    final watching = MockClient((request) async {
      during.add(await preferences.lastSync());
      return captured.get(request.url);
    });
    StoreRefresh run(http.Client client) => StoreRefresh(
        session: session,
        database: database,
        httpClient: client,
        requestInterval: Duration.zero);

    // `recent_items.json` is four items of a stated 105, so not everything.
    expect((await run(watching).run()).incomplete, isTrue);
    expect(during.toSet(), {LastSync.started});
    expect(await preferences.lastSync(), LastSync.incomplete);

    final report = await refreshing({
      Endpoints.recentItems: ok('{"recent_items":[],"total_count":0}'),
    }).run();
    expect(report.incomplete, isFalse, reason: 'the premise');
    expect(await preferences.lastSync(), LastSync.complete);

    await run(MockClient((_) async => throw http.ClientException('no Wi-Fi')))
        .run();
    expect(await preferences.lastSync(), LastSync.unreachable);
  }, timeout: generous);

  test('an incomplete fetch still derives the half that arrived', () async {
    // Punishing the user twice for one failed request is the easy mistake
    // here: refusing to derive because the fetch was imperfect throws away
    // everything that did arrive.
    final report = await refreshing({
      '/api/v3/public/exercises/409016402/questions':
          http.Response('upstream fell over', 500),
    }).run();

    expect(report.incomplete, isTrue, reason: 'the fetch should have noticed');
    expect(await storedEvents(), greaterThan(0),
        reason: 'what did arrive should still have been derived');
  }, timeout: generous);

  test('an expired session comes back as a report, not an exception', () async {
    // `SyncService.sync` is documented never to throw for anything StudyGo can
    // do to it, and the root catches only what sqlite can raise. A 401
    // arriving as an exception would be rendered as an unexplained failure
    // instead of the "sign in again" banner it should raise.
    final report = await refreshing({
      Endpoints.userData: http.Response('<html>Unauthorized</html>', 401),
    }).run();

    expect(report.sessionExpired, isTrue);
    expect(report.incomplete, isTrue);
  }, timeout: generous);

  test('a second refresh does not duplicate what the first derived', () async {
    await refreshing().run();
    final afterFirst = await storedEvents();
    expect(afterFirst, greaterThan(0));

    await refreshing().run();

    // `parseNew` skips snapshots it has already parsed, and the store is
    // content-addressed, so a steady-state refresh must not double every
    // event it has seen before.
    expect(await storedEvents(), afterFirst);
  }, timeout: generous);
}
