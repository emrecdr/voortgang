# StudyGo Tracker — Phase 4: MetricsEngine

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn typed events into every metric the user asked for, as pure functions with no I/O.

**Architecture:** Layer 5. Consumes `lib/parser/events.dart`, produces value types. **No network, no database, no widgets** — that isolation is what makes this layer exhaustively testable, and spec §10 asks for exactly that.

**Spec:** `docs/superpowers/specs/2026-08-24-studygo-progress-tracker-design.md` §6, §10.

## What the user actually asked for

Verbatim, from the opening conversation:

> "Did he practise at all today, Scores and accuracy trends, Weak spots to act on, Upcoming work and gaps, also daily, weekly & monthly reports, how many minutes did he used or questions did he solved or chapters he finished etc..."

Every metric below traces to that sentence. Anything that does not is out of scope.

## Global Constraints

All prior constraints hold. Pins unchanged; never log or display cookie/token values or a child's answer text; tests never touch StudyGo's servers; do not weaken an existing test — 288 must keep passing.

New to this phase:

- **Pure functions only.** No `DateTime.now()` inside a metric — the caller passes the reference instant. A function whose output depends on the wall clock cannot be tested against a fixture, and every one of these must be.
- **Timezone is the hard part, not the metrics.** Bucketing uses the device's local timezone with day boundaries at local midnight (spec §6). Europe/Amsterdam observes DST, so a "day" is sometimes 23 or 25 hours. Get this wrong and every daily number is subtly wrong twice a year.

---

### Task 1: Local-time bucketing

Foundational and pure. Everything else depends on it, so it is built and tested alone first.

**Files:**
- Create: `lib/metrics/time_buckets.dart`, `test/metrics/time_buckets_test.dart`

- [x] **Step 1: Write the failing tests first**

The cases that matter are the awkward ones:
- an event at 23:59 local belongs to that day, not the next
- an event at 00:00 local belongs to the new day
- UTC timestamps are converted to local *before* bucketing — `finishedAt` is UTC and a 23:30Z attempt is the next day in Amsterdam
- the spring-forward day (2026-03-29 in NL) has 23 hours and still buckets to exactly one day
- the autumn-back day (2026-10-25) has 25 hours and still buckets to exactly one day
- an ISO week runs Monday–Sunday and a week spanning a month boundary stays one week
- a month bucket respects local month boundaries

- [x] **Step 2: Implement**

`dayOf`, `weekOf`, `monthOf`, plus `daysBetween` for streaks. Use Dart's built-in local-time conversion rather than adding a timezone package; document that this follows the device's zone, which is the correct behaviour for a family app used in one country.

**Verification:**
- [x] Both DST transition days handled; tests name them explicitly

**Timezone determinism, resolved 2026-08-25.** `DateTime.toLocal()` follows
the *host* zone, so a test asserting Amsterdam behaviour would pass here and
fail in UTC CI. Rather than add a `timezone` package, Task 1 introduces a
small `TimeZone` abstraction with an explicit `EuropeAmsterdam`
implementation, and the tests validate that fake zone against real calendar
facts (the transition really is the last Sunday of March) before trusting it.
Verified green under `TZ=CEST`, `TZ=UTC` and `TZ=Pacific/Auckland`.

The two tests that matter most for streaks:
`23 hours across the short day is one day, not zero` and
`24 hours inside the long day is zero days, not one`. Counting in 24-hour
periods rather than calendar days breaks a streak once a year, invisibly.

---

### Task 2: Core metrics

**Files:**
- Create: `lib/metrics/metrics.dart`, `lib/metrics/metric_types.dart`
- Create: `test/metrics/metrics_test.dart`

- [x] **Step 1: Define the result types**

`DailySummary`, `SubjectAccuracy`, `TopicAccuracy` — immutable, value equality.

- [x] **Step 2: Write failing tests, then implement**

| Metric | Definition | Source |
|---|---|---|
| Practised today | at least one `ExerciseAttempt` whose `finishedAt` falls in the local day | attempts |
| Minutes | sum of `elapsedSeconds`, bucketed by day/week/month | attempts |
| Questions attempted | sum of `questionsTotal` | attempts |
| Questions correct | sum of `correctCount` | attempts |
| Accuracy | correct ÷ attempted, per subject and per topic | attempts |
| Topics practised | distinct `topicId` in the bucket | attempts |
| Chapters touched | distinct `chapterId` in the bucket | attempts |

Edge cases the tests must cover: an empty event list (zero, never a crash or a NaN), a bucket with attempts but zero questions (no division by zero), and attempts that arrive out of chronological order.

**Verification:**
- [x] Every metric has a test with a hand-checkable expected value
- [x] No metric can divide by zero

---

### Task 3: Streak, and the reconciliation question

- [x] **Step 1: Compute a streak from attempts**

Consecutive local days with at least one `ExerciseAttempt`, counted back from a caller-supplied reference day. Tests: a single day; a broken run; today missing but yesterday present (the streak is alive but not yet extended); a gap over a DST boundary.

- [x] **Step 2: Reconcile with StudyGo's own streak**

`ProfileSnapshot.streakCount` is StudyGo's number — 13 at capture. Our computed streak **may legitimately differ**, because StudyGo counts activity we cannot see: word lists, live battles, item types outside the exercise endpoints.

Do **not** silently prefer one. Return both, and let Phase 5 show StudyGo's as the headline with ours as the derived detail. Record in the code why they can differ.

This is a genuine judgement call and the implementer should say plainly if they think a different resolution is better.

**Verification:**
- [x] A test asserts the two are reported independently and never silently merged

**Resolved better than specified.** The plan asked for both numbers returned
side by side. The implementation returns both *and classifies why they
differ*, because the difference is **not symmetric**:

| Divergence | Meaning |
|---|---|
| `agree` | the two match |
| `unseenActivity` | StudyGo counts more — the **expected** direction, since word lists and live battles never reach the exercise endpoints |
| `unexplained` | we count more, which unseen activity cannot explain: a stale snapshot, a different day boundary, or their streak lapsed and reset |
| `unknown` | no `ProfileSnapshot` in the stream — distinct from agreeing at zero |

`StreakStatus` deliberately has **no** `.days` field. A single number would be
a merge, and whichever rule it implemented — prefer theirs, prefer ours, take
the max — would be a figure a parent could not get an explanation for.
Provenance is structural rather than documented.

---

### Task 4: Trends and weak spots

The metrics with real judgement in them.

**Files:**
- Modify: `lib/metrics/metrics.dart`
- Create: `test/metrics/trends_test.dart`

- [ ] **Step 1: Accuracy trend**

Accuracy over a rolling window per subject. Choose the window and justify it — a 12-year-old practises in bursts, so a window that is too short is noise and one that is too long hides a real slide. State the minimum sample below which a trend is reported as "not enough data" rather than as a number, because a single 0%-of-1-question attempt is not a downward trend.

- [ ] **Step 2: Weak spots, recency-weighted**

Rank topics by incorrect-answer frequency, weighted so a recent struggle outranks an old one. Inputs available: `QuestionOutcome.wasCorrect` per question, `ExerciseAttempt.percentage` per attempt, and `TopicSnapshot.isDifficult` — StudyGo's own flag, which is free signal and should be used rather than ignored.

Justify the weighting. Test that a topic failed once last week outranks one failed twice in July, and that a topic since mastered drops off.

- [ ] **Step 3: Not started / gaps**

`PracticeSuggestion` topics with no matching attempt, and `PlannedLesson`s in the future. This is the "upcoming work and gaps" the user asked for.

**Verification:**
- [ ] Weighting is documented with its reasoning, not just implemented
- [ ] "Not enough data" is a distinct outcome from a computed trend

---

### Task 5: Report assembly

- [ ] **Step 1: `DailyReport`, `WeeklyReport`, `MonthlyReport`**

Each assembles the metrics above for one bucket, plus a comparison to the previous period ("18 minutes, down from 34").

- [ ] **Step 2: One entry point**

`MetricsEngine.report(events, period, reference)` so Phase 5 has a single call rather than assembling metrics itself.

**Verification:**
- [ ] A report over the real fixture events produces hand-checkable numbers
- [ ] `flutter analyze` clean, full suite green

---

### Task 6: Wire into the debug shell

Minimal — Phase 5 builds the real UI.

- [ ] **Step 1: A "Metrics" button** rendering today, this week and this month as plain text.
- [ ] **Step 2: Manual verification on macOS** against real synced and parsed data.

**Verification:**
- [ ] `flutter build macos --debug` succeeds; numbers appear and are plausible

---

## Out of scope

| Deferred | Phase |
|---|---|
| Charts, dashboard, any widget beyond debug text | 5 |
| PDF/CSV export, daily notification | 6 |
| Packaging and first-run flows | 7 |

## Corrections to spec §6

The §6 table predates the API mapping. Two entries are wrong and this plan supersedes them:

- **"Minutes"** — the spec hedged that duration might not be available. It is: `elapsed_time_in_seconds` per attempt, measured by StudyGo, not estimated.
- **"Lists/chapters completed"** — there is no "list" in the current API. The equivalents are topics and chapters, both carried by `ExerciseAttempt`.

A third entry needs care rather than correction. **"Practised today"** in §6 says *any activity event*. Phase 3 established that `recent_items.last_touched` measures interaction rather than practice and is deliberately unparsed — so "practised" here means a completed exercise attempt, which is the stricter and more honest reading.
