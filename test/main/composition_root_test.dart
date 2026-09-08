import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/main.dart';
import 'package:voortgang/session/session_cookies.dart';
import 'package:voortgang/session/session_store.dart';
import 'package:voortgang/store/database.dart';

import '../support/localised.dart';
import '../support/screen_text.dart';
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
/// | endpoint observer | `&&` → `\|\|` | **survives** |
///
/// The last one is left uncovered on purpose. `_endpoints.add(endpoint) &&
/// mounted` guards a `setState` in the debug shell's observer, and reaching it
/// means driving the login WebView — real machinery for a fault whose whole
/// effect is a redundant rebuild on a screen that exists to show raw
/// responses. Saying so here is worth more than a test that pretends
/// otherwise: an uncovered line somebody chose is different from one nobody
/// noticed.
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
  Future<(AppDatabase, File)> seededStore() async => (
        await databaseWithOneAttempt(DateTime.utc(2026, 9, 1)),
        File('composition-root-test.sqlite'),
      );

  Future<void> launch(
    WidgetTester tester, {
    required SessionStore sessionStore,
    required DateTime at,
    Future<(AppDatabase, File)> Function()? openStore,
  }) async {
    await tester.pumpWidget(localisedApp(
      home: HomePage(
        sessionStore: sessionStore,
        openStore: openStore ?? seededStore,
        clock: () => at,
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
        contains('The StudyGo session has expired'),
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

      expect(
        screenText(tester),
        isNot(contains('The StudyGo session has expired')),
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

      expect(
        screenText(tester),
        isNot(contains('The StudyGo session has expired')),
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

      expect(
        screenText(tester),
        isNot(contains('The last sync did not get everything')),
      );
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

}
