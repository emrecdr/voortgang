import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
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
  final http.Client _httpClient = http.Client();
  final TextEditingController _pathController =
      TextEditingController(text: '/results');
  SessionCookies? _session;
  String _dump = 'No session yet.';

  @override
  void initState() {
    super.initState();
    _loadSession();
  }

  Future<void> _loadSession() async {
    try {
      final session = await _store.load();
      if (session != null && mounted) setState(() => _session = session);
    } catch (e) {
      // A genuine keystore fault (e.g. the macOS keychain entitlement is
      // missing, or Android auto-backup corrupted the wrapping key) must
      // not look identical to "no session saved yet".
      if (mounted) {
        setState(() => _dump = 'Failed to load saved session: $e');
      }
    }
  }

  @override
  void dispose() {
    _httpClient.close();
    _pathController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => LoginPage(
        onSessionCaptured: (cookies) async {
          String? saveError;
          try {
            await _store.save(cookies);
          } catch (e) {
            saveError = e.toString();
          }
          if (!mounted) return;
          setState(() {
            _session = cookies;
            _dump = saveError == null
                ? 'Captured session cookies: ${cookies.names.join(', ')}'
                : 'Captured session cookies: ${cookies.names.join(', ')}\n\n'
                    'Could not save to secure storage: $saveError';
          });
          // Close the login page even on a save failure — a storage error
          // must not cost the user the one thing this phase exists to
          // find. The captured names are already in _dump above.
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
      httpClient: _httpClient,
      session: session,
    );
    try {
      final result = await client.fetch(path);
      if (!mounted) return;
      setState(
          () => _dump = '$path -> ${result.statusCode}\n\n${result.body}');
    } catch (e) {
      // SocketException (no network/DNS), HandshakeException (TLS/cert),
      // ClientException, etc. all throw before reaching the line above.
      // Without this catch the button visibly does nothing.
      if (!mounted) return;
      setState(() => _dump = '$path -> failed: ${e.runtimeType}: $e');
    }
  }

  Future<void> _clearSession() async {
    try {
      await _store.clear();
      // Clearing only the keystore copy leaves the WebView's own cookie jar
      // signed in, so the next "Sign in" instantly re-captures with no login
      // prompt — the user cannot test a cold login. Clear the browser's
      // cookies too.
      await CookieManager.instance().deleteAllCookies();
      if (mounted) {
        setState(() {
          _session = null;
          _dump = 'Session cleared (secure storage and browser cookies).';
        });
      }
    } catch (e) {
      // A failure here must not look like success: the user would press
      // "Sign in" next, get instantly re-signed-in from a jar or keystore
      // entry that was never actually cleared, and mistake that for I2
      // having regressed.
      if (mounted) {
        setState(() => _dump = 'Failed to clear session: $e');
      }
    }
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
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _pathController,
                    decoration: const InputDecoration(
                      labelText: 'Endpoint path',
                      hintText: '/results',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => _probe(_pathController.text),
                  child: const Text('Probe'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              ElevatedButton(
                  onPressed: _login, child: const Text('Sign in')),
              // Shortcuts that populate the field above rather than probing
              // directly: /results and /lists are inherited guesses from a
              // pre-rebrand client and may 404, so exploring other paths
              // must not require editing Dart and rebuilding.
              OutlinedButton(
                  onPressed: () =>
                      setState(() => _pathController.text = '/results'),
                  child: const Text('/results')),
              OutlinedButton(
                  onPressed: () =>
                      setState(() => _pathController.text = '/lists'),
                  child: const Text('/lists')),
              ElevatedButton(
                  onPressed: _clearSession,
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
