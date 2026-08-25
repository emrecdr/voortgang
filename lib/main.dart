import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;

import 'api/studygo_client.dart';
import 'dev/response_digest.dart';
import 'session/login_page.dart';
import 'session/session_cookies.dart';
import 'session/session_store.dart';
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
    return Scaffold(
      appBar: AppBar(title: const Text('Walking Skeleton')),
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
        ),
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
    this.requestInterval = SyncService.defaultRequestInterval,
  });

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
    return null;
  }

  @override
  void dispose() {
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
    if (session == null || database == null) {
      setState(() => _message = _unavailableReason);
      return;
    }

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

  /// `select count(*) from <table>`, expressed through drift's builder rather
  /// than as SQL text so that a table renamed in `database.dart` breaks this
  /// screen at compile time instead of at the moment someone presses the
  /// button.
  Future<int> _countRowsIn(
    AppDatabase database,
    drift.TableInfo<drift.Table, dynamic> table,
  ) async {
    final rows = drift.countAll();
    final query = database.selectOnly(table)..addColumns([rows]);
    return (await query.getSingle()).read(rows) ?? 0;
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
              onPressed:
                  _syncing || widget.database == null ? null : _showStats,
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

  /// Null for an in-memory database, which has no file to measure.
  final int? bytesOnDisk;

  const _StoreStats({
    required this.snapshots,
    required this.observations,
    required this.topicsBookmarked,
    required this.distinctEndpoints,
    required this.bytesOnDisk,
  });

  String describe() => 'Store: $snapshots snapshots  ·  '
      '$observations observations  ·  '
      '$distinctEndpoints distinct endpoints  ·  '
      '$topicsBookmarked topics bookmarked\n'
      'on disk: ${_describeSize()}';

  String _describeSize() {
    final bytes = bytesOnDisk;
    return bytes == null ? 'in memory' : _formatBytes(bytes);
  }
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
