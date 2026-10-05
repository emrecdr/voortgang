import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../session/keystore_queue.dart';
import '../session/session_store.dart';

/// The Nestwatch session cookie, in the keychain beside the StudyGo session
/// and the database key.
///
/// It is a bearer credential — replaying it drives the parent dashboard — so
/// it belongs in OS-protected storage, not in the preferences row where the
/// pairing *address* and pin live. The address is on every LAN packet; the
/// cookie is the secret the pairing produced.
///
/// Reuses [SecureSessionStore.macOptions] rather than declaring its own,
/// because a second spelling of that hard-won configuration is exactly the
/// kind of drift whose symptom is a value that writes but never reads back.
/// And every call goes through [KeystoreQueue] for the same reason the other
/// two stores do: overlapping keystore operations deadlock on Android, and
/// this is now a third caller in that isolate.
final class NestwatchSessionStore {
  static const _key = 'nestwatch_session_v1';
  final FlutterSecureStorage _storage;

  NestwatchSessionStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  /// The stored `name=value` cookie header, or null before pairing.
  Future<String?> load() => KeystoreQueue.run(
        () => _storage.read(
          key: _key,
          aOptions: SecureSessionStore.androidOptions,
          mOptions: SecureSessionStore.macOptions,
        ),
      );

  /// Stores the cookie a pairing produced.
  Future<void> save(String cookie) => KeystoreQueue.run(
        () => _storage.write(
          key: _key,
          value: cookie,
          aOptions: SecureSessionStore.androidOptions,
          mOptions: SecureSessionStore.macOptions,
        ),
      );

  /// Forgets the cookie — used when the household unpairs.
  ///
  /// Reads before deleting for the same reason [SecureSessionStore.clear]
  /// does: deleting an absent key raises `-34018` on macOS, so a no-op clear
  /// would error instead of succeeding.
  Future<void> clear() async {
    final existing = await KeystoreQueue.run(
      () => _storage.read(
        key: _key,
        aOptions: SecureSessionStore.androidOptions,
        mOptions: SecureSessionStore.macOptions,
      ),
    );
    if (existing == null) return;
    await KeystoreQueue.run(
      () => _storage.delete(
        key: _key,
        aOptions: SecureSessionStore.androidOptions,
        mOptions: SecureSessionStore.macOptions,
      ),
    );
  }
}
