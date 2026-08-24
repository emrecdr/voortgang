import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'session_cookies.dart';

abstract class SessionStore {
  Future<void> save(SessionCookies cookies);
  Future<SessionCookies?> load();
  Future<void> clear();
}

/// Non-persistent store. Used in tests, and as a safe fallback if the
/// platform keystore is unavailable.
class InMemorySessionStore implements SessionStore {
  SessionCookies? _held;

  @override
  Future<void> save(SessionCookies cookies) async => _held = cookies;

  @override
  Future<SessionCookies?> load() async => _held;

  @override
  Future<void> clear() async => _held = null;
}

/// Production store. Backed by Keychain on Apple platforms and the
/// Android keystore, so session material is protected by the OS rather
/// than sitting in plain files.
class SecureSessionStore implements SessionStore {
  static const _key = 'studygo_session_v1';
  final FlutterSecureStorage _storage;

  SecureSessionStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<void> save(SessionCookies cookies) =>
      _storage.write(key: _key, value: jsonEncode(cookies.toJson()));

  @override
  Future<SessionCookies?> load() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    return SessionCookies.fromJson(
        jsonDecode(raw) as Map<String, dynamic>);
  }

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
