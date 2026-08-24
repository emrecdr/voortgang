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

  /// Fetches [path] with the session attached. Non-2xx responses are
  /// returned rather than thrown, because a 401 is information the
  /// caller needs (re-login) rather than an exceptional condition.
  Future<RawResponse> fetch(String path) async {
    final uri = Uri.parse('$_baseUrl$path');
    final headers = <String, String>{'Accept': 'application/json'};
    if (!_session.isEmpty) {
      headers['Cookie'] = _session.toHeaderValue();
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
