import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/session/session_cookies.dart';

void main() {
  _offOriginTests();
  _redirectTests();

  group('StudyGoClient', () {
    test('sends the sign-in cookie and nothing else the browser held',
        () async {
      // The jar holds whatever studygo.com set — consent, analytics, a
      // load balancer's — and none of it is the sign-in. One value with a
      // character HTTP cannot carry made every request throw, and the error
      // quoted the whole header, token included, into the failure list.
      String? sentCookie;
      final mock = MockClient((req) async {
        sentCookie = req.headers['cookie'];
        return http.Response('{"ok":true}', 200);
      });

      final client = StudyGoClient(
        httpClient: mock,
        session: SessionCookies({
          StudyGoClient.authCookieName: 'tok-abc',
          '_ga': 'GA1.2.3',
          'consent': 'yes',
        }),
      );
      await client.fetch('/results');

      expect(sentCookie, '${StudyGoClient.authCookieName}=tok-abc');
    });

    test('a session without the sign-in cookie sends no Cookie header',
        () async {
      Map<String, String>? sent;
      final mock = MockClient((req) async {
        sent = req.headers;
        return http.Response('{}', 200);
      });

      await StudyGoClient(
        httpClient: mock,
        session: SessionCookies({'consent': 'yes'}),
      ).fetch('/results');

      expect(sent!.keys.map((k) => k.toLowerCase()), isNot(contains('cookie')));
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

    group('a server that stops answering', () {
      /// The failure a `connectionTimeout` would not have caught.
      ///
      /// These use a socket that *connects and then goes quiet* — a
      /// never-completing future — because that is the real shape of the
      /// fault: a Mac entering sleep mid-sync, a captive portal, a VPN
      /// switching over. `HttpClient.connectionTimeout` bounds only the
      /// connect phase and would have left every one of these hanging.
      ///
      /// A short timeout rather than [StudyGoClient.defaultTimeout] so the
      /// suite does not wait twenty seconds to learn a bound exists, and a
      /// real one rather than `FakeAsync` so this exercises the same
      /// `.timeout` the app runs.
      http.Client neverAnswers() =>
          MockClient((_) => Completer<http.Response>().future);

      test('is abandoned rather than waited on forever', () async {
        final client = StudyGoClient(
          httpClient: neverAnswers(),
          session: SessionCookies(const {}),
          timeout: const Duration(milliseconds: 50),
        );

        await expectLater(
          client.fetch('/api/v3/get_user_data'),
          throwsA(isA<TimeoutException>()),
        );
      });

      test('gives up close to its bound, not at some other time', () async {
        // The assertion the one above cannot make. `throwsA` would be just as
        // satisfied by a timeout of an hour that happened to fire, or by a
        // TimeoutException thrown from somewhere else entirely — so this
        // pins that the duration passed in is the duration honoured.
        final started = DateTime.now();
        final client = StudyGoClient(
          httpClient: neverAnswers(),
          session: SessionCookies(const {}),
          timeout: const Duration(milliseconds: 120),
        );

        await client.fetch('/api/v3/get_user_data').catchError(
              (_) => RawResponse(
                endpoint: '',
                statusCode: 0,
                body: '',
                fetchedAt: DateTime.now(),
              ),
            );

        final waited = DateTime.now().difference(started);
        expect(waited, greaterThanOrEqualTo(const Duration(milliseconds: 100)));
        expect(waited, lessThan(const Duration(seconds: 5)));
      });

      test('a healthy response is untouched by the bound', () async {
        // So the two above cannot pass by the client having become unable to
        // fetch anything at all.
        final client = StudyGoClient(
          httpClient: MockClient((_) async => http.Response('{"ok":1}', 200)),
          session: SessionCookies(const {}),
          timeout: const Duration(milliseconds: 50),
        );

        final response = await client.fetch('/api/v3/get_user_data');
        expect(response.statusCode, 200);
        expect(response.body, '{"ok":1}');
      });
    });
  });
}

/// That a path cannot move the request off the base URL.
///
/// **`urlFor` concatenates and then parses**, and the two do not compose the
/// way they read: `'https://api.studygo.com' + '@evil.example/x'` is a valid
/// URL whose host is `evil.example` and whose *userinfo* is the base. Since
/// `fetch` attaches `__Host-token-master` and `x-auth-token` to whatever comes
/// out, a path that moves the host takes the session with it.
///
/// The debug shell had the only check, and it asked whether the typed string
/// started with `http` — which neither of these does, so neither reached it.
/// A guard on the input cannot answer a question about the output.
///
/// The two cases below are the measured ones, not invented: `@` makes the
/// base a userinfo segment, `.` extends the hostname rightwards. Both were
/// run through `Uri.parse` before this test was written.
void _offOriginTests() {
  StudyGoClient clientFor(Uri? Function() record) => StudyGoClient(
        httpClient: MockClient((req) async {
          record();
          return http.Response('{}', 200);
        }),
        session: SessionCookies({
          StudyGoClient.authCookieName: 'a-token-that-must-not-travel',
        }),
      );

  group('a path may not leave the base URL', () {
    for (final (name, path) in const [
      ('userinfo', '@evil.example/api/v3/get_user_data'),
      ('hostname suffix', '.evil.example/api/v3/get_user_data'),
      ('an absolute URL somewhere else', 'https://evil.example/x'),
    ]) {
      test('$name is refused before any request is made', () async {
        var requested = false;
        final client = clientFor(() {
          requested = true;
          return null;
        });

        await expectLater(
          client.fetch(path),
          throwsA(isA<OffOrigin>()),
          reason: 'the session is attached to whatever `urlFor` resolves, so '
              'this has to fail before the request rather than after it',
        );
        expect(requested, isFalse,
            reason: 'refusing after the token has already gone is not '
                'refusing');
      });
    }

    test('an ordinary path is untouched', () async {
      // The half that makes the assertions above mean something: a check that
      // refuses everything is not a check.
      Uri? seen;
      final client = StudyGoClient(
        httpClient: MockClient((req) async {
          seen = req.url;
          return http.Response('{}', 200);
        }),
        session: SessionCookies.empty(),
      );

      await client.fetch('/api/v3/get_user_data');
      expect(seen.toString(), 'https://api.studygo.com/api/v3/get_user_data');
    });

    test('a test base URL is protected the same way', () {
      // The rule is "the origin this client was configured with", not "a
      // StudyGo host" — so it holds for a base that is not StudyGo at all,
      // which is what lets the rest of this suite keep using example.com.
      final client = StudyGoClient(
        httpClient: MockClient((_) async => http.Response('{}', 200)),
        session: SessionCookies.empty(),
        baseUrl: 'https://api.example.com',
      );

      expect(() => client.urlFor('@evil.example/x'), throwsA(isA<OffOrigin>()));
      expect(client.urlFor('/x').toString(), 'https://api.example.com/x');
    });
  });

  group('the telemetry address is never called', () {
    for (final (name, path) in const [
      ('as observed', '/api/v3/send_event'),
      ('with parameters', '/api/v3/send_event?name'),
      ('with a trailing slash', '/api/v3/send_event/'),
      ('in other capitals', '/api/v3/Send_Event'),
      ('percent-encoded', '/api/v3/%73end_event'),
      ('reached through a parent folder', '/api/v3/folders/../send_event'),
    ]) {
      test('$name, it is refused before any request is made', () async {
        var requested = false;
        final client = clientFor(() {
          requested = true;
          return null;
        });

        await expectLater(client.fetch(path), throwsA(isA<TelemetryRefused>()));
        expect(requested, isFalse,
            reason: 'it reports activity on the account, so a request that '
                'was sent and then regretted has already done the harm');
      });
    }

    test('an address that only resembles it is still fetched', () async {
      var requested = false;
      final client = clientFor(() {
        requested = true;
        return null;
      });

      await client.fetch('/api/v3/send_events_overview');
      expect(requested, isTrue);
    });
  });
}

/// A redirect is an answer, not an instruction to follow.
///
/// `package:http` follows redirects by default, and dart:io strips only the
/// headers it knows are credentials — `Authorization` and `Cookie` — when one
/// crosses origins. `x-auth-token` is not one of them, so a `302` to another
/// host carried the live account token there, in the clear if the target was
/// `http://`. [StudyGoClient.urlFor] keeps a *path* from leaving the base URL;
/// this is the same rule one layer down, where a path cannot see it.
///
/// Real sockets on loopback rather than `MockClient`, because following is
/// done by dart:io's `HttpClient` and a mock never reaches it.
void _redirectTests() {
  test('a cookie HTTP cannot carry does not stop the request', () async {
    // dart:io checks header values and package:http's mock does not, so
    // this needs a real socket to fail the way it failed.
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) {
      request.response
        ..statusCode = 200
        ..write('{}')
        ..close();
    });
    final httpClient = http.Client();
    addTearDown(httpClient.close);

    final response = await StudyGoClient(
      httpClient: httpClient,
      session: SessionCookies({
        StudyGoClient.authCookieName: 'tok-abc',
        'consent': 'café',
      }),
      baseUrl: 'http://127.0.0.1:${server.port}',
    ).fetch('/results');

    expect(response.statusCode, 200);
  });

  group('a redirect', () {
    late HttpServer studygo;
    late HttpServer elsewhere;
    late List<HttpHeaders> reachedElsewhere;

    setUp(() async {
      reachedElsewhere = [];
      elsewhere = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      elsewhere.listen((request) {
        reachedElsewhere.add(request.headers);
        request.response
          ..statusCode = 200
          ..write('<html>not StudyGo</html>')
          ..close();
      });
      studygo = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      studygo.listen((request) {
        request.response
          ..statusCode = HttpStatus.found
          ..headers.set(HttpHeaders.locationHeader,
              'http://127.0.0.1:${elsewhere.port}/api/v3/get_user_data')
          ..close();
      });
    });
    tearDown(() async {
      await studygo.close(force: true);
      await elsewhere.close(force: true);
    });

    test('is not followed, so the token goes nowhere it was not sent',
        () async {
      // `package:http`'s default client, over dart:io: the production one.
      final httpClient = http.Client();
      addTearDown(httpClient.close);
      final client = StudyGoClient(
        httpClient: httpClient,
        session: SessionCookies({StudyGoClient.authCookieName: 'live-token'}),
        baseUrl: 'http://127.0.0.1:${studygo.port}',
      );

      final response = await client.fetch('/api/v3/get_user_data');

      expect(reachedElsewhere, isEmpty,
          reason: 'the token went to a host this app never called');
      expect(response.statusCode, HttpStatus.found);
      expect(response.isSuccess, isFalse,
          reason: "a foreign page is not the endpoint's answer, and stored "
              'as one it would retire that exercise with HTML for a body');
    });
  });
}
