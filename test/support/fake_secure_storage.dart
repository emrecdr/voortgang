import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// An in-memory [FlutterSecureStorage], backed by a plain map.
///
/// Shared because there were two of these — one here-ish in the encryption
/// tests and one in the Nestwatch dialog tests — written independently and
/// identical apart from this one overriding `delete`. Two hand-written fakes
/// of the same platform channel drift apart quietly: the day one of them
/// starts modelling a keychain behaviour the other does not, the tests
/// disagree about what the platform does and neither says so.
///
/// Every method the app does not call throws through [noSuchMethod] rather
/// than returning a plausible default, so a test that starts depending on new
/// keychain behaviour fails loudly instead of passing against a fiction.
class FakeSecureStorage implements FlutterSecureStorage {
  FakeSecureStorage(this._backing);

  final Map<String, String> _backing;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      _backing[key];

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
    _backing.remove(key);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}
