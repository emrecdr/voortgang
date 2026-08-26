# StudyGo Tracker

A private app for following one child's practice on [studygo.com](https://studygo.com), because StudyGo has no parent-facing progress view.

It signs in as the account holder through StudyGo's own login page, fetches practice history, and turns it into the things a parent actually wants to know: did he practise today, how accurate is he, which topics are worth sitting down with, and what is coming up.

Runs on **macOS** and **Android**. Everything stays on the device — no server, no account, nothing sent anywhere.

---

## Installing

### macOS

```bash
flutter build macos --release
open build/macos/Build/Products/Release/
```

Drag `studygo_tracker.app` to Applications and double-click.

**Build it on the Mac you will run it on.** macOS quarantines apps *downloaded* from the internet and refuses to open them; the quarantine flag is applied by whatever downloaded the file, so a locally built app is never marked and simply opens. Copying the built `.app` to another machine over a network re-introduces the problem. Signing and notarising it properly costs $99/yr and is only needed to give the app to other people.

### Android

```bash
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Or copy the APK to the phone and tap it — Android will ask once for permission to install from this source.

---

## Using it

Three steps, and only the first time:

1. **Sign in.** Opens StudyGo's real login page in an embedded browser. The app never sees the password; it reads the session afterwards.
2. **Sync.** Fetches practice history. The first run takes a few minutes and is paced on purpose. Later runs take seconds.
3. **Parse.** Turns stored responses into the numbers on the dashboard.

After that, **Sync** from the dashboard is the only thing you need. Sessions last about ten days; the app warns before one expires and you sign in again.

The **debug shell** (the tool icon) holds the raw responses, parse failures, endpoint discovery and store statistics. It is where anything unexpected gets diagnosed.

---

## How it works

Six layers, each ignorant of the ones above it:

```
UI            dashboard, charts, exports
MetricsEngine pure functions, no I/O
Parser        raw JSON -> typed events, versioned
SnapshotStore SQLite, append-only, never modified
StudyGoClient session + endpoint -> raw response
SessionProvider  WebView login -> cookies
```

The store keeps **unmodified** API responses and derives everything else. That is what lets a parser bug be fixed retroactively: bump the parser version, press *Parse now*, and the whole history is rebuilt from bodies that were never touched. It has already earned itself once — a question type the initial samples did not contain was being scored wrongly, and a replay corrected two months of history without re-fetching anything.

## What it deliberately does not do

- **No password handling.** Credentials are typed into StudyGo's own page inside a real browser.
- **No endpoint guessing.** Every path it calls was observed being requested by StudyGo's own client. It does not probe for others.
- **No bot-detection circumvention**, no CAPTCHA solving, no fingerprint spoofing.
- **No background sync.** It fetches when opened, and says how stale its numbers are.
- **No child's answers on screen or in a file.** Answer text is stored and used to rank weak spots, and is redacted everywhere it could be displayed or exported.

## Known limits

- `recent_items` returns 20 of 105 topics and the pagination parameter has never been observed, so it is not guessed. Reports say when they are incomplete.
- Session refresh is not implemented: the token carries a `refresh_token` claim but the exchange endpoint has not been observed. Signing in again works.
- iOS and Windows are not built. iOS needs weekly re-signing or a paid Apple account.

## Developing

```bash
flutter test            # ~610 tests
flutter analyze
./tool/run_macos.sh     # build, kill the old process, relaunch
```

`tool/har_report.py` summarises a browser HAR without printing any credential — how the API was mapped in the first place. `tool/scrub_fixture.py` strips identity from a captured response before it becomes a test fixture.

Design notes are in `docs/superpowers/`: the spec, and a plan per phase recording what was decided and why.
