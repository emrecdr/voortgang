import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/nestwatch/nestwatch_client.dart';

/// Every byte of Nestwatch's wire format this app depends on — and every route
/// it calls — in one file.
///
/// The routes joined the bytes when the set of endpoints stopped being a
/// convenience and became an authorization surface: nestwatch is narrowing
/// what a paired session may reach, and an allowlist is only correct if both
/// sides agree on what belongs in it.
///
/// **Why this exists.** Voortgang reads four fields across two Nestwatch
/// endpoints, and until this file those four were scattered through a client
/// as `decoded['...']` lookups — so "what does the phone actually depend on"
/// had no answer shorter than reading the class. Nestwatch's own review named
/// the gap (its finding O86): the `/api/extra-time` *response* is a cross-repo
/// contract with nothing pinning it, and it cannot live in that repo's
/// `tests/golden/` because that directory is addressed to one specific other
/// repo — `check_golden.sh` counts drift for every file the phone app does not
/// also carry, and the phone app never calls these routes.
///
/// **What this can and cannot do, stated plainly.** It pins *this* side. If
/// the parsing here drifts from the shapes below, this fails. If **Nestwatch**
/// changes the shapes, nothing here notices — a consumer test cannot observe
/// its producer. What it gives the eventual cross-repo mechanism is the thing
/// that was missing: an exact, executable statement of the dependency, and
/// real bytes to diff against.
///
/// **The bodies are captured, not invented.** Every string below was produced
/// by a live `nestwatch` at the commit named beside it and copied verbatim,
/// including field order and the fields this app ignores. A hand-written
/// fixture would only prove the client can parse what its author imagined —
/// which is the failure `seed_snapshot.dart` exists to avoid on the StudyGo
/// side, for the same reason.
void main() {
  // Captured from nestwatch at de7083a on 2026-09-02, against a real install.
  //
  // **Still exact at v0.6.0 (2ca1ca6), checked 2026-09-02.** That release is
  // docs, deps and a version bump: `git diff --name-only de7083a..main -- src
  // assets` is empty, so the code emitting these bytes did not change. Checking
  // the diff beats re-capturing — a fresh capture resamples one response, the
  // diff covers every one of them. Written down because a capture whose
  // revalidation is not recorded cannot be told from one nobody rechecked, which
  // is the mistake nestwatch's O85 made in the other direction: asserting a
  // behaviour from a method existing rather than from anything calling it.
  //
  // Re-capture with: POST /api/extra-time {"minutes":0,"source":"<provider>"}
  const grantedBody = '{"curfew_note":null,"minutes":25,"ok":true}';
  const alreadyBody = '{"ok":false,"reason":"already_granted_today"}';
  const notInstalledBody =
      '{"error":"no \'studygo\' integration is installed"}';
  const switchedOffBody =
      '{"error":"the \'studygo\' integration is turned off"}';
  const usageBody =
      '{"budget_mins":60,"cert_days_left":825,"cert_expiring":false,'
      '"day":"2026-09-02","enabled":true,"enforcer_age_secs":25,'
      '"extra_mins":60,"focus_missing":false,"focused":[],"groups":[],'
      '"pages":[],"per_app":[],"remaining_mins":60,"used_mins":0}';

  // Read once and shared, like the bodies above: two guards below read this
  // client's own source, and the file already keeps everything they have in
  // common at the top rather than restating it per test.
  final clientSource =
      File('lib/nestwatch/nestwatch_client.dart').readAsStringSync();

  group('POST /api/extra-time — what a provider push can get back', () {
    test('a grant carries the minutes the PC decided, not the ones sent', () {
      final outcome = GrantOutcome.fromResponse(200, grantedBody);
      expect(outcome.granted, isTrue);
      expect(outcome.refused, isFalse);
      // The push that produced this body sent `minutes: 0`. Twenty-five is the
      // provider's configured reward, read on the PC. This assertion is the
      // whole security property of the registry, expressed as one number.
      expect(outcome.minutes, 25);
    });

    test('the day latch is a 200, not an error', () {
      // Told apart by `reason`, because the status cannot distinguish it from
      // a grant — and treating it as a failure would make the app retry a
      // decision the server has already made correctly.
      final outcome = GrantOutcome.fromResponse(200, alreadyBody);
      expect(outcome.granted, isFalse);
      expect(outcome.alreadyGrantedToday, isTrue);
      expect(outcome.refused, isFalse);
      expect(outcome.minutes, isNull);
    });

    test('a 200 that is not a grant and not the latch is neither', () {
      // Not a shape Nestwatch sends today — its extra-time handler returns the
      // grant or the latch and nothing else, and refusals are 4xx. It is here
      // because the *decision* on the other side of this parser used to run on
      // `ok` alone, which made every unrecognised non-grant 200 indistinguish-
      // able from the latch and announced it to a parent as a day earned.
      //
      // This is also where the two repositories' pins meet. Nestwatch's
      // `earned_grant.rs` asserts the latched body's exact key set *and* that
      // `reason == already_granted_today`, but never asserts `ok`'s value
      // there. So `reason` is the field that is pinned on both sides, and it
      // is now the field this app decides on — the dependency and the
      // producer's guarantee are the same field, which is the only
      // arrangement where their test failing means anything to us.
      final outcome = GrantOutcome.fromResponse(200, '{"ok":false,"reason":"x"}');
      expect(outcome.granted, isFalse);
      expect(outcome.alreadyGrantedToday, isFalse);
      expect(outcome.reached, isTrue, reason: 'the server did answer');
    });

    test('both refusals look the same to this app, deliberately', () {
      // Nestwatch spells them differently and the remedy is identical: switch
      // the integration on over there. Nothing here reads the prose, so a
      // rewording or a translation cannot break the phone.
      for (final body in [notInstalledBody, switchedOffBody]) {
        final outcome = GrantOutcome.fromResponse(400, body);
        expect(outcome.refused, isTrue, reason: body);
        expect(outcome.granted, isFalse);
        expect(outcome.reached, isFalse);
      }
    });

    test('a rejected pairing is not a switched-off integration', () {
      // Nestwatch `8d5f5c3` made a session that predates its scoped pairings
      // fail closed, so `401` is the state every upgraded household lands in.
      // While this app read any 4xx as "the integration is off", that parent
      // was sent to a switch already in the right position, with a confident
      // sentence and no reason to doubt it.
      for (final status in [401, 403]) {
        final outcome = GrantOutcome.fromResponse(status, '{"error":"no"}');
        expect(outcome.kind, GrantOutcomeKind.pairingRejected, reason: '$status');
        expect(outcome.refused, isFalse, reason: 'the grant was not refused');
        expect(outcome.granted, isFalse);
      }
      // 400 still means exactly what it did.
      expect(
        GrantOutcome.fromResponse(400, notInstalledBody).kind,
        GrantOutcomeKind.refused,
      );
    });

    test('a 5xx is not a refusal — it is a server that failed', () {
      // The distinction the parent sees: a refusal names something they fix in
      // ten seconds, and this does not.
      final outcome = GrantOutcome.fromResponse(500, '{"error":"internal"}');
      expect(outcome.refused, isFalse);
      expect(outcome.reached, isFalse);
    });
  });

  group('GET /api/usage/today — one field out of fourteen', () {
    test('extra_mins is read and the rest is ignored', () {
      expect(NestwatchClient.extraMinutesFrom(200, usageBody), 60);
    });

    test('a non-200 answers nothing rather than zero', () {
      // Zero is a measurement; "the server did not say" is not. The read-back
      // in `PracticePush` treats a shortfall as evidence, so a failed read
      // reported as 0 would call every good grant a lie.
      expect(NestwatchClient.extraMinutesFrom(401, usageBody), isNull);
    });
  });

  group('an answer this app cannot read is survived, never thrown', () {
    // These are not shapes Nestwatch sends. They are what a proxy, a captive
    // portal, or a future version could send, and a screen-time convenience
    // must not become an exception on the dashboard a parent is reading.
    for (final (name, body) in [
      ('an HTML error page', '<html><body>502</body></html>'),
      ('a JSON array', '[1,2,3]'),
      ('empty', ''),
    ]) {
      test('$name is survived', () {
        final outcome = GrantOutcome.fromResponse(200, body);
        expect(outcome.granted, isFalse);
        expect(outcome.minutes, isNull);
        // Unreached rather than refused: nothing was understood, so there is
        // nothing to tell the parent to fix — this retries silently.
        expect(outcome.refused, isFalse);
        expect(outcome.reached, isFalse);
        expect(NestwatchClient.extraMinutesFrom(200, body), isNull);
      });
    }
  });

  test('the endpoints, enumerated — the other half of the cross-repo contract',
      () {
    // Nestwatch is narrowing what a *paired* session may reach, so a phone
    // holding the credential can no longer drive the parent dashboard (their
    // finding, 2026-09-02; spec section 10). That allowlist is a contract, and
    // an allowlist one entry too narrow fails in the worst possible way:
    // `/api/usage/today` is the grant read-back — the agreed mitigation for a
    // replay crossing midnight — so dropping it would disable a safety check
    // while leaving every test in both repositories green.
    //
    // Read out of the client's own source, for the same reason the field list
    // below is: a hand-kept list agrees on the day it is written and never
    // again, and this one has to survive being read by another repository.
    const requested = {'/p/', '/api/extra-time', '/api/usage/today'};

    final paths = RegExp(r"_url\('([^']*)'\)")
        .allMatches(clientSource)
        .map((m) => m.group(1)!)
        // The pairing token is interpolated into the path; the route is the
        // prefix, and it is pre-auth — it is what mints the session.
        .map((path) => path.startsWith('/p/') ? '/p/' : path)
        .toSet();

    expect(
      paths,
      requested,
      reason: 'This app now reaches a different set of Nestwatch routes. That '
          'set is what a paired session must be allowed to call, so it cannot '
          'change without telling that repository — a route added here and '
          'missing from their allowlist fails at runtime in a household, not '
          'in either test suite.',
    );
  });

  test('the dependency, enumerated — and checked against the client itself',
      () {
    // **Read from the source, not restated beside it.** A hand-kept list would
    // agree with the client on the day it was written and never again; this
    // fails the moment a fifth field is read anywhere in the client, which is
    // the only version of this test worth having. The same trick nestwatch's
    // own `every_authenticated_route_is_reachable_from_the_dashboard` uses on
    // `server.rs`, for the same reason.
    const dependedOn = {'ok', 'reason', 'minutes', 'extra_mins'};

    final read = RegExp(r"decoded\['([a-z_]+)'\]")
        .allMatches(clientSource)
        .map((m) => m.group(1)!)
        .toSet();

    expect(
      read,
      dependedOn,
      reason: 'The fields Voortgang reads off Nestwatch\'s wire format have '
          'changed. That set is a cross-repo contract (nestwatch O86) and the '
          'captured bodies at the top of this file are the record of it — add '
          'the field there, with a body captured from a real server, before '
          'adding it to the client.',
    );
  });
}
