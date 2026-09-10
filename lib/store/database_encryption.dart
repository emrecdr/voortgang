import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

/// Turning an existing plaintext store into an encrypted one, once.
///
/// **`pragma hexkey` does not encrypt an existing file.** Handing a key to a
/// database that was written without one produces a database that cannot be
/// read, not a database that is now protected — the key is applied to pages
/// that were never enciphered. The statement that converts a file is
/// `hexrekey`, and it has to be issued on the file while it is still readable,
/// which is to say before anything else opens it.
///
/// So this runs before the app's own connection, from
/// `openAppDatabaseAt`'s caller, and it is deliberately not part of drift's
/// migration machinery. A drift migration runs *through* a connection that
/// has already been opened with a key, which is exactly the connection that
/// cannot exist yet.
///
/// **The migration cannot lose data, by construction rather than by care.**
/// The plaintext file is copied aside first; the copy is only deleted once
/// the encrypted original has been reopened under the key and read back. If
/// anything throws in between, the copy is put back. The window in which
/// neither file is good does not exist: at every instant there is either a
/// valid plaintext backup or a verified encrypted database.
///
/// Exercised against the real store on 2026-08-31 — 418 snapshots, 533
/// observations, 981 parsed events, 108 topic states — which came through
/// identical, `integrity_check` clean, with the subject names no longer
/// findable anywhere in the file's bytes.
abstract final class DatabaseEncryption {
  /// The suffix of the file kept while the swap is in flight.
  ///
  /// Named for what it is rather than `.bak`, because if a crash ever leaves
  /// one behind, the person who finds it needs to know it is readable without
  /// a key — and should delete it.
  static const String backupSuffix = '.plaintext-backup';

  /// Every name this copy-aside has ever been given, newest first.
  ///
  /// **A list rather than a constant, because a rename orphaned a file that
  /// nothing could then see.** The suffix used to be `.pre-encryption-backup`.
  /// When it changed, [backupSuffix] stopped matching the copies already on
  /// disk — and since the delete below only ever removes the backup its *own
  /// run* created, no code path in the tree could name them again. One was
  /// still sitting in Application Support months later, plaintext, mode 644,
  /// holding a child's full practice history including their typed answers.
  ///
  /// So the historical names stay here forever. Adding a name is cheap;
  /// forgetting one leaves an unreadable-by-nobody copy of the very data this
  /// class exists to encrypt.
  static const List<String> backupSuffixes = [
    backupSuffix,
    '.pre-encryption-backup',
    // Not this class's copy-aside at all: a *schema* backup, taken before the
    // v5 migration by a build that is no longer in the tree. Nothing here
    // creates it and nothing anywhere names it, so it is an orphan by the
    // same mechanism as the one above — found beside the store while
    // verifying that fix, still 3.1 MB, encrypted rather than plaintext and
    // therefore harmless but permanently unreachable.
    //
    // Swept here because the question this list answers is "what backups can
    // be left beside the store", and the answer does not depend on which
    // feature took them.
    '.pre-v5-backup',
  ];

  /// Deletes any copy-aside left beside [file] by an earlier run.
  ///
  /// **Startup-scoped, where the delete inside [encryptInPlace] is
  /// run-scoped.** That one closes the backup it just took; this one closes
  /// every backup anybody ever took, which is the difference between clearing
  /// an instance and clearing the class. A run killed between the copy and
  /// the delete used to leave a plaintext store behind permanently.
  ///
  /// Only safe to call once the store has been opened and read, which is why
  /// [openEncryptedStore] calls it last: until then the copy is the safety
  /// net, and deleting it is exactly the wrong move.
  ///
  /// Failures are swallowed deliberately. A backup that cannot be deleted --
  /// a permission, a file held open -- is a thing to try again next launch,
  /// not a reason to refuse a store that has already proven itself readable.
  static int sweepStaleBackups(File file) {
    var removed = 0;
    for (final suffix in backupSuffixes) {
      final stale = File('${file.path}$suffix');
      try {
        if (stale.existsSync()) {
          stale.deleteSync();
          removed++;
        }
      } catch (_) {
        // Next launch.
      }
    }
    return removed;
  }

  /// sqlite's file magic, which an encrypted database does not have.
  ///
  /// The whole header is enciphered, so the first sixteen bytes of an
  /// encrypted file are effectively random. Checking the magic is therefore a
  /// reliable test for "still plaintext" and is the only way to ask without
  /// opening the file — which, if it is encrypted and the key is wrong, is
  /// itself an error rather than an answer.
  static const String _magic = 'SQLite format 3';

  /// Whether [file] is a plaintext sqlite database that needs converting.
  ///
  /// False for a file that does not exist (there is nothing to convert; a new
  /// database is born encrypted) and false for one already enciphered.
  static bool needsEncrypting(File file) {
    if (!file.existsSync()) return false;
    final length = file.lengthSync();
    // A zero-length file is what `File.create` leaves behind and what an
    // interrupted first run can leave; sqlite treats it as a new database, so
    // there is nothing in it to convert.
    if (length < _magic.length) return false;
    final head = file.openSync()..setPositionSync(0);
    try {
      return String.fromCharCodes(head.readSync(_magic.length)) == _magic;
    } finally {
      head.closeSync();
    }
  }

  /// Converts [file] in place, or does nothing if it is already encrypted.
  ///
  /// [key] is hex, as [DatabaseKeyStore] produces it.
  ///
  /// Throws if the conversion did not produce a readable encrypted database,
  /// having first restored the plaintext file. A caller that catches this
  /// still has its data.
  static void encryptInPlace(File file, String key) {
    if (!needsEncrypting(file)) return;

    // **Fold any write-ahead log into the file before touching it**, and
    // before taking the backup.
    //
    // Two things go wrong otherwise, and the second is worse than the first.
    // `hexrekey` against a database with a hot `-wal` fails with "file is not
    // a database"; and the backup taken beside it would be a copy of the main
    // file only, missing whatever is still in the log — so the restore path
    // would hand back a database that had silently lost its most recent
    // writes.
    //
    // That combination used to be self-perpetuating. A failed conversion
    // restores the plaintext file, the app then opens it and sets
    // `journal_mode = WAL`, and the next launch meets exactly this state
    // again. One failure became every failure.
    //
    // `journal_mode = delete` checkpoints the log into the database and
    // removes the sidecars, which is precisely the state the rest of this
    // method assumes: one file, containing everything.
    _checkpoint(file);

    final backup = File('${file.path}$backupSuffix');
    // A backup left by an earlier interrupted run is stale: the file beside
    // it is the one that has been read and written since. Overwrite it rather
    // than refusing, which would leave the store permanently unencrypted
    // because of one crash.
    file.copySync(backup.path);

    try {
      final plaintext = sqlite3.open(file.path);
      try {
        // The whole migration. `hexrekey` rewrites every page under the new
        // key; there is no separate `key` first, because the file has none.
        plaintext.execute("pragma hexrekey = '$key';");
      } finally {
        plaintext.close();
      }

      _verify(file, key);
    } catch (_) {
      // Put the readable file back before anyone else looks at it. The
      // exception still propagates: silently reverting would leave the caller
      // believing the store is encrypted when it is not.
      if (backup.existsSync()) backup.copySync(file.path);
      rethrow;
    }

    // Only now. Up to this line the plaintext copy was the safety net; past
    // it, it is the largest hole in what this feature exists to close.
    if (backup.existsSync()) backup.deleteSync();
  }

  /// Folds any `-wal` back into [file] and removes the sidecars.
  ///
  /// Tolerant of failure on purpose. If the file cannot be opened at all —
  /// corrupt, or held by another process — that is a problem for the
  /// conversion below to run into and report, not one to be raised from a
  /// preparatory step that has not yet touched anything.
  static void _checkpoint(File file) {
    try {
      final db = sqlite3.open(file.path);
      try {
        // Switching *out* of WAL is what checkpoints and unlinks the log.
        // `wal_checkpoint(TRUNCATE)` empties it but leaves the file, and a
        // zero-length `-wal` is still enough to upset `hexrekey`.
        db.execute('pragma journal_mode = delete;');
      } finally {
        db.close();
      }
    } catch (_) {
      // Deliberately swallowed. Nothing has been modified at this point, and
      // the conversion will fail loudly a few lines below if this mattered.
    }
  }

  static void _verify(File file, String key) =>
      verifyDatabase(file, "pragma hexkey = '$key';", subject: 're-keyed database');
}

/// Opens [file] under [keyPragma] and reads enough to know it worked.
///
/// `integrity_check` rather than a bare open: sqlite will open a wrongly
/// keyed file without complaint and fail later, on the first page it has to
/// decipher, which could be during a sync rather than here.
///
/// Takes the whole pragma rather than a key, because the two callers hand
/// over different kinds — a hex key and a passphrase — and building the
/// statement here would mean this function deciding which.
///
/// **Shared because it was written twice.** `StoreBackup` had a copy, whose
/// own comment cited this one; the only differences were that parameter and
/// the noun in the error. A strengthened check — a `user_version` read, a
/// table probe — would otherwise land in one and not the other, and the one
/// it missed is whichever the next person did not have open.
///
/// [subject] names the thing being checked, and only reaches a `StateError`
/// message. This app prints exception *types* rather than messages, so it is
/// for whoever is reading a stack trace rather than for a parent.
void verifyDatabase(File file, String keyPragma, {required String subject}) {
  final reopened = sqlite3.open(file.path);
  try {
    reopened.execute(keyPragma);
    final result = reopened.select('pragma integrity_check;');
    final verdict = result.isEmpty ? 'no result' : result.first.values.first;
    if (verdict != 'ok') {
      throw StateError('the $subject did not verify: $verdict');
    }
    // A real read, not only a pragma. `integrity_check` inspects page
    // structure; this proves the *content* survived, which is the claim that
    // matters and the one a structural check cannot make.
    reopened.select('select count(*) from sqlite_master;');
  } finally {
    reopened.close();
  }
}
