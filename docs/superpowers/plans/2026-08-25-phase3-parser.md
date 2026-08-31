# StudyGo Tracker — Phase 3: Parser

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn stored raw snapshots into typed domain events, versioned so a parser fix can be replayed across all history, and tested against real captured responses so an upstream format change fails loudly and specifically.

**Architecture:** Builds layer 4 of the six-layer architecture. It reads from `SnapshotStore` and produces typed events. **It computes nothing** — no streaks, no accuracy, no rollups. Those are Phase 4 (MetricsEngine), which will consume these events as pure functions.

**Tech Stack:** Flutter 3.44.6 / Dart 3.12.2, existing pins. No new dependencies expected.

**Spec:** `docs/superpowers/specs/2026-08-24-studygo-progress-tracker-design.md` §5.1, §6, §10.

## Global Constraints

All Phase 1 and 2 constraints remain in force:

- Pins unchanged: `flutter_inappwebview` 6.1.5, `flutter_secure_storage` 10.3.1, AGP 8.11.1 / Gradle 8.13.
  - **Corrected 2026-08-31.** Gradle is now 8.14; see the Phase 2 plan's note and spec §8.3. `pubspec.yaml` is the live record.
- Never log, persist or transmit cookie/token **values**.
- No endpoint enumeration; only `lib/api/endpoints.dart`.
- Tests never hit StudyGo's live servers.
- Do not weaken or delete an existing test. 127 must keep passing.

New to this phase:

- **The parser never mutates a snapshot.** It reads `raw` and writes events elsewhere. The store's append-only guarantee is what makes replay possible and is not negotiable.
- **Parsing is total.** A malformed or changed payload yields a recorded failure, never an exception that aborts a batch and never a silently-dropped record. A gap the app knows about is recoverable; one it does not is not.

---

### Task 1: Event types

The vocabulary everything downstream speaks. Getting these wrong is expensive later, so they come first and alone.

**Files:**
- Create: `lib/parser/events.dart`, `test/parser/events_test.dart`

**Interfaces:**
- Consumes: nothing
- Produces: immutable value types

- [x] **Step 1: Define the events**

Derived from confirmed payloads (spec §4), not from guesses:

| Event | Source endpoint | Carries |
|---|---|---|
| `ExerciseAttempt` | `exercises/{id}/results` | exerciseId, topicId, topicTitle, chapterId, chapterTitle, subjectId, subjectName, finishedAt, elapsedSeconds, questionsTotal, correctCount, incorrectCount, percentage, localizedGrade |
| `QuestionOutcome` | `exercises/{id}/questions` | exerciseId, questionId, questionType, title, wasCorrect, wasSkipped, givenAnswer, expectedAnswer |
| `TopicSnapshot` | `topics/{id}` | topicId, title, subjectId, subjectName, bookName, chapterId, chapterTitle, lastPracticedAt, isDifficult, exerciseIds |
| `ProfileSnapshot` | `get_user_data` | userId, streakCount, streakActive, formattedGrade |
| `PlannedLesson` | `tutoring/scheduled_lessons` | lessonId, title, subjectName, startTime, isPlanned |
| `PracticeSuggestion` | `items_overview` | topicId, title, subjectName, estimateMinutes, remainingMinutes |

Requirements:
- Immutable, `const` where possible, value equality (`==`/`hashCode`).
- Every event carries `observedAt` — the fetch time of the snapshot it came from — so Phase 4 can distinguish *when a thing happened* from *when we learned it*.
- `givenAnswer`/`expectedAnswer` are free text a child typed. Keep them; they are the difference between a units slip and a misunderstanding (see spec §4). But they must never appear in a `toString()`, for the same reason cookie values never do.

- [x] **Step 2: Test equality, immutability, and the toString redaction**

**Verification:**
- [x] `flutter analyze` clean, `flutter test test/parser/` green

---

### Task 2: Per-endpoint parsers

One parser per response shape, each independently testable.

**Files:**
- Create: `lib/parser/parsers.dart`, `lib/parser/parse_result.dart`
- Create: `test/parser/parsers_test.dart`

- [x] **Step 1: `ParseResult`**

A parse either yields events or explains itself. Model both: `ParseResult(events, failures)` where a failure records endpoint, a reason, and the JSON path that disappointed. Never an exception.

- [x] **Step 2: Write failing tests against the real fixtures first**

`test/fixtures/` holds seven scrubbed real responses from Phase 2. Use them. Assert exact parsed values — e.g. the sampled attempt is 3 questions, 2 correct, 66%, grade "7", 248 seconds, finished 2026-08-23T15:59:20Z.

Then the unhappy paths, which matter more:
- a field renamed upstream → a recorded failure naming the field, not a crash
- a field that changed type (int → string) → recorded failure
- `null` where an object was expected → recorded failure
- an empty array → zero events, zero failures (legitimately empty, e.g. `qna_questions`)
- a 401 HTML body → one failure, no events, no exception

- [x] **Step 3: Implement**

Each parser takes `(String raw, DateTime observedAt)` and returns `ParseResult`. Prefer reading defensively over asserting shape: a missing optional field is not a failure, a missing *required* one is.

**Verification:**
- [x] Every fixture parses to the values a human can check against spec §4
- [x] Malformed input never throws

**Finding 2026-08-25: `recent_items` gets no event type.** It looked like a
seventh one, but the fixtures disagree. For topic 1620 — the only topic both
captures cover — `recent_items.last_touched` is 16:06:03Z while
`topics/1620.last_practiced_at` is 15:59:20Z, which is exactly the attempt's
`finished_at`. **403 seconds apart**, verified directly against the fixtures.

So `last_touched` is *interaction*, not practice: it keeps moving after the
practising stops. Feeding it to a Phase 4 practice metric would count a day
the child only looked. `SyncService` keeps using it for the one thing it is
honestly good at — cheap change detection — which needs no event.

Revisit if a capture ever shows the two agreeing, or if pagination is
observed and the feed becomes the only view of topics the traversal never
reaches.

---

### Task 3: Versioning and replay

What makes a parser bug fixable rather than permanent.

**Files:**
- Modify: `lib/store/database.dart` (add `ParsedEvents` + version bookkeeping)
- Create: `lib/parser/parser_service.dart`
- Create: `test/parser/parser_service_test.dart`

- [x] **Step 1: Add the parsed-events table**

Store events with the `parserVersion` that produced them and the `snapshotId` they came from. The snapshot reference is what makes replay possible; without it a reparse cannot find its input.

- [x] **Step 2: Implement `ParserService.parseNew()`**

Parses snapshots not yet parsed *at the current version*. Idempotent: running twice does nothing the second time.

- [x] **Step 3: Implement `ParserService.replayAll()`**

Bumping `parserVersion` invalidates prior output and reparses every snapshot. This is the mechanism spec §5.1 promises — "a bug in an existing metric can be applied retroactively across all history".

- [x] **Step 4: Tests**

- parsing is idempotent at a fixed version
- a version bump reparses everything
- replay after a parser fix produces the corrected events from unchanged snapshots
- a snapshot that fails to parse is recorded as failed and does not block the batch
- failures are re-attempted after a version bump (the fix may be exactly for them)

**Verification:**
- [x] `flutter test test/parser/` green
- [x] A replay test proves history is recoverable from `raw` alone

**How forgetting to bump the version is prevented:** a test fingerprints
`parsers.dart` and `events.dart` and fails when either changes, printing the
new hash and asking whether the change alters what a parser produces. Answer
yes by bumping `ParserVersion.current`; answer no by pasting the hash. Either
way the question was asked — which a comment cannot enforce. Verified by
appending one line to `parsers.dart` and watching the suite fail with those
instructions.

---

### Task 4: Wire into the debug shell

**Files:**
- Modify: `lib/main.dart`

- [x] **Step 1: "Parse now" button** — runs `parseNew()`, shows events produced, failures, and elapsed.
- [x] **Step 2: Show event counts by type** in Store stats.
- [x] **Step 3: Show parse failures** readably — this is the loud-failure surface spec §10 asks for.
- [ ] **Step 4: Manual verification on macOS** against real synced data.

**Verification:**
- [x] `flutter analyze` clean, full suite green (287), `flutter build macos --debug` succeeds

**Built as `ParsePanel`, a sibling of `SyncPanel`, not an addition to it.**
Two reasons, and only the first was planned. It is independently testable with
nothing but an in-memory database — no keystore, no web view, no network —
which is the same argument that made `SyncPanel` its own widget. And
`test/sync_panel_test.dart` locates its buttons with `find.byType(
ElevatedButton)` and `find.byType(OutlinedButton)`, both of which require
exactly one match: any button added to `SyncPanel` would have broken three
existing tests, and "do not weaken an existing test" forbids the obvious fix.

**The two panels share one lock (`StoreJob`) rather than each guarding
itself.** `replayAll` deletes and rebuilds every derived row inside a single
write transaction; a sync appending snapshots underneath it would either stall
behind that lock for minutes or race the set the replay had already chosen.
Held in `_HomePageState` and passed down, nullable so a widget test pumping one
panel need not construct a lock for a job that cannot occur in it. It also
gates *Store stats*, which has no other precondition: a `select` issued during
a replay queues rather than fails, and a button that does nothing for two
minutes is indistinguishable from one that is broken.

**Replay is confirmed by a dialog, and the reason is not data safety.**
`Snapshots.raw` is append-only and is the replay's *input*, so the worst a
replay can do is rebuild what it deleted. The dialog protects time — minutes on
a full backfill, one tap away from a "Parse now" that finishes instantly — and
it is the only surface with room to say what replay means, including the
reassurance that nothing captured is at risk. It states the snapshot count,
because "reparse 1,431" and "reparse 4" are different decisions and nothing
else on screen distinguishes them.

**Failures are grouped by shape, worst first, capped at 12 shapes.** A field
StudyGo renames breaks one parser on every snapshot from that endpoint —
hundreds of rows differing only in an id. Listed raw, the block's length tracks
how much history you have rather than how much is wrong, and the second
distinct problem is invisible below the first. The group key normalises ids out
of the endpoint (`/exercises/{id}/results`, leaving `v3` alone) and indices out
of the JSON path (`questions[].given_answers`); each line then prints one
member's *exact* path and snapshot id, since only an exact one can be looked up
in a stored body. Above 12 shapes the remainder is counted, not listed.

**Parsing genuinely works signed out — verified, not assumed.** `ParserService`
is constructed from an `AppDatabase` and nothing else: no client, no cookies,
no request. `ParsePanel` therefore takes no `session` parameter at all, which
is a stronger statement than taking one and ignoring it, and
`test/parse_panel_test.dart` parses four fixtures to four events with no
session in the test at all.

**On not blocking the UI thread.** Both entry points page the database in
chunks of `ParserService.chunkSize` and `await` between pages, so the event
loop is pumped and the elapsed ticker genuinely advances during a replay. What
that does not fix is that a page of ~200 `jsonDecode` calls is synchronous work
on the UI isolate — the counter stutters rather than stopping. The real fix is
a background isolate, which belongs to the layer that owns the drift
connection; this task may not edit it. Recorded here rather than left to be
rediscovered.

---

## Out of scope

| Deferred | Phase |
|---|---|
| Any metric — streaks, accuracy, trends, weak spots | 4 |
| Charts, dashboard, report views | 5 |
| PDF/CSV export, notifications | 6 |
| `recent_items` pagination | blocked on observation |
| Token refresh via the JWT `refresh_token` claim | becomes relevant ~3 Sept |

## A note on spec §6

The metrics table in §6 was written before the API was mapped. Two entries
need revising when Phase 4 starts, and the events above are shaped to support
the corrected versions:

- **"Minutes"** — now genuinely available as `elapsed_time_in_seconds` per
  attempt, measured rather than estimated. The spec's earlier caveat is
  obsolete.
- **"Lists/chapters completed"** — StudyGo has no "list" concept in the
  current API. The equivalent is topics and chapters, which is what
  `TopicSnapshot` carries.
