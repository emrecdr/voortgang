import 'dart:io';
import 'dart:isolate';

import 'package:sqlite3/sqlite3.dart';

import 'database.dart' show AppDatabase, StoreFromNewerVersion;
import 'database_encryption.dart';
import 'database_sidecars.dart';

/// Making a copy of the store that survives this device, and putting one back.
///
/// **The store is the one thing here that cannot be re-fetched.**
/// `database.dart` says so about the file and `database_key.dart` says so
/// about the key: there is deliberately no second copy of the key and no
/// recovery phrase, because either would be a way in weaker than the keystore
/// that everything else relies on. The consequence is stated there too —
/// losing the keystore entry now costs the history, not just a re-login.
///
/// A re-sync gets most of it back and not all. `Observations` records that a
/// topic was *unchanged* at a given moment, and no future request can
/// re-establish that: it is knowledge that only existed because the app asked
/// at the time. So a new phone, a factory reset, a keystore fault — or
/// changing the Android signing key, which forces an uninstall — each end a
/// history that no amount of asking StudyGo can rebuild.
///
/// This closes that, and closes it without weakening the keystore: the copy
/// is encrypted under a passphrase the parent types, which is never stored
/// anywhere. Forgetting it costs the backup and nothing else.
///
/// **Every step was verified against the real library before it was written
/// here**, because the important properties are the library's rather than
/// this file's:
///
/// - `vacuum into` from an encrypted source writes a target encrypted under
///   the *same* key. The copy is never plaintext on disk, not even for the
///   instant between writing it and re-keying it. That was the design
///   question — a snapshot that landed in the clear and was encrypted
///   afterwards would put a child's answers on the filesystem every time a
///   parent pressed Back up.
/// - `pragma rekey` with text runs it through the cipher's own PBKDF2, so the
///   passphrase needs no key derivation written here, which is the kind of
///   code that is wrong quietly. A hex key goes through that PBKDF2 too —
///   measured 2026-09-28, and the reason `_adoptAt` resets its rounds.
/// - After re-keying, the device key no longer opens the copy, and a wrong
///   passphrase is refused rather than returning rubbish.
class StoreBackup {
  StoreBackup._();

  /// The file extension a backup is written with.
  ///
  /// Its own extension rather than `.sqlite`, because the two are not
  /// interchangeable and the difference is invisible: both are encrypted
  /// SQLite, and only one of them opens with the key on this device. A parent
  /// picking a file to restore should not be offered the live store.
  static const String extension = 'voortgang-backup';

  /// PBKDF2 rounds for a backup's passphrase.
  ///
  /// **The backup is the one file meant to leave the device**, so it can be
  /// attacked offline — from a mail folder, a cloud drive — behind a
  /// passphrase that may be eight characters. The cipher derives its key
  /// with PBKDF2-HMAC-SHA256, and on 2026-09-28 its default was measured at
  /// 64,007 rounds (sqlite3mc 2.5.0). OWASP's figure for that function is
  /// 600,000. It costs about a quarter of a second to write and three
  /// quarters to open on a Mac: nothing, for something done twice a year.
  static const int kdfIterations = 600000;

  /// What every backup written before 2026-09-29 was keyed with: the
  /// library's default then.
  ///
  /// Written out rather than read from the library, because it is a fact
  /// about files that already exist on parents' drives — if a later sqlite3mc
  /// changes its default, those files do not change with it.
  static const int legacyKdfIterations = 64007;

  /// The stretchings a backup can have been written with, today's first.
  /// Every check of a passphrase goes through this one list, so the dialog's
  /// check and the restore cannot disagree about whether a file opens.
  static const _stretchings = [kdfIterations, legacyKdfIterations];

  /// Writes a passphrase-encrypted snapshot of [store] to [destination].
  ///
  /// [deviceKey] is hex, as `DatabaseKeyStore` produces it. [passphrase] is
  /// whatever the parent typed.
  ///
  /// Safe to call while the app is using the store. `vacuum into` takes a
  /// consistent snapshot through a normal reader, so nothing here checkpoints
  /// the write-ahead log or disturbs the live connection — which is the whole
  /// reason it is used rather than the copy-and-rekey that
  /// `DatabaseEncryption.encryptInPlace` does at startup, where it is the only
  /// thing open.
  ///
  /// Made beside [destination] and moved onto it once it has been verified, so
  /// a second backup that fails leaves the one made earlier that day.
  ///
  /// Throws if the snapshot could not be made or verified, having removed the
  /// partial file. A caller that catches this has lost nothing.
  static void write({
    required File store,
    required String deviceKey,
    required String passphrase,
    required File destination,
  }) {
    if (passphrase.isEmpty) {
      throw ArgumentError.value(passphrase, 'passphrase', 'must not be empty');
    }
    final part = File('${destination.path}.part');
    // `vacuum into` refuses to overwrite, and an app that was stopped half way
    // leaves one.
    if (part.existsSync()) part.deleteSync();
    destination.parent.createSync(recursive: true);

    try {
      final live = sqlite3.open(store.path);
      try {
        live.execute("pragma hexkey = '${_escape(deviceKey)}';");
        live.execute("vacuum into '${_escape(part.path)}';");
      } finally {
        live.close();
      }

      // The copy arrives under the device key and is re-keyed in place. It is
      // encrypted at every instant in between.
      final copy = sqlite3.open(part.path);
      try {
        copy.execute("pragma hexkey = '${_escape(deviceKey)}';");
        // After the device key is in and before the passphrase replaces it:
        // the setting applies to the next derivation, and the device key has
        // already been derived at the default it was written with.
        copy.execute('pragma kdf_iter = $kdfIterations;');
        copy.execute("pragma rekey = '${_escape(passphrase)}';");
      } finally {
        copy.close();
      }

      verifyDatabase(part, _keyedBy(passphrase, kdfIterations),
          subject: 'backup');
      part.renameSync(destination.path);
    } catch (_) {
      // A half-written backup is worse than none: it is a file a parent would
      // keep, believing it is a copy of their history.
      if (part.existsSync()) part.deleteSync();
      rethrow;
    }
  }

  /// Re-keys [backup] from [passphrase] to [deviceKey] in place, ready to
  /// become the store — trying the stretching backups are written with now,
  /// then the one earlier backups were.
  ///
  /// Works on the file it is given, so callers hand it a copy rather than the
  /// parent's only backup — see `StoreBackup.restoreInto`.
  ///
  /// Throws [BackupPassphraseRejected] when the passphrase does not open it,
  /// which is by far the likeliest failure and the one a parent can act on, and
  /// [BackupDamaged] when it does and the rest of the file cannot be read. Told
  /// apart here rather than at the screen, because only this layer can see the
  /// difference.
  static void _adopt(File backup, String passphrase, String deviceKey) {
    // A wrong passphrase and an older backup look identical from here — both
    // fail to decipher — so the next stretching is what tells them apart. It
    // costs one more derivation, on a rejection only.
    for (final iterations in _stretchings) {
      try {
        _adoptAt(backup, passphrase, deviceKey, iterations);
        return;
      } on BackupPassphraseRejected {
        continue;
      }
    }
    throw const BackupPassphraseRejected();
  }

  static void _adoptAt(
      File backup, String passphrase, String deviceKey, int iterations) {
    final db = sqlite3.open(backup.path);
    try {
      db.execute(_keyedBy(passphrase, iterations));
      // `integrity_check` before anything is rewritten. sqlite opens a
      // wrongly-keyed file without complaint and fails later, on the first
      // page it has to decipher — which without this would be somewhere in
      // the middle of the re-key, on the parent's data.
      final result = db.select('pragma integrity_check;');
      final verdict = result.isEmpty ? 'no result' : result.first.values.first;
      if (verdict != 'ok') throw const BackupDamaged();
      // **Back to the library's own default before the device key goes in.**
      // The setting does not stay with the passphrase: measured on
      // 2026-09-28, a hex key is derived through it too, so re-keying here at
      // 600,000 wrote a store the app — which opens the device store at the
      // default — could not read. The first restore of a stretched backup
      // would have replaced a household's history with a file nothing opens.
      // Read from the library rather than written out, because "whatever the
      // device store is opened with" is the only correct answer.
      db.execute('pragma kdf_iter = ${_defaultKdfIterations()};');
      db.execute("pragma hexrekey = '${_escape(deviceKey)}';");
    } on SqliteException catch (e) {
      // Never re-thrown as itself: an exception message from sqlite can quote a
      // statement parameter, and the statement here contains the passphrase.
      throw switch (e.resultCode) {
        SqlError.SQLITE_NOTADB => const BackupPassphraseRejected(),
        SqlError.SQLITE_CORRUPT => const BackupDamaged(),
        final code => StateError('sqlite answered $code'),
      };
    } finally {
      db.close();
    }
  }

  /// Restores [backup] over [store], leaving the backup file untouched.
  ///
  /// The caller must have closed the database first — this replaces the file
  /// underneath it.
  ///
  /// Ordered so that no step destroys anything until the next one is known to
  /// work. The backup is copied to a scratch file and re-keyed *there*; only a
  /// scratch file that verifies under the device key is moved over the store,
  /// and the store it replaces is kept beside it until that move has happened.
  /// A failure at any point leaves both the existing store and the parent's
  /// backup exactly as they were.
  static void restoreInto({
    required File backup,
    required File store,
    required String passphrase,
    required String deviceKey,
  }) {
    final scratch = File('${store.path}.restoring');
    final previous = File('${store.path}.replaced');
    if (scratch.existsSync()) scratch.deleteSync();
    if (previous.existsSync()) previous.deleteSync();

    try {
      backup.copySync(scratch.path);
      _adopt(scratch, passphrase, deviceKey);
      final keyed = "pragma hexkey = '${_escape(deviceKey)}';";
      verifyDatabase(scratch, keyed, subject: 'restored store');
      // Asked before the swap: in place, it would be a store this build cannot
      // open where one it could open had been.
      if (_schemaOf(scratch, keyed) > AppDatabase.currentSchema) {
        throw const StoreFromNewerVersion();
      }

      // The swap. The old store is moved aside rather than deleted, so the
      // window in which neither file is in place is a rename rather than a
      // copy.
      if (store.existsSync()) store.renameSync(previous.path);
      scratch.renameSync(store.path);
      // Sidecars belong to the file that was just replaced and describe pages
      // that no longer exist. Left behind, they are read as this database's
      // log on the next open.
      for (final suffix in databaseSidecarSuffixes) {
        final sidecar = File('${store.path}$suffix');
        if (sidecar.existsSync()) sidecar.deleteSync();
      }
      if (previous.existsSync()) previous.deleteSync();
    } catch (_) {
      if (scratch.existsSync()) scratch.deleteSync();
      // Put the old store back if the swap got as far as moving it.
      if (previous.existsSync() && !store.existsSync()) {
        previous.renameSync(store.path);
      }
      rethrow;
    }
  }

  /// Whether [passphrase] opens [backup], at the stretching backups are
  /// written with now or at the one earlier backups were.
  ///
  /// The check the restore dialog runs before anything is touched, so a
  /// wrong passphrase is said where it was typed. Read-only, and only as far
  /// as the first page: a wrong key cannot decipher that page, and the
  /// parent's file is left exactly as it was. [restoreInto] still checks the
  /// whole file before anything is replaced. A file that is not a database
  /// at all is a no too, and the same answer the restore would give. A damaged
  /// one is a yes: the first page had to be deciphered to find that out.
  static bool opens(File backup, String passphrase) => _stretchings
      .any((iterations) => _opensAt(backup, passphrase, iterations));

  static bool _opensAt(File backup, String passphrase, int iterations) {
    final Database db;
    try {
      db = sqlite3.open(backup.path, mode: OpenMode.readOnly);
    } on SqliteException {
      return false;
    }
    try {
      db.execute(_keyedBy(passphrase, iterations));
      db.select('select count(*) from sqlite_master;');
      return true;
    } on SqliteException catch (e) {
      // Not re-thrown, for the reason [_adoptAt] gives: the statement that
      // failed has the passphrase in it.
      return e.resultCode == SqlError.SQLITE_CORRUPT;
    } finally {
      db.close();
    }
  }

  /// [opens], on another isolate: it stretches the passphrase once, or twice
  /// for a no, and the dialog waiting on it should go on drawing.
  static Future<bool> opensInBackground(File backup, String passphrase) =>
      Isolate.run(() => opens(backup, passphrase));

  /// [write], on another isolate.
  ///
  /// The body is synchronous sqlite, and the passphrase is stretched at
  /// [kdfIterations] rounds twice (re-key, then verify): measured at 0.43 s
  /// for a 4 MB store and 1.1–1.35 s at 39 MB on a Mac, every millisecond of
  /// it a frozen window on the UI isolate, and nearer Android's five-second
  /// input timeout on a slow phone. `Future(...)` defers work without
  /// leaving the isolate; this leaves it.
  ///
  /// Static and taking only paths and strings, so the closure it sends can
  /// capture nothing else: one made inside a `State` method can carry the
  /// `State` with it, and a `State` cannot be sent. An error comes back as
  /// itself — [BackupPassphraseRejected] included — because it is copied
  /// across, not wrapped.
  static Future<void> writeInBackground({
    required File store,
    required String deviceKey,
    required String passphrase,
    required File destination,
  }) =>
      Isolate.run(() => write(
            store: store,
            deviceKey: deviceKey,
            passphrase: passphrase,
            destination: destination,
          ));

  /// [restoreInto], on another isolate, for the reasons [writeInBackground]
  /// gives. Measured at 0.28 s at 4 MB and 1.05 s at 39 MB.
  static Future<void> restoreIntoInBackground({
    required File backup,
    required File store,
    required String passphrase,
    required String deviceKey,
  }) =>
      Isolate.run(() => restoreInto(
            backup: backup,
            store: store,
            passphrase: passphrase,
            deviceKey: deviceKey,
          ));

  static int _schemaOf(File file, String keyPragma) {
    final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
    try {
      db.execute(keyPragma);
      return db.userVersion;
    } finally {
      db.close();
    }
  }

  /// The rounds a fresh connection derives with — what the device store is
  /// opened at everywhere else in the app.
  static int _defaultKdfIterations() {
    final probe = sqlite3.openInMemory();
    try {
      // Text, not a number: pragmas answer as strings here, and a cast was
      // the first draft's bug.
      return int.parse('${probe.select('pragma kdf_iter;').first.values.first}');
    } finally {
      probe.close();
    }
  }

  /// Doubles single quotes, so a value cannot end the string literal it sits
  /// in.
  ///
  /// **This is the one place in the app that bends a rule stated in
  /// `database_key.dart`**, and it is bent deliberately rather than
  /// overlooked. That file explains why the device key is hex: every
  /// character is `[0-9a-f]`, so nothing can terminate the statement early,
  /// and it says outright that "nothing builds SQL by concatenation" is a
  /// cheaper rule to keep than an argument about which strings are safe.
  ///
  /// A passphrase cannot be hex. The reason to want one at all is the
  /// cipher's own PBKDF2, and that is reachable only through `pragma key` and
  /// `pragma rekey` with text — the hex forms take a key, not a passphrase.
  /// Pragmas cannot be parameterised, so the choice is between this
  /// and deriving a key here by hand, which would mean writing PBKDF2
  /// against `crypto`'s HMAC and getting the salt and the iteration count
  /// right with nothing to check them against. A wrong KDF is silent and
  /// weakens every backup; a wrong escape is a syntax error on the first
  /// apostrophe. The failure modes are not comparable and the cheaper risk
  /// was taken.
  ///
  /// The value here is also not the shape the rule is written against.
  /// Nothing attacker-influenced reaches it: it is typed by the owner of the
  /// device, into their own app, to lock their own file. The ordinary case is
  /// a parent whose passphrase has an apostrophe in it, and there is a test
  /// with one.
  static String _escape(String value) => value.replaceAll("'", "''");

  /// The statements that key a connection with [passphrase], stretched
  /// [iterations] times. The stretching first: it applies to the next
  /// derivation, which is the key's.
  static String _keyedBy(String passphrase, int iterations) =>
      "pragma kdf_iter = $iterations; pragma key = '${_escape(passphrase)}';";
}

/// The passphrase opened the backup, and what is in it cannot be read: a copy
/// that was cut short, or a drive that lost some of it. Another copy is the
/// only remedy, and no passphrase is.
class BackupDamaged implements Exception {
  const BackupDamaged();

  @override
  String toString() => 'BackupDamaged';
}

/// The passphrase did not open the backup.
///
/// Its own type because it is the one failure with a remedy the parent
/// controls, and because it must not be reported with a message: the
/// statement that failed contains the passphrase.
class BackupPassphraseRejected implements Exception {
  const BackupPassphraseRejected();

  @override
  String toString() => 'BackupPassphraseRejected';
}
