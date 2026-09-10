/// The long-running job that currently owns the snapshot store, if any.
///
/// `SyncPanel` and `ParsePanel` are separate widgets with separate buttons,
/// but they are not separate users of the database: a sync appends snapshots
/// while a parse reads them, and `replayAll` deletes and rebuilds every
/// derived row inside a *single* write transaction. Letting the two overlap
/// would either stall the sync behind a minutes-long lock or leave a replay
/// racing snapshots that arrived after it chose what to rebuild.
///
/// So the panels share one lock, held by `_HomePageState` in `main.dart` and
/// passed down. Whichever job takes it first names itself here; the other
/// panel disables its buttons and *says which job is holding it*, because "the
/// button is grey" and "a sync is running" are different amounts of
/// information and only the second one tells you to wait rather than to file a
/// bug.
///
/// Nullable everywhere it is accepted, and null means "no coordination" — a
/// widget test that pumps one panel alone should not have to construct a lock
/// for a job that cannot exist in it.
///
/// **Alone in its own file, and deliberately importing nothing.** This is the
/// protocol the two panels agree on, so both of them import it; if it also
/// imported them — which it briefly did, only so that the names above would
/// resolve as doc links — the three files would form an import cycle to buy
/// nothing but hyperlinks. Backticks cost a reader one search and cost the
/// structure nothing.
library;

/// `restore` joined the two on 2026-09-09, and it owns the store harder than
/// either: a sync appends and a parse rewrites derived rows, where a restore
/// renames the file itself out from under drift's isolate. It had no lock at
/// all for a day — `_refresh` checked one and `_restore` did not — so a
/// backup put back during a running sync would have swapped the database
/// mid-write.
/// `discard` joined on 2026-09-10, and it arrived by the same route as
/// `restore`: it holds nothing until something makes it possible to run
/// concurrently. It deletes the store file, and while the only way to reach
/// it was a store that had failed to *open*, no sync could have been running
/// to be deleted out from under — the guard was "was there an open failure",
/// which doubled as a lock by accident. The cannot-open screen now also
/// serves a store that opened and could not be *read*, where the database is
/// live and a sync may be in flight, and the accident stopped holding.
///
/// `backup` is the odd one: it only *reads* the store. It joined anyway,
/// because `restore` renames that file and `discard` deletes it, and a
/// reader that holds nothing is a reader neither of them can see.
enum StoreJob { sync, parse, restore, discard, backup }
