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

    if (_captured) return; // another call may have succeeded while we awaited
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
