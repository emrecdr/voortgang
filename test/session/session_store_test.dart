import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/session/session_cookies.dart';
import 'package:studygo_tracker/session/session_store.dart';

void main() {
  group('InMemorySessionStore', () {
    test('load returns null before anything is saved', () async {
      final store = InMemorySessionStore();
      expect(await store.load(), isNull);
    });

    test('load returns what was saved', () async {
      final store = InMemorySessionStore();
      await store.save(const SessionCookies({'_session': 'abc'}));
      final loaded = await store.load();
      expect(loaded!.toHeaderValue(), '_session=abc');
    });

    test('clear removes the stored session', () async {
      final store = InMemorySessionStore();
      await store.save(const SessionCookies({'_session': 'abc'}));
      await store.clear();
      expect(await store.load(), isNull);
    });

    test('save overwrites a previous session', () async {
      final store = InMemorySessionStore();
      await store.save(const SessionCookies({'a': '1'}));
      await store.save(const SessionCookies({'b': '2'}));
      expect((await store.load())!.toHeaderValue(), 'b=2');
    });
  });
}
