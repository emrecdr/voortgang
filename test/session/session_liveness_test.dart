import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/session/session_liveness.dart';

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
}
