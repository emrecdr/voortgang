# Voortgang — Phase 8: Hardening, and the first thing that is not a measurement

**Goal:** Close what an audit found, then add the two metrics the audit said were missing.

**Spec:** `docs/superpowers/specs/2026-08-24-studygo-progress-tracker-design.md` §§5, 6, 10.

Unlike Phases 1–7 this was not planned in advance. It began as a read-only
review of the whole codebase against current Flutter guidance, the competitive
landscape and the learning-science literature; the findings were ranked, and
the ones that were unblocked were done in that order. This file is the record
of what happened, written after rather than before, and it says so.

---

## What the review found, and what it got wrong

The review's own two errors are recorded first, because both changed the work.

**It recommended a GitHub Actions workflow "running on push". There is no git
remote.** A workflow would have been a file that never executed. The finding
held — nothing ran the tests — but the fix did not, and the gate that actually
fires on this machine is a hook.

**It measured the suite at 12 seconds.** That was one lucky run. Across
repeated runs it is 25–60 seconds, compilation-bound and dependent on machine
load. That single number changed a design: a blanket pre-commit hook at a
minute a commit is friction that teaches you to type `--no-verify`, so the
hook skips itself when nothing staged is Dart.

A third correction came later, during implementation. The review proposed
encrypting only `QuestionOutcome` payloads in Dart as a cheap alternative to
SQLCipher — **which protects nothing**, because the same answers sit in
`Snapshots.raw` in the same file. Meaningful encryption here is
whole-database or none, and that trade is still open. See "Carried" below.

---

### Task 1: The suite runs without being asked — DONE 2026-08-31

- [x] `tool/check.sh` — analyze plus test, called by both gates so they cannot
      drift into checking different things
- [x] `tool/hooks/pre-commit` — skips when nothing staged is Dart; verified to
      block on a broken analyze, not merely to run
- [x] `.github/workflows/ci.yml` — committed unrun, and says so in its own
      header. Goldens in a separate macOS job: font rasterisation differs by
      platform, and a red build nobody can act on is worse than no build

**Enabled per clone with `git config core.hooksPath tool/hooks`.** It checks
the working tree rather than the staged snapshot, which is written down in the
hook rather than fixed — a hook that stashes is a hook that can lose work.

---

### Task 2: The one surface never measured — DONE 2026-08-31

`flutter_test` ships four accessibility guidelines and this project used none.
Every other claim the app makes is guarded; legibility, which is the entire
product, had nothing.

- [x] All four run against the dashboard, practice detail and questions view,
      in both brightnesses
- [x] Overflow checked at 1.3× and 2.0× text

**Contrast passed everywhere and nothing overflowed**, so `ColorScheme.fromSeed`
had been doing its job unwatched. Two tap targets failed:

| Control | Was | Now |
|---|---|---|
| `_RunRow` counts link | 213 × 20 | the whole row, 356 × 48 |
| `DrillDownRow` | 300 × 36 | 300 × 48 |

`DrillDownRow` **did not fail the guideline** — its semantics merge into a
larger parent and the guideline measures the merged node. It was found by
dumping every tappable node's size rather than by trusting the pass, and its
own size was still wrong the day the surrounding tree changed.

Widening the first one then **created** a defect: the tap action moved onto a
node whose own label was the first text under it, so a screen reader would
have announced "17:59" for a control that opens a question list.
`labeledTapTargetGuideline` cannot catch that — it asks whether a label
exists, not whether it describes what happens. `MergeSemantics` fixes it and
must sit *outside* the tap wrapper; inside was the first attempt and measured
worse, leaving the tap node with no label at all.

---

### Task 3: The debug shell, where the README says it is — DONE 2026-08-31

`main.dart` was 1,646 lines and 1,030 of them were the shell, while the README
described `lib/dev` — which was 334 lines. Two representations of one fact,
with nothing that fails when they disagree.

- [x] `main.dart` down from 1,646 lines to 580: `runApp`, the theme, and the
      composition root. Task 6 briefly put a traversal back into it; Task 8
      took it out again, at 599
- [x] Four files in `lib/dev`, mirroring the split the tests already had
- [x] `store_job.dart` imports nothing: it briefly imported both panels so its
      doc links would resolve, making a three-file cycle to buy hyperlinks

**Found on the way:** the failure-grouping key joined two fields with a raw
NUL written into the source as the byte itself. `grep` therefore called the
file binary and refused to search it — in a codebase whose guards are
grep-based.

---

### Task 4: Derive the dashboard once per change — DONE 2026-08-31

`_buildView` ran from `build`, and the sync ticker rebuilds once a second for
the length of a run. Every metric in the app was re-derived once a second from
an unchanged event list; `standingAt` alone is five passes.

- [x] Memoised on the event list by identity, the cursor, and the **minute**
      rather than the instant
- [x] Two tests, sabotage-verified in both directions

Free today at 7.2 ms. `allEvents` already documents ~8,000 events as where the
load crosses 50 ms, and fifty milliseconds of waste per second on the UI
isolate is a visible stutter arriving quietly, years after the code that
caused it.

---

### Task 5: Two metrics the report could not produce — DONE 2026-08-31

**Fading topics.** `weakSpots` ranks by errors, so a topic answered well and
never reopened scored nothing and appeared nowhere — which is where most of a
term's work ends up.

Porting FSRS was considered and rejected. Its forgetting curve is fitted to
hundreds of millions of reviews and is not in doubt; what it needs is a
per-item grade on every review, and StudyGo reports an accuracy percentage on
an exercise. Converting one into the other would be an invention underneath a
number that looked authoritative because of where the shape came from. The
model is instead two parameters, both argued at their constants: a 21-day
single-session half-life calibrated to this child's own return interval, and a
doubling per additional practice **day** — the weakest number in the file, and
labelled as such, since almost no topic in the captured history was practised
on three separate days.

Nothing derived from it reaches the screen. A row is when he last practised,
what he got right, and over how many sittings. A test fails if a percentage
appears, verified by making one appear.

**Time per correct answer.** Measured effort and accuracy sat on the same
events and were shown as two separate totals — the one presentation that hides
the relationship. Twenty minutes for four questions and four minutes for
twenty are different evenings.

---

### Task 6: The streak gap, made cheap for whoever has a session — DONE 2026-08-31

Six endpoints were observed and catalogued without being understood, and the
largest hole in the app is that StudyGo counts thirteen consecutive days where
the exercise endpoints show three. Reading one of them needs a live session and
is not this project's to do from here; making it cheap is.

- [x] **Sweep unmapped** probes all six, paced as `SyncService` paces, and
      prints one line each with the dated ones named at the top
- [x] Key names and dates only, never content, so the output is safe to paste

**Found on the way:** the shell spelled out fourteen endpoint paths as string
literals beside the constants that already defined them. `Endpoints` exists so
that *have we only ever called what we observed?* is answerable by reading one
file, and a second copy quietly undid it.

---

### Task 7: The first number that is not an observation — DONE 2026-08-31

Nothing in the app expressed intent, so it could report what happened and
never whether it was the point.

- [x] `PracticeGoal` — days a week, stored in a new `Preferences` table at
      schema v4
- [x] One line in the header: days practised against the aim, and how many
      days are left to act in
- [x] Set from the app bar. No standing prompt, so an app shipped without a
      goal never asks for one

**Days, not minutes.** Distribution predicts retention better than total time
— the same finding the fading-topic model rests on, applied to the target.
Minutes are StudyGo's figure and capped when implausible; "was there a
finished exercise on this day" is the most robust fact in the store.

**Not gamification**, and there are tests that fail on praise *and* on
admonishment, because tone is what drifts here and is hardest to notice in
review.

---

### Task 8: Reviewing the seven tasks above — DONE 2026-08-31

Ten commits and 4,700 lines in a day is enough to be worth re-reading rather
than trusting. Three things came out of it, and two were mine.

- [x] **The sweep had put a traversal back in the composition root.** Task 3
      emptied `main.dart` of the debug shell and Task 6 added eighty lines of
      it straight back, which the first draft of this plan noticed and did not
      act on. The orchestration, the pacing and the report format are
      `EndpointSweep`'s now; `main.dart` keeps the state plumbing, which is
      its job. It also made `report` testable — the verdict line is the most
      user-facing part of that feature and was private and unreachable
- [x] **A const sentinel that cannot be unique.** `static const Object
      _clearGoal = Object()` reads as a private token and is not one: Dart
      canonicalises const instances by type and field values, and `Object` has
      no fields, so every `const Object()` in a program is the same instance.
      `test/sync_panel_test.dart` had one of its own written the same way. The
      two never met, and nothing would have said so if they had. Both are
      named types now
- [x] **An empty body and an unparseable one now read differently.** The row
      called both "not JSON", which would send a reader looking for a
      maintenance page when the endpoint simply had nothing to say

One finding was the review's own: the first draft of the sweep's report test
built its fixture with keys like `finished_at_0`, which `ResponseDigest`
correctly ignores because it matches on `_at$`. The test failed, and the
digest was right — the same shape as the timezone assumption in Task 7's
tests, where `30 Aug 23:00 UTC` turned out to be the following Monday in
Amsterdam.

---

### Task 9: The first CI run — DONE 2026-08-31

A remote was created and `main` pushed, so `.github/workflows/ci.yml`
executed for the first time. It failed, and the failure was the point.

**The macOS golden job passed.** The worry that motivated splitting it out —
that font rasterisation would fail images rendered on a developer's Mac — did
not materialise on `macos-latest`.

**The Linux job failed one test of 985.** `textContrastGuideline` reported
2.35 against a required 4.5 for "Synced 3 hours ago.", sampling a text colour
of `#A3A5AB`. That colour is not in the palette: `onSurfaceVariant` is
`#44474E` and the surface behind it `#F9F9FF`, which is **8.7:1**. `#A3A5AB`
is almost exactly halfway between the two — an antialiased edge pixel, because
no pixel of that short 14px line was fully covered on that runner.

So the split was drawn on the wrong axis. Goldens were separated for being
platform-dependent; the contrast guideline is platform-dependent for the same
reason and was left behind.

- [x] A `rendered` tag carries the contrast tests to the macOS job beside the
      goldens
- [x] `test/dashboard/contrast_test.dart` answers the contrast question
      without rendering anything: the WCAG ratio computed from
      `Color.computeLuminance` over every pair the app actually puts together,
      both brightnesses. Fifteen pairs, all passing
- [x] The rendered guideline stays, on macOS, because it sees colours a widget
      resolved rather than colours somebody declared

The two checks now split the job rather than one standing in for the other,
which is the arrangement the first run argued for.

---

### Task 10: The hook failed open — DONE 2026-08-31

Publishing the repo turned up a bug in Task 1's own work.

The pre-commit hook skipped the suite unless a `.dart`, `pubspec` or
`analysis_options` file was staged. That is a denylist, and it fails open: the
suite also reads `test/fixtures/*.json`, the goldens in
`test/ui_preview/shots/`, and — through `pubspec_matches_spec_test.dart` — the
**design spec**. A commit editing only the spec would have skipped a suite it
can break, printed a cheerful line saying so, and been believed.

It went unnoticed because every spec edit so far happened to be staged
alongside Dart. The licence commit, which touched only `README.md` and
`LICENSE`, is what prompted looking.

- [x] Inverted to an allowlist, so the default is to run and a new kind of
      file has to be added deliberately before it can be ignored
- [x] A source-reading test asserts the allowlist contains nothing the suite
      reads, and — the other direction — that it has not grown to cover
      everything and turned the hook into a no-op
- [x] Verified behaviourally against real staged changes: spec-only and
      fixture-only now run, README-only still skips

The general shape is worth naming, because it is the third time today: **a
denylist of what matters fails open, an allowlist of what does not fails
safe.** The same inversion the CI job split needed in Task 9.

---

### Task 11: The rename, and what a grep for it missed — DONE 2026-08-31

The repo was renamed to `voortgang`; the code was not, so the Dart package,
the bundle identifiers and the built `.app` still said `studygo_tracker`.

- [x] Renamed throughout: pubspec, 47 files of `package:` imports, the window
      title, Android `applicationId`, label and Kotlin package, macOS
      `PRODUCT_NAME` and `PRODUCT_BUNDLE_IDENTIFIER`, the Xcode scheme,
      `tool/run_macos.sh`, every document heading
- [x] **Both platforms rebuilt from a clean tree**, not just analysed. macOS
      produces `voortgang.app`. Android produces an APK, and `aapt2 dump
      badging` confirms the identity actually took — `package:
      name='com.emrec.voortgang'`, `application-label:'Voortgang'` — which a
      successful build alone would not have proved. Android mattered more
      here: the Kotlin package and its directory moved, and nothing had
      compiled that since

**The hazard was the macOS bundle identifier.** `path_provider` resolves
`getApplicationSupportDirectory` to `~/Library/Application Support/<bundle
id>`, so changing it points the app at an empty directory. The store held 418
snapshots and 981 events — a backfill that cost about 105 paced requests. It
was copied to the new address rather than moved, and the copy verified by
counting rows. It sits at schema 3 against code at 4, so the next launch runs
the migration written earlier the same day, which is the case that test was
built for. Android needed no care: it has never been run there.

**What the rename missed, and why.** The grep was for `studygo_tracker`.
`lib/export/pdf_export.dart` set the PDF's `author` and `creator` to
`'StudyGo Tracker'` — title-case prose, in a field nothing asserted on, so it
survived and every PDF exported in between claimed an author that no longer
existed. It is `appName` now, once, with a test that fails on either half:
the author must be this app, and the `title` must still say StudyGo, because
that one describes the content.

Four things keep the old name deliberately: `StudyGoClient`, `StudyGoEvent`
and everything under `lib/api`, which name the service; `_studygo_session`,
which is StudyGo's own cookie; `studygo_snapshots.sqlite` and the
`studygo_session_v1` keychain key, which describe what is stored rather than
who stores it; and the Phase 1 plan's `flutter create` command, which records
what was actually run.

---

## Carried, and honestly

| Open | State |
|---|---|
| The streak gap | **Unblocked and not done.** Needs a signed-in session: sweep, read six lines, then a parser and a version bump. The architecture already replays history from stored snapshots |
| Android device verification | Never done. The APK builds; nobody has watched it run |
| Two consecutive syncs, the second cheap | Never done |
| macOS debug-shell walkthrough | Never done against real synced data |
| ~~CI~~ | **Closed.** Remote at `github.com/emrecdr/voortgang`; the workflow runs on push. See Task 9 |
| Encryption at rest | The store holds identity and every answer the child typed, in plaintext. SQLCipher is the only version that protects anything, and it costs a CocoaPods pod on Apple platforms three months before the registry goes read-only. Not taken; the trade is the user's |
| Dutch interface | The data is Dutch and the interface is English. `lib/format/copy.dart` already centralises the sentences that carry judgement, so the surface is smaller than three dozen literals suggests |
| School grades | Every metric here measures practice; none measures result. Magister and Somtoday hold the other half. Reopens a terms-of-service question §3.2 settled for StudyGo only |
