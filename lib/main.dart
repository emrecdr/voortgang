import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;

import 'api/studygo_client.dart';
import 'dashboard/dashboard_screen.dart';
import 'dashboard/theme.dart';
import 'l10n/app_localizations.dart';
import 'l10n/strings.dart';
import 'api/endpoints.dart';
import 'dev/endpoint_sweep.dart';
import 'dev/metrics_panel.dart';
import 'dev/parse_panel.dart';
import 'dev/store_job.dart';
import 'dev/sync_panel.dart';
import 'dev/response_digest.dart';
import 'nestwatch/nestwatch_session_store.dart';
import 'nestwatch/practice_push.dart';
import 'nestwatch/push_copy.dart';
import 'nestwatch/practice_push_factory.dart';
import 'parser/parser_service.dart';
import 'metrics/metrics.dart';
import 'refresh.dart';
import 'session/login_page.dart';
import 'session/session_cookies.dart';
import 'session/session_liveness.dart';
import 'session/session_store.dart';
import 'session/token_info.dart';
import 'store/database.dart';
import 'store/database_file.dart';
import 'store/database_key.dart';
import 'store/store_backup.dart';
import 'dashboard/backup_flow.dart';
import 'dashboard/file_ready_sheet.dart';
import 'export/export_service.dart';
import 'store/open_store.dart';
import 'sync/sync_service.dart';

void main() {
  runApp(const SkeletonApp());
}

class SkeletonApp extends StatefulWidget {
  const SkeletonApp({super.key});

  @override
  State<SkeletonApp> createState() => _SkeletonAppState();
}

class _SkeletonAppState extends State<SkeletonApp> {
  /// The language somebody chose, or null to follow the device.
  ///
  /// **Held above `HomePage` because it decides the `MaterialApp`'s locale,
  /// and read from the store below it.** That inversion is why it is loaded
  /// through a callback rather than here: the database is opened by
  /// `HomePage`, which is the only place that knows when it is ready, and
  /// duplicating that opening to read one string would be a second connection
  /// to the same sqlite file.
  Locale? _locale;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Voortgang',
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        // Null lets `supportedLocales` resolve the device's choice, which on
        // a Dutch machine is Dutch. A value overrides it.
        locale: _locale,
        // English is the template and the fallback; Dutch is added beside it.
        // No `locale:` override, so the device decides — which on the machine
        // this is for means Dutch, and on a test means English unless the test
        // says otherwise. A message missing from `app_nl.arb` falls back to
        // the English one rather than to a blank, so a partial translation
        // degrades to a mixed screen instead of an empty one.
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HomePage(
          onLanguageLoaded: (locale) {
            if (mounted) setState(() => _locale = locale);
          },
        ),
      );
}


class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    this.onLanguageLoaded,
    this.sessionStore,
    this.httpClient,
    this.openStore,
    this.clock,
  });

  /// Reports the stored language up to [SkeletonApp], which owns the locale.
  ///
  /// A callback rather than a shared holder, because it fires exactly twice
  /// in the life of the app — once when the store opens and once if somebody
  /// changes it — and a notifier for that would be machinery around two
  /// events.
  final void Function(Locale?)? onLanguageLoaded;

  /// The four things this widget would otherwise build for itself.
  ///
  /// **These exist so the composition root can be reached by a test at all.**
  /// Every one of its decisions — whether the sync affordance is live, whether
  /// the session-dead banner shows on a cold launch — was unreachable, because
  /// `_HomePageState` constructed its own store, client and clock. A mutation
  /// sweep of this file's four decision points survived all four: nothing
  /// failed when the operators were flipped, which is not the same as the
  /// operators being right.
  ///
  /// Null means production: each falls back to what this file built before,
  /// so the shipped path is unchanged and a test that injects nothing behaves
  /// exactly as the app does.
  ///
  /// [httpClient] is *owned* once passed — [dispose] closes it, as it closes
  /// the one it makes. A caller that wants to reuse a client across pumps
  /// should hand over a fresh one each time.
  final SessionStore? sessionStore;
  final http.Client? httpClient;

  /// Opens the snapshot store, returning it with the file it lives in.
  ///
  /// A single seam rather than two, because [_openDatabase] needs the file as
  /// well as the database and splitting them would let a test supply a
  /// database that does not match the file beside it.
  final Future<(AppDatabase, File)> Function()? openStore;

  /// Reads the wall clock. The composition root is the only place allowed to,
  /// which is what makes one injection point enough.
  final DateTime Function()? clock;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final SessionStore _store = widget.sessionStore ?? SecureSessionStore();
  late final http.Client _httpClient = widget.httpClient ?? http.Client();

  /// The one reading of the wall clock in this file.
  DateTime _now() => (widget.clock ?? DateTime.now)();
  /// Seeded from the catalogue rather than from a literal, for the reason
  /// [EndpointSweep] gives: a path this app can call belongs in `Endpoints`.
  final TextEditingController _pathController =
      TextEditingController(text: Endpoints.userData);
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

  /// Why the saved sign-in could not be read, or null.
  ///
  /// Held beside [_databaseError] and for the same reason: `_loadSession`'s
  /// catch said in its own comment that a keystore fault "must not look
  /// identical to 'no session saved yet'", and then wrote only to `_dump`,
  /// which the debug shell alone renders. It looked identical.
  String? _sessionError;

  /// Why the store could not be opened, or null.
  ///
  /// Held beside [_database] rather than only in [_dump], because `_dump` is
  /// rendered by the debug shell and nothing else. Until this existed, a store
  /// that failed to open was indistinguishable on the dashboard from one still
  /// opening, and the dashboard said it was loading — permanently.
  String? _databaseError;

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

  /// Set by Stop, read by the traversal before each request.
  ///
  /// A plain flag rather than a token or a `CancelableOperation`, because
  /// nothing here can abort a request already in flight: `SyncService` stops
  /// at its own next boundary and says so. Held on the state rather than
  /// passed down, so the press and the read are the same field and there is
  /// no second copy to fall out of step. Cleared at the start of every run,
  /// which is what stops one Stop from cancelling the next sync too.
  bool _stopRequested = false;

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
      _stopRequested = false;
      _refreshStartedAt = _now();
    });
    try {
      final report = await StoreRefresh(
        session: session,
        database: database,
        httpClient: _httpClient,
        shouldCancel: () => _stopRequested,
      ).run();
      if (mounted) setState(() => _lastReport = report);
      // A snackbar rather than a banner, because this confirms an action
      // instead of describing a state: the parent pressed Stop and the one
      // thing they cannot see is whether stopping threw away the part that
      // had already downloaded. `syncIncomplete` stays up alongside it and
      // stays true — the store does have a gap — but it is a note about the
      // numbers, not a verdict on a choice they made on purpose.
      if (report.cancelled && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.syncStopped)),
        );
      }
      // The grant lands here, on the same press that fetched the practice —
      // A1 of the earned-time plan. It never throws for a network or pin
      // failure (see [PracticePush]); a null push means this install was
      // never paired with a Nestwatch, which is the ordinary case.
      await _pushEarnedTime(database);
    } catch (e) {
      // The type, never the message. A sqlite exception can quote the
      // statement parameter holding a raw StudyGo body, which is the same
      // reason neither panel prints one.
      if (mounted) {
        setState(() {
          // Through the bundle, and it was not: this reaches the dashboard
          // banner, which a Dutch household reads in Dutch, and it was the
          // one sentence there written in English. `deviceStrings()` rather
          // than a `BuildContext` for the reason line 365 uses it — this runs
          // from a `catch`, where there may be no `Localizations` ancestor to
          // read.
          _refreshError =
              deviceStrings().syncDidNotFinish('${e.runtimeType}');
        });
      }
    } finally {
      _refreshTicker?.cancel();
      _refreshTicker = null;
      _refreshStartedAt = null;
      _stopRequested = false;
      // Last, and the rebuild it triggers is what clears the strip above.
      _busy.value = null;
    }
  }

  /// Writes a passphrase-locked copy of the store and offers to share it.
  ///
  /// The store keeps running throughout: `StoreBackup.write` snapshots through
  /// an ordinary reader, so nothing here closes the database or waits for a
  /// sync. See `store_backup.dart` for why that is safe.
  Future<void> _backUp() async {
    final file = _databaseFile;
    if (file == null) return;
    final passphrase = await BackupFlow.askForNewPassphrase(context);
    if (passphrase == null || !mounted) return;

    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final export = ExportService();
    try {
      final directory = await export.directory();
      final destination = File('${directory.path}'
          '${Platform.pathSeparator}${backupFilename(_now())}');
      // The same key the store is already open under. `loadOrCreate` returns
      // the existing entry; it only creates one when there is none, which
      // cannot be the case here because the store opened.
      final deviceKey = await DatabaseKeyStore().loadOrCreate();
      // Off the UI thread. A `vacuum into` of a few megabytes is milliseconds,
      // but it is synchronous sqlite and the size is the parent's history
      // rather than a number this app chose.
      await Future(() => StoreBackup.write(
            store: file,
            deviceKey: deviceKey,
            passphrase: passphrase,
            destination: destination,
          ));
      if (!mounted) return;
      // The same sheet the export uses, and for a reason that bites harder
      // here: a backup nobody gets off the device is a file the parent
      // believes protects their history, sitting in the one place a dead
      // phone takes with it. This was a snackbar action for one commit.
      await showFileReady(
        context,
        file: destination,
        service: export,
        subject: l.backUp,
      );
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(l.backUpDone)));
      }
    } catch (e) {
      // The type, never the message: the statement that failed has the
      // passphrase in it.
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(l.backUpFailed('${e.runtimeType}'))),
        );
      }
    }
  }

  /// Replaces the store with a backup the parent picks.
  ///
  /// Offered only from the first-run screen, so this always runs against an
  /// empty store. Restoring over a history that already exists is a different
  /// and far more dangerous action, and nothing in this app needs it.
  ///
  /// The database is closed first, because this replaces the file underneath
  /// it, and reopened afterwards whatever happened — a failed restore leaves
  /// the old file exactly where it was, so reopening is the right move on
  /// both paths.
  Future<void> _restore() async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    const group = XTypeGroup(
      label: 'Voortgang backup',
      extensions: [StoreBackup.extension],
    );
    final picked = await openFile(acceptedTypeGroups: const [group]);
    if (picked == null || !mounted) return;

    final passphrase = await BackupFlow.askForPassphrase(
      context,
      title: l.restore,
      body: l.restoreExplain,
      action: l.restore,
    );
    if (passphrase == null || !mounted) return;

    final store = _databaseFile ?? await appDatabaseFile();
    final deviceKey = await DatabaseKeyStore().loadOrCreate();
    // Closed before the file is touched. drift's isolate holds it open, and a
    // rename underneath a live connection is how a store becomes unreadable.
    await _database?.close();
    if (mounted) setState(() => _database = null);

    String? failure;
    try {
      await Future(() => StoreBackup.restoreInto(
            backup: File(picked.path),
            store: store,
            passphrase: passphrase,
            deviceKey: deviceKey,
          ));
    } on BackupPassphraseRejected {
      failure = l.restoreWrongPassphrase;
    } catch (e) {
      // The type only, for the reason every other handler here gives.
      failure = l.restoreFailed('${e.runtimeType}');
    }

    // Either way. On success this opens the restored history; on failure it
    // reopens the store that was never replaced.
    await _openDatabase();
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(content: Text(failure ?? l.restoreDone)),
    );
  }

  /// Asks the running sync to stop at its next request boundary.
  ///
  /// Sets a flag rather than tearing anything down. The traversal reads it
  /// before each request and unwinds, which is what leaves the topic it was
  /// part-way through unbookmarked so the next run finishes it. Nothing here
  /// touches `_busy` or the ticker: the run ends on its own and its `finally`
  /// clears both, so a Stop that arrives just as the last request completes
  /// is a no-op rather than a race.
  void _stopSync() {
    if (_busy.value == null) return;
    setState(() => _stopRequested = true);
  }

  /// Pushes earned bonus time to the paired Nestwatch, if there is one and
  /// today's practice has cleared the bar.
  ///
  /// Best-effort and quiet: a household that never paired sees nothing, and a
  /// server that cannot be reached is retried on the next sync rather than
  /// surfaced as an error over the numbers the parent came to read. The one
  /// thing worth saying is the good news — that minutes were just granted —
  /// because it happened without the parent doing anything and they would
  /// otherwise learn it only by looking at the PC.
  Future<void> _pushEarnedTime(AppDatabase database) async {
    final push = await PracticePushFactory(
      preferences: PreferencesStore(database),
      sessions: NestwatchSessionStore(),
      engine: const MetricsEngine.device(),
    ).build();
    if (push == null) return;

    // Only today's practice decides this, so only a few days are loaded.
    // `allEvents()` decodes the *entire* history — its own doc measures 7.2ms
    // at 981 rows rising to 95.3ms at 15,696, linear, and nearly all of it
    // `jsonDecode`. `eventsInRange` is an indexed range scan over a window
    // that stays a roughly constant size as history grows.
    //
    // **This does not make the refresh cheap, and should not be read as
    // having.** `DashboardScreen._load()` still decodes the whole history on
    // the same tap, deliberately — the charts need it, and the real fix there
    // (trimming the hot payload) is deferred with its reasoning recorded at
    // `dashboard_screen.dart`. What went away here is the *second* copy of
    // that cost, which was buying nothing.
    //
    // The window itself belongs to `PracticePush`, next to the rule that
    // defines which attempts count.
    final now = _now();
    final window = PracticePush.windowContaining(now);
    final events =
        await ParsedEventStore(database).eventsInRange(window.from, window.to);
    final report = await push.pushIfEarned(events, now);
    if (!mounted) return;
    // Which sentence, if any, is `push_copy.dart`'s — exhaustively, so a ninth
    // `PushResult` is a compile error rather than a silence. All this does is
    // show it.
    //
    // Read together and only now that `mounted` is freshly confirmed, so
    // neither `context` use crosses an await.
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (l == null || messenger == null) return;

    final sentence = earnedTimeSentence(l, report);
    if (sentence == null) return;
    messenger.showSnackBar(SnackBar(content: Text(sentence)));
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
          .isExpiredAt(_now());

  /// Whether the Phase 1-4 debug shell is showing instead of the dashboard.
  ///
  /// Defaults to false: the app opens on what it is for. The shell stays
  /// reachable because it is the only surface that shows raw responses,
  /// parse failures and endpoint discovery.
  bool _showDebugShell = false;

  /// StudyGo endpoints observed being requested by StudyGo's own site inside
  /// the login web view. This is how the real API surface is discovered —
  /// by watching the official client, rather than by probing paths against
  /// their server.
  ///
  /// Parameter **names** survive and values never do — see
  /// `observableEndpoint`. This said "query strings are stripped upstream",
  /// which described the behaviour the `recent_items?offset` discovery had to
  /// change: `endpoints.dart` records that the parameter was unlearnable
  /// until the observer stopped discarding the whole query.
  ///
  /// In memory only, and deliberately not stored: an observation is a lead to
  /// probe in the same session, not a record to keep. A discovery worth
  /// keeping graduates into `Endpoints` with its provenance written down.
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
        setState(() {
          _dump = 'Failed to load saved session: ${e.runtimeType}';
          // Through the bundle, and to the dashboard, for the reason
          // `_databaseError` is: a Dutch household reads this one too, and a
          // fault nobody is told about is a fault they keep re-trying.
          _sessionError =
              deviceStrings().sessionCouldNotBeRead('${e.runtimeType}');
        });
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
  /// The production [HomePage.openStore]: the real file, really encrypted.
  static Future<(AppDatabase, File)> _openStoreOnDisk() async {
    final file = await appDatabaseFile();
    return (await openEncryptedStore(file), file);
  }

  Future<void> _openDatabase() async {
    try {
      // Key, convert, connect, force — in `openEncryptedStore`, which is also
      // what `encryption_test.dart` drives. These four lines used to be here,
      // and the test that exists to pin their order re-typed them instead of
      // calling them, so reordering this would not have failed anything.
      final (database, file) = await (widget.openStore ?? _openStoreOnDisk)();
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

      // Read after the store is open and reported upward, so the app can
      // rebuild in the chosen language. An unsupported or absent tag resolves
      // to null, which means "follow the device".
      final tag = await PreferencesStore(database).languageTag();
      if (mounted) {
        widget.onLanguageLoaded?.call(tag == null ? null : Locale(tag));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          // The shell keeps the full text; the dashboard gets the type only,
          // for the reason the refresh error gives — a sqlite exception can
          // quote a statement parameter holding a raw response body.
          _dump = 'Failed to open the snapshot store: ${e.runtimeType}';
          // Built from the app's own bundle rather than the widget tree's:
          // this runs from `initState`, before any `BuildContext` here has a
          // `Localizations` ancestor to read.
          _databaseError =
              deviceStrings().databaseOpenFailed('${e.runtimeType}');
        });
      }
    }
  }

  /// Deletes the store that could not be opened, and opens a fresh one.
  ///
  /// Only reachable from [DashboardScreen]'s cannot-open screen, and only
  /// after a confirmation there. The guard below is the same one every other
  /// destructive path in this file has: an affordance is not an invariant,
  /// and this one deletes a file.
  ///
  /// The sidecars go too; see [deleteAppDatabase] for why that is not
  /// tidiness.
  ///
  /// The key is deliberately *not* deleted. If the store was unreadable
  /// because the key was lost, there is nothing to delete; if it was
  /// unreadable for some other reason, keeping the key means the new store is
  /// encrypted under the same one and nothing else has to change.
  Future<void> _discardStore() async {
    if (_databaseError == null) return;

    final file = _databaseFile ?? await appDatabaseFile();
    // Closed first, though it should never be open here — this path only
    // exists because opening failed. Cheap, and the alternative is deleting a
    // file drift's isolate still holds.
    await _database?.close();

    try {
      deleteAppDatabase(file);
    } catch (e) {
      if (mounted) {
        // The same field is set from the bundle when the *open* fails, three
        // dozen lines up, and was set from a literal here. One field, two
        // languages, depending on which way it broke.
        setState(() => _databaseError =
            deviceStrings().localCopyNotDeleted('${e.runtimeType}'));
      }
      return;
    }

    if (!mounted) return;
    setState(() {
      _database = null;
      _databaseFile = null;
      _databaseError = null;
      _lastReport = null;
    });
    await _openDatabase();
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
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LoginPage(
        onSessionCaptured: (cookies) async {
          String? saveError;
          try {
            await _store.save(cookies);
          } catch (e) {
            saveError = e.runtimeType.toString();
          }
          if (!mounted) return;
          setState(() {
            _session = cookies;
            // Through the bundle and onto the dashboard, for the reason
            // `_loadSession` does it: `_dump` is rendered by the debug shell
            // and by nothing else, so until 2026-09-09 a keychain that
            // refused the write was invisible to the parent who had just
            // signed in. Everything worked — and then every later launch
            // asked them to sign in again, with nothing anywhere saying why.
            //
            // Cleared on success, so a keychain that starts working again
            // stops being complained about.
            _sessionError = saveError == null
                ? null
                : deviceStrings().sessionCouldNotBeSaved(saveError);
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
    var baseUrl = StudyGoClient.defaultBaseUrl;
    var target = path;
    if (path.startsWith('http')) {
      // `tryParse` rather than `parse`: this is a free-text field, and a
      // malformed URL should be a message rather than an uncaught exception.
      final uri = Uri.tryParse(path);
      if (uri == null || uri.scheme != 'https' || !isStudyGoHost(uri.host)) {
        setState(() => _dump = '$path -> refused.\n\n'
            'The probe attaches this session\u2019s StudyGo token to every '
            'request, so it will only address https:// on studygo.com and its '
            'subdomains. Paste a bare path to use '
            '${StudyGoClient.defaultBaseUrl}.');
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
      setState(() => _dump = '$path -> failed: ${e.runtimeType}');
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
    final session = _session;
    if (session == null) {
      setState(() => _dump = 'Sign in first.');
      return;
    }
    setState(() {
      _sweeping = true;
      _dump = 'Sweeping ${EndpointSweep.unmapped.length} endpoints…';
    });

    try {
      await EndpointSweep.run(
        StudyGoClient(httpClient: _httpClient, session: session),
        // Rendered as it goes: a sweep takes a couple of seconds and one that
        // appears only at the end looks hung for all of them.
        onProgress: (rows) {
          if (mounted) setState(() => _dump = EndpointSweep.report(rows));
        },
      );
    } finally {
      if (mounted) setState(() => _sweeping = false);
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
        setState(() => _dump = 'Failed to clear session: ${e.runtimeType}');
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
        '${TokenInfo.parse(captured).describeShapeAt(_now())}';
  }

  @override
  Widget build(BuildContext context) {
    // The dashboard is what the app is for; the debug shell is how the next
    // problem gets diagnosed. Keeping both, with the shell one tap away
    // rather than deleted, is deliberate — a dashboard cannot show what it
    // cannot parse, and every unknown so far was found in the shell.
    //
    // **The shell reports exception types, not messages, for the same reason
    // the dashboard does.** It used to keep the full text on the grounds that
    // only a developer reads it. That was wrong twice over: there is no
    // release gate on this screen, and it is the remedy two error screens
    // *recommend* — so a parent reaches it by following the app's own advice.
    // `_store.load()` decodes stored JSON and `_store.save()` serialises a
    // cookie, so a message here can quote the session token itself. Every
    // unknown found in the shell so far was identified by an exception's type
    // and the operation that threw it, which is what is still printed.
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
            databaseError: _databaseError,
            onDiscardStore: _databaseError == null ? null : _discardStore,
            onLanguageChanged: widget.onLanguageLoaded,
            // Any store job, not only a sync: a parse started in the shell
            // holds the same lock, and a button that looked pressable during
            // one would do nothing when pressed.
            syncing: job != null,
            syncIncomplete: _lastReport?.incomplete ?? false,
            // Either way of knowing. The 401 is the observed fact and the
            // token's expiry is the one available before any request has been
            // made; both mean the same thing to a parent, and the banner says
            // the same thing to both.
            sessionExpired: sessionIsUnusable(
              sawExpiredResponse: _lastReport?.sessionExpired,
              storedTokenExpired: _sessionTokenExpired,
            ),
            syncError: _refreshError,
            // `_now()`, not `DateTime.now()`. `_refreshStartedAt` is set
            // from the injected clock, so reading the real one here
            // subtracted two different clocks: with a fixed test clock the
            // elapsed counter was the distance between the fake instant and
            // today, which is years rather than seconds. The seam is one
            // reading of the wall clock in this file, and this was the line
            // that went around it.
            syncElapsed: startedAt == null
                ? null
                : _now().difference(startedAt),
            // Null when nothing is running, which is what hides the control.
            // Non-null but already-pressed keeps it visible and says
            // "stopping" instead, because a button that vanished on the press
            // would read as the press having missed.
            onStopSync: startedAt == null ? null : _stopSync,
            syncStopping: _stopRequested,
            // Null with no session or no database, which hides the control.
            // Non-null throughout a run, so that `syncing` disables it rather
            // than it vanishing mid-sync — a control that disappeared would
            // read as the app having lost the session.
            onSync: _session != null && _database != null ? _refresh : null,
            // The front door. Same method the shell's own button calls —
            // one login path, two ways in, rather than a second copy.
            // The same clock the rest of this state reads, so the seam
            // reaches the screen that actually decides what "today" is
            // rather than stopping at the root that merely holds it.
            clock: _now,
            sessionError: _sessionError,
            onLogin: _login,
            // Only where there is a store to copy, and only where there is
            // not one to overwrite: back up from the dashboard's settings,
            // restore from the first-run screen.
            onBackUp: _databaseFile != null ? _backUp : null,
            onRestore: _restore,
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
              onPressed: _login, child: const Text('Sign in')),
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
