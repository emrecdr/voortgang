# StudyGo Tracker — Phase 2: Persistence and Incremental Sync

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Persist every StudyGo response verbatim in an append-only local database, and keep it current with a sync that fetches only what changed.

**Architecture:** Builds layer 3 (SnapshotStore) of the six-layer architecture, plus the sync orchestration that drives layers 1–2. **Parser (layer 4) and MetricsEngine (layer 5) are explicitly out of scope** — they are Phases 3 and 4. Nothing in this phase interprets a response body beyond the two fields sync needs to decide what to fetch next.

**Tech Stack:** Flutter 3.44.6 / Dart 3.12.2, `drift` 2.34.3, `sqlite3` 3.5.2, existing `http` and `flutter_secure_storage` pins.

**Spec:** `docs/superpowers/specs/2026-08-24-studygo-progress-tracker-design.md` §4, §5.1, §5.2, §10.

## Global Constraints

Carried forward from Phase 1 — all remain in force:

- `flutter_inappwebview` pinned to **`6.1.5`** exactly, `flutter_secure_storage` to **`10.3.1`**, AGP **8.11.1** / Gradle **8.13**. Every one is a deliberate workaround for a verified upstream incompatibility. Do not "upgrade" them.
  - **Corrected 2026-08-31.** Two thirds of that sentence did not survive checking. Gradle is now **8.14** — the AGP coupling it was said to have was tested and was not real. `flutter_secure_storage`'s reason was never recorded anywhere; it has since been re-derived (a `compileSdk` mismatch) and written down in spec §8.3. Only `flutter_inappwebview` 6.1.5 rests on a failure anyone actually reproduced. For the live state read `pubspec.yaml`, which now carries the reasoning beside each pin.
- Never log, persist, or transmit cookie or token **values**. Names, lengths and shapes only. This property holds across the whole branch today and must survive this phase.
- No endpoint enumeration or spidering. Every endpoint used here was observed being called by StudyGo's own client. Do not probe for new paths.
- Never attempt a StudyGo login as an agent; never fabricate credentials.

New to this phase:

- Use **`drift`**, **not `drift_flutter`**. Verified 2026-08-25: `drift_flutter` transitively pulls `sqlite3_flutter_libs 0.6.0+eol` and `sqlcipher_flutter_libs 0.7.0+eol`, both end-of-life. Plain `drift` resolves `sqlite3 3.5.2`, which depends on `hooks` and builds SQLite through Dart's native build hooks instead.
- Auth is `x-auth-token: <raw JWT>`. **Not** `Authorization: Bearer`, which returns 401 `invalid_token`.
- **Pace requests.** A full backfill is ~105 topic calls plus per-exercise fetches. See Task 5.

---

### Task 1: Prove Drift runs on both platforms before building on it

Risk-first, exactly as Phase 1 was sequenced. The native-assets path is new enough that "it resolves in pub" is not evidence it links, and discovering that after building a schema, a sync engine and their tests would waste all of it.

**Files:**
- Modify: `pubspec.yaml`
- Create: `lib/store/database.dart`, `tool/db_probe.dart`

**Interfaces:**
- Consumes: nothing
- Produces: an `AppDatabase` that opens, writes and reads on macOS and Android

- [x] **Step 1: Add the dependencies**

```bash
flutter pub add drift sqlite3
flutter pub add dev:drift_dev dev:build_runner
```

Confirm `sqlite3_flutter_libs` is **absent** from `pubspec.lock`:

```bash
grep -c "sqlite3_flutter_libs" pubspec.lock   # must print 0
```

- [x] **Step 2: Minimal schema that opens a file**

A single throwaway table. The real schema is Task 2; this step only answers *does SQLite link and run*.

- [x] **Step 3: Probe entry point, run on macOS**

Follow the `lib/keystore_probe.dart` pattern from Phase 1 — a standalone `main()` that needs no credentials, prints `PROBE|` lines, and can be built directly:

```bash
flutter build macos --debug -t tool/db_probe.dart
```

- [x] **Step 4: Run the same probe on Android**

This is the step most likely to fail, and the one Phase 1 never completed. Android's system SQLite is not reliably `dlopen`-able, which is the entire reason `sqlite3_flutter_libs` existed.

**If Android fails here, STOP and report.** Do not silently add the EOL package to make it pass — that is a spec-level decision, not an implementation detail. Record the exact linker error.

**Verification:**
- [x] `PROBE|OK` on macOS — sqlite 3.53.4, JSON1 available
- [x] `PROBE|OK` on Android (emulator-5554, API 35) — sqlite 3.53.4, JSON1 available

**Result 2026-08-25:** both platforms pass with `drift` alone. The bundled
build is 3.53.4 on both, newer than macOS's system library, which confirms
the native build hooks are compiling SQLite rather than linking whatever
the OS ships. No EOL package was needed.

`flutter run -d emulator-5554` could not attach to the VM service
(`Connection closed before full header was received`). That is a tooling
issue, not a probe failure: installing the APK and reading `adb logcat`
shows the probe running correctly. Use logcat for Android verification.

---

### Task 2: The snapshot schema

Content-addressed, append-only. Two tables rather than one, because the same response fetched twice should not store the body twice — but the *fact* that it was fetched twice is exactly what recovers repeat practice (spec §4).

**Files:**
- Modify: `lib/store/database.dart`
- Create: `test/store/database_test.dart`

**Interfaces:**
- Consumes: `RawResponse` from `lib/api/studygo_client.dart`
- Produces: `SnapshotStore` with `record()`, `latestFor()`, `observationsFor()`

- [x] **Step 1: Write the failing tests first**

Against `NativeDatabase.memory()`. Cover:
- recording a response stores it and returns a snapshot id
- recording the *same* endpoint and body twice stores **one** snapshot row and **two** observation rows
- recording the same endpoint with a *changed* body stores two snapshot rows
- `latestFor(endpoint)` returns the most recently observed body
- nothing in the store mutates a previously written `raw` value

- [x] **Step 2: Define the tables**

```dart
/// Deduplicated response bodies. One row per distinct (endpoint, body).
class Snapshots extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get endpoint => text()();
  TextColumn get sha256 => text()();
  TextColumn get raw => text()();                    // never modified
  DateTimeColumn get firstFetchedAt => dateTime()();

  // Projections of the raw JSON, not copies of it. Null for endpoints that
  // do not carry the field, which is most of them. Changing what is
  // extracted re-projects all history — see spec section 5.2.
  //
  // CORRECTED 2026-08-25: these MUST be guarded by json_valid. An
  // unguarded json_extract does not return null on a non-JSON body, it
  // raises `malformed JSON` — and sqlite evaluates the generated column
  // during INSERT even when VIRTUAL. So the unguarded form makes it
  // impossible to store an HTML error page, which is exactly what a 401
  // returns and exactly the response this store is most required to keep.
  // Verified directly against sqlite 3.53.4.
  TextColumn get topicLastPracticedAt => text()
      .nullable()
      .generatedAs(_jsonOrNull(raw, r'$.topic.last_practiced_at'))();
  TextColumn get exerciseFinishedAt => text()
      .nullable()
      .generatedAs(_jsonOrNull(raw, r'$.exercise.finished_at'))();

  @override
  List<Set<Column>> get uniqueKeys => [{endpoint, sha256}];
}

/// Append-only log of every fetch, including ones that changed nothing.
/// A topic whose body changed between two observations was practised in
/// between; this table is what makes that recoverable.
class Observations extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get snapshotId => integer().references(Snapshots, #id)();
  IntColumn get statusCode => integer()();
  DateTimeColumn get fetchedAt => dateTime()();
}
```

- [x] **Step 3: Implement `record()`**

Hash the body, look up `(endpoint, sha256)`, insert the snapshot only if absent, always insert an observation. Non-2xx responses are recorded too — a 401 is data about session expiry, not an error to swallow.

**Verification:**
- [x] `flutter test test/store/` green — 51 tests pass suite-wide
- [x] `flutter analyze` clean

---

### Task 3: The endpoint catalogue

Names the confirmed endpoints in one place so no string literals leak into the sync logic, and so the "no enumeration" constraint is auditable — everything callable is listed here with its provenance.

**Files:**
- Create: `lib/api/endpoints.dart`, `test/api/endpoints_test.dart`

- [x] **Step 1: Define the endpoints**

Each confirmed live on 2026-08-25 against the real account:

```dart
/// Every endpoint this app is permitted to call.
///
/// All were observed being requested by StudyGo's own web client. None was
/// found by probing. Adding an entry here without that provenance breaks
/// the constraint recorded in spec section 3.2.
class Endpoints {
  static const userData = '/api/v3/get_user_data';
  static const recentItems = '/api/v3/recent_items';
  static const itemsOverview = '/api/v3/items_overview';
  static const scheduledLessons = '/api/v3/tutoring/scheduled_lessons';

  static String topic(int id) => '/api/v3/public/topics/$id?source=topic_detail';
  static String exerciseResults(int id) => '/api/v3/public/exercises/$id/results';
  static String exerciseQuestions(int id) => '/api/v3/public/exercises/$id/questions';
}
```

**Verification:**
- [x] Tests assert the exact path strings, so an accidental edit fails loudly

---

### Task 4: Sync state and the traversal

The incremental algorithm. This is the heart of the phase.

**Files:**
- Create: `lib/sync/sync_service.dart`, `lib/sync/sync_report.dart`
- Modify: `lib/store/database.dart` (add `TopicStates`)
- Create: `test/sync/sync_service_test.dart`

**Interfaces:**
- Consumes: `StudyGoClient`, `SnapshotStore`
- Produces: `SyncReport` — counts of fetched, skipped, failed

- [x] **Step 1: Add the state table**

```dart
/// Drives incremental sync: what we already know about each topic.
class TopicStates extends Table {
  IntColumn get topicId => integer()();
  IntColumn get lastTouched => integer()();      // epoch seconds, from recent_items
  DateTimeColumn get lastSyncedAt => dateTime()();
  @override
  Set<Column> get primaryKey => {topicId};
}
```

- [x] **Step 2: Write the failing tests**

Using a fake `http.Client` returning committed fixtures. Cover:
- a first sync fetches every topic in `recent_items`
- a second sync with unchanged `last_touched` fetches **no** topic detail
- a topic whose `last_touched` advanced is re-fetched, and only that one
- an exercise id already stored is not re-fetched
- a 401 mid-sync aborts and reports `sessionExpired` rather than continuing to hammer
- a single topic's failure does not abort the whole sync
- `total_count` exceeding returned items is recorded as `incomplete` in the report

- [x] **Step 3: Implement the traversal**

```
1. userData, itemsOverview, scheduledLessons   (3 calls, always)
2. recentItems                                  (1 call)
3. for each item where last_touched > stored:
     topic(id)                                  (0..N calls)
4. for each exercises[].id not already stored:
     exerciseResults(id), exerciseQuestions(id) (0..2M calls)
```

Steps 3 and 4 are the only unbounded parts, and both are gated on *change*. Steady state after backfill is 4 calls.

- [x] **Step 4: Handle the pagination unknown honestly**

`recent_items` returned 20 of `total_count: 105` and **the pagination parameter is not known** — it was never observed. Do not guess query parameters against their server.

Sync must therefore: use what page one returns, record `total_count` versus received in the `SyncReport`, and surface `incomplete: true`. When the parameter is later observed, this is the one place that changes.

**Verification:**
- [x] `flutter test test/sync/` green — 28 tests
- [x] A second consecutive sync issues exactly 4 requests — asserted directly

---

### Task 5: Pacing and backfill

A first sync is ~105 topic calls plus exercise fetches. Firing those as fast as the network allows is both rude and conspicuous, and spec §3.2 commits us to neither.

**Files:**
- Modify: `lib/sync/sync_service.dart`
- Create: `test/sync/pacing_test.dart`

- [x] **Step 1: Inject a delay between requests**

Default 250 ms, injectable so tests run instantly. Not a `sleep` in tests — take a `Future<void> Function(Duration)` and pass a no-op.

- [x] **Step 2: Make backfill resumable**

`TopicStates` already records what completed. An interrupted backfill resumes where it stopped rather than restarting, so a dropped connection costs seconds rather than a hundred requests.

- [x] **Step 3: Cap a single run**

A configurable ceiling (default 150 requests). On reaching it, stop cleanly and report `incomplete` — the next run continues. This bounds the blast radius of any bug in the traversal.

**Verification:**
- [x] Test proves the delay is awaited between calls
- [x] Test proves an interrupted backfill resumes rather than restarts
- [x] Ceiling strands no exercise: the next run fetches exactly the missing half

---

### Task 6: Golden fixtures from real responses

Spec §10 requires golden-file tests built from real API responses with identifiers scrubbed.

**Files:**
- Create: `test/fixtures/*.json`, `tool/scrub_fixture.py`
- Create: `test/store/golden_test.dart`

- [x] **Step 1: Write the scrubber**

Must replace, everywhere they appear: `full_name`, `first_name`, `last_name`, `username`, `public_profile_name`, `email`, user `id`, `profile_image.image_url`, and the `feedback_url` query string (which embeds name, email and user id together).

- [x] **Step 2: Capture and scrub one response per endpoint**

Seven fixtures. Verify by grepping the scrubbed files for the real name and email — both must be absent.

- [x] **Step 3: Golden tests**

Assert the store round-trips each fixture byte-for-byte. This is what makes an upstream format change fail loudly and specifically, rather than charts silently emptying.

**Verification:**
- [x] A grep of `test/fixtures/` for the real surname or email address returns nothing
- [x] All fixtures round-trip unchanged

**Note 2026-08-25:** key-based scrubbing was not sufficient on its own. The
username survived the first pass inside a *relative* URL path
(`items_overview.feature_url` = `/<username>/achievements`), which no
key-based rule can see. The scrubber now takes literal redactions as CLI
arguments — deliberately not as defaults in the file, since a default would
commit the identifier to git. Raw captures are written outside the
repository and never committed.

---

### Task 7: Wire into the debug shell and verify manually

**Files:**
- Modify: `lib/main.dart`

- [x] **Step 1: Add a "Sync now" button** showing the `SyncReport`: fetched, skipped, failed, incomplete, elapsed.
- [x] **Step 2: Add a "Store stats" button** — snapshot count, observation count, distinct endpoints, database size.
- [x] **Step 3: Manual verification on macOS**
  - first sync backfills and reports counts
  - second sync reports ~4 requests and near-zero new snapshots
  - killing the app mid-backfill and re-running resumes
- [ ] **Step 4: Manual verification on Android** — the Phase 1 gap. Do not mark the phase complete without it.

**Verification:**
- [ ] Two consecutive syncs; the second is cheap
- [x] `flutter analyze` clean, 127 tests green

---

## Out of scope

Deferred deliberately, per spec §9:

| Deferred | Phase |
|---|---|
| Parsing raw JSON into typed events | 3 |
| Any metric — streaks, accuracy, rollups | 4 |
| Charts, dashboard, reports | 5 |
| PDF/CSV export, notifications | 6 |
| `recent_items` pagination | blocked on observation, see Task 4 Step 4 |
| Token refresh via the JWT's `refresh_token` claim | 3 — sessions last ~10 days, so this is not yet urgent |
