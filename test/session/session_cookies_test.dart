import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/session/session_cookies.dart';

void main() {
  group('immutability is a property, not a promise', () {
    test('a caller keeping its own handle cannot change the session', () {
      // The doc said "immutable snapshot" from the first commit; the map was
      // stored by reference, so this test would have passed before the copy
      // was added, and passing was the bug.
      final caller = {'_session': 'original'};
      final cookies = SessionCookies(caller);

      caller['_session'] = 'swapped';
      caller['injected'] = 'extra';

      expect(cookies.values['_session'], 'original');
      expect(cookies.names, ['_session']);
      expect(cookies.toHeaderValue(), '_session=original');
    });

    test('the exposed map refuses writes rather than dropping them', () {
      final cookies = SessionCookies({'_session': 'abc'});
      // Not `isEmpty`-style silence: a caller that thinks it edited the
      // session should find out, and an UnmodifiableMapView throws.
      expect(() => cookies.values['x'] = 'y', throwsUnsupportedError);
      expect(() => cookies.values.remove('_session'), throwsUnsupportedError);
      expect(cookies.values, {'_session': 'abc'});
    });

    test('fromJson does not alias the map it was decoded from', () {
      final decoded = {'values': {'_session': 'abc'}};
      final cookies = SessionCookies.fromJson(decoded);
      (decoded['values'] as Map)['_session'] = 'swapped';
      expect(cookies.values['_session'], 'abc');
    });
  });

  group('SessionCookies', () {
    test('empty session has no cookies', () {
      expect(SessionCookies.empty().isEmpty, isTrue);
      expect(SessionCookies.empty().toHeaderValue(), '');
    });

    test('formats a single cookie as a Cookie header value', () {
      final s = SessionCookies({'_session': 'abc123'});
      expect(s.toHeaderValue(), '_session=abc123');
    });

    test('joins multiple cookies with "; " in insertion order', () {
      final s = SessionCookies({'a': '1', 'b': '2', 'c': '3'});
      expect(s.toHeaderValue(), 'a=1; b=2; c=3');
    });

    test('hasAny is true when at least one named cookie is present', () {
      final s = SessionCookies({'_studygo_session': 'x', 'other': 'y'});
      expect(s.hasAny(['_studygo_session', '_session']), isTrue);
      expect(s.hasAny(['nope', 'missing']), isFalse);
    });

    test('names exposes cookie names without values', () {
      final s = SessionCookies({'a': 'secret', 'b': 'secret2'});
      expect(s.names, ['a', 'b']);
    });

    test('round-trips through JSON', () {
      final original = SessionCookies({'a': '1', 'b': '2'});
      final restored = SessionCookies.fromJson(original.toJson());
      expect(restored.toHeaderValue(), original.toHeaderValue());
    });

    test('toString does not leak cookie values', () {
      final s = SessionCookies({'_session': 'SUPERSECRET'});
      expect(s.toString(), isNot(contains('SUPERSECRET')));
      expect(s.toString(), contains('_session'));
    });
  });
}
