import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../api/studygo_client.dart';
import '../session/session_cookies.dart';
import '../parser/parser_service.dart';
import '../refresh.dart';
import '../store/database.dart';
import '../store/database_file.dart';
import '../sync/sync_service.dart';
import 'panel_chrome.dart';
import '../store/store_job.dart';
import '../store_lock.dart';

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
/// Split out as its own widget rather than folded into `_HomePageState`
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

  /// Called with each completed run and the session it presented, so the
  /// dashboard can say what the last sync could not do — and which sign-in a
  /// 401 was about, which is not always the one held by the time it lands.
  ///
  /// A callback rather than lifting the sync into `_HomePageState`: this panel
  /// owns the whole run — the lock, the ticker, the guard against a second
  /// press — and moving that to the root to expose two booleans would trade a
  /// tested unit for an untestable one. Null in the widget tests, which care
  /// about the panel and not about who is listening.
  final void Function(SyncReport report, SessionCookies session)? onReport;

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
    // Any job, not only a parse: a sync the dashboard started before the
    // shell opened, or a backup, holds the store just as firmly.
    return switch (widget.busy?.value) {
      null => null,
      final job => storeHeldBy(job),
    };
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
    if (session == null || database == null) {
      setState(() => _message = _unavailableReason);
      return;
    }

    // The lock is read once, by `hold`: the panel can be disposed while a
    // backfill is in flight, and a lock this run took and did not release
    // would leave the parse button dead for the rest of the session with
    // nothing on screen to explain it.
    final ran = await widget.busy.hold(
        StoreJob.sync, () => _syncLocked(session, database));
    if (!ran && mounted) setState(() => _message = _unavailableReason);
  }

  Future<void> _syncLocked(SessionCookies session, AppDatabase database) async {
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
      final report = await onRecord(
        database,
        SyncService(
          client: StudyGoClient(
            httpClient: widget.httpClient,
            session: session,
          ),
          snapshots: SnapshotStore(database),
          topicStates: TopicStateStore(database),
          requestInterval: widget.requestInterval,
        ).sync,
      );
      // Before the mounted check, deliberately. Leaving the shell for the
      // dashboard mid-run disposes this panel, and that is exactly the case
      // where the dashboard needs the outcome — a report dropped here would
      // be dropped precisely when someone had gone to look at it.
      widget.onReport?.call(report, session);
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
        snapshots: await countRowsIn(database, database.snapshots),
        observations: await countRowsIn(database, database.observations),
        topicsBookmarked: await countRowsIn(database, database.topicStates),
        distinctEndpoints: await _countDistinctEndpoints(database),
        // Phase 3. The derived half of the store belongs in the same answer as
        // the raw half: "1,400 snapshots and 0 events" is a broken app, and it
        // is only obviously broken when the two numbers sit side by side.
        eventsByType: await ParsedEventStore(database).countsByType(),
        parseFailures: await countRowsIn(database, database.parseFailures),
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
                '${formatDuration(DateTime.now().difference(startedAt))}',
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
          PanelBanner(
            'Session expired — sign in again. '
            'Everything fetched before the 401 is stored.',
            color: theme.colorScheme.errorContainer,
            textColor: theme.colorScheme.onErrorContainer,
          ),
        ],
        if (report != null && report.budgetExhausted) ...[
          const SizedBox(height: 6),
          PanelBanner(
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


/// " (list 2, chapter 1)": the kinds skipped, most first — or nothing when
/// none were. Which kinds is the point: a count cannot say what practice this
/// app is passing by.
String _kinds(Map<String, int> kinds) {
  if (kinds.isEmpty) return '';
  final ranked = kinds.entries.toList()
    ..sort((a, b) => b.value != a.value
        ? b.value.compareTo(a.value)
        : a.key.compareTo(b.key));
  return ' (${ranked.map((e) => '${e.key} ${e.value}').join(', ')})';
}

/// The report as text, in the order the questions get asked: what did it
/// cost, what did it get, and can the result be trusted.
String _describeReport(SyncReport report) {
  final lines = <String>[
    'Sync finished in ${formatDuration(report.elapsed)}'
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
        '${report.nonTopicItems} non-topic${_kinds(report.nonTopicKinds)}, '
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
    return bytes == null ? 'in memory' : formatBytes(bytes);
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
