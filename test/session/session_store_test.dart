import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/session/session_cookies.dart';
import 'package:studygo_tracker/session/session_store.dart';

/// Fakes the platform channel `FlutterSecureStorage` talks to, so
/// `SecureSessionStore` can be exercised without a real OS keystore.
/// `read` always returns [corruptValue]; the other members are no-ops
/// since `load()` is the only thing under test here.
class _CorruptValueStoragePlatform extends FlutterSecureStoragePlatform {
  final String corruptValue;

  _CorruptValueStoragePlatform(this.corruptValue);

  @override
  Future<String?> read({
    required String key,
    required Map<String, String> options,
  }) async =>
      corruptValue;

  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) async {}

  @override
  Future<bool> containsKey({
    required String key,
    required Map<String, String> options,
  }) async =>
      true;

  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) async {}

  @override
  Future<Map<String, String>> readAll({
    required Map<String, String> options,
  }) async =>
      {};

  @override
  Future<void> deleteAll({required Map<String, String> options}) async {}
}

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

  group('SecureSessionStore', () {
    test('load returns null instead of throwing when the stored value '
        'is malformed JSON (fails open)', () async {
      FlutterSecureStoragePlatform.instance =
          _CorruptValueStoragePlatform('not valid json{{{');
      final store = SecureSessionStore(const FlutterSecureStorage());

      expect(await store.load(), isNull);
    });

    test('load returns null instead of throwing when the stored value '
        'is valid JSON of the wrong shape (fails open)', () async {
      FlutterSecureStoragePlatform.instance =
          _CorruptValueStoragePlatform('[1, 2, 3]');
      final store = SecureSessionStore(const FlutterSecureStorage());

      expect(await store.load(), isNull);
    });
  });
}
