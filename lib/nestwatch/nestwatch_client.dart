import 'dart:convert';
import 'dart:io';

import 'pinned_client.dart';

/// The one capability [PracticePush] needs from a Nestwatch: push a grant.
///
/// An interface rather than the concrete [NestwatchClient] so the push
/// orchestrator can be tested against a fake that records calls, without a
/// socket. [NestwatchClient] is the production implementation.
abstract interface class GrantSink {
  Future<GrantOutcome> grant({
    required int minutes,
    required String source,
    required String idempotencyKey,
  });

  /// Today's granted extra minutes, for confirming a grant actually landed.
  ///
  /// Part of this interface rather than only of the concrete client because a
  /// grant is not believed until it is read back — see [PracticePush].
  Future<int?> extraMinutesToday();
}

/// The two things the pairing screen needs from a Nestwatch: redeem a link,
/// and say what that link is worth.
///
/// An interface for the same reason [GrantSink] is one — [NestwatchClient] is
/// `final`, so a widget test cannot fake it, and the decision worth testing
/// here is a refusal that must happen *before* a credential is stored. Kept
/// apart from [GrantSink] rather than merged into it: the push has no business
/// redeeming links, and the pairing screen has none granting time.
abstract interface class PairingSink {
  /// Redeems a one-use pairing token, returning the session cookie or null.
  Future<String?> redeemPairing(String token);

  /// What the session just established is allowed to do.
  Future<PairingScope> sessionScope({required String expecting});
}

/// A small, pinned client for the one Nestwatch this household paired with.
///
/// It speaks exactly four requests: redeem a pairing token, ask what that
/// pairing is allowed to do, push a grant, read today's usage back. That
/// narrowness is deliberate — Voortgang has no business driving screenshots or
/// shutdowns, and a client that cannot express those cannot be repurposed to.
/// The full dashboard client already exists in `nestwatch-mobile`; this is not
/// a second copy of it, it is the sliver this app needs.
///
/// **The fourth request does not widen that.** `GET /session` reports what the
/// caller already holds; it cannot change anything, and asking it is how this
/// app finds out it was handed a credential *wider* than the sliver above.
///
/// Every call goes through [pinnedHttpClient], so the certificate is verified
/// against [fingerprint] during the handshake, before any cookie is sent.
final class NestwatchClient implements GrantSink, PairingSink {
  /// `host:port`.
  final String authority;

  /// The pinned certificate digest (32 raw bytes).
  final List<int> fingerprint;

  /// The session cookie header value to replay, or null before pairing.
  final String? sessionCookie;

  const NestwatchClient({
    required this.authority,
    required this.fingerprint,
    this.sessionCookie,
  });

  Uri _url(String path) => Uri.parse('https://$authority$path');

  /// Redeems a one-use pairing token and returns the session cookie the
  /// server set, or null if the token was refused.
  ///
  /// `GET /p/{token}` redirects (303) whether or not the token was valid —
  /// Nestwatch does that on purpose, so a guesser cannot tell a live pairing
  /// from a dead one. So "did it work" is not the status code.
  ///
  /// **It is whether a cookie came back, and that was checked rather than
  /// assumed** (2026-09-02, against a live server): a replayed token and an
  /// invented one both redirect and both return *no* cookie, because the
  /// session is only written on the success path. An earlier version of this
  /// comment told the caller to confirm with a real read; no caller did, and
  /// the confirmation turns out to be unnecessary rather than missing.
  @override
  Future<String?> redeemPairing(String token) async {
    final client = pinnedHttpClient(fingerprint);
    try {
      final request = await client.getUrl(_url('/p/$token'));
      request.followRedirects = false;
      final response = await request.close();
      await response.drain<void>();
      return _sessionCookieFrom(response);
    } finally {
      client.close(force: true);
    }
  }

  /// Pushes an earned grant of [minutes] with the given [source] and returns
  /// the server's decision.
  ///
  /// [idempotencyKey] lets a retry whose response was lost receive the
  /// original outcome instead of granting again; pass a fresh UUID per logical
  /// grant and reuse it across that grant's retries.
  @override
  Future<GrantOutcome> grant({
    required int minutes,
    required String source,
    required String idempotencyKey,
  }) async {
    final client = pinnedHttpClient(fingerprint);
    try {
      final request = await client.postUrl(_url('/api/extra-time'));
      _authorise(request);
      request.headers.contentType = ContentType.json;
      request.headers.set('Idempotency-Key', idempotencyKey);
      request.write(jsonEncode({'minutes': minutes, 'source': source}));
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      return GrantOutcome.fromResponse(response.statusCode, body);
    } finally {
      client.close(force: true);
    }
  }

  /// Today's extra-minutes figure, for reading a grant back after pushing it.
  ///
  /// The read-back-what-you-wrote confirmation: a grant that returned `ok`
  /// but did not move `extra_mins` is a lie worth catching, and this is how
  /// the caller catches it.
  @override
  Future<int?> extraMinutesToday() async {
    final client = pinnedHttpClient(fingerprint);
    try {
      final request = await client.getUrl(_url('/api/usage/today'));
      _authorise(request);
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      return extraMinutesFrom(response.statusCode, body);
    } finally {
      client.close(force: true);
    }
  }

  /// What the paired session is allowed to do, as the server reports it.
  ///
  /// **Why this app asks.** Nestwatch mints two kinds of pairing link and they
  /// are byte-identical in form — the scope lives in `pairing.json` on the PC,
  /// never in the link — so a parent who runs the shorter command and pastes
  /// the result here gets an app that works perfectly while holding the whole
  /// parent dashboard's authority. Naming the right command in the pairing
  /// screen is prevention; this is the only detection available.
  ///
  /// **It is not behind `require_auth`.** `/session` sits on nestwatch's outer
  /// router, so it needs no entry in the integration allowlist that governs
  /// `/api/*` — checked against `src/server.rs` and against their own test at
  /// `1129be0`, after this repository asserted the opposite from reading the
  /// allowlist alone. Reading a route list correctly says nothing about which
  /// routes the middleware is mounted on.
  ///
  /// [expecting] is the source name this app pushes under. Passed in rather
  /// than hardcoded so that "is this ours" is decided against the same
  /// constant the push uses, and so this file holds no second copy of the
  /// app's identity.
  @override
  Future<PairingScope> sessionScope({required String expecting}) async {
    final client = pinnedHttpClient(fingerprint);
    try {
      final request = await client.getUrl(_url('/session'));
      _authorise(request);
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      return pairingScopeFrom(response.statusCode, body, expecting: expecting);
    } finally {
      client.close(force: true);
    }
  }

  /// Reads one `GET /session` response.
  ///
  /// Pure, and the single place the two scope fields are combined. Nestwatch
  /// warned that checking `kind` alone is a fix that looks complete: a link
  /// minted for a *different* integration is also `kind: "integration"`, and
  /// would push happily under that other name with no error anywhere. So the
  /// name must match too, and a caller must not be able to check one without
  /// the other — the same reason [GrantOutcome.kind] exists.
  static PairingScope pairingScopeFrom(
    int status,
    String body, {
    required String expecting,
  }) {
    if (status != HttpStatus.ok) return const PairingScope(PairingScopeKind.unknown);
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      return const PairingScope(PairingScopeKind.unknown);
    }
    if (decoded is! Map<String, dynamic>) {
      return const PairingScope(PairingScopeKind.unknown);
    }
    // A session the server no longer knows. Says nothing about the link that
    // made it — only that pushing under it will now fail.
    if (decoded['authenticated'] != true) {
      return const PairingScope(PairingScopeKind.needsPairing);
    }
    // **Absent and null mean different things, and nestwatch made them
    // different on purpose** (`src/auth.rs`, the `scope` note): a missing key
    // is a build from before scopes existed, which cannot answer the question;
    // a present null is a *session* from before them, which must be remade.
    // Collapsing the two would either nag every household on an older
    // nestwatch, or quietly skip the one session that genuinely needs redoing.
    if (!decoded.containsKey('scope')) {
      return const PairingScope(PairingScopeKind.unknown);
    }
    final scope = decoded['scope'];
    if (scope == null) return const PairingScope(PairingScopeKind.needsPairing);
    if (scope is! Map<String, dynamic>) {
      return const PairingScope(PairingScopeKind.unknown);
    }
    final source = scope['source'];
    if (scope['kind'] == 'integration' && source == expecting) {
      return PairingScope(PairingScopeKind.ours, source: source as String);
    }
    // Everything else the server can name: the dashboard link, or an
    // integration link belonging to some other app. Both are real answers and
    // both are wrong for this app, which is why they share a case.
    return PairingScope(
      PairingScopeKind.foreign,
      source: source is String ? source : null,
    );
  }

  /// Reads `extra_mins` from one `GET /api/usage/today` response.
  ///
  /// The only field Voortgang reads from that endpoint, and the only reason it
  /// calls it at all. Pure, for the same reason [GrantOutcome.fromResponse] is.
  static int? extraMinutesFrom(int status, String body) {
    if (status != HttpStatus.ok) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    final value = decoded['extra_mins'];
    return value is int ? value : null;
  }

  void _authorise(HttpClientRequest request) {
    final cookie = sessionCookie;
    if (cookie != null) request.headers.set(HttpHeaders.cookieHeader, cookie);
  }

  /// Extracts a `name=value` cookie pair from a response's `set-cookie`,
  /// ready to replay as a `cookie` request header.
  static String? _sessionCookieFrom(HttpClientResponse response) {
    final cookies = response.cookies;
    if (cookies.isEmpty) return null;
    final cookie = cookies.first;
    return '${cookie.name}=${cookie.value}';
  }
}

/// What the server did with a pushed grant.
final class GrantOutcome {
  /// Whether minutes were added by this call.
  final bool granted;

  /// Whether the server declined because this source already granted today —
  /// a success from the parent's point of view, not an error.
  final bool alreadyGrantedToday;

  /// Minutes the server actually added, as *it* reported them, or null when
  /// nothing was granted or the response carried no figure.
  ///
  /// Nullable rather than zero-for-none, for the reason `metric_types.dart`
  /// gives about accuracy: zero is a measurement, and "the server did not say"
  /// is not one. A caller that wants to print a number must decide what to do
  /// when there isn't one.
  final int? minutes;

  final int status;

  const GrantOutcome._({
    required this.granted,
    this.alreadyGrantedToday = false,
    this.minutes,
    required this.status,
  });

  /// A grant that reached the server and was applied, worth [minutes].
  const GrantOutcome.granted_({this.minutes})
      : granted = true,
        alreadyGrantedToday = false,
        status = 200;

  /// A grant the server declined because this source already granted today.
  const GrantOutcome.alreadyToday()
      : granted = false,
        alreadyGrantedToday = true,
        minutes = null,
        status = 200;

  /// Reads one `POST /api/extra-time` response.
  ///
  /// Separate from the request so the wire format can be pinned against bodies
  /// captured from a real server — see `nestwatch_contract_test.dart`. Every
  /// field Voortgang depends on is read here and nowhere else, which is the
  /// only reason that list can be stated exactly.
  ///
  /// A body that is not the JSON object expected yields a refusal rather than
  /// throwing: an unparseable answer is one this app cannot act on, and a
  /// screen-time convenience must not become an exception on the dashboard.
  factory GrantOutcome.fromResponse(int status, String body) {
    if (status != HttpStatus.ok) {
      return GrantOutcome._(granted: false, status: status);
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      return GrantOutcome._(granted: false, status: 0);
    }
    if (decoded is! Map<String, dynamic>) {
      return GrantOutcome._(granted: false, status: 0);
    }
    final granted = decoded['minutes'];
    return GrantOutcome._(
      granted: decoded['ok'] == true,
      alreadyGrantedToday: decoded['reason'] == 'already_granted_today',
      // **The server's number, not ours.** Nestwatch reads the reward from the
      // provider's own configuration, so what this app proposed is not what
      // was granted — reporting a local guess would put a figure on screen
      // that nothing measured.
      minutes: granted is int ? granted : null,
      status: status,
    );
  }

  /// A grant Nestwatch answered and refused — the integration is not
  /// installed there, or is switched off.
  const GrantOutcome.refused()
      : granted = false,
        alreadyGrantedToday = false,
        minutes = null,
        status = 400;

  /// Whether the push reached a server that understood it, whatever it
  /// decided. False means the network or the pin failed and the caller should
  /// keep today's granted-on day unset so a later sync retries.
  bool get reached => status == HttpStatus.ok;

  /// Whether Nestwatch answered and *refused* — as opposed to never answering.
  ///
  /// The two 4xx answers a provider push can get both mean one thing to a
  /// parent: the integration is not switched on over there. Nestwatch spells
  /// them differently ("no 'studygo' integration is installed" and "the
  /// 'studygo' integration is turned off"), and this deliberately does not
  /// read either string — the remedy is the same, and matching on prose would
  /// break the moment that prose is reworded or translated.
  ///
  /// Kept apart from [reached] because collapsing them is what hid this: a
  /// refusal counted as unreachable, so a household that had paired the phone
  /// but never added the integration got silence forever instead of the one
  /// sentence that would have fixed it.
  /// Narrow deliberately. This was `400..499` while `400` was the only 4xx
  /// this endpoint could produce, and nestwatch `8d5f5c3` added another with
  /// an entirely different remedy — a scoped pairing means a session that
  /// predates it now fails closed with `401`. Under the old test every
  /// household that upgraded would have been told to switch on an integration
  /// that was already on, and never told to re-pair.
  bool get refused => status == HttpStatus.badRequest;

  /// The *pairing* was rejected rather than the grant: the session is unknown,
  /// expired, or carries no scope.
  ///
  /// `403` joins `401` because both mean "this credential cannot do this", and
  /// re-pairing is the answer to the one a household can actually hit. A
  /// correct client never sees `403` — it is what nestwatch returns when an
  /// integration reaches outside its allowlist, and the route enumeration in
  /// `nestwatch_contract_test.dart` is what keeps this app inside it.
  bool get pairingRejected =>
      status == HttpStatus.unauthorized || status == HttpStatus.forbidden;

  /// What happened, as one value the caller cannot combine wrongly.
  ///
  /// **Why this exists.** The booleans above look independent and are not, and
  /// deciding from them by hand has now produced the same bug twice: a refusal
  /// read as unreachable (`ff66cbd`, the paragraph above), then a `200` that
  /// was not a grant read as the day latch (`1e4d1a5`). Both times the caller
  /// combined two flags and missed a case; both times the fix was to correct
  /// the combination, which left the next caller free to get it wrong again.
  ///
  /// Switching on this instead makes the analyzer refuse a `switch` that does
  /// not cover every case, so a sixth outcome is a compile error rather than a
  /// silently mislabelled push. The flags stay public: the contract test pins
  /// them individually against captured bodies, which is a different job.
  GrantOutcomeKind get kind {
    if (refused) return GrantOutcomeKind.refused;
    if (pairingRejected) return GrantOutcomeKind.pairingRejected;
    // Everything else non-200 — a 5xx, a 429, a proxy — is retried in silence.
    if (!reached) return GrantOutcomeKind.unreached;
    // Deliberately requires each case to *exclude* the other rather than
    // testing them in an order that resolves a contradiction silently. A body
    // claiming both `ok: true` and `already_granted_today` is not something
    // Nestwatch sends, and if one ever arrives it is an answer this app cannot
    // place — not a grant to announce because the check happened to run first.
    if (granted && !alreadyGrantedToday) return GrantOutcomeKind.granted;
    if (alreadyGrantedToday && !granted) {
      return GrantOutcomeKind.alreadyGrantedToday;
    }
    return GrantOutcomeKind.notUnderstood;
  }
}

/// The five things a push can turn out to be, exactly one of which is true.
///
/// Distinct from `PushResult`, which is the *decision* this app takes and
/// includes cases that never reach the wire, such as practice under the bar.
enum GrantOutcomeKind {
  /// Minutes were added.
  granted,

  /// The server had already granted for this source today.
  alreadyGrantedToday,

  /// The server answered and refused: the integration is absent or off.
  refused,

  /// The pairing itself was rejected — link the phone again.
  pairingRejected,

  /// Nothing understandable came back — network, pin, or a 5xx.
  unreached,

  /// A `200` this app cannot place: neither a grant nor the day latch.
  notUnderstood,
}

/// What one Nestwatch pairing is allowed to do, as `GET /session` reports it.
final class PairingScope {
  final PairingScopeKind kind;

  /// The integration name the server attributes this session to, when it named
  /// one. Null for the dashboard scope and whenever nothing was reported.
  ///
  /// Carried so a wrong link can be described rather than only refused — "this
  /// link belongs to another app" is a different sentence from "this is the
  /// dashboard link", and a parent can act on the difference.
  final String? source;

  const PairingScope(this.kind, {this.source});

  /// Whether a pairing carrying this scope may be kept.
  ///
  /// **Only [PairingScopeKind.foreign] is refused, and the asymmetry is the
  /// point.** `unknown` stores: an older Nestwatch has no scope to report and
  /// an unreachable one has not declined, so refusing it would leave a
  /// household whose link is perfectly good unable to pair because a
  /// verification step could not run. Fail open on the check; fail closed only
  /// on an answer.
  ///
  /// Named here rather than written as a comparison at the call site because
  /// the tempting edit — "refuse `unknown` too, it is safer" — is wrong in a
  /// way that is invisible from the call site, and it breaks the one case
  /// nobody testing on a current build would hit.
  bool get mayBeStored => kind != PairingScopeKind.foreign;

  /// Whether this is something the parent has to go and fix.
  ///
  /// **[PairingScopeKind.unknown] is not, and that is the whole point of
  /// having this separate from "is it verified".** A Nestwatch PC that is
  /// switched off is the ordinary evening state of a household, and so is a
  /// phone that has left the LAN — both answer `unknown`. Marking those as a
  /// fault would put a warning in front of a parent almost every time they
  /// opened the screen, which is how a warning stops being read. The two that
  /// remain are the two that will not fix themselves: a link the PC no longer
  /// accepts, and a link that was never this app's.
  ///
  /// A `switch` rather than a comparison so a fifth scope has to decide which
  /// side it is on, instead of defaulting to "not urgent" by omission.
  bool get needsAttention => switch (kind) {
        PairingScopeKind.ours => false,
        PairingScopeKind.unknown => false,
        PairingScopeKind.foreign => true,
        PairingScopeKind.needsPairing => true,
      };
}

/// The four things a pairing can turn out to be, exactly one of which is true.
enum PairingScopeKind {
  /// An integration scope naming this app's own source. The only one worth
  /// storing.
  ours,

  /// A real scope that is not this app's: the parent dashboard link, or a link
  /// minted for a different integration.
  ///
  /// **The one this check exists for.** Storing it would work — and would give
  /// this app every capability the parent has on that PC.
  foreign,

  /// The server does not recognise this session, or it predates scopes.
  /// Either way the remedy is the same: link the phone again.
  needsPairing,

  /// The server did not say: it could not be reached, it is a build from
  /// before scopes, or it answered something this app cannot place.
  ///
  /// Never treated as a failure. A household whose link is fine must not be
  /// unable to pair because a verification step could not run.
  unknown,
}
