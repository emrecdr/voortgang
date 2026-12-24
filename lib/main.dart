import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:file_selector/file_selector.dart';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;

import 'api/studygo_client.dart';
import 'dashboard/dashboard_screen.dart';
import 'dashboard/header.dart';
import 'dashboard/theme.dart';
import 'l10n/app_localizations.dart';
import 'l10n/strings.dart';
import 'store/store_job.dart';
import 'store_lock.dart';
import 'dev/sync_panel.dart';
import 'nestwatch/nestwatch_session_store.dart';
import 'nestwatch/practice_push.dart';
import 'nestwatch/nestwatch_dialog.dart';
import 'nestwatch/push_copy.dart';
import 'nestwatch/practice_push_factory.dart';
import 'nestwatch/push_queue.dart';
import 'parser/parser_service.dart';
import 'metrics/metrics.dart';
import 'metrics/time_buckets.dart';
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
import 'dev/debug_shell.dart';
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
    this.pickBackup,
    this.clearBrowserCookies,
    this.sendEarnedTime,
    this.forgetDatabaseKey,
  });

  /// Reports the stored language up to [SkeletonApp], which owns the locale.
  ///
  /// A callback rather than a shared holder, because it fires exactly twice
  /// in the life of the app — once when the store opens and once if somebody
  /// changes it — and a notifier for that would be machinery around two
  /// events.
  final void Function(Locale?)? onLanguageLoaded;

  /// What this widget would otherwise build for itself.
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
  /// [httpClient] is *owned* once passed — [_HomePageState.dispose] closes it, as it closes
  /// the one it makes. A caller that wants to reuse a client across pumps
  /// should hand over a fresh one each time.
  final SessionStore? sessionStore;
  final http.Client? httpClient;

  /// Opens the snapshot store, returning it with the file it lives in.
  ///
  /// A single seam rather than two, because [_HomePageState._openDatabase]
  /// needs the file as
  /// well as the database and splitting them would let a test supply a
  /// database that does not match the file beside it.
  final Future<(AppDatabase, File)> Function()? openStore;

  /// Reads the wall clock. The composition root is the only place allowed to,
  /// which is what makes one injection point enough.
  final DateTime Function()? clock;

  /// Chooses the file to restore from, or returns null when nobody picks one.
  ///
  /// The sixth seam, added for the reason the first five were: `_restore` is
  /// the most stateful operation in this file — it closes the database,
  /// replaces the store on disk and resets the state describing it — and
  /// none of that was reachable by a test, because the picker was called
  /// directly and no test can drive a native file dialog. The bug that
  /// prompted this was a reset the path forgot to do, which is precisely the
  /// failure an unreachable path produces.
  ///
  /// Null means production: the real picker, filtered to this app's own
  /// extension.
  final Future<XFile?> Function()? pickBackup;

  /// Empties the login page's browser before a sign-in that replaces one the
  /// app holds. See `_login`.
  ///
  /// A seam for the reason [pickBackup] is one: the real thing is a platform
  /// channel no widget test can reach, and whether it runs — and runs
  /// *before* the page opens — is the whole of the behaviour.
  ///
  /// Null means production: every cookie in the WebView's store.
  final Future<void> Function()? clearBrowserCookies;

  /// Sends earned PC time to the linked Nestwatch and says what happened, or
  /// null when nothing is linked. See `_State._sendEarnedTime`.
  ///
  /// A seam because *when* this is called — at launch, after a sync, again on
  /// coming back after the PC was unreachable, and not on every other switch
  /// — is the behaviour, and the real one needs a paired PC on the LAN.
  ///
  /// Null means production.
  final Future<PushReport?> Function(AppDatabase database, DateTime now)?
      sendEarnedTime;

  /// Forgets the database key, so the next open makes a new one. Called only
  /// when starting again after the key store could not hand the key over.
  ///
  /// A seam for the reason [clearBrowserCookies] is one: the real thing is
  /// the platform keystore, and whether it runs on that path and on no other
  /// is the whole of the behaviour.
  ///
  /// Null means production: [DatabaseKeyStore.forget].
  final Future<void> Function()? forgetDatabaseKey;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final SessionStore _store = widget.sessionStore ?? SecureSessionStore();
  late final http.Client _httpClient = widget.httpClient ?? http.Client();

  /// The one reading of the wall clock in this file.
  DateTime _now() => (widget.clock ?? DateTime.now)();
  SessionCookies? _session;

  /// Whether the saved session has been looked for, whatever was found.
  ///
  /// **Null `_session` means two things, and the dashboard must tell them
  /// apart.** For a moment on every launch it means "the keychain has not
  /// answered yet"; after that it means nobody is signed in. Saying "Not
  /// signed in" on the first reading would flash it at every household that
  /// is — so the strip waits for this.
  bool _sessionRead = false;
  /// How reading the saved session went, for the shell to show if it is
  /// opened.
  ///
  /// The shell owns its own dump; this is the one line written before the
  /// shell exists, since `_loadSession` runs from `initState`.
  String? _sessionNote;

  /// How opening the store went, on the same terms.
  ///
  /// **Its own field because there were two writers and one field.**
  /// `_loadSession` and `_openDatabase` are both fired from `initState` and
  /// run concurrently; both wrote this line, so whichever failed second
  /// erased the other's note and the shell showed one fault where there had
  /// been two.
  ///
  /// Split also gives each note an owner that can clear it. This one is
  /// cleared when the store opens, which is what stops the shell from
  /// reporting a failure that a discard-and-reopen has already repaired —
  /// `DebugShell` reads the note once, into a `late` field, so it shows
  /// whatever was there when it was opened.
  String? _storeNote;

  /// Both startup notes, for the shell — whichever of them there are.
  ///
  /// Joined rather than chosen. They are independent failures and one launch
  /// can meet both, which is the case the single field could not represent:
  /// it showed whichever failed second.
  String? get _startupNote {
    final notes = [_sessionNote, _storeNote].whereType<String>();
    return notes.isEmpty ? null : notes.join('\n');
  }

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
  /// Held beside [_databaseError] and for the same reason: a keystore fault
  /// must not look identical to "no session saved yet", and the startup notes
  /// are shown by the debug shell alone, which is not where a parent looks.
  String? _sessionError;

  /// Why the store could not be opened, or null.
  ///
  /// Held beside [_database] rather than only as a startup note, because the
  /// notes are rendered by the debug shell and nothing else. Without it, a
  /// store that failed to open was indistinguishable on the dashboard from one
  /// still opening, and the dashboard said it was loading — permanently.
  String? _databaseError;

  /// Whether the store failed to open because the key store would not hand
  /// over the key, rather than because the store could not be read under it.
  ///
  /// The two failures share a screen and not a remedy. This one may pass on
  /// its own, so the screen offers Try again; and starting again from it has
  /// to forget the key as well as the file, or the next open asks the same
  /// key store for the same key. See `KeystoreUnavailable`.
  bool _keyUnreadable = false;

  /// How the last sync ended before this launch. See [LastSync].
  LastSync? _lastSyncOnDisk;

  /// The store is a newer version's. Nothing is wrong with it, so the screen
  /// must not offer to delete it. See [StoreFromNewerVersion].
  bool _storeIsNewer = false;

  /// Set while [_openDatabase] runs, so a second Try again pressed before the
  /// first has answered does not open a second connection to the same file.
  bool _opening = false;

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

  /// How many times a sync has written the store this session; the
  /// dashboard reloads when it moves. See [_recordReport].
  int _storeGeneration = 0;

  /// The session the last sync presented and StudyGo refused with a 401, or
  /// null when the last sync was not refused — or none has run.
  ///
  /// **The session, not a yes/no about "the session".** A sync presents the
  /// session it started with, and a 401 is a verdict on that one. Held as a
  /// bool, a refusal that arrived after the parent had already signed in
  /// again — renewing from the "runs out" strip while a sync was still out —
  /// was read as a verdict on the new sign-in: the expired strip went straight
  /// back over it, and the login page would have refused it as dead. Held as
  /// the session itself, the refusal names what it was about, a new sign-in is
  /// simply a different session, and capture has nothing to reset.
  ///
  /// **Session state, which is why it is not read back out of [_lastReport]
  /// even though it arrives inside one.** The two facts a report carries have
  /// different lifetimes: whether the store has a gap describes *this* store
  /// and dies with it, where a 401 describes the login and outlives any
  /// number of stores. Restoring a backup replaces the store and everything
  /// the last sync learned about it; it does not sign anybody back in.
  ///
  /// Held together they cannot both be right — clearing the report on a
  /// restore took the 401 with it and quietly retracted the banner
  /// explaining why the dashboard was empty, and keeping the report kept a
  /// completeness claim about a database that no longer exists.
  ///
  /// A sync that got an answer clears it. One that got none — no connection —
  /// says nothing about the sign-in, and leaves it.
  SessionCookies? _refusedSession;

  /// Whether StudyGo refused the session this app holds now. False on a cold
  /// launch, before any sync — the input [sessionIsUnusable] documents as the
  /// interesting one, where the token's own expiry is the only evidence.
  bool get _sessionRefused {
    final refused = _refusedSession;
    return refused != null && identical(refused, _session);
  }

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

  /// Set by Stop, read by the traversal before each request.
  ///
  /// A plain flag rather than a token or a `CancelableOperation`, because
  /// nothing here can abort a request already in flight: `SyncService` stops
  /// at its own next boundary and says so. Held on the state rather than
  /// passed down, so the press and the read are the same field and there is
  /// no second copy to fall out of step. Cleared at the start of every run,
  /// which is what stops one Stop from cancelling the next sync too.
  bool _stopRequested = false;

  /// Record what a finished sync said about the [session] it presented,
  /// wherever it was started from.
  ///
  /// One method rather than the two assignments repeated at each call site,
  /// because [_lastReport] and [_refusedSession] have to be written together
  /// and the reason they are two fields at all is that a path forgot which
  /// half it owned. A caller that sets only one is the bug this prevents.
  void _recordReport(SyncReport report, SessionCookies session) {
    if (!mounted) return;
    setState(() {
      _lastReport = report;
      if (report.sessionExpired) {
        _refusedSession = session;
      } else if (report.fetched > 0) {
        _refusedSession = null;
      }
      // A report means the store has been written — fetched, and in
      // `_refresh` parsed too — so the numbers on screen are behind it *now*,
      // not when the lock clears. `_refresh` goes on to push to Nestwatch
      // under the same lock, and away from home that push waits out a
      // five-second connect timeout, all the while calling numbers it had
      // just fetched hours old.
      _storeGeneration++;
    });
  }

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
    // both panels re-check: an affordance is not an invariant. The null
    // checks promote the two locals; `hold` re-checks the lock.
    if (session == null || database == null) return;

    await _busy.hold(StoreJob.sync, () => _refreshLocked(session, database));
  }

  Future<void> _refreshLocked(
      SessionCookies session, AppDatabase database) async {
    setState(() {
      // Asked for again, whatever comes of it: without this a sync that fails
      // would be tried on every switch back to the app.
      if (_lastSyncOnDisk == LastSync.started) {
        _lastSyncOnDisk = LastSync.incomplete;
      }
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
      _recordReport(report, session);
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
          // than a `BuildContext`, as `_openDatabase`'s catch uses it — this
          // runs from a `catch`, where there may be no `Localizations`
          // ancestor to read.
          _refreshError =
              deviceStrings().syncDidNotFinish('${e.runtimeType}');
        });
      }
    } finally {
      // Before the release, whose rebuild is what clears the strip above.
      _refreshStartedAt = null;
      _stopRequested = false;
    }
  }

  /// See [DashboardScreen.lastBackup].
  CalendarDay? _lastBackup;

  Future<void> _readLastBackup() async {
    try {
      final day = await ExportService().newestKept(StoreBackup.extension);
      if (mounted) setState(() => _lastBackup = day);
    } catch (_) {
      // A folder that cannot be read says nothing about a backup, and the menu
      // goes on offering one.
    }
  }

  /// Writes a passphrase-locked copy of the store and offers to share it.
  ///
  /// The store keeps running throughout: `StoreBackup.write` snapshots through
  /// an ordinary reader, so nothing here closes the database or waits for a
  /// sync. See `store_backup.dart` for why that is safe.
  Future<void> _backUp() async {
    final file = _databaseFile;
    // The lock is checked here and taken later, for the reason `_restore`
    // gives: holding it while somebody chooses a passphrase would block
    // syncing for as long as they thought about one, and they may back out.
    if (file == null || _busy.value != null) return;
    final passphrase = await BackupFlow.askForNewPassphrase(context);
    if (passphrase == null || !mounted) return;

    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final export = ExportService();
    try {
      final destination = await export.fileFor(backupFilename(_now()));
      // The same key the store is already open under. `loadOrCreate` returns
      // the existing entry; it only creates one when there is none, which
      // cannot be the case here because the store opened.
      final deviceKey = await DatabaseKeyStore().loadOrCreate();
      // **A reader, but a participant.** This one only copies the store, so
      // it was left out of the lock at first — but `_restore` renames that
      // file and `_discardStore` deletes it, and neither waits for a reader
      // that never announced itself. `store_job.dart` records what the same
      // omission cost `_restore`.
      //
      // On another isolate, which is what makes the lock matter: the copy
      // runs while the UI goes on, so nothing else may touch the file until
      // it is done. See `StoreBackup.writeInBackground` for what it costs
      // where it would otherwise run. Released before the sheet: the file is
      // written and independent of the store by then, and the sheet stays up
      // for as long as the parent looks at it, which is no reason to hold
      // the store.
      final wrote = await _busy.hold(
        StoreJob.backup,
        () => StoreBackup.writeInBackground(
          store: file,
          deviceKey: deviceKey,
          passphrase: passphrase,
          destination: destination,
        ),
      );
      if (!wrote) return;
      await _readLastBackup();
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

  /// The real file dialog, filtered to this app's backups.
  ///
  /// The filter is here rather than at the seam so a test never has to
  /// restate it: what a test replaces is *which file comes back*, not what a
  /// native dialog is willing to offer.
  Future<XFile?> _pickBackupFromDisk() {
    const group = XTypeGroup(
      label: 'Voortgang backup',
      extensions: [StoreBackup.extension],
    );
    return openFile(acceptedTypeGroups: const [group]);
  }

  /// Replaces the store with a backup the parent picks.
  ///
  /// Over whatever is there: an empty store from the first-run screen, a
  /// history from the settings menu. The passphrase dialog says that it goes,
  /// and [StoreBackup.restoreInto] keeps it until the backup has been verified.
  ///
  /// The database is closed first, because this replaces the file underneath
  /// it, and reopened afterwards whatever happened — a failed restore leaves
  /// the old file exactly where it was, so reopening is the right move on
  /// both paths.
  Future<void> _restore() async {
    // Re-checked rather than trusted to the hidden button, for the reason
    // `_refresh` re-checks: an affordance is not an invariant. This one
    // matters more than most — the work below renames the store file, and a
    // sync holding it would be writing to the file being replaced.
    if (_busy.value != null) return;
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final picked = await (widget.pickBackup ?? _pickBackupFromDisk)();
    if (picked == null || !mounted) return;

    final passphrase = await BackupFlow.askForPassphrase(
      context,
      opens: (passphrase) =>
          StoreBackup.opensInBackground(File(picked.path), passphrase),
    );
    if (passphrase == null || !mounted) return;

    final File store;
    final String deviceKey;
    try {
      store = _databaseFile ?? await appDatabaseFile();
      deviceKey = await DatabaseKeyStore().loadOrCreate();
    } catch (e) {
      // Said, by type, before anything is touched: these two ran outside any
      // `try`, so a keychain that refused here ended the restore in silence.
      messenger.showSnackBar(
        SnackBar(content: Text(l.restoreFailed('${e.runtimeType}'))),
      );
      return;
    }
    // Taken only now, after the two dialogs: holding it across a file picker
    // would block syncing for as long as somebody browsed, and they may yet
    // back out. Released before reopening, and whatever happened:
    // `_openDatabase` is the ordinary path and has no opinion about the lock.
    String? failure;
    final ran = await _busy.hold(StoreJob.restore, () async {
      try {
        // Closed before the file is touched. drift's isolate holds it open,
        // and a rename underneath a live connection is how a store becomes
        // unreadable. Inside the `try`, so a close that throws is reported
        // like any other failure.
        await _database?.close();
        if (mounted) setState(() => _database = null);
        await StoreBackup.restoreIntoInBackground(
          backup: File(picked.path),
          store: store,
          passphrase: passphrase,
          deviceKey: deviceKey,
        );
      } on BackupPassphraseRejected {
        failure = l.restoreWrongPassphrase;
      } on BackupDamaged {
        failure = l.restoreDamaged;
      } on StoreFromNewerVersion {
        failure = l.restoreFromNewerVersion;
      } catch (e) {
        // The type only, for the reason every other handler here gives.
        failure = l.restoreFailed('${e.runtimeType}');
      }
    });
    if (!ran) return;

    // Only on success, and only the report. `restoreInto` copies to a scratch
    // file and verifies it before renaming, so a failure leaves the original
    // store untouched and the last sync still describes it accurately —
    // clearing here would throw away a true warning. On success the report
    // describes a database that no longer exists, and the dashboard would go
    // on saying "the last sync did not get everything" about it.
    //
    // [_refusedSession] deliberately survives both: a restored backup is not
    // a fresh login. See its own note.
    if (failure == null && mounted) setState(() => _lastReport = null);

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
  /// touches `_busy`: the run ends on its own and `hold` gives the store
  /// back, so a Stop that arrives just as the last request completes is a
  /// no-op rather than a race.
  void _stopSync() {
    if (_busy.value == null) return;
    setState(() => _stopRequested = true);
  }

  /// The production [HomePage.sendEarnedTime]: builds the push from the
  /// stored pairing and sends what today's — or yesterday's unpaid — practice
  /// earned. Null when this install is not linked to a Nestwatch.
  Future<PushReport?> _sendEarnedTime(AppDatabase database, DateTime now) async {
    final push = await PracticePushFactory(
      preferences: PreferencesStore(database),
      sessions: NestwatchSessionStore(),
      engine: const MetricsEngine.device(),
    ).build();
    if (push == null) return null;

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
    final window = PracticePush.windowContaining(now);
    final events =
        await ParsedEventStore(database).eventsInRange(window.from, window.to);
    return push.pushIfEarned(events, now);
  }

  /// The pushes owed to the paired Nestwatch, one at a time. See [PushQueue].
  late final _pushes = PushQueue(onReport: _showPushReport);

  /// Pushes earned bonus time to the paired Nestwatch, if there is one and
  /// today's practice has cleared the bar.
  ///
  /// Best-effort and quiet: a household that never paired sees nothing, and a
  /// server that cannot be reached is tried again when the app is next
  /// brought forward rather than surfaced as an error over the numbers the
  /// parent came to read. The one thing worth saying is the good news — that
  /// minutes were just granted — because it happened without the parent
  /// doing anything and they would otherwise learn it only by looking at the
  /// PC. Queued behind any push already in flight, never dropped.
  Future<void> _pushEarnedTime(AppDatabase database) => _pushes.push(
      () => (widget.sendEarnedTime ?? _sendEarnedTime)(database, _now()));

  /// The last push did not get through. See `DashboardHeader.pcUnreached`.
  bool _pcUnreached = false;

  /// Says what a push came to, when there is something to say.
  void _showPushReport(PushReport report) {
    if (!mounted) return;
    setState(() => _pcUnreached = report.result == PushResult.unreached);

    // Which sentence, if any, is `push_copy.dart`'s — exhaustively, so a ninth
    // `PushResult` is a compile error rather than a silence. All this does is
    // show it.
    //
    // Read together and only now that `mounted` is freshly confirmed, so
    // neither `context` use crosses an await.
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (l == null || messenger == null) return;

    final bar = earnedTimeSnackBar(
      l,
      report,
      // The same dialog the settings menu opens. Checked for `mounted` and
      // the store when pressed, not now: the bar stays up until somebody uses
      // it, and a restore or a discard in between closes the store this push
      // read.
      onLink: () {
        final open = _database;
        if (!mounted || open == null) return;
        showDialog<void>(
          context: context,
          builder: (_) => NestwatchDialog(database: open),
        );
      },
    );
    if (bar == null) return;
    messenger.showSnackBar(bar);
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

  /// What the dashboard says about the sign-in — decided here, once, in the
  /// order the remedies call for. See [SignInStanding].
  SignInStanding get _signIn {
    // Either way of knowing. The 401 is the observed fact and the token's
    // expiry is the one available before any request has been made; both
    // mean the same thing to a parent, and the strip says the same to both.
    if (sessionIsUnusable(
      sawExpiredResponse: _sessionRefused,
      storedTokenExpired: _sessionTokenExpired,
    )) {
      return const SignInExpired();
    }
    // Looked for and not there — a restored backup on a new device, or Clear
    // session. Not merely null: see `_sessionRead`.
    if (_sessionRead && _session == null) return const SignedOut();
    // Said ahead, and only within the window — which also answers null once
    // it has run out, the first case above.
    return switch (daysUntilSignInRunsOut(
        _session?.values[StudyGoClient.authCookieName], _now())) {
      final days? => SignInRunsOut(days),
      null => const SignInFine(),
    };
  }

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
    // Foreground only, and that is the whole promise. `AppLifecycleListener`
    // fires when the app is brought back to the front by a person; nothing
    // here runs while it is closed, so "no background sync" is untouched.
    _lifecycle = AppLifecycleListener(
      onResume: _catchUp,
      onExitRequested: _closeBeforeExit,
    );
    _loadSession();
    _openDatabase();
    _readLastBackup();
  }

  /// Fires when the app is brought back to the front, and when it is about to
  /// quit. See [_catchUp] and [_closeBeforeExit].
  AppLifecycleListener? _lifecycle;

  /// Closes the store, then lets the app quit.
  ///
  /// Quitting stops drift's isolate wherever it is. Stopped while it frees a
  /// statement, it frees that statement a second time on the way out, and
  /// macOS reports a crash. A sync that is still running loses its connection
  /// here, which quitting did to it anyway.
  ///
  /// Bounded, because an app that will not quit is worse than one that quits
  /// badly. Measured closing a busy store: a quarter of a second at most.
  Future<AppExitResponse> _closeBeforeExit() async {
    try {
      await _database?.close().timeout(const Duration(seconds: 2));
    } catch (_) {
      // Quitting either way.
    }
    return AppExitResponse.exit;
  }

  /// The age at which opening the app is worth a steady-state sync.
  ///
  /// An hour, so a parent who checks in the evening gets today's practice
  /// without pressing anything, and one who switches apps four times in ten
  /// minutes costs StudyGo nothing. A steady-state sync is about eleven
  /// requests (see `SyncService`), so this is a handful of page loads a day
  /// against an account the household owns — which is the volume `spec §3.2`
  /// commits to and the reason the interval is not shorter.
  static const Duration autoRefreshAfter = Duration(hours: 1);

  /// Whether [database] is stale enough that opening the app is worth a
  /// sync.
  ///
  /// **Three states, and the third is why this needs a query rather than a
  /// timestamp in memory.** Never fetched is not the same as fetched long
  /// ago: the first sync is a backfill of about a hundred paced requests over
  /// minutes, and starting one because somebody opened the app would be a
  /// surprise rather than a convenience. The first-run screen asks them to
  /// press Sync, and this leaves that ask alone.
  Future<bool> _isStale(AppDatabase database) async {
    final last = await SnapshotStore(database).lastFetchedAt();
    // Never synced: the backfill is the parent's to start.
    if (last == null) return false;
    // Cut off halfway: what it did fetch says nothing about the rest.
    if (_lastSyncOnDisk == LastSync.started) return true;
    return _now().difference(last) >= autoRefreshAfter;
  }

  /// What opening the app — or coming back to it — owes the household: a
  /// sync if the store is stale, and otherwise any PC time not yet sent.
  ///
  /// **The push used to ride on the sync alone**, and an unreachable PC was
  /// silent on the premise that "the next sync will try again". Once syncs
  /// waited for an hour of staleness that stopped being soon — and since
  /// Nestwatch deferred its own check (#669), a push that does not land holds
  /// the child at the allowance. So this pushes once per launch whether or
  /// not a sync is due, and again on coming back only while the last attempt
  /// could not reach the PC: the result that heals by itself when the phone
  /// is home, or when Apple's local-network alert has been answered — which
  /// can refuse the very first connection while it is still on screen
  /// (TN3179). Every other result either landed or needs a person.
  ///
  /// Not gated on a StudyGo sign-in: the practice is already on disk, and an
  /// expired session is no reason to hold back time already earned. Cheap
  /// when there is nothing to send — `pushIfEarned` checks today's progress
  /// before it touches the network — and never two at once from here: a
  /// retry already queued is enough.
  Future<void> _catchUp() async {
    final database = _database;
    if (database == null || _busy.value != null) return;
    // Quietly, and otherwise [_refresh]'s own business — it re-checks the
    // session, the database and the lock, so a failure here is the same
    // failure as a press of the button, reported the same way and retried on
    // the next resume rather than in a loop. It pushes at its end, so this
    // need not.
    if (_session != null && await _isStale(database)) {
      if (mounted) await _refresh();
      return;
    }
    if (!mounted || _pushes.busy) return;
    if (_pushes.owed) await _pushEarnedTime(database);
  }

  Future<void> _loadSession() async {
    try {
      final session = await _store.load();
      if (!mounted) return;
      setState(() {
        _sessionRead = true;
        if (session != null) _session = session;
      });
      if (session != null) {
        // See `_openDatabase`: the store may already be open, in which case
        // this is the call that finds both halves ready.
        await _catchUp();
      }
    } catch (e) {
      // A genuine keystore fault (e.g. the macOS keychain entitlement is
      // missing, or Android auto-backup corrupted the wrapping key) must
      // not look identical to "no session saved yet".
      if (mounted) {
        setState(() {
          // Read, and failed: the banner below says why, and the strip
          // offering Sign in is still the way to a working session for this
          // run, even if the keychain will not keep it.
          _sessionRead = true;
          _sessionNote = 'Failed to load saved session: ${e.runtimeType}';
          // Through the bundle, and to the dashboard, for the reason
          // `_databaseError` is: a Dutch household reads this one too, and a
          // fault nobody is told about is a fault they keep re-trying.
          _sessionError =
              deviceStrings().sessionCouldNotBeRead('${e.runtimeType}');
        });
      }
    }
  }

  /// The production [HomePage.openStore]: the real file, really encrypted.
  static Future<(AppDatabase, File)> _openStoreOnDisk() async {
    final file = await appDatabaseFile();
    return (await openEncryptedStore(file), file);
  }

  /// Opens the snapshot store, forcing the connection and any pending
  /// migration to run now rather than on the first sync.
  ///
  /// The forcing is `openEncryptedStore`'s `select 1`: drift opens lazily, so
  /// without it a database that cannot be created — a read-only support
  /// directory, a file left behind by a newer schema — would first report
  /// itself in the middle of a backfill, as a failed sync rather than as what
  /// it is.
  Future<void> _openDatabase() async {
    if (_opening) return;
    _opening = true;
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
      await _readWhatIsStored(database);
      final lastSync = await PreferencesStore(database).lastSync();
      if (!mounted) {
        await database.close();
        return;
      }
      setState(() {
        _database = database;
        _databaseFile = file;
        _lastSyncOnDisk = lastSync;
        // Cleared here rather than by whoever called: "the store is open"
        // is this method's own outcome, and leaving it to callers is how
        // they came to reset four different subsets of it. `_discardStore`
        // cleared `_databaseError` before calling and `_restore` cleared
        // neither, so a repaired store still reported the failure that had
        // been repaired.
        _databaseError = null;
        _keyUnreadable = false;
        _storeIsNewer = false;
      });

      // Read after the store is open and reported upward, so the app can
      // rebuild in the chosen language. An unsupported or absent tag resolves
      // to null, which means "follow the device".
      final tag = await PreferencesStore(database).languageTag();
      if (mounted) {
        widget.onLanguageLoaded?.call(tag == null ? null : Locale(tag));
      }

      // The launch half of the rule the resume listener applies. Here rather
      // than in `initState` because it needs the store open and the session
      // read, and those are two futures racing: whichever finishes second is
      // the one that can act. `_loadSession` calls this too.
      await _catchUp();
    } catch (e) {
      // What failed, for the screen: the key store's own error when it was
      // the key store, since `KeystoreUnavailable` is only the wrapper.
      final keyUnreadable = e is KeystoreUnavailable;
      final type = '${(e is KeystoreUnavailable ? e.cause : e).runtimeType}';
      if (mounted) {
        setState(() {
          _keyUnreadable = keyUnreadable;
          _storeIsNewer = e is StoreFromNewerVersion;
          // The shell keeps the full text; the dashboard gets the type only,
          // for the reason the refresh error gives — a sqlite exception can
          // quote a statement parameter holding a raw response body.
          _storeNote = 'Failed to open the snapshot store: $type';
          // Built from the app's own bundle rather than the widget tree's:
          // this runs from `initState`, before any `BuildContext` here has a
          // `Localizations` ancestor to read.
          _databaseError = switch (e) {
            KeystoreUnavailable() => deviceStrings().keystoreUnavailable(type),
            StoreFromNewerVersion() =>
              deviceStrings().databaseFromNewerVersion,
            _ => deviceStrings().databaseOpenFailed(type),
          };
        });
      }
    } finally {
      _opening = false;
    }
  }

  /// Derives what the store holds and nothing has read yet.
  ///
  /// A sync reads what it fetched when it is done, so one the app was quit in
  /// left today's exercise on disk and off the screen — and unpaid, since the
  /// PC-time push reads the same events. Nothing to do on any other launch,
  /// but for the first after an update that reads StudyGo differently.
  ///
  /// Before the store reaches the screen, so the first numbers on it are
  /// right. A failure leaves them as old as they were, and the next sync tries
  /// again.
  Future<void> _readWhatIsStored(AppDatabase database) async {
    _storeNote = null;
    try {
      await ParserService(database).parseNew();
    } catch (e) {
      _storeNote = 'Could not read what was stored: ${e.runtimeType}';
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
    // The lock, not the error field. This used to return unless
    // `_databaseError` was set, which doubled as "nothing else can be
    // running", because a store that never opened cannot be syncing. The
    // read-failure route breaks that: there the database *is* open and a
    // sync may be in flight, so the thing to check is the thing that is
    // actually dangerous — deleting a file another job is using.
    await _busy.hold(StoreJob.discard, _discardStoreLocked);
  }

  Future<void> _discardStoreLocked() async {
    final file = _databaseFile ?? await appDatabaseFile();
    // Closed first. On the open-failure route it was never open; on the
    // read-failure route it is, and deleting a file drift's isolate still
    // holds is how a store becomes a permanent error rather than a fresh one.
    await _database?.close();

    try {
      deleteAppDatabase(file);
      // After the file, so a key that will not go leaves no store behind to
      // be read under a new one. Only on this path: a store that could not be
      // read under its key is the store's fault, and forgetting the key there
      // would sign the household out to fix nothing.
      if (_keyUnreadable) {
        await (widget.forgetDatabaseKey ?? DatabaseKeyStore().forget)();
      }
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
      // `_databaseError` and `_storeNote` are not cleared here: `_openDatabase`
      // clears its own outcome, and doing it in both places is how the two
      // fell out of step in the first place.
      _lastReport = null;
    });
    await _openDatabase();
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _httpClient.close();
    _busy.dispose();
    // Not awaited — dispose cannot be async — but still issued, because
    // closing is what shuts down drift's background isolate and flushes the
    // journal. `unawaited` says that is deliberate rather than forgotten.
    unawaited(_database?.close());
    super.dispose();
  }

  /// Opens StudyGo's login page.
  ///
  /// [replacing] is a sign-in that takes the place of one this app holds —
  /// run out, refused, or about to be — and it starts from an **empty
  /// browser**. The page's cookie jar outlives the app's session: left alone,
  /// it hands back the very sign-in being replaced — a refused token the
  /// capture rules now decline, or a still-live one they cannot tell from new,
  /// whose expiry would then never move. Emptying it first means StudyGo asks
  /// for the password and issues a fresh sign-in. It is not H6, which is
  /// emptying it after *every* capture and remains the household's call: this
  /// discards only a session the parent has chosen to replace.
  ///
  /// [note] is Diagnostics asking, which also turns the page's discovery aids
  /// on — and keeps the jar, since a working session is what it browses with.
  Future<void> _login({void Function(String)? note, bool replacing = false}) async {
    final before = _session;
    if (replacing) {
      try {
        await (widget.clearBrowserCookies ??
            () => CookieManager.instance().deleteAllCookies())();
      } catch (e) {
        // Best effort, and deliberately not fatal: the capture rules still
        // decline a dead token, so a jar that could not be emptied costs a
        // retyped password at worst — never the loop this exists to prevent.
        _sessionNote = 'Could not clear the login browser: ${e.runtimeType}';
      }
      if (!mounted) return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LoginPage(
        diagnostics: note != null,
        // Read when the jar is, not when the page opens: `_session` and the
        // refusal are whatever they are at that moment.
        isDead: (cookies) => isKnownDeadToken(
          cookies.values[StudyGoClient.authCookieName],
          refusedToken:
              _refusedSession?.values[StudyGoClient.authCookieName],
          now: _now(),
        ),
        onSessionCaptured: (cookies) async {
          String? saveError;
          try {
            await _store.save(cookies);
          } catch (e) {
            saveError = e.runtimeType.toString();
          }
          if (!mounted) return;
          setState(() {
            // A new session, so no refusal applies to it: [_refusedSession]
            // names the one StudyGo turned down. Its own `exp` still speaks
            // through `_sessionTokenExpired`.
            _session = cookies;
            // Through the bundle and onto the dashboard, for the reason
            // `_loadSession` does it: the debug shell is the only other place
            // it could go, and there a keychain that refused the write was
            // invisible to the parent who had just signed in. Everything
            // worked — and then every later launch asked them to sign in
            // again, with nothing anywhere saying why.
            //
            // Cleared on success, so a keychain that starts working again
            // stops being complained about.
            _sessionError = saveError == null
                ? null
                : deviceStrings().sessionCouldNotBeSaved(saveError);
          });
          // The one line about the capture that only the shell shows, so it
          // goes to whoever asked: the dashboard, which calls this same
          // method, has no use for it.
          note?.call(saveError == null
              ? 'Captured session cookies: ${cookies.names.join(', ')}\n\n'
                  'Now browse to the progress pages inside the login view. '
                  'Every StudyGo endpoint the site requests is recorded '
                  'below. Press Done when finished.'
              : 'Captured session cookies: ${cookies.names.join(', ')}\n\n'
                  'Could not save to secure storage: $saveError');
          // Closed for a parent, kept open for Diagnostics. Endpoint
          // discovery needs the page to stay and browse; a parent signing in
          // was left choosing between Back, "I've signed in" and Done on a
          // page with nothing left to do. A save failure closes it too: the
          // dashboard is where that is said.
          if (note == null && mounted) Navigator.of(context).maybePop();
        },
        onEndpointObserved: (endpoint) {
          // Set semantics dedupe the repeats a SPA generates; only rebuild
          // when something genuinely new shows up.
          if (_endpoints.add(endpoint) && mounted) setState(() {});
        },
      ),
    ));
    if (!mounted || note != null || !replacing) return;
    if (identical(_session, before)) return;
    await _syncAfterSignIn();
  }

  /// The sync a renewed sign-in was for, when StudyGo has not answered in an
  /// hour.
  ///
  /// The strip said "Sign in again to sync", and after signing in nothing
  /// synced: days-old numbers under a strip with no button, and earned PC
  /// time waiting for a press nobody had been told to make. Aged by the last
  /// *successful* answer rather than [_isStale]'s last fetch: the refused run
  /// counts as a fetch there, on purpose, so signing in again within the hour
  /// would have synced nothing. Never on a store that has not synced before —
  /// the first sync is the backfill, which the first-run screen asks for.
  Future<void> _syncAfterSignIn() async {
    final database = _database;
    if (database == null) return;
    final answered = await SnapshotStore(database).lastSuccessfulFetchAt();
    if (answered == null || !mounted) return;
    if (_now().difference(answered) < autoRefreshAfter) return;
    await _refresh();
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
            // Unconditional. `DashboardScreen` renders this only from its
            // cannot-open screen, and that screen is now reached by two
            // routes — the store that would not open and the store that
            // would not be read. Gating here on `_databaseError` meant the
            // second route silently lost the one remedy the screen offers,
            // while its own text told the parent the local copy was the
            // problem. Which failure it was is that widget's question; this
            // one only has to be able to answer it.
            //
            // Not for a newer version's store: that one is intact.
            onDiscardStore: _storeIsNewer ? null : _discardStore,
            onRetryOpen: _keyUnreadable ? _openDatabase : null,
            onLanguageChanged: widget.onLanguageLoaded,
            // Any store job, not only a sync: a parse started in the shell
            // holds the same lock, and a button that looked pressable during
            // one would do nothing when pressed.
            syncing: job != null,
            storeGeneration: _storeGeneration,
            // From disk until this run of the app has synced: a shortfall
            // outlives a restart, and the warning did not.
            syncIncomplete: _lastReport?.incomplete ??
                (_lastSyncOnDisk == LastSync.started ||
                    _lastSyncOnDisk == LastSync.incomplete),
            syncUnreachable: _lastReport?.unreachable ?? false,
            pcUnreached: _pcUnreached,
            signIn: _signIn,
            syncError: _refreshError,
            // Set from `_now()`, the clock this state also hands the screen
            // below, and the strip subtracts one from the other. Two clocks
            // there — the injected one and the real one — made the elapsed
            // count the distance between a fake instant and today: years,
            // rendered as a sync in progress.
            syncStartedAt: startedAt,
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
            // Replacing whenever the app holds a session: a parent signing
            // in over one wants a new one. A first sign-in keeps whatever
            // the browser already has, which saves typing a password.
            onLogin: () => _login(replacing: _session != null),
            // Only where there is a store to copy.
            onBackUp: _databaseFile != null ? _backUp : null,
            lastBackup: _lastBackup,
            // Withheld while anything owns the store. Restoring renames the
            // file, and offering that during a sync is offering to break it.
            onRestore: job == null ? _restore : null,
            onOpenDebugShell: () => setState(() => _showDebugShell = true),
          );
        },
      );
    }
    // Everything it needs, passed in. The shell reaches across layers by
    // design — that is what `lib/dev` sitting outside the stack means — but
    // it reaches through this list rather than by being written inside the
    // root, which is what let the root become 1,100 lines doing three jobs.
    return DebugShell(
      session: _session,
      sessionStore: _store,
      httpClient: _httpClient,
      database: _database,
      databaseFile: _databaseFile,
      busy: _busy,
      endpoints: _endpoints,
      clock: _now,
      initialNote: _startupNote,
      onBack: () => setState(() => _showDebugShell = false),
      onLogin: _login,
      onSessionCleared: () {
        if (mounted) setState(() => _session = null);
      },
      onReport: _recordReport,
    );
  }
}
