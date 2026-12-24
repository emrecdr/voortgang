import 'dart:convert';

import 'package:http/http.dart' as http;

import '../session/session_cookies.dart';
import 'endpoints.dart';

/// An unparsed API response, exactly as received.
///
/// Phase 2 persists these verbatim. Nothing in this class interprets the
/// payload — that is the Parser's job — so a format change upstream can
/// never corrupt what was stored.
class RawResponse {
  final String endpoint;
  final int statusCode;
  final String body;
  final DateTime fetchedAt;

  RawResponse({
    required this.endpoint,
    required this.statusCode,
    required this.body,
    required this.fetchedAt,
  });

  bool get isSuccess => statusCode >= 200 && statusCode < 300;

  @override
  String toString() =>
      'RawResponse($endpoint, $statusCode, ${body.length} bytes)';
}

class StudyGoClient {
  static const String defaultBaseUrl = 'https://api.studygo.com';

  /// The cookie holding the API token, confirmed by manual capture.
  ///
  /// The API is token-authenticated, not cookie-session authenticated: an
  /// unauthenticated call to `/api/v3/get_user_data` returns 401 with
  /// `"error_type":"invalid_token"`.
  ///
  /// The `__Host-` prefix means the cookie carries no `Domain` attribute, so a
  /// browser only returns it to the exact host that set it — `studygo.com`. It
  /// would never be sent to `api.studygo.com` on its own. StudyGo's own
  /// frontend therefore reads it in JavaScript and forwards it as a header —
  /// confirmed by a HAR capture of six live authenticated calls, every one of
  /// which sent no cookies at all.
  static const String authCookieName = '__Host-token-master';

  /// The header StudyGo's own web client uses to carry the token.
  ///
  /// Not `Authorization: Bearer`. That was the first guess and it returned 401
  /// `invalid_token` on every endpoint; the HAR shows the real client sends
  /// the raw token — no scheme prefix — under this name instead.
  static const String authHeaderName = 'x-auth-token';

  /// Companion headers present on all six captured calls.
  ///
  /// `x-client-version: 0` is verbatim what the web client sends. The language
  /// pair drives the language of API-returned text.
  static const Map<String, String> clientHeaders = {
    'x-client-type': 'web',
    'x-client-version': '0',
    'x-language-code': 'nl',
    'x-locale-code': 'nl-NL',
  };

  /// How long one request may take before it is abandoned.
  ///
  /// **A ceiling on the whole exchange, not on connecting.** `HttpClient`
  /// offers `connectionTimeout`, and it would not have helped: it bounds
  /// *establishing* a connection and says nothing about one that connected
  /// and then went quiet. That is the failure this exists for — a Mac
  /// entering sleep mid-sync, a captive portal, a VPN switching over — where
  /// the socket is open, no bytes ever arrive, and the future never
  /// completes.
  ///
  /// Without it `_fetchAndRecord` suspends forever, `SyncService.sync()`
  /// never reaches its `finally`, and the dashboard's spinner runs until the
  /// app is force-quit. There is no cancel control anywhere to stop it.
  ///
  /// Twenty seconds is chosen against what this client actually does: the
  /// sync paces itself at 250ms and a healthy request answers in well under a
  /// second, so this is roughly two orders of magnitude of headroom for a
  /// slow connection while still being a bound a person will wait out.
  ///
  /// A timeout arrives at the caller as a `TimeoutException`, which
  /// [SyncService] already handles — it is caught with every other transport
  /// failure and recorded as a failed path, so a hung request degrades to the
  /// same partial report a refused one does.
  static const Duration defaultTimeout = Duration(seconds: 20);

  final http.Client _http;
  final SessionCookies _session;
  final String _baseUrl;
  final Duration _timeout;

  // Named as `session`/`baseUrl` rather than initializing formals
  // (`this._session`/`this._baseUrl`) on purpose: an initializing formal's
  // parameter name must match the private field name, which would make
  // these un-callable by name from outside this library (e.g. the tests'
  // `baseUrl: ...` / `session: ...` arguments).
  StudyGoClient({
    required http.Client httpClient,
    required SessionCookies session,
    String baseUrl = defaultBaseUrl,
    Duration timeout = defaultTimeout,
  })  : _http = httpClient,
        // ignore: prefer_initializing_formals
        _session = session,
        // ignore: prefer_initializing_formals
        _baseUrl = baseUrl,
        _origin = Uri.parse(baseUrl),
        // ignore: prefer_initializing_formals
        _timeout = timeout;

  /// The one origin this client is allowed to address.
  ///
  /// **The path is not trusted to stay on it, because it does not have to
  /// be.** `Uri.parse('$_baseUrl$path')` is string concatenation, and a path
  /// beginning `@` makes the base a *userinfo* segment rather than a host:
  /// `https://api.studygo.com` + `@evil.example/api/v3/get_user_data` parses
  /// to `host: evil.example, userInfo: api.studygo.com`. One beginning `.`
  /// gives `api.studygo.com.evil.example`. Both were measured, not reasoned
  /// about.
  ///
  /// That matters here and not in most URL builders, because [fetch] attaches
  /// `__Host-token-master` and `x-auth-token` to whatever comes out. A path
  /// that moves the host takes the session with it.
  ///
  /// The debug shell used to be the only thing checking, and it checked the
  /// *typed string* — `path.startsWith('http')` — so neither of the above
  /// reached the check at all. A guard on the input cannot answer a question
  /// about the output, which is why this one is on the output.
  ///
  /// Deliberately "the origin I was configured with" rather than "a StudyGo
  /// host": this is the client's own invariant and holds for any base, so the
  /// tests' `https://api.studygo.test` is as protected as production. Whether
  /// a *base* may be addressed at all is a separate question, answered by
  /// [isStudyGoHost] where a base is chosen.
  final Uri _origin;

  /// The absolute URL [fetch] would request for [path].
  ///
  /// Exposed because [RawResponse.endpoint] is the full URL, so that — not the
  /// path — is the key every stored snapshot is filed under. Sync has to ask
  /// "have we already got this exercise?" *before* spending a request on it,
  /// which means building the same string [fetch] would have built. Deriving
  /// it here rather than re-concatenating at the call site is what stops the
  /// two from drifting apart and quietly turning every lookup into a miss.
  ///
  /// Throws [OffOrigin] if [path] resolves anywhere but [_origin]. Every
  /// caller goes through here, including [fetch], so there is no way to send
  /// the session somewhere else by way of a path.
  ///
  /// Throws [TelemetryRefused] for the address [Endpoints.isTelemetry] names,
  /// here for the same reason: no caller can go around it.
  Uri urlFor(String path) {
    final uri = Uri.parse('$_baseUrl$path');
    if (uri.scheme != _origin.scheme ||
        uri.host != _origin.host ||
        uri.port != _origin.port) {
      throw OffOrigin(path);
    }
    if (Endpoints.isTelemetry(uri)) throw const TelemetryRefused();
    return uri;
  }

  /// The address the app's own client files the answer to [path] under, for a
  /// reader of the store that has no client.
  static String addressOf(String path) =>
      Uri.parse('$defaultBaseUrl$path').toString();

  /// Fetches [path] with the session attached. Non-2xx responses are
  /// returned rather than thrown, because a 401 is information the
  /// caller needs (re-login) rather than an exceptional condition.
  Future<RawResponse> fetch(String path) async {
    final uri = urlFor(path);
    final headers = <String, String>{'Accept': 'application/json'};
    final token = _session.values[authCookieName];
    if (token != null && token.isNotEmpty) {
      // **The sign-in cookie, and not the rest of the jar.** The jar holds
      // whatever studygo.com set — consent, analytics, a load balancer's —
      // and one value with a character HTTP cannot carry made dart:io throw
      // on every request, quoting the whole header, token included, in a
      // message the sync then stored. This cookie has carried every sync so
      // far; the others never authenticated anything.
      headers['Cookie'] = '$authCookieName=$token';
    }

    headers.addAll(clientHeaders);

    // Sent in addition to the cookie, not instead of it. The capture shows the
    // real client sends no cookie here, so this header is what authenticates;
    // the cookie is kept because it has worked for every sync this app has
    // run, and dropping it is a change that can only be checked against the
    // live server.
    if (token != null && token.isNotEmpty) {
      headers[authHeaderName] = token;
    }

    // Bounded here rather than on the client, for the reason
    // [defaultTimeout] gives. `.timeout` stops this future waiting; it does
    // not abort the socket underneath, which the platform reclaims on its own
    // schedule. That is the correct trade for a sync: the run continues and
    // reports the path as failed, rather than the app stopping to wait for a
    // server that has already stopped answering.
    //
    // **A redirect is not followed.** `get` follows them, and dart:io strips
    // only the headers it knows are credentials — `Authorization` and
    // `Cookie` — when one crosses origins; [authHeaderName] is not one, so a
    // `302` to another host took the live token with it. [urlFor] keeps a
    // path from leaving the base URL, and this is the same rule where a path
    // cannot see it: a `3xx` is recorded as the non-2xx answer it is, which
    // also keeps a foreign page from being stored as an endpoint's success.
    final request = http.Request('GET', uri)
      ..headers.addAll(headers)
      ..followRedirects = false;
    final response = await _http
        .send(request)
        .then(http.Response.fromStream)
        .timeout(_timeout);

    return RawResponse(
      // Store the full URL, not just the path, so a persisted record says
      // which host it came from (Phase 2 will inherit this field verbatim).
      endpoint: uri.toString(),
      statusCode: response.statusCode,
      // Decode as UTF-8 explicitly rather than using `response.body`, which
      // falls back to latin1 when the response has no charset header and
      // would silently corrupt non-ASCII (StudyGo serves Dutch/French/
      // German/Spanish vocabulary). `allowMalformed` keeps this a store-raw
      // operation: it never throws on a genuinely non-UTF-8 payload.
      body: utf8.decode(response.bodyBytes, allowMalformed: true),
      fetchedAt: DateTime.now(),
    );
  }
}

/// Moved here from `login_page.dart` on 2026-09-10. It had been a top-level
/// function in a page widget, which `lib/dev/` imported the page to reach —
/// so a rule about where a credential may travel lived in the UI, one layer
/// away from [StudyGoClient.defaultBaseUrl], which is the other half of the
/// same fact.
///
/// Whether [host] is StudyGo's own, and may therefore be trusted with the
/// session.
///
/// **A label-boundary match, not a substring one.** This read
/// `host.contains('studygo.com')` until 2026-09-09, which is the textbook
/// broken host check: `contains` knows nothing about where one DNS label
/// ends and the next begins, so it accepts `studygo.com.example.net` — an
/// attacker's host with StudyGo's name as a prefix of theirs — and equally
/// `notstudygo.com`. Anchoring on `.` is what makes the suffix a real
/// subdomain rather than any string ending in those characters.
///
/// The bare domain is accepted alongside its subdomains because the login
/// page itself is served from it: `studygo.com/login` is where the token is
/// set, and the API, the learn app and the teacher app hang off subdomains.
///
/// Case-folded because DNS is case-insensitive and a URL is not: a browser
/// will happily hand over `API.StudyGo.com`, which is the same host.
///
/// Callers decide what trust means. [observableEndpoint] uses it to choose
/// what to *record*; the debug shell's probe uses it to choose where the
/// session token may be *sent*, which is the one that would matter.
bool isStudyGoHost(String host) {
  const domain = 'studygo.com';
  final normalised = host.toLowerCase();
  return normalised == domain || normalised.endsWith('.$domain');
}

/// A path that would have sent the session to a different origin.
///
/// Its own type rather than an [ArgumentError] so the debug shell can tell
/// this apart from any other failure and say what it means, and so a caller
/// that ever wants to offer a retry can match on it.
///
/// The path is carried but the session never is: this app prints exception
/// *types*, not messages, and a type that had to be redacted before it could
/// be shown would be a type nobody shows.
class OffOrigin implements Exception {
  const OffOrigin(this.path);

  /// The path as it was given, before resolution.
  final String path;

  @override
  String toString() => 'OffOrigin: "$path" does not stay on the base URL';
}

/// A path to StudyGo's telemetry, which this app never calls.
///
/// Its own type for the reason [OffOrigin] is one: the debug shell says what
/// it means, and everything else prints the type.
class TelemetryRefused implements Exception {
  const TelemetryRefused();

  @override
  String toString() => 'TelemetryRefused';
}
