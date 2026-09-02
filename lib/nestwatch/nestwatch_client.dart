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

/// A small, pinned client for the one Nestwatch this household paired with.
///
/// It speaks exactly three requests: redeem a pairing token, push a grant,
/// read today's usage back. That narrowness is deliberate — Voortgang has no
/// business driving screenshots or shutdowns, and a client that cannot express
/// those cannot be repurposed to. The full dashboard client already exists in
/// `nestwatch-mobile`; this is not a second copy of it, it is the sliver this
/// app needs.
///
/// Every call goes through [pinnedHttpClient], so the certificate is verified
/// against [fingerprint] during the handshake, before any cookie is sent.
final class NestwatchClient implements GrantSink {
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
