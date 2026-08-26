/// The trends panel: a period switcher, the period's totals against the one
/// before it, and an accuracy trend per subject.
///
/// Layer 6, and the rule that governs it is that this file computes nothing.
/// Every number rendered here is a field or a getter on a `PeriodReport` that
/// layer 5 built and layer 5 tested. What *is* done here — and the distinction
/// is worth stating because it looks like arithmetic — is unit conversion and
/// rounding for display: seconds to minutes, a fraction to a percentage, two
/// [CalendarDay]s to "11–17 Aug". `reports.dart` explicitly declines to do
/// those ("no rounding, no locale ... the layer with the screen decides what
/// to print") and this is that layer. Nothing here decides what a number
/// *means*; it only decides how it is spelled.
///
/// Four decisions shaped what is on the screen.
///
/// **The sealed metric types are rendered case by case, never flattened.**
/// [SubjectTrend] has three cases and each one gets its own sentence.
/// [TrendNotEnoughData] in particular is rendered as *"not enough practice to
/// say"* and is kept in the list rather than filtered out of it. Both halves of
/// that matter. Dropping the row would leave a parent unable to tell "no
/// trend" from "bad trend" — the subject would simply be absent, which reads
/// as "nothing to worry about". Plotting it as a zero would be worse: a single
/// one-question attempt scored 0% is arithmetically a hundred-point collapse,
/// and `trend_types.dart` built a whole type to stop that number being shown.
/// The same rule governs [NoBaseline], which renders as *no comparison at
/// all* rather than as a fall from zero.
///
/// **The chart is a slope, because that is what the metric is.** A trend here
/// is two stretches of four weeks compared with each other — see
/// [SubjectTrend.defaultWindowDays] — not a daily series, and the report
/// carries no per-day accuracy to draw one from. Two labelled x positions,
/// previous and recent, is therefore the honest chart: it plots exactly the
/// two numbers the comparison was made from, and a parent can check the line
/// against the sentence beside it.
///
/// **Gaps are drawn as gaps.** This child practises in bursts — 2 July, 6
/// July, 3 August, 23–24 August — so a subject frequently has practice on one
/// side of the window and nothing on the other. A [TrendBaseline] is drawn as
/// a lone dot on the recent side with no line reaching back, because there is
/// no earlier point for a line to reach back *to*, and a line dropped to zero
/// would assert a collapse that never happened. Note also that
/// [TrendBaseline.previous] can hold a non-null accuracy — one attempt of
/// three questions has a percentage — and it is deliberately not plotted:
/// layer 5 refused to compare it, and a chart that plots what the metric
/// declined to compare has quietly overruled the metric.
///
/// **Colour carries identity, not judgement.** Each charted subject gets a hue
/// so its line can be found in the legend, and that is all colour does here.
/// Nothing turns green when accuracy rises. This is a parent's report, and a
/// screen that congratulates is a screen that has started editorialising about
/// a child who is not the one reading it. Direction is stated in words, where
/// it can be qualified; the palette deliberately avoids the red-to-green axis
/// so that a subject's colour cannot be misread as a verdict on it.
library;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'theme.dart';

import '../metrics/reports.dart';
import '../metrics/time_buckets.dart';
import '../metrics/trend_types.dart';

/// Everything Task 3 renders, in the order a parent reads it.
///
/// A composition rather than a screen: it owns no state and fetches nothing.
/// [onPeriodChanged] goes back to whoever holds the [ReportPeriod] and calls
/// `MetricsEngine.report`, because a widget that re-ran the engine on tap
/// would be a widget that had to know about events, a clock and a database —
/// all three of which are what layer 5 exists to keep out of here.
class TrendsSection extends StatelessWidget {
  const TrendsSection({
    super.key,
    required this.report,
    required this.onPeriodChanged,
    this.onStep,
    this.canGoForward = false,
    this.onToday,
  });

  /// The report to render. Typed at `Object` so that a day, a week and a month
  /// report all fit — the bucket's own type is never read on this screen, only
  /// [PeriodReport.firstDay] and [PeriodReport.lastDay], which every bucket
  /// carries for exactly this reason.
  final PeriodReport<Object> report;

  /// Called with the period the user tapped. The parent re-runs the engine.
  final ValueChanged<ReportPeriod> onPeriodChanged;

  /// Called with -1 or +1 to move one period back or forward. Null leaves the
  /// arrows out entirely, which is what the export preview and the tests that
  /// only care about content want.
  final ValueChanged<int>? onStep;

  /// Whether there is anything ahead. False disables Next rather than hiding
  /// it: a control that vanishes at the edge makes the edge feel like a
  /// failure, where a greyed one says "you are at the end".
  final bool canGoForward;

  /// Jumps back to the current period. Null when already there, which is what
  /// hides it — an always-present "Today" that does nothing on most visits is
  /// clutter, but one that appears the moment you leave today is a way back.
  final VoidCallback? onToday;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          PeriodSwitcher(period: report.period, onChanged: onPeriodChanged),
          if (onStep != null) ...[
            const Spacer(),
            IconButton(
              tooltip: 'Previous ${report.period.label}',
              onPressed: () => onStep!(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            IconButton(
              tooltip: 'Next ${report.period.label}',
              onPressed: canGoForward ? () => onStep!(1) : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ],
      ),
      if (onToday != null) ...[
        const SizedBox(height: Gap.tight),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: onToday,
            icon: const Icon(Icons.today, size: 18),
            label: Text('Back to this ${report.period.label}'),
          ),
        ),
      ],
      const SizedBox(height: Gap.section),
      PeriodTotals(report: report),
      // One step, matching the gap between every other pair of panels. The
      // 24 here and the 16 above were the only two spacings on the screen
      // that agreed with nothing else.
      const SizedBox(height: Gap.inner),
      SubjectAccuracyTrends(trends: report.standing.accuracyTrends),
    ],
  );
}

/// The day / week / month switch.
///
/// Stateless on purpose. The selected period decides which report exists at
/// all, so it belongs to whoever can build one; a switcher holding its own
/// selection could disagree with the report beside it, and the screen would
/// then be labelled "week" while showing a month.
class PeriodSwitcher extends StatelessWidget {
  const PeriodSwitcher({
    super.key,
    required this.period,
    required this.onChanged,
  });

  /// The period currently being reported on.
  final ReportPeriod period;

  /// Called with the tapped period, including when it is the current one —
  /// suppressing that here would hide a re-selection the parent may want to
  /// treat as a refresh.
  final ValueChanged<ReportPeriod> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<ReportPeriod>(
    // `ReportPeriod.label` is documented as a debug label rather than a
    // display string, so the visible words are written here instead.
    segments: const [
      ButtonSegment(value: ReportPeriod.day, label: Text('Day')),
      ButtonSegment(value: ReportPeriod.week, label: Text('Week')),
      ButtonSegment(value: ReportPeriod.month, label: Text('Month')),
    ],
    selected: {period},
    showSelectedIcon: false,
    onSelectionChanged: (selection) => onChanged(selection.first),
  );
}

/// Minutes and questions for the period, with the previous period beside them.
///
/// The plan's "18 minutes, down from 34". Three states other than that
/// sentence have to render, and all three are states in which printing the
/// totals would mislead rather than inform:
///
/// * **The period has not started.** Every total is zero because nothing has
///   had the chance to happen. `reports.dart` names this [ReportHorizon.future]
///   precisely so a screen does not show "0 minutes" for next month.
/// * **Nothing has ever been synced.** The zeros are the app's reach, not the
///   child's practice.
/// * **There is no comparable previous period.** Rendered as no comparison,
///   with a line saying why — never as a fall from zero. See [BaselineGap].
class PeriodTotals extends StatelessWidget {
  const PeriodTotals({super.key, required this.report});

  final PeriodReport<Object> report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final range = _dayRange(report.firstDay, report.lastDay);

    if (report.horizon == ReportHorizon.future) {
      return _Panel(
        icon: Icons.calendar_today_outlined,
        title: range,
        child: Text(
          'This ${report.period.label} has not started yet.',
          style: theme.textTheme.bodyMedium,
        ),
      );
    }

    if (report.recordStartsOn == null) {
      return _Panel(
        icon: Icons.calendar_today_outlined,
        title: range,
        child: Text(
          'Nothing has been synced yet, so there is nothing to report.',
          style: theme.textTheme.bodyMedium,
        ),
      );
    }

    final summary = report.summary;
    final comparison = report.comparison;

    return _Panel(
      icon: Icons.calendar_today_outlined,
      title: range,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Total(
                  value: _minutesValue(summary.timeSpent),
                  unit: 'minutes',
                  comparison: switch (comparison) {
                    PeriodChange<Object>(:final previous) => _comparisonPhrase(
                      // Chosen from the two numbers *as printed* rather than
                      // from `timeSpentDelta`. Eighteen minutes thirty against
                      // eighteen minutes ten is a positive delta and renders as
                      // "18, up from 18", which reads as a bug in the app
                      // rather than as rounding. The word and the numbers
                      // beside it have to agree on screen.
                      now: summary.timeSpent.inMinutes,
                      before: previous.timeSpent.inMinutes,
                      beforePhrase: _minutesPhrase(previous.timeSpent),
                    ),
                    NoBaseline<Object>() => null,
                  },
                ),
              ),
              const SizedBox(width: Gap.inner),
              Expanded(
                child: _Total(
                  value: '${summary.questionsAttempted}',
                  unit: 'questions',
                  comparison: switch (comparison) {
                    PeriodChange<Object>(:final previous) => _comparisonPhrase(
                      now: summary.questionsAttempted,
                      before: previous.questionsAttempted,
                      beforePhrase: _plural(
                        previous.questionsAttempted,
                        'question',
                      ),
                    ),
                    NoBaseline<Object>() => null,
                  },
                ),
              ),
            ],
          ),
          // Named rather than swallowed. StudyGo's `elapsed_time_in_seconds`
          // is wall-clock with the exercise open, so an exercise abandoned
          // overnight arrives as a day of "practice"; layer 5 caps those, and
          // a total silently adjusted is a total a parent cannot reason
          // about. See `PeriodSummary.timeSpent`.
          if (summary.attemptsWithCappedTime > 0) ...[
            const SizedBox(height: Gap.inner),
            Text(
              summary.attemptsWithCappedTime == 1
                  ? 'One exercise was left open far longer than it was worked '
                      'on; its time is counted at a plausible maximum.'
                  : '${summary.attemptsWithCappedTime} exercises were left '
                      'open far longer than they were worked on; their time '
                      'is counted at a plausible maximum.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            switch (comparison) {
              PeriodChange<Object>() =>
                'Compared with '
                    '${_dayRange(comparison.previousFirstDay, comparison.previousLastDay)}.',
              NoBaseline<Object>(:final gap) => _noBaselineReason(
                gap,
                _dayRange(
                  comparison.previousFirstDay,
                  comparison.previousLastDay,
                ),
              ),
            },
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (report.horizon == ReportHorizon.inProgress)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'So far — this ${report.period.label} is not over.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One subject per row, and a slope chart of the ones that have two numbers.
///
/// The rows are the primary rendering and the chart is the summary of them,
/// not the other way round. That ordering is what keeps
/// [TrendNotEnoughData] visible: a subject that cannot be plotted still has a
/// row, with a hollow marker where a charted subject has its colour, and the
/// sentence says why there is no line rather than leaving a parent to infer it
/// from an absence.
class SubjectAccuracyTrends extends StatelessWidget {
  const SubjectAccuracyTrends({super.key, required this.trends});

  /// `StandingMetrics.accuracyTrends`, in the order layer 5 produced it —
  /// busiest subject first. The order is not re-derived here, and the colour
  /// a subject gets is its position in this list, so the legend and the chart
  /// cannot disagree.
  final List<SubjectTrend> trends;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (trends.isEmpty) {
      return _Panel(
        // A plotted line, not a target or a medal.
        icon: Icons.show_chart,
        title: 'Accuracy by subject',
        child: Text(
          'No subject has any practice on record yet.',
          style: theme.textTheme.bodyMedium,
        ),
      );
    }

    // A colour per subject, assigned before the chartable ones are separated
    // out so that a row's swatch and its line are the same hue whether or not
    // the subjects between them could be plotted.
    final palette = _subjectPaletteFor(theme.brightness);
    final colours = <int, Color>{
      for (var i = 0; i < trends.length; i++)
        trends[i].subjectId: palette[i % palette.length],
    };

    final bars = <LineChartBarData>[
      for (final trend in trends)
        if (_spotsFor(trend) case final spots when spots.isNotEmpty)
          LineChartBarData(
            spots: spots,
            color: colours[trend.subjectId],
            barWidth: 2.5,
            isCurved: false,
            isStrokeCapRound: true,
          ),
    ];

    // Every trend shares one window — they were all measured from the same
    // reference instant — so the first row's is the panel's.
    final window = trends.first.window;

    return _Panel(
      // A plotted line, not a target or a medal.
      icon: Icons.show_chart,
      title: 'Accuracy by subject',
      subtitle:
          '${trends.first.windowDays} days to '
          '${_dayLabel(window.recentEnd)}, against the '
          '${trends.first.windowDays} before',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (bars.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: SizedBox(
                height: 160,
                child: LineChart(_slopeChart(context, bars, window)),
              ),
            ),
          for (final trend in trends)
            _TrendRow(
              trend: trend,
              // Null for a subject with no line on the chart, which is what
              // draws the hollow marker. See [_SubjectSwatch].
              colour: _spotsFor(trend).isEmpty
                  ? null
                  : colours[trend.subjectId],
            ),
        ],
      ),
    );
  }

  /// Two x positions — 0 is the earlier stretch, 1 the recent one — with a
  /// little slack either side so that a dot at 0% or 100% is not half drawn
  /// off the edge of the plot.
  LineChartData _slopeChart(
    BuildContext context,
    List<LineChartBarData> bars,
    TrendWindow window,
  ) {
    final theme = Theme.of(context);
    final gridColour = theme.colorScheme.outlineVariant;
    final labelStyle = theme.textTheme.labelSmall;

    return LineChartData(
      minX: -0.12,
      maxX: 1.12,
      minY: 0,
      maxY: 1,
      lineBarsData: bars,
      // No tooltips. Every number in the chart is already written out in the
      // rows below it, and a tooltip is a second place for the same fact to be
      // wrong in.
      lineTouchData: const LineTouchData(enabled: false),
      borderData: FlBorderData(show: false),
      gridData: FlGridData(
        show: true,
        drawVerticalLine: false,
        horizontalInterval: 0.25,
        getDrawingHorizontalLine: (_) =>
            FlLine(color: gridColour, strokeWidth: 1),
      ),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            interval: 0.5,
            reservedSize: 40,
            getTitlesWidget: (value, meta) => SideTitleWidget(
              meta: meta,
              child: Text(_percent(value), style: labelStyle),
            ),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            interval: 1,
            reservedSize: 28,
            getTitlesWidget: (value, meta) {
              // fl_chart offers the axis *edges* as well as every interval
              // step, and the edges here are the slack added either side of
              // the plot. Labelling anything but the two real positions
              // therefore prints each stretch's dates twice, a few pixels
              // apart, which reads as four stretches rather than two.
              final label = switch (value) {
                _ when (value - 0).abs() < 0.001 => _dayRange(
                  window.previousStart,
                  window.previousEnd,
                ),
                _ when (value - 1).abs() < 0.001 => _dayRange(
                  window.recentStart,
                  window.recentEnd,
                ),
                _ => null,
              };
              if (label == null) return const SizedBox.shrink();
              return SideTitleWidget(
                meta: meta,
                child: Text(label, style: labelStyle),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The points a subject contributes to the chart, decided by its case.
///
/// A free function over the sealed type rather than a method on it, because
/// [SubjectTrend] lives in layer 5 and knows nothing about charts. The switch
/// is exhaustive, which is the point: a fourth case added to the metric would
/// fail to compile here rather than silently vanish from the chart.
List<FlSpot> _spotsFor(SubjectTrend trend) => switch (trend) {
  // Both accuracies are non-null by construction — `TrendSample.meets`
  // requires at least one question, and this case is only built when both
  // stretches met it. Read through a null check anyway rather than a `!`: a
  // widget should not be the place where an invariant is asserted, and the
  // check costs nothing.
  TrendComparison() => [
    if (trend.previous.accuracy case final previous?) FlSpot(0, previous),
    if (trend.recent.accuracy case final recent?) FlSpot(1, recent),
  ],
  // Deliberately only the recent point, even when `previous` has an accuracy
  // to offer. Layer 5 judged that earlier stretch too thin to compare against;
  // plotting it here would overrule that judgement in the one place nobody
  // would think to check.
  TrendBaseline() => [FlSpot(1, trend.accuracy)],
  // No line, no dot, no zero. The row below the chart carries this subject.
  TrendNotEnoughData() => const [],
};

/// One subject's line in the legend.
class _TrendRow extends StatelessWidget {
  const _TrendRow({required this.trend, required this.colour});

  final SubjectTrend trend;

  /// The subject's hue, or null when it has no line on the chart.
  final Color? colour;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = _trendDetail(trend);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 4, right: 10),
            child: _SubjectSwatch(colour: colour),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(trend.subjectName, style: theme.textTheme.titleSmall),
                Text(_trendHeadline(trend), style: theme.textTheme.bodyMedium),
                if (detail != null)
                  Text(
                    detail,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A filled disc for a charted subject, a hollow ring for one without a line.
///
/// The hollow ring is not decoration. It is the second half of "never silently
/// omitted": the row is present, and its marker says at a glance that there is
/// nothing on the chart to look for.
class _SubjectSwatch extends StatelessWidget {
  const _SubjectSwatch({required this.colour});

  final Color? colour;

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.outline;
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colour,
        border: colour == null ? Border.all(color: outline, width: 1.5) : null,
      ),
    );
  }
}

/// What a subject's row says, one sentence per case of [SubjectTrend].
String _trendHeadline(SubjectTrend trend) => switch (trend) {
  TrendComparison() =>
    '${_sampleSentence(trend.recent)}, '
        '${switch (trend.direction) {
          TrendDirection.improving => 'up from',
          TrendDirection.declining => 'down from',
          // Not "the same as". `TrendComparison.direction` answers steady when
          // the move is inside the noise band its own sample sizes imply, which
          // is a statement about how much evidence there is and not a claim
          // that nothing moved. "Against" states both numbers and asserts
          // nothing about the gap between them; the detail line below explains
          // why no direction is given.
          TrendDirection.steady => 'against',
        }} '
        '${_sampleSentence(trend.previous)}',
  TrendBaseline() =>
    '${_percent(trend.accuracy)} of '
        '${_plural(trend.recent.questionsAttempted, 'question')}',
  // The words the plan asks for, verbatim. There is no accuracy on this type
  // to print instead, by design.
  TrendNotEnoughData() => 'Not enough practice to say.',
};

/// The muted second line, or null when the headline says everything.
String? _trendDetail(SubjectTrend trend) => switch (trend) {
  TrendComparison(direction: TrendDirection.steady) =>
    'No clear direction at this much practice.',
  TrendComparison() => null,
  TrendBaseline() =>
    trend.noPreviousPractice
        ? 'No practice at all in '
              '${_dayRange(trend.window.previousStart, trend.window.previousEnd)} '
              'to compare with.'
        : 'Too little practice in '
              '${_dayRange(trend.window.previousStart, trend.window.previousEnd)} '
              'to compare with.',
  // Counts only — never a percentage, and never the minimums the engine was
  // called with, which the trend does not carry and this file must not guess.
  TrendNotEnoughData() =>
    trend.noRecentPractice
        ? 'No practice in the ${trend.windowDays} days to '
              '${_dayLabel(trend.window.recentEnd)}.'
        : '${_plural(trend.recent.attemptCount, 'attempt')} over '
              '${_plural(trend.recent.questionsAttempted, 'question')} '
              'in the ${trend.windowDays} days to '
              '${_dayLabel(trend.window.recentEnd)}.',
};

/// "68% of 25 questions", for one stretch of a trend.
///
/// Total rather than nullable. Both cases that call it are constructed from
/// samples that have an accuracy, and a function that cannot return null is a
/// function whose caller cannot print a placeholder by accident.
String _sampleSentence(TrendSample sample) {
  final accuracy = sample.accuracy;
  if (accuracy == null) return 'no questions attempted';
  return '${_percent(accuracy)} of '
      '${_plural(sample.questionsAttempted, 'question')}';
}

/// Why there is no comparison, in the parent's terms rather than the type's.
///
/// One sentence per [BaselineGap], because the three invite different actions:
/// press Sync, come back later, or accept that the app was not watching yet.
String _noBaselineReason(BaselineGap gap, String previousRange) =>
    switch (gap) {
      BaselineGap.noRecord =>
        'Nothing has been synced yet, so there is nothing to compare with.',
      BaselineGap.stillRunning =>
        '$previousRange has not happened yet, so there is nothing to '
            'compare with.',
      BaselineGap.recordBeginsLater =>
        'This app has no record reaching back to $previousRange, so there '
            'is nothing to compare with.',
    };

/// "down from 34 minutes", or null when there is nothing to compare against.
///
/// [now] and [before] are the values *as they will be printed*; see the call
/// site for why the word is chosen from those rather than from the exact delta
/// the report carries.
String _comparisonPhrase({
  required int now,
  required int before,
  required String beforePhrase,
}) {
  if (now > before) return 'up from $beforePhrase';
  if (now < before) return 'down from $beforePhrase';
  return 'the same as $beforePhrase';
}

/// One large number and its unit, with the previous period beneath it.
class _Total extends StatelessWidget {
  const _Total({
    required this.value,
    required this.unit,
    required this.comparison,
  });

  final String value;
  final String unit;

  /// Null renders nothing at all — the [NoBaseline] case. An empty string or a
  /// dash would still occupy the line and invite the reader to wonder what was
  /// missing.
  final String? comparison;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final comparison = this.comparison;

    // A tile rather than two loose lines. Unanchored, the numeral and its
    // unit drifted apart as the column widened — on a laptop the "4" and the
    // "3" sat a third of the screen from each other and stopped reading as
    // one row of measurements. A surface gives the pair an edge to belong to
    // and fixes the relationship at any width.
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.section,
        vertical: Gap.inner + Gap.tight,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: theme.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w500,
              height: 1.1,
            ),
          ),
          Text(
            unit,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (comparison != null) ...[
            const SizedBox(height: Gap.tight),
            Text(
              comparison,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A titled panel, matching the weak-spots and lessons cards.
///
/// Previously a bare `Column`, which left the top half of the dashboard as
/// unbounded text while the bottom half sat in cards. Two grouping languages
/// on one screen is worse than either alone: the reader spends attention
/// working out whether the difference means anything. It does not.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.child,
  });

  /// Neutral by policy — see `_SectionCard.icon` in focus.dart. Nothing that
  /// congratulates and nothing that alarms.
  final IconData icon;

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = this.subtitle;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Gap.section),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon,
                    size: 18, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: Gap.inner),
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            if (subtitle != null) ...[
              const SizedBox(height: Gap.tight),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: Gap.section),
            child,
          ],
        ),
      ),
    );
  }
}

/// Hues for subject identity, in the order subjects arrive.
///
/// **Validated, not chosen by eye.** The previous palette avoided red and
/// green on the reasoning that a red line reads as a verdict — sound
/// intent, but the result failed three of the six checks a categorical
/// palette has to pass: three hues were below the chroma floor and read as
/// grey, the purple and blue were ΔE 2.4 apart under protanopia, and the
/// worst adjacent pair was ΔE 8.3 even with normal colour vision. None of
/// that is visible to someone looking at the screen and judging.
///
/// These are the Okabe–Ito hues, designed for colour-vision deficiency,
/// ordered so the closest pair is not adjacent. Verified with the
/// validator: lightness band, chroma floor, CVD separation (worst adjacent
/// ΔE 9.6, deuteranopia), normal-vision floor and contrast all pass, in
/// light and dark.
///
/// **On the red/green worry, which was right about the wrong thing.** The
/// danger is colour *encoding direction* — a line turning green because a
/// number rose. That is still forbidden here: colour marks which subject a
/// row belongs to and nothing else, the order is fixed so a subject keeps
/// its hue as others come and go, and direction is stated in words where it
/// can be qualified. A palette containing a green is not a verdict; a green
/// that appears when things improve is.
///
/// Past six the order repeats, which the checks do not cover and the design
/// makes safe: the subject's name is written beside every swatch, so colour
/// is never the only thing carrying the distinction.
const _subjectPaletteLight = <Color>[
  Color(0xFF0072B2), // blue
  Color(0xFFE69F00), // amber
  Color(0xFF009E73), // green
  Color(0xFFD55E00), // vermillion
  Color(0xFF56B4E9), // sky
  Color(0xFFCC79A7), // pink
];

/// The same hues, re-stepped for a dark surface.
///
/// **Not the light palette flipped or dimmed.** Run against `#1a1a19`, three
/// of the light steps sit above the dark lightness band — amber at 0.753,
/// sky at 0.735, pink at 0.679, where the band tops out at 0.67 — and glare
/// off a dark ground. These are the same hues stepped down until all six land
/// inside the band, then re-validated: CVD separation, normal-vision floor
/// and contrast all pass against the dark surface, worst adjacent ΔE 8.9
/// under protanopia.
///
/// Blue, green and vermillion are unchanged because they already passed; only
/// the three that failed moved. Re-stepping a hue that was fine would drift
/// the two palettes apart for no reason.
const _subjectPaletteDark = <Color>[
  Color(0xFF0072B2), // blue, unchanged
  Color(0xFFC08400), // amber, stepped down from E69F00
  Color(0xFF009E73), // green, unchanged
  Color(0xFFD55E00), // vermillion, unchanged
  Color(0xFF3D9AD1), // sky, stepped down from 56B4E9
  Color(0xFFB86A93), // pink, stepped down from CC79A7
];

/// The palette for [brightness].
List<Color> _subjectPaletteFor(Brightness brightness) =>
    brightness == Brightness.dark
        ? _subjectPaletteDark
        : _subjectPaletteLight;

/// A fraction as whole percent. Display rounding, which `metric_types.dart`
/// and `trend_types.dart` both decline to do and leave to this layer.
String _percent(double fraction) => '${(fraction * 100).round()}%';

/// The big number on a minutes tile.
///
/// `<1` rather than `0` for a real but very short session: a zero beside the
/// word "minutes" says he did not practise, which is the one question this
/// dashboard exists to answer and the worst one to answer wrongly.
String _minutesValue(Duration spent) {
  if (spent > Duration.zero && spent.inMinutes == 0) return '<1';
  return '${spent.inMinutes}';
}

/// The same duration inside a sentence: "34 minutes", "1 minute", "no time".
String _minutesPhrase(Duration spent) {
  if (spent <= Duration.zero) return 'no time at all';
  if (spent.inMinutes == 0) return 'under a minute';
  return _plural(spent.inMinutes, 'minute');
}

/// "1 question" / "12 questions". English only; the app has no locale yet and
/// inventing one here would be a decision made in the wrong file.
String _plural(int count, String noun) =>
    count == 1 ? '1 $noun' : '$count ${noun}s';

/// "25 Aug", "1–28 Jul", "29 Jul – 25 Aug", "29 Dec 2025 – 4 Jan 2026".
///
/// Ranges are inclusive at both ends, as every day pair in `reports.dart` and
/// `trend_types.dart` is. The year appears only when the two ends disagree
/// about it, because a report a parent opens is nearly always about this year
/// and repeating it is noise.
String _dayRange(CalendarDay first, CalendarDay last) {
  if (first == last) return _dayLabel(first);
  if (first.year != last.year) {
    return '${_dayLabel(first, withYear: true)} – '
        '${_dayLabel(last, withYear: true)}';
  }
  if (first.month == last.month) return '${first.day}–${_dayLabel(last)}';
  return '${_dayLabel(first)} – ${_dayLabel(last)}';
}

/// "25 Aug", or "25 Aug 2026" when the year is not obvious from context.
String _dayLabel(CalendarDay day, {bool withYear = false}) {
  final label = '${day.day} ${_monthNames[day.month - 1]}';
  return withYear ? '$label ${day.year}' : label;
}

const _monthNames = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
