import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/session/session_liveness.dart';

import '../support/tokens.dart';

/// Every input combination, because the expression is three lines long and
/// each of its three parts fails differently.
///
/// This file exists because the expression it covers was inline in the
/// composition root and a `||` → `&&` mutation left the whole suite green.
/// The cases below are chosen so that each one dies to a different mutation
/// rather than all of them dying to the same one — a set of tests that all
/// fail together proves only that the function is reachable.
void main() {
  group('sessionIsUnusable', () {
    test('a cold launch with a live token is not a dead session', () {
      // Kills `?? true`: with no report and nothing wrong, the answer is no.
      expect(
        sessionIsUnusable(sawExpiredResponse: null, storedTokenExpired: false),
        isFalse,
      );
    });

    test('a cold launch with an expired token is a dead session', () {
      // **The case the whole function exists for, and the one that kills
      // `&&`.** No sync has run, so the observed signal is absent; the token's
      // own `exp` is the only thing that can speak, and it must be enough.
      expect(
        sessionIsUnusable(sawExpiredResponse: null, storedTokenExpired: true),
        isTrue,
      );
    });

    test('a clean sync with a live token is not a dead session', () {
      expect(
        sessionIsUnusable(sawExpiredResponse: false, storedTokenExpired: false),
        isFalse,
      );
    });

    test('a token that expired since the last clean sync is believed', () {
      // The store outlives the process. A report saying the session was fine
      // does not stop the clock, so a later expiry still counts.
      expect(
        sessionIsUnusable(sawExpiredResponse: false, storedTokenExpired: true),
        isTrue,
      );
    });

    test('a 401 is believed even when the token still looks live', () {
      // Kills dropping the first operand. The server is the authority on
      // whether it will accept a token; a local `exp` in the future is not a
      // promise the session survives — it can be revoked upstream.
      expect(
        sessionIsUnusable(sawExpiredResponse: true, storedTokenExpired: false),
        isTrue,
      );
    });

    test('both signals agreeing says the same thing as either alone', () {
      expect(
        sessionIsUnusable(sawExpiredResponse: true, storedTokenExpired: true),
        isTrue,
      );
    });
  });

  group('isKnownDeadToken', () {
    // The WebView's cookie jar outlives the token in it, so the login page
    // can find the dead one the moment it opens and "capture" it — a sign-in
    // that signs nobody in, reported as success. Each case below dies to a
    // different mutation.
    final now = DateTime.utc(2026, 9, 26, 12);
    final live = realShapedToken(now.add(const Duration(days: 10)));
    final expired = realShapedToken(now.subtract(const Duration(days: 1)));

    test('the token StudyGo refused is dead, however live its exp looks', () {
      // Kills dropping the refusal half: `exp` alone would accept it.
      expect(isKnownDeadToken(live, refusedToken: live, now: now), isTrue);
    });

    test('a token whose own exp has passed is dead, refused or not', () {
      // Kills dropping the expiry half: nothing was refused here.
      expect(isKnownDeadToken(expired, refusedToken: null, now: now), isTrue);
    });

    test('a new live token is not dead while an old one was refused', () {
      // The whole point of signing in again. Kills `==` → `!=` and any
      // version that treats "something was refused" as "everything is".
      final renewed = realShapedToken(now.add(const Duration(days: 11)));
      expect(isKnownDeadToken(renewed, refusedToken: live, now: now), isFalse);
    });

    test('a token that cannot be read is not called dead', () {
      // Unknown is not expired — the rule `TokenInfo` already keeps. An
      // opaque token nobody refused is somebody's sign-in until StudyGo says
      // otherwise.
      expect(isKnownDeadToken('opaque', refusedToken: null, now: now), isFalse);
    });

    test('no token is not a dead token', () {
      expect(isKnownDeadToken(null, refusedToken: null, now: now), isFalse);
    });
  });

  group('daysUntilSignInRunsOut', () {
    // **Designed on 2026-08-25 and never shown.** `edcb8f0` gave the app a
    // way to "warn days ahead rather than meeting expiry as a failed sync",
    // three days out, and no screen ever used it; it was deleted as dead
    // code two weeks later. Since Nestwatch deferred its own check, meeting
    // expiry as a failed sync is an evening the child is held short.
    //
    // Local times throughout, so each case means the same in every zone the
    // suite runs in.
    final noon = DateTime(2026, 9, 29, 12);

    test('counts calendar days, not periods of 24 hours', () {
      expect(
          daysUntilSignInRunsOut(
              realShapedToken(DateTime(2026, 10, 1, 9)), noon),
          2);
    });

    test('later today is today', () {
      expect(
          daysUntilSignInRunsOut(
              realShapedToken(DateTime(2026, 9, 29, 21)), noon),
          0);
    });

    test('four hours away past midnight is tomorrow, not today', () {
      expect(
          daysUntilSignInRunsOut(realShapedToken(DateTime(2026, 9, 30, 2)),
              DateTime(2026, 9, 29, 22)),
          1);
    });

    test('says nothing while there is more than three days left', () {
      expect(
          daysUntilSignInRunsOut(
              realShapedToken(DateTime(2026, 10, 2, 13)), noon),
          isNull);
    });

    test('three days to the minute is still inside the window', () {
      expect(
          daysUntilSignInRunsOut(
              realShapedToken(DateTime(2026, 10, 2, 12)), noon),
          3);
    });

    test('a sign-in that has already run out is not "soon"', () {
      // The expired strip says that, with its own words.
      expect(
          daysUntilSignInRunsOut(
              realShapedToken(DateTime(2026, 9, 29, 11)), noon),
          isNull);
    });

    test('a token with no readable expiry says nothing', () {
      expect(daysUntilSignInRunsOut('opaque', noon), isNull);
      expect(daysUntilSignInRunsOut(null, noon), isNull);
    });

    test('the clocks going forward in March do not lose a day', () {
      // 29 March 2026 is 23 hours long in Amsterdam, so local midnight on the
      // 28th to local midnight on the 30th is 47 hours — which `inDays`
      // floors to one. October's change is harmless in this direction: its
      // day is 25 hours long. Only a zone with daylight saving can fail this,
      // which is why the suite also runs here, in CEST.
      expect(
          daysUntilSignInRunsOut(realShapedToken(DateTime(2026, 3, 30, 11)),
              DateTime(2026, 3, 28, 12)),
          2);
    });
  });
}
