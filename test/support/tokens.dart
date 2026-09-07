import 'dart:convert';

/// Building session tokens of the shape StudyGo actually issues.
///
/// Shared for the reason [FakeSecureStorage] is shared: this started as two
/// copies, one in `token_info_test.dart` and one in the composition-root
/// tests, and two hand-written models of the same wire format drift apart
/// quietly — the day one of them starts modelling a claim the other does not,
/// the tests disagree about what a token is and neither says so.

/// A JWT with the given payload. The signature is nonsense on purpose:
/// `TokenInfo` does not verify, and a test that supplied a real one would
/// imply it did.
String jwt(Map<String, dynamic> payload) {
  String seg(Map<String, dynamic> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${seg({'alg': 'HS256', 'typ': 'JWT'})}.${seg(payload)}.not-a-signature';
}

/// Shaped like the real captured token: HS256, with these four claims.
///
/// `refresh_token` is present and opaque because the real one is — the claim
/// exists, which is why the app can see that refreshing is *possible*, and
/// the exchange endpoint has still never been observed, which is why it does
/// not try. See `TokenInfo`'s note on spec §3.2.
String realShapedToken(DateTime expiry) => jwt({
      'user': 189369520,
      'exp': expiry.millisecondsSinceEpoch ~/ 1000,
      'refresh_token': 'opaque',
      'can_access_admin_frontend': false,
    });
