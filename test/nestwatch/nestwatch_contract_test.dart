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

  // ---------------------------------------------------------------------
  // GET /session bodies.
  //
  // At main() scope rather than inside the `/session` group, because the
  // provider tests below need them too and a second copy of a captured body is
  // the thing this file exists to prevent.
  //
  // **Named `session…` on purpose.** The first draft called the switched-off
  // one `switchedOffBody`, which is already taken four lines above by the
  // `/api/extra-time` *error* for the same condition. Two captures, two
  // endpoints, one name — and the compiler would have taken whichever was in
  // scope.
  // ---------------------------------------------------------------------

  /// An integration-scoped session on a PC where StudyGo is installed and on.
  ///
  /// **Read off nestwatch's own source at 3cfc72e, not transcribed from a
  /// message.** `src/auth.rs` builds `json!({authenticated, version, scope})`
  /// and then assigns `answer["provider"]`, guarded by
  /// `if let Some(Scope::Integration { source })` — which is why a dashboard
  /// session has no such key at all.
  ///
  /// Keys are alphabetical because `serde_json::Map` is a BTreeMap and that
  /// crate is declared without `preserve_order`; their own
  /// `tests/golden/session-signed-in.json` shows the same. The first version
  /// of these constants put `provider` after `scope`, which is the order it is
  /// written in the Rust and not the order it leaves the socket in.
  const integrationBody = '{"authenticated":true,'
      '"provider":{"enabled":true,"minutes":30},'
      '"scope":{"kind":"integration","source":"studygo"},'
      '"version":"<version>"}';

  /// The same session, with the integration switched off on the PC.
  ///
  /// **The state this app could not see until nestwatch 909c053.** The link is
  /// perfect, the scope is right, and every grant under it is refused — so the
  /// pairing screen said "checked: this link may only add PC time" over a
  /// session that would never add any, and the only way to discover it was for
  /// a child to clear the bar and receive nothing.
  const sessionSwitchedOffBody = '{"authenticated":true,'
      '"provider":{"enabled":false,"minutes":30},'
      '"scope":{"kind":"integration","source":"studygo"},'
      '"version":"<version>"}';

  /// Asked, and that PC has no StudyGo integration at all.
  ///
  /// `null` rather than an absent key, and the difference is load-bearing:
  /// absent means a nestwatch too old to answer, null means it answered and
  /// there is nothing there.
  const sessionNoProviderBody = '{"authenticated":true,'
      '"provider":null,'
      '"scope":{"kind":"integration","source":"studygo"},'
      '"version":"<version>"}';
  // **This is the dashboard answer, and this app is not dashboard-scoped.**
  // Kept because it is a real capture and because parsing it must keep
  // working — but it is no longer what Voortgang receives. Since nestwatch
  // 909c053 an integration-scoped `GET /api/usage/today` answers exactly
  // `{"extra_mins":0}`, one key, always present. The narrowing was theirs and
  // this app asked for it: fourteen unused fields, including up to forty
  // window titles a day, were reaching a session that reads one number.
  //
  // Seventeen fields, not the fourteen an earlier version of this comment
  // claimed. `active_routine`, `refused` and `refused_total` were added and
  // nothing here noticed, which is what a capture with no revalidation looks
  // like from the inside.
  const dashboardUsageBody =
      '{"active_routine":null,"budget_mins":60,"cert_days_left":825,'
      '"cert_expiring":false,"day":"2026-09-02","enabled":true,'
      '"enforcer_age_secs":25,"extra_mins":60,"focus_missing":false,'
      '"focused":[],"groups":[],"pages":[],"per_app":[],"refused":false,'
      '"refused_total":0,"remaining_mins":60,"used_mins":0}';

  /// What an integration-scoped session actually gets, as of 909c053.
  const usageBody = '{"extra_mins":60}';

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
      expect(outcome.kind, GrantOutcomeKind.notUnderstood);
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

  group('GET /api/usage/today — one field, and now only one field', () {
    // **Named "one field out of fourteen" until nestwatch 3cfc72e**, and the
    // fourteen was wrong before that: `active_routine`, `refused` and
    // `refused_total` had been added and the capture here never noticed, which
    // is what a fixture with no revalidation looks like from the inside. It
    // was seventeen.
    //
    // The count is now a historical note rather than a live fact. An
    // integration-scoped session receives exactly `{"extra_mins":n}` —
    // `INTEGRATION_USAGE_FIELDS` in their `src/auth.rs`, absent fields omitted
    // rather than sent as null. The dashboard still gets all seventeen, and
    // this app is not dashboard-scoped.
    test('extra_mins is read and the rest is ignored', () {
      expect(UsageToday.fromResponse(200, usageBody)!.extraMinutes, 60);
    });

    test('a non-200 answers nothing rather than zero', () {
      // Zero is a measurement; "the server did not say" is not. The read-back
      // in `PracticePush` treats a shortfall as evidence, so a failed read
      // reported as 0 would call every good grant a lie.
      expect(UsageToday.fromResponse(401, usageBody), isNull);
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
        expect(UsageToday.fromResponse(200, body), isNull);
      });
    }
  });

  group('GET /session — what this pairing is allowed to do', () {
    // **Different provenance from the bodies above, and it matters.** These
    // are not sockets-and-cURL captures; they are nestwatch's own golden
    // files, which `tests/golden.rs` regenerates by driving the real router
    // in-process and writing the real handler's output. That is a stronger
    // source than a capture, and their file argues why: a fixture captured
    // from a running server records what the server *did*, so renaming a field
    // on both sides leaves it parsing happily while the seam goes unchecked.
    //
    // Two normalisations are theirs, not mine: the `version` value is replaced
    // with a placeholder (it changes every release and pinning it would fail
    // on every bump for nothing), and the files are pretty-printed. Keys,
    // values and nesting are exact; whitespace is not the contract.
    const signedOutBody =
        '{"authenticated":false,"scope":null,"version":"<version>"}';
    const dashboardBody = '{"authenticated":true,'
        '"scope":{"kind":"dashboard"},"version":"<version>"}';

    // **This one is not from the golden corpus, because there isn't one.**
    // `tests/golden.rs`'s `session()` exercises signed-out and a password
    // login — which yields the dashboard scope — and never pairs as an
    // integration. So the only shape *this* app parses is absent from the
    // mechanism built to carry shapes across repositories, and is instead
    // asserted in `tests/pairing_scope.rs:280` and built by a hand-written
    // `json!` in `auth::me`. Transcribed from that assertion, and reported to
    // them: the producer half of O86 exists and this shape is outside it.
    // Declared at the top of main(), so every group can reach it.


    test('this app\'s own integration link is recognised as ours', () {
      final scope = NestwatchClient.pairingScopeFrom(200, integrationBody,
          expecting: 'studygo');
      expect(scope.kind, PairingScopeKind.ours);
      expect(scope.source, 'studygo');
    });

    test('the dashboard link is refused, and it is the one that looks fine',
        () {
      // The whole reason this endpoint is called. A dashboard link pairs,
      // authenticates, pushes grants and works — while carrying every
      // capability the parent has on that PC.
      final scope = NestwatchClient.pairingScopeFrom(200, dashboardBody,
          expecting: 'studygo');
      expect(scope.kind, PairingScopeKind.foreign);
    });

    test("another integration's link is refused too, not just the dashboard's",
        () {
      // Nestwatch's warning, kept executable: checking `kind` alone is a fix
      // that looks complete. A link minted for a different app is *also*
      // `kind: integration`, and would push happily under that other name with
      // no error anywhere — the grant would land, attributed to someone else.
      final scope = NestwatchClient.pairingScopeFrom(
        200,
        '{"authenticated":true,'
            '"scope":{"kind":"integration","source":"otherapp"},'
            '"version":"<version>"}',
        expecting: 'studygo',
      );
      expect(scope.kind, PairingScopeKind.foreign);
      expect(scope.source, 'otherapp',
          reason: 'the other name is worth carrying: "this link belongs to X" '
              'is a different sentence from "this is the dashboard link"');
    });

    test('a session the server no longer knows says so', () {
      final scope = NestwatchClient.pairingScopeFrom(200, signedOutBody,
          expecting: 'studygo');
      expect(scope.kind, PairingScopeKind.needsPairing);
    });

    test('a missing scope key and a null one mean different things', () {
      // Nestwatch made these distinct deliberately (`src/auth.rs`, the `scope`
      // note): absent is a *build* from before scopes, which cannot answer the
      // question; null is a *session* from before them, which must be remade.
      //
      // Collapsing them costs one way or the other — nag every household on an
      // older nestwatch, or silently skip the one session that genuinely needs
      // redoing. This app is currently the second case, so it is not
      // hypothetical: any pairing made before their scoped release is a
      // present-and-null.
      expect(
        NestwatchClient.pairingScopeFrom(
                200, '{"authenticated":true,"version":"0.6.0"}',
                expecting: 'studygo')
            .kind,
        PairingScopeKind.unknown,
        reason: 'no scope key: an older build, which has no answer to give',
      );
      expect(
        NestwatchClient.pairingScopeFrom(
                200, '{"authenticated":true,"scope":null,"version":"0.7.0"}',
                expecting: 'studygo')
            .kind,
        PairingScopeKind.needsPairing,
        reason: 'a null scope: a session that predates scopes — re-pair',
      );
    });

    test('a PC that is merely switched off is not a fault', () {
      // The evening state of most households, and of any phone off the LAN.
      // If "could not check" is dressed as a warning it appears nearly every
      // time the screen is opened, and a warning that is always there is the
      // one nobody reads — including on the two occasions it means something.
      const unreachable = PairingScope(PairingScopeKind.unknown);
      expect(unreachable.needsAttention, isFalse);
      expect(unreachable.mayBeStored, isTrue);

      // And the two that will not fix themselves still say so.
      expect(
        const PairingScope(PairingScopeKind.needsPairing).needsAttention,
        isTrue,
        reason: 'the PC has stopped accepting this link — only re-pairing helps',
      );
      expect(
        const PairingScope(PairingScopeKind.foreign).needsAttention,
        isTrue,
        reason: 'the wrong link is stored and carries more than it should',
      );
      // Verified is quiet: there is nothing to do about good news.
      expect(
        const PairingScope(PairingScopeKind.ours, source: 'studygo')
            .needsAttention,
        isFalse,
      );
    });

    test('nothing understandable is never mistaken for a verdict', () {
      // `unknown` is the case that must never harden into a refusal: a
      // household whose link is fine cannot be left unable to pair because a
      // check could not run.
      for (final (status, body) in <(int, String)>[
        (500, ''),
        (200, 'not json'),
        (200, '[]'),
        (200, '{"authenticated":true,"scope":"integration"}'),
        (404, '{"authenticated":true,"scope":{"kind":"integration"}}'),
      ]) {
        expect(
          NestwatchClient.pairingScopeFrom(status, body, expecting: 'studygo')
              .kind,
          PairingScopeKind.unknown,
          reason: 'status $status, body "$body"',
        );
      }
    });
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
    // **`/session` is here and does *not* belong in their allowlist**, which
    // is the one thing a reader of this list must not get backwards. It sits
    // on nestwatch's outer router; `route_layer(require_auth)` is mounted on
    // the `/api` router only, so `integration_may_reach` never runs for it.
    //
    // This repository asserted the opposite — that an integration would get
    // `403` verifying its own scope — from reading the allowlist without
    // reading where the middleware is mounted. Nestwatch settled it with a
    // test that calls `/session` with an integration cookie and passes.
    // Recorded because the mistake is re-derivable: a correct reading of a
    // route list still says nothing about which routes it governs.
    const requested = {
      '/p/',
      '/session',
      '/api/extra-time',
      '/api/usage/today',
    };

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
    const dependedOn = {
      // POST /api/extra-time
      'ok', 'reason', 'minutes',
      // GET /api/usage/today — and, since nestwatch 1a4d9c8, the caller's own
      // gate beside it: `extra_mins` cannot see a gated grant.
      'extra_mins', 'gate', 'lifted', 'earned_mins',
      // GET /session, including the two nested inside `scope`
      'authenticated', 'scope', 'kind', 'source',
      // GET /session again: the provider block nestwatch added at 909c053 so
      // this app can tell "linked and working" from "linked, switched off".
      // `minutes` is already above — it is the same word on the way out of
      // `/api/extra-time` and on the way in here, which is worth noticing
      // rather than deduplicating away: they are different numbers. The one
      // sent is always 0 and ignored; the one read is the PC's reward rule.
      'provider', 'enabled',
    };

    // **Any receiver, not just one named `decoded`.** This read
    // `decoded['...']` while every lookup in the client happened to be on a
    // variable of that name — so it enumerated the fields *and* silently
    // depended on a local's spelling. The `/session` parse reads two fields off
    // a nested `scope` map, and under the old pattern both joined the contract
    // invisibly: the guard would have stayed green while the set it claims to
    // pin grew by two.
    //
    // A guard that only holds while nobody names a variable differently is the
    // shape of bug this file exists to catch, one level up. Widened rather than
    // extended with a second pattern, because two regexes would leave the same
    // question open about the third.
    final read = RegExp(r"\b[a-z][A-Za-z0-9]*\['([a-z_]+)'\]")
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

  group('the provider block', () {
    // Added by nestwatch at 909c053, because this app asked for it: a session
    // can be correctly scoped and still grant nothing.
    PairingScope scopeOf(String body) => NestwatchClient.pairingScopeFrom(
        200, body, expecting: 'studygo');

    test('an enabled integration is ours, and quiet', () {
      final scope = scopeOf(integrationBody);

      expect(scope.kind, PairingScopeKind.ours);
      expect(scope.provider, isA<ProviderInstalled>());
      expect((scope.provider as ProviderInstalled).enabled, isTrue);
      expect((scope.provider as ProviderInstalled).minutes, 30);
      expect(scope.needsAttention, isFalse);
      expect(scope.mayBeStored, isTrue);
    });

    test('a switched-off integration is still ours, and is not quiet', () {
      // Both halves matter. Refusing the link would be the mis-routing
      // nestwatch chose 400 over 403 to avoid — the link is fine. Staying
      // silent is what let a child earn nothing and nobody find out.
      final scope = scopeOf(sessionSwitchedOffBody);

      expect(scope.kind, PairingScopeKind.ours,
          reason: 'a switched-off integration is not a bad link');
      expect(scope.mayBeStored, isTrue);
      expect(scope.needsAttention, isTrue,
          reason: 'every grant under it will be refused');
      expect(scope.provider.canGrant, isFalse);
    });

    test('no integration installed is an answer, not an absence', () {
      final scope = scopeOf(sessionNoProviderBody);

      expect(scope.provider, isA<ProviderAbsent>());
      expect(scope.provider.canGrant, isFalse);
      expect(scope.needsAttention, isTrue);
    });

    test('an older nestwatch omits the key, and nothing changes for it', () {
      // The compatibility case, and the reason absent and null are separate.
      // Every household on a build without this field must see exactly what it
      // saw before — which means `canGrant` has to answer true when it does
      // not know, not false.
      const olderBuild = '{"authenticated":true,'
          '"scope":{"kind":"integration","source":"studygo"},'
          '"version":"0.6.0"}';

      final scope = scopeOf(olderBuild);

      expect(scope.provider, isA<ProviderUnstated>());
      expect(scope.provider.canGrant, isTrue);
      expect(scope.needsAttention, isFalse);
    });

    test('a provider that is not an object is unstated, not disabled', () {
      // A shape nobody planned for must not be read as "switched off" — that
      // would tell a parent to go and fix something that may be fine.
      final scope = scopeOf('{"authenticated":true,'
          '"scope":{"kind":"integration","source":"studygo"},'
          '"provider":"yes"}');

      expect(scope.provider, isA<ProviderUnstated>());
      expect(scope.needsAttention, isFalse);
    });

    test('a missing enabled flag is not read as enabled', () {
      // The other direction, and the asymmetry is deliberate. Telling a parent
      // the rule is live when nothing lands costs a child work that did not
      // count; telling them to check a switch that is already on costs ten
      // seconds.
      final scope = scopeOf('{"authenticated":true,'
          '"scope":{"kind":"integration","source":"studygo"},'
          '"provider":{"minutes":30}}');

      expect((scope.provider as ProviderInstalled).enabled, isFalse);
      expect(scope.needsAttention, isTrue);
    });
  });

  group('a gate opened by work no rung pays — captured from nestwatch a39649b, '
      '2026-10-03', () {
    // Nestwatch `ad21b41`, local and not yet pushed when captured: work that
    // meets a gate's bar and none of its rungs opens the gate. Captured in a
    // scratch clone with a raw-bytes reader, a provider with one rung (30
    // questions / 40 minutes) above a gate (15 / 10, allowance 35), pushed
    // 20/15 — and, as the control, 5/3.
    // Both pushes were answered with these bytes, exactly.
    const notYetAnswer = '{"ok":false,"reason":"below_threshold"}';
    const openedBody =
        '{"extra_mins":0,"gate":{"earned_mins":0,"lifted":true}}';
    const controlBody =
        '{"extra_mins":0,"gate":{"earned_mins":0,"lifted":false}}';

    test('the push answer is the ordinary "not yet"', () {
      // **Why `PracticePush` reads the gate back after one.** The opening
      // push and the control were answered alike; the gate is where the
      // difference lands.
      expect(GrantOutcome.fromResponse(200, notYetAnswer).kind,
          GrantOutcomeKind.belowThreshold);
    });

    test('the read-back can: an open gate with nothing earned', () {
      final opened = UsageToday.fromResponse(200, openedBody)!;
      expect(opened.gate!.lifted, isTrue);
      expect(opened.gate!.earnedMinutes, 0);
      expect(opened.extraMinutes, 0);

      expect(UsageToday.fromResponse(200, controlBody)!.gate!.lifted, isFalse);
    });
  });

  group('what an integration-scoped usage response now carries', () {
    test('one field is enough, and is what arrives', () {
      expect(UsageToday.fromResponse(200, usageBody)!.extraMinutes, 60);
    });

    test('the dashboard payload still parses, though this app never sees it', () {
      // Kept as a real capture: nestwatch-mobile is dashboard-scoped and still
      // receives all seventeen, and a parser that broke on the wider shape
      // would be a surprise waiting for any future widening.
      expect(UsageToday.fromResponse(200, dashboardUsageBody)!.extraMinutes, 60);
    });
  });

  group('the counts contract — captured from nestwatch 7c89041, 2026-09-29', () {
    // **Why this group exists.** Voortgang's push was `{"minutes": 0,
    // "source": "studygo"}` — no counts — and a Nestwatch gate lifts only when
    // a push carries counts that meet its bar. Nothing here or there could
    // see it: every nestwatch test pushed `progress`, the shape it designed,
    // and nothing pinned what this client actually wrote. So the request is
    // pinned too, now, beside the answers to it.
    //
    // Captured by replaying nestwatch's own gated flow (`pairing_scope.rs`)
    // in a scratch clone at 7c89041 with a raw-bytes reader: a provider with
    // one rung (10 questions / 20 minutes → 16) and a gate (15 / 30, allowance
    // 35), pushed 3/5, then 12/5, then 15/30, reading usage back after each.
    const grantBody = '{"curfew_note":null,"minutes":16,"ok":true}';
    const belowThresholdBody = '{"ok":false,"reason":"below_threshold"}';
    const dailyCapBody = '{"ok":false,"reason":"daily_cap_reached"}';
    const gatedFreshBody =
        '{"extra_mins":0,"gate":{"earned_mins":0,"lifted":false}}';
    const gatedRungBody =
        '{"extra_mins":0,"gate":{"earned_mins":16,"lifted":false}}';
    const gatedLiftedBody =
        '{"extra_mins":0,"gate":{"earned_mins":16,"lifted":true}}';
    const ungatedBody = '{"extra_mins":30}';

    test('the push carries the work, in the shape nestwatch accepted', () {
      // Exactly what was sent in the capture above, and answered 16.
      expect(
        NestwatchClient.grantBody(
          minutes: 0,
          source: 'studygo',
          progress: const ReportedProgress(questions: 12, minutes: 5),
        ),
        '{"minutes":0,"source":"studygo","progress":{"questions":12,"minutes":5}}',
      );
    });

    test('and a push with nothing to report is the original shape', () {
      // Yesterday's catch-up sends no counts on purpose: today's counts would
      // lift today's gate with last night's work.
      expect(NestwatchClient.grantBody(minutes: 0, source: 'studygo'),
          '{"minutes":0,"source":"studygo"}');
    });

    test('a grant beside a curfew note is still a grant, worth what it says',
        () {
      final outcome = GrantOutcome.fromResponse(200, grantBody);
      expect(outcome.kind, GrantOutcomeKind.granted);
      expect(outcome.minutes, 16);
    });

    test('below_threshold is its own answer — not yet, and not an error', () {
      final outcome = GrantOutcome.fromResponse(200, belowThresholdBody);
      expect(outcome.kind, GrantOutcomeKind.belowThreshold);
      expect(outcome.reached, isTrue);
      expect(outcome.granted, isFalse);
    });

    test('daily_cap_reached is its own answer too', () {
      // Under a gate this is what the push that met the bar got back — and
      // the gate lifted anyway (`gatedLiftedBody`). A refusal of minutes is
      // not the end of the day.
      expect(GrantOutcome.fromResponse(200, dailyCapBody).kind,
          GrantOutcomeKind.dailyCapReached);
    });

    test('a grant that also gives a reason is one this app cannot place', () {
      // Not a shape Nestwatch sends. Believing either half would be believing
      // whichever was checked first, so neither is announced. Found missing
      // on 2026-09-29 by mutation, when the three reason flags became one
      // field: dropping the "and not also a grant" half left every test green.
      for (final reason in [
        'already_granted_today',
        'below_threshold',
        'daily_cap_reached',
      ]) {
        final body = '{"ok":true,"minutes":16,"reason":"$reason"}';
        expect(GrantOutcome.fromResponse(200, body).kind,
            GrantOutcomeKind.notUnderstood,
            reason: reason);
      }
    });

    test("a gated provider's read-back says where its minutes landed", () {
      final fresh = UsageToday.fromResponse(200, gatedFreshBody)!;
      expect(fresh.gate, isNotNull);
      expect(fresh.gate!.lifted, isFalse);
      expect(fresh.gate!.earnedMinutes, 0);

      final rung = UsageToday.fromResponse(200, gatedRungBody)!;
      expect(rung.gate!.earnedMinutes, 16);
      expect(rung.extraMinutes, 0,
          reason: 'which is why extra_mins alone called this grant a failure');

      expect(UsageToday.fromResponse(200, gatedLiftedBody)!.gate!.lifted,
          isTrue);
    });

    test('no gate key is an ungated provider, not "nothing yet"', () {
      final usage = UsageToday.fromResponse(200, ungatedBody)!;
      expect(usage.gate, isNull);
      expect(usage.extraMinutes, 30);
    });

    test('a gate this app cannot read makes the read-back answer nothing', () {
      // Not a nestwatch shape. A read-back that cannot be read is not evidence
      // either way, and `PracticePush` lets the grant stand on it.
      expect(UsageToday.fromResponse(200, '{"extra_mins":0,"gate":"yes"}'),
          isNull);
      expect(
          UsageToday.fromResponse(
              200, '{"extra_mins":0,"gate":{"lifted":"no","earned_mins":1}}'),
          isNull);
    });
  });
}
