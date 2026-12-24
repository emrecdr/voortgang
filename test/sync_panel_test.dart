import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/dev/sync_panel.dart';
import 'package:voortgang/store/store_job.dart';
import 'package:voortgang/session/session_cookies.dart';
import 'package:voortgang/store/database.dart';
import 'package:voortgang/sync/sync_report.dart';

import 'support/screen_text.dart';

/// The debug shell's sync panel, driven end to end without a live session.
///
/// Task 7 forbids running a sync against StudyGo, and rightly — but "we
/// cannot test it" would be the wrong conclusion. Everything the panel needs
/// is injected: a fake `http.Client`, an in-memory database, and a session
/// object that is just a map. What is left untested here is only what genuinely
/// requires the platform (the keystore, the web view, `path_provider`), and
/// none of that is what this task added.
///
/// The most important test in this file is the one asserting that no token
/// value reaches the screen. It is written against the *rendered tree* rather
/// than against the report object, because the property the constraint asks
/// for is about what a person can see.
/// Distinguishes "not supplied" from an explicit `null`.
/// "Not supplied", distinct from an explicit null — `withSession: null` is
/// passed deliberately below to mean signed out.
///
/// A named type rather than `const Object()`, which was the original and is a
/// trap: Dart canonicalises const instances by type and field values, and
/// `Object` has none, so every `const Object()` in a program is the same
/// instance. Two sentinels written that way in different files are
/// indistinguishable, and nothing would say so.
class _Unset {
  const _Unset();
}

const _unset = _Unset();

void main() {
  const token = 'a-secret-session-token-value-that-must-never-be-shown';
  final session = SessionCookies({StudyGoClient.authCookieName: token});

  late AppDatabase database;

  setUp(() => database = AppDatabase.memory());
  tearDown(() => database.close());

  /// A stand-in for StudyGo: answers the paths it was given, 404s the rest.
  /// Identical in spirit to `test/sync/sync_service_test.dart`'s fake, kept
  /// separate because this file cares about what is rendered rather than
  /// about which requests were issued.
  MockClient serving(Map<String, http.Response> routes) =>
      MockClient((request) async {
        final url = request.url;
        final path = url.hasQuery ? '${url.path}?${url.query}' : url.path;
        return routes[path] ?? http.Response('{"error":"unregistered"}', 404);
      });

  Map<String, http.Response> oneTopicOneExercise({String extra = ''}) => {
        Endpoints.userData: http.Response('{"streak":{"count":13}$extra}', 200),
        Endpoints.itemsOverview: http.Response('{"to_practice":[]}', 200),
        Endpoints.scheduledLessons:
            http.Response('{"scheduled_lessons":[]}', 200),
        Endpoints.recentItems: http.Response(
          jsonEncode({
            'recent_items': [
              {
                'link': {'type': 'topic', 'id': 1620},
                'last_touched': {'timestamp': 1756000000},
              },
            ],
            'total_count': 1,
          }),
          200,
        ),
        Endpoints.topic(1620): http.Response(
          jsonEncode({
            'topic': {
              'id': 1620,
              'exercises': [
                {'id': 409016402},
              ],
            },
          }),
          200,
        ),
        Endpoints.exerciseResults(409016402):
            http.Response('{"exercise":{"grade":8.2}}', 200),
        Endpoints.exerciseQuestions(409016402):
            http.Response('{"questions":[]}', 200),
      };

  Future<void> pumpPanel(
    WidgetTester tester, {
    required http.Client client,
    // `null` means signed out and is passed deliberately below, so it
    // cannot double as "not supplied". The sentinel keeps the two apart —
    // the same trick `events_test.dart` uses for nullable round-tripping,
    // needed here since `session` stopped being a `const` and a default
    // parameter value must be one.
    Object? withSession = _unset,
    AppDatabase? withDatabase,
    bool useDatabase = true,
    void Function(SyncReport report, SessionCookies session)? onReport,
    ValueNotifier<StoreJob?>? busy,
  }) {
    return tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SyncPanel(
            session: withSession is _Unset
                ? session
                : withSession as SessionCookies?,
            database: useDatabase ? (withDatabase ?? database) : null,
            httpClient: client,
            onReport: onReport,
            busy: busy,
            // Zero, not the real 250 ms. The pacing is asserted on directly
            // in test/sync/pacing_test.dart; here it would only make every
            // test in this file sleep.
            requestInterval: Duration.zero,
          ),
        ),
      ),
    ));
  }

  ElevatedButton syncButton(WidgetTester tester) =>
      tester.widget<ElevatedButton>(find.byType(ElevatedButton));

  OutlinedButton statsButton(WidgetTester tester) =>
      tester.widget<OutlinedButton>(find.byType(OutlinedButton));

  group('when sync cannot run', () {
    testWidgets('no session disables the button and says why', (tester) async {
      await pumpPanel(tester, client: serving({}), withSession: null);

      expect(syncButton(tester).onPressed, isNull,
          reason: 'a pressable button with nothing behind it is a bug report '
              'waiting to be filed');
      expect(screenText(tester), contains('Sign in first'));
    });

    testWidgets('the store stats button still works with no session',
        (tester) async {
      // Asking what survived is most useful precisely when the session is
      // gone, so this button must not share the sync button's precondition.
      await pumpPanel(tester, client: serving({}), withSession: null);

      expect(statsButton(tester).onPressed, isNotNull);
      await tester.tap(find.text('Store stats'));
      await tester.pumpAndSettle();

      expect(screenText(tester), contains('0 snapshots'));
    });

    testWidgets('a store another job holds is not taken', (tester) async {
      // The panel checked only for a parse. A backup running, or a sync the
      // dashboard started before the shell opened, left the button live, and
      // a press took the lock out from under the job holding it.
      for (final job in [StoreJob.backup, StoreJob.sync, StoreJob.restore]) {
        final busy = ValueNotifier<StoreJob?>(job);
        addTearDown(busy.dispose);
        await pumpPanel(tester, client: serving({}), busy: busy);

        expect(syncButton(tester).onPressed, isNull, reason: '$job');
        expect(screenText(tester), contains('A ${job.name} is running'));
        expect(busy.value, job, reason: 'still held by the job that took it');
      }
    });

    testWidgets('an unopened store disables the button and says why',
        (tester) async {
      await pumpPanel(tester, client: serving({}), useDatabase: false);

      expect(syncButton(tester).onPressed, isNull);
      expect(statsButton(tester).onPressed, isNull);
      expect(screenText(tester), contains('not open'));
    });
  });

  group('a completed sync', () {
    testWidgets('is on record as the last one', (tester) async {
      // Run from here it wrote nothing, so a warning from the sync before came
      // back at the next launch, over a store this one had completed.
      final preferences = PreferencesStore(database);
      await preferences.setLastSync(LastSync.incomplete);
      await pumpPanel(tester, client: serving(oneTopicOneExercise()));

      await tester.tap(find.text('Sync now'));
      await tester.pumpAndSettle();

      expect(await preferences.lastSync(), LastSync.complete);
    });

    testWidgets('renders the counters the report carries', (tester) async {
      await pumpPanel(tester, client: serving(oneTopicOneExercise()));

      await tester.tap(find.text('Sync now'));
      await tester.pumpAndSettle();

      final text = screenText(tester);
      // 3 fixed + recent_items + 1 topic + 2 exercise endpoints.
      expect(text, contains('requested 7'));
      expect(text, contains('fetched 7'));
      expect(text, contains('failed 0'));
      expect(text, contains('incomplete: no'));
      expect(text, contains('session expired: no'));
      expect(text, contains('Sync finished in'));
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('a second run reports the cheap steady state', (tester) async {
      await pumpPanel(tester, client: serving(oneTopicOneExercise()));

      await tester.tap(find.text('Sync now'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sync now'));
      await tester.pumpAndSettle();

      // The whole point of the phase, visible on screen: nothing changed
      // upstream, so the run costs the four fixed calls and nothing else.
      expect(screenText(tester), contains('requested 4'));
      expect(screenText(tester), contains('topics: 0 fetched, 1 skipped'));
    });

    testWidgets('failures are listed one per line', (tester) async {
      final routes = oneTopicOneExercise()
        ..[Endpoints.itemsOverview] = http.Response('nope', 500);
      await pumpPanel(tester, client: serving(routes));

      await tester.tap(find.text('Sync now'));
      await tester.pumpAndSettle();

      final text = screenText(tester);
      expect(text, contains('Failures (1)'));
      expect(text, contains(Endpoints.itemsOverview));
      expect(text, contains('HTTP 500'));
    });
  });

  testWidgets('a 401 tells the user to sign in again', (tester) async {
    final routes = oneTopicOneExercise()
      ..[Endpoints.userData] = http.Response('<html>Unauthorized</html>', 401);
    await pumpPanel(tester, client: serving(routes));

    await tester.tap(find.text('Sync now'));
    await tester.pumpAndSettle();

    final text = screenText(tester);
    expect(text, contains('sign in again'));
    expect(text, contains('session expired: YES'));
  });

  testWidgets('the completed run is handed upward, not just rendered',
      (tester) async {
    // The dashboard replaces the shell this panel lives in, so the only way
    // it can say "the last sync did not get everything" is if the run is
    // reported out. Rendering the counters here is not enough: for most of
    // this app's life the screen a parent is looking at is the other one.
    final reports = <SyncReport>[];
    final routes = oneTopicOneExercise()
      ..[Endpoints.userData] = http.Response('<html>Unauthorized</html>', 401);
    final presented = <SessionCookies>[];
    await pumpPanel(
      tester,
      client: serving(routes),
      onReport: (report, used) {
        reports.add(report);
        presented.add(used);
      },
    );

    await tester.tap(find.text('Sync now'));
    await tester.pumpAndSettle();

    expect(reports, hasLength(1));
    expect(reports.single.sessionExpired, isTrue);
    expect(presented.single, same(session),
        reason: 'a 401 is about the session this run presented, which is '
            'not always the one held by the time it lands');
    expect(reports.single.incomplete, isTrue);
  });

  testWidgets('a clean run is reported upward too', (tester) async {
    final reports = <SyncReport>[];
    await pumpPanel(
      tester,
      client: serving(oneTopicOneExercise()),
      onReport: (report, _) => reports.add(report),
    );

    await tester.tap(find.text('Sync now'));
    await tester.pumpAndSettle();

    // Otherwise a banner raised by a failed run would never be cleared by
    // the run that fixed it.
    expect(reports, hasLength(1));
    expect(reports.single.sessionExpired, isFalse);
  });

  testWidgets('says which kinds of recent item it did not follow',
      (tester) async {
    // A count of skipped entries could not say whether StudyGo's chapter
    // tests are among them, which is the question a parent's Sync from here
    // is now meant to answer. Kinds only: a value that does not look like
    // StudyGo's enum — here a title — is counted, never repeated.
    final routes = oneTopicOneExercise();
    routes[Endpoints.recentItems] = http.Response(
      jsonEncode({
        'recent_items': [
          {
            'link': {'type': 'topic', 'id': 1620},
            'last_touched': {'timestamp': 1756000000},
          },
          for (final type in ['list', 'chapter_test', 'list', 'Planten en dieren'])
            {
              'link': {'type': type, 'id': 305},
              'last_touched': {'timestamp': 1756000000},
            },
        ],
        'total_count': 5,
      }),
      200,
    );
    await pumpPanel(tester, client: serving(routes));

    await tester.tap(find.text('Sync now'));
    await tester.pumpAndSettle();

    final text = screenText(tester);
    expect(text, contains('4 non-topic (list 2, chapter_test 1, other 1)'));
    expect(text, isNot(contains('Planten')));
  });

  testWidgets('no token value can reach the screen', (tester) async {
    // The token is planted in both places it could plausibly leak from: the
    // session the client authenticates with, and a response body the store
    // now holds. Neither is rendered by this panel.
    await pumpPanel(
      tester,
      client: serving(oneTopicOneExercise(extra: ',"echo":"$token"')),
    );

    await tester.tap(find.text('Sync now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Store stats'));
    await tester.pumpAndSettle();

    final text = screenText(tester);
    expect(text, isNot(contains(token)));
    expect(text, isNot(contains(StudyGoClient.authHeaderName)));
    // Not a vacuous pass: the panel did render a completed run.
    expect(text, contains('requested 7'));
  });

  testWidgets('sync cannot be started twice', (tester) async {
    // A gate the fake server waits on, so the run is observably in flight
    // rather than merely fast.
    final gate = Completer<void>();
    final routes = oneTopicOneExercise();
    await pumpPanel(
      tester,
      client: MockClient((request) async {
        await gate.future;
        final url = request.url;
        final path = url.hasQuery ? '${url.path}?${url.query}' : url.path;
        return routes[path] ?? http.Response('{}', 404);
      }),
    );

    await tester.tap(find.text('Sync now'));
    await tester.pump();

    expect(syncButton(tester).onPressed, isNull,
        reason: 'two concurrent runs would read the same bookmarks and issue '
            'every request twice');
    expect(find.text('Syncing…'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();

    expect(syncButton(tester).onPressed, isNotNull);
    expect(find.text('Sync now'), findsOneWidget);
  });

  testWidgets('store stats count what sync stored', (tester) async {
    await pumpPanel(tester, client: serving(oneTopicOneExercise()));

    await tester.tap(find.text('Sync now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Store stats'));
    await tester.pumpAndSettle();

    final text = screenText(tester);
    expect(text, contains('7 snapshots'));
    expect(text, contains('7 observations'));
    expect(text, contains('7 distinct endpoints'));
    expect(text, contains('1 topics bookmarked'));
    // An in-memory database has no file, and saying so beats showing 0 B.
    expect(text, contains('in memory'));
  });
}
