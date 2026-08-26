import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/session/token_info.dart';

/// A JWT with the given payload. The signature is nonsense on purpose:
/// [TokenInfo] does not verify, and a test that supplied a real one would
/// imply it did.
String jwt(Map<String, dynamic> payload) {
  String seg(Map<String, dynamic> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${seg({'alg': 'HS256', 'typ': 'JWT'})}.${seg(payload)}.not-a-signature';
}

/// Shaped like the real captured token: HS256, with these four claims.
String realShapedToken(DateTime expiry) => jwt({
      'user': 189369520,
      'exp': expiry.millisecondsSinceEpoch ~/ 1000,
      'refresh_token': 'opaque',
      'can_access_admin_frontend': false,
    });

void main() {
  final now = DateTime.utc(2026, 8, 25, 12);

  group('parsing', () {
    test('reads the expiry from a real-shaped token', () {
      // The captured token expired 2026-09-03T22:08:25Z.
      final expiry = DateTime.utc(2026, 9, 3, 22, 8, 25);
      final info = TokenInfo.parse(realShapedToken(expiry));

      expect(info.isJwt, isTrue);
      expect(info.expiresAt, expiry);
    });

    test('an absent or empty token is unknown, not an exception', () {
      expect(TokenInfo.parse(null).isJwt, isFalse);
      expect(TokenInfo.parse('').isJwt, isFalse);
      expect(TokenInfo.parse(null).expiresAt, isNull);
    });

    test('an opaque non-JWT token is unknown rather than a crash', () {
      // Would mean the shape assumption changed upstream — the app must
      // degrade to "unknown", not fall over.
      expect(TokenInfo.parse('deadbeefcafe').isJwt, isFalse);
    });

    test('three segments that are not base64 are unknown', () {
      expect(TokenInfo.parse('not.valid.jwt!!').isJwt, isFalse);
    });

    test('a JWT with no exp claim parses but states no expiry', () {
      final info = TokenInfo.parse(jwt({'user': 1}));
      expect(info.isJwt, isTrue);
      expect(info.expiresAt, isNull);
    });

    test('tolerates percent-encoding and surrounding quotes', () {
      final expiry = DateTime.utc(2026, 9, 3);
      final raw = realShapedToken(expiry);
      expect(TokenInfo.parse('"$raw"').expiresAt, expiry);
      expect(TokenInfo.parse(Uri.encodeComponent(raw)).expiresAt, expiry);
    });
  });

  group('time remaining', () {
    test('reports days left on a live token', () {
      final info = TokenInfo.parse(realShapedToken(now.add(const Duration(days: 9))));
      expect(info.remainingAt(now), const Duration(days: 9));
      expect(info.isExpiredAt(now), isFalse);
    });

    test('goes negative once expired rather than clamping to zero', () {
      // "expired two days ago" and "expires in a moment" need different
      // words on screen; clamping would erase the difference.
      final info = TokenInfo.parse(realShapedToken(now.subtract(const Duration(days: 2))));
      expect(info.remainingAt(now)!.isNegative, isTrue);
      expect(info.isExpiredAt(now), isTrue);
    });

    test('an unknown token is not reported as expired', () {
      // Absence of evidence must not read as evidence of expiry, or a shape
      // change upstream would send the user to sign in pointlessly.
      expect(TokenInfo.unknown.isExpiredAt(now), isFalse);
    });
  });

  group('needing attention', () {
    test('a token with nine days left does not nag', () {
      final info = TokenInfo.parse(realShapedToken(now.add(const Duration(days: 9))));
      expect(info.needsAttentionAt(now), isFalse);
    });

    test('a token with two days left asks for attention', () {
      final info = TokenInfo.parse(realShapedToken(now.add(const Duration(days: 2))));
      expect(info.needsAttentionAt(now), isTrue);
    });

    test('an already-expired token needs attention', () {
      final info = TokenInfo.parse(realShapedToken(now.subtract(const Duration(days: 1))));
      expect(info.needsAttentionAt(now), isTrue);
    });
  });

  group('describeAt', () {
    test('never contains any part of the token', () {
      final raw = realShapedToken(now.add(const Duration(days: 5)));
      final described = TokenInfo.parse(raw).describeAt(now);
      for (final segment in raw.split('.')) {
        expect(described, isNot(contains(segment)));
      }
    });

    test('says days when there are days, hours when there are hours', () {
      final days = TokenInfo.parse(realShapedToken(now.add(const Duration(days: 5))));
      expect(days.describeAt(now), 'session expires in 5 day(s)');

      final hours = TokenInfo.parse(realShapedToken(now.add(const Duration(hours: 6))));
      expect(hours.describeAt(now), 'session expires in 6 hour(s)');
    });

    test('tells the user what to do once expired', () {
      final info = TokenInfo.parse(realShapedToken(now.subtract(const Duration(days: 2))));
      expect(info.describeAt(now), contains('sign in again'));
    });

    test('degrades honestly when the shape is unrecognised', () {
      expect(TokenInfo.unknown.describeAt(now), 'session state unknown');
    });
  });

  group('describeShapeAt', () {
    final expiry = DateTime.utc(2026, 9, 3, 22, 8, 25);

    test('reports the whole shape of a real-shaped token', () {
      // The line the debug shell prints. Claim names in sorted order, the
      // algorithm, and the expiry with a verdict — the four things that
      // answer "is this 401 really just an expiry?".
      expect(
        TokenInfo.parse(realShapedToken(expiry)).describeShapeAt(now),
        allOf(
          contains('chars'),
          contains('JWT alg=HS256'),
          contains(
            'claims=[can_access_admin_frontend, exp, refresh_token, user]',
          ),
          contains('exp=2026-09-03T22:08:25.000Z valid'),
        ),
      );
    });

    test('never contains any part of the token', () {
      final raw = realShapedToken(expiry);
      final described = TokenInfo.parse(raw).describeShapeAt(now);
      for (final segment in raw.split('.')) {
        expect(described, isNot(contains(segment)));
      }
      // Nor any claim value. `189369520` is the captured `user`.
      expect(described, isNot(contains('189369520')));
      expect(described, isNot(contains('opaque')));
    });

    test('says EXPIRED rather than leaving the reader to subtract', () {
      final dead = realShapedToken(now.subtract(const Duration(days: 2)));
      expect(TokenInfo.parse(dead).describeShapeAt(now), contains('EXPIRED'));
      expect(
        TokenInfo.parse(realShapedToken(expiry)).describeShapeAt(now),
        isNot(contains('EXPIRED')),
      );
    });

    test('a JWT without an exp claim says so', () {
      expect(
        TokenInfo.parse(jwt({'user': 1})).describeShapeAt(now),
        contains('no exp claim'),
      );
    });

    test('an opaque token reports how far parsing got', () {
      expect(
        TokenInfo.parse('deadbeefcafe').describeShapeAt(now),
        allOf(contains('12 chars'), contains('1 dot-segment(s), not a JWT')),
      );
    });

    test('a JSON body where a token was expected is named as one', () {
      // The 401 that started this: StudyGo answered with a JSON error body
      // and the shell needs to say that rather than "not a JWT".
      expect(
        TokenInfo.parse('{"error":"invalid_token"}').describeShapeAt(now),
        contains('looks like JSON'),
      );
    });

    test('three segments that do not decode are told apart from two', () {
      expect(
        TokenInfo.parse('not.valid.jwt').describeShapeAt(now),
        contains('3 segments but not decodable'),
      );
    });

    test('encoding peeled off the token is reported, not hidden', () {
      final raw = realShapedToken(expiry);
      final wrapped = Uri.encodeComponent('"$raw"');
      final described = TokenInfo.parse(wrapped).describeShapeAt(now);
      expect(described, contains('percent-encoded'));
      expect(described, contains('quoted'));
      expect(described, contains('JWT alg=HS256'));
    });

    test('the shell and the app reach the same verdict', () {
      // The reason this moved out of `main.dart`. The shell's own copy kept
      // going with the undecoded string after a percent-decode failure, so
      // it could describe a live JWT while `parse` had returned unknown and
      // the app was reporting "session state unknown".
      const undecodable = '%zz';
      final info = TokenInfo.parse(undecodable);
      expect(info.isJwt, isFalse);
      expect(info.describeShapeAt(now), contains('percent-decode failed'));
      expect(info.describeShapeAt(now), isNot(contains('JWT alg=')));
    });

    test('an absent token describes as nothing at all', () {
      expect(TokenInfo.unknown.describeShapeAt(now), isEmpty);
      expect(TokenInfo.parse(null).describeShapeAt(now), isEmpty);
    });
  });
}
