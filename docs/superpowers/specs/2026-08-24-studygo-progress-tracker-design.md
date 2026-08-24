# StudyGo Progress Tracker — Design

**Date:** 2026-08-24
**Status:** Approved design, pending Phase 0 verification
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

Consequences:

- The application never handles, stores, or transmits a plaintext
  password. No credentials in source, config, or version control.
- Session material lives in the OS-protected cookie store, with any
  long-lived token in `flutter_secure_storage` (Keychain on Apple
  platforms, Credential Manager on Windows).
- Bot protection sees a real browser, because it is one. No arms race.

## 4. Critical open assumption

> **Does the StudyGo API return dated historical results, or only
> current state?**

This single question determines the architecture.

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

**Resolution:** Phase 0, via HAR capture of the user's own browser
session. Until resolved, everything below is provisional.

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
| 1 | SessionProvider | Present login, yield valid session, refresh headlessly on expiry | StudyGo's data model |
| 2 | StudyGoClient | Given a session, call endpoints, return raw responses | Storage, parsing |
| 3 | SnapshotStore | Append raw responses with fetch timestamps. Never mutates. | What the JSON means |
| 4 | Parser | Raw JSON -> typed domain events. Versioned. | Where the data came from |
| 5 | MetricsEngine | Events -> all derived metrics. Pure functions, no I/O. | Persistence, network, UI |
| 6 | UI | Render rollups | Anything below layer 5 |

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
copies of it:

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
- **Release entitlements.** Flutter's macOS template includes
  `com.apple.security.network.client` in `DebugProfile.entitlements` but
  **not** in `Release.entitlements`. Networking then works throughout
  development and fails silently in release builds. Add it to
  `Release.entitlements` in Phase 1.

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

| Need | Package | Notes |
|---|---|---|
| Embedded browser | `flutter_inappwebview` | Verified Android/iOS/macOS/Windows + CookieManager + headless |
| Database | `drift` | >= 2.32.0, zero native setup |
| Session storage | `flutter_secure_storage` | Keychain / Credential Manager |
| Charts | `fl_chart` | MIT. Degrades above ~5k points; our volumes are far below |
| Notifications | `flutter_local_notifications` | Includes macOS and Windows; supports scheduled daily |
| PDF reports | `pdf` + `printing` | All target platforms |

`fl_chart` chosen over Syncfusion: Syncfusion's free tier is a
*commercial community licence* with revenue and headcount conditions.
An MIT licence with no conditions is preferable for a personal tool.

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
| 6 · Reports | PDF/CSV export, scheduled daily notification | Low |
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

## 11. Risks

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| API returns no history | Medium | High — forces daily sampling, laptop-as-collector, sync problem | Phase 0 resolves before build |
| StudyGo changes response format | High over time | Medium | Raw snapshots + versioned parser + golden tests = fix and replay |
| Session expiry / re-login friction | Medium | Low | Headless WebView refresh; fall back to visible login |
| Terms-of-service enforcement | Low | High — account action | Minimal request volume; no bot-protection circumvention; GDPR export as independent fallback |
| iOS signing friction | Certain | Low | Accept weekly re-sign, or pay $99/yr |
| Windows 10 lacks WebView2 | Medium | Low | Startup check + guided first-run |

## 12. Open questions

1. **Does the API return dated history?** — Phase 0. Blocking.
2. What is the modern auth scheme: Rails session cookie, or a bearer
   token issued to the SPA? Affects SessionProvider only.
3. Does "chapters finished" map to a distinct content type from
   vocabulary lists? The user's requirements mention chapters, implying
   the textbook/summaries subsystem alongside vocabulary. May mean
   multiple endpoints with different shapes.
4. Should the GDPR portability export be ingested as a backfill source
   for history predating whatever the API exposes? Deferred until the
   export is received.
