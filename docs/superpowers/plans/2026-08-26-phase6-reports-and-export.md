# StudyGo Tracker — Phase 6: Reports and Export

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Get the daily, weekly and monthly reports out of the app and into a form that can be kept, compared, or shown to a teacher.

**Architecture:** Layer 6, alongside the dashboard. Consumes `PeriodReport` from layer 5 and serialises it. **Computes nothing** — if an exported number is not already on a report, the fix is a metrics function with tests.

**Spec:** `docs/superpowers/specs/2026-08-24-studygo-progress-tracker-design.md` §6, §9.

## Scope correction, made before planning

Spec §9 lists this phase as *"PDF/CSV export, scheduled daily notification"*. The export half traces directly to what was asked for:

> "also daily, weekly & monthly reports"

The notification half does not. Re-reading the original conversation, **notifications were never requested** — they were my addition when writing §9. That matters here because a daily notification carrying real numbers requires a **background sync**, and spec §4 rules that out in as many words:

> "each device syncs independently on open and reconstructs the full picture. No background scheduling, no server."

So a notification would be either honest and useless ("open the app to see today's practice" — a nag that knows nothing), or useful and architecture-breaking (background fetch on Android via WorkManager, on macOS via a login item, and on iOS via `BGAppRefreshTask`, which §4 already documents as unreliable — scheduled at the system's discretion, killed after ~30 seconds, with documented failures to fire).

**Decision: notifications are deferred, not built.** They are recorded in "Deferred" below with what it would actually cost. Exports are built in full. If a daily push is wanted later it is a deliberate architecture change with its own design round, not a checkbox at the end of a phase.

## Global Constraints

All prior constraints hold. Never write cookie/token values or a child's answer text into any exported file. Pins unchanged. Tests never hit StudyGo's servers. Do not weaken an existing test — 547 must keep passing.

New to this phase:

- **An export is a document about a child.** It leaves the app and may be mailed, printed or shown to a school. It carries his name, and it must not carry anything he typed. The redaction discipline that has held since Phase 3 applies with more force here, not less, because a file outlives the screen it came from.
- **No arithmetic in serialisers**, for the same reason it is barred in widgets.

---

### Task 1: CSV export

Lowest risk and highest immediate value: pure Dart, no dependency, and a spreadsheet is what a parent comparing two months actually reaches for.

**Files:** `lib/export/csv_export.dart`, `test/export/csv_export_test.dart`

- [x] **Step 1: Decide the shape, and write it down**

One row per **exercise attempt** rather than one per period. A row per period is a summary the app already shows; a row per attempt is the raw material a parent can pivot themselves. Columns: date (local), subject, book, chapter, topic, questions attempted, questions correct, accuracy, seconds spent, grade.

Also export a period-summary CSV, because "one row per day for the last month" is the other thing people want.

- [x] **Step 2: Write failing tests, then implement**

RFC 4180 quoting is the part that bites. Cover: a field containing a comma (Dutch topic titles do — *"Product, quotiënt, som en verschil"* is in the real data); a field containing a quote; a field containing a newline; a non-ASCII field (Dutch and French vocabulary); an empty export; and a null accuracy rendering as empty rather than as `0`.

- [x] **Step 3: BOM and separator, decided explicitly**

Excel on a Dutch locale opens comma-separated UTF-8 badly without a BOM. Decide, justify in the code, and test the bytes — not the string.

**Verification:**
- [x] A topic title containing a comma round-trips through a CSV parser
- [x] No answer text can appear in any column

**Locale finding.** A Dutch half grade is written `7,5`, so
`ExerciseAttempt.localizedGrade` is text rather than a double. Two dialects
result: RFC 4180 (comma, no BOM, `"7,5"` quoted) and Dutch (semicolon,
UTF-8 BOM, `7,5` bare — which Dutch Excel reads as the number it is). The
BOM is asserted on the **bytes**; a `String` assertion would prove nothing
about what reaches the disk.

**`pdf` alone sufficed** — `printing` was never needed. `grep -c "+eol"`
stays 0 and both platforms build.

---

### Task 2: PDF export

**Files:** `lib/export/pdf_export.dart`, `test/export/pdf_export_test.dart`

- [x] **Step 1: Add `pdf` only — not `printing`**

Verified 2026-08-26: `pdf` 3.13.0 is pure Dart (archive, barcode, bidi, crypto, image, meta, path_parsing, vector_math, xml). `printing` 5.15.0 pulls `ffi` and platform plugins and is only needed to *display or print*. Generating bytes and writing a file needs neither.

Confirm before building: `grep -c "+eol" pubspec.lock` stays 0, and both platforms still build.

- [x] **Step 2: One page per period report**

Header: child's name, period, generated-on date. Then the same figures the dashboard shows — practised, minutes, questions, accuracy, both streak numbers with the divergence, top weak spots, upcoming lessons.

Tone as on screen: a report, not a school report. No grades of the parent's making, no traffic lights, no commentary. **Topic titles only, never answer text** — this file may be sent to a teacher.

- [x] **Step 3: Tests**

A PDF is hard to assert on. Test what is checkable: that generation succeeds for a populated report, an empty report, and a report with `notEnoughData` trends; that the byte stream starts `%PDF`; and — extractable as text — that no answer text appears anywhere in the document.

---

### Task 3: Saving and sharing, per platform

- [x] **Step 1: Decide where a file goes on each platform, and justify it**

macOS is sandboxed in Release (`app-sandbox` entitlement, see spec §7.1) so a path that works in Debug may not in Release — check both. Android scoped storage has its own rules.

- [x] **Step 2: Tell the user where it went**

A silent "Exported ✓" that leaves no findable file is worse than an error. Show the path, and on macOS offer to reveal it.

- [x] **Step 3: Consider `share_plus`** (13.3.0, actively maintained) for the phone, where a file path is not how anyone moves a document. Justify adding it or not.

---

### Task 4: Wire into the dashboard

- [x] **Step 1: An export control** on the dashboard, offering CSV or PDF for the currently selected period.
- [x] **Step 2: Empty-state honesty** — exporting a period with no practice produces a valid file that says so, not an empty one or an error.
- [x] **Step 3: Manual verification** on macOS and Android: export both formats, open both files.

**Verification:**
- [x] `flutter analyze` clean, 606 tests green, both platforms build
- [x] **Both formats exported from the real store and read back — 2026-08-30**

  CSV: 128 attempt rows plus header in both dialects, 3 period rows plus
  header. The `accuracy_delta` cell is empty on the day row and populated on
  the week and month, which is the documented behaviour for a previous period
  with no accuracy to compare against — the edge case the tests construct,
  occurring on its own in real data. The `grade` column carries StudyGo's
  localized `"8,2"` under the RFC dialect while `accuracy` uses a dot; that is
  deliberate and tested (`csv_export_test:103`) — the grade is StudyGo's own
  string, and reformatting it would invent precision.

  PDF: 6 pages, valid, three reports at two pages each once real data fills
  the weak-spot and lesson lists. Read back, the prose is correct throughout,
  including the in-progress disclaimer and the streak reconciliation.

  **The privacy boundary was verified against real data for the first time**:
  200 question outcomes checked, and not one answer he typed appears anywhere
  in the document. Until now that had only been asserted against fixtures.

  One defect found, in the *reading* rather than the writing — see the note
  below.

**The reader could not see what the writer wrote.** Verifying the export
turned up a defect in the test helper rather than in the export. A rendered
PDF's content streams are WinAnsi bytes, and `drawnText` decoded them as
Latin-1 — right for every byte except the 0x80-0x9F block, which is exactly
where the typographic characters live: the curly quotes, the ellipsis, the
euro sign, the oe ligature, the en and em dashes.

Reading a real report back, "24–30 August 2026" came out as "2430 August
2026" and every em dash vanished, which looked like a rendering bug and was
not: the bytes are there, 9 en dashes and 6 em dashes, exactly two per report
across three reports.

The consequence was in the test suite. `pdf_export_test` had an assertion for
this very behaviour — a title with an oe ligature and an em dash — written
against the mangled result. **It matched whether the encoder mapped those
characters or deleted them**, which is the one thing it existed to tell
apart. The encoder's high-block table is now public and the reader inverts
it, so the two directions cannot drift; the assertion reads the real string;
and removing the em dash from the table now fails it, which was checked.

**The sandbox asymmetry, resolved.** `DebugProfile.entitlements` has
`app-sandbox` **false** (deliberately — the keychain returns -34018
otherwise, see `SecureSessionStore`) while `Release.entitlements` has it
**true**. So `getApplicationDocumentsDirectory()` is the real `~/Documents`
in development and a container path in the build that would be installed.
A message reading "saved to Documents" is therefore true in Debug and a lie
in Release.

`ExportService` writes to the app's own documents directory — always
writable under every platform-and-sandbox combination here — reports the
**actual** filename, and offers the platform share sheet. On macOS that is
`NSSharingServicePicker`, which is how a sandboxed app legitimately gets a
file out of its container without the user-selected-files entitlement; on
Android it is the share intent, which is how anyone actually moves a
document off a phone.

**Exported documents carry no child's name.** `ProfileSnapshot` holds
`userId`, streak and grade and no name, because Phase 3 kept only what a
metric needs. Reaching around the parser to reintroduce it in the one
artefact that leaves the device would undo that decision where it matters
most.

---

## Deferred

| Deferred | Why |
|---|---|
| Scheduled daily notification | Needs background sync, which spec §4 rules out. Would cost: Android WorkManager, a macOS login item, and on iOS a `BGAppRefreshTask` §4 already documents as unreliable. A deliberate architecture change, not a phase-end checkbox. |
| ~~`recent_items` pagination~~ | **Unblocked afterwards.** The client was observed sending `offset`; the page walk shipped in `SyncService` |
| Token refresh | Blocked on observing the exchange endpoint; expiry warning shipped instead |
