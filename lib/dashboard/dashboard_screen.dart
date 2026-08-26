import 'package:flutter/material.dart';

import '../metrics/metrics.dart';
import '../metrics/reports.dart';
import '../parser/events.dart';
import '../parser/parser_service.dart';
import '../store/database.dart';
import 'export_button.dart';
import 'period_cursor.dart';
import 'focus.dart';
import 'theme.dart';
import 'header.dart';
import 'trends.dart';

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
    this.onOpenDebugShell,
    this.onSync,
    this.syncing = false,
  });

  /// Null while the database file is opening, or after opening it failed.
  final AppDatabase? database;

  /// Opens the Phase 1-4 debug shell. Kept rather than deleted: it is how the
  /// next problem gets diagnosed, and a dashboard cannot show what it cannot
  /// parse.
  final VoidCallback? onOpenDebugShell;

  /// Runs a sync and then reloads. Null when there is no session.
  final Future<void> Function()? onSync;

  final bool syncing;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  /// Which period is on screen. Null until the first build reads the clock —
  /// the composition root is the only place allowed to.
  PeriodCursor? _cursor;

  /// Rebuilt each time the body renders, so the app bar always exports the
  /// period currently shown rather than the one selected when it was built.
  Widget? _exportable;
  List<StudyGoEvent>? _events;
  Object? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(DashboardScreen old) {
    super.didUpdateWidget(old);
    // A sync that just finished has written snapshots; a parse may have
    // written events. Either way what is on screen is now behind the store.
    if (old.syncing && !widget.syncing) _load();
    if (old.database != widget.database) _load();
  }

  Future<void> _load() async {
    final database = widget.database;
    if (database == null || _loading) return;
    setState(() => _loading = true);
    try {
      final events = await ParsedEventStore(database).allEvents();
      if (mounted) {
        setState(() {
          _events = events;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Progress'),
        actions: [
          ?_exportable,
          if (widget.onSync != null)
            IconButton(
              tooltip: widget.syncing ? 'Syncing…' : 'Sync now',
              onPressed: widget.syncing ? null : () async {
                await widget.onSync!();
                await _load();
              },
              icon: widget.syncing
                  ? const SizedBox(
                      width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.sync),
            ),
          if (widget.onOpenDebugShell != null)
            IconButton(
              tooltip: 'Debug shell',
              onPressed: widget.onOpenDebugShell,
              icon: const Icon(Icons.build_outlined),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (widget.database == null) {
      return _message('Opening the local database…');
    }
    if (_error != null) {
      return _message('Could not read stored events.\n\n$_error');
    }
    final events = _events;
    if (events == null) return _message('Loading…');
    if (events.isEmpty) return _firstRun(context);

    // One reference instant for the whole screen. Two calls to DateTime.now()
    // in one build can straddle midnight and render a day against the wrong
    // comparison — rare, and impossible to reproduce when reported.
    final now = DateTime.now();
    const engine = MetricsEngine.device();
    final cursor = _cursor ??= PeriodCursor.now(engine.buckets, now);

    // Today's report regardless of where the cursor is: the header answers
    // "did he practise today", which is a different question from "what does
    // the period I am browsing contain" and must not change as you navigate.
    final daily = engine.dailyReport(events, now);

    final report = switch (cursor.period) {
      ReportPeriod.day =>
        engine.dailyReport(events, now, day: cursor.anchor)
            as PeriodReport<Object>,
      ReportPeriod.week => engine.weeklyReport(events, now,
          week: cursor.weekOf(engine.buckets)) as PeriodReport<Object>,
      ReportPeriod.month => engine.monthlyReport(events, now,
          month: cursor.monthOf(engine.buckets)) as PeriodReport<Object>,
    };
    final freshness = _freshness(events, now);

    // Held so the app bar can offer an export of exactly what is on screen.
    _exportable = ExportButton(
      report: report,
      events: events,
      childName: _exportSubject,
      now: now,
      buckets: engine.buckets,
    );

    return LayoutBuilder(builder: (context, constraints) {
      // Two columns above roughly a tablet's width. The user asked for phone
      // and laptop; a phone layout stretched across a laptop is not "works on
      // both", it is one layout with more whitespace.
      final wide = constraints.maxWidth >= 840;
      final header = DashboardHeader(report: daily, freshness: freshness);
      final trends = TrendsSection(
        report: report,
        onPeriodChanged: (period) =>
            setState(() => _cursor = cursor.withPeriod(period)),
        onStep: (delta) => setState(() => _cursor = cursor.step(delta)),
        canGoForward: !cursor.isAtOrAfter(engine.buckets, now),
        onToday: cursor.isAtOrAfter(engine.buckets, now)
            ? null
            : () => setState(() =>
                _cursor = PeriodCursor.now(engine.buckets, now)
                    .withPeriod(cursor.period)),
      );
      final focus = FocusPanel(standing: daily.standing);

      return ListView(
        padding: const EdgeInsets.all(16),
        children: wide
            ? [
                header,
                const SizedBox(height: Gap.inner),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: trends),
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
                focus,
              ],
      );
    });
  }

  /// What an exported document calls the child.
  ///
  /// Deliberately not his name. `ProfileSnapshot` carries `userId`, the
  /// streak and the grade, and no name at all — Phase 3 kept only what a
  /// metric needs, and a name is personal data no metric needs. Reaching
  /// around the parser to put it back would undo that decision at exactly
  /// the point it matters most, since an export is the one artefact that
  /// leaves the device. The parent knows whose report it is.
  static const String _exportSubject = 'Practice report';

  /// How stale the screen is, from the newest thing actually observed.
  SyncFreshness _freshness(List<StudyGoEvent> events, DateTime now) {
    DateTime? newest;
    for (final event in events) {
      if (newest == null || event.observedAt.isAfter(newest)) {
        newest = event.observedAt;
      }
    }
    return newest == null
        ? const SyncFreshness.never()
        : SyncFreshness.observed(newest: newest, reference: now);
  }

  /// Signed out, or synced but never parsed: explain the path rather than
  /// showing three empty panels, which look like breakage.
  Widget _firstRun(BuildContext context) => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Nothing to show yet',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          const Text(
            'This screen reads practice that has already been fetched and '
            'parsed. There are three steps, and they only need doing in '
            'order the first time:',
          ),
          const SizedBox(height: Gap.inner),
          const _Step(1, 'Sign in',
              'Opens StudyGo\'s own login page. The app never sees the '
              'password — it reads the session afterwards.'),
          const _Step(2, 'Sync',
              'Fetches practice history. The first run takes a few minutes '
              'and is paced deliberately; later runs are seconds.'),
          const _Step(3, 'Parse',
              'Turns the stored responses into the numbers on this screen.'),
          const SizedBox(height: 20),
          if (widget.onOpenDebugShell != null)
            OutlinedButton.icon(
              onPressed: widget.onOpenDebugShell,
              icon: const Icon(Icons.build_outlined),
              label: const Text('Open the debug shell'),
            ),
        ],
      );

  Widget _message(String text) => ListView(
        padding: const EdgeInsets.all(24),
        children: [Text(text)],
      );
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.title, this.detail);

  final int number;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(radius: 12, child: Text('$number')),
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
