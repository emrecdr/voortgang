# Phase 1 handover — what to do next

**Branch:** `phase1-walking-skeleton` (9 commits)
**State:** all code complete and reviewed. `flutter analyze` clean, 19/19 tests,
macOS and Android debug builds green.
**Outstanding:** nothing. The manual verification this file was written to
request was carried out on 2026-08-24 (Android) and 2026-08-25 (macOS) — see
"Confirmed by manual verification" below, which this line spent five phases
contradicting.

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

## Confirmed by manual verification (2026-08-24 Android, 2026-08-25 macOS)

| Question | Answer |
|---|---|
| Session cookie name | **`__Host-token-master`** |
| Do the 2016 WRTS paths work? | **No.** `/results` and `/lists` both return 404 `page not found` on `api.studygo.com` |
| Real API prefix | **`/api/v3/`** |
| How does the API authenticate? | **`x-auth-token: <raw JWT>`** — see below |
| Does an authenticated call succeed? | **Yes.** `/api/v3/get_user_data` returns 200 with the full profile |
| Does the API return dated history? | **Yes.** **The app needs no server.** See spec §4 |
| Is the full data chain mapped? | **Yes.** recent_items → topics/{id} → exercises/{id}/results → /questions. Every metric requested is available, including measured seconds |

None of the five pre-capture guesses matched. Auto-detection never fired and the
manual "Capture cookies now" button is what recovered the session — the exact
case the final review insisted must not silently fail.

The full jar is 31 cookies, all but one analytics (VWO, Google, Pinterest, Bing,
Facebook, Snapchat, Clarity, BillyPix). The `squla-*` entries show StudyGo shares
infrastructure with Squla, Futurewhiz's primary-school product.

`__Host-` is a browser-enforced security prefix (Secure, `path=/`, no `Domain`),
so its presence is a trustworthy "signed in" signal — no subdomain could have
planted it. It also means a browser never sends it to `api.studygo.com`: the SPA
reads it in JavaScript and forwards it as a header.

### Authentication (resolved 2026-08-25)

`Authorization: Bearer` was the first guess and it is **wrong** — it returns 401
`invalid_token` on every endpoint. A HAR capture of six live authenticated calls
showed the real scheme:

| Header | Value |
|---|---|
| `x-auth-token` | the raw cookie value, **no scheme prefix** |
| `x-client-type` | `web` |
| `x-client-version` | `0` |
| `x-language-code` | `nl` |
| `x-locale-code` | `nl-NL` |

Not one of the six calls sent a cookie. `x-device-id` and `x-session-id` (both
UUIDs) are also sent by the web client but are **not required** — omitting them
still returns 200.

The cookie value is a 244-char HS256 JWT whose claims are `user`, `exp`,
`refresh_token` and `can_access_admin_frontend`. The embedded `refresh_token`
means renewal should be possible without a fresh login — worth exploiting before
Phase 2 ships, since sessions otherwise expire in ~10 days.

**Capturing a HAR yourself:** DevTools → Network → tick *Disable cache* and
*Preserve log* → **Export HAR (with sensitive data)** (the default button is
sanitized and strips the auth header). Then run `python3 tool/har_report.py
<file>`, which prints structure, header names and token *shape* while never
emitting a value. Raw captures are gitignored — they hold a live credential.

**Beware `open(1)`:** it only focuses an already-running app. Use
`tool/run_macos.sh`, which kills first. A rebuild that silently goes untested
cost several rounds here.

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
- **`flutter_inappwebview` pinned to 6.1.5**, AGP 8.11.1, Gradle **8.14**
  (raised 2026-08-31), `flutter_secure_storage` 10.3.1.

  This entry used to say all three were "deliberate workarounds for verified
  upstream incompatibilities. See design spec §8.1 and §8.2." Only the first
  clause held. §8.2 never mentioned `flutter_secure_storage` at all, so the
  pointer led nowhere; the Gradle coupling was tested and did not exist (see
  the deferred-items note below); and the `flutter_secure_storage` reason had
  to be re-derived from scratch. Read `pubspec.yaml` before changing either
  remaining pin — the reasoning now lives beside the constraint it explains,
  and spec §8.1 and §8.3 carry the long form.
- ~~**Nobody launched the app for a real keychain round-trip.**~~ **Done in
  Phase 7.** An ad-hoc-signed Release build passed the keychain probe twice,
  from an empty store each time — see `lib/keystore_probe.dart` and Phase 7
  Task 1, which also established that the Phase 1 Debug entitlement matrix
  does **not** generalise to Release.

## Deferred items, triaged as safe to defer

Reviewed and judged non-blocking by the final whole-branch review:

- ~~`SessionCookies` stores its map by reference with no defensive copy. Proven
  non-exploitable today — every construction site was traced. Fix opportunistically
  when Phase 2 first touches the class.~~

  **Done 2026-08-31.** The map is copied on the way in and returned as an
  `UnmodifiableMapView`. The cost was the `const` constructor — a `const`
  constructor cannot copy — so fourteen call sites dropped a `const` they did
  not need, since a `const` map argument was already deeply immutable. Three
  tests in `session_cookies_test.dart` now hold the property; each was
  confirmed to fail against the old by-reference version.
- ~~The `fetchedAt` test name claims it verifies ordering; it never compares two
  responses. Tighten when snapshots are actually persisted and ordered in Phase 2.~~

  **Done 2026-08-31.** It fetches twice and requires the second stamp to sort
  after the first. Confirmed by freezing the clock in `StudyGoClient`, which
  the old single-fetch version could not notice.

  Both of these said "when Phase 2 touches it". Phase 2 did not touch either,
  and neither did Phases 3 through 7 — a deferral whose trigger is another
  phase's incidental attention is a deferral with no trigger at all. That is
  worth more than the two fixes were.
- ~~Gradle 8.13 is below Flutter's future-required 8.14.0 (a warning today).
  Coupled to the AGP pin — revisit both together when `flutter_inappwebview`
  ships a stable release with working Swift Package Manager support.~~

  **Done 2026-08-31, and the coupling was not real.** Gradle is raised to
  8.14 and AGP stays at 8.11.1; the Android APK and the macOS app both build,
  and Flutter's "support will soon be dropped" warning is gone. Verified as
  an A/B — the warning is present on 8.13 and absent on 8.14, same sources,
  same AGP.

  The stated coupling should have looked odd on its face: Swift Package
  Manager is an Apple concern and Gradle is an Android one. Like the
  `flutter_secure_storage` pin, the reason was asserted rather than recorded,
  and there was nothing behind it. `flutter_inappwebview` 6.1.5 is unchanged
  and still pinned — that one is real, and separate.
