# Voortgang

[![CI](https://github.com/emrecdr/voortgang/actions/workflows/ci.yml/badge.svg)](https://github.com/emrecdr/voortgang/actions/workflows/ci.yml)

*Voortgang* — Dutch for progress, which is both what it reports and the only thing it claims to.

A private app for following one child's practice on [studygo.com](https://studygo.com), because StudyGo has no parent-facing progress view.

It signs in as the account holder through StudyGo's own login page, fetches practice history, and turns it into the things a parent actually wants to know: did he practise today, how accurate is he, which topics are worth sitting down with, and what is coming up.

Runs on **macOS**, **Android** and **iOS**. Everything stays on the device — no server, no account. The one thing it ever sends anywhere but StudyGo is optional: once linked to a [Nestwatch](#pc-time-optional) PC on the home network, it tells that PC how much practice today counted, so the PC can unlock.

---

## Installing

### macOS

```bash
tool/install_macos.sh
```

That builds the release app, checks its signature, asks a running copy to quit, puts the new one in Applications and checks it again. The copy it replaces goes to the Trash, and the history stays where it is. **Diagnostics** then says which commit the app was built from.

Use the script rather than `flutter build macos --release` and a drag: a second release build over the first leaves an app whose signature no longer matches its contents, and still reports success.

**Build it on the Mac you will run it on.** macOS quarantines apps *downloaded* from the internet and refuses to open them; the quarantine flag is applied by whatever downloaded the file, so a locally built app is never marked and simply opens. Copying the built `.app` to another machine over a network re-introduces the problem. Signing and notarising it properly costs $99/yr and is only needed to give the app to other people.

### Android

```bash
flutter build apk --release \
  --build-number="$(git rev-list --count HEAD)" \
  --dart-define=BUILT_FROM="$(git rev-parse --short HEAD)"
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Or copy the APK to the phone and tap it — Android will ask once for permission to install from this source. The build number counts the commits, so Android refuses to put an older build over a newer one.

**Sign it with a key you keep.** Copy `android/key.properties.example` to `android/key.properties` and point it at a keystore you made yourself; both that file and the keystore are gitignored. Without it the build falls back to Android's per-machine debug key and says so in the build log. That fallback is fine for `flutter run --release` and wrong for anything you install and keep, because Android identifies an app by the key that signed it: an install signed with a key you no longer have can never be updated, only uninstalled, and uninstalling takes the store with it — the manifest sets `allowBackup="false"` on purpose, since the store holds a child's history and the wrapped key that decrypts it.

### iPhone

```bash
flutter build ios --no-codesign   # checks it compiles; installs nothing
open ios/Runner.xcworkspace       # then set your team and press Run
```

Signing is the whole of the difficulty, and it is yours to do: in Xcode, under
*Runner — Signing & Capabilities*, pick your own Apple ID as the team.
The bundle identifier is already `com.emrec.voortgang`. Plug the phone in,
press Run, then on the phone trust the profile under *Settings — General —
VPN & Device Management*.

**A free Apple ID signs for seven days.** After that the app stops launching
until you rebuild and reinstall it with the phone connected. That is a weekly
chore for something meant to be opened daily, and the Apple Developer Program
($99/yr) is the only way to make it a yearly one. **Back up before each
reinstall** — Settings — *Back up*. A rebuild over the top keeps the app's
container, but the seven-day cycle means doing this often enough that one
mistake costs the history, and the backup is the thing that makes that
survivable.

The keychain needs no special handling and deliberately gets none: neither the
session store nor the database key passes `iOptions`, so both use the same
defaults for reads and for writes. See the note in `session_store.dart` before
changing that — an accessibility level that differs between the write and the
read is how the database key gets lost.

---

## Using it

Two steps, and only the first time:

1. **Sign in.** Opens StudyGo's real login page in an embedded browser. The app never sees the password; it reads the session afterwards.
2. **Sync.** Fetches practice history and works out the numbers. The first run takes a few minutes and is paced on purpose. Later runs take seconds.

After that, **Sync** from the dashboard is the only thing you need. Sessions last about ten days; the app warns before one expires and you sign in again.

The dashboard goes three levels deep. The top level answers *did he practise, and how is it going* — a streak, accuracy over time, and the topics worth sitting down with.

Two things here are not observations: the weekly aim and the test dates. Both are in the settings menu. The **weekly aim** is some number of days a week, or none, which is how it ships — and the header adds a line: how many days this week had a finished exercise, and how many days are left to act in. Days rather than minutes, because the research on retrieval practice is consistent that how practice is *distributed* predicts retention better than how much time it totals, and because "was there a finished exercise on this day" is the most robust fact in the store. No streak of weeks hit, no ring, no colour that turns green, no notification when it lapses. It reports; it does not diagnose.

A **test date** is the day of a test at school, entered per chapter, because StudyGo does not know it. A card above the advice counts the days, and says how many of the chapter's topics are done and whether StudyGo's own chapter test was. The topic count is StudyGo's and is there only while it suggests the chapter. The card goes the day after the test. The dates stay on this device and are in no export.

Two panels name topics, and they are a partition rather than two views of one list. **Weak spots** are topics with wrong or skipped answers on record. **Worth going back to** are topics he got right and has not opened since — the ones no error-based ranking can find, and where most of a term's work ends up. A topic is never in both: if there are errors on it, that is the more urgent framing. Either row opens StudyGo's own explanation of the topic, for a parent who does not know what it is. The second panel's ordering uses a small model of forgetting with two chosen parameters, and none of its output reaches the screen; a row says when he last practised, what he got right, and over how many sittings, so a parent who disagrees with the order can still read every row.

Tapping a period opens the **practice detail**: every attempt in it, grouped by topic, each with what the time actually bought — minutes per correct answer, which is the one number that relates effort to outcome. Tapping an attempt opens the **questions** view, which is the one place the app shows what he actually typed, next to the answer StudyGo expected. That last screen is deliberately the exception to the rule below about answers; it exists because "he keeps getting this wrong" is not useful without "here is what he wrote".

### PC time (optional)

If the household runs Nestwatch, its parental screen-time tool for a Windows PC, practice can earn PC time. Link the two from **Settings — PC time** with an integration link made by the **Pair** button on Nestwatch's Integrations card. After that, whenever today's practice clears the number of questions set there, the app tells that PC so — today's honest question count and minutes, over the home network, to a certificate pinned when linking — and reads back whether the time was added. That is all it sends, and only to the PC it was linked to. The PC decides how many minutes practice is worth; this app only reports the practice. Unlinked, nothing is sent at all.

The **debug shell** (**Diagnostics**, in the settings menu) holds the raw responses, parse failures, endpoint discovery and store statistics. It is where anything unexpected gets diagnosed.

**Sweep unmapped** is the one button there worth knowing about. StudyGo's streak counts practice the exercise endpoints this app reads never show — word lists, quizzes and live battles — and it means every number here is computed over a fraction of what actually happened. Six endpoints were observed being called by StudyGo's own client and catalogued without being understood, and several plausibly hold that practice. The sweep probes all six and prints one line each — status, size, how many dated fields, and the shape — so the question *which of these is worth reading properly* takes one tap instead of six walls of JSON. It reports key names and dates only, never content, so the output is safe to paste anywhere.

---

## How it works

Each layer is ignorant of the ones above it:

```
UI               lib/dashboard  screens and charts
                 lib/export     CSV and PDF, built from one report
MetricsEngine    lib/metrics    pure functions, no I/O, no clock
Parser           lib/parser     raw JSON -> typed events, versioned
                   |
                   +-- peer: SyncService  lib/sync  decides what to fetch,
                       records what failed. Reads the store and the client,
                       exactly as the parser does; neither knows the other
SnapshotStore    lib/store      SQLite, append-only, never modified
StudyGoClient    lib/api        session + endpoint -> raw response
SessionProvider  lib/session    WebView login -> cookies
```

Two directories sit outside that stack on purpose. `lib/dev` is the debug
shell, which reaches across layers by design because diagnosing a problem is
exactly when the abstraction is in the way. It is now literally that: the
screen is `dev/debug_shell.dart`, and the one file in there a parent could see
the output of — the rule deciding whether the headline says "Practised" or "A
short session" — moved to `lib/dashboard/` on 2026-09-09, which is where it is
rendered.

**One import crosses the stack upward, and it is deliberate.**
`store/database.dart` imports `metrics/goal.dart` for `PracticeGoal`. That
looks like the store reaching into the layer above it and is not: `PracticeGoal`
is a validated value type whose own doc calls `fromStored` "the parsing seam"
for a value read back from storage, and the range check exists precisely
because a hand-edited database should yield "no goal" rather than an assertion
that does not run in release. Returning a bare `int?` and validating in each
caller was considered and rejected — it moves an invariant off the boundary it
was written for, and puts it somewhere a future caller can forget it. `lib/format` is **not** a layer:
`html.dart` imports nothing and sits below the metrics, while `copy.dart`
imports five metrics files and sits above them. Reading the layering off the
directory names therefore suggests a cycle between `format` and `metrics`;
there is none, and the file-level import graph is acyclic.

The store keeps **unmodified** API responses and derives everything else. Two tables are the exception and are not snapshots: the settings, such as the weekly aim, and the test dates are decisions rather than evidence, so they are updated in place. That is what lets a parser bug be fixed retroactively: bump the parser version, press *Parse now*, and the whole history is rebuilt from bodies that were never touched. It has already earned itself once — a question type the initial samples did not contain was being scored wrongly, and a replay corrected two months of history without re-fetching anything.

## What it deliberately does not do

- **No password handling.** Credentials are typed into StudyGo's own page inside a real browser.
- **No endpoint guessing.** Every path it calls was observed being requested by StudyGo's own client. It does not probe for others.
- **No bot-detection circumvention**, no CAPTCHA solving, no fingerprint spoofing.
- **No background sync.** It fetches when opened, and says how stale its numbers are. "When opened" became literally true on 2026-09-19: bringing the app to the front refreshes a store that has not heard from StudyGo for an hour, which is about eleven requests and one for each chapter StudyGo suggests. Nothing runs while it is closed — the rule is on `AppLifecycleListener.onResume`, so a person bringing the app forward is what starts it. A store that has *never* synced is left alone, because the first one is a backfill of about a hundred paced requests and the first-run screen asks for it by name.
- **No child's answers in any exported file.** Answer text is stored and used to rank weak spots. It reaches exactly one screen — the per-question drill-down, where seeing what he typed is the whole point — and nothing the CSV or PDF writer imports can carry it. This bullet used to say "on screen or in a file"; the screen half was given up deliberately when the drill-down shipped, and `lib/dashboard/questions_screen.dart` records why.

## Known limits

- `recent_items` is walked page by page with the `offset` parameter StudyGo's own client was observed sending — observed, not guessed. The walk stops at `total_count`, at an empty page, or at a ten-page cap, and a run that fails part-way is reported as incomplete rather than silently short.
- Session refresh is not implemented: the token carries a `refresh_token` claim but the exchange endpoint has not been observed. Signing in again works.
- Windows is not built. iOS needs re-signing every seven days with a free Apple ID, or a paid Apple account.

## Developing

```bash
./tool/check.sh         # analyze + the whole suite, which is what CI runs
./tool/coverage.sh      # what the suite does not reach; read, not a gate
./tool/run_macos.sh     # build, kill the old process, relaunch
```

**A comment states a reason or a constraint; history goes in git.** The
rationale style here is the thing most worth keeping — several decisions are
enforced by tests that read the source, and the comments are why anyone can
tell an intentional choice from an accident. It is also 45% of the
hand-written lines, and the part that ages worst is the part that narrates
*change*: "this used to say X" is what `git log` is for, and a sentence about
what moved is stale the moment something moves again. Say why the code is the
way it is, and name the failure it prevents. Where the old behaviour *is* the
reason — a defect that would otherwise be reintroduced — keep it, and give it
the failure rather than only the date.

Two habits keep a comment attached to the right thing. Name a declaration,
never a line number or a count of lines: "the reason line 365 gives" is wrong
after the next edit above it. And put a new member *above* its neighbour's doc
block, never between a doc block and what it documents — a doc belongs to
whatever follows it, so an insertion there hands one declaration's explanation
to another without a warning, and every hover after that says the wrong thing.

Turn on the pre-commit hook once, per clone:

```bash
git config core.hooksPath tool/hooks
```

It runs `tool/check.sh` before each commit, and skips itself only when everything staged is on its short list of files the suite cannot read (this README, the licence, the plans) — a documentation fix should not wait for a suite that cannot have changed, and any file not on that list runs it. `git commit --no-verify` skips it for one commit. The suite is compilation-bound and takes somewhere between twenty-five seconds and a minute depending on what else the machine is doing, which is the honest reason the skip exists.

`.github/workflows/ci.yml` runs the same script on every push to `github.com/emrecdr/voortgang`, and has been green since it started running. It said **has never executed — there is no remote** until 2026-09-09, which was true when it was written and had stopped being true without anybody editing the sentence. The goldens live in their own macOS job there, because font rasterisation differs by platform and the images in `test/ui_preview/shots/` were rendered on macOS. That job runs weekly and from the Actions tab rather than on every push — since 2026-09-28, when it was 90% of the Actions bill — because the pre-commit hook already runs it, with the rest of the suite, before every commit; run it by hand after changing goldens on purpose. Platform builds are a separate workflow, `.github/workflows/build.yml` — a release APK on Linux, macOS and iOS on macOS — which runs only when the dependencies, a platform project or the workflows change, and is the only place Android is built.

`tool/har_report.py` summarises a browser HAR without printing any credential — how the API was mapped in the first place. `tool/scrub_fixture.py` strips identity from a captured response before it becomes a test fixture.

Design notes are in `docs/superpowers/`: the spec, and a plan per phase recording what was decided and why.

## Licence

MIT — see `LICENSE`. The parts most likely to be worth borrowing are the ones with no StudyGo in them: DST-correct local time bucketing, an append-only content-addressed store with a versioned parser and replay, and a metrics layer that refuses to merge two numbers it cannot reconcile.

The licence covers the code and nothing else. It grants no rights over StudyGo's service or data, and running this against an account is still subject to their terms — which the section above states plainly rather than works around. The design's own commitment, in spec §3.2, is to the request volume of one family reading their own data; that is a property of how it is run, and no licence can enforce it.
