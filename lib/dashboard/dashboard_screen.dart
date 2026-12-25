import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../format/copy.dart';
import '../l10n/app_localizations.dart';
import '../metrics/goal.dart';
import '../nestwatch/earned.dart';
import '../nestwatch/nestwatch_dialog.dart';
import '../metrics/metric_types.dart';
import '../metrics/metrics.dart';
import '../metrics/reports.dart';
import '../metrics/time_buckets.dart';
import '../metrics/trend_types.dart';
import '../parser/events.dart';
import '../parser/topic_text.dart';
import '../store/database.dart';
import 'backup_flow.dart';
import 'dashboard_loader.dart';
import 'export_button.dart';
import 'period_cursor.dart';
import 'practice_detail_screen.dart';
import 'questions_screen.dart';
import 'topic_text_screen.dart';
import 'focus.dart';
import 'theme.dart';
import 'header.dart';
import 'trends.dart';
import 'volume.dart';
import 'week_summary.dart';

/// The screen the parent opens.
///
/// Assembles the three panels and owns the only state between them: which
/// period is selected. It computes nothing — every number comes off a
/// [PeriodReport] built by layer 5, and the reference instant is read here,
/// at the composition root, because nothing in `lib/metrics/` is allowed to
/// touch the clock.
///
/// Reads stored events only. A dashboard that needed the network to render
/// would show a spinner on a train; this shows the last thing it knew, and
/// says how old that is rather than pretending it is current.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.database,
    this.databaseError,
    this.onDiscardStore,
    this.onRetryOpen,
    this.onLanguageChanged,
    this.onLogin,
    this.sessionError,
    this.onOpenDebugShell,
    this.onSync,
    this.syncing = false,
    this.storeGeneration = 0,
    this.syncIncomplete = false,
    this.syncUnreachable = false,
    this.pcUnreached = false,
    this.signIn = const SignInFine(),
    this.syncError,
    this.onStopSync,
    this.onBackUp,
    this.lastBackup,
    this.onRestore,
    this.syncStopping = false,
    this.syncStartedAt,
    this.clock,
  });

  /// Reads the reference instant, or null to read the device's.
  ///
  /// **The seam stopped one layer short of where time is decided.** `HomePage`
  /// gained an injectable clock so the composition root's decisions could be
  /// driven by a test; this screen kept calling `DateTime.now()` directly,
  /// while its own class doc called *itself* the composition root. Two files
  /// disagreed about which was, and the injectable one was not where the
  /// clock was read.
  ///
  /// This one is not a provenance stamp like the `DateTime.now()` calls in
  /// `api`, `parser` and `sync`, which nothing branches on. It decides which
  /// day is today, where the period cursor defaults, and what "5 days ago"
  /// means — so every date-dependent thing a parent actually sees was
  /// unreachable from a test, and the tests that did exist carried latent
  /// midnight and month-boundary flakiness.
  ///
  /// `ExportButton` already takes its `now` as a parameter, so the pattern
  /// was in this directory before this used it.
  final DateTime Function()? clock;

  /// How long a refresh runs before the screen starts explaining itself.
  ///
  /// A steady-state refresh finishes well inside two seconds and the spinner
  /// in the bar is enough for it; anything longer is a backfill, where a strip
  /// that appears and then visibly counts is the whole difference between
  /// "working" and "hung". Below the threshold the strip would only flash.
  static const Duration explainRefreshAfter = Duration(seconds: 2);

  /// Null while the database file is opening, or after opening it failed.
  final AppDatabase? database;

  /// Why the saved sign-in could not be read, or null.
  ///
  /// **A keystore fault looked exactly like never having signed in.**
  /// `main.dart`'s `_loadSession` catch says, in its own comment, that it
  /// "must not look identical to 'no session saved yet'" — and then set only
  /// `_dump`, which the debug shell alone renders. So the entitlement
  /// failure and the corrupted wrapping key that comment names both showed a
  /// parent the ordinary sign-in prompt, which they would press, and press
  /// again, with nothing ever explaining why it did not take.
  ///
  /// Its sibling `databaseError` had the same shape and was given a screen;
  /// this is that correction applied to the other half.
  final String? sessionError;

  /// Opens StudyGo's own login page, or null where there is no way to.
  ///
  /// **Added because the app could not be started from its own front door.**
  /// `_login` lived at one call site, inside `_controls()` — the debug shell.
  /// This screen had no sign-in callback at all, so the first-run screen
  /// listed "Sign in" as step 1 as inert text and offered exactly one
  /// pressable control: *Open the debug shell*. A parent following the app's
  /// own instructions arrived at a raw session, endpoint and response
  /// inspector, because that was the only door.
  ///
  /// Nullable for the same reason [onSync] is: a screen with no way to sign
  /// in must not draw a button that cannot work.
  final Future<void> Function()? onLogin;

  /// Why the store could not be opened, or null if that has not happened.
  ///
  /// **Null and "failed" used to render identically.** Both left [database]
  /// null, and this screen said "Opening the local database…" to each — so a
  /// store that could not be opened at all showed a message promising it was
  /// nearly ready, forever. The explanation existed, in the composition
  /// root's `_dump`, on a screen a parent has no reason to visit.
  ///
  /// That was tolerable while the only causes were a read-only support
  /// directory or a file from a newer schema, both of which a parent will
  /// never meet. Encryption added a cause they might: a keystore entry that
  /// is gone takes the store with it, and "this is loading" is then the least
  /// useful sentence the app could choose.
  ///
  /// A type, never a message — the same rule the refresh error follows. A
  /// sqlite exception can quote the statement parameter holding a raw
  /// response body.
  final String? databaseError;

  /// Deletes the unreadable store and starts again, or null if there is
  /// nothing to delete.
  ///
  /// **The way out of a bricked app, and it only exists because encryption
  /// made one possible.** Before the store was encrypted, every reason it
  /// could fail to open was either transient or a bug. A key that is gone is
  /// neither: the file is intact, correct, and permanently unreadable, and no
  /// amount of retrying changes that.
  ///
  /// On macOS a user could delete the file themselves. On Android they
  /// cannot — app-private storage is not reachable without uninstalling,
  /// which loses the session too. So the app has to offer it or the app is
  /// the only thing standing between them and their data.
  ///
  /// Null when there is no error, so the control cannot appear on a working
  /// store. It is confirmed before it runs; see [_CannotOpen].
  final Future<void> Function()? onDiscardStore;

  /// Asks the key store again, or null when asking again cannot help.
  ///
  /// Set only when it was the key store that failed, never when the store
  /// could not be read under the key it was given: that one is the
  /// permanent failure [onDiscardStore] describes, and this is the passing
  /// one — busy, locked, a dismissed prompt — where the file is untouched and
  /// deleting it would lose the history for nothing. Offered first for that
  /// reason. See `KeystoreUnavailable`.
  final Future<void> Function()? onRetryOpen;

  /// Reports a language the user picked, so the app above can rebuild in it.
  final void Function(Locale?)? onLanguageChanged;

  /// Opens the Phase 1-4 debug shell. Kept rather than deleted: it is how the
  /// next problem gets diagnosed, and a dashboard cannot show what it cannot
  /// parse.
  final VoidCallback? onOpenDebugShell;

  /// Runs a sync and then reloads. Null when there is no session.
  final Future<void> Function()? onSync;

  final bool syncing;

  /// Moves each time a sync has written the store; the screen reloads on it.
  ///
  /// Not inferred from [syncing] ending, which it also reloads on: the lock
  /// outlives the fetch, because the Nestwatch push runs under it, so
  /// waiting for the lock showed hours-old numbers for as long as the PC
  /// took to answer — or to time out.
  final int storeGeneration;

  /// The last sync is known not to have seen everything.
  ///
  /// A plain bool rather than the `SyncReport` it comes from, so that
  /// `lib/dashboard/` stays off `lib/sync/` — the same boundary `SyncFreshness`
  /// keeps, and for the same reason. It outlives a restart, as the shortfall
  /// does: see `LastSync`.
  final bool syncIncomplete;

  /// The last sync got no answer from StudyGo. See `SyncReport.unreachable`.
  final bool syncUnreachable;

  /// The last push to the paired Nestwatch did not get through.
  final bool pcUnreached;

  /// What the header says about the StudyGo sign-in. See [SignInStanding];
  /// the composition root is what knows which one holds.
  final SignInStanding signIn;

  /// Why the last refresh ended badly, or null when it did not.
  ///
  /// Only for the failures a [SyncReport] cannot describe — the run threw
  /// rather than returning. Everything StudyGo itself can do to a sync comes
  /// back as a report and is said by the header instead.
  ///
  /// Held by the caller rather than this screen because the run outlives the
  /// button: pulling to refresh rebuilds this widget, and an error stored here
  /// would be cleared by the rebuild that was meant to display it.
  final String? syncError;

  /// Stops the running sync, or null when none is running.
  ///
  /// Separate from [onSync] rather than a mode of it: the two are live at
  /// opposite times, and one control that changed meaning mid-run is how a
  /// parent presses Stop and starts a second sync instead.
  final VoidCallback? onStopSync;

  /// Writes a passphrase-locked copy of the store, or null to hide the item.
  ///
  /// In the settings menu beside the aim and the language, because it is a
  /// thing a parent does twice a year rather than a thing they do.
  final Future<void> Function()? onBackUp;

  /// The newest backup, or null for none.
  final KeptBackup? lastBackup;

  /// Puts a backup back, or null to hide the button.
  ///
  /// On the first-run screen, and in the settings menu for the parent who
  /// synced before they thought of the backup. The passphrase dialog stands
  /// between either and the store, and says that it replaces it.
  final Future<void> Function()? onRestore;

  /// True once Stop has been pressed and before the run has ended.
  ///
  /// Drives the wording rather than hiding the control. Stopping is
  /// cooperative — a request already in flight is still waited for — so there
  /// is a gap between the press and the end of the run, and a strip that did
  /// not change during it would read as a press that missed.
  final bool syncStopping;

  /// When the running refresh began, or null when none is running.
  ///
  /// The start rather than the time elapsed, and that is the point: an
  /// elapsed count passed down had to be passed again every second, so the
  /// root rebuilt the whole app once a second for the length of every sync,
  /// and this screen kept a hand-maintained cache key to survive it — a key
  /// that went on missing inputs. Given the start, the progress strip counts
  /// for itself and repaints one line. Read against [clock], as every instant
  /// on this screen is.
  final DateTime? syncStartedAt;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  /// Which period is on screen. Null until the first build reads the clock —
  /// the composition root is the only place allowed to.
  PeriodCursor? _cursor;

  /// Views onto [_data], so the render code below reads the same as it did
  /// when these were six independent fields.
  ///
  /// Accessors rather than copies: there is one source of truth for "what the
  /// store said", and a field that could be updated on its own is exactly how
  /// the header came to be able to render a goal against a stale event list.
  /// Null events means "not read yet", which is a different screen from an
  /// empty list and has to stay distinguishable.
  List<StudyGoEvent>? get _events => _data?.events;
  int? get _earnReward => _data?.earnReward;
  bool get _nestwatchLinked => _data?.nestwatchLinked ?? false;
  String? get _errorType => _data?.errorType;

  /// The last store read, or null before the first one has finished.
  ///
  /// One record rather than the five separate mutable fields this held until
  /// 2026-09-09 — the events, the goal, the earn bar, the reward and the
  /// linked flag, each set by its own line of one `setState`. They are five
  /// answers to a single question, "what does the store say", and holding
  /// them apart is what made every new thing the screen needed another field
  /// on a widget already past twelve hundred lines. See [DashboardLoader],
  /// which also owns the error taxonomy and the reason it is a type.
  DashboardData? _data;
  bool _loading = false;

  /// [DashboardScreen.storeGeneration] as the job now holding the store
  /// found it. See [didUpdateWidget].
  late int _generationAtJobStart;

  @override
  void initState() {
    super.initState();
    _generationAtJobStart = widget.storeGeneration;
    _load();
  }

  @override
  void didUpdateWidget(DashboardScreen old) {
    super.didUpdateWidget(old);
    if (!old.syncing && widget.syncing) {
      _generationAtJobStart = widget.storeGeneration;
    }
    // A job that just ended may have written the store — a parse started in
    // the shell moves no generation — unless the generation moved during it,
    // which has already reloaded. A sync moves it and then holds the store on
    // through the Nestwatch push; reloading again when that let go read the
    // whole history a second time for numbers that had not changed.
    if (old.syncing &&
        !widget.syncing &&
        widget.storeGeneration == _generationAtJobStart) {
      _load();
    }
    if (old.storeGeneration != widget.storeGeneration) _load();
    if (old.database != widget.database) _load();
  }

  Future<void> _load() async {
    final database = widget.database;
    if (database == null || _loading) return;
    setState(() => _loading = true);
    // No try/catch here any more: `DashboardLoader.load` is documented never
    // to throw, and reducing a failure to its type is its job rather than
    // this widget's. See the note on `DashboardData.errorType`.
    final data = await DashboardLoader(database).load();
    if (mounted) {
      setState(() {
        _data = data;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    // Built once here and handed to both the app bar and the body.
    //
    // It used to be assigned inside `_body` and read from a field in the app
    // bar. Named arguments evaluate in source order and `appBar:` precedes
    // `body:`, so the bar rendered the button built during the *previous*
    // frame: absent on first load, and after a period change offering an
    // export of the period you had just left. `ExportButton`'s own doc calls
    // that "a small betrayal", which it was — of the user and of the reader,
    // since the comment claimed the opposite.
    final view = _buildView();

    // **⌘R, because this is a Mac.** Every action on this screen needed the
    // mouse: there was no `Shortcuts`, no `Actions` and no `FocusNode`
    // anywhere in `lib/`, and the stock menu bar offers nothing but Xcode's
    // template. Refresh is the one a parent repeats, so it is the one that
    // earns a key.
    //
    // `meta` rather than `control`: this app ships on macOS and Android, and
    // Android has no keyboard to speak of. Bound only when there is a session
    // to sync with, so the shortcut and the button agree about when syncing
    // is possible — a key that silently does nothing is worse than no key.
    return CallbackShortcuts(
      bindings: {
        if (widget.onSync != null && !widget.syncing)
          const SingleActivator(LogicalKeyboardKey.keyR, meta: true): () async {
            await widget.onSync!();
            await _load();
          },
      },
      child: Focus(
        autofocus: true,
        child: _scaffold(context, l, view),
      ),
    );
  }

  Widget _syncButton(AppLocalizations l, {required bool words}) {
    final label = widget.syncing ? l.syncing : l.syncNow;
    final icon = widget.syncing
        ? const SizedBox(
            width: 18, height: 18,
            child: CircularProgressIndicator(strokeWidth: 2))
        : const Icon(Icons.sync);
    final onPressed = widget.syncing
        ? null
        : () async {
            await widget.onSync!();
            await _load();
          };
    return words
        ? InkWell(
            onTap: onPressed,
            child: BarButtonLabel(icon: icon, label: label),
          )
        : IconButton(tooltip: label, onPressed: onPressed, icon: icon);
  }

  Widget _scaffold(
    BuildContext context,
    AppLocalizations l,
    _DashboardView? view,
  ) {
    final words = barHasWords(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.appTitle),
        actions: [
          ?view?.exportButton,
          if (widget.onSync != null) _syncButton(l, words: words),
          // **The three settings share one menu, and that is a fix rather than
          // a preference.** They were three separate icons, and adding the
          // third left five 48px buttons on a 320dp phone — 240 of 320 — so
          // the title was handed a 48px box and rendered "Progress" (and the
          // longer "Voortgang") ellipsized to a stub. Measured, not guessed.
          //
          // Grouping them is also the truer arrangement: the aim, the
          // language and the PC-time link are things a parent sets twice a
          // year, where Sync and Export are things they do. A menu says that
          // difference; five equal icons said they were all the same.
          // **Gated on the menu having something in it, not on the store
          // being open.** Every item below except Diagnostics needs a
          // database to write to, and this used to be gated on that — so
          // when the store was still opening, or had failed, the menu
          // vanished and took the way into the shell with it. That is
          // precisely the state the shell exists to explain, and it is how
          // moving the tool icon in here would have removed the affordance
          // it was meant to relocate.
          if (widget.database != null || widget.onOpenDebugShell != null)
            PopupMenuButton<VoidCallback>(
              tooltip: l.settings,
              icon: words ? null : const Icon(Icons.tune_outlined),
              onSelected: (action) => action(),
              itemBuilder: (context) => [
                if (widget.database != null)
                PopupMenuItem(
                  value: _editGoal,
                  // A repeating calendar, because the aim is "how many days a
                  // week" and that is literally what the glyph says. Not a
                  // flag or a target: `theme.dart` argues that an icon carries
                  // tone as readily as copy does, and a finish line is a mood.
                  child: _MenuRow(
                    icon: Icons.event_repeat_outlined,
                    label: l.weeklyAim,
                  ),
                ),
                if (widget.database != null && _knownChapters().isNotEmpty)
                  PopupMenuItem(
                    value: _chooseTestChapter,
                    child: _MenuRow(
                      icon: Icons.assignment_outlined,
                      label: l.testDates,
                    ),
                  ),
                if (widget.onBackUp case final backUp?)
                  PopupMenuItem(
                    value: () => backUp(),
                    // A downward arrow into a tray: this takes a copy out of
                    // the app, where the aim and the language change things
                    // inside it.
                    child: _MenuRow(
                      icon: Icons.save_alt_outlined,
                      label: l.backUp,
                      detail: _backupLine(l),
                    ),
                  ),
                if (widget.onRestore case final restore?)
                  if (widget.database != null)
                    PopupMenuItem(
                      value: () => restore(),
                      child: _MenuRow(
                        icon: Icons.settings_backup_restore_outlined,
                        label: l.restore,
                      ),
                    ),
                if (widget.database != null)
                PopupMenuItem(
                  value: _editLanguage,
                  child: _MenuRow(
                    icon: Icons.translate_outlined,
                    label: l.language,
                  ),
                ),
                if (widget.database != null)
                PopupMenuItem(
                  value: _editNestwatch,
                  // A monitor, because what this configures happens on a
                  // computer elsewhere in the house — and it adds time rather
                  // than taking it away, so not a lock or a shield.
                  child: _MenuRow(
                    icon: Icons.desktop_windows_outlined,
                    label: l.nestwatchTitle,
                  ),
                ),
                if (widget.onOpenDebugShell case final open?)
                  PopupMenuItem(
                    value: open,
                    // Last in the menu, and in the menu at all: it was a
                    // fourth icon in the bar beside Sync and Export, which
                    // read as an equal of the two things a parent actually
                    // does. It is a place they are *sent* by an error
                    // screen, and the first-run screen keeps its own button
                    // for exactly that reason.
                    child: _MenuRow(
                      icon: Icons.build_outlined,
                      label: l.diagnostics,
                    ),
                  ),
              ],
              child: words
                  ? BarButtonLabel(
                      icon: const Icon(Icons.tune_outlined), label: l.settings)
                  : null,
            ),
          // An icon button brings its own margin and a word does not.
          if (words) const SizedBox(width: Gap.inner),
        ],
      ),
      // The error sits above the body rather than inside it because it is
      // true of every state below — a failed refresh over yesterday's numbers
      // and a failed refresh over an empty store both need saying, and only
      // one of those has a body to put it in.
      // **Selectable, because this is a Mac.** Nothing on this screen could be
      // copied: not a topic name, not a date range, not "18 minutes · 24
      // questions" — the only `SelectableText` in the app was in the debug
      // shell. A parent wanting to paste a figure into a mail to a teacher
      // had to retype it, on a platform where selecting text is not a feature
      // but an expectation.
      //
      // `SelectionArea` rather than swapping every `Text`: it retrofits
      // selection, copy and the native context menu across the whole subtree,
      // and leaves the taps and drags underneath it working.
      body: SelectionArea(
        child: Column(
          children: [
            // Above `syncError` because it is upstream of it: a sign-in
            // that did not stick is why the sync then failed, and reading
            // the consequence first sends a parent to the wrong remedy.
            //
            // **Here rather than in `_firstRun`, which is where it used to
            // be.** That screen renders only when the store is empty, so
            // the message reached exactly the households that had never
            // synced and never the ones who had been using the app for
            // weeks — which is the population whose keychain has had time
            // to start refusing. Same reasoning as the comment above: it is
            // true of every state below, so it belongs above all of them.
            if (widget.sessionError case final reason?)
              Interrupt.banner(icon: Icons.error_outline, text: reason),
            if (widget.syncError case final message?)
              Interrupt.banner(icon: Icons.sync_problem, text: message),
            if (widget.syncStartedAt case final startedAt?)
              _SyncProgress(
                startedAt: startedAt,
                clock: widget.clock ?? DateTime.now,
                onStop: widget.onStopSync,
                stopping: widget.syncStopping,
              ),
            Expanded(
            child: RefreshIndicator(
              // **Sync, not re-read.** This called `_load`, which re-queries
              // the database already open and never touches StudyGo — so the
              // one gesture everybody uses to mean "get me current data"
              // returned the identical stale numbers with nothing to say it
              // had not asked. A parent who pulls down and sees the same
              // figures reasonably concludes those figures are current.
              //
              // Falls back to `_load` when there is no session to sync with,
              // for the same reason the sync button vanishes then: re-reading
              // is the most this can honestly do, and a gesture that threw
              // would be worse than one that under-delivers.
              //
              // `_refresh` re-checks its own lock, so a pull during a running
              // sync is a no-op rather than a second run.
              onRefresh: widget.onSync ?? _load,
              child: view?.body ?? _placeholder(context),
            ),
            ),
          ],
        ),
      ),
    );
  }

  /// Which language the interface is in.
  ///
  /// Three rows, and "follow the device" first — named as a choice rather
  /// than shown as an absence, the same way "No aim" is on the goal dialog.
  /// It is the state the app ships in and it is a legitimate answer.
  ///
  /// **This exists because the app can now be in a language its owner does
  /// not read.** Following the device is the right default and the wrong
  /// place to be stuck.
  Future<void> _editLanguage() async {
    final database = widget.database;
    if (database == null) return;

    // The stored tag, not the locale in force: on an English device,
    // following it and choosing English look the same from here, and only
    // one of them is what the parent set.
    final current = await PreferencesStore(database).languageTag();
    if (!mounted) return;
    final l = AppLocalizations.of(context)!;
    final chosen = await showDialog<Object?>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l.language),
        children: [
          for (final (label, tag) in [
            (l.languageFollowDevice, null),
            (l.languageEnglish, 'en'),
            (l.languageDutch, 'nl'),
          ])
            _Choice(
              label: label,
              selected: tag == current,
              onPressed: () => Navigator.pop(context, tag ?? _followDevice),
            ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;

    final tag = identical(chosen, _followDevice) ? null : chosen as String;
    await PreferencesStore(database).setLanguageTag(tag);
    widget.onLanguageChanged?.call(tag == null ? null : Locale(tag));
  }

  /// Link to the household's Nestwatch, and set how much practice earns time.
  ///
  /// A dialog rather than a screen for the same reason the aim and the
  /// language are: it is a setting a parent visits twice a year, and a route
  /// would put it in the back-button history of a dashboard nobody navigates
  /// away from.
  Future<void> _editNestwatch() async {
    final database = widget.database;
    if (database == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => NestwatchDialog(database: database),
    );
  }

  /// Asks how many days a week, and stores the answer.
  ///
  /// A plain list of eight choices rather than a slider or a stepper: there
  /// are seven possible values and "no aim", so a control that makes the user
  /// aim at a number is doing work a list of eight rows does not need to do.
  ///
  /// "No aim" first, and phrased as a choice rather than as an absence. It is
  /// the state the app ships in, it is a legitimate answer, and burying it at
  /// the bottom under seven numbers would read as a setting somebody is
  /// expected to turn on.
  Future<void> _editGoal() async {
    final database = widget.database;
    if (database == null) return;

    // Read from the screen's own context before the dialog opens. The
    // builder's context belongs to the dialog route, and reading it there
    // would tie the dialog's language to the route rather than the app.
    final l = AppLocalizations.of(context)!;
    final current = _data?.goal;

    final chosen = await showDialog<Object?>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l.daysAWeekToAimFor),
        children: [
          _Choice(
            label: l.noAim,
            selected: current == null,
            onPressed: () => Navigator.pop(context, _clearGoal),
          ),
          for (var days = PracticeGoal.minDays;
              days <= PracticeGoal.maxDays;
              days++)
            _Choice(
              label: counted(l, days, CountedNoun.day),
              selected: current?.daysPerWeek == days,
              onPressed: () => Navigator.pop(context, PracticeGoal(days)),
            ),
        ],
      ),
    );

    // Null means the dialog was dismissed, which is not the same as choosing
    // to have no aim -- and only the second should overwrite what is stored.
    if (chosen == null) return;
    await PreferencesStore(database)
        .setPracticeGoal(chosen is _ClearGoal ? null : chosen as PracticeGoal);
    await _load();
  }

  /// The chapters a test can be about, or none before there is anything read.
  List<KnownChapter> _knownChapters() => switch ((_data, _today)) {
        (final data?, final today?) => const MetricsEngine.device()
            .knownChapters(data.events, today.daily.standing),
        _ => const [],
      };

  /// The date entered for a chapter's test, unless that day has passed.
  CalendarDay? _testDate(int chapterId) {
    final day = _data?.testDates[chapterId];
    return day == null || day.compareTo(_localToday) < 0 ? null : day;
  }

  CalendarDay get _localToday => const MetricsEngine.device()
      .buckets
      .dayOf((widget.clock ?? DateTime.now)());

  Future<void> _chooseTestChapter() async {
    final l = AppLocalizations.of(context)!;
    final chosen = await showDialog<KnownChapter>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l.whichChapter),
        children: [
          for (final chapter in _knownChapters())
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, chapter),
              child: Text([
                chapter.title,
                chapter.subjectName,
                if (_testDate(chapter.id) case final day?)
                  dayLabel(l, day, relativeTo: _localToday),
              ].join(' · ')),
            ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    await _editTestDate(chosen.id, chosen.title);
  }

  /// Asks for the day of the test on a chapter. A chapter that has one can
  /// lose it as well.
  Future<void> _editTestDate(int chapterId, String title) async {
    final database = widget.database;
    if (database == null) return;
    final l = AppLocalizations.of(context)!;
    final current = _testDate(chapterId);

    if (current != null) {
      final remove = await showDialog<bool>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(title),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.pickAnotherDay),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.removeTestDate),
            ),
          ],
        ),
      );
      if (remove == null || !mounted) return;
      if (remove) {
        await PreferencesStore(database).setTestDate(chapterId, null);
        return _load();
      }
    }

    final today = _localToday;
    DateTime at(CalendarDay day) => DateTime(day.year, day.month, day.day);
    final picked = await showDatePicker(
      context: context,
      helpText: title,
      currentDate: at(today),
      initialDate: at(current ?? today),
      firstDate: at(today),
      lastDate: at(today.addMonthsClamped(12)),
    );
    if (picked == null) return;
    await PreferencesStore(database).setTestDate(
        chapterId, CalendarDay(picked.year, picked.month, picked.day));
    await _load();
  }

  /// Sentinel for "no aim", so a dismissed dialog and a deliberate clear are
  /// distinguishable in one nullable result.
  ///
  /// A private type rather than `const Object()`, which was the first
  /// version and is a trap: Dart canonicalises const instances by type and
  /// field values, and `Object` has no fields, so **every** `const Object()`
  /// in a program is the same instance. `test/sync_panel_test.dart` has one
  /// of its own; the two never meet, and the day they did the compiler would
  /// have had nothing to say about it. A type with a name cannot collide
  /// with anybody else's sentinel.
  static const _clearGoal = _ClearGoal();

  /// "Follow the device", which is a null tag and therefore cannot be
  /// returned from a dialog that also returns null for "dismissed".
  ///
  /// A private instance rather than `const Object()`, for the reason
  /// `_ClearGoal` gives: every `const Object()` in a program is the same
  /// instance, so two sentinels written that way are one sentinel.
  static const _followDevice = _FollowDevice();

  /// Opens the exercise-by-exercise view of the period on screen.
  ///
  /// The breakdown is built here, on the tap, rather than in `_buildView`
  /// alongside the report. It walks every attempt in the period to produce
  /// rows almost nobody looks at on any given frame, and building it per frame
  /// to have it ready for a tap that usually does not come is work spent
  /// against the one thing the dashboard has to be, which is quick to open.
  ///
  /// [PeriodReport.firstDay] and `lastDay` rather than the cursor: the report
  /// already resolved which days the period covers, including the awkward ones
  /// at the ends of a month, and asking it twice invites two answers.
  void _openDetail(
    List<StudyGoEvent> events,
    MetricsEngine engine,
    PeriodReport<Object> report,
  ) {
    final sessions = engine.practiceBreakdown(
      events,
      from: report.firstDay,
      to: report.lastDay,
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PracticeDetailScreen(
          // The same words the panel it was opened from used, so the two
          // screens cannot name one period two ways.
          title: dayRange(
            AppLocalizations.of(context)!,
            report.firstDay,
            report.lastDay,
            relativeTo: report.referenceDay,
          ),
          sessions: sessions,
          buckets: engine.buckets,
          referenceDay: report.referenceDay,
          oneDay: report.firstDay == report.lastDay,
          onAboutTopic: _openTopicText,
        ),
      ),
    );
  }

  /// What the menu says under "Back up".
  ///
  /// The day one was saved outside the app wins over a newer one that never
  /// left it: that is the copy a parent will have when the app is gone.
  String _backupLine(AppLocalizations l) {
    String on(CalendarDay day) => dayLabel(l, day, relativeTo: _localToday);
    return switch (widget.lastBackup) {
      null => l.backUpNotYet,
      (:final saved?, made: _, canSave: _) => l.backUpSavedOn(on(saved)),
      (:final made, saved: _, canSave: true) =>
        l.backUpLastNotSaved(on(made), l.saveTo),
      (:final made, saved: _, canSave: _) => l.backUpLast(on(made)),
    };
  }

  /// Opens every question he was asked on a weak spot.
  ///
  /// The topic's whole history rather than the period on screen, because that
  /// is what the row counts. Built on the tap, as [_openDetail] is.
  void _openTopicQuestions(
    List<StudyGoEvent> events,
    MetricsEngine engine,
    CalendarDay referenceDay,
    int topicId,
    String title,
  ) {
    final runs = engine.runsOnTopic(events, topicId, through: referenceDay);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuestionsScreen(
          title: title,
          runs: runs,
          buckets: engine.buckets,
          referenceDay: referenceDay,
        ),
      ),
    );
  }

  Future<void> _openTopicText(int topicId, String title) async {
    final database = widget.database;
    if (database == null) return;
    final text = await storedTopicText(database, topicId);
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => TopicTextScreen(title: title, html: text),
    ));
  }

  /// The states with nothing to report, which have no export and no body of
  /// their own to build from a report.
  Widget _placeholder(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    if (widget.databaseError case final failure?) {
      return _CannotOpen(
        reason: failure,
        onRetry: widget.onRetryOpen,
        onDiscard: widget.onDiscardStore,
        onOpenDebugShell: widget.onOpenDebugShell,
      );
    }
    if (widget.database == null) {
      return _message(l.openingDatabase);
    }
    if (_errorType case final type?) {
      // The same screen the *open* failure gets, rather than two lines of
      // bare text. Both faults mean "the local copy is unreadable", both are
      // survivable, and both have the same way out — so a parent who meets
      // this one should not be handed less than the parent who meets the
      // other, which is what a bare message left them with.
      return _CannotOpen(
        reason: l.couldNotReadEvents(type),
        onDiscard: widget.onDiscardStore,
        onOpenDebugShell: widget.onOpenDebugShell,
      );
    }
    if (_events == null) return _message(l.loading);
    return _firstRun(context);
  }

  /// What the screen shows about *now*, derived from the store: everything
  /// the header, the focus panel and the weekly chart need, none of which
  /// moves when the cursor does. See [_buildView].
  _Today? _today;

  /// What the period being browsed shows. A slot of its own so that a tap on
  /// the arrows re-derives one period and not today's figures with it —
  /// about 15 ms a tap at ten times today's history on a Mac, and more on a
  /// phone.
  _Browsed? _browsed;

  /// Everything one frame needs, derived once per change rather than once
  /// per build.
  ///
  /// `build` runs far more often than the store changes — every `setState`
  /// here, every rebuild of the root, every frame of a window resize — and
  /// the derivations walk the whole event history: `standingAt` alone is
  /// five passes over it, and `ParsedEventStore.allEvents` documents ~8,000
  /// events, on the order of two years out, as where a load crosses 50 ms.
  ///
  /// **Values are memoised; widgets are not.** Each slot is keyed on what
  /// its values are computed from and on nothing else:
  ///
  /// - **the store read, by identity.** `_load` assigns a fresh
  ///   [DashboardData] and nothing mutates one in place, so identity is
  ///   sufficient — and it covers every field the record will ever grow,
  ///   where a list of fields would have to be kept in step by hand.
  /// - **the cursor**, for the browsed period only. It has value equality, so
  ///   stepping to the same period twice is one computation. That slot is
  ///   keyed on the [_Today] it was built from rather than on the store read
  ///   and the minute a second time, so the two keys cannot fall out of step:
  ///   the browsed report shares today's standing and has to move with it.
  /// - **the minute**, not the instant. Everything clock-dependent on screen
  ///   is phrased in minutes or coarser, so a finer key would invalidate for
  ///   a difference nothing renders. The cost is bounded and named: a figure
  ///   can describe the world as it was up to 59 seconds ago.
  ///
  /// What the parent passes — the sign-in standing, whether it can sync — is
  /// read from the widget on every build instead. It is cheap, and a key of
  /// given inputs has to be kept in step by hand as well: one was, and it
  /// missed the sign-in standing, so the header went on saying a renewed
  /// sign-in had expired until the minute ticked over.
  _DashboardView? _buildView() {
    final data = _data;
    if (widget.database == null ||
        _errorType != null ||
        data == null ||
        data.events.isEmpty) {
      return null;
    }
    final events = data.events;

    // One reference instant for the whole screen. Two calls to DateTime.now()
    // in one build can straddle midnight and render a day against the wrong
    // comparison — rare, and impossible to reproduce when reported.
    final now = (widget.clock ?? DateTime.now)();
    const engine = MetricsEngine.device();
    final cursor = _cursor ??= PeriodCursor.now(engine.buckets, now);

    // Truncated rather than rounded, so the key only ever moves forward.
    final minute =
        DateTime(now.year, now.month, now.day, now.hour, now.minute);

    final today = _today = switch (_today) {
      final kept? when kept.fits(data, minute) => kept,
      _ => _Today.derive(engine, data, now, minute),
    };
    final browsed = _browsed = switch (_browsed) {
      final kept? when kept.fits(today, cursor) => kept,
      _ => _Browsed.derive(engine, today, now, cursor),
    };

    return _DashboardView(
      exportButton: ExportButton(
        report: browsed.report,
        events: events,
        now: now,
        buckets: engine.buckets,
      ),
      body: _content(events, now, engine, cursor, today, browsed),
    );
  }

  Widget _content(
    List<StudyGoEvent> events,
    DateTime now,
    MetricsEngine engine,
    PeriodCursor cursor,
    _Today today,
    _Browsed browsed,
  ) {
    final report = browsed.report;
    final daily = today.daily;
    final freshness = SyncFreshness.observed(
      newest: today.newest,
      reference: now,
      incomplete: widget.syncIncomplete,
      unreachable: widget.syncUnreachable,
      unread: _data?.practiceUnread ?? false,
      signIn: widget.signIn,
    );
    final header = DashboardHeader(
      report: daily,
      freshness: freshness,
      week: today.week,
      onSignIn: widget.onLogin,
      onSync: widget.onSync,
      onSeeDay: (day) => _openDetail(
          events,
          engine,
          engine.dailyReport(events, now,
              day: day, standing: daily.standing)),
      goal: today.goal,
      earned: today.earned,
      // The day's raw total, so the header can explain the gap when the
      // pace floor rejected some of it. Passed rather than re-derived: it
      // is already on the report.
      questionsToday: daily.summary.questionsAttempted,
      // Null until the pairing screen has heard a figure from the PC, which
      // renders the sentence without a reward rather than one with a guess.
      rewardMinutes: _nestwatchLinked ? _earnReward : null,
      pcUnreached: widget.pcUnreached,
    );
    final weekCard = switch (browsed.week) {
      null => null,
      final week => WeekSummaryCard(
          week: week,
          timeSpent: report.summary.timeSpent,
          lastChecked: freshness.checkedOn,
          // The focus panel's own top row, so the card points at the
          // topic the app was already pointing at.
          weakest: daily.standing.weakSpots.firstOrNull,
        ),
    };

    final trends = TrendsSection(
      report: report,
      onPeriodChanged: (period) =>
          setState(() => _cursor = cursor.withPeriod(period)),
      // Not when the card is on today: the header already offers that way
      // in, above the fold, and one screen should not offer it twice.
      onSeeDetail: browsed.onToday
          ? null
          : () => _openDetail(events, engine, report),
      onStep: (delta) => setState(() => _cursor = cursor.step(delta)),
      canGoForward: !cursor.isAtOrAfter(engine.buckets, now),
      onToday: cursor.isAtOrAfter(engine.buckets, now)
          ? null
          : () => setState(() =>
              _cursor = PeriodCursor.now(engine.buckets, now)
                  .withPeriod(cursor.period)),
      lead: weekCard,
    );
    // How much practice there was, week by week — the question the
    // accuracy panel cannot answer, since it says how well practice went
    // and is silent about whether there was any. Built from the same
    // events the rest of this frame is.
    final volume = VolumeSection(
      weeks: today.weeks,
      current: engine.buckets.weekOf(now),
    );

    return LayoutBuilder(builder: (context, constraints) {
      // Two columns above roughly a tablet's width. The user asked for phone
      // and laptop; a phone layout stretched across a laptop is not "works on
      // both", it is one layout with more whitespace.
      final wide = constraints.maxWidth >= wideLayoutWidth;

      // Collapsible on a phone only. The wide layout has a second column
      // and no long scroll to fix; see FocusPanel.collapsible.
      final focus = FocusPanel(
        standing: daily.standing,
        collapsible: !wide,
        onAboutTopic: _openTopicText,
        onSeeQuestions: (topicId, title) => _openTopicQuestions(
            events, engine, daily.standing.referenceDay, topicId, title),
        tests: today.tests,
        onTestDate: _editTestDate,
      );

      return ListView(
        padding: scrollPadding(context, const EdgeInsets.all(Gap.section),
            maxWidth: screenMaxWidth),
        children: wide
            ? [
                header,
                const SizedBox(height: Gap.inner),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Under the accuracy chart, in the same column: the two
                      // are the analytical half and answer the same question
                      // from opposite sides — how well, and how much.
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            trends,
                            const SizedBox(height: Gap.inner),
                            volume,
                          ],
                        ),
                      ),
                      const SizedBox(width: Gap.inner),
                      Expanded(child: focus),
                    ],
                  ),
                ),
              ]
            : [
                header,
                const SizedBox(height: Gap.inner),
                trends,
                const SizedBox(height: Gap.inner),
                // The topics before the volume charts on a phone: weak spots
                // sat about three screens down, under two charts that answer
                // "how much" and decide nothing.
                focus,
                const SizedBox(height: Gap.inner),
                volume,
              ],
      );
    });
  }

  /// Signed out, or synced but never parsed: explain the path rather than
  /// showing three empty panels, which look like breakage.
  Widget _firstRun(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final signedIn = widget.onSync != null;
    return ListView(
        padding: scrollPadding(context, const EdgeInsets.all(24)),
        children: [
          Text(l.nothingToShowYet,
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          // `sessionError` used to be rendered here, above the steps,
          // because step 1 is "sign in" and it says why signing in has not
          // been sticking. It still appears above them — as the banner over
          // this whole screen, which is the only place it also reaches a
          // household whose store is not empty. See `build`.
          Text(l.firstRunIntro),
          const SizedBox(height: Gap.inner),
          // Two, not three. The third was "Parse", which is a button in the
          // debug shell and nowhere a parent goes: `StoreRefresh` exists
          // precisely so one press fetches *and* derives, and its own doc
          // comment says a parent "has no reason to know there are two
          // steps". Numbering them 1..3 taught the app's internals as if
          // they were chores.
          // Signed in is when there is something to sync with: `onSync` is
          // null without a session, which is the rule its own doc gives.
          _Step(1, l.stepSignIn, l.stepSignInDetail, done: signedIn),
          _Step(2, l.stepSync, l.stepSyncDetail),
          const SizedBox(height: Gap.panel),
          // The step the parent is on, made pressable. Step 1 was a sentence
          // with no door behind it once; after signing in, the screen stayed
          // as it was — Sign in still the filled button, Sync only an icon in
          // the bar — and pressing Sign in again empties the browser.
          if (widget.onSync case final sync?)
            FilledButton.icon(
              onPressed: widget.syncing ? null : sync,
              icon: const Icon(Icons.sync),
              label: Text(l.syncNow),
            )
          else if (widget.onLogin case final signIn?)
            FilledButton.icon(
              onPressed: signIn,
              icon: const Icon(Icons.login),
              label: Text(l.stepSignIn),
            ),
          if (signedIn && widget.onLogin != null) ...[
            const SizedBox(height: Gap.inner),
            TextButton.icon(
              onPressed: widget.onLogin,
              icon: const Icon(Icons.login),
              label: Text(l.signInAnotherAccount),
            ),
          ],
          if (widget.onRestore case final restore?) ...[
            const SizedBox(height: Gap.inner),
            // Text rather than filled, and below Sign in: restoring is the
            // uncommon way to arrive at a full app, and offering it as
            // prominently as signing in would suggest most people need it.
            TextButton.icon(
              onPressed: () => restore(),
              icon: const Icon(Icons.settings_backup_restore_outlined),
              label: Text(l.restore),
            ),
          ],
          if (widget.onOpenDebugShell != null) ...[
            const SizedBox(height: Gap.inner),
            // Text rather than outlined, and second. The shell stays one tap
            // away on purpose — every unknown so far was found in it — but it
            // is a diagnostic, and while it was the only button on this
            // screen it read as the way in.
            TextButton.icon(
              onPressed: widget.onOpenDebugShell,
              icon: const Icon(Icons.build_outlined),
              label: Text(l.openDebugShell),
            ),
          ],
        ],
      );
  }

  Widget _message(String text) => Builder(
        builder: (context) => ListView(
          padding: scrollPadding(context, const EdgeInsets.all(24)),
          children: [Text(text)],
        ),
      );
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.title, this.detail, {this.done = false});

  final int number;
  final String title;
  final String detail;

  /// Ticked rather than numbered, so the screen says where the parent is.
  final bool done;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 12,
              child: done
                  ? const Icon(Icons.check, size: 16)
                  : Text('$number'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: Theme.of(context).textTheme.titleSmall),
                  Text(detail,
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      );
}

/// One frame's worth of computed dashboard.
///
/// A small carrier so `build` can make the export button from the report the
/// body shows and hand it to the app bar. The field it replaced was written
/// during the body's build and read by the app bar before that happened.
class _DashboardView {
  const _DashboardView({
    required this.exportButton,
    required this.body,
  });

  final Widget exportButton;
  final Widget body;
}

/// What the screen shows about now, and the store read and minute it was
/// derived from. See `_DashboardScreenState._buildView`.
final class _Today {
  _Today._(
    this._data,
    this._minute, {
    required this.daily,
    required this.week,
    required this.goal,
    required this.earned,
    required this.weeks,
    required this.newest,
    required this.tests,
  });

  factory _Today.derive(
    MetricsEngine engine,
    DashboardData data,
    DateTime now,
    DateTime minute,
  ) {
    final events = data.events;
    // Computed once and shared by every report this frame, the browsed one
    // included. `standingAt` is the expensive half — five passes over the
    // stream — and its own doc asks for exactly this.
    final standing = engine.standingAt(events, now,
        current: data.current, checkedAt: data.lastChecked);
    final daily = engine.dailyReport(events, now, standing: standing);
    // Derived once and handed to both. The strip renders whether or not an
    // aim exists, and when one does its count is taken from this same week
    // rather than from a second walk of the stream — so the number under
    // the marks cannot disagree with the marks.
    final week = engine.practiceWeek(events, now);
    // The last list of practice, and not the newest event: a body is stamped
    // with when it was *first* seen, and it may be the profile's, which a sync
    // cut off before the list has brought. A store filled by hand from the
    // shell can hold practice and no list; the events are all it has. They are
    // never empty here: the empty store has its own screen.
    final newest = data.lastChecked ??
        events
            .map((event) => event.observedAt)
            .reduce((a, b) => a.isAfter(b) ? a : b);
    final goal = data.goal;
    return _Today._(
      data,
      minute,
      daily: daily,
      week: week,
      goal: goal == null
          ? null
          : engine.goalProgress(events, now, goal: goal, week: week),
      // Null unless a Nestwatch is linked. A household with no PC to earn
      // time on should not be shown a bar it cannot clear, and the line is
      // the only place this feature appears on the dashboard at all.
      //
      // Computed through `EarnedProgress.on`, which is also what
      // `PracticePush` sends the PC with. The screen and the grant have to
      // be counting the same questions — a parent told "14 of 20" against a
      // push that counted differently would be reading a number nobody can
      // reproduce.
      earned: data.nestwatchLinked
          ? EarnedProgress.on(engine, events, daily.bucket,
              required: data.earnBar)
          : null,
      weeks: engine.weeklySummaries(events),
      newest: newest,
      tests: engine.testsAhead(events, standing, dates: data.testDates),
    );
  }

  final DashboardData _data;
  final DateTime _minute;

  /// Today, whichever period is being browsed: the header answers "did he
  /// practise today", which must not change as you navigate.
  final DailyReport daily;
  final PracticeWeek week;
  final GoalProgress? goal;
  final EarnedProgress? earned;
  final Map<IsoWeek, WeeklySummary> weeks;
  final DateTime newest;
  final List<ChapterTestAhead> tests;

  bool fits(DashboardData data, DateTime minute) =>
      identical(data, _data) && minute == _minute;
}

/// What the period being browsed shows, and what it was derived from. See
/// `_DashboardScreenState._buildView`.
final class _Browsed {
  _Browsed._(this._today, this._cursor,
      {required this.onToday, required this.report, required this.week});

  factory _Browsed.derive(
    MetricsEngine engine,
    _Today today,
    DateTime now,
    PeriodCursor cursor,
  ) {
    final events = today._data.events;
    final standing = today.daily.standing;
    final onToday = cursor.period == ReportPeriod.day &&
        cursor.anchor == engine.buckets.dayOf(now);
    final PeriodReport<Object> report = switch (cursor.period) {
      // Today's own report when the cursor is on today: the two would be
      // identical.
      _ when onToday => today.daily,
      ReportPeriod.day => engine.dailyReport(events, now,
          day: cursor.anchor, standing: standing),
      ReportPeriod.week => engine.weeklyReport(events, now,
          week: cursor.week, standing: standing),
      ReportPeriod.month => engine.monthlyReport(events, now,
          month: cursor.month, standing: standing),
    };
    return _Browsed._(
      today,
      cursor,
      onToday: onToday,
      report: report,
      // **The week the cursor is on, which is often not this one.** The
      // header's strip is always the current week; a card on a screen
      // showing August that talked about September would be worse than
      // none. As of now: the current week then reports through today, and a
      // past one counts all seven days and knows it is over — which a
      // reference inside the week, its own Sunday, could not say.
      week: cursor.period == ReportPeriod.week
          ? engine.practiceWeek(events, now, week: cursor.week)
          : null,
    );
  }

  final _Today _today;
  final PeriodCursor _cursor;

  /// Whether the cursor is on today, where the browsed report *is* the
  /// header's.
  final bool onToday;

  final PeriodReport<Object> report;

  /// The browsed week's practice, when the period is a week.
  final PracticeWeek? week;

  bool fits(_Today today, PeriodCursor cursor) =>
      identical(today, _today) && cursor == _cursor;
}

/// The strip that says a sync is taking a while, and for how long.
///
/// `SyncService` returns one report at the end and reports nothing on the way,
/// so there is no progress to show — only elapsed time. That is not a
/// consolation prize: a number that visibly advances is the only honest
/// evidence the app is working rather than hung, which is the same reason the
/// debug shell's panel carries one.
///
/// **The one thing on the screen that ticks, and it ticks alone.** Its own
/// one-second timer advances the count, so a sync repaints this line and
/// nothing else — see [DashboardScreen.syncStartedAt] for what it replaced.
class _SyncProgress extends StatefulWidget {
  const _SyncProgress({
    required this.startedAt,
    required this.clock,
    this.onStop,
    this.stopping = false,
  });

  final DateTime startedAt;
  final DateTime Function() clock;
  final VoidCallback? onStop;
  final bool stopping;

  @override
  State<_SyncProgress> createState() => _SyncProgressState();
}

class _SyncProgressState extends State<_SyncProgress> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = widget.clock().difference(widget.startedAt);
    // Nothing while it is still quick. A steady-state refresh is over inside
    // the threshold, a strip that appeared and vanished again would be
    // noise, and the spinner in the bar already says the app is busy.
    if (elapsed < DashboardScreen.explainRefreshAfter) {
      return const SizedBox.shrink();
    }
    final onStop = widget.onStop;
    final stopping = widget.stopping;
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const LinearProgressIndicator(minHeight: 2),
        Container(
          width: double.infinity,
          color: theme.colorScheme.surfaceContainerHighest,
          padding: const EdgeInsets.symmetric(
            horizontal: Gap.section,
            vertical: Gap.inner,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  stopping
                      ? l.stoppingSync
                      : l.fetchingFromStudyGo(elapsedPhrase(elapsed)),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
              // Disabled rather than removed once pressed, so the strip keeps
              // its shape and the sentence beside it is what changes.
              if (onStop != null)
                TextButton(
                  onPressed: stopping ? null : onStop,
                  child: Text(l.stopSync),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One row of a settings picker, ticked when it is the choice in force.
///
/// **What is set, shown, and not only what could be.** Both pickers listed
/// every choice and marked none, so a parent opening Weekly aim to check
/// what it was had to choose something to find out. The tick's space is
/// kept on every row, so the labels line up whichever is ticked.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: SimpleDialogOption(
        onPressed: onPressed,
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: selected
                  ? Icon(Icons.check,
                      size: 20, color: Theme.of(context).colorScheme.primary)
                  : null,
            ),
            const SizedBox(width: Gap.inner),
            Expanded(child: Text(label)),
          ],
        ),
      ),
    );
  }
}

/// The "no aim" choice, as a type nothing else can produce.
/// See `_DashboardScreenState._clearGoal`.
class _ClearGoal {
  const _ClearGoal();
}

class _FollowDevice {
  const _FollowDevice();
}

/// The screen for a store that cannot be read, and the one way out of it.
///
/// **Not a dialog and not a snackbar.** This is the whole state of the app,
/// not an event that happened during it: nothing else can be done until it is
/// resolved, and there is nothing behind it to return to.
///
/// The order is deliberate. What is wrong, then what is *not* wrong, then what
/// it would cost to start over, and only then the control that does it. A
/// parent reading this has just been told the app cannot see their child's
/// practice; the most useful next sentence is that StudyGo still can.
class _CannotOpen extends StatelessWidget {
  const _CannotOpen({
    required this.reason,
    this.onRetry,
    this.onDiscard,
    this.onOpenDebugShell,
  });

  final String reason;
  final Future<void> Function()? onRetry;
  final Future<void> Function()? onDiscard;
  final VoidCallback? onOpenDebugShell;

  /// Asks before deleting, and says what is actually lost.
  ///
  /// Most of the history is *re-fetchable*: StudyGo serves dated history, which
  /// is the finding this whole app rests on. Three things are not. A chapter
  /// shows only its last finished test, an exercise StudyGo retires is gone,
  /// and [Observations] — the record that a topic was *unchanged* at a given
  /// moment — is established by having asked at that moment.
  Future<void> _confirm(BuildContext context) async {
    final l = AppLocalizations.of(context)!;
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.startAgainTitle),
        content: Text(l.startAgainBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l.keepIt),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l.deleteAndStartAgain),
          ),
        ],
      ),
    );
    if (agreed ?? false) await onDiscard?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return ListView(
      padding: scrollPadding(context, const EdgeInsets.all(24)),
      children: [
        Text(l.cannotBeReadTitle, style: theme.textTheme.headlineSmall),
        const SizedBox(height: Gap.inner),
        Text(reason, style: theme.textTheme.bodyMedium),
        const SizedBox(height: Gap.section),
        // Not for a store there is nothing wrong with, which is the one that
        // cannot be deleted from here.
        if (onDiscard != null)
          Text(
            l.cannotBeReadBody,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        if (onRetry case final retry?) ...[
          const SizedBox(height: Gap.panel),
          // Filled, and above the way out: when the key store is what
          // failed, asking again is the remedy and deleting is the last
          // resort.
          FilledButton.icon(
            onPressed: retry,
            icon: const Icon(Icons.refresh),
            label: Text(l.tryAgain),
          ),
        ],
        if (onDiscard != null) ...[
          SizedBox(height: onRetry == null ? Gap.panel : Gap.inner),
          // Outlined rather than filled: this is the way out, not the thing
          // the screen is inviting. Somebody arriving here should read first.
          OutlinedButton.icon(
            onPressed: () => _confirm(context),
            icon: const Icon(Icons.restart_alt),
            label: Text(l.deleteLocalCopy),
          ),
        ],
        if (onOpenDebugShell != null) ...[
          const SizedBox(height: Gap.inner),
          TextButton.icon(
            onPressed: onOpenDebugShell,
            icon: const Icon(Icons.build_outlined),
            label: Text(l.openDebugShell),
          ),
        ],
      ],
    );
  }
}

/// One row of the settings menu: its glyph, then its name, and under it what
/// there is to know before opening it.
///
/// A named widget rather than an inline `Row`, because the rows differ only in
/// those values and an inline version would repeat the spacing in each — the
/// shape `copy.dart` and `theme.dart` both argue against.
class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, this.detail});

  final IconData icon;
  final String label;
  final String? detail;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 12),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label),
                if (detail case final detail?)
                  Text(
                    detail,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ],
      );
}
