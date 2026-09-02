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

  /// A push that never reached an understanding server.
  const GrantOutcome.unreached()
      : granted = false,
        alreadyGrantedToday = false,
        minutes = null,
        status = 0;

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
  bool get refused => status >= 400 && status < 500;
}
