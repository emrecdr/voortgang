# StudyGo Tracker — Phase 7: Packaging

**Goal:** Get the app onto the devices it is for, as something tapped rather than built.

**Spec:** `docs/superpowers/specs/2026-08-24-studygo-progress-tracker-design.md` §7.

---

### Task 1: Does the Release configuration actually work? — DONE 2026-08-26

Risk-first, and it targeted a specific fear: Phase 1 established that the macOS keychain returns `-34018` unless `app-sandbox` is **false**, and `Release.entitlements` sets it **true**. If that held, the shipped build could not persist a session and the user would sign in on every launch.

- [x] **macOS Release build** — `flutter build macos --release`, 46.8 MB
- [x] **Keychain probe under Release** — `PASS`, twice, from an empty store each time
- [x] **Signature and entitlements inspected** — ad-hoc signature, `app-sandbox: true` genuinely embedded (confirmed with `codesign -d --entitlements`)

**Finding: the fear was unfounded, and the Phase 1 matrix does not generalise.** That matrix was measured in Debug. An ad-hoc-signed Release build with `app-sandbox` embedded passes the same probe reproducibly on macOS 26.5.1. The mechanism for the difference is **not** established, and this plan does not pretend otherwise — what is established is that the shipped build persists a session.

`SecureSessionStore`'s doc comment has been amended so the corrected finding lives beside the code rather than only in a plan. A future move to a real Developer ID signature is an **untested configuration**: proper signing enforces the sandbox differently from ad-hoc, and the probe should be re-run before assuming this survives.

- [x] **Android Release APK** — `flutter build apk --release`, 62.6 MB, installs and launches on API 35
- [x] **R8 check** — no `ClassNotFound`, `NoSuchMethod` or `MissingPlugin` in logcat, so minification stripped nothing the app needs

---

### Task 2: Install documentation

- [x] A README section covering both platforms, written for the person who owns the device rather than for a developer.

Key facts it must carry, from spec §7.1: a macOS app **built locally is never quarantined** — the quarantine attribute is applied by the downloading application, so building on the target Mac and double-clicking works, while copying the built artifact over a network does not. Proper signing and notarisation ($99/yr) are only needed to distribute to other people, which is out of scope.

---

### Task 3: First-run flow — already shipped

- [x] Signed out with no data, the dashboard explains the three steps rather than showing empty panels. See `DashboardScreen._firstRun`.

---

## Carried, and honestly

| Open | State |
|---|---|
| ~~`recent_items` pagination~~ | **Closed after Phase 7.** `offset` was observed on StudyGo's own client; the walk shipped as `Endpoints.recentItemsFrom` and the page loop in `SyncService` |
| Token refresh | The JWT carries a `refresh_token` claim, but no capture shows the exchange endpoint. Expiry warning shipped instead; sessions last ~10 days |
| iOS | Deferred. Free provisioning needs a weekly re-sign; TestFlight needs the $99/yr programme |
| Windows | Deferred. No test machine |
