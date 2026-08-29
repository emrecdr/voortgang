import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;

import 'api/studygo_client.dart';
import 'dashboard/dashboard_screen.dart';
import 'dashboard/theme.dart';
import 'dev/metrics_panel.dart';
import 'dev/response_digest.dart';
import 'parser/parser_service.dart';
import 'refresh.dart';
import 'session/login_page.dart';
import 'session/session_cookies.dart';
import 'session/session_store.dart';
import 'session/token_info.dart';
import 'store/database.dart';
import 'store/database_file.dart';
import 'sync/sync_service.dart';

void main() {
  runApp(const SkeletonApp());
}

class SkeletonApp extends StatelessWidget {
  const SkeletonApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'StudyGo Tracker',
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: const HomePage(),
      );
}

/// The long-running job that currently owns the snapshot store, if any.
///
/// [SyncPanel] and [ParsePanel] are separate widgets with separate buttons,
/// but they are not separate users of the database: a sync appends snapshots
/// while a parse reads them, and `replayAll` deletes and rebuilds every
/// derived row inside a *single* write transaction. Letting the two overlap
/// would either stall the sync behind a minutes-long lock or leave a replay
/// racing snapshots that arrived after it chose what to rebuild.
///
/// So the panels share one lock, held in [_HomePageState] and passed down.
/// Whichever job takes it first names itself here; the other panel disables
/// its buttons and *says which job is holding it*, because "the button is
/// grey" and "a sync is running" are different amounts of information and only
/// the second one tells you to wait rather than to file a bug.
///
/// Nullable everywhere it is accepted, and null means "no coordination" — a
/// widget test that pumps one panel alone should not have to construct a lock
/// for a job that cannot exist in it.
enum StoreJob { sync, parse }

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

  /// The one on-disk database, opened once for the life of the app.
  ///
  /// Null while it is still opening and after an open failure, which
  /// [SyncPanel] renders as "database not open" rather than crashing on a
  /// button press. Opening it here rather than inside the panel means the
  /// file is opened exactly once however many times the panel rebuilds — two
  /// connections to the same sqlite file is a lock contention bug waiting for
  /// a backfill to expose it.
  AppDatabase? _database;

  /// Kept beside [_database] because "how big is the store" is a question
  /// about the file, and drift hands out no path once the database is open.
  File? _databaseFile;

  /// Held here rather than in either panel because it is shared between them.
  /// See [StoreJob].
  final ValueNotifier<StoreJob?> _busy = ValueNotifier(null);

  /// The last sync run this session, or null before the first one.
  ///
  /// Held at the root rather than only in [SyncPanel] because the dashboard
  /// needs it and the panel is inside the shell the dashboard replaces. Not
  /// persisted: a report describes a run, and after a restart the honest
  /// answer to "did the last sync get everything" is that this app has not
  /// run one. The store's shortfall outlives the process; the knowledge of
  /// it does not, and inventing it back would be a claim with nothing behind
  /// it.
  SyncReport? _lastReport;

  /// Why the last dashboard refresh threw, or null.
  ///
  /// Separate from [_lastReport]: a report describes a run that finished and
  /// says what StudyGo did to it, where this is the run that did not finish
  /// at all. Held here rather than in `DashboardScreen` because pulling to
  /// refresh rebuilds that widget, which would clear the message that
  /// rebuild was meant to show.
  String? _refreshError;

  /// When the running refresh started, or null when none is.
  ///
  /// Drives the elapsed counter on the dashboard. `SyncService` returns one
  /// report at the end and nothing on the way, so elapsed time is the only
  /// progress there is to show — and on a backfill it is the difference
  /// between a screen that is working and one that looks hung.
  DateTime? _refreshStartedAt;

  /// Rebuilds once a second, purely to advance that counter.
  Timer? _refreshTicker;

  /// Fetch and derive, as the one press a parent means by "Sync now".
  ///
  /// The debug shell's two buttons stay two buttons — telling a failed fetch
  /// apart from a failed parse is what that screen is for. Here they are one
  /// operation, because a sync without a parse changes the store and nothing
  /// on this screen. See [StoreRefresh].
  Future<void> _refresh() async {
    final session = _session;
    final database = _database;
    // Re-checked rather than trusted to the disabled button, for the reason
    // both panels re-check: an affordance is not an invariant, and the null
    // checks are what promote the two locals.
    if (session == null || database == null || _busy.value != null) return;

    _busy.value = StoreJob.sync;
    _refreshTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    setState(() {
      _refreshError = null;
      _refreshStartedAt = DateTime.now();
    });
    try {
      final report = await StoreRefresh(
        session: session,
        database: database,
        httpClient: _httpClient,
      ).run();
      if (mounted) setState(() => _lastReport = report);
    } catch (e) {
      // The type, never the message. A sqlite exception can quote the
      // statement parameter holding a raw StudyGo body, which is the same
      // reason neither panel prints one.
      if (mounted) {
        setState(() {
          _refreshError = 'The refresh did not finish (${e.runtimeType}). '
              'The debug shell shows what each step did.';
        });
      }
    } finally {
      _refreshTicker?.cancel();
      _refreshTicker = null;
      _refreshStartedAt = null;
      // Last, and the rebuild it triggers is what clears the strip above.
      _busy.value = null;
    }
  }

  /// Whether the stored token's own `exp` has already passed.
  ///
  /// The half of "the session is dead" that survives a restart. A 401 is only
  /// learned by running a sync, so on a cold launch the reactive signal is
  /// always absent — which is exactly when a parent opening the app after a
  /// week most needs telling. Reading the token costs nothing and needs no
  /// request.
  ///
  /// Read at the composition root, which is the only place allowed to touch
  /// the clock. The banner therefore appears at the next rebuild after
  /// expiry rather than the instant of it, which for a session lasting about
  /// ten days is a distinction without a difference.
  bool get _sessionTokenExpired =>
      TokenInfo.parse(_session?.values[StudyGoClient.authCookieName])
          .isExpiredAt(DateTime.now());

  /// Whether the Phase 1-4 debug shell is showing instead of the dashboard.
  ///
  /// Defaults to false: the app opens on what it is for. The shell stays
  /// reachable because it is the only surface that shows raw responses,
  /// parse failures and endpoint discovery.
  bool _showDebugShell = false;

  /// StudyGo endpoints observed being requested by StudyGo's own site inside
  /// the login web view. This is how the real API surface is discovered —
  /// by watching the official client, rather than by probing paths against
  /// their server. Addresses only; query strings are stripped upstream.
  final Set<String> _endpoints = {};

  @override
  void initState() {
    super.initState();
    _loadSession();
    _openDatabase();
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

  /// Opens the snapshot store, forcing the connection and any pending
  /// migration to run now rather than on the first sync.
  ///
  /// A `select 1` looks pointless and is not: drift opens lazily, so without
  /// it a database that cannot be created — a read-only support directory, a
  /// file left behind by a newer schema — would first report itself in the
  /// middle of a backfill, as a failed sync rather than as what it is.
  Future<void> _openDatabase() async {
    try {
      final file = await appDatabaseFile();
      final database = openAppDatabaseAt(file);
      await database.customSelect('select 1').getSingle();
      if (!mounted) {
        // Disposed while the file was opening. Closing is not tidiness: the
        // background isolate drift spawned outlives this widget otherwise.
        await database.close();
        return;
      }
      setState(() {
        _database = database;
        _databaseFile = file;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _dump = 'Failed to open the snapshot store: $e');
      }
    }
  }

  @override
  void dispose() {
    _httpClient.close();
    _pathController.dispose();
    _refreshTicker?.cancel();
    _busy.dispose();
    // Not awaited — dispose cannot be async — but still issued, because
    // closing is what shuts down drift's background isolate and flushes the
    // journal. `unawaited` says that is deliberate rather than forgotten.
    unawaited(_database?.close());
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
  /// Absent and empty are told apart here rather than in [TokenInfo], because
  /// that difference is about the session store and not about the token: no
  /// cookie at all and a cookie holding an empty string are different bugs.
  /// Everything past that is [TokenInfo]'s one parse — see
  /// [TokenInfo.describeShapeAt] for why the shell stopped reading the JWT
  /// itself.
  String _describeToken() {
    final captured = _session?.values[StudyGoClient.authCookieName];
    if (captured == null) return 'auth token: ABSENT';
    if (captured.isEmpty) return 'auth token: present but EMPTY';
    return 'auth token: '
        '${TokenInfo.parse(captured).describeShapeAt(DateTime.now())}';
  }

  @override
  Widget build(BuildContext context) {
    // The dashboard is what the app is for; the debug shell is how the next
    // problem gets diagnosed. Keeping both, with the shell one tap away
    // rather than deleted, is deliberate — a dashboard cannot show what it
    // cannot parse, and every unknown so far was found in the shell.
    if (!_showDebugShell) {
      // Listening to the lock rather than reading it once. `_busy` is a
      // notifier and this state never subscribed to it, so `syncing` was
      // fixed at whatever it happened to be when the frame was built — a
      // spinner that could not have appeared, latent until the button it
      // drives was finally wired up.
      return ValueListenableBuilder<StoreJob?>(
        valueListenable: _busy,
        builder: (context, job, _) {
          final startedAt = _refreshStartedAt;
          return DashboardScreen(
            database: _database,
            // Any store job, not only a sync: a parse started in the shell
            // holds the same lock, and a button that looked pressable during
            // one would do nothing when pressed.
            syncing: job != null,
            syncIncomplete: _lastReport?.incomplete ?? false,
            // Either way of knowing. The 401 is the observed fact and the
            // token's expiry is the one available before any request has been
            // made; both mean the same thing to a parent, and the banner says
            // the same thing to both.
            sessionExpired:
                (_lastReport?.sessionExpired ?? false) || _sessionTokenExpired,
            syncError: _refreshError,
            syncElapsed: startedAt == null
                ? null
                : DateTime.now().difference(startedAt),
            // Null with no session or no database, which hides the control.
            // Non-null throughout a run, so that `syncing` disables it rather
            // than it vanishing mid-sync — a control that disappeared would
            // read as the app having lost the session.
            onSync: _session != null && _database != null ? _refresh : null,
            onOpenDebugShell: () => setState(() => _showDebugShell = true),
          );
        },
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Debug shell'),
        leading: IconButton(
          tooltip: 'Back to the dashboard',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => setState(() => _showDebugShell = false),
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

  /// Everything above the response dump: session state, the probe box,
  /// the shortcut buttons and the Phase 2 sync panel.
  ///
  /// A method rather than a widget class because it closes over half of
  /// this State and has no identity of its own — unlike [SyncPanel],
  /// which is a widget precisely so it can be tested apart from the
  /// keystore and the web view this screen cannot do without.
  Widget _controls(BuildContext context) {
    final names = _session?.names.join(', ') ?? 'none';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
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
            // Observed 2026-08-26 and not yet understood. These are here to
            // be probed: several plausibly hold the practice that makes up
            // the streak gap — StudyGo counts 13 consecutive days where the
            // exercise endpoints show 3, and the difference has always been
            // word lists and quizzes this app cannot see.
            //
            // `send_event` was observed in the same session and is
            // deliberately absent: it is a write. See Endpoints.
            '/api/v3/user_quizzes/683160',
            '/api/v3/folders',
            '/api/v3/get_user_data/added_items',
            '/api/v3/practiceable_items/created',
            '/api/v3/subjects/suggested_subjects',
            '/api/v3/public/subjects/28',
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
        const Divider(),
        SyncPanel(
          session: _session,
          database: _database,
          databaseFile: _databaseFile,
          httpClient: _httpClient,
          busy: _busy,
          onReport: (report) {
            if (mounted) setState(() => _lastReport = report);
          },
        ),
        const Divider(),
        // Below sync because that is the order the two are used in — fetch,
        // then derive — and because a parse with an empty store is a run that
        // reports nothing and explains nothing.
        ParsePanel(database: _database, busy: _busy),
        MetricsPanel(database: _database, busy: _busy),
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
      ],
    );
  }
}

/// Runs a sync and shows what it did, plus what is in the store.
///
/// **Nothing rendered here can carry session material, and that is a property
/// of what it is given rather than of the formatting below.** A [SyncReport]
/// holds counters, paths from `Endpoints`, and failure reasons built from
/// exception messages — never a header, never a cookie, never a response
/// body. The store summary is counts and a byte total. The one column that
/// could conceivably hold a secret, `Snapshots.raw`, is never read by this
/// widget at all. The probe view above deliberately does print raw bodies;
/// this panel deliberately does not, so the two are not accidentally
/// interchangeable.
///
/// Split out as its own widget rather than folded into [_HomePageState]
/// because it is the only part of this screen that can be tested: it needs
/// no keystore, no web view and no platform channel, so a widget test can
/// hand it a fake `http.Client` and an in-memory database and drive a whole
/// sync. See `test/sync_panel_test.dart`.
class SyncPanel extends StatefulWidget {
  const SyncPanel({
    super.key,
    required this.session,
    required this.database,
    required this.httpClient,
    this.databaseFile,
    this.busy,
    this.onReport,
    this.requestInterval = SyncService.defaultRequestInterval,
  });

  /// Called with each completed run, so the dashboard can say what the last
  /// sync could not do.
  ///
  /// A callback rather than lifting the sync into [_HomePageState]: this panel
  /// owns the whole run — the lock, the ticker, the guard against a second
  /// press — and moving that to the root to expose two booleans would trade a
  /// tested unit for an untestable one. Null in the widget tests, which care
  /// about the panel and not about who is listening.
  final ValueChanged<SyncReport>? onReport;

  /// Null until a login is captured. The sync button is disabled in that
  /// state rather than hidden, so the reason ("Sign in first") has somewhere
  /// to appear.
  final SessionCookies? session;

  /// Null while the file is opening, or after opening it failed.
  final AppDatabase? database;

  /// Reused rather than created per sync: `http.Client` pools connections,
  /// and a backfill of a hundred-odd requests is precisely the case where
  /// that matters.
  final http.Client httpClient;

  /// Only needed to report the store's size. Null for an in-memory database,
  /// where there is no file and the honest answer is to say so.
  final File? databaseFile;

  /// The lock this panel shares with [ParsePanel]. See [StoreJob].
  ///
  /// Null means nothing else can be touching the store, which is true of a
  /// widget test that pumps this panel on its own — so the tests written
  /// before [ParsePanel] existed keep describing the behaviour they were
  /// written for, rather than being retrofitted with a lock they have no use
  /// for.
  final ValueNotifier<StoreJob?>? busy;

  /// Overridable so widget tests do not spend the real 250 ms per request.
  /// Production always uses the default — the pacing exists for StudyGo's
  /// benefit, not this app's, and a UI that could shorten it would eventually
  /// be asked to.
  final Duration requestInterval;

  @override
  State<SyncPanel> createState() => _SyncPanelState();
}

class _SyncPanelState extends State<SyncPanel> {
  /// Guards against a second concurrent run. Two syncs sharing one store
  /// would each read the same bookmarks, fetch the same topics and record two
  /// observations of one body — doubling the request count this phase is
  /// judged on, against someone else's server.
  bool _syncing = false;

  /// Drives the "still alive" counter. A first backfill is minutes long with
  /// no per-request progress to report — [SyncService] returns one report at
  /// the end — so an elapsed time that visibly advances is the only honest
  /// evidence the app is working rather than hung.
  DateTime? _syncStartedAt;
  Timer? _ticker;

  SyncReport? _report;
  _StoreStats? _stats;

  /// One line of status: what went wrong on the last press.
  String? _message;

  /// Why sync cannot run, or null when it can.
  ///
  /// Both disables the button and is shown next to it. Disabling alone would
  /// leave the most common state of this screen — freshly launched, no login
  /// captured — as a dead button with no explanation, and a message that only
  /// appears after a press is a message the user has to guess at first.
  String? get _unavailableReason {
    if (widget.session == null) {
      return 'Sign in first — sync needs the captured session.';
    }
    if (widget.database == null) {
      return 'The snapshot store is not open.';
    }
    if (widget.busy?.value == StoreJob.parse) {
      return 'A parse is running — it holds the store. Wait for it.';
    }
    return null;
  }

  /// Whether a parse currently owns the store.
  ///
  /// Separate from [_unavailableReason] because it also gates *Store stats*,
  /// which has no other precondition: a `select` issued during `replayAll`'s
  /// single write transaction does not fail, it queues, and a stats button
  /// that silently does nothing for two minutes is indistinguishable from one
  /// that is broken.
  bool get _parseHoldsStore => widget.busy?.value == StoreJob.parse;

  @override
  void initState() {
    super.initState();
    widget.busy?.addListener(_onBusyChanged);
  }

  @override
  void didUpdateWidget(covariant SyncPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.busy, widget.busy)) {
      oldWidget.busy?.removeListener(_onBusyChanged);
      widget.busy?.addListener(_onBusyChanged);
    }
  }

  /// The other panel took or released the lock, so this one's buttons have to
  /// change even though nothing about *its* state did.
  void _onBusyChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.busy?.removeListener(_onBusyChanged);
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _sync() async {
    // The button is disabled in all three of these states. They are re-checked
    // because that is an affordance and these are the invariants behind it —
    // and because the null checks are what promote the two fields below.
    if (_syncing) return;

    final session = widget.session;
    final database = widget.database;
    if (session == null || database == null || _parseHoldsStore) {
      setState(() => _message = _unavailableReason);
      return;
    }

    // Captured rather than read off `widget` in the `finally`: the panel can
    // be disposed while a backfill is in flight, and a lock this run took and
    // did not release would leave the parse button dead for the rest of the
    // session with nothing on screen to explain it.
    final busy = widget.busy;
    busy?.value = StoreJob.sync;

    // Rebuilds once a second purely to advance the elapsed counter.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    setState(() {
      _syncing = true;
      _syncStartedAt = DateTime.now();
      // Cleared rather than left in place: a report from the previous run
      // sitting under a progress bar reads as this run's, and the counters
      // are exactly the thing someone would misread.
      _report = null;
      _stats = null;
      _message = null;
    });

    try {
      final report = await SyncService(
        client: StudyGoClient(
          httpClient: widget.httpClient,
          session: session,
        ),
        snapshots: SnapshotStore(database),
        topicStates: TopicStateStore(database),
        requestInterval: widget.requestInterval,
      ).sync();
      // Before the mounted check, deliberately. Leaving the shell for the
      // dashboard mid-run disposes this panel, and that is exactly the case
      // where the dashboard needs the outcome — a report dropped here would
      // be dropped precisely when someone had gone to look at it.
      widget.onReport?.call(report);
      if (!mounted) return;
      setState(() => _report = report);
    } catch (e) {
      // `SyncService.sync` is documented never to throw for anything StudyGo
      // can do to it, so anything arriving here came from sqlite — and a
      // sqlite exception can quote the statement's parameters, one of which
      // is a raw StudyGo response body. The type is shown and the message is
      // not, for the same reason the rest of this panel shows no bodies.
      if (!mounted) return;
      setState(() => _message = 'Sync failed unexpectedly: ${e.runtimeType}');
    } finally {
      _ticker?.cancel();
      _ticker = null;
      busy?.value = null;
      if (mounted) setState(() => _syncing = false);
    }
  }

  /// Reads the store's shape. Needs no session — the point of asking is often
  /// precisely that the session is gone and the question is what survived.
  Future<void> _showStats() async {
    final database = widget.database;
    if (database == null) {
      setState(() => _message = 'The snapshot store is not open.');
      return;
    }
    try {
      final file = widget.databaseFile;
      final stats = _StoreStats(
        snapshots: await _countRowsIn(database, database.snapshots),
        observations: await _countRowsIn(database, database.observations),
        topicsBookmarked: await _countRowsIn(database, database.topicStates),
        distinctEndpoints: await _countDistinctEndpoints(database),
        // Phase 3. The derived half of the store belongs in the same answer as
        // the raw half: "1,400 snapshots and 0 events" is a broken app, and it
        // is only obviously broken when the two numbers sit side by side.
        eventsByType: await ParsedEventStore(database).countsByType(),
        parseFailures: await _countRowsIn(database, database.parseFailures),
        bytesOnDisk: file == null ? null : await databaseBytesOnDisk(file),
      );
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _message = null;
      });
    } catch (e) {
      // Same reasoning as the sync catch above: type only.
      if (!mounted) return;
      setState(() => _message = 'Could not read the store: ${e.runtimeType}');
    }
  }

  /// How many distinct URLs the store holds a body for.
  ///
  /// Worth showing next to the raw snapshot count because the two answer
  /// different questions: snapshots grow every time a body *changes*, so a
  /// store with 400 snapshots over 30 endpoints is a store that has been
  /// watching 30 things change, which is exactly what this phase is for.
  Future<int> _countDistinctEndpoints(AppDatabase database) async {
    final endpoints = database.snapshots.endpoint.count(distinct: true);
    final query = database.selectOnly(database.snapshots)
      ..addColumns([endpoints]);
    return (await query.getSingle()).read(endpoints) ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final report = _report;
    final stats = _stats;
    final startedAt = _syncStartedAt;
    final unavailable = _unavailableReason;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      // This panel is embedded in a scroll view, so it must claim exactly the
      // height it uses and no more.
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ElevatedButton(
              // Disabled rather than merely guarded: a button that stays
              // pressable during a two-minute backfill invites the second tap
              // this panel exists to prevent.
              onPressed: _syncing || unavailable != null ? null : _sync,
              child: Text(_syncing ? 'Syncing…' : 'Sync now'),
            ),
            OutlinedButton(
              onPressed: _syncing || widget.database == null || _parseHoldsStore
                  ? null
                  : _showStats,
              child: const Text('Store stats'),
            ),
            if (_syncing && startedAt != null)
              Text(
                'running '
                '${_formatDuration(DateTime.now().difference(startedAt))}',
                style: theme.textTheme.labelMedium,
              ),
            if (!_syncing && unavailable != null)
              Text(unavailable, style: theme.textTheme.labelMedium),
          ],
        ),
        if (_syncing) ...[
          const SizedBox(height: 6),
          // Indeterminate on purpose. Sync reports once, at the end, so a
          // determinate bar would have to invent a fraction — and inventing
          // one that stalled at 90% is worse than admitting there is no
          // fraction to show.
          const LinearProgressIndicator(),
        ],
        if (_message != null) ...[
          const SizedBox(height: 6),
          Text(_message!, style: theme.textTheme.labelLarge),
        ],
        if (report != null && report.sessionExpired) ...[
          const SizedBox(height: 6),
          _Banner(
            'Session expired — sign in again. '
            'Everything fetched before the 401 is stored.',
            color: theme.colorScheme.errorContainer,
            textColor: theme.colorScheme.onErrorContainer,
          ),
        ],
        if (report != null && report.budgetExhausted) ...[
          const SizedBox(height: 6),
          _Banner(
            'Stopped at this run\'s request ceiling. Press Sync now again to '
            'carry on from where it stopped — nothing was lost.',
            color: theme.colorScheme.secondaryContainer,
            textColor: theme.colorScheme.onSecondaryContainer,
          ),
        ],
        if (report != null || stats != null) ...[
          const SizedBox(height: 6),
          ConstrainedBox(
            // The report is a dozen lines and the failure list is unbounded,
            // so it scrolls inside a fixed slice rather than pushing the dump
            // below it off the screen.
            constraints: const BoxConstraints(maxHeight: 220),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (stats != null)
                    SelectableText(stats.describe(),
                        style: theme.textTheme.bodySmall),
                  if (stats != null && report != null)
                    const SizedBox(height: 8),
                  if (report != null) ...[
                    SelectableText(_describeReport(report),
                        style: theme.textTheme.bodySmall),
                    if (report.failures.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text('Failures (${report.failures.length}):',
                          style: theme.textTheme.labelMedium),
                      for (final failure in report.failures)
                        // `SyncFailure.toString` is documented as being for a
                        // debug screen, and is a path plus a status plus a
                        // reason — no header ever reaches it.
                        SelectableText('  • $failure',
                            style: theme.textTheme.bodySmall),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// `select count(*) from <table>`, expressed through drift's builder rather
/// than as SQL text so that a table renamed in `database.dart` breaks this
/// screen at compile time instead of at the moment someone presses the button.
///
/// Top-level rather than a method on [_SyncPanelState] because [ParsePanel]
/// asks the same question — "how many snapshots am I about to reparse" — and
/// the answer should not depend on which panel is asking.
Future<int> _countRowsIn(
  AppDatabase database,
  drift.TableInfo<drift.Table, dynamic> table,
) async {
  final rows = drift.countAll();
  final query = database.selectOnly(table)..addColumns([rows]);
  return (await query.getSingle()).read(rows) ?? 0;
}

/// The report as text, in the order the questions get asked: what did it
/// cost, what did it get, and can the result be trusted.
String _describeReport(SyncReport report) {
  final lines = <String>[
    'Sync finished in ${_formatDuration(report.elapsed)}'
        '${report.isClean ? '' : ' (partial)'}',
    'requested ${report.requested}  ·  fetched ${report.fetched}  ·  '
        'skipped ${report.skipped}  ·  failed ${report.failed}',
    'topics: ${report.topicsFetched} fetched, ${report.topicsSkipped} skipped',
    'exercises: ${report.exercisesFetched} fetched, '
        '${report.exercisesSkipped} skipped',
    'recent_items: ${report.recentItemsReceived} of '
        '${report.recentItemsTotal} received',
    'incomplete: ${_yesNo(report.incomplete)}  ·  '
        'session expired: ${_yesNo(report.sessionExpired)}  ·  '
        'budget exhausted: ${_yesNo(report.budgetExhausted)}',
  ];
  if (report.nonTopicItems > 0 || report.unreadableItems > 0) {
    lines.add('recent_items entries not followed: '
        '${report.nonTopicItems} non-topic, '
        '${report.unreadableItems} unreadable');
  }
  final unpaginated = report.recentItemsTotal > report.recentItemsReceived;
  if (report.incomplete && unpaginated) {
    // The one incompleteness that is not a fault and will not clear itself:
    // saying so here stops it being re-investigated every run.
    lines.add('(StudyGo returns one page of recent_items and the pagination '
        'parameter has never been observed — see plan Task 4, step 4.)');
  }
  return lines.join('\n');
}

String _yesNo(bool value) => value ? 'YES' : 'no';

/// Human-scaled durations. Milliseconds are what a steady-state sync takes,
/// minutes are what a first backfill takes, and one format cannot show both
/// without lying about precision at one end.
String _formatDuration(Duration duration) {
  if (duration.inSeconds < 1) return '${duration.inMilliseconds} ms';
  if (duration.inMinutes < 1) {
    return '${(duration.inMilliseconds / 1000).toStringAsFixed(1)} s';
  }
  return '${duration.inMinutes}m ${duration.inSeconds % 60}s';
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// What the store holds, as counts. Deliberately holds no row content: see
/// the note on [SyncPanel].
class _StoreStats {
  final int snapshots;
  final int observations;
  final int topicsBookmarked;
  final int distinctEndpoints;

  /// Keyed by the on-disk `ParsedEvents.type` string, which is an enum name
  /// like `exerciseAttempt`. Only types with rows appear — see
  /// [_describeEventCounts] for why that is not what gets rendered.
  final Map<String, int> eventsByType;

  /// Rows in `ParseFailures`, shown here as a headline number so that "is
  /// anything broken" is answerable without pressing anything else.
  /// [ParsePanel] is where the individual failures are readable.
  final int parseFailures;

  /// Null for an in-memory database, which has no file to measure.
  final int? bytesOnDisk;

  const _StoreStats({
    required this.snapshots,
    required this.observations,
    required this.topicsBookmarked,
    required this.distinctEndpoints,
    required this.eventsByType,
    required this.parseFailures,
    required this.bytesOnDisk,
  });

  String describe() => 'Store: $snapshots snapshots  ·  '
      '$observations observations  ·  '
      '$distinctEndpoints distinct endpoints  ·  '
      '$topicsBookmarked topics bookmarked\n'
      'on disk: ${_describeSize()}\n'
      '${_describeEventCounts(eventsByType)}\n'
      'parse failures recorded: $parseFailures';

  String _describeSize() {
    final bytes = bytesOnDisk;
    return bytes == null ? 'in memory' : _formatBytes(bytes);
  }
}

/// The six event types, in the order Task 1 introduced them.
///
/// Duplicated from the private `_EventType` enum in `parser_service.dart`
/// rather than read from it, because Task 4 may not edit that file to make the
/// enum public. The duplication is made harmless by [_describeEventCounts],
/// which renders any type it finds in the database and does *not* find here —
/// so a seventh event type added in Phase 4 shows up as an unlabelled extra
/// rather than being silently omitted from the one screen that counts them.
const List<String> _eventTypeOrder = [
  'exerciseAttempt',
  'questionOutcome',
  'topicSnapshot',
  'profileSnapshot',
  'plannedLesson',
  'practiceSuggestion',
];

/// Event counts, one line, every known type present.
///
/// Zeroes are printed rather than omitted. A type that is simply missing from
/// the line reads as "not measured"; a type showing `0` reads as "measured,
/// and there are none" — and `QuestionOutcome 0` after a sync that fetched
/// thirty exercises is exactly the upstream-rename symptom spec §10 wants
/// loud.
String _describeEventCounts(Map<String, int> countsByType) {
  final total = countsByType.values.fold(0, (sum, count) => sum + count);
  final unknown = countsByType.keys.where((k) => !_eventTypeOrder.contains(k));
  final parts = [
    for (final type in _eventTypeOrder)
      '${_eventTypeLabel(type)} ${countsByType[type] ?? 0}',
    for (final type in unknown) '${_eventTypeLabel(type)} ${countsByType[type]}',
  ];
  return 'events: $total total — ${parts.join('  ·  ')}';
}

/// `exerciseAttempt` → `ExerciseAttempt`, so the screen names the Dart type a
/// reader can go and look up rather than the column value.
String _eventTypeLabel(String storedName) => storedName.isEmpty
    ? storedName
    : storedName[0].toUpperCase() + storedName.substring(1);

/// Turns stored snapshots into stored events, and shows what that produced —
/// including, loudly, what it could not.
///
/// **Nothing rendered here can carry session material or a child's answers,
/// and that is a property of what it reads rather than of the formatting
/// below.** It touches exactly three things: a [ParseRunSummary], which is six
/// numbers and a bool; `ParseFailures`, whose three text columns are
/// documented as naming a field and the types involved and *never a value*;
/// and `select count(*)`. It never reads `Snapshots.raw`, and it never reads
/// `ParsedEvents.payload` — the column that holds the free text a child typed
/// into an exercise. The event *counts* on this screen come from a `group by`
/// that never loads a payload, and there is deliberately no code path here
/// that decodes an event, precisely so that no future edit can render one by
/// accident.
///
/// ## Why it needs no session
///
/// [ParserService] is constructed from an `AppDatabase` and nothing else. It
/// reads `Snapshots.raw` and writes derived tables; it has no client, no
/// cookies and issues no request. So parsing works signed out, and that is not
/// a curiosity — it is the point of storing raw bodies. A parser fix months
/// from now must be applicable to history captured under a session that
/// expired long ago. This panel therefore takes no `session` parameter at all,
/// which is a stronger statement than taking one and ignoring it.
///
/// Split out from [SyncPanel] rather than added to it for the same reason
/// [SyncPanel] was split out of [_HomePageState]: it is independently testable
/// — it needs no keystore, no web view and no network, only an in-memory
/// database — and the two panels answer different questions about the same
/// store. They coordinate through [StoreJob] and nothing else.
class ParsePanel extends StatefulWidget {
  const ParsePanel({super.key, required this.database, this.busy});

  /// Null while the file is opening, or after opening it failed.
  final AppDatabase? database;

  /// The lock this panel shares with [SyncPanel]. See [StoreJob].
  final ValueNotifier<StoreJob?>? busy;

  @override
  State<ParsePanel> createState() => _ParsePanelState();
}

class _ParsePanelState extends State<ParsePanel> {
  /// Guards a second concurrent run of *this* panel, the way `_syncing` does
  /// for the other one. The shared [StoreJob] lock guards against the other
  /// panel; this guards against a double tap on this one.
  bool _running = false;

  /// Which button started the run in flight, so the label can say. Not read
  /// from [_summary] — that only exists once the run is over, and the label is
  /// needed while it is not.
  bool _replayInFlight = false;

  /// Drives the "still alive" counter, for exactly the reason [SyncPanel] has
  /// one: `replayAll` reports once, at the end, and a full replay of a
  /// backfilled store is minutes long. An elapsed time that visibly advances
  /// is the only evidence available that the app is working rather than hung.
  ///
  /// It genuinely does advance. Both entry points page the database in chunks
  /// of [ParserService.chunkSize] and `await` between pages, so the event loop
  /// is pumped throughout and this timer fires. What it cannot hide is that a
  /// page of ~200 `jsonDecode` calls is synchronous work on the UI isolate:
  /// the counter stutters rather than stopping. Moving the parse to a
  /// background isolate is the real fix and belongs in the store layer, which
  /// owns the connection; this task may not edit it.
  DateTime? _startedAt;
  Timer? _ticker;

  ParseRunSummary? _summary;

  /// Every failure on disk after the run, not only the ones the run recorded.
  /// After a replay those are the same set. After an incremental `parseNew()`
  /// they are not, and the older ones are the more interesting half — a field
  /// StudyGo renamed last week is still renamed today.
  List<StoredParseFailure>? _failures;

  /// One line of status: what went wrong on the last press.
  String? _message;

  /// Why parsing cannot run, or null when it can.
  ///
  /// Notably does *not* include "sign in first". See the class doc.
  String? get _unavailableReason {
    if (widget.database == null) return 'The snapshot store is not open.';
    if (widget.busy?.value == StoreJob.sync) {
      return 'A sync is running — wait for it, then parse what it fetched.';
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    widget.busy?.addListener(_onBusyChanged);
  }

  @override
  void didUpdateWidget(covariant ParsePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.busy, widget.busy)) {
      oldWidget.busy?.removeListener(_onBusyChanged);
      widget.busy?.addListener(_onBusyChanged);
    }
  }

  void _onBusyChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.busy?.removeListener(_onBusyChanged);
    _ticker?.cancel();
    super.dispose();
  }

  /// Runs one of the two entry points and renders what it did.
  ///
  /// Both buttons land here because the difference between them is one bool
  /// and a confirmation step, and duplicating the lock-taking, the ticker and
  /// the `finally` for the sake of two call sites is how one of the copies
  /// eventually stops releasing the lock.
  Future<void> _run({required bool replay}) async {
    // Re-checked rather than trusted to the disabled button, for the same
    // reason [_SyncPanelState._sync] re-checks: an affordance is not an
    // invariant, and the null check is what promotes the field.
    if (_running) return;

    final database = widget.database;
    if (database == null || widget.busy?.value != null) {
      setState(() => _message = _unavailableReason);
      return;
    }

    // Captured, not read off `widget` later — see the note in
    // [_SyncPanelState._sync]. A replay outliving this widget must still
    // release the lock.
    final busy = widget.busy;
    busy?.value = StoreJob.parse;

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    setState(() {
      _running = true;
      _replayInFlight = replay;
      _startedAt = DateTime.now();
      // Cleared rather than left in place: a summary from the previous run
      // sitting under a progress bar reads as this run's, and a stale failure
      // list is worse than none — it is the one thing on this screen someone
      // is meant to act on.
      _summary = null;
      _failures = null;
      _message = null;
    });

    try {
      final service = ParserService(database);
      final summary =
          replay ? await service.replayAll() : await service.parseNew();
      // Read after the run rather than from the summary, which carries a count
      // and not the rows.
      final failures = await service.events.failures();
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _failures = failures;
      });
    } catch (e) {
      // `ParserService` is documented never to throw for anything a payload
      // can do to it, so anything arriving here came from sqlite — and a
      // sqlite exception can quote a statement's parameters, one of which is
      // a raw StudyGo body. Type only, for the same reason [SyncPanel] shows
      // type only.
      if (!mounted) return;
      setState(() => _message = 'Parse failed unexpectedly: ${e.runtimeType}');
    } finally {
      _ticker?.cancel();
      _ticker = null;
      busy?.value = null;
      if (mounted) setState(() => _running = false);
    }
  }

  /// Asks before replaying, and the asking is the point.
  ///
  /// **A replay is not destructive.** `Snapshots.raw` is append-only, is never
  /// written by the parser, and is the input a replay reads — so the worst a
  /// replay can do is rebuild the same events it deleted. The confirmation is
  /// therefore not protecting data.
  ///
  /// It is protecting *time*, and carrying an explanation. `replayAll` reparses
  /// the entire corpus in a single transaction: on a full backfill that is
  /// minutes during which neither panel will do anything else. The button sits
  /// in a `Wrap` one tap away from "Parse now", which finishes instantly and
  /// is what a reader almost always wants — so the two are separated by
  /// something more than proximity. And a dialog is the only place with room
  /// to say what "replay" actually means, including the reassurance that
  /// nothing captured is at risk. A tooltip would say it where nobody is
  /// looking; a dialog says it at the moment the question is live.
  ///
  /// The snapshot count is fetched first so the dialog can state the scale.
  /// "Reparse 1,431 snapshots" and "reparse 3" are different decisions and the
  /// user has no other way to tell which one they are making.
  Future<void> _confirmAndReplay() async {
    final database = widget.database;
    if (database == null) {
      setState(() => _message = 'The snapshot store is not open.');
      return;
    }

    final int snapshots;
    try {
      snapshots = await _countRowsIn(database, database.snapshots);
    } catch (e) {
      if (!mounted) return;
      setState(() => _message = 'Could not read the store: ${e.runtimeType}');
      return;
    }
    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rebuild every derived event?'),
        content: Text(
          'Replay throws away every parsed event and every recorded parse '
          'failure, then rebuilds all of them by reparsing the $snapshots '
          'stored response bodies.\n\n'
          'Nothing captured is at risk: those bodies are append-only and the '
          'parser never writes to them. On a healthy store a replay produces '
          'exactly what it deleted. This is what makes a parser bug fixable '
          'rather than permanent.\n\n'
          'It is the slow one. It runs as a single transaction, so on a full '
          'backfill it can take minutes, and nothing else will touch the '
          'store until it finishes. "Parse now" handles everything new and '
          'is what you usually want.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Replay all'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    await _run(replay: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = _summary;
    final failures = _failures;
    final startedAt = _startedAt;
    final unavailable = _unavailableReason;
    final blocked = _running || unavailable != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      // Embedded in a scroll view, so it claims exactly the height it uses.
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ElevatedButton(
              onPressed: blocked ? null : () => _run(replay: false),
              child: Text(_running && !_replayInFlight ? 'Parsing…' : 'Parse now'),
            ),
            // Deliberately a different *kind* of button, not merely a
            // different label: tonal fill and an icon, so the expensive one is
            // distinguishable at a glance and by shape rather than by reading.
            FilledButton.tonalIcon(
              onPressed: blocked ? null : _confirmAndReplay,
              icon: const Icon(Icons.replay, size: 18),
              label: Text(
                  _running && _replayInFlight ? 'Replaying…' : 'Replay all'),
            ),
            if (_running && startedAt != null)
              Text(
                'running '
                '${_formatDuration(DateTime.now().difference(startedAt))}',
                style: theme.textTheme.labelMedium,
              ),
            if (!_running && unavailable != null)
              Text(unavailable, style: theme.textTheme.labelMedium),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Parse now derives events from snapshots already stored — no session '
          'needed. Replay all discards every derived event and rebuilds it '
          'from those same stored bodies, which are never modified.',
          style: theme.textTheme.labelSmall,
        ),
        if (_running) ...[
          const SizedBox(height: 6),
          // Indeterminate for the same reason sync's is: the service reports
          // once, at the end, and a fraction invented here would be a lie that
          // stalls at 90%.
          const LinearProgressIndicator(),
        ],
        if (_message != null) ...[
          const SizedBox(height: 6),
          Text(_message!, style: theme.textTheme.labelLarge),
        ],
        if (summary != null && summary.wasReplay && !_replayInFlight) ...[
          const SizedBox(height: 6),
          _Banner(
            'Found events from another parser version, so everything was '
            'rebuilt rather than added to. This is what a parser fix looks '
            'like taking effect — see ParserVersion.',
            color: theme.colorScheme.secondaryContainer,
            textColor: theme.colorScheme.onSecondaryContainer,
          ),
        ],
        if (failures != null && failures.isNotEmpty) ...[
          const SizedBox(height: 6),
          _Banner(
            '${failures.length} parse '
            '${failures.length == 1 ? 'failure' : 'failures'} on record. '
            'StudyGo may have changed a field: each line below names the '
            'endpoint and the exact JSON path that disappointed.',
            color: theme.colorScheme.errorContainer,
            textColor: theme.colorScheme.onErrorContainer,
          ),
        ],
        if (summary != null) ...[
          const SizedBox(height: 6),
          ConstrainedBox(
            // Scrolls inside a fixed slice rather than pushing the response
            // dump off the screen, exactly as the sync report does.
            constraints: const BoxConstraints(maxHeight: 220),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(_describeParseRun(summary),
                      style: theme.textTheme.bodySmall),
                  if (failures != null && failures.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    SelectableText(_describeFailures(failures),
                        style: theme.textTheme.bodySmall),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The run as text: what it cost, what it produced, and whether it rebuilt or
/// added.
String _describeParseRun(ParseRunSummary summary) => [
      'Parse finished in ${_formatDuration(summary.elapsed)} — '
          '${summary.wasReplay ? 'full replay' : 'incremental'}, '
          'parser v${summary.parserVersion}',
      'snapshots parsed ${summary.snapshotsParsed}  ·  '
          'events written ${summary.eventsWritten}  ·  '
          'failures recorded ${summary.failuresRecorded}',
      // The counts live in the other panel because that is where "what is in
      // the store" is answered; saying so beats leaving someone to find out.
      'Press Store stats above for event counts by type.',
    ].join('\n');

/// How many distinct failure shapes get their own line before the rest are
/// summarised.
///
/// Twelve because that is roughly a screenful at `bodySmall` and because the
/// number of *shapes* is small even when the number of rows is not: one
/// renamed field on the questions endpoint produces one shape and as many rows
/// as there are exercises. If twelve distinct shapes are not enough to
/// diagnose what changed upstream, the thirteenth was not going to help.
const int _maxFailureShapes = 12;

/// Failures as text: grouped by shape, sorted by how much of the damage each
/// accounts for, capped.
///
/// **Why grouping rather than one line per row.** A field StudyGo renames
/// breaks the same parser on every snapshot from that endpoint — hundreds of
/// rows identical but for an id. Rendered raw that is a wall of text whose
/// length is a function of how much history you have rather than of how much
/// is wrong, and the second distinct problem is invisible below it. Grouping
/// makes the count the headline ("104 ×") and the shapes the list, so "one
/// thing broke badly" and "twelve things broke" look different.
///
/// The group key normalises the ids out of the endpoint and the indices out of
/// the JSON path. The line then prints one group member's *exact* path and
/// snapshot id, because the normalised shape says what broke and only the
/// exact one can be looked up in the stored body.
String _describeFailures(List<StoredParseFailure> failures) {
  final groups = _groupFailures(failures);
  final shown = groups.take(_maxFailureShapes);

  final header = groups.length == 1
      ? 'Parse failures (${failures.length} rows, 1 shape):'
      : 'Parse failures (${failures.length} rows, '
          '${groups.length} distinct shapes'
          '${groups.length > _maxFailureShapes ? ', showing $_maxFailureShapes' : ''}):';

  final lines = <String>[header];
  for (final group in shown) {
    lines.add('  ${group.count} ×  ${group.endpointShape}');
    lines.add('       at ${group.examplePath} — ${group.reason}');
    lines.add('       (e.g. snapshot ${group.exampleSnapshotId})');
  }
  if (groups.length > _maxFailureShapes) {
    final hidden = groups.length - _maxFailureShapes;
    final rows = groups
        .skip(_maxFailureShapes)
        .fold(0, (sum, group) => sum + group.count);
    lines.add('  … $hidden further shapes, $rows rows, not shown.');
  }
  return lines.join('\n');
}

/// Ids out of a path segment: `/exercises/409016402/results` becomes
/// `/exercises/{id}/results`.
///
/// Anchored on a leading slash so that `v3` in `/api/v3/` — a digit that is
/// part of a name rather than an identity — survives.
final RegExp _pathIdSegment = RegExp(r'(?<=/)\d+(?=$|[/?])');

/// Indices out of a JSON path: `questions[3].given_answers` becomes
/// `questions[].given_answers`, so one broken field across thirty questions is
/// one shape rather than thirty.
final RegExp _jsonPathIndex = RegExp(r'\[\d+\]');

List<_FailureGroup> _groupFailures(List<StoredParseFailure> failures) {
  final groups = <String, _FailureGroup>{};
  for (final failure in failures) {
    final shape = failure.endpoint.replaceAll(_pathIdSegment, '{id}');
    final key = '$shape '
        '${failure.path.replaceAll(_jsonPathIndex, '[]')} '
        '${failure.reason}';
    final existing = groups[key];
    if (existing == null) {
      groups[key] = _FailureGroup(
        endpointShape: shape,
        // The first row's exact path and id, kept so the shape stays
        // investigable. Later members differ only in the parts normalised out
        // of the key, so any of them would do.
        examplePath: failure.path,
        exampleSnapshotId: failure.snapshotId,
        reason: failure.reason,
      );
    } else {
      existing.count++;
    }
  }
  // Worst first, then alphabetically so the list does not reshuffle between
  // two runs that found the same things.
  return groups.values.toList()
    ..sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0
          ? byCount
          : a.endpointShape.compareTo(b.endpointShape);
    });
}

/// One failure shape and how many rows share it.
///
/// [count] is mutable because this is an accumulator built once and read once,
/// in the same function — the same reason `parsers.dart` has a private
/// `_Draft` behind its immutable `ParseResult`. Nothing outside
/// [_groupFailures] ever holds one before it is finished.
class _FailureGroup {
  final String endpointShape;
  final String examplePath;
  final int exampleSnapshotId;
  final String reason;
  int count = 1;

  _FailureGroup({
    required this.endpointShape,
    required this.examplePath,
    required this.exampleSnapshotId,
    required this.reason,
  });
}

/// A one-line coloured notice. Used for the two outcomes that are not counts
/// but instructions: sign in again, or press sync again.
class _Banner extends StatelessWidget {
  const _Banner(this.text, {required this.color, required this.textColor});

  final String text;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(text, style: TextStyle(color: textColor)),
      );
}
