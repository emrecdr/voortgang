import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../session/keystore_queue.dart';
import '../session/session_store.dart';

/// The key the snapshot store is encrypted with.
///
/// **What this protects, and what it does not.** The store holds the child's
/// name, his subjects, his timetable and every answer he has typed — twice
/// over, since `ParsedEvents.payload` carries what the parser derived and
/// `Snapshots.raw` still carries the body it came from. Until now all of that
/// sat in a plain file under the application-support directory, readable by
/// anything running as the user. Encrypting it moves the threat model from
/// "can read the file" to "can unlock the device", which is the honest limit:
/// a key held by the OS keystore is available to this app whenever the user
/// is logged in, so this defends against a stolen disk, a backup, a synced
/// folder or another process reading the file — not against someone at the
/// unlocked machine.
///
/// **Why it lives beside the session.** The keystore already holds the
/// StudyGo token, which is the more dangerous secret of the two: it grants
/// access to the live account, where this only decrypts a local copy of what
/// that account already showed. Putting the database key somewhere weaker
/// than the token would be theatre, and somewhere stronger does not exist on
/// these platforms. The macOS options are shared with
/// [SecureSessionStore.macOptions] rather than restated, because a keychain
/// configuration that disagreed between the two would fail by silently not
/// finding a value that is there.
///
/// **The risk this introduces, stated plainly.** Losing the keystore entry
/// used to cost a re-login. It now also costs the history, because there is
/// deliberately no second copy of the key and no recovery phrase — either
/// would be a way in that is weaker than the keystore, which is the entire
/// thing being relied on. Recovery is a re-sync, and a re-sync gets most of
/// it back but not all: `Observations` records that a topic was *unchanged*
/// at a given moment, and no future request can re-establish that.
class DatabaseKeyStore {
  /// Versioned like the session's key, and for the same reason: if the format
  /// of what is stored here ever changes, a v2 must be able to tell that what
  /// it found was written by a v1 rather than decrypt it wrongly.
  static const _storageKey = 'voortgang_db_key_v1';

  /// 256 bits, hex-encoded.
  ///
  /// The size is what SQLite3MultipleCiphers' default cipher takes; hex is
  /// how it is handed over. See [DatabaseKeyStore.load] on why the encoding
  /// is decided here rather than at the pragma.
  static const int _bytes = 32;

  final FlutterSecureStorage _storage;
  final Random _random;

  DatabaseKeyStore({
    FlutterSecureStorage? storage,

    /// Injectable so a test can be deterministic. Production takes
    /// [Random.secure], which is the platform CSPRNG — `Random()` is a
    /// pseudo-random generator seeded from the clock, and a database key
    /// drawn from it would be guessable from the file's creation time.
    Random? random,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _random = random ?? Random.secure();

  /// The stored key, generating and storing one on first use.
  ///
  /// Returns hex rather than raw bytes because the only consumer hands it
  /// straight to `pragma hexkey`, and hex is the form in which that cannot go
  /// wrong: every character is `[0-9a-f]`, so there is no quote, backslash or
  /// NUL that could terminate the statement early or change its meaning.
  /// Passing a passphrase through `pragma key = '...'` would put an
  /// attacker-influenced-shaped string into SQL, and while nothing here is
  /// attacker-influenced, "nothing builds SQL by concatenation" is a cheaper
  /// rule to keep than an argument about which strings are safe.
  Future<String> loadOrCreate() async {
    final existing = await KeystoreQueue.run(() => _storage.read(
          key: _storageKey,
          aOptions: SecureSessionStore.androidOptions,
          mOptions: SecureSessionStore.macOptions,
        ));
    // Length-checked, not just null-checked. A truncated or empty value would
    // otherwise be handed to `pragma hexkey` as a valid-looking short key,
    // and the store would open under a *different* key than it was written
    // with — which presents as an empty database rather than as an error.
    if (existing != null && existing.length == _bytes * 2) return existing;

    final generated = _generate();
    await KeystoreQueue.run(() => _storage.write(
          key: _storageKey,
          value: generated,
          aOptions: SecureSessionStore.androidOptions,
          mOptions: SecureSessionStore.macOptions,
        ));

    // **Read it back, and refuse to return a key that did not persist.**
    //
    // This is the one failure in the whole feature that destroys data rather
    // than reporting a problem. If `write` completes without storing — which
    // is not hypothetical on this platform; `SecureSessionStore.clear`
    // documents the macOS keychain raising -34018 where it should quietly
    // succeed — then the caller encrypts the store with a key that no longer
    // exists anywhere. The next launch generates a *different* key, and the
    // history is gone with no way back.
    //
    // Exercised rather than assumed: against a keystore whose writes silently
    // do nothing, the previous version of this method returned a valid-looking
    // 64-character key and a different one on the following call.
    //
    // Throwing is the right failure. It propagates to `_openDatabase`, which
    // reports that the store could not be opened and leaves the database
    // *unencrypted and intact* — the migration never runs, because it is never
    // handed a key.
    final persisted = await KeystoreQueue.run(() => _storage.read(
          key: _storageKey,
          aOptions: SecureSessionStore.androidOptions,
          mOptions: SecureSessionStore.macOptions,
        ));
    if (persisted != generated) {
      throw StateError(
        'the database key did not survive being written to the keystore, so '
        'encrypting the store with it would make the store unreadable',
      );
    }
    return generated;
  }

  /// Whether a key has already been stored.
  ///
  /// Distinct from `loadOrCreate` because the migration needs to know whether
  /// this is a first run without causing one: asking "is there a key" must
  /// not be the act that creates it.
  Future<bool> exists() async {
    final existing = await KeystoreQueue.run(() => _storage.read(
          key: _storageKey,
          aOptions: SecureSessionStore.androidOptions,
          mOptions: SecureSessionStore.macOptions,
        ));
    return existing != null && existing.length == _bytes * 2;
  }

  /// Forgets the stored key, so the next [loadOrCreate] makes a new one.
  ///
  /// For one moment only: the parent has confirmed "Delete the local copy and
  /// start again" on the screen that says the key could not be read. Without
  /// this the key that failed is still there, the next open fails on it
  /// again, and the button the screen offers goes round in a circle.
  ///
  /// Read before deleting, for the reason [SecureSessionStore.clear] gives:
  /// deleting an absent key raises `-34018` on macOS.
  ///
  /// **The fallback wipes everything this app keeps in the key store, and
  /// asks the plugin to rebuild.** An Android key store whose own encryption
  /// cannot start answers every call with an error, this delete included; the
  /// plugin can recover only when a call allows it to reset
  /// (`handleKeyMismatch` → `deleteAllDataAndKeys` in its Java source). That is
  /// exactly what [SecureSessionStore.androidOptions] forbids everywhere else,
  /// and exactly what the parent just asked for here. The StudyGo session and
  /// the Nestwatch cookie go with it, so the app asks for a sign-in again —
  /// read from the plugin's source, not exercised on a device.
  Future<void> forget() async {
    try {
      final existing = await KeystoreQueue.run(() => _storage.read(
            key: _storageKey,
            aOptions: SecureSessionStore.androidOptions,
            mOptions: SecureSessionStore.macOptions,
          ));
      if (existing == null) return;
      await KeystoreQueue.run(() => _storage.delete(
            key: _storageKey,
            aOptions: SecureSessionStore.androidOptions,
            mOptions: SecureSessionStore.macOptions,
          ));
    } catch (_) {
      await KeystoreQueue.run(() => _storage.deleteAll(
            aOptions:
                SecureSessionStore.androidOptions.copyWith(resetOnError: true),
            mOptions: SecureSessionStore.macOptions,
          ));
    }
  }

  String _generate() {
    final bytes = Uint8List(_bytes);
    for (var i = 0; i < _bytes; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return [
      for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0'),
    ].join();
  }
}
