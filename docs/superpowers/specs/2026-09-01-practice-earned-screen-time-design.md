# Practice-earned screen time: Voortgang → Nestwatch

**Status:** **built and shipped, 2026-09-02.** Kept as the record of why it is shaped this
way; where the build diverged from the design, the design is annotated rather than
rewritten, because the reasons for the change are the useful part.
**Repos touched:** `studygo` (Voortgang), `nestwatch`.

## 0. What shipped, and where the design changed

| Design said | What shipped | Why it changed |
|---|---|---|
| Phase B: a `signals` endpoint, a `Rules` field, an enforcement-path change | Two small additions to the existing `POST /api/extra-time`, then a **provider registry** | `/api/extra-time` already *was* the grant. The registry then arrived as the answer to "make StudyGo a plugin" — see `nestwatch/docs/PLUGIN-SYSTEM.md`. |
| The push carries the reward (`minutes: 30`) | The push carries only *which provider* met its threshold; the **PC** reads the minutes from that provider's config | A phone that is lost, spoofed, or buggy must not choose its own reward *through this endpoint*. Verified live: a push claiming 999 minutes granted the configured 25. **This is a property of the push, not of the phone** — see §10. |
| Staleness needed a `max_age` rule and a dashboard indicator | Nothing | Latching removed the problem: a stale signal simply means `extra_mins` stops moving, on a display that already exists. |
| Phase C: extract a shared `nestwatch_client` package | A deliberately narrow client in `lib/nestwatch/` — three requests, no dashboard surface | Extraction restructures a mature third repo. Deferred rather than done; the narrow client cannot be repurposed to drive screenshots or shutdowns, which is the property that made deferring safe. |
| Pairing UI unspecified | Paste the link, not scan the QR | A camera costs a permission, a dependency that opens its own socket, and store paperwork on a monitoring app — to read a line already on screen. A scanner can be added later without changing anything under it. |

**Still open, deliberately:** §4.2 (A2a, a periodic timer while the app is open) and §4.3 (A2b,
Android WorkManager) are unbuilt. A1 ships alone on purpose — whether it suffices is a fact to
learn by living with it, not to predict. §4.3's device measurement remains a gate on A2b, not a
task inside it.

The goal, as asked for: *the PC should be usable only once StudyGo has actually been
practised.* What follows keeps that intent and changes two things about it, each forced by
measurement rather than taste.

---

## 1. What was validated, and how

Nothing below is inferred from documentation. Each row was exercised.

| Claim | How it was checked | Result |
|---|---|---|
| A 15-minute bar is gameable | ran `MetricsEngine` on a synthetic abandoned attempt | **Exactly** 15:00 from one 3-question exercise left open, 0 correct |
| The honest cost of 15 minutes | same engine, median 24 s/question from the live store | **38 questions** — a 12.7× advantage to gaming it |
| "Ignore capped attempts" repairs it | ran it at 890 s on 3 questions (ceiling 900) | **No** — counts 14:50, `attemptsWithCappedTime = 0`, unflagged |
| Raw question count is mash-proof | ran the engine on a 20-question, 60-second attempt | **No** — 20 attempted, nothing flags it; the clamp is one-directional |
| A per-attempt time floor separates mash from honest work | swept floors over synthetic attempts | **Yes** — 8 s/q rejects 3 and 5.8 s/q mashes, passes 12.5 and 24 s/q |
| Voortgang can sync unattended | read `AndroidManifest.xml` | **No** — only `INTERNET`; no service, no scheduler |
| Nestwatch admits a non-browser client | `curl` against a live instance | **Yes** — `is_same_origin` `(None, _)` arm, 200 |
| A LAN client can grant time | `curl` login → `POST /api/extra-time` | **Yes** — `extra_mins` 0 → 30 |
| Pairing can replace storing a password | `curl` `GET /p/{token}` → `/api/usage/today` | **Yes**; token replay yields 401 |
| Dart can pin Nestwatch's certificate | `dart run` against the live instance | **Yes** — DER SHA-256 matches byte-for-byte; wrong pin → `HandshakeException` |
| A Dart `static` spans isolates | `Isolate.spawn` + shared counter | **No** — the second isolate starts with its own state |
| `RandomAccessFile.lock` serialises isolates | timed a second lock in the same process | **No** — waited **0 ms**; POSIX locks are process-scoped |
| The StudyGo session survives unattended | `token_info_test.dart:28` records the captured expiry | **~9–10 days** per sign-in |

The Nestwatch rig was a macOS build (`FakeControl`) in a scratch data directory via
`NESTWATCH_DATA_DIR`, torn down afterwards. No live keychain item was read: the modal that
`security find-generic-password` raises blocks the app's own keystore calls.

### 1.1 The two changes to the original idea

**Gate on questions with a time floor, not on minutes.** `elapsed_time_in_seconds` is
wall-clock with the exercise open, which `metrics.dart` documents and the clamp only bounds —
*"this bounds the lie rather than removing it."* Rows 1–3 are that lie priced. But raw
question count fails in the *other* direction (row 4): clicking through 20 questions takes a
minute and nothing in the engine objects, because the clamp only catches slow attempts. So
the threshold counts questions **from attempts whose pace is plausible**:

> count an attempt's questions iff `elapsedSeconds / questionsTotal ≥ 8`

Eight seconds is well under the observed median of 24 s/question, so honest work passes at
and below its normal pace; a mash at click-speed does not. Like the clamp, the floor
**bounds the exploit rather than removing it** — a child willing to answer wrong at a
deliberate 8 s/question can still earn, but that costs minutes of homework-shaped sitting,
and the dashboard already shows the accuracy that behaviour produces. The raw attempts stay
in the snapshots, so the floor can be re-tuned and replayed over history — the same argument
`maxPlausibleSecondsPerQuestion` makes. Households wanting a stricter dial can gate on
`questionsCorrect` instead (guessing multiple-choice to 20 correct costs ~80 mashes); the
default does not, because it would under-reward a child who is struggling honestly.

**Earn bonus time; do not gate access.** A gate fails closed — an unsynced phone locks a
child out of their computer for a reason unrelated to them. Bonus time fails open: every
failure path degrades to the ordinary budget. This is the safety property
`DECLINED-OPTIONS.md` uses to reject WDAC — the worst outcome is a service that stops
enforcing, never a PC that stops starting. (Precondition, stated once: earned *extra*
minutes mean something only where a daily budget exists; a household with no budget
configured has nothing to extend.)

---

## 2. Rejected

### 2.1 A plugin system inside Nestwatch

A plugin directory Nestwatch loads code from is the component class `docs/SECURITY.md`
already refuses for the auto-updater — *"a path that writes an executable and runs it as
SYSTEM… local privilege-escalation flaws worded as an authorised local attacker elevates
privileges, which describes the child on this machine."* If the child can write the plugin,
they own SYSTEM. Rust has no stable ABI, so a loaded plugin is `unsafe` FFI in which a panic
takes the enforcement service down.

A *StudyGo* plugin is worse in three further ways: the monitored PC would make outbound
connections (refused for a mere version check, on the grounds that it reveals when a child's
PC is awake); the family's StudyGo credentials would move onto the child's machine; and a
network-dependent gate there has no good failure — closed bricks the PC on an ISP hiccup,
open is defeated by unplugging the ethernet.

**The inversion survives all of it.** Nestwatch accepts a grant *pushed in* over its existing
authenticated LAN API. No foreign code, no outbound connection, no credentials on the child's
PC — and still modular, because the mechanism knows nothing about StudyGo.

### 2.2 Driving it with routines

`POST /api/routines/{name}/apply` needs no Nestwatch change at all, which makes it the
obvious shortcut. It is the wrong tool, recorded so it is not re-proposed: `apply_routine`
does `c.rules = rules` — a whole-object replace — so it **fights the parent** (a manual
switch to "Weekend" is silently reverted by the next automated apply), **clobbers edits**
(any blocklist entry added since the routine was saved is wiped), and **latches with no
expiry** (a restrictive routine applied just before the phone dies restricts indefinitely —
the fail-closed failure §1.1 rejects).

---

## 3. Architecture

```
Voortgang (parent's phone / Mac)               Nestwatch (child's PC)
  sync StudyGo ─→ parse ─→ metrics
    └─ floored questions today ≥ Voortgang's own bar?
         └── POST /api/extra-time ───────────→ judges the report against its own
             { minutes: 0, source,                 providers, tiers and gate
               progress: { questions, minutes } }  (Nestwatch's business, §12)
             Idempotency-Key: <uuid>
             (pinned TLS, paired session)
         └── then GET /api/usage/today ──────→ confirm the grant landed: in the
                                                gate's ledger if it has one,
                                                in extra_mins if not
```

*Redrawn 2026-09-29.* Until then the push carried `{ minutes, source }` and no counts — see §12.

Nestwatch never dials out. Voortgang pushes. That is the whole of the security argument.
(If the parent's phone is on the router-WireGuard arrangement `REMOTE-ACCESS.md` recommends,
it carries a LAN address away from home too, and the push works from anywhere.)

---

## 4. Phase A — getting a fresh number (Voortgang)

Ordered by risk; each step ships alone and the next exists only if the previous proves
insufficient in practice.

### 4.0 A0 — truth maintenance, first and unconditionally — **shipped**

`keystore_queue.dart` opens with *"One keystore operation at a time, process-wide."* That
claim is now **measured false in general**: `_tail` is a `static`, Dart statics are
per-isolate, and a second isolate starts with its own empty queue. It holds today only
because exactly one isolate touches the keystore — drift's receives the key as a copied
`String`. The comment must say so *before* any second-engine work makes the gap real. This
codebase treats a guard that overclaims as a defect on its own.

### 4.1 A1 — push on sync completion (no background work) — **shipped**

Whenever a sync completes — today, that means the parent pressed Sync or opened the app —
Voortgang evaluates the threshold and, if met and not yet granted today, pushes the grant.
No new isolate, no new permission, no scheduler. The honest cost is **latency**: the grant
lands when a parent next opens the app, not when the child finishes practising. For an
evening-homework household that may be entirely enough; that is a fact to learn, not guess.

*Since 2026-09-26/29:* opening the app, or coming back to it, syncs a store over an hour stale
(`154c11b`) and pushes once per launch regardless, again on return while the last push could not
reach the PC (`888633a`). Still no background work.

### 4.2 A2a — a periodic timer while the app is open

`Timer.periodic` driving the same sync-then-evaluate path, in the same isolate — so
`KeystoreQueue` genuinely protects it and none of §4.3's risk exists. On the Mac this is the
natural mode: a window left open on the parent's machine syncs through the afternoon and the
grant lands minutes after the threshold is crossed. One caveat to verify on hardware: macOS
App Nap may throttle timers of an occluded window; if it does, the answer is a visible
window, not a fight with the OS.

### 4.3 A2b — Android WorkManager, gated on a measurement

Only if A1 + A2a prove insufficient. `workmanager` wraps Android's WorkManager (15-minute
platform floor); **4×/day concentrated in the afternoon and evening** is the proposal, since
practice does not happen overnight. Priced: a steady-state incremental sync is 4 fixed
calls, everything further gated on `last_touched` — an idle day is ~16 requests, an active
one ~40–60, comparable to a parent opening the app three times. The pattern becomes
scheduled rather than human; the volume does not meaningfully move.

**The blocker.** WorkManager runs its callback in a separate isolate with its own engine and
its own plugin instances. A sync isolate needs the database key and the StudyGo cookies, so
two isolates would reach `flutter_secure_storage` with nothing serialising them — the
overlap that once bricked a fresh install, re-introduced by the very fix written to prevent
it. **The obvious repair is disproven**: an earlier draft proposed an OS-level
`RandomAccessFile.lock`; measured, a second lock in the same process waits **0 ms** (POSIX
locks are process-owned, isolates are threads). It would have been a guard-shaped no-op, a
class this project has shipped before. Public sources settle nothing about whether two
*engines* actually deadlock — the original failure was two calls on *one* channel — so:

1. **Measure it on a device first.** A throwaway harness: a WorkManager task looping
   keystore reads while the foreground app does the same. Success, `MissingPluginException`,
   and deadlock are three different answers with three different designs downstream.
2. If it fails, the mechanisms that actually work are `IsolateNameServer` hand-off to one
   owning isolate, or a separate Android *process* (`android:process`), which makes file
   locks real. Choose after measuring.
3. **No Dart-level queue across isolates.** It cannot span them by construction.

### 4.4 The session expires, and it must say so

The StudyGo token lasts ~9–10 days per sign-in and `token_info.dart` **deliberately does not
refresh it** — no capture has shown StudyGo's own client calling an exchange endpoint, and
spec §3.2 forbids guessing at one. So the feature silently stops working every week and a
half, and because it correctly fails open, nothing breaks loudly: the child simply stops
earning. **Voortgang must warn before expiry** — the `TokenInfo` machinery exists for
exactly this. A silent-failing feature is worse than none.

*Shipped 2026-09-29 (`812f0c9`), a month late:* the warning was designed in `edcb8f0`, never
shown, and deleted as dead code before it was wired. The header now says the sign-in runs out
in the last three days, with a Sign in button that starts from an empty login browser so the
token actually renews.

---

## 5. Phase B — the grant (Nestwatch) — **shipped**

**This shrank from a subsystem to two small additions.** `POST /api/extra-time` already *is*
the grant, proven working from a LAN client. A signals endpoint, a new `Rules` field, and an
enforcement-path change were all designed before noticing that. `RulesEnforcer::decide` is
untouched; `DailyGrant.add` already accumulates within a day and resets on rollover, so
robot, parent, and code grants stack correctly with no new arithmetic.

**1. An honest audit line.** `extra_time` hardcodes `"source": "parent"`. A robot grant
recorded as a parent's is a lie in a security log. Accept an optional `source` — a bounded
token (`[a-z0-9_-]{1,32}`, default `parent`) rather than an enum, so Nestwatch stays
ignorant of StudyGo and the next signal source costs no server change.

**2. Idempotence, split across the machines that own each fact.**

- *Retry dedup* — the **`Idempotency-Key` request header**, following
  `draft-ietf-httpapi-idempotency-key-header`. **This document twice called that draft
  Standards-Track and it is not** — revision 07 expired 2026-04-18 with its intended status
  recorded as "(None)". The error came from a search summary and was corrected during
  nestwatch's review of this work. It is followed because it is the closest thing to a written
  specification of a header the industry already ships, not because it carries authority.
  Voortgang sends a UUID;
  Nestwatch remembers keys for 48 h and replays the original response on a duplicate.
  WorkManager retries with backoff and can be killed between the write and the response;
  without this, a lost reply double-grants — and the once-per-day rule alone misses the
  retry that straddles midnight.
- *Once per source per day* — enforced by **Nestwatch against its own trusted clock**, never
  a day computed on the phone. `clock.rs` exists because the *Change the time zone* right is
  granted to Users by default and was a total budget/curfew bypass; a day boundary supplied
  by another machine is not a fact Nestwatch can trust.

**3. Verify after granting.** Voortgang reads `/api/usage/today` after the POST and confirms
`extra_mins` moved — the read-back-what-you-wrote habit this codebase already applies to its
own database key, and it gives the parent a truthful "granted ✓ / failed" line instead of an
assumption.

**Contract discipline:** both fields are additive and optional, so the deployed
`nestwatch-mobile` client is unaffected; `tests/golden/` is the client contract and is
updated in the same commit.

**Staleness needs no mechanism.** Grants are latched and additive; a stale or absent signal
means `extra_mins` stops moving, on a dashboard that already displays it — and the child
sees earned minutes appear in `remaining` on the `/ask` page they already poll.

### 5.1 What the robot holds, priced

The pushing client must authenticate, and the choice of *what it stores* is a real security
decision, stated rather than defaulted:

- **A paired parent session (recommended).** One `GET /p/{token}` scan, cookie in the
  platform keychain, no password ever stored. The honest cost: sessions slide on 30-day
  inactivity and a robot pushing daily **keeps its cookie alive indefinitely** — and that
  cookie is full-power (screenshots, kill, shutdown). `change_password` is the documented
  revocation path (it signs out every device). On the parent's phone this adds no new
  device-level exposure — `nestwatch-mobile` on the same phone already holds an equal
  session. On a Mac it is a **new device holding a permanent full-power credential**; a
  household that minds should run the pusher on the phone only.
- **Pre-minted time codes (least-privilege fallback, recorded not chosen).** `/redeem-code`
  is unauthenticated (LAN-gated, throttled, single-use), so Voortgang could hold a batch of
  codes instead of any session: a leaked store then yields at most the batch's minutes, and
  no read or control access at all. Declined as the default for three costs: the audit line
  says `code`, not practice (dishonest by omission); minting friction (50-active cap, a
  parent re-mints monthly); and once-per-day becomes client-side only.
- **Scoped grant tokens — declined.** New auth surface in a hardened security tool, for one
  caller, duplicating what codes already provide.

---

## 6. Phase C — the push (open decision)

Voortgang needs a pinned, paired Nestwatch client. `nestwatch-mobile` already has one,
hardened and proven live (~2,900 lines across `api/`, `pinning/`, `pairing/`), including the
reachability handling for the address-drift problem (the cert bakes IPs at install; DHCP
moves them). **Reimplementing it in Voortgang is the wrong answer** — two independent
pinning implementations in one household is the arrangement where one silently drifts and
stops pinning, and `MOBILE-APP.md` documents how narrow the correct one is (comparison
*inside* `badCertificateCallback`; `withTrustedRoots: false` load-bearing).

Recommendation: extract `packages/nestwatch_client` **inside the nestwatch-mobile repo** —
the app depends on it by path, Voortgang by a git dependency pinned to a tag. One repo keeps
the extraction honest (the app's own tests exercise the package); the tag pin gives
Voortgang a deliberate upgrade step instead of a moving branch.

Credentials: pair once via `GET /p/{token}`; the QR already carries the fingerprint as
`#fp=`, so first contact is verified rather than trust-on-first-use.

---

## 7. Out of scope

Automatic *denial* of PC access; reading Nestwatch usage back into Voortgang; gating on
accuracy (it punishes struggling and rewards picking easy topics); refreshing the StudyGo
token; iOS; scheduled launch-at-login on macOS.

## 8. Open questions

1. **Threshold** — suggested start: 20 floored questions; the floor (8 s/q) is tunable by
   replay over stored snapshots. **The reward is no longer part of this question**: it is set
   per provider on the PC (§9), so the only number this app holds is the bar.
2. **Credential choice** (§5.1) — session (recommended) or codes; decides whether the Mac
   may run the pusher.
3. **Does A1 + A2a suffice?** Deliberately unanswered until lived with; A2b exists only if
   the answer is no.
4. **Phase C packaging** (§6) — extract now, or first ship A1 with a minimal hand-rolled
   client and extract when Voortgang's needs stabilise. Extraction is recommended before any
   pinning code is written in Voortgang.

---

## 9. What nestwatch's review changed (2026-09-02)

The nestwatch side was reviewed by its own maintainer against `de7083a`, and the result is
worth recording because four of the defects were in *this* repo's work.

**One more defect, found after the review and by a different method (2026-09-02).** Both
repositories pinned their own half of the `/api/extra-time` response, and nobody had compared the
two pins against each other. Doing that found a real bug here: nestwatch's `earned_grant.rs` pins
the day-latch body's key set *and* that `reason == already_granted_today`, while this app was
deciding on `ok` and never reading the flag it computed from `reason` — so their guarantee and this
app's dependency were different fields, and any non-grant `200` would have been announced to a
parent as a day already earned. Fixed in `1e4d1a5`. **The method is the reusable part:** two
consumer-side and producer-side pins can each be green while describing different contracts, and
nothing in either repository compares them. Same defect class as O85, one layer up.

**Where that landed.** The reviewed work is no longer a branch someone might or might not merge:
nestwatch published **v0.6.0 on 2026-09-02** (`2ca1ca6`), whose notes name the integrations
registry, and whose `SECURITY.md` now lists installing and configuring an integration among the
things a session can do — including that the minutes are set there and never by the caller.
Re-checked here the same day: `de7083a..2ca1ca6` touches no file under `src/` or `assets/`, so the
bodies captured in `test/nestwatch/nestwatch_contract_test.dart` are byte-exact against the
published release and nothing in this repo has to move for it. The parent-facing wording survives
the trip too — this app sends `source: studygo`, nestwatch lists it on a card titled
*Integrations*, and `earnedTimeNotConfigured` tells the parent to switch the StudyGo integration
on, so the sentence names a control that exists under that name.

**Found here, and fixed:**

| Defect | Why it mattered |
|---|---|
| Idempotency keys stored bare on the server | Two providers keying by date would collide; the loser got the winner's response, granted nothing, and reported success. Voortgang was safe only because it mints a fresh UUID per push — the server was relying on this client's discipline. Fixed there by namespacing on `source`. |
| A refusal reported as an unreachable server | Both 4xx answers mean "the integration is not switched on over there" — the state every freshly paired household is in. It retried in silence instead of saying so. |
| The read-back this document promised did not exist | §5 specified confirming a grant by re-reading today's budget. `extraMinutesToday` was written and never called, while the review cited it as the mitigation for a replay crossing midnight. **A property described in two design documents, implemented in neither, and cited by each side as the other's.** |
| "Standards-Track" | Asserted of the idempotency draft from a search summary. It expired 2026-04-18 with intended status "(None)". |

**Declined, with the reasoning kept:** a golden file for `/api/providers`. That directory is
addressed to `nestwatch-mobile`, whose `check_golden.sh` counts drift for every nestwatch
golden the phone repo lacks — and the phone never calls that route. Adding one would have
broken a third repo to document a second.

**The one that is still open — nestwatch O86.** `/api/extra-time`'s *response* is a
cross-repo contract with nothing pinning it: Voortgang turned a wire format built for one
consumer into one with two. The consumer half is done (`nestwatch_contract_test.dart` pins
the four fields against bodies captured verbatim from a live server, and reads the client's
own source so a fifth field fails rather than joining silently). The producer half needs a
mechanism `tests/golden` cannot provide, and is nestwatch's to design if it is ever worth it.

**Closed by agreement:** a refused push still writes config and wakes the enforcer
(nestwatch O84). Real, and not worth a branch in the single choke point every config write
passes through — this client pushes at most once per source per day.

---

## 10. The registry is not the boundary — the session is (2026-09-02)

Found by nestwatch's second review, after everything above had shipped. It does not break the
implementation; it breaks a **claim** made about it, in this document and in nestwatch's
`SECURITY.md`, and the claim is the reason the design looked finished.

**What is true.** Pairing ends in `auth::pair` with the same two lines as a password login —
`session.cycle_id()`, then `session.insert(AUTH_KEY, true)` — and `require_auth` reads exactly that
one boolean. There is no role, no scope, and no client identity anywhere in the session. All of
`/api/*` sits behind a single `route_layer(require_auth)`. So this app holds a **parent** session,
which `nestwatch_session_store.dart` has said in as many words since the day it was written: *"It is
a bearer credential — replaying it drives the parent dashboard."*

**Therefore the registry's controls bind the push, not the device holding the credential.** The day
latch lives inside `if robot { … }` where `robot = source != "parent"` (`api.rs:868`), so a caller
that names itself `parent` skips the latch, the `enabled` check, and the source cap in one move.
Nestwatch demonstrated it rather than argued it: **1,230 minutes in six requests**, plus repricing
this app's own provider entry and deleting it. The same credential reaches `/api/re-anchor`,
`/api/password`, `/api/shutdown` and the rest — and a grant sent as `source: "parent"` is *audited
as the parent*, so the one record that would show it says a person did it.

**What this repository got wrong.** §0 claimed a phone that is lost, spoofed or buggy cannot choose
its own reward. That is true of the endpoint and false of the device, and both halves were already
written down here — one in the design, one in the file that stores the credential. Nothing put them
side by side. The plugin analysis has the same seam: it asked what a provider *runs* and concluded
correctly that no code execution is needed, and never asked what a provider is *authenticated as*.
Removing the code-execution risk left the authority question untouched while making the result look
complete.

**The fix is cross-repo and is not ours alone to make.** Pairing should mint a scoped credential
authorising exactly `POST /api/extra-time` for exactly one source, instead of handing out a parent
session — which would make the registry the boundary this document already assumed it was. That
changes both repositories and belongs to both owners, like O86 and unlike a patch.

**Decided, 2026-09-02: the narrower fix.** Rather than replacing the session with a scoped token,
pairing will *mark* the session it creates, and nestwatch will refuse `source=parent` and the
parent-dashboard routes to a marked session. Smaller, almost entirely on their side, and it closes
the demonstrated attack; the full scoped credential stays available later.

Two things that fix needs from this repository, both now pinned rather than assumed. **The allowlist
is three routes, not one** — `GET /p/{token}`, `POST /api/extra-time`, and `GET /api/usage/today`.
The third is the grant read-back, so an allowlist built from the obvious sentence ("the phone pushes
grants") would omit it, disable the O85 mitigation, and leave every test in both repositories green.
`nestwatch_contract_test.dart` now reads that route list out of the client's own source, so a fourth
route fails here instead of at their allowlist. And **existing paired sessions are a migration**: a
session paired before the mark exists carries none, so the wrong default leaves the only install
that exists today holding exactly the authority the fix removes.

**Until it ships, state the risk honestly rather than restate the invariant:** this integration gives
the paired phone the authority of a parent on that PC, so it is safe exactly to the degree the phone
is. That is a defensible position for one family's own devices on their own LAN — it is not what
§0 claimed, and the difference is the whole finding.

---

## 11. §10 is closed, and what closed it (2026-09-05)

§10 ends with an instruction to state a risk honestly *until the fix ships*. It shipped. Leaving
that paragraph as the last word would now overstate the risk, which is wrong in the same way
understating it was — and §10 exists because a claim outlived the code it described.

**What nestwatch built** (v0.7.0). Pairing mints a scoped session. `require_auth` refuses any
session carrying no scope at all, and refuses an integration session any route outside
`integration_may_reach` — which is `POST /api/extra-time` and `GET /api/usage/today`, the two this
app calls. The demonstrated attack is closed at its root rather than fenced off: `api.rs:821` reads
the grant's `source` from the *session scope* instead of the request body, so `robot = source
!= "parent"` cannot be false for an integration. A phone can no longer name itself `parent`,
because the name is no longer the phone's to supply.

That also retires the `source` field this app sends. It is still sent, as `studygo`, and the
reasoning is nestwatch's: *a field I ignore costs nothing; a deleted fixture costs the proof.* The
captured grant in `nestwatch_contract_test.dart` — sent `source=studygo` and `minutes=0`, got `25`
back — is the record that the phone chooses neither the reward nor the identity, and it stops being
evidence the moment either half is removed.

**What was left, and is now also closed.** A scoped pairing only helps if the right link is used,
and the two links are indistinguishable: the scope lives in `pairing.json` on the PC and never in
the link, so a parent who runs the shorter command pastes something that looks identical, works
perfectly, and carries the whole dashboard's authority. `44b4b83` named the exact command in the
pairing screen, which is prevention. Detection needed something from their side, and `1129be0`
added it: `GET /session` reports `{"kind":"integration","source":"studygo"}`. This app now asks, at
the moment the token is redeemed and before anything is stored, and refuses a link that answers
with any other scope.

**Refused on an answer, never on a silence.** `unknown` — an older nestwatch with no scope to
report, an unreachable machine, a body this app cannot place — pairs, and says it could not check.
A household whose link is fine must not be left unable to pair because a verification step could
not run. The rule is named as `PairingScope.mayBeStored` rather than written as a comparison at the
call site, because the tempting edit ("refuse `unknown` too, it is safer") is invisible from the
call site and breaks the one case nobody testing on a current build would ever hit.

**Both fields, not just the kind.** A link minted for a *different* integration is also
`kind: integration`, and would push happily under that other name with no error anywhere — the
grant would land, attributed to someone else. Checking the kind alone is a fix that looks complete.
Nestwatch raised it; it is pinned here as its own test.

**The migration §10 predicted arrived as predicted.** Every session paired before v0.7.0 carries no
scope and now fails closed with `401`. `e9a88ac` had already separated that from "the integration is
switched off", so the parent is told to link again rather than to switch on something already on.

**A second problem the same call solved, which §10 did not see.** The only code that ever contacted
the PC ran *behind the earning bar*: `practice_push.dart` returns `notYetEarned` before opening a
socket. So a dead pairing was invisible on every day the child practised too little, and announced
itself as a transient snackbar on the first day they earned time — the one day it cost them
something. Meanwhile the settings screen said "Linked to <address>" from a local row, indefinitely.
The scope call runs on that screen too, so the question "is this working" is now answered where it
is asked.

### 11.1 A wrong claim, recorded because it is re-derivable

This repository told nestwatch their `/session` proposal could not work — that an integration
calling it would get `403` from their own middleware, since `/session` is not in
`integration_may_reach`. The allowlist was read correctly. The conclusion does not follow: `/session`
sits on the **outer** router, and `route_layer(require_auth)` is mounted on the `/api` router only,
so the allowlist is never consulted for it. They settled it with a test that calls `/session` with
an integration cookie and passes, rather than by arguing.

Same shape as every other defect in this document's history: a real signal, and a specific claim
drawn from it that the signal does not carry. Reading a route list tells you what is in the list. It
tells you nothing about which routes the middleware governs, and the second question is the one that
was actually being asked. The route enumeration in `nestwatch_contract_test.dart` now records this
next to `/session`, because the mistake is cheap to make twice.

---

## 12. Voortgang's practice report (2026-09-29)

**Voortgang owns what it publishes; a consumer adapts to it.** The household's rule, stated on
2026-09-29: this app does not depend on Nestwatch, and Nestwatch may depend on it. Everything in
this section is written from that side — what Voortgang sends and why — and Nestwatch's handling
of it is Nestwatch's to document and to make safe.

### 12.1 What the report is

Every push now carries the work: `progress: { questions, minutes }`, today's **honest
questions** (attempts that clear the pace floor, `EarnedProgress`) and the **capped minutes of
the same attempts** (five minutes a question at most, as the dashboard caps them). One definition
of practice for both numbers: an attempt too fast to count adds neither, and one left open adds
its cap rather than the wall clock. Rounded down — a consumer pays on this. The top-level
`minutes: 0` stays for older consumers that required it; it has never chosen a reward (§0).

Yesterday's catch-up (practice that finished before midnight, pushed the next morning) carries
**no** counts, on purpose: they would be reported as today's.

The exact request bytes are a pure function (`NestwatchClient.grantBody`) pinned in
`nestwatch_contract_test.dart` — nothing pinned them before, which is how the gap below was
possible.

### 12.2 The gap it closed

Until `7e37f8b` the push was `{"minutes": 0, "source": "studygo"}`. The count decided *whether*
to push and never went on the wire — and this repository told Nestwatch it did (#646), a claim a
household decision there rested on. A consumer that decides from counts, as Nestwatch's gate
does, could therefore never be moved by practice. Same shape as §11.1: a claim about a wire
format drawn from the call graph instead of from the bytes written. The fix for the habit is the
pinned request body; the fix for the instance is the report above.

### 12.3 What Voortgang decides, and what it does not

- **When to publish** is Voortgang's decision: once its own bar ("questions needed each day") is
  met, then on every later sync that day, and at launch and on return (§4.1). Not before the
  bar, because a consumer that pays on *any* push — measured: a Nestwatch provider with no tiers
  paid 30 minutes for a report of zero practice — would be paid for nothing. That payout rule is
  the consumer's to make safe; Voortgang's bar is simply its own statement of "enough".
  *2026-10-03:* Nestwatch `542206b` (local, unpushed when this was written) pays such a provider
  for work only. Publishing before the bar becomes Voortgang's question again once that build is
  the one running on the household's PC — not before, since an older one still pays for nothing.
- **How a consumer judges the report** is not Voortgang's decision. It reads back whether a
  grant landed — in a gate's ledger when the consumer reports one, in `extra_mins` otherwise —
  and tells the parent when the PC wanted more than Voortgang's bar. After such a "not yet" it
  also reads whether the work opened the gate anyway: Nestwatch `ad21b41` answers work that meets
  a gate's bar and no rung with the same `below_threshold` bytes as work short of it (captured at
  `a39649b`), so only the read-back keeps "the PC asks for more" off a PC that is already
  unlocked. It does not model the consumer's tiers or gate, and it does not wait on the
  consumer's roadmap.
- **A consumer's bar higher or lower than Voortgang's** is the parent's to reconcile. Voortgang
  shows its own; if a consumer ever exposes its bar, showing both is a Voortgang decision then.

