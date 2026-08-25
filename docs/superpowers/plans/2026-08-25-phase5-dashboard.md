# StudyGo Tracker — Phase 5: Dashboard

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The screen the parent actually opens. Answers "did he practise today" in the first second, and the rest on scroll.

**Architecture:** Layer 6. Consumes `MetricsEngine` reports and renders them. **It computes nothing** — any arithmetic that appears here belongs in layer 5, where it can be tested without a widget.

**Spec:** `docs/superpowers/specs/2026-08-24-studygo-progress-tracker-design.md` §5, §6, §7.

## What this screen is for

The user's words, which have governed every phase:

> "Did he practise at all today, Scores and accuracy trends, Weak spots to act on, Upcoming work and gaps, also daily, weekly & monthly reports, how many minutes did he used or questions did he solved or chapters he finished etc..."

And the two constraints that shape the layout: **"Both phone and laptop"**, and **"He knows — but it's my view"** — this is a parent's screen, not a child's. It reports; it does not gamify, congratulate, or nag.

## Global Constraints

All prior constraints hold. Never display cookie/token values or a child's answer text. Pins unchanged. Tests never hit StudyGo's servers. Do not weaken an existing test — 448 must keep passing.

New to this phase:

- **No arithmetic in widgets.** If a number is not already on a report from layer 5, the fix is a metrics function with tests, not a computation in a `build()`.
- **Every number must survive being wrong.** Empty states, "not enough data", a null accuracy and a failed sync all need a rendering. A dashboard whose empty state is a crash or a silent zero is worse than no dashboard.
- **The debug shell stays.** It is how the next problem gets diagnosed. Move it behind a menu, do not delete it.

---

### Task 1: Decide the charting approach — spike before committing

Risk-first, as every phase has been. A chart library is a large dependency surface for what may be two line charts and a bar chart, and this project has twice been bitten by a package that resolved cleanly and then failed (`flutter_inappwebview` 6.2.0-beta.3 on macOS, `drift_flutter` pulling two EOL packages).

**Files:** `tool/chart_spike.dart`, and a written recommendation.

- [x] **Step 1: Establish what must actually be drawn**

From the metrics that exist: an accuracy trend per subject over a 28-day window, minutes per day across a week or month, and a small "practised / didn't" strip. That is the whole requirement. Do not design for charts nobody asked for.

- [x] **Step 2: Evaluate `fl_chart` against hand-rolled `CustomPainter`**

Check, and record: current version and last release date; whether it resolves without EOL transitive dependencies (`grep -c "+eol" pubspec.lock`); whether it builds for **both** macOS and Android; and its licence.

Then weigh honestly. `CustomPainter` for three chart types is perhaps 200 lines with no dependency and total control of theming; a library is less code today and a maintenance surface tomorrow. Either answer is acceptable **if the reasoning is recorded**.

- [x] **Step 3: Build the spike and run it on both platforms**

One real chart with real-shaped data. Android via `adb logcat` if `flutter run` cannot attach — see `PHASE1-HANDOVER.md`.

**Verification:**
- [x] A recommendation with evidence, not a preference
- [x] Spike builds on macOS and Android

### Decision: `fl_chart` 1.2.0

| Evidence | Finding |
|---|---|
| Licence | MIT |
| Latest release | 1.2.0, 2026-03-13 |
| Release history | 105 versions; stable 1.x since 1.0.0 |
| Dependencies | `equatable`, `vector_math` — both pure Dart |
| EOL transitives | none (`grep -c "+eol" pubspec.lock` → 0) |
| Native code | **none** — the archive has no `android/`, `ios/`, `macos/`, `windows/` or `linux/` directory |
| Builds | macOS ✅ and Android ✅, via `tool/chart_spike.dart` |

**Why the project's usual dependency caution does not argue against this
one.** Both packages that previously failed here — `flutter_inappwebview`
6.2.0-beta.3 and `drift_flutter` — failed for **native platform** reasons: a
Swift compile error under SPM, and EOL native SQLite bundles. `fl_chart`
ships no native code at all, so that failure mode structurally cannot occur.
Caution is right; applying it uniformly regardless of the kind of dependency
is not.

Hand-rolled `CustomPainter` remains viable — roughly 200 lines for the three
chart types actually needed — and stays the fallback if `fl_chart` ever
becomes a maintenance burden. The spike deliberately uses **sparse** data
(most days zero, matching this child's burst pattern) rather than a smooth
demo curve, because a library that reads well only on evenly spaced samples
would pass a naive spike and fail in the app.

---

### Task 2: The answer-in-one-second header

- [ ] **Step 1: Today's status**

Largest element on the screen. Uses `PracticeDay` from `lib/dev/practice_day.dart` — `none` / `token` / `real` — plus minutes and questions. Neutral in tone: this is a report to a parent, not encouragement to a child.

- [ ] **Step 2: Both streak numbers**

StudyGo's as the headline, ours beneath it, and the divergence made legible. When they disagree the screen must say why in plain language: *"StudyGo counts 13; 3 from exercises we can see. The difference is practice outside exercises — word lists, live battles."* Never one merged number; see `StreakStatus`.

- [ ] **Step 3: Last-synced, honestly**

Age of the newest observation, plus whether the last sync was `incomplete` or hit `sessionExpired`. A dashboard showing yesterday's numbers as though they were today's is the most damaging failure available here.

**Verification:**
- [ ] Widget tests for: no data, practised, not practised, stale sync, expired session

---

### Task 3: Trends and the period switcher

- [ ] **Step 1: Day / week / month switch** driving `MetricsEngine.report`.
- [ ] **Step 2: Minutes and questions over the period**, with the previous-period comparison the report already carries ("18 minutes, down from 34").
- [ ] **Step 3: Accuracy trend per subject.**

`notEnoughData` must render as *"not enough practice to say"* — never as a flat line at zero, and never omitted silently. A parent must be able to tell "no trend" from "bad trend".

**Verification:**
- [ ] A subject with one attempt shows "not enough data", not a trend
- [ ] A period with no predecessor shows no comparison, not "down 100%"

---

### Task 4: Weak spots and upcoming work

- [ ] **Step 1: Weak spots**, ranked as layer 5 ranks them, showing topic, subject, and why it is listed (recent errors, or StudyGo's own `difficult` flag). **Topic titles only** — what the child typed never reaches a screen.
- [ ] **Step 2: Upcoming lessons and suggested practice**, with days-until.
- [ ] **Step 3: Empty states that say something useful** — "nothing flagged" beats a blank panel.

---

### Task 5: Responsive layout, phone and laptop

- [ ] **Step 1: One column on a narrow screen, two on a wide one.** The user asked for both; a phone layout stretched across a laptop is not "works on both".
- [ ] **Step 2: Verify on macOS at several window widths, and on an Android emulator.**

---

### Task 6: Make it the home screen

- [ ] **Step 1: Dashboard becomes the landing screen**; the debug shell moves behind a menu.
- [ ] **Step 2: First-run path** — signed out, no data: explain the three steps rather than showing empty panels.
- [ ] **Step 3: A sync control on the dashboard**, so the ordinary path is one tap.

**Verification:**
- [ ] `flutter analyze` clean, full suite green, macOS and Android builds succeed

---

## Out of scope

| Deferred | Phase |
|---|---|
| PDF/CSV export, scheduled notifications | 6 |
| Packaging, signing, first-run install docs | 7 |
| `recent_items` pagination | blocked on observation |

## Carried risk

**Token refresh is not yet built.** The JWT carries a `refresh_token` claim and sessions last about ten days; the captured token expires **2026-09-03**. Until refresh exists, the recovery is signing in again through the WebView, which works but is friction. If a dashboard is being opened daily, this stops being theoretical — schedule it before Phase 6.

**The metrics engine has not yet met live data.** Every number is verified against seven fixtures and hand-built events. A backfill of ~105 topics may contain shapes the fixtures never showed. If the live Metrics readout looks wrong, fix layer 5 before building charts on it.
