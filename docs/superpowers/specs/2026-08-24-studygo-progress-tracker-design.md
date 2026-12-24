# Voortgang — Design

**Date:** 2026-08-24
**Status:** Implemented through Phase 7, plus the hardening and two metrics recorded in `../plans/2026-08-31-phase8-hardening-and-intent.md`. §4 was resolved on 2026-08-25; §8 was reconciled against the build on 2026-08-31, and §§5.2, 6 and 10 on the same day. Where a plan in `../plans/` contradicts a section here, the plan is the later record — several sections below are the original design and are marked where they no longer describe what was built.
**Author:** Design session (brainstorming)

## 1. Purpose

A private, family-use application that reads a child's StudyGo learning
activity and presents it as daily, weekly and monthly progress reports.

StudyGo offers no parent-facing progress view. The data exists — StudyGo's
own privacy policy confirms they record lists practised, time per activity,
and results per list — but it is not surfaced to a parent. This project
closes that gap.

**Primary user:** the parent. The child is aware of the tracking; the
application itself is the parent's view.

## 2. Requirements

### Must have

- Runs on both a mobile phone and a laptop.
- Distributable as a click-and-run artifact. No Python, Node.js, or
  interpreter installation required by the end user.
- Reports at three granularities: daily, weekly, monthly.
- Metrics: whether the child practised on a given day, minutes spent,
  questions answered, chapters/lists completed.
- Scores and accuracy trends per subject and per list, over time.
- Weak spots: specific items repeatedly answered incorrectly.
- Upcoming or assigned work not yet started.

### Explicitly out of scope (YAGNI)

- Multi-child support. One child. Add later if ever needed.
- Any hosted backend, account system, or cloud sync.
- Sharing, publishing, or exporting data to third parties.
- A child-facing UI. The child uses StudyGo itself.
- Push notifications from a server. Local notifications only.

## 3. Decisions and rationale

### 3.1 Data access route

Four routes were evaluated:

| Route | Verdict |
|---|---|
| Official API | Does not exist. No developer portal, no public docs. |
| Parent account | Does not exist. No parent role in the product. |
| Teacher account | **Rejected.** Only tracks lists the teacher assigns within their own group. The child's self-directed practice — the majority of activity — is invisible. Confirmed by the existence of a separate `api.teacher.studygo.com` host, indicating a distinct subsystem. |
| Direct account access | **Chosen.** Authenticate as the account holder and read the same endpoints the official web client reads. |

### 3.2 Legal and ethical posture

Recorded honestly, because it informs the design.

- StudyGo's terms prohibit spidering and scraping the platform, and
  prohibit third-party tools that take over content. This concern was
  raised with the user, who reaffirmed the direct-account approach. That
  is the user's decision to make regarding their own child's account and
  their own family's data.
- The design deliberately does **not** circumvent bot protection. No
  CAPTCHA solving, no TLS or fingerprint spoofing, no header forgery.
  Authentication is delegated to a genuine embedded browser engine.
  This is both the ethical boundary and — as it happens — the more
  robust architecture.
- Access volume is that of a single family reading their own data,
  a small number of requests per day. Not bulk extraction.
- Under GDPR Art. 15/20 the user has an independent right of access and
  portability over their child's personal data from Futurewhiz B.V.
  (the data controller). A portability request to `legal@futurewhiz.com`
  is a complementary, fully sanctioned route for historical backfill.

### 3.3 Framework: Flutter

One codebase targeting Android, iOS, macOS and Windows. Compiles to a
self-contained native binary, satisfying the no-interpreter requirement
by construction.

The load-bearing dependency is `flutter_inappwebview`, verified to
support Android, iOS, macOS and Windows with a working `CookieManager`
on each (Android `CookieManager`, `WKHTTPCookieStore` on Apple platforms,
Chrome DevTools Protocol on Windows). It also provides a headless
WebView for silent session refresh.

Flutter's first-party `webview_flutter` was rejected: mobile-only, which
would have collapsed the desktop half of the requirement.

### 3.4 Authentication: delegated to a real browser

The application opens StudyGo's genuine login page inside an embedded
WebView. The user types the credentials. The application then reads the
resulting session cookies from the WebView's cookie store and uses them
for subsequent API calls.

**Validated end-to-end.** A throwaway probe was built and run against the
live site on macOS 26.5.1 (Flutter 3.44.6, `flutter_inappwebview` 6.1.5).
A `HeadlessInAppWebView` loaded `https://studygo.com/nl/`, returned the
correct page title, and `CookieManager.instance().getCookies()` returned
**9 cookies** for the `studygo.com` domain. The core mechanism — headless
real-browser load plus cookie extraction — works on this toolchain.

One implementation note from the probe: `evaluateJavascript` does not
await promises and returns `null` for async expressions. Use
`callAsyncJavaScript` when JavaScript evaluation is needed.

Consequences:

- The application never handles, stores, or transmits a plaintext
  password. No credentials in source, config, or version control.
- Session material lives in the OS-protected cookie store, with any
  long-lived token in `flutter_secure_storage` (Keychain on Apple
  platforms, Credential Manager on Windows).
- Bot protection sees a real browser, because it is one. No arms race.

## 4. Critical open assumption — RESOLVED 2026-08-25

> **Does the StudyGo API return dated historical results, or only
> current state?**

This single question determines the architecture.

### Answer: yes, dated history exists. No server is required.

`GET /api/v3/recent_items` returns, against the live account:

```
{"recent_items":[ 20 × {
    "link":{"type":"topic","id":1780},
    "title":"Aanzichten en de bijbehorende bouwwerken",
    "item_count_display":"3 vragen",
    "subject":{"id":28,"name":"Wiskunde",...},
    "source":{"book_id":1462,"name":"Moderne wiskunde",...},
    "added_on_category":"Deze week",
    "last_touched":{"timestamp":1787590467,"display":"24 aug"}
 }], "total_count":105}
```

`timestamp` is epoch **seconds**; all six sampled values decode to exactly
the date their `display` claims. The first page alone spans **53 days**
(2 Jul – 24 Aug) and `total_count` reports **105** items.

**This resolves §4 in favour of the assumed branch**: each device syncs on
open and reconstructs the picture. No background scheduling, no server, no
device-to-device sync.

### The limitation this does not remove

`last_touched` is the *most recent* touch per topic, not a practice log. If
a topic was practised five times, four of those events are invisible. So:

| Metric | Available from history? |
|---|---|
| Did he practise today | **Partly** — max `last_touched`, for topics only. `streak.is_active` was read as "today" here and means *this week*; see §6 |
| Streak | **Yes** — `streak.count`, in **weeks** (13 at time of writing; read as days until 2026-12-22) |
| Which topics, which subjects, when | **Yes** — per-topic, to the second |
| Upcoming work | **Yes** — `items_overview.to_practice`, plus real scheduled lessons |
| Scores and accuracy | **Yes** — see the results endpoint below |
| Questions attempted / correct | **Yes** — `questions_total_count`, `correct_answers_count` |
| Minutes actually spent | **Yes** — `elapsed_time_in_seconds`, measured, not estimated |
| Repeat practice on one topic | **No** — `recent_items` collapses to the latest touch |

### The results endpoint

`GET /api/v3/public/exercises/{exercise_id}/results` returns a completed
attempt in full:

```
{"exercise":{
   "elapsed_time_in_seconds":248,      // measured effort
   "questions_total_count":3,
   "correct_answers_count":2,
   "incorrect_answers_count":1,
   "correct_answers_percentage":66,
   "localized_grade":"7",              // Dutch 1–10 grade
   "finished_at":"2026-08-23T15:59:20.000Z",
   "topic_id":1620, "topic_title":"De afstand van een punt tot een lijn (MW)",
   "chapter_id":162, "chapter_title":"Geodriehoek en passer",
   "subject":{"id":28,"name":"Wiskunde"},
   "breadcrumbs":[subject, book, chapter]
}}
```

This is per-attempt and dated, so it supersedes `recent_items` as the
primary source: accuracy trends, weak spots by topic, questions solved and
minutes spent all derive from it directly.

### The full data chain — CLOSED 2026-08-25

`/api/v3/public/topics/{id}?source=topic_detail` supplies the missing link:

```
{"topic":{
   "id":1620, "title":"De afstand van een punt tot een lijn (MW)",
   "exercises":[{"id":409016402,"finished_at":"2026-08-23T15:59:20.000Z"}],
   "last_practiced_at":"2026-08-23T15:59:20.000Z",
   "exercise_id":409016547,            // the next/in-progress attempt
   "exercise_progress_percentage":0,
   "difficult":false,                  // StudyGo's own weak-spot flag
   "chapter":{"id":17881,"title":"Lijnen en cirkels"},
   "parent_topics":[{"id":1618,"title":"Lijnen loodrecht tekenen",
                     "last_practiced_at":"2026-08-23T15:57:00.000Z",
                     "correctness_percentage":100,
                     "exercise_progress_percentage":100}]
}}
```

So the complete traversal is:

```
get_user_data          -> identity, streak
recent_items           -> topic ids + last_touched   (105 items, paginated)
  topics/{id}          -> exercise ids + finished_at + correctness_percentage
    exercises/{id}/results   -> grade, accuracy, elapsed seconds, counts
    exercises/{id}/questions -> per-question given_answers, is_correct
items_overview         -> what to practise next
tutoring/scheduled_lessons -> real diary dates
```

`questions` is the deepest level and the most useful for "weak spots to act
on": it returns what he actually typed. In the sampled attempt the wrong
answer was `"4mm"` where the expected answer was `"40"` — a units error,
not a conceptual one. That distinction is visible only at this level.

`qna_questions` returns an empty array for this account and can be ignored.

### Request volume — a real design constraint

Naively, a full sync is 1 + 1 + 105 + (attempts × 2) requests. That is far
too aggressive to run on every app open, and gratuitous load on someone
else's servers is exactly the kind of behaviour §3.2 commits us to avoid.

**Incremental sync is therefore mandatory, not an optimisation.** The
design:

1. Fetch `recent_items` (cheap, one call, gives `last_touched` per topic).
2. Fetch `topics/{id}` **only** where `last_touched` is newer than the
   stored snapshot — normally nothing, or one or two topics.
3. Fetch `results`/`questions` only for exercise ids not already stored.

First run is a one-time backfill of ~105 topic calls, which should be
paced. Steady state is a handful of requests per day.

**Snapshotting still earns its place**: a topic whose `last_touched`
advanced between two syncs was practised in between, which recovers
repeat-practice events the API otherwise discards.

**Evidence that history exists:**

- The 2016 WRTS Node client (`simplyGits/wrts`, the pre-rebrand product)
  called `GET /results/` and received an array in which every element
  carried a `created_at` timestamp — dated history, not current state.
  It also exposed `/lists/` and `/user.json`.
- That client authenticated with Rails idioms (`authenticity_token`,
  `user_account[email]`).
- The modern `api.studygo.com` returns the Rails default security header
  set (`x-permitted-cross-domain-policies: none`, `x-xss-protection: 0`,
  `vary: Accept`) with a zero-length `text/plain` 404 — consistent with
  Rails in API-only mode. The backend lineage appears continuous across
  the rebrand, and data models typically outlive frontend rewrites.

**If history exists** (assumed): each device syncs independently on open
and reconstructs the full picture. No background scheduling, no server,
no device-to-device sync. StudyGo remains the single source of truth and
the clients are stateless and idempotent.

**If only current state exists** (contingency): the application must
sample at least daily or lose data permanently. iOS makes this
unreliable — `BGAppRefreshTask` is scheduled at the system's discretion,
may be killed after roughly 30 seconds, and has documented failures to
fire. In that event the **laptop becomes the designated collector**
(desktop has no background execution restrictions) and phone/laptop
convergence becomes an unsolved problem requiring its own design round.

**Resolved** on 2026-08-25, by a HAR capture of the user's own browser
session: the API does return dated history. Nothing below is provisional any
longer.

## 5. Architecture

Six layers, each with one responsibility and a narrow interface.

```
+------------------------------------------------------+
|   Flutter app  ·  Android · iOS · macOS · Windows     |
+------------------------------------------------------+
|  6. UI            dashboard · charts · D/W/M reports  |
+------------------------------------------------------+
|  5. MetricsEngine  pure functions -> rollups, streaks |
+------------------------------------------------------+
|  4. Parser         raw JSON -> typed events, versioned|
+------------------------------------------------------+
|  3. SnapshotStore  SQLite · append-only raw JSON      |
+------------------------------------------------------+
|  2. StudyGoClient  session + endpoints -> raw JSON    |
+------------------------------------------------------+
|  1. SessionProvider  WebView login -> cookies         |
+------------------------------------------------------+
```

| # | Unit | Responsibility | Knows nothing about |
|---|---|---|---|
| 1 | SessionProvider | Present login, yield valid session, warn before expiry | StudyGo's data model |
| 2 | StudyGoClient | Given a session, call endpoints, return raw responses | Storage, parsing |
| 3 | SnapshotStore | Append raw responses with fetch timestamps. Never mutates. | What the JSON means |
| 4 | Parser | Raw JSON -> typed domain events. Versioned. | Where the data came from |
| 5 | MetricsEngine | Events -> all derived metrics. Pure functions, no I/O. | Persistence, network, UI |
| 6 | UI | Render rollups | Anything below layer 5 |

**Layer 3 gained a second job on 2026-08-31 and the row above is not quite
true any more.** `Preferences` holds what the user chose rather than what
StudyGo said, it is updated in place, and it is the one table in that file
with a setter. Two representations of one fact would have been the tidier
outcome — a settings file beside the database, leaving `SnapshotStore`'s
promise intact — and it was rejected because a second persistence mechanism
is a second thing to open, a second failure mode on launch, and a second
place to look. The append-only rule still holds where it means something: it
is a rule about evidence, and a preference is a decision.

### 5.1 Core principle: store raw, derive everything

The SnapshotStore is append-only and holds **unmodified** API responses.
Every metric is computed as a derived view.

Rationale:

- Recomputation. A new metric, or a bug in an existing one, can be
  applied retroactively across all history. Storing aggregates only
  makes the past unrecoverable.
- Upstream change resilience. When StudyGo alters its response format,
  the fix is a Parser change plus a replay — not a permanent data gap.
- Testability. MetricsEngine, being pure, is fully testable without
  network, database, or login.

### 5.2 Storage design

Drift (SQLite). As of 2.32.0 all native Flutter platforms are supported
with no additional native setup or bundled dependencies.

Drift's JSON1 support expresses the store-raw principle directly, using
generated columns that are *projections of* the raw JSON rather than
copies of it.

The sketch below is kept for the principle, not as a description of what was
built. The real schema is in `lib/store/database.dart`: **seven tables at
schema version 4**, with `sha256` and `firstFetchedAt` rather than the
`fetchedAt`
here, and projections of `$.topic.last_practiced_at` and
`$.exercise.finished_at` rather than a `created_at` that no response the app
stores actually carries.

```dart
class Snapshots extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get endpoint => text()();
  TextColumn get raw => text()();                    // untouched response
  DateTimeColumn get fetchedAt => dateTime()();
  TextColumn get createdAt =>
      text().generatedAs(raw.jsonExtract(r'$.created_at'))();
}
```

Indexed, queryable fields and a lossless archive, with no possibility of
the two diverging. Changing what is extracted re-projects all history.

**Encrypted at rest, and two pragmas that were missing.** Added Phase 9.

The file is encrypted with SQLite3MultipleCiphers under a 256-bit key held in
the same keychain as the session token. This section previously described a
store that held the child's name, his subjects, his timetable and every answer
he typed, in a plain file — twice over, since `ParsedEvents.payload` carries
what the parser derived and `Snapshots.raw` still carries the body it came
from. The threat model is now "can unlock the device" rather than "can read
the file": it defends against a stolen disk, a backup or a synced folder, and
not against someone at the unlocked machine. The cost is that a lost keystore
entry now costs the history as well as the login — see §8.4.

Two things this section implied and the code did not do until Phase 9. The
four `references(Snapshots, #id)` declarations were **not enforced at
runtime**: `foreign_keys` is off per connection by default and drift never
turns it on, so `pragma foreign_keys` read 0 on the live store and an orphan
row inserted cleanly. And the journal was `delete` rather than WAL, so a
writer blocked readers — irrelevant at the four-request steady state and not
during a first backfill. Both are set in `beforeOpen` now.

## 6. Metrics

Computed by MetricsEngine as pure functions over parsed events.

| Metric | Definition |
|---|---|
| Practised today | Any activity event with a timestamp in the local day |
| Minutes | Sum of activity duration, bucketed by day/week/month |
| Questions answered | Count of answer events |
| Lists/chapters completed | Count of completion events |
| Streak | Consecutive days with at least one activity event |
| Accuracy | Correct answers / total, per subject and per list |
| Trend | Accuracy over a rolling window, per subject |
| Weak spots | Items ranked by incorrect-answer frequency, recency-weighted |
| Not started | Assigned or due items with no associated activity event |

All bucketing uses the device's local timezone. Day boundaries are
local midnight.

**Added after Phase 7**, and recorded here because the table above read as
the whole list:

| Metric | Definition |
|---|---|
| Fading topics | Topics answered well and not practised since, ranked by a two-parameter decay. Disjoint from weak spots by construction: errors are the more urgent framing, so a topic is never in both |
| Time per correct answer | Session time over answers that were right. The only metric relating effort to outcome |
| Weekly aim | Days this week with a finished exercise, against a target somebody chose |

Two of those need a caveat this section did not previously have to make.

**The streak is a pair, not a number.** `StreakStatus` carries this app's
count and StudyGo's side by side and has no field that merges them, because
any merge rule would produce a number a parent could not get an explanation
for. **They are not even in the same unit.** `streak.count` was taken for
consecutive days from the one capture this section was written against. On
2026-12-22 the stored profiles showed eighteen consecutive weeks, UTC Monday
to Sunday, each exactly one higher than the last, and `is_active` false only
early in a week, before its first practice. So StudyGo's is weeks with any
practice, including kinds the exercise endpoints never show, and ours is days
in a row with a finished exercise. Neither bounds the other, and the
comparison this section used to describe is gone.

**The weekly aim is the first input to layer 5 that is not an observation.**
Everything else here is derived from what StudyGo said; a target is what
somebody wanted, and it arrives from [Preferences] rather than from the event
stream. The engine method is still pure — the goal is a parameter — but the
layer is no longer a function of the snapshots alone, and that is a change to
what §5 claims rather than an addition to it.

## 7. Platform matrix and packaging

| Target | Build/install | Cost | Known issue |
|---|---|---|---|
| Android | Build APK, sideload | Free | Requires enabling install from unknown sources once |
| macOS | Build locally, double-click | Free | See 7.1 |
| Windows | Build locally, double-click | Free | See 7.2 |
| iOS | Xcode | Free w/ weekly re-sign, or $99/yr Apple Developer for TestFlight | Apple policy, unavoidable |

### 7.1 macOS: Gatekeeper and entitlements

- **Gatekeeper.** Unsigned apps *downloaded from the internet* are
  quarantined and fail with "app is damaged". The quarantine attribute
  is applied by the downloading application. A binary **built locally on
  the target Mac is never quarantined** and launches by double-click.
  Therefore: build locally, do not transfer the built artifact over the
  network. Proper signing/notarization ($99/yr) is only required for
  distribution to others, which is out of scope.
- **Network entitlement.** *(Verified empirically against a generated
  Flutter 3.44.6 project.)* The macOS template ships:

  ```
  DebugProfile.entitlements : app-sandbox, cs.allow-jit, network.server
  Release.entitlements      : app-sandbox
  ```

  `com.apple.security.network.client` is in **neither** file.
  (`network.server` exists only so the Dart VM debugger can attach; it
  does not permit outgoing requests.) Without it, every request fails
  with `SocketException: Connection failed (OS Error: Operation not
  permitted, errno = 1)`. Flutter's documentation states you *"must add
  [it] if you make any network requests"* and that you *"should always
  make identical changes to both files."* Add it to **both** in Phase 1.

### 7.2 Windows: WebView2 Runtime

The embedded browser requires Microsoft's WebView2 Runtime. Shipped
in-box with Windows 11; may be absent on Windows 10. The application
must check at startup and present a first-run screen guiding
installation rather than crashing:

```dart
if (defaultTargetPlatform == TargetPlatform.windows) {
  final available = await WebViewEnvironment.getAvailableVersion();
  if (available == null) { /* show runtime-required screen */ }
  webViewEnvironment = await WebViewEnvironment.create(...);
}
```

## 8. Dependencies

**Reconciled with `pubspec.yaml` on 2026-08-31.** What follows had drifted
into a plan rather than a description: it named three packages the build does
not contain and gave the wrong version for a fourth, while omitting four it
does. That mattered — this is the table §8.1 and the Phase 1 handover send a
reader to before changing a pin. `test/pubspec_matches_spec_test.dart` now
fails when the two disagree.

| Need | Package | Version | Notes |
|---|---|---|---|
| Embedded browser | `flutter_inappwebview` | **6.1.5 (pinned exactly)** | See 8.1 — do not float this constraint |
| Session storage | `flutter_secure_storage` | **10.3.1 (pinned exactly)** | Keychain / Credential Manager. 11.0.0 exists and was backed out in Phase 1; see 8.3 |
| Database | `drift` | ^2.34.3 | Zero native setup |
| SQLite | `sqlite3` | ^3.9.3 | Via drift's native build hooks; **not** `sqlite3_flutter_libs` |
| HTTP | `http` | ^1.2.0 | |
| Hashing | `crypto` | ^3.0.7 | Snapshot content addressing |
| App data directory | `path_provider` | ^2.1.6 | The only way to ask the platform where app data belongs |
| Charts | `fl_chart` | ^1.2.0 | MIT. Degrades above ~5k points; our volumes are far below |
| PDF reports | `pdf` | ^3.13.0 | **Without `printing`.** That package exists to display or print a document and pulls platform plugins to do it; composing bytes and writing a file needs neither |
| Sharing a file | `share_plus` | ^13.3.0 | |
| Picking a backup to restore | `file_selector` | ^1.1.0 | The Flutter team's own, from `flutter/packages`, with maintained Android, iOS and macOS implementations. Needed because a backup has to come back *in*: `share_plus` only sends, and on Android the app documents directory is private, so a parent cannot put a file where the app could find it. Chosen over `file_picker`, which is third-party and pulls a far wider surface for the one dialog this uses |
| Dutch and English | `flutter_localizations` | sdk | Ships with the SDK; no native surface. Brings `intl`, which is why the hand-written month and weekday tables in `copy.dart` are gone — see 8.5 |
| Plural rules | `intl` | any | Arrives with `flutter_localizations` and is named because generated code under `lib/l10n/` imports it directly. `any` rather than a range, because the SDK pins it and a second constraint could only conflict |

Named in earlier drafts and deliberately **not** in the build:

| Package | Why not |
|---|---|
| `flutter_local_notifications` | Never added. No phase shipped notifications |
| `printing` | Native surface bought nothing — see the `pdf` row and the comment in `pubspec.yaml` |
| `csv` | The writer is ~500 lines in `lib/export/csv_export.dart`, because the dialect question — Dutch-Excel semicolons and comma decimals versus RFC 4180 — is the whole problem and a package would have decided it for us |
| `sqlite3_flutter_libs` | Latest release is `0.6.0+eol`, "Not used anymore" per its own author |

`sqlite3_flutter_libs` must **not** be added. Its latest release is
`0.6.0+eol`, described by its own author as *"Not used anymore"* — it is
obsolete precisely because drift no longer needs a native companion.

### 8.1 flutter_inappwebview: pin to 6.1.5 stable

This choice was made empirically, and the reasoning is non-obvious.

- Flutter 3.44 makes **Swift Package Manager the default** dependency
  manager for iOS/macOS, replacing CocoaPods.
- Stable `flutter_inappwebview` 6.1.5 (published 2024-10-08) has **no**
  `Package.swift`, so Flutter falls back to CocoaPods for it. This works.
- `6.2.0-beta.3` (2026-02-04) **does** add SPM support — but **fails to
  compile for macOS**. Its `Package.swift` declares `.macOS("10.14")`
  and the build dies in `WebAuthenticationSession.swift:85` with
  *"requires 'presentationAnchor(for:)' to be available in macOS 10.14
  and newer"*. Raising the app's `MACOSX_DEPLOYMENT_TARGET` to 11.0 does
  **not** fix it — the app's target does not propagate to the SPM
  package build. Reproduced twice.
- Therefore: **6.1.5 exactly**, not `^6.1.5` — a caret constraint can
  resolve forward onto the broken beta.

**CocoaPods deadline, correctly stated:** the CocoaPods registry becomes
read-only on 2 December 2026. Per Flutter's announcement *"existing
builds will still work"* — no new pods can be published, but consumption
continues. This is a migration to schedule, not an emergency. Revisit
when `flutter_inappwebview` ships a stable release with working SPM
support.

### 8.2 Verified environment prerequisites

Established by running the toolchain, not assumed — and therefore dated, because
a measurement of the outside world expires. Re-run 2026-09-10; three rows had
gone stale without anybody editing them, and the third is build-blocking.

| Requirement | State | Action |
|---|---|---|
| Flutter / Dart | 3.44.6 / 3.12.2 when written; **3.47.3 / 3.13.3 on 2026-09-10** | — |
| Android SDK **36** | was 35 — build-blocking; **gone again on 2026-09-10** | `~/Library/Android/sdk` does not exist and `android/local.properties` names `/opt/homebrew/Caskroom/android-platform-tools/37.0.1`, which holds `platform-tools/` and nothing else — no platforms, build-tools, NDK or accepted licences. `flutter build apk` fails at NDK 28.2, `flutter doctor` reports the cmdline-tools component missing. macOS and iOS both build. `local.properties` is gitignored, so this is the machine rather than the repository |
| CocoaPods | 1.16.2 on Apple's deprecated system Ruby 2.6.10, broken with the ffi/arm64 error | **replaced with Homebrew CocoaPods 1.17.0** (own Ruby 4.0.6) |
| `dart` on PATH | Homebrew's dart shadowed the Flutter SDK's | put `flutter/bin` first in PATH — **regressed by 2026-09-10**: `which -a dart` finds `/opt/homebrew/bin/dart` (3.12.2) ahead of `~/development/flutter/bin/dart` (3.13.3), so a bare `dart analyze` runs an analyzer a minor version behind the one `flutter analyze` uses |
| Free disk | hit 100% (118 MiB) mid-build; Xcode failed with *"volume out of space"* | keep headroom; Xcode/SPM builds are space-hungry |

**Platform builds: `.github/workflows/build.yml`, since 2026-09-26.** Until
then no job compiled a platform — `ci.yml` and the pre-commit hook both run
analyzer and tests only — so CI stayed green through the whole of 2026-09-10
while `flutter build apk` could not run on this machine at all. The build
workflow makes a release APK on Ubuntu and both Apple builds on macOS, and is
**the only place Android is built**, since this machine still has no SDK (row
above). Its first run, `20c1963`, was green: Android 10 minutes, macOS and iOS
4 together.

It runs only when `pubspec.*`, `android/`, `ios/`, `macos/` or the workflows
change. The repository was private then and a macOS minute cost about ten Linux
ones; the goldens job alone came to 184 macOS minutes in the thirty days
before, and 17 of the 173 commits in that window touched anything a platform
build compiles against. CI's toolchain pin moved from 3.44.6 to 3.47.3 the
same day, after seventeen days of verifying on one version what was written
on another.

On 2026-09-28 GitHub stopped starting jobs for want of minutes, and the
goldens job moved to weekly and on demand: it was ~90% of the spend and
duplicated the pre-commit hook, which runs the whole suite — rendered tags
included — before every commit.

Do **not** install CocoaPods with `sudo gem install`. Homebrew's build is
native arm64 and carries its own Ruby, which is what makes it work.

`fl_chart` chosen over Syncfusion: Syncfusion's free tier is a
*commercial community licence* with revenue and headcount conditions.
An MIT licence with no conditions is preferable for a personal tool.

### 8.3 flutter_secure_storage: pin to 10.3.1

Recorded on 2026-08-31, because it never was. The Phase 1 handover says this
pin is "a deliberate workaround for a verified upstream incompatibility. See
design spec §8.1 and §8.2" — and neither section mentions the package. The
original failure is lost.

The pin is not arbitrary, though. Phase 1 specified `^11.0.0`, someone hit
something real, and it came down to an exact 10.3.1. What re-checking
establishes:

- 11.0.0 (2026-08-06) resolves against this project, `flutter analyze` is
  clean, and the full suite passes. Nothing in the Dart surface breaks.
- Its breaking changes are Android-native: minSdk to API 24, compileSdk to
  37, and the removal of the `RSA_ECB_PKCS1Padding` and
  `AES_CBC_PKCS7Padding` ciphers.
- **The data migration is one-way and ordered.** Anything written under the
  removed ciphers is unreadable on 11.x. v10 is the step that rewrites it
  under `RSA_ECB_OAEPwithSHA_256andMGF1Padding` and `AES_GCM_NoPadding`, so
  running 10.3.1 first is the correct path to 11, not an obstacle to it.
- The Android build **was** verified, once the machine had disk again, and
  this is where the lost reason turns up. Against `compileSdk 36` — Flutter
  3.44's default, which `android/app/build.gradle.kts` inherits via
  `flutter.compileSdkVersion` — the APK still builds, but Flutter warns:

      The plugin flutter_secure_storage requires Android SDK version 37 or
      higher. Your project is configured to compile against Android SDK 36.

  A warning, not an error, and the worse kind for it: an SDK mismatch of
  that shape surfaces as a runtime `NoSuchMethodError`, not a failed build.
  On 2026-08-24 the machine had SDK 36 as its newest platform — §8.2 records
  installing it — so there was no `compileSdk = 37` to move to. That is
  almost certainly the incompatibility nobody wrote down.

- **The fix is one line, and it works.** With `compileSdk = 37` in
  `android/app/build.gradle.kts`, the warning is gone and the APK builds
  clean; the only thing left was the Gradle 8.13 notice, unrelated
  to this package and since dealt with by raising Gradle to 8.14. `android-37.0` is
  installed on this machine now. `minSdk` needs no change — v11 requires API
  24 and Flutter 3.44 already defaults there.

**Not taken, deliberately.** Every axis that can be tested here passes, and
the one that cannot is the one the package exists for: a keystore round-trip
on a real Android device. Phase 2's Android verification has never been done,
so the app may never have run on Android at all. Against that, the gain is
nil — the one `AndroidOptions` field this app sets is `resetOnError`, so
10.3.1 already uses the modern ciphers by default, and 11.0.0 adds biometric
confirmation and Linux/macOS keyring fixes that nothing here needs.

**`resetOnError: false`, on every call.** 10.3.1's default is true, and with
it an Android read that throws deletes the entry and answers null — which
`DatabaseKeyStore.loadOrCreate` reads as a first run, minting a new key under
which the existing store can never be opened. The plugin keeps one storage
object per preferences file and takes its configuration from the first call a
process makes, so all three stores pass it or none of them reliably do. A key
store that cannot answer now says so (`KeystoreUnavailable`, with Try again),
and the parent's confirmed "start again" is the one place the plugin is
allowed to reset itself (`DatabaseKeyStore.forget`). Read from the plugin's
Java source and pinned by `keystore_options_test.dart`; not yet exercised on
a device. Whoever takes 11.0.0 should check the default has not moved.

A change with verified zero benefit and unverifiable risk is not worth
making. What was worth having is this paragraph: the upgrade is now a
five-minute job — raise `compileSdk`, bump the pin — for whenever there is a
reason to do it.

### 8.4 SQLite3MultipleCiphers, via a build hook rather than a pod

Selected in `pubspec.yaml` with `hooks: user_defines: sqlite3: source:
sqlite3mc`. **This is the whole cost, and §8's earlier reasoning about it was
wrong by the time anyone read it.**

Phase 8 deferred encryption because SQLCipher "costs a CocoaPods pod on Apple
platforms three months before the registry goes read-only". `package:sqlite3`
3.x builds its native library through Dart build hooks, so the cipher build is
a compiler input: no pod, no Gradle change, nothing new in
`.flutter-plugins-dependencies`. drift has documented SQLite3MultipleCiphers
as the supported route since 2.32.0, and `sqlcipher_flutter_libs` has been
inert since its own 0.7.0. This project was already on drift 2.34.3 and
sqlite3 3.5.2 — past both thresholds — with `hooks` and `code_assets` already
transitive in `pubspec.lock`.

Verified at the pinned versions on 2026-08-31: macOS ships
`sqlite3mc.framework`, the APK ships `libsqlite3mc.so` for three ABIs, and
`flutter test` links it on the host too, so the suite exercises the same
library the app does rather than a plaintext stand-in.

Two costs worth writing down. `libsqlite3mc.so` is ~2.0 MB per ABI against
~1.2 MB for the plain build. And SQLite itself is public domain where
SQLite3MultipleCiphers is not — permissive, but a licence this repository now
depends on, which the MIT `LICENSE` file does not by itself cover.

**The risk this accepts.** There is deliberately no second copy of the key and
no recovery phrase; either would be a way in weaker than the keystore, which
is the whole thing being relied on. Losing the keystore entry therefore costs
the history, and recovery is a re-sync — which recovers most of it, but not
`Observations`, whose whole content is that a topic was *unchanged* at a given
moment. No future request can re-establish that.

### 8.5 Localisation: gen-l10n, and why not `DateFormat`

ARB files under `lib/l10n/`, generated by the SDK's own `gen-l10n` on every
`pub get`. English is the template and the fallback; Dutch is added beside it,
so a message missing from `app_nl.arb` renders the English one rather than a
blank.

**`copy.dart` takes an `AppLocalizations` as a parameter rather than reading
one from a `BuildContext`.** That file is documented as pure — "nothing here
reads a clock or takes a locale" — and `pdf_export.dart` calls it with no
widget tree at all. The bundle is threaded exactly as the reference instant
already is: supplied by the caller, never ambient. `lookupAppLocalizations` is
generated as a synchronous top-level function, which is what makes that
possible.

**Month and weekday names live in the ARB, not in `intl`'s `DateFormat`.**
`DateFormat.EEEE` was tried first and reverted: it resolves names from a global
table that `initializeDateFormatting` populates, so it throws
`LocaleDataException` until something has done that — normally
`GlobalMaterialLocalizations`, which needs a widget tree. Ambient global state
is the thing this layer refuses, and the export path has no tree to have
populated it. Thirty-one strings in the bundle cost less than a hidden
initialisation order.

**One bug the conversion exposed.** `relativeDayPhrase` decided whether to add
a preposition by comparing its own output to the literal `'today'`. Correct in
English, and silently wrong in every other language — the comparison would
never match, so every day would have taken the preposition. It reads the day
count now.

**Completed 2026-09-01.** Every parent-facing string is in the bundle; the
debug shell stays English on purpose, being a diagnostic surface. Three things
the conversion exposed that were not translation problems:

- `relativeDayPhrase` decided whether to add a preposition by comparing its own
  output to the literal `'today'`. Correct in English, silently wrong
  everywhere else.
- `lookupAppLocalizations` throws for any locale it does not know. Correct
  inside the delegate, which only ever sees a matched locale; wrong for the one
  caller that reads the device's raw one, where it would crash inside the
  handler whose job is to explain a failure. `lib/l10n/strings.dart` guards it.
- A `preferences` table created by the v3 → v4 step carries *today's*
  definition, so the v4 → v5 column add ran twice and failed. Guarded on
  `from >= 4`; the existing migration test caught it on the first run.

A language setting was added with it (schema v5), because the app can now be in
a language its owner does not read — following the device is the right default
and the wrong place to be stuck.

## 9. Implementation phases

Sequenced by risk, highest first. The riskiest assumption is proven
end-to-end before any polish is built.

| Phase | Deliverable | Risk |
|---|---|---|
| 0 · Recon | HAR analysis: endpoint map, auth scheme, **history verdict** | Blocking |
| 1 · Walking skeleton | WebView login -> cookie capture -> one authenticated call -> raw JSON to console. Runs on Android and macOS. Entitlements and WebView2 check wired. | **Highest** |
| 2 · Persistence | Drift SnapshotStore, append-only, JSON1 generated columns | Low |
| 3 · Parser | Raw -> typed events, versioned; golden-file tests from real snapshots | Medium |
| 4 · Metrics | All metrics from section 6. Pure, TDD, no I/O. | Low |
| 5 · UI | Dashboard, trends, weak spots, report views | Low |
| 6 · Reports | PDF/CSV export. *The scheduled daily notification was dropped: it needs background sync, which §4 rules out* | Low |
| 7 · Packaging | Local release builds both platforms; first-run flows | Medium |

Phase 1 is deliberately crude — console output, no UI, no database. Its
sole purpose is to answer *does this work at all* in the smallest
possible artifact. If Phase 1 fails, phases 2-7 are void.

## 10. Testing strategy

- **MetricsEngine (layer 5):** exhaustive unit tests. Pure functions
  over fixture event lists. Covers timezone boundaries, streak breaks,
  empty days, partial weeks, month boundaries.
- **Parser (layer 4):** golden-file tests. Real API responses committed
  as fixtures (with identifiers scrubbed). When StudyGo changes format,
  these fail loudly and specifically instead of charts silently
  emptying.
- **SnapshotStore (layer 3):** in-memory SQLite, verifying append-only
  behaviour and generated-column projection.
- **Layers 1-2:** thin by design; verified manually in Phase 1 and by a
  small number of integration tests against recorded responses. No
  automated tests hitting StudyGo's live servers.

Four kinds of test were added after Phase 7 that this list did not
anticipate, and each exists because something it would have caught had
already happened:

- **Source-reading guards.** Dart has no reflection in a Flutter test, so
  several properties are asserted by reading the source: that `lib/metrics/`
  contains no clock, that `pw.Text` is written in exactly one place, that
  every exactly-pinned package names a spec section that mentions it, that
  `endpoint_sweep.dart` spells out no path the catalogue should own.
- **Accessibility guidelines.** `flutter_test` ships four and this project
  used none until 2026-08-31, when the first run found two tap targets under
  the 48dp floor. Contrast and overflow are checked in both brightnesses.
- **Migration tests.** Each schema step is exercised against a database built
  from that version's DDL, captured verbatim rather than derived — a
  migration test built from today's definitions asserts that today equals
  today.
- **Guards on optimisations.** The dashboard memoises its derived report; a
  test asserts that a tick of the sync counter returns the identical widget
  and that moving the period does not, because an unguarded optimisation is
  one refactor from being decorative.

**Nothing ran any of this automatically until 2026-08-31**, when a pre-commit
hook and a CI workflow landed together — both calling `tool/check.sh`, so they
cannot drift into checking different things.

The workflow's first execution, on the first push, failed and was right to.
It found that the split between its two jobs was drawn on the wrong axis:
goldens went to macOS because font rasterisation differs by platform, while
`textContrastGuideline` stayed on Linux and samples rendered pixels for
exactly the same reason. It reported 2.35 against a required 4.5 for text
whose real colours are 8.7:1, having sampled an antialiased edge rather than a
covered glyph. **The category is "tests that read rendered pixels", not
"goldens"**, and a `rendered` tag now carries both to the same job.

That left the contrast question with no platform-independent answer, so
`test/dashboard/contrast_test.dart` computes the ratio from the palette
directly — every foreground/background pair the app actually puts together, in
both brightnesses. The rendered guideline still runs on macOS, where it can
catch a widget using a pair nobody declared.

## 11. Risks

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| API returns no history | Medium | High — forces daily sampling, laptop-as-collector, sync problem | Phase 0 resolves before build |
| StudyGo changes response format | High over time | Medium | Raw snapshots + versioned parser + golden tests = fix and replay |
| Session expiry / re-login friction | Medium | Low | **Shipped:** an expiry warning in the dashboard header, plus visible re-login. Headless refresh was *not* built — the JWT carries a `refresh_token` claim but no capture shows the exchange endpoint, so it was not guessed |
| Terms-of-service enforcement | Low | High — account action | Minimal request volume; no bot-protection circumvention; GDPR export as independent fallback |
| iOS signing friction | Certain | Low | Accept weekly re-sign, or pay $99/yr |
| Windows 10 lacks WebView2 | Medium | Low | Startup check + guided first-run |

## 12. Open questions

1. ~~**Does the API return dated history?**~~ **Answered 2026-08-25:**
   yes — see §4.
2. ~~What is the modern auth scheme: Rails session cookie, or a bearer
   token issued to the SPA?~~ **Answered:** neither. An `x-auth-token`
   header carrying the raw cookie value, with no scheme prefix.
3. Does "chapters finished" map to a distinct content type from
   vocabulary lists? The user's requirements mention chapters, implying
   the textbook/summaries subsystem alongside vocabulary. May mean
   multiple endpoints with different shapes.
4. Should the GDPR portability export be ingested as a backfill source
   for history predating whatever the API exposes? Deferred until the
   export is received.
