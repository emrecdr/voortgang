import 'dart:async';

import 'package:flutter/material.dart';

import '../parser/parser_service.dart';
import '../store/database.dart';
import 'panel_chrome.dart';
import '../store/store_job.dart';
import '../store_lock.dart';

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
/// [SyncPanel] was split out of `_HomePageState`: it is independently testable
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
    // Any job, not only the shell's own sync: one the dashboard started, or
    // a backup, holds the store just as firmly.
    return switch (widget.busy?.value) {
      null => null,
      StoreJob.sync =>
        'A sync is running — wait for it, then parse what it fetched.',
      final job => 'A ${job.name} is running — it holds the store. Wait for it.',
    };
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
    if (database == null) {
      setState(() => _message = _unavailableReason);
      return;
    }

    // The lock is read once, by `hold` — see the note in
    // `_SyncPanelState._sync`. A replay outliving this widget must still
    // release the lock.
    final ran = await widget.busy
        .hold(StoreJob.parse, () => _runLocked(database, replay: replay));
    if (!ran && mounted) setState(() => _message = _unavailableReason);
  }

  Future<void> _runLocked(AppDatabase database, {required bool replay}) async {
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
      snapshots = await countRowsIn(database, database.snapshots);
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
                '${formatDuration(DateTime.now().difference(startedAt))}',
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
          PanelBanner(
            'Found events from another parser version, so everything was '
            'rebuilt rather than added to. This is what a parser fix looks '
            'like taking effect — see ParserVersion.',
            color: theme.colorScheme.secondaryContainer,
            textColor: theme.colorScheme.onSecondaryContainer,
          ),
        ],
        if (failures != null && failures.isNotEmpty) ...[
          const SizedBox(height: 6),
          PanelBanner(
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
      'Parse finished in ${formatDuration(summary.elapsed)} — '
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
    final key = '$shape\u0000'
        '${failure.path.replaceAll(_jsonPathIndex, '[]')}\u0000'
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
