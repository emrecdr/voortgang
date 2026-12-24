import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;

import '../api/endpoints.dart';
import '../api/studygo_client.dart';
import '../session/session_cookies.dart';
import '../session/session_store.dart';
import '../session/token_info.dart';
import '../store/database.dart';
import '../sync/sync_service.dart';
import 'endpoint_sweep.dart';
import 'metrics_panel.dart';
import 'parse_panel.dart';
import 'response_digest.dart';
import '../store/store_job.dart';
import 'sync_panel.dart';

/// The commit this copy was built from, as `tool/install_macos.sh` passes it.
/// Empty in a build made any other way.
const builtFromCommit = String.fromEnvironment('BUILT_FROM');

/// The screen where the next unknown gets diagnosed.
///
/// **Kept, and kept one tap from the dashboard, on purpose.** A dashboard
/// cannot show what it cannot parse, and every unknown in this project so far
/// was found here. It reaches across layers by design, which is what `README`
/// means by `lib/dev` sitting outside the stack: diagnosing a problem is
/// exactly when the abstraction is in the way.
///
/// **It reports exception types, never messages, for the same reason the
/// dashboard does.** It used to keep the full text on the grounds that only a
/// developer reads it. That was wrong twice over: there is no release gate on
/// this screen, and it is the remedy two error screens *recommend* — so a
/// parent reaches it by following the app\'s own advice. The session store
/// decodes stored JSON and serialises a cookie, so a message here can quote
/// the token itself. Every unknown found here so far was identified by an
/// exception\'s type and the operation that threw it, which is what is still
/// printed.
///
/// **Its own file since 2026-09-09.** It lived in `main.dart`, which had
/// reached 1,100 lines being three things at once — a composition root, this
/// screen, and a probe tool — and whose own note records that it once reached
/// 1,646. Everything the shell needs is passed in, so the root is back to
/// wiring and lifecycle and this is testable without one.
class DebugShell extends StatefulWidget {
  const DebugShell({
    super.key,
    required this.session,
    required this.sessionStore,
    required this.httpClient,
    required this.database,
    required this.databaseFile,
    required this.busy,
    required this.endpoints,
    required this.clock,
    required this.onBack,
    required this.onLogin,
    required this.onSessionCleared,
    required this.onReport,
    this.initialNote,
    this.builtFrom = builtFromCommit,
  });

  final String builtFrom;

  /// The captured session, or null when signed out. Read, never written —
  /// clearing it goes through [onSessionCleared] so the root stays the one
  /// place that owns it.
  final SessionCookies? session;

  /// Needed only by *Clear session*, which empties it alongside the browser
  /// cookie jar.
  final SessionStore sessionStore;

  final http.Client httpClient;
  final AppDatabase? database;
  final File? databaseFile;
  final ValueNotifier<StoreJob?> busy;

  /// Endpoints observed in the login WebView, filled by the root because that
  /// is where the login lives. Rendered here as chips that probe on tap.
  final Set<String> endpoints;

  /// The root\'s one reading of the wall clock, so the token\'s shape is
  /// described against the same instant the rest of the app uses.
  final DateTime Function() clock;

  final VoidCallback onBack;

  /// Opens the login flow the root owns. `note` receives the one diagnostic
  /// line this screen prints about the capture — the root cannot write it
  /// here any more, and the dashboard, which calls the same method, does not
  /// want it.
  final Future<void> Function({void Function(String) note}) onLogin;

  /// Called after the keystore copy and the cookie jar have both been
  /// emptied, so the root can drop its own reference.
  final VoidCallback onSessionCleared;

  /// A sync run from this screen still feeds the dashboard\'s banners.
  final void Function(SyncReport report, SessionCookies session) onReport;

  /// A line to show before anything has been probed — how the load of a saved
  /// session went, which happens before this screen exists.
  final String? initialNote;

  @override
  State<DebugShell> createState() => _DebugShellState();
}

class _DebugShellState extends State<DebugShell> {
  /// Seeded from the catalogue rather than from a literal, for the reason
  /// [EndpointSweep] gives: a path this app can call belongs in `Endpoints`.
  final TextEditingController _pathController =
      TextEditingController(text: Endpoints.userData);

  /// What the output area says — always safe to copy. See [_show].
  late String _dump = widget.initialNote ?? 'No session yet.';

  /// The raw body of the last probe, shown beneath [_dump] and never copied.
  String? _rawBody;

  /// Writes the output area, and the only way it is written.
  ///
  /// **Two parts, because Copy became how a parent reports back.** Finding
  /// where StudyGo keeps reading time (2026-09-27) means signing in here,
  /// browsing, and sending the result on — and a response body is his data:
  /// chapter titles, answers, names. The address, status and digest are what
  /// is worth sending and are built to be safe to paste; the body is for
  /// reading here. Keeping the body out of [_dump] makes "Copy never takes
  /// it" true by construction rather than by care at twelve call sites, and
  /// clearing it on every write means no message ever appears over a stale
  /// response from an earlier probe.
  ///
  /// A no-op once the screen has gone, so a probe that finishes after the
  /// parent left needs no guard of its own.
  void _show(String text, {String? rawBody}) {
    if (!mounted) return;
    setState(() {
      _dump = text;
      _rawBody = rawBody;
    });
  }

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  DateTime _now() => widget.clock();

  Future<void> _probe(String path) async {
    final session = widget.session;
    if (session == null) {
      _show('Sign in first.');
      return;
    }
    // A discovered endpoint may live on a different host than the default
    // (learn.studygo.com, teacher.studygo.com, ...), so accept a full URL as
    // well as a bare path rather than forcing everything through
    // api.studygo.com.
    //
    // **The host is checked before it is used, because this field decides
    // where the session token goes.** `StudyGoClient.fetch` attaches
    // `__Host-token-master` to every request it makes, as a cookie and as
    // `x-auth-token`, and it attaches it to whatever base URL it was built
    // with. So until 2026-09-09 pasting any absolute URL here sent the live
    // credential to that host — over plain HTTP if the URL said so, since
    // `startsWith('http')` matches both schemes. Nobody had to be malicious:
    // a URL copied out of a bug report or a search result is enough.
    //
    // https-only for the same reason the cookie carries the `__Host-` prefix:
    // a token is not sent in the clear. A StudyGo host that answered on
    // http:// would be indistinguishable from anyone on the path.
    //
    // One wording, reached two ways. The check below can only see a URL that
    // announces itself with a scheme; `StudyGoClient` catches the rest, and
    // both are the same mistake to the person who typed it.
    String refusal() => '$path -> refused.\n\n'
        'The probe attaches this session’s StudyGo token to every '
        'request, so it will only address https:// on studygo.com and its '
        'subdomains, under /api/. Paste a bare path to use '
        '${StudyGoClient.defaultBaseUrl}.';

    var baseUrl = StudyGoClient.defaultBaseUrl;
    var target = path;
    if (path.startsWith('http')) {
      // `tryParse` rather than `parse`: this is a free-text field, and a
      // malformed URL should be a message rather than an uncaught exception.
      final uri = Uri.tryParse(path);
      //
      // Under `/api/` as well as on StudyGo's host: its page loads a tag
      // server from a subdomain of its own, the observer lists those
      // addresses with the rest, and a tap on one sent the token there.
      if (uri == null ||
          uri.scheme != 'https' ||
          !isStudyGoHost(uri.host) ||
          !uri.path.startsWith('/api/')) {
        _show(refusal());
        return;
      }
      // `origin` rather than scheme + host: it carries a non-default port,
      // which a hand-built string would silently drop and send the request
      // somewhere other than where the URL said.
      baseUrl = uri.origin;
      // The query survives, unlike before. `observableEndpoint` preserves
      // parameter *names* precisely so an undocumented `?page=2` can be
      // tried here — and this threw that away, so the one discovery the
      // observer exists to enable could not be acted on without retyping the
      // path by hand.
      target = uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
    }

    final client = StudyGoClient(
      httpClient: widget.httpClient,
      session: session,
      baseUrl: baseUrl,
    );
    try {
      final result = await client.fetch(target);
      // Digest first: it answers "is there dated history here?" — and now
      // "is there time here?" — at a glance, where the raw body can run to
      // tens of thousands of characters of vocabulary.
      _show('$path -> ${result.statusCode}\n\n${ResponseDigest.of(result.body)}',
          rawBody: result.body);
    } on OffOrigin {
      // The path resolved off the base URL. This is the same mistake the
      // guard above refuses, arriving by the route that guard cannot see: a
      // path beginning `@` or `.` never starts with `http`, so it is not
      // treated as a URL at all, and it is `Uri.parse` on the concatenation
      // that moves the host. `StudyGoClient` is where that is caught, because
      // that is where the token is attached.
      _show(refusal());
    } on TelemetryRefused {
      _show('$path -> refused.\n\n'
          'This address does not answer a question: it reports activity to '
          'StudyGo. The app never calls it.');
    } catch (e) {
      // SocketException (no network/DNS), HandshakeException (TLS/cert),
      // ClientException, etc. all throw before reaching the line above.
      // Without this catch the button visibly does nothing.
      _show('$path -> failed: ${e.runtimeType}');
    }
  }

  /// Whether a sweep is running, so its button cannot be pressed twice.
  bool _sweeping = false;

  /// Probes every catalogued-but-unmapped endpoint and reports one line each.
  ///
  /// State plumbing only. The traversal, the pacing and the report format are
  /// `EndpointSweep`'s — this is the composition root, and the last time it
  /// grew a traversal of its own the file reached 1,646 lines.
  Future<void> _sweepUnmapped() async {
    final session = widget.session;
    if (session == null) {
      _show('Sign in first.');
      return;
    }
    setState(() => _sweeping = true);
    _show('Sweeping ${EndpointSweep.unmapped.length} endpoints…');

    try {
      await EndpointSweep.run(
        StudyGoClient(httpClient: widget.httpClient, session: session),
        // Rendered as it goes: a sweep takes a couple of seconds and one that
        // appears only at the end looks hung for all of them.
        onProgress: (rows) => _show(EndpointSweep.report(rows)),
      );
    } finally {
      if (mounted) setState(() => _sweeping = false);
    }
  }

  /// Asks before clearing, because this screen is one a parent is *sent* to.
  ///
  /// Two error screens recommend the shell by name, so somebody arrives here
  /// following the app's own advice, on a screen full of English buttons that
  /// act the moment they are pressed. This one signs them out of StudyGo and
  /// empties the browser's cookie jar; the next sync then cannot run until
  /// they have signed in again, which on a phone means finding the password.
  ///
  /// Only this one. *Probe* and *Sweep* are reads, and the audit's own note
  /// groups them together — but a read that returns a wall of JSON costs a
  /// scroll, where this costs a login.
  Future<void> _confirmClearSession() async {
    final agreed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear the session?'),
        content: const Text(
          'Signs out of StudyGo on this device and empties the browser '
          'cookies, so the next sign-in is a cold one. Nothing already '
          'stored is deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear session'),
          ),
        ],
      ),
    );
    if (agreed ?? false) await _clearSession();
  }

  Future<void> _clearSession() async {
    try {
      await widget.sessionStore.clear();
      // Clearing only the keystore copy leaves the WebView's own cookie jar
      // signed in, so the next "Sign in" instantly re-captures with no login
      // prompt — the user cannot test a cold login. Clear the browser's
      // cookies too.
      await CookieManager.instance().deleteAllCookies();
      if (mounted) {
        widget.onSessionCleared();
        _show('Session cleared (secure storage and browser cookies).');
      }
    } catch (e) {
      // A failure here must not look like success: the user would press
      // "Sign in" next, get instantly re-signed-in from a jar or keystore
      // entry that was never actually cleared, and mistake that for I2
      // having regressed.
      _show('Failed to clear session: ${e.runtimeType}');
    }
  }

  /// Describes the captured token without ever revealing it.
  ///
  /// Absent and empty are told apart here rather than in [TokenInfo], because
  /// that difference is about the session store and not about the token: no
  /// cookie at all and a cookie holding an empty string are different bugs.
  /// Everything past that is [TokenInfo]'s one parse — see
  /// [TokenInfo.describeShapeAt] for why the shell stopped reading the JWT
  /// itself.
  String _describeToken() {
    final captured = widget.session?.values[StudyGoClient.authCookieName];
    if (captured == null) return 'auth token: ABSENT';
    if (captured.isEmpty) return 'auth token: present but EMPTY';
    return 'auth token: '
        '${TokenInfo.parse(captured).describeShapeAt(_now())}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Debug shell'),
        leading: IconButton(
          tooltip: 'Back to the dashboard',
          icon: const Icon(Icons.arrow_back),
          onPressed: widget.onBack,
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The controls scroll as a group rather than standing at
            // their natural height. Task 7 added a button row and a
            // report block to a column that already ended in an Expanded
            // dump, and on a phone-sized viewport the fixed part now
            // plausibly exceeds the screen — which does not degrade, it
            // overflows with yellow stripes. A loose Flexible takes only
            // the height the controls need on a desktop window and
            // scrolls them on a handset, so the Android verification this
            // task exists for cannot be derailed by a layout error.
            Flexible(
              child: SingleChildScrollView(child: _controls(context)),
            ),
            const Divider(),
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: 'Copy, without the raw response',
                icon: const Icon(Icons.copy_outlined),
                onPressed: () =>
                    Clipboard.setData(ClipboardData(text: _dump)),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(_dump),
                    if (_rawBody case final body?) ...[
                      const Divider(),
                      // Said where it is read, so the rule is not only in
                      // a comment: this part is his data, and Copy leaves
                      // it here.
                      Text('Raw response — his data, not copied by the button',
                          style: Theme.of(context).textTheme.labelLarge),
                      const SizedBox(height: 4),
                      SelectableText(body),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Everything above the response dump: session state, the probe box,
  /// the shortcut buttons and the Phase 2 sync panel.
  ///
  /// A method rather than a widget class because it closes over half of
  /// this State and has no identity of its own — unlike [SyncPanel],
  /// which is a widget precisely so it can be tested apart from the
  /// keystore and the web view this screen cannot do without.
  Widget _controls(BuildContext context) {
    final names = widget.session?.names.join(', ') ?? 'none';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SelectableText('Built from: '
            '${widget.builtFrom.isEmpty ? 'not recorded' : widget.builtFrom}'),
        const SizedBox(height: 4),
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
                decoration: InputDecoration(
                  labelText: 'Endpoint path',
                  hintText: Endpoints.userData,
                  isDense: true,
                  border: const OutlineInputBorder(),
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
              onPressed: () => widget.onLogin(note: _show),
              child: const Text('Sign in')),
          ElevatedButton(
              onPressed: _sweeping ? null : _sweepUnmapped,
              child: Text(_sweeping ? 'Sweeping…' : 'Sweep unmapped')),
          // Confirmed to exist by observing StudyGo's own client. The
          // original /results and /lists shortcuts are gone: they came
          // from a 2016 pre-rebrand client and both 404.
          // Named from the catalogue rather than spelled out again. These
          // were fourteen string literals sitting beside the constants that
          // already defined them — and `Endpoints` exists so that "have we
          // only ever called what we observed?" is answerable by reading one
          // file, which a second copy of the list quietly undoes.
          for (final shortcut in [
            ...EndpointSweep.mapped,
            Endpoints.topicQnaQuestions(1620),
            ...EndpointSweep.unmapped,
          ])
            OutlinedButton(
                onPressed: () {
                  setState(() => _pathController.text = shortcut);
                  _probe(shortcut);
                },
                child: Text(shortcut.replaceFirst('/api/v3', ''))),
          ElevatedButton(
              onPressed: _confirmClearSession,
              child: const Text('Clear session')),
        ]),
        const Divider(),
        SyncPanel(
          session: widget.session,
          database: widget.database,
          databaseFile: widget.databaseFile,
          httpClient: widget.httpClient,
          busy: widget.busy,
          onReport: widget.onReport,
        ),
        const Divider(),
        // Below sync because that is the order the two are used in — fetch,
        // then derive — and because a parse with an empty store is a run that
        // reports nothing and explains nothing.
        ParsePanel(database: widget.database, busy: widget.busy),
        MetricsPanel(database: widget.database, busy: widget.busy),
        if (widget.endpoints.isNotEmpty) ...[
          const Divider(),
          Row(
            children: [
              Expanded(
                child: Text(
                    'Endpoints observed (${widget.endpoints.length}) — tap to probe:',
                    style: Theme.of(context).textTheme.labelLarge),
              ),
              // Chips cannot be selected, so until this the list could be
              // read and tapped but not sent to anybody — and sending it is
              // the point of a browse session. Addresses only: the observer
              // keeps parameter names and never their values.
              IconButton(
                tooltip: 'Copy the addresses',
                icon: const Icon(Icons.copy_outlined),
                onPressed: () => Clipboard.setData(
                    ClipboardData(text: widget.endpoints.join('\n'))),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 160),
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 6,
                runSpacing: 2,
                children: [
                  for (final endpoint in widget.endpoints)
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
      ],
    );
  }
}
