import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../api/studygo_client.dart';
import '../l10n/app_localizations.dart';
import 'session_cookies.dart';

/// Verified: this path 301-redirects to the locale-specific login page
/// (`/nl/login/`). Use the redirecting URL rather than the target — the
/// target returns 404 to non-browser clients, so the page is rendered
/// client-side and the redirect is the stable entry point.
const String studyGoLoginUrl = 'https://studygo.com/login';

/// Cookie names that carry the session, most-likely first.
///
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

  /// Reports each StudyGo endpoint the site itself requests, so we can learn
  /// the real API surface by watching the official client rather than by
  /// guessing paths against their server.
  ///
  /// Receives `scheme://host/path?name1&name2` — parameter **names**, never
  /// their values. Tokens and identifiers routinely travel in query
  /// parameters, so no value may surface here; but the names are often the
  /// discovery itself, and an observer that discarded them could never learn
  /// how StudyGo asks for the second page of anything.
  final void Function(String endpoint)? onEndpointObserved;

  /// Whether cookies found in the jar carry a session the app already knows
  /// is dead, and so are not a sign-in. See `isKnownDeadToken`.
  ///
  /// Consulted by the automatic capture only. The jar keeps cookies between
  /// launches, so without this the page could "capture" the refused token on
  /// its first load — before anybody had typed anything — and report success.
  /// Declining it leaves the page open on StudyGo's own login, and the next
  /// navigation after a real sign-in brings a token this does not match.
  ///
  /// Null accepts everything, as before: the debug shell's first-ever sign-in
  /// has nothing to be stale against.
  final bool Function(SessionCookies cookies)? isDead;

  /// Whether this page was opened from Diagnostics, where cookie names are
  /// the finding and "take whatever is there" is the tool.
  ///
  /// False for a parent signing in, who used to be shown "Cookies found:
  /// __Host-token-master, …" on every page load — Phase 1's discovery aid,
  /// in English, on the one screen a Dutch household meets whenever a sign-in
  /// runs out.
  final bool diagnostics;

  const LoginPage({
    super.key,
    required this.onSessionCaptured,
    this.onEndpointObserved,
    this.isDead,
    this.diagnostics = false,
  });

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
    if (!mounted || !widget.diagnostics) return;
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
    // **Said, rather than left to be inferred.** This page deliberately does
    // not close itself — staying open is how endpoints get discovered — so
    // from the parent's side sign-in succeeded and nothing visibly happened.
    // The last thing they saw was a diagnostic naming cookies, which is a
    // sentence about the mechanism rather than about them, and they then had
    // to guess that "Done" was now the right button.
    if (!mounted) return;
    final l = AppLocalizations.of(context);
    if (l == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(l.sessionCaptured),
        duration: const Duration(seconds: 6),
      ));
  }

  /// Automatic check fired on navigation events. Only captures when one of
  /// the guessed names is present, so it doesn't fire on every unrelated
  /// page load before a session exists.
  Future<void> _checkForSession() async {
    if (_captured) return;

    final cookies = await _readJar();
    _showCookieNames(cookies);

    if (_captured) return; // another call may have succeeded while we awaited
    final verdict = captureVerdict(cookies,
        manual: false, diagnostics: widget.diagnostics, isDead: widget.isDead);
    if (verdict == CaptureVerdict.capture) _capture(cookies);
  }

  /// "I've signed in": covers StudyGo's SPA setting the session via XHR with
  /// no navigation, in which case neither `onLoadStop` nor
  /// `onUpdateVisitedHistory` fires again after the cookie appears.
  ///
  /// Decided by [captureVerdict], like the automatic check, and refusing out
  /// loud where that one waits silently — the parent pressed something and is
  /// owed an answer.
  Future<void> _captureNow() async {
    if (_captured) return;

    final cookies = await _readJar();
    _showCookieNames(cookies);

    if (_captured) return; // same TOCTOU guard as _checkForSession
    final verdict = captureVerdict(cookies,
        manual: true, diagnostics: widget.diagnostics, isDead: widget.isDead);
    if (verdict == CaptureVerdict.capture) {
      _capture(cookies);
      return;
    }
    if (!mounted) return;
    final l = AppLocalizations.of(context);
    if (l == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(verdict == CaptureVerdict.stillExpired
            ? l.loginStillExpired
            : l.loginNothingYet),
      ));
  }

  /// Observes a resource the page loaded. Read-only: this never modifies,
  /// blocks, or inspects the body of any request — it records the address
  /// only, so we can see which endpoints StudyGo's own client calls.
  void _observeResource(WebUri? url) {
    final callback = widget.onEndpointObserved;
    if (callback == null || url == null) return;
    final endpoint = observableEndpoint(url.toString());
    if (endpoint != null) callback(endpoint);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.signInToStudyGo),
        actions: [
          TextButton(
            // Named for what the parent has done, not for the mechanism. It
            // read "Capture cookies now" — implementation vocabulary on the
            // highest-stakes screen in the app, beside a "Done" of equal
            // weight, when its own doc describes it as a rare fallback for a
            // session the automatic check missed.
            onPressed: _captureNow,
            child: Text(l.iHaveSignedIn),
          ),
          // The page deliberately does NOT close itself once the session is
          // captured: staying here is how endpoints get discovered. Browse to
          // the progress pages, then close manually.
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l.doneSigningIn),
          ),
        ],
      ),
      body: InAppWebView(
        initialUrlRequest: URLRequest(url: WebUri(studyGoLoginUrl)),
        initialSettings: InAppWebViewSettings(useOnLoadResource: true),
        onLoadStop: (_, _) => _checkForSession(),
        onUpdateVisitedHistory: (_, _, _) => _checkForSession(),
        onLoadResource: (_, resource) => _observeResource(resource.url),
      ),
    );
  }
}

/// File extensions that are page furniture rather than API surface.
/// What the login page does with what its browser holds. See [captureVerdict].
enum CaptureVerdict {
  /// A sign-in: hand it to the app.
  capture,

  /// Not yet, and nothing to say — the automatic check runs again on the next
  /// navigation.
  wait,

  /// The jar holds the sign-in the app already knows ran out.
  stillExpired,

  /// A parent pressed "I've signed in" and there is no session in the jar.
  nothingYet,
}

/// Whether [jar] counts as a sign-in — one rule for both ways the page asks.
///
/// **Added 2026-09-28, closing a hole `7d14735` left.** The automatic check
/// declined a token the app knew was dead; "I've signed in" took the jar
/// regardless — the dead token, or an empty jar that signs nobody in — and
/// reported success either way. A parent following the expired strip's own
/// instruction was put straight back on it.
///
/// [manual] is the button. It refuses out loud where the automatic check
/// waits in silence, and in [diagnostics] keeps its original "whatever is
/// there" override, which is what finding cookie names needs. A dead token is
/// refused everywhere: it is never anybody's sign-in.
CaptureVerdict captureVerdict(
  SessionCookies jar, {
  required bool manual,
  required bool diagnostics,
  bool Function(SessionCookies cookies)? isDead,
}) {
  if (isDead?.call(jar) ?? false) {
    return manual ? CaptureVerdict.stillExpired : CaptureVerdict.wait;
  }
  if (jar.hasAny(sessionCookieNames)) return CaptureVerdict.capture;
  if (!manual) return CaptureVerdict.wait;
  return diagnostics ? CaptureVerdict.capture : CaptureVerdict.nothingYet;
}

const _staticSuffixes = [
  '.js', '.css', '.png', '.jpg', '.jpeg', '.gif', '.svg', '.webp',
  '.ico', '.woff', '.woff2', '.ttf', '.mp4', '.map',
];


/// The endpoint worth recording for [url], or null to ignore it.
///
/// Pulled out of the widget because it is pure string work and because it is
/// the part with rules worth testing: which hosts count, what is furniture,
/// and — the one that matters most — what of the query survives.
///
/// **Parameter names are kept; values never are.** Stripping the whole query
/// was the original rule and it made the discovery this exists for
/// impossible: `recent_items` returns 20 of 105, the parameter for the rest
/// has never been observed, and an observer that discards `?page=2` along
/// with everything else can never observe it. Browsing the entire history
/// would have recorded `/api/v3/recent_items` and taught us nothing.
///
/// Names carry the answer, values carry the risk. `?page&per_page` says what
/// to send without exposing a token that travelled in a query parameter —
/// the same trade `SessionCookies` makes by printing cookie names and
/// `TokenInfo` by reporting a token's shape.
///
/// Names are sorted so one call arriving with its parameters in a different
/// order is recognised as the same endpoint rather than recorded twice.
String? observableEndpoint(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !isStudyGoHost(uri.host)) return null;

  final path = uri.path.toLowerCase();
  if (_staticSuffixes.any(path.endsWith)) return null;

  final names = uri.queryParameters.keys.toList()..sort();
  final query = names.isEmpty ? '' : '?${names.join('&')}';
  return '${uri.scheme}://${uri.host}${uri.path}$query';
}
