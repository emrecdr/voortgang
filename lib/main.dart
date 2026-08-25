import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;

import 'api/studygo_client.dart';
import 'dev/response_digest.dart';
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
      TextEditingController(text: '/api/v3/get_user_data');
  SessionCookies? _session;
  String _dump = 'No session yet.';

  /// StudyGo endpoints observed being requested by StudyGo's own site inside
  /// the login web view. This is how the real API surface is discovered —
  /// by watching the official client, rather than by probing paths against
  /// their server. Addresses only; query strings are stripped upstream.
  final Set<String> _endpoints = {};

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
                ? 'Captured session cookies: ${cookies.names.join(', ')}\n\n'
                    'Now browse to the progress pages inside the login view. '
                    'Every StudyGo endpoint the site requests is recorded '
                    'below. Press Done when finished.'
                : 'Captured session cookies: ${cookies.names.join(', ')}\n\n'
                    'Could not save to secure storage: $saveError';
          });
          // Deliberately does NOT pop. Endpoint discovery requires staying in
          // the web view and navigating to the progress pages; the login page
          // has its own Done button. A save failure likewise must not cost the
          // user the capture — the names are already in _dump above.
        },
        onEndpointObserved: (endpoint) {
          // Set semantics dedupe the repeats a SPA generates; only rebuild
          // when something genuinely new shows up.
          if (_endpoints.add(endpoint) && mounted) setState(() {});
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
    // A discovered endpoint may live on a different host than the default
    // (learn.studygo.com, teacher.studygo.com, ...), so accept a full URL as
    // well as a bare path rather than forcing everything through
    // api.studygo.com.
    var baseUrl = StudyGoClient.defaultBaseUrl;
    var target = path;
    if (path.startsWith('http')) {
      final uri = Uri.parse(path);
      baseUrl = '${uri.scheme}://${uri.host}';
      target = uri.path;
    }

    final client = StudyGoClient(
      httpClient: _httpClient,
      session: session,
      baseUrl: baseUrl,
    );
    try {
      final result = await client.fetch(target);
      if (!mounted) return;
      setState(
          () => _dump = '$path -> ${result.statusCode}\n\n'
              // Digest first: it answers "is there dated history here?" at a
              // glance, where the raw body can run to tens of thousands of
              // characters of vocabulary.
              '${ResponseDigest.of(result.body)}\n\n${result.body}');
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

  /// Describes the captured token without ever revealing it.
  ///
  /// A HAR of six live calls showed StudyGo's own client sending a 244-char
  /// HS256 JWT whose claims are user, exp, refresh_token and
  /// can_access_admin_frontend, and the captured cookie holds that same token
  /// (confirmed: 244 chars, `eyJh`, three segments). Claim *names* and `exp`
  /// are printed because they identify the token's kind and liveness — most
  /// usefully whether a 401 is really just an expiry. No claim value ever is.
  String _describeToken() {
    final captured = _session?.values[StudyGoClient.authCookieName];
    if (captured == null) return 'auth token: ABSENT';
    if (captured.isEmpty) return 'auth token: present but EMPTY';
    // Non-nullable local: the reassignments below would defeat promotion.
    var token = captured;

    final notes = <String>['${token.length} chars'];
    if (token.contains('%')) {
      notes.add('percent-encoded');
      try {
        token = Uri.decodeComponent(token);
        notes.add('decoded to ${token.length}');
      } on ArgumentError {
        notes.add('(decode failed)');
      }
    }
    if (token.startsWith('"') && token.endsWith('"') && token.length > 1) {
      notes.add('quoted');
      token = token.substring(1, token.length - 1);
    }

    final parts = token.split('.');
    if (parts.length != 3) {
      notes.add('${parts.length} dot-segment(s), not a JWT');
      if (token.startsWith('{')) notes.add('looks like JSON');
      return 'auth token: ${notes.join(', ')}';
    }

    Map<String, dynamic>? decode(String segment) {
      try {
        final norm = base64Url.normalize(segment);
        final json = utf8.decode(base64Url.decode(norm));
        return jsonDecode(json) as Map<String, dynamic>;
      } catch (_) {
        return null;
      }
    }

    final header = decode(parts[0]);
    final payload = decode(parts[1]);
    if (header == null || payload == null) {
      return 'auth token: ${notes.join(', ')}, 3 segments but not decodable';
    }

    notes.add('JWT alg=${header['alg']}');
    final claims = payload.keys.toList()..sort();
    notes.add('claims=[${claims.join(', ')}]');

    final exp = payload['exp'];
    if (exp is int) {
      final when = DateTime.fromMillisecondsSinceEpoch(exp * 1000, isUtc: true);
      final expired = when.isBefore(DateTime.now().toUtc());
      notes.add('exp=${when.toIso8601String()} ${expired ? 'EXPIRED' : 'valid'}');
    } else {
      notes.add('no exp claim');
    }
    return 'auth token: ${notes.join(', ')}';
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
            const SizedBox(height: 4),
            SelectableText(_describeToken(),
                style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _pathController,
                    decoration: const InputDecoration(
                      labelText: 'Endpoint path',
                      hintText: '/api/v3/get_user_data',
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
              // Confirmed to exist by observing StudyGo's own client. The
              // original /results and /lists shortcuts are gone: they came
              // from a 2016 pre-rebrand client and both 404.
              for (final shortcut in const [
                '/api/v3/get_user_data',
                '/api/v3/items_overview',
                '/api/v3/recent_items',
                '/api/v3/tutoring/scheduled_lessons',
                // One specific exercise the account actually opened, taken
                // from the HAR. A 404 here means that item expired, not that
                // the endpoint is wrong.
                '/api/v3/public/exercises/409016402/results',
                // The last open question: recent_items gives topic ids, the
                // results endpoint needs exercise ids, and nothing found so
                // far maps one to the other. Topic detail is the best
                // candidate — and StudyGo's own client calls it.
                '/api/v3/public/topics/1620?source=topic_detail',
                '/api/v3/public/exercises/409016402/questions',
                '/api/v3/public/topics/1620/qna_questions',
              ])
                OutlinedButton(
                    onPressed: () {
                      setState(() => _pathController.text = shortcut);
                      _probe(shortcut);
                    },
                    child: Text(shortcut.replaceFirst('/api/v3', ''))),
              ElevatedButton(
                  onPressed: _clearSession,
                  child: const Text('Clear session')),
            ]),
            if (_endpoints.isNotEmpty) ...[
              const Divider(),
              Text('Endpoints observed (${_endpoints.length}) — tap to probe:',
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      for (final endpoint in _endpoints)
                        ActionChip(
                          label: Text(endpoint,
                              style: const TextStyle(fontSize: 11)),
                          // The label promises "tap to probe", so probe.
                          // Passes the FULL url, not just the path — the
                          // endpoint may be on a different host than the
                          // default, and _probe handles both forms.
                          onPressed: () {
                            setState(() => _pathController.text = endpoint);
                            _probe(endpoint);
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ],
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
