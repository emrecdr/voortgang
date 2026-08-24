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
/// `__Host-token-master` was confirmed by manual capture on 2026-08-24: it is
/// the cookie StudyGo actually uses. The `__Host-` prefix is a browser security
/// prefix (Secure, path=/, no Domain), which is why it is safe to treat its
/// presence as "signed in" — it cannot have been set by a subdomain.
///
/// The remaining names are the original pre-capture guesses. None of them
/// matched. They are kept only as a cheap fallback in case StudyGo renames the
/// cookie; the first entry is the one that works today.
const List<String> sessionCookieNames = [
  '__Host-token-master',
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

  /// Reads the current cookie jar for studygo.com. Never inspects values
  /// beyond wrapping them in [SessionCookies], which itself never renders
  /// or logs them.
  Future<SessionCookies> _readJar() async {
    final jar = await CookieManager.instance()
        .getCookies(url: WebUri('https://studygo.com'));
    return SessionCookies({
      for (final c in jar) c.name: c.value.toString(),
    });
  }

  /// Surfaces the cookie *names* currently in the jar — never values —
  /// so a guess-list miss is a visible finding instead of a silent dead
  /// end. This is the one fact Phase 1 exists to discover.
  void _showCookieNames(SessionCookies cookies) {
    if (!mounted) return;
    final names = cookies.names;
    final message = names.isEmpty
        ? 'No cookies found yet.'
        : 'Cookies found: ${names.join(', ')}';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 4),
      ));
  }

  void _capture(SessionCookies cookies) {
    _captured = true;
    widget.onSessionCaptured(cookies);
  }

  /// Automatic check fired on navigation events. Only captures when one of
  /// the guessed names is present, so it doesn't fire on every unrelated
  /// page load before a session exists.
  Future<void> _checkForSession() async {
    if (_captured) return;

    final cookies = await _readJar();
    _showCookieNames(cookies);

    if (_captured) return; // another call may have succeeded while we awaited
    if (cookies.hasAny(sessionCookieNames)) {
      _capture(cookies);
    }
  }

  /// Manual override: captures whatever is in the jar right now,
  /// regardless of name matching. Covers both a guess-list miss and
  /// StudyGo's SPA setting the session via XHR with no navigation, in
  /// which case neither `onLoadStop` nor `onUpdateVisitedHistory` fires
  /// again after the cookie appears.
  Future<void> _captureNow() async {
    if (_captured) return;

    final cookies = await _readJar();
    _showCookieNames(cookies);

    if (_captured) return; // same TOCTOU guard as _checkForSession
    _capture(cookies);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sign in to StudyGo'),
        actions: [
          TextButton(
            onPressed: _captureNow,
            child: const Text('Capture cookies now'),
          ),
        ],
      ),
      body: InAppWebView(
        initialUrlRequest: URLRequest(url: WebUri(studyGoLoginUrl)),
        onLoadStop: (_, _) => _checkForSession(),
        onUpdateVisitedHistory: (_, _, _) => _checkForSession(),
      ),
    );
  }
}
