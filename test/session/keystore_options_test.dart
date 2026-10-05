import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/nestwatch/nestwatch_session_store.dart';
import 'package:voortgang/session/session_cookies.dart';
import 'package:voortgang/session/session_store.dart';
import 'package:voortgang/store/database_key.dart';

/// Every keystore call states both platforms' options, and Android's says
/// never to delete what it cannot read.
///
/// **Every call, from all three stores, because the plugin keeps the first.**
/// `flutter_secure_storage` 10.3.1 holds one storage object per preferences
/// file on Android and takes its configuration from the first call a process
/// makes (`FlutterSecureStorage.initialize` returns early once it is set up).
/// One call without the option, from any of the three stores, decides
/// `resetOnError` for all of them — and with it on, a read that throws deletes
/// the entry and answers null, which `DatabaseKeyStore.loadOrCreate` takes for
/// a first run.
void main() {
  test('Android is told never to delete what it cannot read', () {
    expect(SecureSessionStore.androidOptions.toMap()['resetOnError'], 'false');
  });

  group("every call carries both platforms' options", () {
    late _RecordingStorage storage;
    setUp(() => storage = _RecordingStorage());

    void expectEveryCallConfigured() {
      expect(storage.calls, isNotEmpty);
      for (final call in storage.calls) {
        expect(call.aOptions, same(SecureSessionStore.androidOptions),
            reason: '${call.method} without the Android options');
        expect(call.mOptions, same(SecureSessionStore.macOptions),
            reason: '${call.method} without the macOS options');
      }
    }

    test('the StudyGo session', () async {
      final store = SecureSessionStore(storage);
      await store.save(SessionCookies({'token': 'value'}));
      await store.load();
      await store.clear();
      expectEveryCallConfigured();
    });

    test('the database key', () async {
      final keys = DatabaseKeyStore(storage: storage);
      await keys.loadOrCreate();
      await keys.exists();
      await keys.forget();
      expectEveryCallConfigured();
    });

    test('the Nestwatch cookie', () async {
      final store = NestwatchSessionStore(storage);
      await store.save('nw=cookie');
      await store.load();
      await store.clear();
      expectEveryCallConfigured();
    });
  });

  group('forgetting the database key', () {
    test('removes the key and nothing else when it can be read', () async {
      final storage = _RecordingStorage();
      final keys = DatabaseKeyStore(storage: storage);
      await keys.loadOrCreate();
      await SecureSessionStore(storage).save(SessionCookies({'token': 'v'}));

      await keys.forget();

      expect(await keys.exists(), isFalse);
      expect(await SecureSessionStore(storage).load(), isNotNull,
          reason: 'a key that could be read is removed on its own');
      expect(storage.calls.map((c) => c.method), isNot(contains('deleteAll')));
    });

    test("falls back to the plugin's own reset when nothing can be read",
        () async {
      // A key store whose own encryption cannot start answers every call
      // with an error, delete included. The plugin can rebuild itself, but
      // only when a call allows it to wipe what it holds.
      final storage = _RecordingStorage(failing: true);

      await DatabaseKeyStore(storage: storage).forget();

      final reset = storage.calls.singleWhere((c) => c.method == 'deleteAll');
      expect(reset.aOptions?.toMap()['resetOnError'], 'true');
      expect(reset.mOptions, same(SecureSessionStore.macOptions));
    });
  });
}

typedef _Call = ({String method, AndroidOptions? aOptions, AppleOptions? mOptions});

/// An in-memory keystore that remembers the options each call came with.
///
/// [failing] answers every read, write and single delete with the
/// `PlatformException` a broken Android key store raises; `deleteAll` still
/// works, as the plugin's own reset does.
class _RecordingStorage implements FlutterSecureStorage {
  _RecordingStorage({this.failing = false});

  final bool failing;
  final Map<String, String> _backing = {};
  final List<_Call> calls = [];

  void _record(String method, AndroidOptions? a, AppleOptions? m) {
    calls.add((method: method, aOptions: a, mOptions: m));
    if (failing && method != 'deleteAll') {
      throw PlatformException(code: 'Exception encountered');
    }
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _record('read', aOptions, mOptions);
    return _backing[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _record('write', aOptions, mOptions);
    if (value == null) {
      _backing.remove(key);
    } else {
      _backing[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _record('delete', aOptions, mOptions);
    _backing.remove(key);
  }

  @override
  Future<void> deleteAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _record('deleteAll', aOptions, mOptions);
    _backing.clear();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}
