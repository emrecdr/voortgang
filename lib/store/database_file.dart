/// Where the app's one real database lives, and how it is opened.
///
/// Everything before Task 7 used [AppDatabase.memory], which is a genuine
/// linkage test but keeps nothing: the entire value of this phase — an
/// append-only record that a first backfill spends ~105 requests building —
/// only exists once the bytes survive the process that wrote them.
///
/// Separate from `database.dart` because that file is the schema and has no
/// business knowing about `path_provider` or `dart:io` directories. It is
/// also what keeps the schema testable in a plain `flutter test`, where no
/// platform channel answers and [getApplicationSupportDirectory] therefore
/// cannot be called at all.
library;

import 'dart:io';

import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';

import 'database.dart';
import 'database_encryption.dart';
import 'database_sidecars.dart';

/// The single file every snapshot is written to.
///
/// Suffixed `.sqlite` rather than `.db` so that a person looking at the
/// support directory can tell what it is without opening it, and versioned
/// nowhere in the name: schema changes are handled by the migration in
/// [AppDatabase], and a v2 file sitting beside a v1 one would be two
/// histories where the design promises one.
const String appDatabaseFileName = 'studygo_snapshots.sqlite';

/// Resolves the on-disk location of [appDatabaseFileName].
///
/// Application *Support*, not Documents. On macOS Documents is
/// `~/Documents` — a folder the user browses, backs up and tidies — and a
/// sqlite file appearing there is both surprising and easy to delete by
/// accident. Support is the platform's answer to "data the app owns and the
/// user should not manage", which is exactly what an append-only snapshot
/// store is. On Android the two land in the same private app directory, so
/// nothing is lost by preferring the one that is right on macOS.
///
/// Creating the directory is left to drift, which does it (recursively) when
/// it opens the file.
Future<File> appDatabaseFile() async =>
    databaseFileIn(await getApplicationSupportDirectory());

/// [appDatabaseFileName] inside [directory].
///
/// Split out from [appDatabaseFile] so that tests — which have no platform
/// channel to answer `getApplicationSupportDirectory` — can point the same
/// naming rule at a temporary directory.
///
/// Joined through `Uri.resolve` rather than string concatenation or
/// `package:path`: a `Directory`'s uri always ends in a separator, so resolve
/// gets the join right on every platform, and it costs no second dependency
/// where Task 7 is permitted exactly one.
File databaseFileIn(Directory directory) =>
    File.fromUri(directory.uri.resolve(appDatabaseFileName));

/// Opens (creating if absent) the database stored at [file].
///
/// [NativeDatabase.createInBackground] rather than the plain constructor, so
/// every statement runs on its own isolate. A first backfill writes ~105
/// response bodies, some of them tens of kilobytes of vocabulary, and doing
/// that on the UI isolate would drop frames in exactly the run that takes
/// minutes and most needs to look alive.
///
/// [key] is the hex key from [DatabaseKeyStore], or null for an unencrypted
/// database. Null exists for the tests that have no keystore to ask and are
/// not testing encryption; the app always passes one.
///
/// **The `setup` callback crosses an isolate boundary, and it was not obvious
/// that it could.** This file used to note that "`setup` callbacks would have
/// to be isolate-transferable — this app has none", which read as a reason
/// not to have one. Checked on 2026-08-31 rather than trusted: a closure
/// capturing a `String` key does reach the background isolate under drift
/// 2.34.3, and the file it produced had no plaintext in it. Dart 3 sends
/// closures over object copies; the restriction that comment feared applies
/// to closures over things that cannot be copied.
///
/// The key is applied in `setup` and not in `beforeOpen` because it has to be
/// the *first* statement on the connection. `beforeOpen` runs after drift has
/// already read the schema version, which on an encrypted database is a page
/// it cannot decipher yet.
AppDatabase openAppDatabaseAt(File file, {String? key}) =>
    AppDatabase(NativeDatabase.createInBackground(
      file,
      setup: key == null
          ? null
          // Hex, so there is no quoting question: every character is [0-9a-f].
          // See `DatabaseKeyStore.loadOrCreate`.
          : (raw) => raw.execute("pragma hexkey = '$key';"),
    ));

/// Total bytes [file] occupies, including any sidecar sqlite writes beside it.
///
/// A bare `file.length()` is the number a reader would assume is complete and
/// during a write it is not: sqlite keeps a rollback journal (or, under WAL, a
/// `-wal` and `-shm` pair) next to the database, and a backfill in progress
/// can hold data there that belongs to this store and to nothing else.
/// Reporting only the main file would show the store shrinking mid-sync.
///
/// Returns 0 when the database has not been created yet, which is the honest
/// answer before the first write rather than an error.
Future<int> databaseBytesOnDisk(File file) async {
  var total = 0;
  for (final part in databaseParts(file)) {
    if (await part.exists()) total += await part.length();
  }
  return total;
}

/// Every file the store occupies: the database and any sqlite sidecar.
///
/// One list, because there were two. `databaseBytesOnDisk` enumerated these
/// to add up their sizes and `_discardStore` enumerated them again to delete
/// them, which is the shape of defect the guards in `test/` exist for — and
/// the two had already disagreed, one of them omitting `-journal`.
///
/// The suffixes themselves live in `database_sidecars.dart` rather than here,
/// because `store_backup.dart` needs the same list and cannot import this
/// file — it is a `dart:io`/`sqlite3` leaf and this one knows about
/// `path_provider`. That is how a third copy came to exist.
///
/// Existence is not checked here. A caller adding up sizes and a caller
/// deleting want different things from a file that is absent, and both can
/// say so more clearly than a shared filter could.
List<File> databaseParts(File file) => [
      file,
      for (final suffix in databaseSidecarSuffixes)
        File('${file.path}$suffix'),
    ];

/// The copy-aside the encryption conversion takes, under every name it has
/// ever had.
///
/// **Deliberately not part of [databaseParts].** That list answers "what does
/// the store occupy", and `databaseBytesOnDisk` adds it up for a figure a
/// parent reads — a stale plaintext leftover is not part of how big their
/// history is, and folding it in would inflate that number for a file that
/// should not exist at all.
///
/// [deleteAppDatabase] takes both, because "what must go" and "what counts"
/// are different questions and were being answered by one list. Without this,
/// discarding an unreadable store deleted the *encrypted* file and left the
/// *plaintext* one beside it — so the recovery a parent is offered when
/// something is wrong made the exposure worse.
List<File> databaseBackups(File file) => [
      for (final suffix in DatabaseEncryption.backupSuffixes)
        File('${file.path}$suffix'),
    ];

/// Deletes the store and everything sqlite keeps beside it.
///
/// **Only for a store that cannot be opened.** There is no other reason to
/// call this: the store is append-only by design, and a working one is never
/// deleted by anything in this app.
///
/// The sidecars are not tidiness. A `-wal` left beside a deleted database is
/// actively dangerous — sqlite finds it on the next open and tries to replay
/// it into a file that no longer has the pages it refers to.
///
/// Synchronous, and deliberately so. The caller is about to reopen the
/// database at the same path, and an async delete would let that begin while
/// the old files were still going away.
void deleteAppDatabase(File file) {
  for (final part in [...databaseParts(file), ...databaseBackups(file)]) {
    if (part.existsSync()) part.deleteSync();
  }
}
