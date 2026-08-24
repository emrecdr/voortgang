# Phase 1 handover — what to do next

**Branch:** `phase1-walking-skeleton` (9 commits)
**State:** all code complete and reviewed. `flutter analyze` clean, 19/19 tests,
macOS and Android debug builds green.
**Outstanding:** manual verification. This needs you — it requires signing in
with real credentials, which no agent did or should do.

## What was built

Layers 1–2 of the six-layer architecture in the design spec, plus a deliberately
crude debug shell:

| File | Role |
|---|---|
| `lib/session/login_page.dart` | StudyGo's real login page in an embedded browser; captures cookies |
| `lib/session/session_cookies.dart` | Immutable session value object; never exposes values in `toString()` |
| `lib/session/session_store.dart` | Keychain / Android keystore persistence; fails open on corrupt data |
| `lib/api/studygo_client.dart` | Replays the session as a `Cookie` header, returns raw unparsed JSON |
| `lib/main.dart` | Debug shell: sign in, probe a path, read the raw response |

## How to run it

```bash
export PATH="/Users/emrec/development/flutter/bin:$PATH"
cd /Users/emrec/Projects/playground/studygo

flutter run -d macos          # laptop
flutter devices               # find your phone's id
flutter run -d <device-id>    # Android
```

## What to do, and what to look for

1. **Press "Sign in".** StudyGo's genuine login page opens in an embedded
   browser. Type the credentials there — the app never sees them; it only reads
   the cookies afterwards.

2. **Watch the snackbar.** On every page load it lists the **cookie names**
   currently in the jar (never values). **Write these down.** This is the single
   most valuable output of Phase 1.

   Why: `sessionCookieNames` in `login_page.dart` is a list of five *guesses*.
   The design spec's probe found **nine** cookies on studygo.com and none of the
   guesses is known to be among them. If auto-detection does not fire, that is
   expected, not a bug.

3. **If the page does not close by itself**, press **"Capture cookies now"** in
   the app bar. It captures the jar regardless of name matching. This also covers
   StudyGo setting the session by XHR with no navigation.

4. **Probe an endpoint.** The path field is pre-filled with `/results`. Press
   "Fetch". Record the status code and body. Then try `/lists`, `/user.json`,
   and trailing-slash variants (`/results/`).

   The paths come from a 2016 client for WRTS, StudyGo's pre-rebrand product.
   They may well 404. That is a finding, not a failure — it is why the path is
   editable rather than hardcoded.

5. **Restart the app.** The cookie names should still be listed without signing
   in again. That proves keystore persistence.

6. **Press "Clear session"**, then "Sign in" again. You should get a real login
   prompt. If you are logged straight back in, the WebView jar was not cleared —
   report that.

Every failure path now writes something readable to the screen. If a button
appears to do nothing, that is itself a bug worth reporting — it should not
happen any more.

## The question Phase 1 exists to answer

**Does StudyGo's API return dated history, or only current state?**

Look at the response bodies for a timestamp field — `created_at` or similar. That
one fact decides the whole architecture (design spec §4):

- **History exists** → each device syncs on open and rebuilds everything
  independently. No server, no background scheduling, no phone/laptop sync.
- **Only current state** → something must sample daily or data is lost forever.
  The laptop becomes the designated collector and device convergence needs its
  own design round.

Paste the response bodies back into the design conversation, with any
identifiers scrubbed.

## Known limitations, by design

- **iOS and Windows are not built.** Deferred; the code is written to support
  them.
- **macOS debug builds are unsigned and therefore unsandboxed.**
  `keychain-access-groups` is a restricted Apple entitlement requiring a paid
  Developer account. It is declared in both entitlements files for a future
  signed Release build; Debug disables signing enforcement so the app builds
  without one. Session storage works either way — outside the sandbox the
  entitlement is not required.
- **`flutter_inappwebview` pinned to 6.1.5**, AGP 8.11.1 / Gradle 8.13,
  `flutter_secure_storage` 10.3.1. All three are deliberate workarounds for
  verified upstream incompatibilities. See design spec §8.1 and §8.2 before
  changing any of them.
- **Nobody launched the app for a real keychain round-trip.** With no code
  signing identities on this machine that was not achievable; the reasoning was
  verified against the plugin's source instead. Step 5 above is what confirms it.

## Deferred items, triaged as safe to defer

Reviewed and judged non-blocking by the final whole-branch review:

- `SessionCookies` stores its map by reference with no defensive copy. Proven
  non-exploitable today — every construction site was traced. Fix opportunistically
  when Phase 2 first touches the class.
- The `fetchedAt` test name claims it verifies ordering; it never compares two
  responses. Tighten when snapshots are actually persisted and ordered in Phase 2.
- Gradle 8.13 is below Flutter's future-required 8.14.0 (a warning today).
  Coupled to the AGP pin — revisit both together when `flutter_inappwebview`
  ships a stable release with working Swift Package Manager support.
