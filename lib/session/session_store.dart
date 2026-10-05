import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'keystore_queue.dart';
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

  /// macOS uses the *legacy* file-based keychain rather than the modern
  /// data-protection keychain.
  ///
  /// Established empirically on 2026-08-25 by `lib/keystore_probe.dart`,
  /// which tries each configuration and reports which survive a round-trip:
  ///
  /// | app-sandbox | keychain          | result |
  /// |-------------|-------------------|--------|
  /// | true        | data-protection   | -34018 |
  /// | true        | legacy            | -34018 |
  /// | false       | data-protection   | -34018 |
  /// | false       | legacy            | PASS   |
  ///
  /// **Amended 2026-08-26.** That matrix was measured in Debug. A *Release*
  /// build — ad-hoc signed, with `app-sandbox` genuinely embedded and
  /// verified via `codesign -d --entitlements` — passes the same probe
  /// reproducibly on macOS 26.5.1. So the `app-sandbox: true` rows above do
  /// not generalise to the shipped configuration, and the mechanism for the
  /// difference is not established; what is established is that the Release
  /// build persists a session, which is what shipping depends on.
  ///
  /// The legacy-keychain half of the finding still stands and is still
  /// applied below. Treat a future move to a real Developer ID signature as
  /// an untested configuration: proper signing enforces the sandbox
  /// differently from ad-hoc, and this probe should be re-run before
  /// assuming it survives.
  ///
  /// Both conditions were believed required. The data-protection keychain needs an
  /// `application-identifier` entitlement, and the sandbox needs a keychain
  /// access group — both of which require a real Apple Development Team. An
  /// ad-hoc-signed local build reports `TeamIdentifier=not set` and can
  /// satisfy neither without a paid developer account.
  ///
  /// Adding `keychain-access-groups` does NOT help and actively hurts: it is
  /// a restricted entitlement that then demands a provisioning profile,
  /// breaking the build outright.
  ///
  /// The sandbox is therefore disabled for **Debug only** (see
  /// `macos/Runner/DebugProfile.entitlements`); Release stays sandboxed and
  /// would need a real team. The legacy keychain is still OS-protected
  /// storage, just the older mechanism.
  /// Shared with [DatabaseKeyStore], which must use the identical
  /// configuration.
  ///
  /// Public because two things now live in this keychain and a second copy of
  /// these options would be a second representation of a finding that took a
  /// probe matrix to establish. If they ever disagreed the symptom would be
  /// the worst kind: one of them silently failing to read back a value that
  /// is there, which for the database key means an unreadable store.
  static const macOptions =
      MacOsOptions(usesDataProtectionKeychain: false);

  /// Android must never delete an entry it could not read.
  ///
  /// `flutter_secure_storage` 10.3.1 defaults `resetOnError` to true, and
  /// with it on a read that throws deletes the entry and answers null —
  /// `FlutterSecureStorage.java`, `read` → `handleStorageError` — while any
  /// other exception in a call wipes every entry and answers "Data has been
  /// reset" (`FlutterSecureStoragePlugin.java`). For the session that costs a
  /// sign-in. For the database key `loadOrCreate` takes the null for a first
  /// run and mints a new key, and a store encrypted under the old one can
  /// never be opened again: a keystore that was only busy for a moment would
  /// cost the whole history.
  ///
  /// **Every call in all three stores passes this, not just the database
  /// key's.** The plugin keeps one storage object per preferences file and
  /// takes its configuration from the first call a process makes
  /// (`initialize` returns early once set up), so whichever store is asked
  /// first decides for the others. `keystore_options_test.dart` drives every
  /// call of each store.
  ///
  /// Where entries live does not depend on this flag, so existing installs
  /// keep what they have. The price is that a key store which is truly broken
  /// now says so instead of quietly starting over; the way out is the
  /// parent's own "Delete the local copy and start again", which asks the
  /// plugin to rebuild — see [DatabaseKeyStore.forget].
  static const androidOptions = AndroidOptions(resetOnError: false);

  /// **iOS deliberately gets no options at all, and that is the safe choice.**
  ///
  /// `usesDataProtectionKeychain` is a macOS key and is ignored on iOS, where
  /// the data-protection keychain is the only one there is. Nothing else here
  /// needs saying — so nothing is said, and both this store and
  /// [DatabaseKeyStore] omit `iOptions`, which means every call on both of
  /// them uses `IOSOptions.defaultOptions` for reads and for writes alike.
  ///
  /// That symmetry is the whole point, and it is why adding an explicit
  /// `iOptions` here would be a change to make very carefully or not at all.
  /// The 2026-09-08 audit proposed pinning `kSecAttrAccessible` to
  /// `unlocked_this_device` and it was withdrawn on inspection:
  /// `FlutterSecureStorage`'s `baseQuery` puts the accessibility level into
  /// the **read** query as well as the write, so a value stored under one
  /// level and looked for under another is simply a miss. For the session
  /// that costs a re-login. For the database key `loadOrCreate` would then
  /// mint a *new* one, and the store encrypted under the old key can never be
  /// opened again. A safe change needs read-with-old-then-write-with-new, and
  /// nothing has needed it yet.

  static const _macOptions = macOptions;

  SecureSessionStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  /// Every call here goes through [KeystoreQueue]. See its doc: two
  /// overlapping keystore operations deadlock on Android, and this store and
  /// [DatabaseKeyStore] are the two that used to meet.
  @override
  Future<void> save(SessionCookies cookies) => KeystoreQueue.run(() =>
      _storage.write(
        key: _key,
        value: jsonEncode(cookies.toJson()),
        aOptions: androidOptions,
        mOptions: _macOptions,
      ));

  @override
  Future<SessionCookies?> load() async {
    final raw = await KeystoreQueue.run(
        () => _storage.read(
            key: _key, aOptions: androidOptions, mOptions: _macOptions));
    if (raw == null) return null;
    try {
      return SessionCookies.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } on FormatException {
      // Malformed JSON (e.g. truncated by a partial write). Fail open:
      // callers such as HomePage.initState have no recovery path for a
      // thrown exception here, so treat a corrupt value the same as no
      // value at all and force a fresh login instead of crashing on launch.
      return null;
    } on TypeError {
      // Decoded to valid JSON of the wrong shape (e.g. a JSON array or a
      // map missing the expected 'values' key), so the cast above fails.
      // Same reasoning as above: fail open rather than crash on launch.
      return null;
    }
  }

  @override
  Future<void> clear() async {
    // Deleting a key that was never written raises -34018 on macOS rather
    // than succeeding quietly, so "Clear session" would error out whenever
    // there was nothing to clear. Check first: a no-op clear is a success,
    // not a failure. Verified by lib/keystore_probe.dart, where a pre-clean
    // delete was the only failing call in an otherwise passing round-trip.
    final existing = await KeystoreQueue.run(
        () => _storage.read(
            key: _key, aOptions: androidOptions, mOptions: _macOptions));
    if (existing == null) return;
    await KeystoreQueue.run(
        () => _storage.delete(
            key: _key, aOptions: androidOptions, mOptions: _macOptions));
  }
}
