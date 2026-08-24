import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/session/session_cookies.dart';

void main() {
  group('SessionCookies', () {
    test('empty session has no cookies', () {
      expect(SessionCookies.empty().isEmpty, isTrue);
      expect(SessionCookies.empty().toHeaderValue(), '');
    });

    test('formats a single cookie as a Cookie header value', () {
      const s = SessionCookies({'_session': 'abc123'});
      expect(s.toHeaderValue(), '_session=abc123');
    });

    test('joins multiple cookies with "; " in insertion order', () {
      const s = SessionCookies({'a': '1', 'b': '2', 'c': '3'});
      expect(s.toHeaderValue(), 'a=1; b=2; c=3');
    });

    test('hasAny is true when at least one named cookie is present', () {
      const s = SessionCookies({'_studygo_session': 'x', 'other': 'y'});
      expect(s.hasAny(['_studygo_session', '_session']), isTrue);
      expect(s.hasAny(['nope', 'missing']), isFalse);
    });

    test('names exposes cookie names without values', () {
      const s = SessionCookies({'a': 'secret', 'b': 'secret2'});
      expect(s.names, ['a', 'b']);
    });

    test('round-trips through JSON', () {
      const original = SessionCookies({'a': '1', 'b': '2'});
      final restored = SessionCookies.fromJson(original.toJson());
      expect(restored.toHeaderValue(), original.toHeaderValue());
    });

    test('toString does not leak cookie values', () {
      const s = SessionCookies({'_session': 'SUPERSECRET'});
      expect(s.toString(), isNot(contains('SUPERSECRET')));
      expect(s.toString(), contains('_session'));
    });
  });
}
