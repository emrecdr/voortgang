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

## Confirmed by manual verification (2026-08-24, Android)

| Question | Answer |
|---|---|
| Session cookie name | **`__Host-token-master`** |
| Do the 2016 WRTS paths work? | **No.** `/results` and `/lists` both return 404 `page not found` on `api.studygo.com` |
| Does the API return dated history? | **Still unknown** — blocked on finding the real endpoints |

None of the five pre-capture guesses matched. Auto-detection never fired and the
manual "Capture cookies now" button is what recovered the session — the exact
case the final review insisted must not silently fail.

The full jar is 31 cookies, all but one analytics (VWO, Google, Pinterest, Bing,
Facebook, Snapchat, Clarity, BillyPix). The `squla-*` entries show StudyGo shares
infrastructure with Squla, Futurewhiz's primary-school product.

`__Host-` is a browser-enforced security prefix (Secure, `path=/`, no `Domain`),
so its presence is a trustworthy "signed in" signal — no subdomain could have
planted it. The name `token-master` also suggests a bearer token rather than a
server-side session: if the real endpoints return 401 with cookie auth, switching
`StudyGoClient` to send `Authorization: Bearer <value>` is the first thing to try.

## What to do, and what to look for

The app now discovers endpoints by observing which addresses StudyGo's own site
requests while you browse — not by probing paths against their server. Their
terms prohibit spidering; watching the official client inside your own session
is a different thing.

1. **Press "Sign in".** StudyGo's real login page opens in an embedded browser.
   Type the credentials there — the app never sees them; it reads cookies
   afterwards.

2. **A snackbar confirms capture.** The login page **stays open on purpose** —
   staying in it is what makes discovery work.

3. **Browse to your son's progress inside that view.** Results, practised lists,
   statistics, any chapter or summary pages. Click around properly; each page
   load reveals more endpoints.

4. **Watch the "Endpoints observed" chips** accumulate on the home screen.

5. **Press "Done"** to return.

6. **Tap any chip** to load it into the path field, then **Probe**. Record the
   status code and body.

7. **Quit and relaunch** — the cookie names should persist without signing in
   again. That proves keystore persistence.

8. **Press "Clear session"**, then "Sign in". You should get a real login prompt.
   If you are signed straight back in, the WebView jar was not cleared — report
   that.

Every failure path writes something readable to the screen. A button that
appears to do nothing is itself a bug worth reporting.

**Safeguards in the discovery code:** query strings are stripped before any
address is recorded (tokens travel in query params); observation is read-only —
it never modifies, blocks, or inspects a request body; static assets are filtered
out. Full URLs are probeable, so an endpoint on `learn.studygo.com` or another
host works without a rebuild. That last point matters: `api.studygo.com`
answering `page not found` for both paths may mean the paths are wrong, or that
the SPA talks to a different host entirely. The chips will settle it.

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
