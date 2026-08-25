import 'dart:convert';

import 'package:http/http.dart' as http;

import '../session/session_cookies.dart';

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

  final http.Client _http;
  final SessionCookies _session;
  final String _baseUrl;

  // Named as `session`/`baseUrl` rather than initializing formals
  // (`this._session`/`this._baseUrl`) on purpose: an initializing formal's
  // parameter name must match the private field name, which would make
  // these un-callable by name from outside this library (e.g. the tests'
  // `baseUrl: ...` / `session: ...` arguments).
  StudyGoClient({
    required http.Client httpClient,
    required SessionCookies session,
    String baseUrl = defaultBaseUrl,
  })  : _http = httpClient,
        // ignore: prefer_initializing_formals
        _session = session,
        // ignore: prefer_initializing_formals
        _baseUrl = baseUrl;

  /// The absolute URL [fetch] would request for [path].
  ///
  /// Exposed because [RawResponse.endpoint] is the full URL, so that — not the
  /// path — is the key every stored snapshot is filed under. Sync has to ask
  /// "have we already got this exercise?" *before* spending a request on it,
  /// which means building the same string [fetch] would have built. Deriving
  /// it here rather than re-concatenating at the call site is what stops the
  /// two from drifting apart and quietly turning every lookup into a miss.
  Uri urlFor(String path) => Uri.parse('$_baseUrl$path');

  /// Fetches [path] with the session attached. Non-2xx responses are
  /// returned rather than thrown, because a 401 is information the
  /// caller needs (re-login) rather than an exceptional condition.
  Future<RawResponse> fetch(String path) async {
    final uri = urlFor(path);
    final headers = <String, String>{'Accept': 'application/json'};
    if (!_session.isEmpty) {
      headers['Cookie'] = _session.toHeaderValue();
    }

    headers.addAll(clientHeaders);

    // Sent in addition to the cookie, not instead of it. The capture shows the
    // real client sends no cookie here, so this header is what authenticates;
    // the cookie is left in place only because removing it is a second change
    // and this one needs to be provable on its own.
    final token = _session.values[authCookieName];
    if (token != null && token.isNotEmpty) {
      headers[authHeaderName] = token;
    }

    final response = await _http.get(uri, headers: headers);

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
