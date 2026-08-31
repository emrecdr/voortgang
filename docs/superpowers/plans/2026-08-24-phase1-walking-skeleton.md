# Voortgang — Phase 1 Walking Skeleton Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Prove end-to-end that the app can authenticate as the account holder in a real embedded browser, extract the session, and use it to fetch raw JSON from StudyGo — on both Android and macOS.

**Architecture:** A Flutter app with a WebView-delegated login. The user signs in on StudyGo's genuine login page inside an embedded browser; the app lifts the resulting session cookies, persists them in OS-protected storage, and replays them as a `Cookie` header on plain HTTP calls. This phase builds layers 1–2 of the six-layer architecture only (SessionProvider, StudyGoClient) and dumps raw responses to the screen. No database, no parsing, no charts.

**Tech Stack:** Flutter 3.44.6 / Dart 3.12.2, `flutter_inappwebview` 6.1.5 (pinned), `flutter_secure_storage` 11.0.0, `http`, CocoaPods 1.17.0 (Homebrew).

**Spec:** `docs/superpowers/specs/2026-08-24-studygo-progress-tracker-design.md`

## Global Constraints

- Flutter **3.44.6**, Dart **3.12.2**. Verified working.
- `flutter_inappwebview` pinned to **`6.1.5`** exactly — **not** `^6.1.5`. A caret constraint can resolve forward onto `6.2.0-beta.3`, which fails to compile for macOS. See spec §8.1.
- `com.apple.security.network.client` must be present in **both** `macos/Runner/DebugProfile.entitlements` and `macos/Runner/Release.entitlements`. It is absent from both by default. Without it all networking fails with `SocketException: Connection failed (OS Error: Operation not permitted, errno = 1)`.
- Do **not** add `sqlite3_flutter_libs`. It is end-of-life (`0.6.0+eol`).
- Do **not** install CocoaPods via `sudo gem install`. Use Homebrew's (already installed at `/opt/homebrew/bin/pod`, v1.17.0).
- `PATH` must place `/Users/emrec/development/flutter/bin` **before** `/opt/homebrew/bin`, otherwise Homebrew's `dart` shadows the Flutter SDK's.
- Android SDK **36** required (installed).
- Never log, persist, or transmit cookie *values*. Log names and lengths only.
- Target platforms this phase: **android, macos**. iOS and Windows are deferred.

---

### Task 1: Project scaffold and platform configuration

Creates the Flutter project in the existing repo and applies the two platform fixes that would otherwise fail silently later.

**Files:**
- Create: `pubspec.yaml`, `lib/main.dart`, `android/`, `macos/` (via `flutter create`)
- Modify: `macos/Runner/DebugProfile.entitlements`, `macos/Runner/Release.entitlements`
- Create: `.gitignore`

**Interfaces:**
- Consumes: nothing
> **The name below is a record, not the current one.** The project was
> renamed to `voortgang` on 2026-08-31, along with its Dart package, its
> bundle identifiers and the built `.app`. The commands and expected output in
> this file still say `studygo_tracker` because that is what was actually run
> on 2026-08-24, and a plan that quoted today's name would be describing a
> session that never happened. `StudyGoClient`, `StudyGoEvent` and the
> endpoint paths keep the name everywhere, correctly: those name StudyGo the
> service.

- Produces: a buildable Flutter project named `studygo_tracker`

- [x] **Step 1: Scaffold the project into the existing repo**

```bash
cd /Users/emrec/Projects/playground/studygo
export PATH="/Users/emrec/development/flutter/bin:$PATH"
flutter create --platforms=android,macos --org com.emrec --project-name studygo_tracker .
```

- [x] **Step 2: Pin the WebView dependency exactly**

Edit `pubspec.yaml`, in `dependencies:`, add these lines (note: `6.1.5` with **no** caret):

```yaml
  flutter_inappwebview: 6.1.5
  flutter_secure_storage: ^11.0.0
  http: ^1.2.0
```

Then run:

```bash
flutter pub get
```

- [x] **Step 3: Verify the pinned version actually resolved**

```bash
grep -A2 '^  flutter_inappwebview:' pubspec.lock | grep version
```

Expected: `version: "6.1.5"`
If it shows `6.2.0-beta.3`, the caret was not removed — fix `pubspec.yaml` and re-run `flutter pub get`.

- [x] **Step 4: Add the network entitlement to BOTH macOS files**

```bash
for f in macos/Runner/DebugProfile.entitlements macos/Runner/Release.entitlements; do
  /usr/libexec/PlistBuddy -c "Add :com.apple.security.network.client bool true" "$f"
done
plutil -p macos/Runner/Release.entitlements
```

Expected output includes `"com.apple.security.network.client" => 1`

- [x] **Step 5: Verify the macOS build succeeds**

```bash
flutter build macos --debug
```

Expected: `✓ Built build/macos/Build/Products/Debug/studygo_tracker.app`
If this fails with a CocoaPods ffi error, confirm `which pod` returns `/opt/homebrew/bin/pod`.

- [x] **Step 6: Verify the Android build succeeds**

```bash
flutter build apk --debug
```

Expected: `✓ Built build/app/outputs/flutter-apk/app-debug.apk`

- [x] **Step 7: Commit**

```bash
git add -A
git commit -m "chore: scaffold Flutter project with android+macos targets

Pin flutter_inappwebview to 6.1.5 exactly (6.2.0-beta.3 fails to
compile for macOS). Add com.apple.security.network.client to both
macOS entitlements files; it is absent from both by default."
```

---

### Task 2: SessionCookies value object

A pure, immutable representation of a captured session. This is the testable seam between the browser (untestable) and the HTTP client (testable).

**Files:**
- Create: `lib/session/session_cookies.dart`
- Test: `test/session/session_cookies_test.dart`

**Interfaces:**
- Consumes: nothing
- Produces:
  - `class SessionCookies`
  - `const SessionCookies(Map<String, String> values)`
  - `SessionCookies.empty()`
  - `String toHeaderValue()`
  - `bool get isEmpty`
  - `bool hasAny(List<String> names)`
  - `Map<String, dynamic> toJson()`
  - `factory SessionCookies.fromJson(Map<String, dynamic> json)`
  - `List<String> get names`

- [x] **Step 1: Write the failing test**

Create `test/session/session_cookies_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/session/session_cookies.dart';

void main() {
  group('SessionCookies', () {
    test('empty session has no cookies', () {
      expect(SessionCookies.empty().isEmpty, isTrue);
      expect(SessionCookies.empty().toHeaderValue(), '');
    });

    test('formats a single cookie as a Cookie header value', () {
      const s = SessionCookies({'_session': 'abc123'});
      expect(s.toHeaderValue(), '_session=abc123');
    });

    test('joins multiple cookies with "; " in insertion order', () {
      const s = SessionCookies({'a': '1', 'b': '2', 'c': '3'});
      expect(s.toHeaderValue(), 'a=1; b=2; c=3');
    });

    test('hasAny is true when at least one named cookie is present', () {
      const s = SessionCookies({'_studygo_session': 'x', 'other': 'y'});
      expect(s.hasAny(['_studygo_session', '_session']), isTrue);
      expect(s.hasAny(['nope', 'missing']), isFalse);
    });

    test('names exposes cookie names without values', () {
      const s = SessionCookies({'a': 'secret', 'b': 'secret2'});
      expect(s.names, ['a', 'b']);
    });

    test('round-trips through JSON', () {
      const original = SessionCookies({'a': '1', 'b': '2'});
      final restored = SessionCookies.fromJson(original.toJson());
      expect(restored.toHeaderValue(), original.toHeaderValue());
    });

    test('toString does not leak cookie values', () {
      const s = SessionCookies({'_session': 'SUPERSECRET'});
      expect(s.toString(), isNot(contains('SUPERSECRET')));
      expect(s.toString(), contains('_session'));
    });
  });
}
```

- [x] **Step 2: Run the test to verify it fails**

```bash
flutter test test/session/session_cookies_test.dart
```

Expected: FAIL — `Error: Couldn't resolve the package 'studygo_tracker'` or `session_cookies.dart` not found.

- [x] **Step 3: Write the minimal implementation**

Create `lib/session/session_cookies.dart`:

```dart
/// An immutable snapshot of the cookies that constitute a StudyGo session.
///
/// Values are secret. [toString] deliberately omits them so that session
/// material cannot leak into logs or crash reports.
class SessionCookies {
  final Map<String, String> values;

  const SessionCookies(this.values);

  factory SessionCookies.empty() => const SessionCookies({});

  bool get isEmpty => values.isEmpty;

  List<String> get names => values.keys.toList();

  /// Formats as the value of an HTTP `Cookie` request header.
  String toHeaderValue() =>
      values.entries.map((e) => '${e.key}=${e.value}').join('; ');

  /// True if any of [names] is present. Used to detect that login
  /// succeeded without hardcoding a single cookie name.
  bool hasAny(List<String> names) =>
      names.any((n) => values.containsKey(n));

  Map<String, dynamic> toJson() => {'values': values};

  factory SessionCookies.fromJson(Map<String, dynamic> json) =>
      SessionCookies(Map<String, String>.from(json['values'] as Map));

  @override
  String toString() => 'SessionCookies(${values.keys.join(', ')})';
}
```

- [x] **Step 4: Run the test to verify it passes**

```bash
flutter test test/session/session_cookies_test.dart
```

Expected: `All tests passed!` (7 tests)

- [x] **Step 5: Commit**

```bash
git add lib/session/session_cookies.dart test/session/session_cookies_test.dart
git commit -m "feat: add SessionCookies value object

Immutable session representation with a Cookie-header formatter and
JSON round-trip. toString omits values so session material cannot
leak into logs."
```

---

### Task 3: Session persistence

Stores the captured session between app launches so the user does not log in every time.

**Files:**
- Create: `lib/session/session_store.dart`
- Test: `test/session/session_store_test.dart`

**Interfaces:**
- Consumes: `SessionCookies` from Task 2
- Produces:
  - `abstract class SessionStore` with `Future<void> save(SessionCookies)`, `Future<SessionCookies?> load()`, `Future<void> clear()`
  - `class InMemorySessionStore implements SessionStore` (tests, and a fallback)
  - `class SecureSessionStore implements SessionStore` (production)

- [x] **Step 1: Write the failing test**

Create `test/session/session_store_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/session/session_cookies.dart';
import 'package:voortgang/session/session_store.dart';

void main() {
  group('InMemorySessionStore', () {
    test('load returns null before anything is saved', () async {
      final store = InMemorySessionStore();
      expect(await store.load(), isNull);
    });

    test('load returns what was saved', () async {
      final store = InMemorySessionStore();
      await store.save(const SessionCookies({'_session': 'abc'}));
      final loaded = await store.load();
      expect(loaded!.toHeaderValue(), '_session=abc');
    });

    test('clear removes the stored session', () async {
      final store = InMemorySessionStore();
      await store.save(const SessionCookies({'_session': 'abc'}));
      await store.clear();
      expect(await store.load(), isNull);
    });

    test('save overwrites a previous session', () async {
      final store = InMemorySessionStore();
      await store.save(const SessionCookies({'a': '1'}));
      await store.save(const SessionCookies({'b': '2'}));
      expect((await store.load())!.toHeaderValue(), 'b=2');
    });
  });
}
```

- [x] **Step 2: Run the test to verify it fails**

```bash
flutter test test/session/session_store_test.dart
```

Expected: FAIL — `session_store.dart` not found.

- [x] **Step 3: Write the minimal implementation**

Create `lib/session/session_store.dart`:

```dart
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'session_cookies.dart';

abstract class SessionStore {
  Future<void> save(SessionCookies cookies);
  Future<SessionCookies?> load();
  Future<void> clear();
}

/// Non-persistent store. Used in tests, and as a safe fallback if the
/// platform keystore is unavailable.
class InMemorySessionStore implements SessionStore {
  SessionCookies? _held;

  @override
  Future<void> save(SessionCookies cookies) async => _held = cookies;

  @override
  Future<SessionCookies?> load() async => _held;

  @override
  Future<void> clear() async => _held = null;
}

/// Production store. Backed by Keychain on Apple platforms and the
/// Android keystore, so session material is protected by the OS rather
/// than sitting in plain files.
class SecureSessionStore implements SessionStore {
  static const _key = 'studygo_session_v1';
  final FlutterSecureStorage _storage;

  SecureSessionStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<void> save(SessionCookies cookies) =>
      _storage.write(key: _key, value: jsonEncode(cookies.toJson()));

  @override
  Future<SessionCookies?> load() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    return SessionCookies.fromJson(
        jsonDecode(raw) as Map<String, dynamic>);
  }

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
```

- [x] **Step 4: Run the test to verify it passes**

```bash
flutter test test/session/session_store_test.dart
```

Expected: `All tests passed!` (4 tests)

- [x] **Step 5: Commit**

```bash
git add lib/session/session_store.dart test/session/session_store_test.dart
git commit -m "feat: add SessionStore with secure and in-memory implementations

SecureSessionStore keeps session material in Keychain/Android keystore
rather than plain files. InMemorySessionStore backs the unit tests."
```

---

### Task 4: StudyGoClient

Replays the captured session as a `Cookie` header against StudyGo's API host and returns the raw body untouched.

**Files:**
- Create: `lib/api/studygo_client.dart`
- Test: `test/api/studygo_client_test.dart`

**Interfaces:**
- Consumes: `SessionCookies` from Task 2
- Produces:
  - `class RawResponse` with fields `String endpoint`, `int statusCode`, `String body`, `DateTime fetchedAt`
  - `class StudyGoClient`
  - `StudyGoClient({required http.Client httpClient, required SessionCookies session, String baseUrl})`
  - `Future<RawResponse> fetch(String path)`
  - `static const String defaultBaseUrl = 'https://api.studygo.com'`

- [x] **Step 1: Write the failing test**

Create `test/api/studygo_client_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/session/session_cookies.dart';

void main() {
  group('StudyGoClient', () {
    test('sends the session as a Cookie header', () async {
      String? sentCookie;
      final mock = MockClient((req) async {
        sentCookie = req.headers['cookie'];
        return http.Response('{"ok":true}', 200);
      });

      final client = StudyGoClient(
        httpClient: mock,
        session: const SessionCookies({'_session': 'abc', 'x': 'y'}),
      );
      await client.fetch('/results');

      expect(sentCookie, '_session=abc; x=y');
    });

    test('requests the given path against the base URL', () async {
      Uri? requested;
      final mock = MockClient((req) async {
        requested = req.url;
        return http.Response('[]', 200);
      });

      final client = StudyGoClient(
        httpClient: mock,
        session: SessionCookies.empty(),
        baseUrl: 'https://api.example.com',
      );
      await client.fetch('/lists');

      expect(requested.toString(), 'https://api.example.com/lists');
    });

    test('returns the raw body untouched', () async {
      const payload = '[{"id":1,"created_at":"2026-08-24T10:00:00Z"}]';
      final mock = MockClient((_) async => http.Response(payload, 200));

      final client = StudyGoClient(
        httpClient: mock,
        session: SessionCookies.empty(),
      );
      final result = await client.fetch('/results');

      expect(result.body, payload);
      expect(result.statusCode, 200);
      expect(result.endpoint, '/results');
    });

    test('returns non-200 responses rather than throwing', () async {
      final mock = MockClient((_) async => http.Response('nope', 401));

      final client = StudyGoClient(
        httpClient: mock,
        session: SessionCookies.empty(),
      );
      final result = await client.fetch('/results');

      expect(result.statusCode, 401);
      expect(result.body, 'nope');
    });

    test('stamps fetchedAt so snapshots can be ordered', () async {
      final mock = MockClient((_) async => http.Response('{}', 200));
      final before = DateTime.now();

      final client = StudyGoClient(
        httpClient: mock,
        session: SessionCookies.empty(),
      );
      final result = await client.fetch('/user');

      expect(result.fetchedAt.isBefore(before), isFalse);
    });
  });
}
```

- [x] **Step 2: Run the test to verify it fails**

```bash
flutter test test/api/studygo_client_test.dart
```

Expected: FAIL — `studygo_client.dart` not found.

- [x] **Step 3: Write the minimal implementation**

Create `lib/api/studygo_client.dart`:

```dart
import 'package:http/http.dart' as http;

import '../session/session_cookies.dart';

/// An unparsed API response, exactly as received.
///
/// Phase 2 persists these verbatim. Nothing in this class interprets the
/// payload — that is the Parser's job — so a format change upstream can
/// never corrupt what was stored.
class RawResponse {
  final String endpoint;
  final int statusCode;
  final String body;
  final DateTime fetchedAt;

  RawResponse({
    required this.endpoint,
    required this.statusCode,
    required this.body,
    required this.fetchedAt,
  });

  bool get isSuccess => statusCode >= 200 && statusCode < 300;

  @override
  String toString() =>
      'RawResponse($endpoint, $statusCode, ${body.length} bytes)';
}

class StudyGoClient {
  static const String defaultBaseUrl = 'https://api.studygo.com';

  final http.Client _http;
  final SessionCookies _session;
  final String _baseUrl;

  StudyGoClient({
    required http.Client httpClient,
    required SessionCookies session,
    String baseUrl = defaultBaseUrl,
  })  : _http = httpClient,
        _session = session,
        _baseUrl = baseUrl;

  /// Fetches [path] with the session attached. Non-2xx responses are
  /// returned rather than thrown, because a 401 is information the
  /// caller needs (re-login) rather than an exceptional condition.
  Future<RawResponse> fetch(String path) async {
    final uri = Uri.parse('$_baseUrl$path');
    final headers = <String, String>{'Accept': 'application/json'};
    if (!_session.isEmpty) {
      headers['Cookie'] = _session.toHeaderValue();
    }

    final response = await _http.get(uri, headers: headers);

    return RawResponse(
      endpoint: path,
      statusCode: response.statusCode,
      body: response.body,
      fetchedAt: DateTime.now(),
    );
  }
}
```

- [x] **Step 4: Run the test to verify it passes**

```bash
flutter test test/api/studygo_client_test.dart
```

Expected: `All tests passed!` (5 tests)

- [x] **Step 5: Commit**

```bash
git add lib/api/studygo_client.dart test/api/studygo_client_test.dart
git commit -m "feat: add StudyGoClient returning raw unparsed responses

Replays the captured session as a Cookie header. Non-2xx responses are
returned rather than thrown so callers can react to 401 by re-login."
```

---

### Task 5: WebView login and session capture

The layer that cannot be unit-tested — it needs a real browser. Verified manually on both platforms.

**Files:**
- Create: `lib/session/login_page.dart`
- Modify: `lib/main.dart` (replace the generated counter app entirely)

**Interfaces:**
- Consumes: `SessionCookies` (Task 2), `SessionStore`/`SecureSessionStore` (Task 3)
- Produces:
  - `class LoginPage extends StatefulWidget` with `const LoginPage({super.key, required this.onSessionCaptured})`
  - callback type `void Function(SessionCookies)`
  - `const String studyGoLoginUrl = 'https://studygo.com/login'`
  - `const List<String> sessionCookieNames`

- [x] **Step 1: Create the login page**

Create `lib/session/login_page.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'session_cookies.dart';

/// Verified: this path 301-redirects to the locale-specific login page
/// (`/nl/login/`). Use the redirecting URL rather than the target — the
/// target returns 404 to non-browser clients, so the page is rendered
/// client-side and the redirect is the stable entry point.
const String studyGoLoginUrl = 'https://studygo.com/login';

/// Cookie names that plausibly carry the session. Checked as a set
/// because the exact name is not yet confirmed — Phase 0 (HAR capture)
/// will narrow this to the real one.
const List<String> sessionCookieNames = [
  '_studygo_session',
  '_session',
  '_session_id',
  'remember_user_token',
  'auth_token',
];

/// Presents StudyGo's genuine login page in an embedded browser.
///
/// The user types the credentials; this app never sees them. Only the
/// resulting cookies are read back out of the browser's cookie store.
class LoginPage extends StatefulWidget {
  final void Function(SessionCookies) onSessionCaptured;

  const LoginPage({super.key, required this.onSessionCaptured});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _captured = false;

  Future<void> _checkForSession() async {
    if (_captured) return;

    final jar = await CookieManager.instance()
        .getCookies(url: WebUri('https://studygo.com'));

    final map = <String, String>{
      for (final c in jar) c.name: c.value.toString(),
    };
    final cookies = SessionCookies(map);

    if (cookies.hasAny(sessionCookieNames)) {
      _captured = true;
      widget.onSessionCaptured(cookies);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sign in to StudyGo')),
      body: InAppWebView(
        initialUrlRequest:
            URLRequest(url: WebUri(studyGoLoginUrl)),
        onLoadStop: (_, __) => _checkForSession(),
        onUpdateVisitedHistory: (_, __, ___) => _checkForSession(),
      ),
    );
  }
}
```

- [x] **Step 2: Replace main.dart with the skeleton shell**

Replace the entire contents of `lib/main.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api/studygo_client.dart';
import 'session/login_page.dart';
import 'session/session_cookies.dart';
import 'session/session_store.dart';

void main() {
  runApp(const SkeletonApp());
}

class SkeletonApp extends StatelessWidget {
  const SkeletonApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'StudyGo Tracker',
        theme: ThemeData(useMaterial3: true),
        home: const HomePage(),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final SessionStore _store = SecureSessionStore();
  SessionCookies? _session;
  String _dump = 'No session yet.';

  @override
  void initState() {
    super.initState();
    _store.load().then((s) {
      if (s != null && mounted) setState(() => _session = s);
    });
  }

  Future<void> _login() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => LoginPage(
        onSessionCaptured: (cookies) async {
          await _store.save(cookies);
          if (!mounted) return;
          setState(() => _session = cookies);
          Navigator.of(context).pop();
        },
      ),
    ));
  }

  Future<void> _probe(String path) async {
    final session = _session;
    if (session == null) {
      setState(() => _dump = 'Sign in first.');
      return;
    }
    final client = StudyGoClient(
      httpClient: http.Client(),
      session: session,
    );
    final result = await client.fetch(path);
    if (!mounted) return;
    setState(() => _dump =
        '$path -> ${result.statusCode}\n\n${result.body}');
  }

  @override
  Widget build(BuildContext context) {
    final names = _session?.names.join(', ') ?? 'none';
    return Scaffold(
      appBar: AppBar(title: const Text('Walking Skeleton')),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Session cookies: $names'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              ElevatedButton(
                  onPressed: _login, child: const Text('Sign in')),
              ElevatedButton(
                  onPressed: () => _probe('/results'),
                  child: const Text('GET /results')),
              ElevatedButton(
                  onPressed: () => _probe('/lists'),
                  child: const Text('GET /lists')),
              ElevatedButton(
                  onPressed: () async {
                    await _store.clear();
                    if (mounted) setState(() => _session = null);
                  },
                  child: const Text('Clear session')),
            ]),
            const Divider(),
            Expanded(
              child: SingleChildScrollView(
                child: SelectableText(_dump),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
```

- [x] **Step 3: Verify the whole suite still passes**

```bash
flutter test
```

Expected: all tests from Tasks 2–4 pass. Delete the generated `test/widget_test.dart` if it still references the counter app.

- [x] **Step 4: Verify it builds on both platforms**

```bash
flutter build macos --debug
flutter build apk --debug
```

Expected: both succeed.

- [x] **Step 5: Manual verification on macOS**

```bash
flutter run -d macos
```

Then, in the running app:
1. Click **Sign in**. StudyGo's real login page appears in the embedded browser.
2. Sign in with the account credentials.
3. The login page closes automatically and "Session cookies:" lists cookie names.
4. Click **GET /results** and **GET /lists**; record the status code and body.

Record for Phase 0: which endpoints returned 200, and whether any response contains a dated field such as `created_at`.

- [x] **Step 6: Manual verification on Android**

```bash
flutter devices          # confirm a device or emulator is attached
flutter run -d <device-id>
```

Repeat the same four checks. Confirm the session persists across an app restart (kill and relaunch; cookie names should still be listed without signing in again).

- [x] **Step 7: Commit**

```bash
git add -A
git commit -m "feat: add WebView login and walking-skeleton shell

Credentials are typed into StudyGo's genuine login page inside an
embedded browser; the app reads only the resulting cookies. Verified
manually on macOS and Android."
```

---

## Phase 1 exit criteria

Phase 1 is complete when all of these hold:

1. `flutter test` passes (16 tests across Tasks 2–4).
2. `flutter build macos --debug` and `flutter build apk --debug` both succeed.
3. Signing in on **macOS** captures cookies and lists their names.
4. Signing in on **Android** captures cookies and lists their names.
5. The session survives an app restart on both platforms.
6. At least one authenticated request returns a non-401 response with a JSON body.

## What Phase 1 deliberately does not do

No database, no parsing, no metrics, no charts, no reports, no notifications, no iOS, no Windows. Those are phases 2–7, and they cannot be planned in detail until Phase 0 resolves the history question (spec §4).

## Feeding Phase 0

Criterion 6 is the point. The bodies dumped by `GET /results` and `GET /lists` answer the question the whole architecture depends on:

- If entries carry timestamps such as `created_at`, **history exists** — the app syncs on open, no background scheduling, no server, and phone and laptop converge independently.
- If responses carry only current state, the contingency in spec §4 applies: the laptop becomes the designated collector and device convergence needs its own design round.

Paste the response bodies (with identifiers scrubbed) back into the design conversation before phases 2–7 are planned.
