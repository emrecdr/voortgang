/// The suffixes sqlite may leave beside a database file.
///
/// **A leaf, so that both files that need it can have it.** The list existed
/// once in `database_file.dart`, where [databaseParts] was written precisely
/// because there had been two copies and "the two had already disagreed, one
/// of them omitting `-journal`". `StoreBackup.restoreInto` then made a third,
/// because it could not reach the second: `database_file.dart` knows about
/// `path_provider`, and `store_backup.dart` is deliberately a `dart:io` and
/// `sqlite3` leaf whose test runs with no platform channel answering.
///
/// So neither file owns the list. This is the same move `store_job.dart`
/// made, and for the same reason — a constant two layers need belongs under
/// both of them rather than inside one.
///
/// All three are named whether or not they can coexist. `-journal` belongs to
/// rollback mode and `-wal`/`-shm` to WAL, and this store has been in both:
/// `delete` mode until Phase 9 and WAL since, so a file left by the old mode
/// can still be sitting there.
library;

const List<String> databaseSidecarSuffixes = ['-journal', '-wal', '-shm'];
