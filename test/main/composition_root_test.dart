import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/main.dart';
import 'package:voortgang/nestwatch/practice_push.dart';
import 'package:voortgang/parser/parser_service.dart';
import 'package:voortgang/session/session_cookies.dart';
import 'package:voortgang/session/session_store.dart';
import 'package:voortgang/store/database.dart';
import 'package:voortgang/store/open_store.dart';
import 'package:voortgang/sync/sync_service.dart';

import 'package:voortgang/session/login_page.dart';

import '../support/localised.dart';
import '../support/screen_text.dart';
import '../support/seed_snapshot.dart';
import '../support/seeded_database.dart';
import '../support/tokens.dart';

/// The decisions [HomePage] makes before anything else runs.
///
/// **This file exists because a mutation sweep of `main.dart` survived four
/// times out of four.** Flipping the operator behind the session-dead banner,
/// behind the sync affordance, and behind the refresh guard changed nothing
/// any test could see — not because the operators were right, but because
/// `_HomePageState` built its own store, client and clock, so no test could
/// reach them. The seams these tests drive were added for this.
///
/// The cases here are deliberately about a *cold launch*: the state the app is
/// in when it is opened, before any sync has run and while `_lastReport` is
/// still null. That is the branch the reactive signals cannot cover and the
/// one a parent returning after a week actually meets.
///
/// Where the sweep stands after this file, re-run rather than assumed:
///
/// | site | mutation | verdict |
/// |---|---|---|
/// | `syncIncomplete` | `?? false` → `?? true` | killed |
/// | `_refresh` guard | `\|\|` → `&&` | killed |
/// | sync affordance | `&&` → `\|\|` | killed |
/// | injected clock | `_now()` → `DateTime.now()` | killed |
/// | probe host filter | `isStudyGoHost` → `true` | killed |
/// | save-failure report | `_sessionError = …` → `null` | killed |
/// | endpoint observer | `&&` → `\|\|` | **survives** |
///
/// The last one is left uncovered on purpose. `_endpoints.add(endpoint) &&
/// mounted` guards a `setState` in the debug shell's observer, and reaching it
/// means driving the login WebView — real machinery for a fault whose whole
/// effect is a redundant rebuild on a screen that exists to show raw
/// responses. Saying so here is worth more than a test that pretends
/// otherwise: an uncovered line somebody chose is different from one nobody
/// noticed.
///
/// The WebView is now driven for one case regardless — the sign-in whose save
/// the keychain refuses — by calling `onSessionCaptured` on the real page
/// `_login` pushed and draining the platform assertion its subtree throws.
/// That reaches the callback without pretending the web view works, which is
/// the only part of it any of this depends on.
///
/// The clock row is enforced twice over: `_now()` is what the tests inject,
/// and a source guard at the bottom of this file asserts that `main.dart`
/// reads the wall clock in exactly one place. The reading `syncElapsed` did
/// behind the seam's back was invisible in production, where both calls
/// return the same instant, and no behavioural test would ever have found
/// it.
void main() {
  /// The captured token's real expiry, which passed on 2026-09-03.
  final expiry = DateTime.utc(2026, 9, 3, 22, 8, 25);

  /// A store already holding a session, as it is on the second launch.
  SessionStore storeHolding(String token) {
    final store = InMemorySessionStore();
    store.save(SessionCookies({StudyGoClient.authCookieName: token}));
    return store;
  }

  /// An open store holding one attempt, with a file beside it that is never
  /// read for content — `_databaseFile` exists only to report a size.
  ///
  /// Seeded rather than empty on purpose. An empty store never reaches the
  /// header: `DashboardScreen._buildView` returns null and the three-step
  /// first-run screen replaces it, which is deliberate — "the empty store has
  /// its own screen, and it explains the three steps rather than showing an
  /// aged header with nothing under it". A banner test against an empty store
  /// therefore passes or fails for the wrong reason.
  ///
  /// [fetchedAt] is when this store last heard from StudyGo, and it defaults
  /// to the test's own clock — i.e. just now.
  ///
  /// **Fresh by default, because the app refreshes a stale store on launch.**
  /// Before that rule existed the value did not matter and the helper used a
  /// fixed August date; afterwards every test whose clock was in September
  /// launched into a sync it had not asked for, and four of them started
  /// making requests. A test that wants to meet the rule passes an older
  /// instant and says so, the way the group below does.
  Future<(AppDatabase, File)> seededStore([DateTime? fetchedAt]) async {
    final database = await databaseWithOneAttempt(DateTime.utc(2026, 9, 1));
    if (fetchedAt != null) {
      await seedPracticeList(database, fetchedAt);
    }
    return (database, File('composition-root-test.sqlite'));
  }

  Future<void> launch(
    WidgetTester tester, {
    required SessionStore sessionStore,
    required DateTime at,
    Future<(AppDatabase, File)> Function()? openStore,
    http.Client? httpClient,
    Future<void> Function()? clearCookies,
    Future<PushReport?> Function(AppDatabase, DateTime)? sendEarnedTime,
    Future<void> Function()? forgetDatabaseKey,
  }) async {
    await tester.pumpWidget(localisedApp(
      home: HomePage(
        sessionStore: sessionStore,
        openStore: openStore ?? () => seededStore(at),
        clock: () => at,
        httpClient: httpClient,
        // A no-op by default: the real one is a platform channel, and a
        // test that reached it would pass only by the error being caught.
        clearBrowserCookies: clearCookies ?? () async {},
        // Not linked to a Nestwatch, unless a test says otherwise — which is
        // also what the real path answers for a store with no pairing.
        sendEarnedTime: sendEarnedTime ?? (_, _) async => null,
        // A recorder by default: the real one is the platform keystore.
        forgetDatabaseKey: forgetDatabaseKey ?? () async {},
      ),
    ));
    await tester.pumpAndSettle();
  }

  group('a cold launch', () {
    testWidgets('says the session is dead when the stored token has expired',
        (tester) async {
      // The whole point of reading `exp` locally: no sync has run, so there is
      // no 401 to go on, and the token is the only thing that can speak.
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.add(const Duration(days: 4)),
      );

      expect(
        screenText(tester),
        contains('The StudyGo sign-in has expired'),
      );
    });

    testWidgets('says nothing about expiry while the token is still live',
        (tester) async {
      // The other half, and the one that makes the first assertion mean
      // something: a banner that is always up says nothing when it is up.
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
      );

      expectDrawn(tester, 'STREAK');

      expect(
        screenText(tester),
        isNot(contains('The StudyGo sign-in has expired')),
      );
    });

    testWidgets('says nothing about expiry when there is no session at all',
        (tester) async {
      // An absent token is unknown, not expired. Reporting "your session
      // expired" to somebody who has never signed in would send them looking
      // for a session they never had.
      await launch(
        tester,
        sessionStore: InMemorySessionStore(),
        at: expiry.add(const Duration(days: 4)),
      );

      expectDrawn(tester, 'Not signed in to StudyGo');

      expect(
        screenText(tester),
        isNot(contains('The StudyGo sign-in has expired')),
      );
    });

    testWidgets('offers no sync control until there is a session to sync with',
        (tester) async {
      // The store is open and holds practice, so this is the ordinary
      // dashboard rather than the first-run screen — the only thing missing is
      // somebody to sync as. `onSync` is null in that case and
      // `DashboardScreen` renders no control at all, which is the honest
      // affordance: a button that cannot work should not be offered.
      //
      // The guard behind it is an `&&`. As an `||` an open database alone
      // would light the control up with no session behind it.
      await launch(
        tester,
        sessionStore: InMemorySessionStore(),
        at: expiry.subtract(const Duration(days: 2)),
      );

      expectDrawn(tester, 'Not signed in to StudyGo');

      expect(screenText(tester), isNot(contains('Sync now')));
    });

    testWidgets('does not claim the last sync was incomplete', (tester) async {
      // `_lastReport` is null before any sync, and the `?? false` behind
      // `syncIncomplete` is what stops that reading as a shortfall. With
      // `?? true` this banner is permanently up on a store nothing is wrong
      // with.
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
      );

      expectDrawn(tester, 'STREAK');

      expect(
        screenText(tester),
        isNot(contains('The last sync did not get everything')),
      );
    });
  });

  group('refreshing because the app was opened', () {
    /// A client that answers every request with a 401.
    ///
    /// One response ends the traversal immediately — `SyncService` unwinds on
    /// a 401 rather than working through the remaining topics collecting more
    /// — so a test can prove a sync *started* without standing up a whole
    /// backfill. What is asserted is the first request, never the count.
    late List<Uri> requested;
    http.Client recorder() {
      requested = [];
      return MockClient((request) async {
        requested.add(request.url);
        return http.Response('{"error_type":"invalid_token"}', 401);
      });
    }

    /// A store whose last fetch was at [fetchedAt], or one never fetched.
    Future<(AppDatabase, File)> Function() storeFetchedAt(DateTime? fetchedAt) =>
        () async {
          final database = fetchedAt == null
              ? AppDatabase(NativeDatabase.memory())
              : await databaseWithOneAttempt(DateTime.utc(2026, 9, 1));
          if (fetchedAt != null) {
            await seedSnapshot(database,
                endpoint: '/test/fetched-at', fetchedAt: fetchedAt);
          }
          addTearDown(database.close);
          return (database, File('auto-refresh-test.sqlite'));
        };

    testWidgets('a store nobody has touched for hours syncs itself',
        (tester) async {
      // The case this exists for: he practised on Tuesday, nobody opened the
      // app until Friday, and the PC time was never granted because the push
      // rides on a sync that never ran.
      final client = recorder();
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
        openStore: storeFetchedAt(
            expiry.subtract(const Duration(days: 2, hours: 4))),
        httpClient: client,
      );
      await tester.pumpAndSettle();

      expect(requested, isNotEmpty,
          reason: 'four hours stale and a live session: it should have gone');
    });

    testWidgets('fresh numbers do not wait for the PC to answer',
        (tester) async {
      // The push to Nestwatch runs after the sync and under its lock, and
      // away from home it waits out a five-second connect timeout. The
      // dashboard reloaded only when the lock cleared, so for those seconds
      // it went on calling numbers it had just fetched hours old. Here the PC
      // never answers at all.
      //
      // A sign-in with weeks left: one about to run out takes the header's
      // slot ahead of the stale strip, and the strip is what this watches.
      // The clock is a day and a half after the seeded practice, so the
      // store is stale on its own terms as well as the fetch's.
      final at = DateTime.utc(2026, 9, 2, 14);
      final pc = Completer<PushReport?>();
      await tester.pumpWidget(localisedApp(
        home: HomePage(
          sessionStore:
              storeHolding(realShapedToken(DateTime.utc(2026, 9, 20))),
          openStore:
              storeFetchedAt(at.subtract(const Duration(hours: 13))),
          clock: () => at,
          // A second per answer, so the dashboard's first load reads the
          // store as it was — stale — before the sync has written anything.
          httpClient: MockClient((_) async {
            await Future<void>.delayed(const Duration(seconds: 1));
            return http.Response('{"recent_items":[],"total_count":0}', 200);
          }),
          clearBrowserCookies: () async {},
          sendEarnedTime: (_, _) => pc.future,
          forgetDatabaseKey: () async {},
        ),
      ));
      await tester.pump();
      await tester.pump();
      expect(screenText(tester),
          contains('Anything practised since then is not on this screen.'),
          reason: 'the premise: a stale store, read before the sync wrote');

      // Stepped, never settled: the lock and its one-second ticker are held
      // for as long as the push is.
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(seconds: 1));
      }

      expect(find.byTooltip('Syncing…'), findsWidgets,
          reason: 'still under the lock, waiting on the PC');
      expect(screenText(tester),
          isNot(contains('Anything practised since then is not on this screen.')),
          reason: 'StudyGo has answered; the screen should say so already');

      pc.complete(null);
      await tester.pumpAndSettle();
    });

    testWidgets('a store synced minutes ago is left alone', (tester) async {
      // The other half, and the one that keeps this inside "one family
      // reading their own data": switching apps four times in ten minutes
      // must cost StudyGo nothing.
      final client = recorder();
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
        openStore: storeFetchedAt(
            expiry.subtract(const Duration(days: 2, minutes: 10))),
        httpClient: client,
      );
      await tester.pumpAndSettle();

      expect(requested, isEmpty);
    });

    testWidgets('a store never synced at all is never synced automatically',
        (tester) async {
      // **The case the audit's own wording would have got wrong.** Its rule
      // was "if the newest observation is older than an hour", and a store
      // with no observation at all is older than everything. But the first
      // sync is a backfill of about a hundred paced requests over minutes,
      // not the four of steady state — starting one because somebody opened
      // the app is a surprise, and the first-run screen is already asking
      // them to press Sync.
      final client = recorder();
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
        openStore: storeFetchedAt(null),
        httpClient: client,
      );
      await tester.pumpAndSettle();

      expect(requested, isEmpty,
          reason: 'never fetched is not the same as fetched long ago');
    });

    testWidgets('nobody signed in means nothing is fetched', (tester) async {
      final client = recorder();
      await launch(
        tester,
        sessionStore: InMemorySessionStore(),
        at: expiry.subtract(const Duration(days: 2)),
        openStore: storeFetchedAt(
            expiry.subtract(const Duration(days: 2, hours: 4))),
        httpClient: client,
      );
      await tester.pumpAndSettle();

      expect(requested, isEmpty);
    });

    testWidgets('and coming back to the app after a while syncs too',
        (tester) async {
      // **The clock has to move for this to mean anything.** An earlier
      // version of this test launched fresh, resumed, and asserted nothing
      // was fetched — which passes exactly as well when the lifecycle
      // listener is not wired at all. So the clock is a variable here rather
      // than the harness's fixed instant: fresh at launch, an hour older at
      // resume, and the request is the difference.
      var now = expiry.subtract(const Duration(days: 2));
      final client = recorder();
      final store = storeFetchedAt(now.subtract(const Duration(minutes: 10)));

      await tester.pumpWidget(localisedApp(
        home: HomePage(
          sessionStore: storeHolding(realShapedToken(expiry)),
          openStore: store,
          clock: () => now,
          httpClient: client,
        ),
      ));
      await tester.pumpAndSettle();
      expect(requested, isEmpty, reason: 'ten minutes old at launch');

      now = now.add(const Duration(hours: 2));
      resume(tester);
      await tester.pumpAndSettle();

      expect(requested, isNotEmpty,
          reason: 'two hours later, coming back to the app should refresh it');
    });

    testWidgets('a refused session is tried again after an hour, not on every switch',
        (tester) async {
      // **The composed property, because each half is pinned elsewhere and
      // the gap is between them.** `sync_service_test` proves a 401 body is
      // stored ("expiry is evidence"), and the second test in this group
      // proves a fresh store is left alone. Together: a run StudyGo refused
      // still moves `lastFetchedAt`, so the next hour of app-switching costs
      // nothing, and a dead token is presented once an hour at most rather
      // than once per Cmd-Tab. The mutation this exists for is the
      // reasonable-sounding one — `lastFetchedAt` narrowed to *successful*
      // observations — which passes every other test in this file and turns
      // the rule into a standing hammer on an account that has already said
      // no, the shape `SyncService` stops within a run.
      //
      // Counts are exact here where the group's other tests avoid them: a
      // 401 on the first call ends the run (pinned in `sync_service_test`),
      // so one request is one run.
      //
      // Anchored to the wall clock, unlike its neighbours. The observation a
      // real run writes is stamped by `StudyGoClient`, which has no clock
      // seam, so the injected clock has to start where that one is.
      var now = DateTime.now();
      final client = recorder();
      await tester.pumpWidget(localisedApp(
        home: HomePage(
          sessionStore: storeHolding(
              realShapedToken(now.add(const Duration(days: 30)))),
          openStore: storeFetchedAt(now.subtract(const Duration(hours: 4))),
          clock: () => now,
          httpClient: client,
        ),
      ));
      await tester.pumpAndSettle();
      expect(requested, hasLength(1),
          reason: 'four hours stale: it went once, and was refused');

      now = now.add(const Duration(minutes: 10));
      resume(tester);
      await tester.pumpAndSettle();
      expect(requested, hasLength(1),
          reason: 'refused ten minutes ago is fresh, not stale');

      now = now.add(const Duration(hours: 2));
      resume(tester);
      await tester.pumpAndSettle();
      expect(requested, hasLength(2),
          reason: 'bounded rather than banned: after an hour it may try once');
    });
  });

  testWidgets('with no connection it says so, and calls no day empty',
      (tester) async {
    final at = DateTime(2026, 9, 10, 17);
    var online = false;
    await launch(tester,
        sessionStore:
            storeHolding(realShapedToken(at.add(const Duration(days: 9)))),
        at: at,
        openStore: () => seededStore(DateTime(2026, 9, 9, 21)),
        httpClient: MockClient((request) async => online
            ? http.Response('{}', 404)
            : throw http.ClientException('no route')));
    await tester.pumpAndSettle(const Duration(seconds: 1));

    expect(screenText(tester), contains('Could not reach StudyGo.'));
    expect(screenText(tester), contains('Not checked today'));
    expect(screenText(tester), isNot(contains('No finished exercise today')));

    online = true;
    await tester.tap(find.widgetWithText(TextButton, 'Try again'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(screenText(tester), isNot(contains('Could not reach StudyGo.')));
  });

  testWidgets('a sync without a connection does not renew a refused sign-in',
      (tester) async {
    // StudyGo said no, and then nobody was asked. The strip went away with
    // the Wi-Fi, and took the one button that helps with it.
    final at = DateTime(2026, 9, 10, 17);
    var answer = () => http.Response('{"error_type":"invalid_token"}', 401);
    await launch(tester,
        sessionStore:
            storeHolding(realShapedToken(at.add(const Duration(days: 9)))),
        at: at,
        openStore: () => seededStore(DateTime(2026, 9, 9, 21)),
        httpClient: MockClient((_) async => answer()));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(screenText(tester), contains('The StudyGo sign-in has expired'));

    answer = () => throw http.ClientException('no route');
    await tester.tap(find.byTooltip('Sync now'));
    await tester.pumpAndSettle(const Duration(seconds: 1));

    expect(screenText(tester), contains('The StudyGo sign-in has expired'));
  });

  group('a sync the app was quit in', () {
    final practised = DateTime.utc(2026, 9, 10, 15);
    final at = DateTime.utc(2026, 9, 10, 16);

    /// StudyGo with one exercise, finished [practised].
    MockClient studyGo([List<String>? requests]) => MockClient((request) async {
          final path = request.url.path;
          requests?.add(path);
          String captured(String name) => File('test/fixtures/$name')
              .readAsStringSync()
              .replaceAll(
                  '2026-08-23T15:59:20.000Z', practised.toIso8601String());
          final body = switch (path) {
            Endpoints.userData => '{"id":1,"streak":{"count":4}}',
            Endpoints.itemsOverview => '{"to_practice":[]}',
            Endpoints.scheduledLessons => '{"scheduled_lessons":[]}',
            Endpoints.recentItems => '{"recent_items":[{"link":'
                '{"type":"topic","id":1620},"last_touched":{"timestamp":'
                '${practised.millisecondsSinceEpoch ~/ 1000}}}],'
                '"total_count":1}',
            _ when path.contains('/topics/') => captured('topic_detail.json'),
            _ when path.endsWith('/results') =>
              captured('exercise_results.json'),
            _ when path.endsWith('/questions') => '{"questions":[]}',
            _ => null,
          };
          return body == null
              ? http.Response('{}', 404)
              : http.Response(body, 200,
                  headers: {'content-type': 'application/json; charset=utf-8'});
        });

    /// What a quit after [requests] of them leaves on disk: the bodies that
    /// arrived, and nothing the end of a sync does.
    Future<AppDatabase> quitAfter(int requests) async {
      final database = await databaseWithOneAttempt(
          practised.subtract(const Duration(days: 3)));
      await PreferencesStore(database).setLastSync(LastSync.started);
      final asked = <String>[];
      await SyncService(
        client: StudyGoClient(
            httpClient: studyGo(asked),
            session: SessionCookies({StudyGoClient.authCookieName: 'token'})),
        snapshots: SnapshotStore(database),
        topicStates: TopicStateStore(database),
        delay: (_) async {},
        shouldCancel: () => asked.length >= requests,
      ).sync();
      // The client stamps the wall clock on what it fetches, and this clock is
      // the test's.
      await database.update(database.observations).write(ObservationsCompanion(
          fetchedAt: Value(at.subtract(const Duration(minutes: 20)))));
      return database;
    }

    testWidgets('has what it fetched on screen at the next launch',
        (tester) async {
      final database = await quitAfter(1000);
      await launch(tester,
          sessionStore: InMemorySessionStore(),
          at: at,
          openStore: () async => (database, File('store.sqlite')));

      expect(screenText(tester), isNot(contains('No finished exercise today')),
          reason: 'the exercise was on disk, and nothing had read it');
      expect(screenText(tester),
          contains('The last sync did not get everything'));
    });

    testWidgets('pays for it, and says so while the PC cannot be told',
        (tester) async {
      final database = await quitAfter(1000);
      final preferences = PreferencesStore(database);
      await preferences.setNestwatchPairing(
          authority: '192.0.2.1:8443', fingerprint: '0' * 64);
      await preferences.setEarnQuestions(3);
      var result = PushResult.unreached;
      await launch(tester,
          sessionStore: InMemorySessionStore(),
          at: at,
          openStore: () async => (database, File('store.sqlite')),
          sendEarnedTime: (_, _) async => PushReport(result));

      expect(screenText(tester), contains('The PC has not been reached yet.'));

      result = PushResult.granted;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(screenText(tester), contains('Enough practice for PC time today.'));
      expect(screenText(tester), isNot(contains('has not been reached')));
    });

    testWidgets('is asked for again at once, not an hour later',
        (tester) async {
      final database = await quitAfter(4);
      final requests = <String>[];
      await launch(tester,
          sessionStore: storeHolding(
              realShapedToken(at.add(const Duration(days: 9)))),
          at: at,
          openStore: () async => (database, File('store.sqlite')),
          httpClient: studyGo(requests));
      await tester.pumpAndSettle(const Duration(seconds: 1));

      expect(requests, contains(Endpoints.recentItems));
      expect(screenText(tester), isNot(contains('No finished exercise today')));
      expect(screenText(tester),
          isNot(contains('The last sync did not get everything')));
    });

    testWidgets('one that ended without everything says so, and waits its hour',
        (tester) async {
      final database = await quitAfter(1000);
      await PreferencesStore(database).setLastSync(LastSync.incomplete);
      final requests = <String>[];
      await launch(tester,
          sessionStore: storeHolding(
              realShapedToken(at.add(const Duration(days: 9)))),
          at: at,
          openStore: () async => (database, File('store.sqlite')),
          httpClient: studyGo(requests));

      expect(requests, isEmpty);
      expect(screenText(tester),
          contains('The last sync did not get everything'));
    });
  });

  testWidgets('a sync that found no connection still says so after a restart',
      (tester) async {
    final at = DateTime(2026, 9, 10, 20);
    final database =
        await databaseWithOneAttempt(at.subtract(const Duration(minutes: 20)));
    await PreferencesStore(database).setLastSync(LastSync.unreachable);
    await launch(tester,
        sessionStore:
            storeHolding(realShapedToken(at.add(const Duration(days: 9)))),
        at: at,
        openStore: () async => (database, File('store.sqlite')));

    expect(screenText(tester), contains('Could not reach StudyGo'));
    expect(screenText(tester), isNot(contains('did not get everything')));
  });

  testWidgets('a store that opens and cannot be used is closed again',
      (tester) async {
    // It is offered for deletion, and a connection left on the file would
    // still hold what was deleted.
    final database = AppDatabase(NativeDatabase.memory());
    await database.customStatement('DROP TABLE preferences');
    await launch(tester,
        sessionStore: InMemorySessionStore(),
        at: expiry,
        openStore: () async => (database, File('store.sqlite')));

    expect(screenText(tester), contains('The local copy cannot be read'));
    await expectLater(
        database.customSelect('select 1').get(), throwsStateError);
  });

  group('quitting', () {
    // The app crashed while quitting on 2026-12-22: its database isolate was
    // stopped in the middle of a call and freed one statement twice.
    // Reproduced by stopping that isolate at work; closing first ends it.
    Future<AppExitResponse?> quit(WidgetTester tester) async {
      AppExitResponse? answer;
      unawaited(tester.binding
          .handleRequestAppExit()
          .then((response) => answer = response));
      await tester.pump(const Duration(seconds: 5));
      return answer;
    }

    testWidgets('closes the store first', (tester) async {
      late AppDatabase database;
      await launch(
        tester,
        sessionStore: InMemorySessionStore(),
        at: expiry,
        openStore: () async {
          final (opened, file) = await seededStore(expiry);
          database = opened;
          return (opened, file);
        },
      );

      expect(await quit(tester), AppExitResponse.exit);
      await expectLater(
          database.customSelect('select 1').get(), throwsStateError);
    });

    testWidgets('does not wait for a store that will not close',
        (tester) async {
      await launch(
        tester,
        sessionStore: InMemorySessionStore(),
        at: expiry,
        openStore: () async =>
            (_StuckDatabase(), File('composition-root-test.sqlite')),
      );

      expect(await quit(tester), AppExitResponse.exit);
    });
  });

  group('a first run', () {
    /// An open store with nothing in it, which is what routes to the
    /// three-step screen: `DashboardScreen._buildView` returns null on an
    /// empty event list and `_placeholder` falls through to `_firstRun`.
    Future<(AppDatabase, File)> emptyStore() async => (
          AppDatabase(NativeDatabase.memory()),
          File('composition-root-test.sqlite'),
        );

    testWidgets('can be signed in to without opening the debug shell',
        (tester) async {
      // **The wiring, not the widget.** `dashboard_screen_test.dart` proves
      // the button appears when it is given an `onLogin`; this proves the
      // composition root gives it one. Before, `_login` had exactly one call
      // site — inside `_controls()`, the debug shell — so a fresh install
      // showed "Sign in" as inert text and offered only *Open the debug
      // shell*. Both halves are needed: a button nothing wires up and a wire
      // with no button are the same bug from two sides.
      await launch(
        tester,
        sessionStore: InMemorySessionStore(),
        at: expiry.subtract(const Duration(days: 2)),
        openStore: emptyStore,
      );

      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    });
  });


  group('the debug shell probe', () {
    /// Every URL the app actually requested, and a 200 for each.
    ///
    /// The recorder is the assertion. "The screen said no" is worth little
    /// on its own — what matters is that nothing left the machine, and only
    /// the client can say that.
    late List<Uri> requested;

    http.Client recorder() {
      requested = [];
      return MockClient((request) async {
        requested.add(request.url);
        return http.Response('{"ok":true}', 200);
      });
    }

    /// Opens the shell, types [path] into the endpoint box and probes it.
    Future<void> probe(WidgetTester tester, String path) async {
      // Through the settings menu since 2026-09-09. The shell used to have a
      // fourth icon in the app bar beside Sync and Export, which read as an
      // equal of the two things a parent actually does.
      await tester.tap(find.byIcon(Icons.tune_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Diagnostics'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, path);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Probe'));
      await tester.pumpAndSettle();
    }

    testWidgets('will not send the session token to another host',
        (tester) async {
      // **The credential leak this box was.** `StudyGoClient.fetch` attaches
      // `__Host-token-master` as a cookie *and* as `x-auth-token` to whatever
      // base URL it was built with, and this field built that base URL from
      // any absolute URL pasted into it. No attack was needed: a URL copied
      // out of a bug report is enough, and the field is a plain TextField on
      // a screen whose whole purpose is pasting URLs into it.
      final client = recorder();
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
        httpClient: client,
      );

      await probe(tester, 'https://studygo.com.example.net/api/v3/get_user_data');

      expect(requested, isEmpty,
          reason: 'the token must not reach a host StudyGo does not own');
      expect(screenText(tester), contains('refused'));
    });

    testWidgets('will not send it in the clear either', (tester) async {
      // `startsWith('http')` matched both schemes, so the same field would
      // address plain HTTP — on a real StudyGo host, which makes it the
      // plausible mistake rather than the exotic one. A token in the clear is
      // a token anyone on the path has.
      final client = recorder();
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
        httpClient: client,
      );

      await probe(tester, 'http://api.studygo.com/api/v3/get_user_data');

      expect(requested, isEmpty);
      expect(screenText(tester), contains('refused'));
    });

    testWidgets('still probes a StudyGo subdomain, query and all',
        (tester) async {
      // The control that stops the two above passing for the wrong reason: a
      // guard that refused everything would satisfy them both.
      //
      // The query is here because it used to be dropped. `observableEndpoint`
      // preserves parameter *names* precisely so an undocumented `?page=2`
      // can be tried, and this box then threw the query away — so the one
      // discovery the observer exists to enable could not be acted on.
      final client = recorder();
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
        httpClient: client,
      );

      await probe(tester, 'https://learn.studygo.com/api/v3/recent_items?page=2');

      expect(requested.single.toString(),
          'https://learn.studygo.com/api/v3/recent_items?page=2');
    });
  });


  group('an expired session over a store that has data', () {
    /// Noon, and never the real clock: a sync some hours before it has to be on
    /// the same day. At night it was the day before, and the dashboard rightly
    /// said that nobody had looked today.
    final noon = DateTime(2026, 9, 10, 12);

    testWidgets('offers a way to sign in, where it says to sign in',
        (tester) async {
      // **Reported from use, 2026-09-26: "there is no link, no place to log
      // in".** The strip said "Sign in again to sync" and nothing on the
      // screen could do it. The only Sign in button was on the first-run
      // screen, which a store with data never shows again — the same
      // sentence-with-no-door the first-run screen was fixed for, one screen
      // further on.
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.add(const Duration(days: 4)),
      );
      expect(screenText(tester), contains('The StudyGo sign-in has expired'));

      await signIn(
          tester, realShapedToken(expiry.add(const Duration(days: 30))));

      expectDrawn(tester, 'No finished exercise today');
      expect(screenText(tester),
          isNot(contains('The StudyGo sign-in has expired')));
    });

    testWidgets('syncs once the new sign-in is in, without another press',
        (tester) async {
      // The strip said "Sign in again to sync", and after signing in nothing
      // synced: the dashboard went on showing days-old numbers under a strip
      // with no button, and earned PC time waited for a press nobody had
      // been told to make. Not gated on the hour the resume rule uses
      // `lastFetchedAt` for: the refused run counts there, so signing in
      // again within the hour would have synced nothing.
      final withNewToken = <Uri>[];
      final renewed = realShapedToken(expiry.add(const Duration(days: 30)));
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.add(const Duration(days: 4)),
        // Last answered successfully two days before the expiry: stale.
        openStore: () => seededStore(expiry.subtract(const Duration(days: 2))),
        httpClient: MockClient((request) async {
          if (request.headers[StudyGoClient.authHeaderName] == renewed) {
            withNewToken.add(request.url);
          }
          return http.Response('{"error_type":"invalid_token"}', 401);
        }),
      );
      expect(withNewToken, isEmpty);

      await signIn(tester, renewed);

      expect(withNewToken, isNotEmpty,
          reason: 'the new sign-in synced without another press');
    });

    testWidgets('and forgets the refusal once there is a new session',
        (tester) async {
      // **The 401 was a verdict on the old token.** The refusal was once a
      // flag that nothing but the next run cleared — so a parent who signed
      // in again, as told, was still told the session had expired, with a
      // live token in hand. The token's own
      // `exp` is live here on purpose: only the refusal can be keeping the
      // strip up.
      final live = realShapedToken(noon.add(const Duration(days: 30)));
      await launch(
        tester,
        sessionStore: storeHolding(live),
        at: noon,
        openStore: () => seededStore(noon.subtract(const Duration(hours: 4))),
        // StudyGo refuses the old token and takes a new one, as it would:
        // signing in now syncs, and a server refusing everything would make
        // that sync refuse the new sign-in too.
        httpClient: MockClient((request) async =>
            request.headers[StudyGoClient.authHeaderName] == live
                ? http.Response('{}', 401)
                : http.Response('{}', 200)),
      );
      expect(screenText(tester), contains('The StudyGo sign-in has expired'),
          reason: 'stale on launch, so it synced, and StudyGo said 401');

      await signIn(
          tester, realShapedToken(noon.add(const Duration(days: 31))));

      expect(screenText(tester), contains('Last practised'));
      expect(screenText(tester),
          isNot(contains('The StudyGo sign-in has expired')));
    });

    testWidgets('and a refusal that lands after a new sign-in is not pinned on it',
        (tester) async {
      // **A sync presents the token it started with.** StudyGo refusing that
      // token is a verdict on the old sign-in — including when the answer
      // arrives after the parent has already renewed, from the "runs out"
      // strip, while the sync was still out. Recorded as "the session was
      // refused", it called the brand-new sign-in expired and put the strip
      // back over it.
      final respond = Completer<http.Response>();
      await tester.pumpWidget(localisedApp(
        home: HomePage(
          sessionStore:
              storeHolding(realShapedToken(noon.add(const Duration(days: 1)))),
          openStore: () => seededStore(noon.subtract(const Duration(hours: 4))),
          clock: () => noon,
          httpClient: MockClient((_) => respond.future),
          clearBrowserCookies: () async {},
          sendEarnedTime: (_, _) async => null,
        ),
      ));
      // Pumped by hand: the sync is waiting on [respond] and its elapsed
      // counter ticks every second, so nothing would ever settle.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(screenText(tester), contains('runs out tomorrow'));

      await tester.tap(find.widgetWithText(TextButton, 'Sign in'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      tester.widget<LoginPage>(find.byType(LoginPage)).onSessionCaptured(
          SessionCookies({
        StudyGoClient.authCookieName:
            realShapedToken(noon.add(const Duration(days: 31))),
      }));
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      tester.takeException();

      respond.complete(http.Response('{"error_type":"invalid_token"}', 401));
      await tester.pumpAndSettle();

      expectDrawn(tester, 'STREAK');
      expect(screenText(tester),
          isNot(contains('The StudyGo sign-in has expired')));
    });

    testWidgets('and the login page it opens will not take the dead token back',
        (tester) async {
      // **The jar outlives the token.** The login page captured on its first
      // load if the WebView held an auth cookie at all — so after a 401 the
      // refused token could be "captured" before anybody typed anything,
      // reported as success, and the strip would be back. This reaches the
      // predicate `_login` really hands the page; the page's own use of it
      // sits behind the WebView, which a widget test cannot build.
      final refused =
          realShapedToken(noon.add(const Duration(days: 30)));
      await launch(
        tester,
        sessionStore: storeHolding(refused),
        at: noon,
        openStore: () => seededStore(noon.subtract(const Duration(hours: 4))),
        httpClient: MockClient((_) async => http.Response('{}', 401)),
      );

      await tester.tap(find.widgetWithText(TextButton, 'Sign in'));
      await tester.pumpAndSettle();
      tester.takeException();
      final isDead = tester.widget<LoginPage>(find.byType(LoginPage)).isDead!;
      SessionCookies jar(String token) =>
          SessionCookies({StudyGoClient.authCookieName: token});

      expect(isDead(jar(refused)), isTrue,
          reason: 'the exact token StudyGo said 401 to, though its exp is live');
      expect(isDead(jar(realShapedToken(expiry))), isTrue,
          reason: 'a token whose own exp passed on 2026-09-03');
      expect(
          isDead(jar(realShapedToken(
              noon.add(const Duration(days: 31))))),
          isFalse,
          reason: 'a new token is the sign-in this page exists for');
    });

    testWidgets('and offers nothing to press while the session is live',
        (tester) async {
      // The control. A button that is always there is a menu item, and it
      // would sit on the strip that says the numbers may be wrong.
      //
      // Five days out, not two: within three days the sign-in is *about to
      // run out*, and offering to renew it is the point (`signInRunsOut`).
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 5)),
      );

      expectDrawn(tester, 'STREAK');
      expect(find.widgetWithText(TextButton, 'Sign in'), findsNothing);
    });
  });

  group('sending PC time', () {
    // **Since Nestwatch deferred its own check (#669), a push that does not
    // land holds the child at the allowance.** A push used to happen only at
    // the end of a sync, and an unreachable PC was silent on the premise that
    // "the next sync will try again" — which stopped being soon once syncs
    // waited for an hour of staleness. The parent opens the app at work, the
    // push cannot reach a home-LAN PC; they get home, the store is fresh, and
    // nothing is sent until somebody presses Sync. Apple adds a second way
    // in: the first local-network connection can be refused while the
    // permission alert is still on screen (TN3179).
    //
    // Re-sending is safe by construction: `pushIfEarned` checks today's
    // progress before touching the network, and Nestwatch latches one grant
    // per day.
    late List<DateTime> sent;
    Future<PushReport?> Function(AppDatabase, DateTime) answering(
            List<PushResult> results) =>
        (_, now) async {
          sent.add(now);
          final result = results.length > 1 ? results.removeAt(0) : results.first;
          return PushReport(result,
              grantedMinutes: result == PushResult.granted ? 25 : null);
        };
    setUp(() => sent = []);

    testWidgets('is sent when the app opens, with nothing to sync',
        (tester) async {
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
        sendEarnedTime: answering([PushResult.granted]),
      );

      expect(sent, hasLength(1),
          reason: 'fresh store, so no sync — and still a push');
      expect(screenText(tester), contains('Earned 25 minutes of PC time'));
    });

    testWidgets('is tried again on coming back, after the PC was not reached',
        (tester) async {
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
        sendEarnedTime:
            answering([PushResult.unreached, PushResult.granted]),
      );
      expect(sent, hasLength(1));
      expect(screenText(tester), isNot(contains('Earned 25 minutes')),
          reason: 'unreached says nothing');
      expectDrawn(tester, 'STREAK');

      resume(tester);
      await tester.pumpAndSettle();

      expect(sent, hasLength(2));
      expect(screenText(tester), contains('Earned 25 minutes of PC time'));
    });

    testWidgets('once it has landed, coming back sends nothing',
        (tester) async {
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
        sendEarnedTime: answering([PushResult.granted]),
      );
      resume(tester);
      await tester.pumpAndSettle();
      resume(tester);
      await tester.pumpAndSettle();

      expect(sent, hasLength(1));
    });

    testWidgets('a refusal that needs a person is not repeated on every switch',
        (tester) async {
      // On a Mac, resume is every Cmd-Tab. "Link again" is a message with a
      // button that stays up until used — re-asking on each switch would be
      // a nag, and nothing has changed that could make it land.
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
        sendEarnedTime: answering([PushResult.needsPairing]),
      );
      resume(tester);
      await tester.pumpAndSettle();

      expect(sent, hasLength(1));
      expect(screenText(tester), contains('link this device to Nestwatch again'));
    });

    testWidgets('a sync that finishes mid-push still sends what it fetched',
        (tester) async {
      // **Queued, never dropped.** The push already in flight was built from
      // the store before the sync; skipping the sync's own push would lose
      // exactly the practice it just fetched. The launch push hangs here
      // until the sync has asked for its own.
      final hanging = Completer<PushReport?>();
      var calls = 0;
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
        httpClient: MockClient((_) async => http.Response('{}', 401)),
        sendEarnedTime: (_, _) {
          calls++;
          return calls == 1
              ? hanging.future
              : Future.value(const PushReport(PushResult.granted,
                  grantedMinutes: 25));
        },
      );
      expect(calls, 1, reason: 'the launch push, still waiting on the PC');

      await tester.tap(find.byTooltip('Sync now'));
      // Stepped rather than settled: the sync holds its lock — and its
      // one-second progress ticker — until its own push has run, and that
      // push is queued behind the one hanging here. In production the wait
      // is bounded by the client's five-second timeout.
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(calls, 1, reason: 'queued behind the one in flight');

      hanging.complete(const PushReport(PushResult.unreached));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(screenText(tester), contains('Earned 25 minutes of PC time'));
    });

    testWidgets('a push that throws is still owed, and is tried on coming back',
        (tester) async {
      // A keychain that will not hand over the Nestwatch cookie, or a store
      // read that fails: nothing reached the PC, so it is owed exactly as an
      // unreachable PC is — and says as little.
      var calls = 0;
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
        sendEarnedTime: (_, _) async {
          if (calls++ == 0) throw PlatformException(code: 'refused');
          return const PushReport(PushResult.granted, grantedMinutes: 25);
        },
      );
      expect(calls, 1);

      resume(tester);
      await tester.pumpAndSettle();

      expect(calls, 2);
      expect(screenText(tester), contains('Earned 25 minutes of PC time'));
    });

    testWidgets('a push that throws at launch is not called a broken store',
        (tester) async {
      // The launch push runs from `_openDatabase`; its failure landed in that
      // method's catch and became "the local copy cannot be read", whose
      // only button deletes the store. An empty store is where it shows: a
      // store with data draws the dashboard over the error.
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
        openStore: () async => (
          AppDatabase(NativeDatabase.memory()),
          File('composition-root-test.sqlite'),
        ),
        sendEarnedTime: (_, _) async => throw PlatformException(code: 'x'),
      );

      expect(find.text('Delete the local copy and start again'), findsNothing);
      expect(find.text('Nothing to show yet'), findsOneWidget,
          reason: 'the first-run screen, which is what an empty store is');
    });

    testWidgets('a push that throws after a sync is not called a failed sync',
        (tester) async {
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
        httpClient: MockClient((_) async => http.Response('{}', 401)),
        sendEarnedTime: (_, _) async => throw PlatformException(code: 'x'),
      );

      await tester.tap(find.byTooltip('Sync now'));
      await tester.pumpAndSettle();

      expect(screenText(tester), isNot(contains('did not finish')),
          reason: 'the sync finished; it was the PC that was not told');
    });

    testWidgets('does not need a StudyGo sign-in to send what is stored',
        (tester) async {
      // The practice is already on disk; the PC is another machine. An
      // expired StudyGo session is no reason to hold back time already
      // earned.
      await launch(
        tester,
        sessionStore: InMemorySessionStore(),
        at: expiry.subtract(const Duration(days: 2)),
        sendEarnedTime: answering([PushResult.granted]),
      );

      expect(sent, hasLength(1));
    });
  });

  group('a sign-in about to run out', () {
    testWidgets('is said in advance, with the way to renew it',
        (tester) async {
      final now = expiry.subtract(const Duration(days: 20));
      final cleared = <bool>[];
      await launch(
        tester,
        sessionStore: storeHolding(
            realShapedToken(now.add(const Duration(days: 2)))),
        at: now,
        clearCookies: () async => cleared.add(true),
      );
      expect(screenText(tester),
          contains('The StudyGo sign-in runs out in 2 days'));

      // Renewing replaces a live session, so it starts from an empty browser
      // — otherwise the page would hand back the same token, and the date
      // above would never move.
      await tester.tap(find.widgetWithText(TextButton, 'Sign in'));
      await tester.pumpAndSettle();
      tester.takeException();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(cleared, [true]);
    });

    testWidgets('and goes once a new one is in', (tester) async {
      final now = expiry.subtract(const Duration(days: 20));
      await launch(
        tester,
        sessionStore: storeHolding(
            realShapedToken(now.add(const Duration(days: 1)))),
        at: now,
      );
      expect(screenText(tester), contains('runs out tomorrow'));

      await signIn(tester, realShapedToken(now.add(const Duration(days: 10))));

      expectDrawn(tester, 'STREAK');
      expect(screenText(tester), isNot(contains('runs out')));
    });

    testWidgets('says nothing while there is time', (tester) async {
      final now = expiry.subtract(const Duration(days: 20));
      await launch(
        tester,
        sessionStore: storeHolding(
            realShapedToken(now.add(const Duration(days: 5)))),
        at: now,
      );

      expectDrawn(tester, 'STREAK');
      expect(screenText(tester), isNot(contains('runs out')));
    });
  });

  group('signing in over a session the app holds', () {
    // **The browser keeps the sign-in being replaced.** Its cookie jar
    // outlives the app's session, so the page could hand back a refused
    // token — which the capture rules now decline, but which may still leave
    // StudyGo's page looking signed in — or a still-live one they cannot tell
    // from new, whose expiry would never move. Replacing starts from empty.

    testWidgets('starts from an empty browser, before the page opens',
        (tester) async {
      final cleared = <bool>[];
      await launch(
        tester,
        sessionStore: storeHolding(realShapedToken(expiry)),
        at: expiry.add(const Duration(days: 4)),
        clearCookies: () async =>
            cleared.add(find.byType(LoginPage).evaluate().isEmpty),
      );

      await tester.tap(find.widgetWithText(TextButton, 'Sign in'));
      await tester.pumpAndSettle();
      tester.takeException();

      expect(find.byType(LoginPage), findsOneWidget);
      expect(cleared, [true], reason: 'once, and before the page existed');
      // And as a parent's page, not Diagnostics': no cookie names in English
      // on every load, and no "take whatever is there" behind the button.
      expect(tester.widget<LoginPage>(find.byType(LoginPage)).diagnostics,
          isFalse);
    });

    testWidgets('a first sign-in keeps what the browser already holds',
        (tester) async {
      // Nothing is being replaced, and whatever the browser holds may be a
      // live StudyGo session — which saves typing a password.
      var cleared = 0;
      await launch(
        tester,
        sessionStore: InMemorySessionStore(),
        at: expiry.subtract(const Duration(days: 2)),
        clearCookies: () async => cleared++,
      );

      await tester.tap(find.widgetWithText(TextButton, 'Sign in'));
      await tester.pumpAndSettle();
      tester.takeException();

      expect(find.byType(LoginPage), findsOneWidget);
      expect(cleared, 0);
    });
  });

  group('a store with data and no session at all', () {
    // **The other door that was missing.** A backup restored on a new device
    // arrives with data and no session — and so does "Clear session". The
    // sync button needs a session, so it vanished, and nothing said why: a
    // screen of old numbers with no way to refresh them and no Sign in.

    testWidgets('says so, and offers the sign-in', (tester) async {
      await launch(
        tester,
        sessionStore: InMemorySessionStore(),
        at: expiry.subtract(const Duration(days: 2)),
      );
      expect(screenText(tester), contains('Not signed in to StudyGo'));

      await signIn(
          tester, realShapedToken(expiry.add(const Duration(days: 30))));

      // `STREAK`, not "No finished exercise today": the fixture's attempt is on
      // 1 September and the clock is 22:08Z that day, which is the 2nd in
      // Amsterdam and still the 1st on CI's UTC runner. The anchor has to be
      // true in both.
      expectDrawn(tester, 'STREAK');
      expect(screenText(tester), isNot(contains('Not signed in to StudyGo')));
    });

    testWidgets('but not while the keychain is still being read',
        (tester) async {
      // `_session` is null for a moment on every launch — the keychain read
      // is asynchronous — so "no session" alone would flash this strip at
      // every household that is signed in perfectly well. A read that never
      // finishes holds that moment open.
      await launch(
        tester,
        sessionStore: _PendingSessionStore(),
        at: expiry.subtract(const Duration(days: 2)),
      );

      // `STREAK`, not "No finished exercise today": the fixture's attempt is on
      // 1 September and the clock is 22:08Z that day, which is the 2nd in
      // Amsterdam and still the 1st on CI's UTC runner. The anchor has to be
      // true in both.
      expectDrawn(tester, 'STREAK');
      expect(screenText(tester), isNot(contains('Not signed in to StudyGo')));
    });
  });

  group('a sign-in the keychain refuses to keep', () {
    /// A store that accepts nothing and holds nothing, which is what a Mac
    /// with a broken keychain entitlement behaves like.
    ///
    /// [FileSystemException] rather than a bespoke type: the point of the
    /// code under test is that it reports the exception's *type* and never
    /// its message, so the type has to be a real one to be worth naming.
    late List<SessionCookies> refused;

    /// An empty store, so the screen offering *Sign in* is the one rendered.
    /// A save failure is at its most consequential on a first install, which
    /// is exactly this state.
    Future<(AppDatabase, File)> emptyStore() async => (
          AppDatabase(NativeDatabase.memory()),
          File('composition-root-test.sqlite'),
        );

    SessionStore refusingStore() {
      refused = [];
      return _RefusingSessionStore(refused);
    }

    /// The first-run screen's button, which is a [FilledButton] rather than
    /// the strip's [TextButton].
    Future<void> signInAndCapture(WidgetTester tester) =>
        signIn(tester, realShapedToken(expiry), button: FilledButton);

    testWidgets('says so, rather than looking like it worked', (tester) async {
      // **Everything worked, and then nothing was kept.** The save failure
      // was written to `_dump` alone — the debug shell's field — so a parent
      // signed in, saw the app come to life, closed it, and was asked to sign
      // in again on the next launch. And the one after. With nothing anywhere
      // saying the keychain had refused the write, the only available reading
      // is that the app loses sessions for no reason.
      await launch(
        tester,
        sessionStore: refusingStore(),
        at: expiry.subtract(const Duration(days: 2)),
        openStore: emptyStore,
      );

      await signInAndCapture(tester);

      expect(refused, hasLength(1), reason: 'the save was attempted');
      expect(screenText(tester), contains('could not be stored'));
      // The type, and nothing else. `SecureSessionStore.load` decodes stored
      // JSON, so a message could quote the token itself.
      expect(screenText(tester), contains('FileSystemException'));
    });

    testWidgets('and does not say so when the keychain accepts it',
        (tester) async {
      // The control. A message that is permanently up says nothing when it
      // is up — and this one would be, since it renders over every state.
      await launch(
        tester,
        sessionStore: InMemorySessionStore(),
        at: expiry.subtract(const Duration(days: 2)),
        openStore: emptyStore,
      );

      await signInAndCapture(tester);

      expect(screenText(tester), isNot(contains('could not be stored')));
    });
  });


  group('clearing the session', () {
    /// Records whether anything asked it to forget the session.
    late List<String> calls;

    SessionStore recordingStore(String token) {
      calls = [];
      return _RecordingSessionStore(calls, SessionCookies({
        StudyGoClient.authCookieName: token,
      }));
    }

    Future<void> openShellAndPressClear(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.tune_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Diagnostics'));
      await tester.pumpAndSettle();
      // The shell's controls scroll; on an 800x600 test viewport this button
      // sits below the fold.
      final clear = find.widgetWithText(ElevatedButton, 'Clear session');
      await tester.ensureVisible(clear);
      await tester.pumpAndSettle();
      await tester.tap(clear);
      await tester.pumpAndSettle();
    }

    testWidgets('asks first', (tester) async {
      // **This screen is one a parent is sent to.** Two error screens
      // recommend it by name, so somebody arrives following the app's own
      // advice and meets a row of English buttons that act on the press.
      // This one signs them out of StudyGo and empties the cookie jar, so
      // the next sync cannot run until they have found the password again.
      await launch(
        tester,
        sessionStore: recordingStore(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
      );

      await openShellAndPressClear(tester);

      expect(find.text('Clear the session?'), findsOneWidget);
      expect(calls, isEmpty, reason: 'nothing happens until they say so');
    });

    testWidgets('and does nothing when the answer is no', (tester) async {
      await launch(
        tester,
        sessionStore: recordingStore(realShapedToken(expiry)),
        at: expiry.subtract(const Duration(days: 2)),
      );

      await openShellAndPressClear(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Keep it'));
      await tester.pumpAndSettle();

      expect(calls, isEmpty);
      expect(find.text('Clear the session?'), findsNothing);
    });
  });

  test('the wall clock is read in exactly one place', () {
    // **The seam is only a seam while nothing goes around it.** `_now()`
    // says in its own doc comment that it is "the one reading of the wall
    // clock in this file", and nothing enforced that: `syncElapsed` was
    // computed as `DateTime.now().difference(startedAt)` against a
    // `startedAt` the injected clock had set, so under a fixed test clock
    // the elapsed counter was the distance between the fake instant and
    // today. Days, rendered as a sync in progress.
    //
    // A source guard rather than a widget test, and deliberately. The defect
    // is invisible in production — `widget.clock` is null there, so both
    // readings are the same call — which makes it exactly the kind of fault
    // no behavioural test will ever report. What is worth asserting is the
    // invariant the comment already claims, over the whole file rather than
    // over the one line that broke it.
    final code = File('lib/main.dart')
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .toList();

    final readings = <String>[
      for (final line in code)
        if (line.contains('DateTime.now')) line.trim(),
    ];

    expect(readings, hasLength(1),
        reason: 'every other instant in this file comes from `_now()`, so '
            'that a test can decide what "now" is:\n${readings.join('\n')}');
    expect(readings.single, contains('_now()'),
        reason: 'the one reading is the seam itself');

    // **And the shell, which is where half of this file went on 2026-09-09.**
    // `DebugShell` describes the token's expiry against "now", and it takes
    // that instant from the root through `widget.clock` rather than reading
    // the platform. Extracting a screen is exactly the moment a seam gets
    // quietly reintroduced on the other side of the new boundary.
    final shell = File('lib/dev/debug_shell.dart')
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .where((line) => line.contains('DateTime.now'))
        .toList();

    expect(shell, isEmpty,
        reason: 'the shell takes its instant from the root, so a test can '
            'decide what "now" is there too:\n${shell.join('\n')}');
  });

  testWidgets('a store from a newer version is not offered for deletion',
      (tester) async {
    // It is intact, and the newer version opens it. Delete is the way out of
    // every other store that will not open.
    await launch(tester,
        sessionStore: InMemorySessionStore(),
        at: DateTime.utc(2026, 9, 1, 12),
        openStore: () async => throw const StoreFromNewerVersion());

    expect(screenText(tester), contains('a newer version of this app'));
    expect(screenText(tester), isNot(contains('it is that copy which cannot')),
        reason: 'beside "Nothing is wrong with it"');
    expect(find.text('Delete the local copy and start again'), findsNothing);
  });

  group('a key store that cannot answer', () {
    // The key store refusing is not the store being unreadable. The file it
    // guards is intact, and a store that was busy or locked answers the next
    // time it is asked — so the screen leads with asking again, and starting
    // again has to forget the key that failed or it goes round in a circle.
    final at = DateTime.utc(2026, 9, 1, 12);

    /// Fails once the way the key store does, then opens.
    Future<(AppDatabase, File)> Function() refusingOnce() {
      var asked = 0;
      return () async {
        if (asked++ == 0) {
          throw KeystoreUnavailable(PlatformException(code: 'refused'));
        }
        return seededStore(at);
      };
    }

    /// Answers `path_provider` for the delete, which needs the file when the
    /// store never opened.
    void answerSupportDirectory(WidgetTester tester) {
      final dir = Directory.systemTemp.createTempSync('key_store_refused');
      addTearDown(() => dir.deleteSync(recursive: true));
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => dir.path);
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(
              const MethodChannel('plugins.flutter.io/path_provider'), null));
    }

    Future<void> startAgain(WidgetTester tester) async {
      await tester.tap(find.text('Delete the local copy and start again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete and start again'));
      await tester.pumpAndSettle();
    }

    testWidgets('is said so, and trying again opens the store', (tester) async {
      await launch(tester,
          sessionStore: InMemorySessionStore(),
          at: at,
          openStore: refusingOnce());

      expect(find.textContaining('could not be read (PlatformException)'),
          findsOneWidget,
          reason: 'the type of what refused, never the message');

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expectDrawn(tester, 'STREAK');
    });

    testWidgets('a second Try again while the first is out opens nothing more',
        (tester) async {
      // Two opens at once would be two connections to one file — the lock
      // contention `_database`'s own note warns about.
      var asked = 0;
      final answer = Completer<(AppDatabase, File)>();
      await launch(tester,
          sessionStore: InMemorySessionStore(),
          at: at,
          openStore: () {
            if (asked++ == 0) {
              throw KeystoreUnavailable(PlatformException(code: 'refused'));
            }
            return answer.future;
          });

      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(asked, 2, reason: 'the second press found an open in progress');

      answer.complete(await seededStore(at));
      await tester.pumpAndSettle();
      expectDrawn(tester, 'STREAK');
    });

    testWidgets('starting again forgets the key that could not be read',
        (tester) async {
      answerSupportDirectory(tester);
      var forgot = false;
      await launch(tester,
          sessionStore: InMemorySessionStore(),
          at: at,
          openStore: refusingOnce(),
          forgetDatabaseKey: () async => forgot = true);

      await startAgain(tester);

      expect(forgot, isTrue,
          reason: 'kept, the same key fails the next open the same way');
      expectDrawn(tester, 'STREAK');
    });

    testWidgets('once the key has answered, a later failure keeps it',
        (tester) async {
      // The key store refused, Try again worked — and then the practice in
      // the store turned out unreadable. That is the store's fault, and the
      // remedy must not still be the one for the key store's.
      answerSupportDirectory(tester);
      var forgot = false;
      var asked = 0;
      await launch(tester,
          sessionStore: InMemorySessionStore(),
          at: at,
          openStore: () async {
            if (asked++ == 0) {
              throw KeystoreUnavailable(PlatformException(code: 'refused'));
            }
            final database = AppDatabase(NativeDatabase.memory());
            await database.into(database.parsedEvents).insert(
                  ParsedEventsCompanion.insert(
                    snapshotId: await seedSnapshot(database),
                    parserVersion: ParserVersion.current,
                    type: 'exerciseAttempt',
                    occurredAt: Value(DateTime.utc(2026, 9, 1)),
                    payload: '{"observedAt":1',
                  ),
                );
            return (database, File('composition-root-test.sqlite'));
          },
          forgetDatabaseKey: () async => forgot = true);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsNothing,
          reason: 'the key answered; asking again is no longer the remedy');

      await startAgain(tester);
      expect(forgot, isFalse);
    });

    testWidgets('a store unreadable under its key keeps the key',
        (tester) async {
      // The other failure, and the one the key is fine for: deleting it there
      // would sign the household out to fix nothing.
      answerSupportDirectory(tester);
      var forgot = false;
      var asked = 0;
      await launch(tester,
          sessionStore: InMemorySessionStore(),
          at: at,
          openStore: () async {
            if (asked++ == 0) throw StateError('not a database');
            return seededStore(at);
          },
          forgetDatabaseKey: () async => forgot = true);

      expect(find.text('Try again'), findsNothing);
      await startAgain(tester);

      expect(forgot, isFalse);
    });
  });
}

/// A keychain read that has not come back — the moment at launch before the
/// session is known either way.
class _PendingSessionStore implements SessionStore {
  @override
  Future<SessionCookies?> load() => Completer<SessionCookies?>().future;

  @override
  Future<void> save(SessionCookies cookies) async {}

  @override
  Future<void> clear() async {}
}

/// Signs in through the real `_login` and captures [token], without the
/// WebView doing anything — pressing the Sign in [button] wherever the
/// screen offers it.
///
/// `LoginPage` builds an `InAppWebView`, which asserts in a test because no
/// platform implementation is registered — so its subtree throws and the
/// exception is drained below. That is not the thing under test: what is
/// under test is the callback the composition root handed the page, which is
/// reached by calling it on the real widget the real `_login` pushed.
/// Registering a fake webview platform would be a lot of machinery to make a
/// screenshot nobody asserts on.
Future<void> signIn(
  WidgetTester tester,
  String token, {
  Type button = TextButton,
}) async {
  await tester.tap(find.widgetWithText(button, 'Sign in'));
  await tester.pumpAndSettle();
  tester
      .widget<LoginPage>(find.byType(LoginPage))
      .onSessionCaptured(SessionCookies({StudyGoClient.authCookieName: token}));
  await tester.pumpAndSettle();
  tester.takeException();
  // A parent's sign-in closes its own page; the page stays open only for
  // Diagnostics, which browses on with the session it captured.
  expect(find.byType(LoginPage), findsNothing,
      reason: 'the page closes once the sign-in is in');
}

/// The app brought back to the front, as a Cmd-Tab or a phone unlock does.
void resume(WidgetTester tester) {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
}

/// Accepts a save and loses it, by throwing. Records what it was handed, so a
/// test can tell "refused" apart from "never asked".
class _RefusingSessionStore implements SessionStore {
  _RefusingSessionStore(this.attempted);

  final List<SessionCookies> attempted;

  @override
  Future<void> save(SessionCookies cookies) async {
    attempted.add(cookies);
    throw const FileSystemException('keychain refused the write');
  }

  @override
  Future<SessionCookies?> load() async => null;

  @override
  Future<void> clear() async {}
}

/// A database whose close never finishes.
class _StuckDatabase extends AppDatabase {
  _StuckDatabase() : super.memory();

  @override
  Future<void> close() => Completer<void>().future;
}

/// A store that remembers what was asked of it, so a test can tell "refused"
/// and "never asked" apart from "done".
class _RecordingSessionStore implements SessionStore {
  _RecordingSessionStore(this.calls, this.held);

  final List<String> calls;
  SessionCookies? held;

  @override
  Future<void> save(SessionCookies cookies) async {
    calls.add('save');
    held = cookies;
  }

  @override
  Future<SessionCookies?> load() async => held;

  @override
  Future<void> clear() async {
    calls.add('clear');
    held = null;
  }
}
