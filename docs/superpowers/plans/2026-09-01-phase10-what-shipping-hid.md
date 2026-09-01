# Voortgang — Phase 10: What shipping hid

Phase 9 ended with 1,066 passing tests, a clean analyzer, both platforms
building, and an encrypted store. This phase re-read that work and ran it.
Both were necessary and they found different things.

## Two defects that 1,066 tests did not catch

Neither was a logic error inside a function. Both lived in the space between
functions, where a test that constructs its own inputs never looks.

### A key that was never stored

`DatabaseKeyStore.loadOrCreate` generated a key, wrote it, and returned it
without reading it back. Exercised against a keystore whose write completes
and persists nothing, it returned a valid-looking 64-character key — and a
**different one on the next call**. A store encrypted with the first would
have been unreadable forever.

Not a hypothetical platform: `SecureSessionStore.clear` already documents this
same macOS keychain raising `-34018` where it should quietly succeed. The
asymmetry decides it — one extra read against the entire history.

The key is now read back, and a mismatch throws. Throwing is the *right*
failure: it propagates before the migration is handed a key, so the database
stays unencrypted and intact.

### A crash that made every later launch fail

`beforeOpen` sets WAL. So a store that fails to convert is opened in WAL mode
by the very next launch — and the second attempt then meets a plaintext
database with a hot `-wal`, which made `hexrekey` fail with *"file is not a
database"*. **One failure became permanent.**

Worse, the backup taken beside it copied only the main file. The restore path
would have handed back a database silently missing its most recent writes.

The log is now checkpointed into the file before the backup is taken. The test
fixture is the argument: the row it asserts on exists **only in the log** at
the moment the files are copied, so its survival proves both that the
checkpoint runs and that the backup is complete.

## The first encrypted launch, observed

Phase 9 listed this as the top carried item, and it was the only way to find
out that the feature worked. The migration had been exercised against a *copy*
of the real store; it had never run against the store.

It has now. Verified on the file rather than from a log line:

```
header      5342 3448 6fb5 b933 …   (not "SQLite format 3")
sqlite3     Error: file is not a database (26)
grep        "Wiskunde" no longer present in the bytes
sidecars    -wal and -shm present, so WAL is live too
backup      .plaintext-backup removed, as it is only removed on success
```

The migration's own `_verify` had to pass `integrity_check` before it would
delete its backup, so that check is what stands behind "nothing was lost".
`studygo_snapshots.sqlite.pre-encryption-backup` remains as an independent
safety net and **is readable without a key** — it should be deleted.

### What running it cost, and what that says

Three rebuild-and-run cycles to find that nothing was wrong with the code at
all. The first run appeared to hang inside `encryptInPlace`; the second
completed in the same build. The difference was that the first run *wrote* a
new key and the second *read* an existing one. Against a copy of the real 3 MB
store, outside the app, the conversion takes **401 ms**.

A separate lesson, self-inflicted: running `security find-generic-password -w`
to read the key back opened a modal keychain prompt, and every subsequent
keychain call — including the app's own — blocked behind it. Do not query this
app's keychain items from the shell. The app is its own witness.

## The header uses the window now

Three peer answers stacked down the left edge of a 1900-pixel window, taking
~900 pixels of height to use about a fifth of the width, while everything
below had already split into two columns.

That was not a layout choice but the absence of one: the breakpoint lived as a
literal `840` inside `DashboardScreen._content`, and the header did not know
about it. It is `wideLayoutWidth` in `theme.dart` now, beside
`minimumTapTarget`, for the same reason that constant is there — it describes
the device, not the rhythm.

The header roughly halves on a laptop, bringing two panels above the fold.

**The first test for this passed while proving nothing.** The accessibility
harness pads its child by 16 a side, so a viewport of `wideLayoutWidth + 1`
reaches the header as 809 and takes the *narrow* path — the exact layout the
test existed to avoid. It now asserts the three-column arrangement in the same
test as the overflow check.

## What encryption costs — measured, having shipped it unmeasured

| | plaintext | encrypted |
|---|---|---|
| 418 snapshot writes | 180–218 ms | 196–282 ms |
| 20 full reads | 38–46 ms | 35–37 ms |
| bytes on disk | 5,668,488 | 5,672,536 (+0.1%) |

Across three runs the write column moved between **−10% and +40%** for
identical code, so the honest answer is that the overhead is below this
measurement's noise. It is also irrelevant by construction: a sync sleeps
250 ms per request on purpose, which is more delay in four requests than the
entire database cost of a full backfill.

No benchmark is committed. One this noisy would fail on a Tuesday and teach
its readers to ignore it.

## Carried

| Open | State |
|---|---|
| ~~The first encrypted launch~~ | **Closed.** Observed against the real store; verified on the file |
| **The pre-encryption backup** | **Still there, and readable without a key.** Delete it |
| The streak gap | Unblocked and not done. Needs a signed-in session |
| ~~Android device verification~~ | **Closed** on an API 35 emulator. See below |
| Two consecutive syncs, the second cheap | Never done |
| macOS debug-shell walkthrough | Never done against real synced data |
| ~~Dutch interface~~ | **Closed.** gen-l10n with ARB, English as template and fallback, Dutch complete across all nine parent-facing files. `copy.dart` takes the bundle as a parameter rather than reading a `BuildContext`, because it is pure and the PDF export has no widget tree. A language setting exists because the app can now be in a language its owner does not read. See spec §8.5 |
| School grades | Unchanged. Reopens a terms-of-service question §3.2 settled for StudyGo only |
| A guard for facts about the outside world | **Narrowed, not closed.** Every exact pin must now say when somebody last checked and what would make checking worthwhile again, and `tool/pins.sh` prints the ages. A test cannot check the world — it has no network, and one that needed a network would fail on a train — so the form is guarded and the staleness is only ever *shown*. Claims in plan docs are still unguarded |
| ~~A store that cannot be opened~~ | **Closed.** The failure reaches the dashboard now, as a type rather than a message. Found while looking for the encrypted launch, not while looking for defects |

---

## Addendum: Android, actually run

An emulator was available the whole time. "Blocked on a device" was never
true, which is worth recording as its own mistake: four AVDs were configured,
and the item sat on a carried list for two phases because nobody ran
`emulator -list-avds`.

Verified on `Medium_Phone_API_35`, Android 15:

| Path | Result |
|---|---|
| A new store, first launch | Born encrypted. Header is random bytes, `-wal`/`-shm` present, no errors |
| **The key across launches** | Force-stopped and relaunched: the store reads back. This is the Android keystore returning the same key, which was the single risk worth travelling for |
| Plaintext → encrypted migration | Converted. Marker string gone from the bytes, unreadable without a key, `.plaintext-backup` deleted — and it is only deleted on success |
| The recovery screen | Rendered on the device, with its button and its explanation |

That last row was an accident and is the most valuable of the four. An earlier
attempt at the migration failed, and the reason was mine: an `rm` written as
`sh -c 'cd files && rm …'` silently did nothing, because `run-as`'s `sh -c`
starts at `/` rather than in the app directory. That left the **encrypted**
`-wal` from a previous run sitting beside a **plaintext** database.

The app met a genuinely corrupt combination it had never been tested against,
and did the right thing at every step: took the backup, failed the rekey,
restored the plaintext file, surfaced the failure as a type, and offered the
way out. The screenshot of that screen is the closest thing this project has
to a proof that the recovery path works.

**Two measurement lessons, both self-inflicted, both worth more than the
result.** `adb shell run-as … cd files` fails silently — use absolute paths.
And `adb shell … cat` mangles binary, so a `grep` for a marker string reported
a plaintext leak that was not there; `adb exec-out` is the channel that does
not. Every conclusion drawn from the first three attempts was wrong.

## Noticed while looking at the device

The app bar says **"Progress"** where the launcher icon says **"Voortgang"**.
Not a defect, and not changed here — the wording is the user's — but the two
names sit a centimetre apart on the same screen.

---

## Addendum: the Dutch app, run on a device

The translation and the language setting were verified end to end on an
API 35 emulator, by tapping through them:

| Step | Result |
|---|---|
| Fresh install, first launch | Store created, encrypted, app renders |
| The language control | "Language / Follow the device / English / Dutch" |
| Choosing Dutch | The whole app switches instantly, app bar included — which now reads **Voortgang**, matching the launcher, where the English bar said "Progress" a centimetre away |
| Force-stop and relaunch | `locale=nl` — read back through the encrypted store and the new v5 column |

### It found a bug that bricked the app on first launch

Fresh install, and the app sat on the launch image forever. No crash, no
log line, no database created. `_loadSession` and `_openDatabase` were fired
as two unawaited futures from `initState`, and **both read the same
keystore** — overlapping on `flutter_secure_storage`'s platform channel,
where neither completed.

Instrumenting it printed `before key` and then nothing.

This was latent long before today. Adding the localisation delegates changed
what else the first frame waits on, which changed the timing enough to make
the two calls overlap — so it had been one scheduling accident away the whole
time. The fix is to await them in order, which costs one keystore read of
latency on launch.

**No test could have caught it and none does now** — which was true when
written and is no longer. The suite fakes the keystore, so nothing in it can
meet the real channel; but the *property* that prevents the deadlock is
testable even though the deadlock is not. `KeystoreQueue` serialises every
keystore operation in the app, and `keystore_queue_test.dart` asserts nothing
ever runs two at once, with a companion test proving the watcher can see an
overlap when there is one.

Sequencing the two callers was the first fix and was dropped. It repaired
that instance and not the class: a third caller would have been one
scheduling accident away, and the accident is invisible until somebody
installs the app fresh on a device. **The concurrent pair is left in place
deliberately** — restoring exactly the code that bricked the app, and
watching it start cleanly on Android, is what proves the queue rather than
the ordering is doing the work.
