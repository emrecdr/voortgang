import 'package:flutter/material.dart';

import '../metrics/metric_types.dart';
import '../metrics/metrics.dart';
import '../parser/parser_service.dart';
import '../store/database.dart';
import '../dashboard/practice_day.dart';

/// A plain-text readout of today, this week and this month.
///
/// Phase 5 builds the real dashboard; this exists to prove the pipeline
/// produces numbers about a real child rather than about fixtures, which is
/// the one thing no test can establish. It renders text on purpose — a chart
/// that is subtly wrong still looks like a chart, whereas "0 questions, 13-day
/// streak" is wrong in a way a parent notices immediately.
///
/// Reads only what parsing already stored, so it works signed out. The
/// reference instant is read here, in the composition root, and passed down:
/// nothing in `lib/metrics/` is allowed to touch the clock, which is what
/// makes that layer testable.
class MetricsPanel extends StatefulWidget {
  const MetricsPanel({super.key, required this.database, this.busy});

  /// Null while the database file is opening, or after opening it failed.
  final AppDatabase? database;

  /// Shared with the sync and parse panels so the three cannot overlap.
  final ValueNotifier<Object?>? busy;

  @override
  State<MetricsPanel> createState() => _MetricsPanelState();
}

class _MetricsPanelState extends State<MetricsPanel> {
  String? _readout;
  bool _running = false;

  Future<void> _show() async {
    final database = widget.database;
    if (database == null || _running) return;

    setState(() => _running = true);
    try {
      // Read side deliberately: ParsedEventStore exposes queries and not
      // parseNew/replayAll, so a display panel cannot start a write by
      // accident. See parser_service.dart.
      final events = await ParsedEventStore(database).allEvents();
      // The device's zone, per spec §6. Read the clock once and pass it in.
      const engine = MetricsEngine.device();
      final now = DateTime.now();
      final text = _render(engine, events, now);
      if (mounted) setState(() => _readout = text);
    } catch (error) {
      if (mounted) {
        // The type, matching `sync_panel.dart` and `parse_panel.dart`, which
        // this panel was the odd one out against. It is not a consistency
        // nit: `allEvents()` above decodes every stored payload, and a
        // `FormatException` from that quotes the source it choked on — the
        // column holding a child's own answers.
        setState(
          () => _readout = 'Could not build a report: ${error.runtimeType}',
        );
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  String _render(MetricsEngine engine, List<dynamic> events, DateTime now) {
    if (events.isEmpty) {
      return 'No events stored yet. Sync, then Parse, then come back.';
    }

    final buffer = StringBuffer()
      ..writeln('${events.length} events\n');

    final daily = engine.dailyReport(events.cast(), now);
    final weekly = engine.weeklyReport(events.cast(), now);
    final monthly = engine.monthlyReport(events.cast(), now);

    buffer
      ..writeln('TODAY  ${_summarise(daily.summary, classify: true)}')
      ..writeln('WEEK   ${_summarise(weekly.summary)}')
      ..writeln('MONTH  ${_summarise(monthly.summary)}')
      ..writeln();

    final streak = daily.standing.streak;
    buffer.writeln('STREAK');
    final reported = streak.reported;
    buffer
      ..writeln('  StudyGo says: '
          '${reported == null ? 'unknown' : '${reported.days} days'
              '${reported.isActive ? ', active' : ', lapsed'}'}')
      ..writeln('  From attempts: ${streak.computed.days} days')
      // Never merged into one number: see StreakStatus. The classification is
      // the useful part — only one direction of disagreement is explainable.
      ..writeln('  Divergence: ${streak.divergence.name}')
      ..writeln();

    final trends = daily.standing.accuracyTrends;
    buffer.writeln('ACCURACY TREND (per subject)');
    if (trends.isEmpty) {
      buffer.writeln('  nothing yet');
    } else {
      for (final trend in trends) {
        buffer.writeln('  ${trend.subjectName}: $trend');
      }
    }
    buffer.writeln();

    final weak = daily.standing.weakSpots;
    buffer.writeln('WEAK SPOTS');
    if (weak.isEmpty) {
      buffer.writeln('  nothing flagged');
    } else {
      // Topic titles only. What the child typed never reaches a screen —
      // QuestionOutcome redacts it and this must not route around that.
      for (final spot in weak.take(5)) {
        buffer.writeln('  ${spot.topicTitle} (${spot.subjectName})');
      }
    }
    buffer.writeln();

    final upcoming = daily.standing.upcoming;
    buffer.writeln('UPCOMING');
    if (upcoming.isEmpty) {
      buffer.writeln('  nothing scheduled');
    } else {
      for (final lesson in upcoming.take(5)) {
        buffer.writeln('  ${lesson.title} (${lesson.subjectName}) — '
            'in ${lesson.daysUntil} day(s)');
      }
    }

    return buffer.toString();
  }

  String _summarise(PeriodSummary summary, {bool classify = false}) {
    final minutes = summary.timeSpent.inMinutes;
    final seconds = summary.timeSpent.inSeconds % 60;
    final accuracy = summary.accuracy;
    final parts = [
      if (classify && summary is DailySummary) classifyDay(summary).name,
      '${summary.attemptCount} attempt(s)',
      '${minutes}m ${seconds}s',
      '${summary.questionsCorrect}/${summary.questionsAttempted} correct',
      // Null rather than zero when nothing was answered: "0% accuracy" and
      // "did not practise" would read very differently to a parent.
      accuracy == null
          ? 'accuracy n/a'
          : '${(accuracy * 100).round()}% accuracy',
      '${summary.topicsPractised} topic(s)',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final unavailable = widget.database == null
        ? 'The database is not open yet.'
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        Text('Metrics', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 4),
        Text(
          'Reads stored events only — no session needed. Sync and Parse first.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Row(children: [
          ElevatedButton(
            onPressed: _running || unavailable != null ? null : _show,
            child: Text(_running ? 'Working…' : 'Metrics'),
          ),
          if (unavailable != null) ...[
            const SizedBox(width: 12),
            Expanded(child: Text(unavailable)),
          ],
        ]),
        if (_readout != null) ...[
          const SizedBox(height: 8),
          SelectableText(_readout!,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
        ],
      ],
    );
  }
}
