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
- Create: `lib/metrics/trend_types.dart`, `test/metrics/trends_test.dart`

- [x] **Step 1: Accuracy trend**

Accuracy over a rolling window per subject. Choose the window and justify it — a 12-year-old practises in bursts, so a window that is too short is noise and one that is too long hides a real slide. State the minimum sample below which a trend is reported as "not enough data" rather than as a number, because a single 0%-of-1-question attempt is not a downward trend.

- [x] **Step 2: Weak spots, recency-weighted**

Rank topics by incorrect-answer frequency, weighted so a recent struggle outranks an old one. Inputs available: `QuestionOutcome.wasCorrect` per question, `ExerciseAttempt.percentage` per attempt, and `TopicSnapshot.isDifficult` — StudyGo's own flag, which is free signal and should be used rather than ignored.

Justify the weighting. Test that a topic failed once last week outranks one failed twice in July, and that a topic since mastered drops off.

- [x] **Step 3: Not started / gaps**

`PracticeSuggestion` topics with no matching attempt, and `PlannedLesson`s in the future. This is the "upcoming work and gaps" the user asked for.

**Verification:**
- [x] Weighting is documented with its reasoning, not just implemented
- [x] "Not enough data" is a distinct outcome from a computed trend

**The four judgement calls, and where each is written down.**

| Call | Value | Lives in |
|---|---|---|
| Trend window | 28 days, against the 28 before | `SubjectTrend.defaultWindowDays` |
| Minimum sample | 2 attempts and 6 questions per stretch | `SubjectTrend.defaultMinimumQuestions` |
| Recency decay | exponential, 21-day half-life | `TopicWeakSpot.defaultHalfLifeDays` |
| Count or rate | neither: a rate damped by 5 questions of clean prior | `TopicWeakSpot.score` |

Each is grounded in the captured history — bursts on 2 Jul, 6 Jul, 3 Aug,
23 Aug, 24 Aug, and topics of 3, 3, 4 and 13 questions — rather than in a
round number. Four weeks is the shortest window that puts practice on *both*
sides of that calendar; three weeks is the interval at which the next burst
actually arrives.

**Resolved differently than specified, in three places.**

*The trend has three outcomes, not two.* The plan asked for a number or "not
enough data". The real data spends most of its time in a third state — a
solid recent accuracy with no comparable earlier period — and folding that
into "not enough data" throws away a good number while folding it into a
comparison means inventing one. `SubjectTrend` is sealed over
`TrendNotEnoughData`, `TrendBaseline` and `TrendComparison`, and only the
last two have an accuracy to read at all.

*The direction threshold is derived, not chosen.* A fixed "declining below
-10 points" cannot tell a ten-point move over twenty questions from the same
move over a thousand. `TrendComparison.noiseThreshold` is the standard error
of the difference of two proportions, scaled by an 80% band and floored at
five points, so the same change is reported differently according to how much
evidence stands behind it. The band is deliberately weaker than a paper's:
a false "declining" costs one unnecessary conversation and a missed slide
costs a term.

*Weak spots drop off by evidence, not by decay alone.* A topic re-tested
clean — most recent attempt error-free over at least three questions — leaves
the list however badly July went. Being asked again and getting it right is
stronger and more specific than any decay curve, which only knows that time
has passed.

**One thing the plan gets wrong.** Step 2 lists `ExerciseAttempt.percentage`
among the inputs. It should not be used and is not: it is StudyGo's truncated
rounding (2 of 3 reported as 66), and `metric_types.dart` already establishes
that accuracy is derived from the counts so that totals agree with their
parts. Weighting by a per-attempt percentage would also weight a 1-question
attempt as heavily as a 13-question one, which is the exact failure the
count-versus-rate decision exists to avoid. The counts are used instead.

---

### Task 5: Report assembly

- [x] **Step 1: `DailyReport`, `WeeklyReport`, `MonthlyReport`**

Each assembles the metrics above for one bucket, plus a comparison to the previous period ("18 minutes, down from 34").

- [x] **Step 2: One entry point**

`MetricsEngine.report(events, period, reference)` so Phase 5 has a single call rather than assembling metrics itself.

**Verification:**
- [x] A report over the real fixture events produces hand-checkable numbers
- [x] `flutter analyze` clean, full suite green

---

### Task 6: Wire into the debug shell

Minimal — Phase 5 builds the real UI.

- [x] **Step 1: A "Metrics" button** rendering today, this week and this month as plain text.
- [x] **Step 2: Manual verification on macOS** against real synced and parsed data.

**Verification:**
- [x] `flutter build macos --debug` succeeds
- [x] **Numbers appear and are plausible — verified 2026-08-30 against the real store**

  981 events, 128 attempts, 684 question outcomes, spanning 2026-06-06 to
  2026-08-29. Corpus totals: 680 questions, 508 right, **74.7%**, 40.3 hours
  with the exercise open, across Wiskunde, Biologie and Slim leren. Reports at
  a reference of the last attempt:

  | period | attempts | questions | accuracy | minutes | capped |
  |---|---:|---:|---:|---:|---:|
  | day 2026-08-29 | 2 | 13 | 46.2% | 37 | 0 |
  | week 08-24..08-30 | 4 | 20 | 55.0% | 40 | 0 |
  | month 2026-08 | 14 | 54 | 74.1% | 82 | 0 |

  Plausible and internally consistent: the month is 14 of the 128 attempts
  because June carried the exam run and July–August are the holidays, and the
  weekly figure sitting below the monthly matches a slow return. The streak
  reconciliation reads correctly on real data — StudyGo counts 13 days, this
  app can see 1, and the report says the 12 days of difference is practice
  outside exercises rather than picking a winner.

  Weak spots came to 49, which is more than a parent can act on; the reports
  cap the list at 8 and say "Showing the 8 highest-ranked of 49", so the
  design already anticipated it.

**Provisional judgement recorded 2026-08-25.** `lib/dev/practice_day.dart`
classifies a day as `none` / `token` / `real`. This is an opinion, not
arithmetic, so it sits outside `lib/metrics/` where every other function has
a right answer. Thresholds are **3 minutes OR 5 questions**, joined by OR so
that fluency is not punished — ten quick answers is practice however fast.

They are calibrated on **one** sample (the captured 248-second, 3-question
attempt) and should be revisited once a backfill provides a real
distribution of session lengths.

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
