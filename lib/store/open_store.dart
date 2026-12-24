import 'dart:io';

import 'package:drift/isolate.dart';

import 'database.dart';
import 'database_encryption.dart';
import 'database_file.dart';
import 'database_key.dart';

/// Opens the on-disk store the way the app opens it: key, convert, connect,
/// and force the connection.
///
/// **The order is the whole of it, and the boundary is not where it looks.**
/// `DatabaseEncryption.encryptInPlace` has to run on the file while it is
/// still readable without a key, and it needs the key, so it goes after the
/// keystore is asked. What it has to come before is the **first query**, not
/// the call to [openAppDatabaseAt] — drift opens lazily, so constructing the
/// database touches no file at all.
///
/// That distinction was measured rather than reasoned about, by breaking this
/// function two ways and watching `encryption_test.dart`:
///
///     openAppDatabaseAt moved above encryptInPlace   still passes
///     encryptInPlace moved below the `select 1`      fails
///
/// The first version of this comment claimed the opposite — that converting
/// after opening "would try to re-key a file drift already holds" — which
/// reads well and is not true of a connection nobody has used yet. Worth
/// keeping the correction: the sentence would have taught the next reader to
/// guard the wrong line.
///
/// On every launch after the first both middle steps are cheap: the key is one
/// keychain read, and the conversion returns immediately once the file no
/// longer has sqlite's magic at the front of it.
///
/// **Why this is a function rather than five lines in `main.dart`.** It was
/// five lines in `main.dart`, and `encryption_test.dart` had a test called
/// *"key, convert, open — on a store with real history in it"* whose own
/// comment said "the order is the part worth testing". It re-typed the three
/// calls rather than calling them, so it pinned an order that happened to
/// match the app's rather than the app's own — and `main.dart` could have been
/// reordered without it noticing. One fact with two implementations and
/// nothing that fails when they disagree is the defect this codebase keeps
/// finding; it was inside the guard against it.
///
/// Throwing is the correct failure and the caller must not swallow it. A
/// keystore that returns a different key than it stored, a support directory
/// that cannot be written, a file left behind by a newer schema — every one of
/// them propagates before a migration is handed a key, which is what leaves
/// the database unencrypted and intact rather than half-converted.
Future<AppDatabase> openEncryptedStore(
  File file, {
  DatabaseKeyStore? keys,
}) async {
  final String key;
  try {
    key = await (keys ?? DatabaseKeyStore()).loadOrCreate();
  } catch (error) {
    throw KeystoreUnavailable(error);
  }
  DatabaseEncryption.encryptInPlace(file, key);

  final database = openAppDatabaseAt(file, key: key);
  // Drift opens lazily, so this is not pointless, and it is also the line the
  // conversion above has to precede: without it a database that
  // cannot be created would first report itself in the middle of a backfill,
  // as a failed sync rather than as what it is. It also forces any pending
  // migration to run here, where the caller is still holding the error path.
  try {
    await database.customSelect('select 1').getSingle();
  } on DriftRemoteException catch (error) {
    // The migration is run from behind drift's isolate and back, and what it
    // throws is wrapped once each way.
    Object cause = error;
    while (cause is DriftRemoteException) {
      cause = cause.remoteCause;
    }
    if (cause is StoreFromNewerVersion) throw cause;
    rethrow;
  }

  // Last, and only now. Up to this line a copy-aside is the safety net; past
  // it the store has proven itself readable under its key, so anything still
  // wearing a backup suffix is a leftover from a run that died -- or from a
  // build that spelled the suffix differently. Either way it is a plaintext
  // copy of the whole history, which is the one thing encryption at rest is
  // for.
  DatabaseEncryption.sweepStaleBackups(file);
  return database;
}

/// The key store could not hand over the key, so nothing was opened.
///
/// Its own type because its remedy is its own. A store that cannot be read
/// under the key it was given never will be, and deleting it is the way out;
/// a key store that was busy, locked, or had its prompt dismissed answers the
/// next time it is asked, and the file it guards is untouched — deleting that
/// would throw the history away for nothing. The screen offers Try again first
/// for this one, and only for this one.
///
/// [cause] is kept for its type, which is all the screen shows.
final class KeystoreUnavailable implements Exception {
  const KeystoreUnavailable(this.cause);

  final Object cause;

  @override
  String toString() => 'KeystoreUnavailable(${cause.runtimeType})';
}
