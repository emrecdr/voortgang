# Voortgang — Phase 9: What a second look found, once it was made to prove itself

A review pass, then the work it justified. The rule for this phase was that
nothing got implemented on the strength of an argument — every finding had to
be exercised first, and two of them changed shape when it was.

## The finding that mattered most was a stale premise, not a bug

Phase 8 deferred encryption at rest and wrote down why:

> SQLCipher is the only version that protects anything, and it costs a
> CocoaPods pod on Apple platforms three months before the registry goes
> read-only.

That was true when written and false by the time it was read. `package:sqlite3`
3.x builds its native library through **Dart build hooks**, so the cipher
build is a compiler input rather than a platform dependency: no pod, no Gradle
change, nothing in `.flutter-plugins-dependencies`. drift has documented
SQLite3MultipleCiphers as the supported route since 2.32.0, and
`sqlcipher_flutter_libs` has been inert since its own 0.7.0.

This project was already past both thresholds — drift 2.34.3, sqlite3 3.5.2 —
and `hooks` and `code_assets` were already transitive dependencies in
`pubspec.lock`. The blocker had dissolved without anyone noticing, which is
the failure mode this codebase is actually exposed to: not code that breaks,
but a premise recorded in a document that quietly stops being true while the
document goes on being persuasive.

**The guards in `test/` are all about two representations *inside* the
repository disagreeing. There is no guard for a fact about the world outside
it.** That remains open.

## What was validated, and how

| Claim | How it was settled |
|---|---|
| Foreign keys unenforced | `pragma foreign_keys` returned **0** on the live store. Inserted a `parsed_events` row naming snapshot 999999999 — accepted. Turned the pragma on, repeated — `FOREIGN KEY constraint failed` |
| No existing violations | `pragma foreign_key_check` on the live file: empty. `integrity_check`: ok |
| Journal mode | `pragma journal_mode` returned **delete** |
| `strict-casts` costs nothing | Ran the analyzer on an `rsync` copy with the strict modes on: **0** violations across 43,835 lines |
| …and is not decorative | Sabotaged one file with an implicit `dynamic`→`String` assignment. With the mode on it is `invalid_assignment`; with it off the same line draws no diagnostic at all |
| The cipher build works | macOS bundle ships `sqlite3mc.framework` (12 `sqlite3mc_*` symbols); APK ships `libsqlite3mc.so` for three ABIs; `flutter test` on the host links it too |
| Encryption actually encrypts | Wrote a known string, read the file back as bytes, failed to find it. Header is not `SQLite format 3` |
| The migration is lossless | `pragma hexrekey` against a copy of the real 3 MB store: 418 / 533 / 981 / 108 rows identical, `integrity_check` ok, subject names no longer findable in the bytes |
| `setup` crosses the isolate | A closure capturing the key does reach the background isolate under drift 2.34.3, and the file it produced had no plaintext in it |

Two probes were wrong before they were right, and both are recorded in the
code rather than tidied away:

- The first cipher probe asked `pragma cipher_version`, got nothing back, and
  concluded encryption was not working. That is **SQLCipher's** pragma;
  SQLite3MultipleCiphers uses `sqlite3mc_version`. The honest test turned out
  not to be a pragma at all — it was writing a row and grepping the file.
- Two new tests failed on a timezone trap this project has hit before.
  `DateTime.utc(2026, 8, 30, 23)` is **01:00 on the 31st in Amsterdam**, a
  different ISO week. The engine was right both times.

## Task 1: The pragmas that were never issued — DONE

`beforeOpen` now turns on `foreign_keys` and switches the journal to WAL.

Turning foreign keys on broke seven tests **and they were right to break**.
Two fixtures inserted `parsed_events` rows descended from a snapshot that did
not exist, and one said so in a comment:

> Foreign keys are off (no `PRAGMA foreign_keys`), so the snapshot the event
> claims to come from does not have to exist.

Accurate, and describing the defect rather than a licence. Those fixtures were
asserting against a state the parser cannot produce and the store cannot hold.
`test/support/seed_snapshot.dart` gives them a real row to point at.

WAL also makes `databaseBytesOnDisk` mean something for the first time — it
has always summed the `-wal` and `-shm` sidecars, and until now nothing
produced any.

## Task 2: The lint ratchet — DONE

`strict-casts` and `strict-inference` on; `strict-raw-types` deliberately off,
and `analysis_options.yaml` says why. Eighteen of its twenty-one hits are
`_read<Map>` in `parsers.dart`, where the raw `Map` is the point: the question
asked of untrusted JSON is "is this a map at all", and a more specific type
would claim something the check does not establish.

Fifteen bug-catching lint rules were also trialled. **Nothing real in `lib/`** —
`no_adjacent_strings_in_list` fires on deliberate line-wrapping,
`avoid_slow_async_io` on a correctly-async size check, and all 24
`avoid_dynamic_calls` hits are in tests. Not adopted, and worth recording as a
non-finding.

## Task 3: The week as seven marks — DONE

`goalProgress` already computed the set of days with a finished exercise and
returned only its size. `PracticeWeek` keeps the set, plus `through` — the
last day that has *happened* — because on a Wednesday the last four marks are
not four failures.

Independent of any goal, deliberately: which days he practised is an
observation, a target is not, and a parent who never set one now sees the week
anyway. The goal reads from the same `PracticeWeek` the strip is drawn from,
so the count under the marks is counted from the marks.

No colour carries meaning. The rule was already stated on the widget this
replaced; there is now a test asserting every colour on the row resolves to a
neutral role.

## Task 4: Coverage, read once — DONE

**86.1%** of hand-written `lib/` (generated `.g.dart` excluded — counting it
moves the figure sixteen points while saying nothing about anything anybody
chose). `tool/coverage.sh`, deliberately not part of `tool/check.sh`: a
threshold in the hook would be answered the way thresholds always are.

Reading it once was worth it exactly once. The shortfall is nearly all `==`,
`hashCode` and `toString` on value types — except `PracticeGoal`, whose
equality is what `DashboardScreen._buildView` caches on. An `==` ignoring
`daysPerWeek` would have left the aim frozen on screen after somebody changed
it, and nothing in 1,046 tests had ever constructed two goals and compared
them.

## Task 5: Encryption at rest — DONE

The key is 256 bits from `Random.secure()`, hex-encoded, in the keychain that
already holds the session token — sharing `SecureSessionStore.macOptions`
rather than restating a configuration that took a probe matrix to establish.

Hex rather than a passphrase so that nothing ever builds SQL by concatenating
a string that could contain a quote.

`DatabaseEncryption.encryptInPlace` converts an existing plaintext store, and
**cannot lose data by construction rather than by care**: the plaintext file is
copied aside, the copy is deleted only after the encrypted original has been
reopened under the key and read back, and any throw in between restores it. At
every instant there is either a valid plaintext backup or a verified encrypted
database.

Order matters and is the part worth testing: key, then convert, then open.
Converting after opening would re-key a file drift already holds; opening
first would hand a key to a plaintext file. `pragma hexkey` is applied in
`setup` rather than `beforeOpen`, because `beforeOpen` runs after drift has
read the schema version — a page it cannot decipher yet.

**What this protects, and what it does not.** The threat model moves from "can
read the file" to "can unlock the device". It defends against a stolen disk, a
backup, a synced folder, another process; not against someone at the unlocked
machine.

**The risk it introduces, stated plainly.** Losing the keystore entry used to
cost a re-login; it now also costs the history. There is deliberately no second
copy of the key and no recovery phrase — either would be a way in weaker than
the keystore, which is the whole thing being relied on. Recovery is a re-sync,
which gets most of it back but not all: `Observations` records that a topic was
*unchanged* at a given moment, and no future request can re-establish that.

Cost: `libsqlite3mc.so` is ~2.0 MB per ABI against ~1.2 MB for the plain
build. Licence: SQLite is public domain, SQLite3MultipleCiphers is not — it is
permissive, but it is a licence this repository now depends on.

## Carried

| Open | State |
|---|---|
| The streak gap | **Unblocked and not done.** Needs a signed-in session: sweep, read six lines, then a parser and a version bump |
| Android device verification | Never done. The APK builds and now carries a cipher library; nobody has watched it run |
| Two consecutive syncs, the second cheap | Never done |
| macOS debug-shell walkthrough | Never done against real synced data |
| **The first encrypted launch** | **Not yet observed.** The migration is tested against a copy of the real store, not against the real store. A pre-encryption backup sits beside it |
| Dutch interface | Still English, and the mechanism is still unchosen: there is no `intl`, no `flutter_localizations` and no ARB file, and `copy.dart` hand-writes its own month and weekday tables |
| School grades | Unchanged. Magister and Somtoday hold the other half, and it reopens a terms-of-service question §3.2 settled for StudyGo only |
| The header on a wide window | Three stacked blocks down the left edge of a 2,400 px window. The two-column layout below it is good; the header does not participate |
| A guard for facts about the outside world | The thing this phase was started by. Nothing checks whether a recorded external premise is still true |
