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

  StudyGoClient({
    required http.Client httpClient,
    required SessionCookies session,
    String baseUrl = defaultBaseUrl,
  })  : _http = httpClient,
        _session = session,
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
      endpoint: path,
      statusCode: response.statusCode,
      body: response.body,
      fetchedAt: DateTime.now(),
    );
  }
}
