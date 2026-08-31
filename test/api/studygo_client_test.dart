import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studygo_tracker/api/studygo_client.dart';
import 'package:studygo_tracker/session/session_cookies.dart';

void main() {
  group('StudyGoClient', () {
    test('sends the session as a Cookie header', () async {
      String? sentCookie;
      final mock = MockClient((req) async {
        sentCookie = req.headers['cookie'];
        return http.Response('{"ok":true}', 200);
      });

      final client = StudyGoClient(
        httpClient: mock,
        session: SessionCookies({'_session': 'abc', 'x': 'y'}),
      );
      await client.fetch('/results');

      expect(sentCookie, '_session=abc; x=y');
    });

    test('forwards the session token in the x-auth-token header', () async {
      String? auth;
      final mock = MockClient((req) async {
        auth = req.headers[StudyGoClient.authHeaderName];
        return http.Response('{}', 200);
      });

      final client = StudyGoClient(
        httpClient: mock,
        session: SessionCookies({
          StudyGoClient.authCookieName: 'tok-abc',
          'unrelated': 'x',
        }),
      );
      await client.fetch('/api/v3/get_user_data');

      // Raw token, no scheme prefix — see StudyGoClient.authHeaderName.
      expect(auth, 'tok-abc');
    });

    test('sends the client headers the live web app sends', () async {
      Map<String, String>? sent;
      final mock = MockClient((req) async {
        sent = req.headers;
        return http.Response('{}', 200);
      });

      final client = StudyGoClient(
        httpClient: mock,
        session: SessionCookies.empty(),
      );
      await client.fetch('/api/v3/get_user_data');

      StudyGoClient.clientHeaders.forEach((name, value) {
        expect(sent?[name], value, reason: 'missing $name');
      });
    });

    test('sends no auth header when the token cookie is absent', () async {
      var sawAuth = true;
      final mock = MockClient((req) async {
        sawAuth = req.headers.containsKey(StudyGoClient.authHeaderName);
        return http.Response('{}', 200);
      });

      final client = StudyGoClient(
        httpClient: mock,
        session: SessionCookies({'unrelated': 'x'}),
      );
      await client.fetch('/api/v3/get_user_data');

      expect(sawAuth, isFalse);
    });

    test('requests the given path against the base URL', () async {
      Uri? requested;
      final mock = MockClient((req) async {
        requested = req.url;
        return http.Response('[]', 200);
      });

      final client = StudyGoClient(
        httpClient: mock,
        session: SessionCookies.empty(),
        baseUrl: 'https://api.example.com',
      );
      await client.fetch('/lists');

      expect(requested.toString(), 'https://api.example.com/lists');
    });

    test('returns the raw body untouched', () async {
      const payload = '[{"id":1,"created_at":"2026-08-24T10:00:00Z"}]';
      final mock = MockClient((_) async => http.Response(payload, 200));

      final client = StudyGoClient(
        httpClient: mock,
        session: SessionCookies.empty(),
        baseUrl: 'https://api.example.com',
      );
      final result = await client.fetch('/results');

      expect(result.body, payload);
      expect(result.statusCode, 200);
      expect(result.endpoint, 'https://api.example.com/results');
    });

    test('decodes the body as UTF-8 regardless of response charset',
        () async {
      // No charset in the Content-Type header. `http`'s `response.body`
      // would fall back to latin1 here and mangle every non-ASCII byte;
      // StudyGoClient must decode as UTF-8 explicitly instead.
      const payload = '[{"word":"café","note":"grüße"}]';
      final mock = MockClient((_) async => http.Response.bytes(
            utf8.encode(payload),
            200,
            headers: {'content-type': 'application/json'},
          ));

      final client = StudyGoClient(
        httpClient: mock,
        session: SessionCookies.empty(),
      );
      final result = await client.fetch('/results');

      expect(result.body, payload);
    });

    test('returns non-200 responses rather than throwing', () async {
      final mock = MockClient((_) async => http.Response('nope', 401));

      final client = StudyGoClient(
        httpClient: mock,
        session: SessionCookies.empty(),
      );
      final result = await client.fetch('/results');

      expect(result.statusCode, 401);
      expect(result.body, 'nope');
    });

    test('stamps fetchedAt so snapshots can be ordered', () async {
      // This used to fetch once and check the stamp was not before the test
      // started — true of any clock reading, and silent on the property the
      // name claims. Ordering is a relation between two snapshots, so it
      // takes two to test.
      final mock = MockClient((_) async => http.Response('{}', 200));
      final before = DateTime.now();

      final client = StudyGoClient(
        httpClient: mock,
        session: SessionCookies.empty(),
      );

      final first = await client.fetch('/user');
      // Long enough to clear the clock's resolution, so the two stamps are
      // genuinely distinct rather than accidentally equal.
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final second = await client.fetch('/user');

      expect(first.fetchedAt.isBefore(before), isFalse,
          reason: 'the stamp is taken at fetch time, not from some epoch');
      expect(second.fetchedAt.isAfter(first.fetchedAt), isTrue,
          reason: 'the later fetch must sort after the earlier one — this is '
              'what "so snapshots can be ordered" means, and what the store '
              'relies on when it picks the most recent response for a topic');
    });
  });
}
