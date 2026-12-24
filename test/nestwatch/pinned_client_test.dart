import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/nestwatch/nestwatch_client.dart';
import 'package:voortgang/nestwatch/pinned_client.dart';

/// What `pinnedHttpClient` promises, against a real TLS server.
///
/// **Why this file exists.** `pinned_client.dart` is fifty-seven lines and is
/// the only thing standing between a Nestwatch session cookie and whatever
/// answers on the LAN. Until this file, nothing executed it: every Nestwatch
/// test fakes at `GrantSink` or `PairingSink`, which sit *above* the
/// transport, and all four call sites in `NestwatchClient` construct the
/// client inline where a test cannot reach. The suite was 1,171 tests and a
/// change to the pin comparison would have passed all of them.
///
/// **What is asserted, and why it is not "the wrong pin throws".** A client
/// that sends the request, reads the certificate afterwards and *then* throws
/// also throws — and has already leaked the cookie. So the assertion here is
/// made on the **server side**: after a refused connection, the server must
/// have received nothing at all. That is the security property itself rather
/// than a proxy for it, and the negative control below proves this test can
/// tell the two apart.
void main() {
  // ---------------------------------------------------------------------
  // A self-signed certificate for 127.0.0.1, and its private key.
  //
  // **A private key committed to a repository, deliberately.** It is safe
  // because it is worthless: the certificate names `localhost` and
  // `127.0.0.1`, no trust store anywhere vouches for it, and nothing outside
  // this file has ever seen it. The same practice the Dart SDK, Go's `net/http`
  // and Python's `ssl` use to test TLS without a network.
  //
  // The alternative was generating one per run through `openssl`, which makes
  // the suite spawn a process and depend on a binary CI is not obliged to
  // have. A fixture that cannot vary is also the better test input.
  //
  // P-256 rather than RSA-2048 purely for size — seventeen lines against
  // forty, for a pin comparison that hashes DER bytes and cannot tell the
  // difference. Generated with `notAfter` in 2126, so this cannot start
  // failing on a Tuesday; expiry would in any case be irrelevant, because
  // `withTrustedRoots: false` makes *every* certificate fail authentication
  // and the pin is the only thing that admits one.
  // ---------------------------------------------------------------------
  const certPem = '''
-----BEGIN CERTIFICATE-----
MIIBmzCCAUGgAwIBAgIUMQHlIJAH0ciBpXviDmnGaYS5McIwCgYIKoZIzj0EAwIw
FDESMBAGA1UEAwwJbG9jYWxob3N0MCAXDTI2MDkwNTIxMjMyNVoYDzIxMjYwODEy
MjEyMzI1WjAUMRIwEAYDVQQDDAlsb2NhbGhvc3QwWTATBgcqhkjOPQIBBggqhkjO
PQMBBwNCAASaIvFWV7za24ZnyMGf4inbfNugANnsN0OjEau8fU5QAwv4M5KJFAnZ
gd7BXUMtThkgE9d6OtGrMrtF3gqN29aUo28wbTAdBgNVHQ4EFgQUCaS/sU62XzBd
hjXN2GfxQLACGIUwHwYDVR0jBBgwFoAUCaS/sU62XzBdhjXN2GfxQLACGIUwDwYD
VR0TAQH/BAUwAwEB/zAaBgNVHREEEzARgglsb2NhbGhvc3SHBH8AAAEwCgYIKoZI
zj0EAwIDSAAwRQIgZLBB4ALLXlaAwZu360Mr9RMEzGtfq38Gu3XgFL1DxugCIQDT
iL7Ed2fOKiEYsnzguixqG7HgvE/GwufWJUDH4VF6Mw==
-----END CERTIFICATE-----
''';

  const keyPem = '''
-----BEGIN PRIVATE KEY-----
MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgAJufz2hJOmZ1lT0z
R4kAutLQp2iDRoa7Hho+FolqdNyhRANCAASaIvFWV7za24ZnyMGf4inbfNugANns
N0OjEau8fU5QAwv4M5KJFAnZgd7BXUMtThkgE9d6OtGrMrtF3gqN29aU
-----END PRIVATE KEY-----
''';

  /// The pin a correctly-paired install would hold.
  ///
  /// SHA-256 over the certificate's DER bytes — the same quantity Nestwatch's
  /// `cert.rs` prints into a pairing link, and the same one
  /// `pinned_client.dart` computes from `X509Certificate.der`. Derived here
  /// rather than written down as a hex literal, so this file cannot disagree
  /// with its own fixture.
  final trustedPin = sha256.convert(_derOf(certPem)).bytes;

  late HttpServer server;

  /// Every request that reached the server, as `method path`.
  ///
  /// The whole point of the file. A refused handshake must leave this empty.
  late List<String> reached;

  /// Whatever credential each request carried, so a leak is visible as the
  /// secret itself rather than as a count.
  late List<String?> credentials;

  setUp(() async {
    reached = [];
    credentials = [];
    final context = SecurityContext()
      ..useCertificateChainBytes(utf8.encode(certPem))
      ..usePrivateKeyBytes(utf8.encode(keyPem));
    // Port 0: the OS picks a free one, so two of these can never collide and
    // a suite run does not depend on a port being unoccupied.
    server = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4, 0, context);
    server.listen((request) async {
      reached.add('${request.method} ${request.uri.path}');
      credentials.add(request.headers.value('cookie'));
      request.response
        ..statusCode = HttpStatus.ok
        ..write('{"ok":true}');
      await request.response.close();
    });
  });

  tearDown(() async => server.close(force: true));

  /// One request carrying a session cookie, as `NestwatchClient` sends them.
  ///
  /// Returns what was thrown, or null if the request completed. Never
  /// rethrows: every caller here is asking *whether* it failed, and a raw
  /// throw would end the test before the server-side assertion — which is the
  /// one that matters — could run.
  Future<Object?> requestWith(HttpClient client) async {
    try {
      final request = await client
          .getUrl(Uri.parse('https://127.0.0.1:${server.port}/api/usage/today'));
      request.headers.set('cookie', _secret);
      final response = await request.close();
      await response.drain<void>();
      return null;
    } catch (error) {
      return error;
    } finally {
      client.close(force: true);
    }
  }

  test('a matching pin completes the handshake and the request goes through',
      () async {
    final failure = await requestWith(pinnedHttpClient(trustedPin));

    expect(failure, isNull);
    expect(reached, ['GET /api/usage/today']);
  });

  test('a wrong pin never lets the credential out', () async {
    final failure = await requestWith(pinnedHttpClient(List.filled(32, 0)));

    expect(failure, isA<HandshakeException>(),
        reason: 'the refusal must happen in the handshake, not after it');
    // The assertion this file exists for. Not "it threw" — that is also true
    // of an implementation that leaks first and throws second.
    expect(reached, isEmpty);
    expect(credentials, isEmpty);
  });

  test('a certificate that is not the pinned one is told from no answer',
      () async {
    NestwatchClient at(int port) => NestwatchClient(
        authority: '127.0.0.1:$port',
        fingerprint: List.filled(32, 0),
        sessionCookie: _secret);

    await expectLater(at(server.port).usageToday(),
        throwsA(isA<CertificateMismatch>()));
    expect(reached, isEmpty);

    // Nothing listening, and something listening that does not speak TLS:
    // neither says anything about the certificate.
    final plain = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    plain.listen((socket) => socket
      ..write('no\r\n')
      ..close());
    await expectLater(at(plain.port).usageToday(),
        throwsA(isNot(isA<CertificateMismatch>())));
    await plain.close();
    await expectLater(at(plain.port).usageToday(),
        throwsA(isNot(isA<CertificateMismatch>())));
  });

  test('one flipped byte in the pin is enough to refuse', () async {
    // The last byte, so a comparison that returns early on the first
    // difference still has to walk the whole digest to reach the verdict.
    // Nothing here can *prove* the comparison is constant-time — a timing
    // assertion would be a flake — but a near-miss is the input that would
    // pass a comparison written as a prefix check.
    final nearMiss = [...trustedPin]..[31] ^= 0x01;

    final failure = await requestWith(pinnedHttpClient(nearMiss));

    expect(failure, isA<HandshakeException>());
    expect(reached, isEmpty);
  });

  test('a pin of the wrong length refuses rather than comparing what it has',
      () async {
    final truncated = trustedPin.sublist(0, 31);

    final failure = await requestWith(pinnedHttpClient(truncated));

    expect(failure, isA<HandshakeException>());
    expect(reached, isEmpty);
  });

  test('the trust store is empty, so a certificate cannot skip the pin',
      () async {
    // `badCertificateCallback` fires only for a certificate that *failed* to
    // authenticate. With the platform trust store in place, anything publicly
    // trusted for this address would complete the handshake without the
    // callback ever running, and the pin would never be consulted.
    //
    // That cannot be demonstrated from a test — it needs a certificate a real
    // trust store vouches for, which is precisely what nobody can mint on
    // demand. Nor can the behavioural tests above stand in: this fixture is
    // self-signed for 127.0.0.1, so it fails authentication under *any* trust
    // store and the callback runs either way. Deleting the argument breaks
    // nothing they can see.
    //
    // So the property is guarded by reading the source, the way this project
    // already guards what Dart cannot reflect on — and through [_codeOf],
    // because the class doc names this argument in order to explain it. A
    // guard reading the raw file passes on an implementation that dropped it
    // and kept the paragraph. **That was this test, until a mutation run
    // removed the argument and all eight tests still passed.**
    final code = _codeOf(File('lib/nestwatch/pinned_client.dart'));

    expect(code, contains('withTrustedRoots: false'),
        reason: 'an empty trust store is what guarantees the callback runs');
  });

  test('the callback decides, rather than something after it', () async {
    // The failure mode the class doc describes: `badCertificateCallback =>
    // true` paired with a separate check afterwards. By the time that check
    // runs the handshake is complete and the body is sent. The negative
    // control below shows what that costs; this makes the shape itself a
    // failing test rather than a code-review question.
    //
    // **Comments are stripped first, and the first version of this test did
    // not.** `pinned_client.dart` *documents* the dangerous pattern in order
    // to warn about it, so a match against the raw file finds the warning
    // before it finds the code — this failed on a correct implementation, and
    // would have gone on failing for the wrong reason if someone later wrote
    // the fault in. A guard that reads prose as if it were code reports on the
    // wrong thing in both directions.
    final callback = RegExp(r'badCertificateCallback\s*=\s*([^;]*);')
        .firstMatch(_codeOf(File('lib/nestwatch/pinned_client.dart')))
        ?.group(1);

    expect(callback, isNotNull, reason: 'the callback must be assigned');
    expect(callback, contains('_constantTimeEquals'),
        reason: 'the pin comparison is what the callback must answer with');
    expect(callback, isNot(matches(RegExp(r'=>\s*true\b'))),
        reason: 'accepting inside the callback defers the pin past the body');
  });

  test('the comment stripper the two guards above depend on is sufficient',
      () async {
    // `_codeOf` drops line comments and nothing else, so a `/* … */` block
    // quoting the dangerous pattern would survive and put the two guards back
    // where they started — reading prose as code. The file has no block
    // comment today; this is what notices if one arrives.
    final source = File('lib/nestwatch/pinned_client.dart').readAsStringSync();

    expect(source, isNot(contains('/*')),
        reason: '_codeOf only removes // comments');
  });

  group('negative control', () {
    // **This exists to prove the tests above are not vacuous**, and follows
    // the precedent `keystore_queue_test.dart` set: an instrument that has
    // never detected the fault is not known to be able to.
    //
    // `reached` being empty is only evidence of a working pin if a broken pin
    // would have filled it. This shows that it would — and shows it as the
    // literal session cookie arriving at a server that failed the pin.
    test('the pattern the class doc warns about leaks the cookie', () async {
      final failure = await requestWith(_dangerousClientNobodyShouldCopy());

      // It does not even fail. That is the point.
      expect(failure, isNull);
      expect(reached, ['GET /api/usage/today']);
      expect(credentials, [_secret],
          reason: 'checking the pin after connecting sends the cookie first');
    });
  });

  group('a Nestwatch that is asleep rather than off', () {
    /// The fault `connectionTimeout` alone does not catch.
    ///
    /// An *off* machine refuses the connection and fails at once. A sleeping
    /// one can complete the TLS handshake and then never speak — so the
    /// socket is open, the connect phase succeeded, and the future never
    /// completes. This binds a real TLS server that accepts and answers
    /// nothing, because a mock cannot reproduce "connected, then silent".
    ///
    /// It matters beyond Nestwatch: the earned-time push runs inside the same
    /// try block as a StudyGo sync, so before this bound a sleeping PC hung a
    /// sync that had nothing to do with it.
    late HttpServer silent;

    setUp(() async {
      final context = SecurityContext()
        ..useCertificateChainBytes(utf8.encode(certPem))
        ..usePrivateKeyBytes(utf8.encode(keyPem));
      silent = await HttpServer.bindSecure(
          InternetAddress.loopbackIPv4, 0, context);
      // Accept, then never respond. There is deliberately no `close()` here.
      silent.listen((_) {});
    });

    tearDown(() async => silent.close(force: true));

    NestwatchClient sleeping() => NestwatchClient(
          authority: '${InternetAddress.loopbackIPv4.address}:${silent.port}',
          fingerprint: trustedPin,
          sessionCookie: 'nw_session=whatever',
          timeout: const Duration(milliseconds: 200),
        );

    test('a grant gives up instead of hanging', () async {
      await expectLater(
        sleeping()
            .grant(minutes: 25, source: 'studygo', idempotencyKey: 'k-1'),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('reading today back gives up instead of hanging', () async {
      await expectLater(
        sleeping().usageToday(),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('the scope check gives up instead of hanging', () async {
      // The one a parent meets first: it runs while the pairing dialog is
      // open, so before this bound that spinner had no end either.
      await expectLater(
        sleeping().sessionScope(expecting: 'studygo'),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('redeeming a pairing gives up instead of hanging', () async {
      await expectLater(
        sleeping().redeemPairing('tok-1'),
        throwsA(isA<TimeoutException>()),
      );
    });
  });

}

/// The credential a leak would carry. Distinctive so a failure message names
/// it rather than reporting a length.
const _secret = 'nw_session=THIS_MUST_NEVER_REACH_A_SERVER';

/// **Never use this. It is a fault, reproduced on purpose.**
///
/// Trusts every certificate during the handshake, which is what "check the pin
/// afterwards" amounts to. Lives in the test file rather than anywhere near
/// `lib/` so that it cannot be reached by autocomplete from production code.
HttpClient _dangerousClientNobodyShouldCopy() {
  final client = HttpClient();
  client.badCertificateCallback = (_, _, _) => true;
  return client;
}

/// [file]'s source with every comment removed.
///
/// So a guard that asks "what does this code do" cannot be answered by prose
/// about what it must not do. Line comments only, which is all this file has
/// and all `///` documentation is; a block comment would survive, and there is
/// a test below asserting none appears.
String _codeOf(File file) => file
    .readAsLinesSync()
    .where((line) => !line.trimLeft().startsWith('//'))
    .join('\n');

/// The DER bytes of the first certificate in a PEM block.
///
/// `X509Certificate.der` is what the production code hashes, but a
/// `SecurityContext` never hands its certificate back, so the expected pin has
/// to come from the fixture. Deliberately naive: one certificate, no chain,
/// which is all this file has.
List<int> _derOf(String pem) => base64.decode(pem
    .split('-----BEGIN CERTIFICATE-----')[1]
    .split('-----END CERTIFICATE-----')[0]
    .replaceAll(RegExp(r'\s'), ''));
