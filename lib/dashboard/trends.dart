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

import '../format/copy.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';

import '../metrics/metric_types.dart';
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
    this.onSeeDetail,
    this.onStep,
    this.canGoForward = false,
    this.onToday,
    this.lead,
  });

  /// The report to render. Typed at `Object` so that a day, a week and a month
  /// report all fit — the bucket's own type is never read on this screen, only
  /// [PeriodReport.firstDay] and [PeriodReport.lastDay], which every bucket
  /// carries for exactly this reason.
  final PeriodReport<Object> report;

  /// Called with the period the user tapped. The parent re-runs the engine.
  final ValueChanged<ReportPeriod> onPeriodChanged;

  /// Opens the exercise-by-exercise view of the period on screen.
  ///
  /// Null hides the row rather than showing a dead one. It belongs here rather
  /// than on the header because the header deliberately answers "did he
  /// practise *today*" whatever the cursor is on, and the thing a reader wants
  /// to open is the period they are looking at.
  final VoidCallback? onSeeDetail;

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

  /// Drawn first under the controls, as the start of the period's content —
  /// the week card, when the period is a week.
  ///
  /// Here rather than above this section, where it was: inserted above the
  /// switcher, pressing Week moved the button just pressed about 166dp down
  /// the screen, and every step to another week kept the card above the
  /// arrows driving it.
  final Widget? lead;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // A [Wrap] rather than a [Row], because on a narrow phone these do not
      // fit on one line and the Row silently clipped the forward arrow.
      //
      // The switcher is a `SegmentedButton` carrying three words — 194 logical
      // pixels in English, 202 in Dutch — and cannot shrink; the two arrows
      // are 48 each because [minimumTapTarget] says so and there is a test
      // that agrees. That needs 290, and a 320-wide phone offers 288 inside
      // the list's padding.
      //
      // Measured against the real Roboto, which matters more than it sounds:
      // the same sweep under `flutter test`'s default font put the switcher at
      // 283 and the threshold at 402, because every glyph there is a filled
      // box wider than the letter it stands for. **The first version of this
      // comment quoted those numbers as if they described a phone.** They
      // describe a test harness. With fonts loaded, the honest figures are:
      //
      //     320 wide   overflowed by 2.8 at 1.0x, 32 at 1.3x, 100 at 2.0x
      //     360 and up clean at every scale up to 2.0x
      //
      // Nothing caught it. The goldens render this widget with `onStep` null —
      // no arrows, and the arrows are the whole problem — so the one harness
      // that draws pixels was drawing a variant the app never shows.
      // `accessibility_test.dart` omitted `onStep` too, *and* pumps at 420.
      // The widget tests pass `onStep` and never asked about overflow.
      //
      // Falling to a second line rather than shrinking is what keeps the tap
      // targets: given room the arrows sit hard right exactly where the
      // `Spacer` put them, and without it they take their own line at full
      // size.
      //
      // **[OverflowBar] and not [Wrap], which was the first fix and was
      // wrong.** `DashboardScreen` puts the wide layout inside an
      // [IntrinsicHeight] (`dashboard_screen.dart`), and asking a `Wrap` for
      // an intrinsic height makes it dry-lay-out its children —
      // `SegmentedButton`'s render object reads `constraints` in
      // `computeDryLayout` and throws *A RenderObject does not have any
      // constraints before it has been laid out*. A plain `Row` never asked,
      // which is why the original survived there. So the `Wrap` fixed a
      // clipped arrow on a 320-wide phone by breaking every Mac.
      //
      // The laptop golden caught it, which is the whole argument for having
      // one. `OverflowBar` is Material's widget for this exact shape and
      // implements the intrinsics, so it holds inside `IntrinsicHeight`;
      // verified at 320, 390 and 900, with and without one.
      //
      // Stacked, the arrows sit left, under the switcher rather than across
      // the screen from it. Deliberate: wrapped, they are no longer opposite
      // anything, and a control that moves the switcher belongs beside it.
      OverflowBar(
        alignment: MainAxisAlignment.spaceBetween,
        overflowAlignment: OverflowBarAlignment.start,
        overflowSpacing: Gap.tight,
        children: [
          PeriodSwitcher(period: report.period, onChanged: onPeriodChanged),
          if (onStep != null)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: l.previousPeriod(periodName(l, report.period)),
                  onPressed: () => onStep!(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  tooltip: l.nextPeriod(periodName(l, report.period)),
                  onPressed: canGoForward ? () => onStep!(1) : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
        ],
      ),
      if (onToday != null) ...[
        const SizedBox(height: Gap.tight),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: onToday,
            icon: const Icon(Icons.today, size: 18),
            label: Text(l.backToThisPeriod(periodName(l, report.period))),
          ),
        ),
      ],
      const SizedBox(height: Gap.section),
      if (lead case final card?) ...[
        card,
        const SizedBox(height: Gap.inner),
      ],
      PeriodTotals(report: report, onSeeDetail: onSeeDetail),
      // One step, matching the gap between every other pair of panels. The
      // 24 here and the 16 above were the only two spacings on the screen
      // that agreed with nothing else.
      const SizedBox(height: Gap.inner),
      SubjectAccuracyTrends(
        trends: report.standing.accuracyTrends,
        anyPractice:
            report.standing.streak.computed.lastPractisedDay != null,
      ),
    ],
  );
  }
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
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return SegmentedButton<ReportPeriod>(
    // `ReportPeriod.label` is documented as a debug label rather than a
    // display string, and it stays English so an export filename does not
    // change with the reader's language. The visible words come from the
    // bundle, which is also why this list is no longer const.
    segments: [
      ButtonSegment(value: ReportPeriod.day, label: Text(l.tabDay)),
      ButtonSegment(value: ReportPeriod.week, label: Text(l.tabWeek)),
      ButtonSegment(value: ReportPeriod.month, label: Text(l.tabMonth)),
    ],
    selected: {period},
    showSelectedIcon: false,
    onSelectionChanged: (selection) => onChanged(selection.first),
  );
  }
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
  const PeriodTotals({super.key, required this.report, this.onSeeDetail});

  final PeriodReport<Object> report;

  /// Opens the exercise-by-exercise view of this period. See
  /// [TrendsSection.onSeeDetail].
  final VoidCallback? onSeeDetail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context)!;
    final range =
        dayRange(l, report.firstDay, report.lastDay, relativeTo: report.referenceDay);

    if (report.horizon == ReportHorizon.future) {
      return _Panel(
        icon: Icons.calendar_today_outlined,
        title: range,
        child: Text(
          l.periodNotStarted(periodName(l, report.period)),
          style: theme.textTheme.bodyMedium,
        ),
      );
    }

    if (report.recordStartsOn == null) {
      return _Panel(
        icon: Icons.calendar_today_outlined,
        title: range,
        child: Text(
          l.nothingToReport,
          style: theme.textTheme.bodyMedium,
        ),
      );
    }

    final summary = report.summary;
    final comparison = report.comparison;
    final running =
        report.horizon == ReportHorizon.inProgress ? report.period : null;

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
                  unit: l.unitMinutes,
                  comparison: switch (comparison) {
                    PeriodChange<Object>(:final previous) => comparisonPhrase(l, // Minutes as printed, not `timeSpentDelta` — see
                      // [comparisonPhrase] for why the rounded figures are
                      // the ones that pick the word.
                      now: summary.timeSpent.inMinutes,
                      before: previous.timeSpent.inMinutes,
                      beforePhrase: minutesPhrase(l, previous.timeSpent),
                      running: running,
                    ),
                    NoBaseline<Object>() => null,
                  },
                ),
              ),
              const SizedBox(width: Gap.inner),
              Expanded(
                child: _Total(
                  value: '${summary.questionsAttempted}',
                  unit: l.unitQuestions,
                  comparison: switch (comparison) {
                    PeriodChange<Object>(:final previous) => comparisonPhrase(l, now: summary.questionsAttempted,
                      before: previous.questionsAttempted,
                      beforePhrase: counted(
                        l,
                        previous.questionsAttempted,
                        CountedNoun.question,
                      ),
                      running: running,
                    ),
                    NoBaseline<Object>() => null,
                  },
                ),
              ),
            ],
          ),
          // How well, beside how much: the header's own line for the period.
          if (answersLine(l, summary) case final line?) ...[
            const SizedBox(height: Gap.inner),
            Text(line, style: theme.textTheme.bodyMedium),
          ],
          // Named rather than swallowed. StudyGo's `elapsed_time_in_seconds`
          // is wall-clock with the exercise open, so an exercise abandoned
          // overnight arrives as a day of "practice"; layer 5 caps those, and
          // a total silently adjusted is a total a parent cannot reason
          // about. See `PeriodSummary.timeSpent`.
          if (summary.attemptsWithCappedTime > 0) ...[
            const SizedBox(height: Gap.inner),
            Text(
              cappedTimeNote(l, summary.attemptsWithCappedTime)!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            switch (comparison) {
              PeriodChange<Object>() =>
                l.comparedWith(dayRange(l, comparison.previousFirstDay,
                    comparison.previousLastDay,
                    relativeTo: report.referenceDay)),
              NoBaseline<Object>(:final gap) => noBaselineReason(l, gap,
                dayRange(
                  l,
                  comparison.previousFirstDay,
                  comparison.previousLastDay,
                  relativeTo: report.referenceDay,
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
                l.periodNotOver(periodName(l, report.period)),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (practisedDrillDown(l, summary, onSeeDetail) case final row?) ...[
            const SizedBox(height: Gap.inner),
            row,
          ],
        ],
      ),
    );
  }
}

/// The way into what [summary] counted, or null when it counted nothing or
/// there is nowhere to go.
///
/// Hidden when there is nothing to open. A row promising detail that turns
/// out to be an empty screen is worse than no row: it reads as the app having
/// lost the data rather than as there being none. One function for the
/// period card and the header's today, which said the same sentence under the
/// same rule as two copies.
Widget? practisedDrillDown(
  AppLocalizations l,
  PeriodSummary<Object> summary,
  VoidCallback? onTap,
) =>
    onTap == null || summary.attemptCount == 0
        ? null
        : DrillDownRow(
            onTap: onTap,
            label: l.whatHePractised(
              exercisesAcross(
                l,
                exercises: summary.attemptCount,
                topics: summary.topicsPractised,
              ),
            ),
          );

/// One subject per row, and a slope chart of the ones that have two numbers.
///
/// The rows are the primary rendering and the chart is the summary of them,
/// not the other way round. That ordering is what keeps
/// [TrendNotEnoughData] visible: a subject that cannot be plotted still has a
/// row, with a hollow marker where a charted subject has its colour, and the
/// sentence says why there is no line rather than leaving a parent to infer it
/// from an absence.
class SubjectAccuracyTrends extends StatelessWidget {
  const SubjectAccuracyTrends(
      {super.key, required this.trends, this.anyPractice = false});

  /// Whether there is practice on record at all. Without a single subject in
  /// [trends], this is what tells "never" from "not lately".
  final bool anyPractice;

  /// `StandingMetrics.accuracyTrends`, in the order layer 5 produced it —
  /// busiest subject first. The order is not re-derived here, and the colour
  /// a subject gets is its position in this list, so the legend and the chart
  /// cannot disagree.
  final List<SubjectTrend> trends;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context)!;

    if (trends.isEmpty) {
      return _Panel(
        // A plotted line, not a target or a medal.
        icon: Icons.show_chart,
        title: l.accuracyBySubject,
        child: Text(
          noSubjectPracticeLine(l, anyPractice: anyPractice),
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
      title: l.accuracyBySubject,
      subtitle: l.trendWindow(
        trends.first.windowDays,
        dayLabel(l, window.recentEnd, relativeTo: window.recentEnd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Hidden from a screen reader, because the rows below already say
          // everything it could.
          //
          // **This is a deletion, not a label, and that is the point.** The
          // obvious accessibility fix here is a `semanticLabel` describing the
          // chart — and it would make things worse, because the chart carries
          // no fact the rows do not. A reader already hears "Biologie, 40% of
          // 30 questions, down from 80% of 30 questions", which states the
          // direction a line can only imply.
          //
          // What the chart contributed instead was five orphan fragments —
          // "1–28 Jul", "29 Jul – 25 Aug", "0%", "50%", "100%" — announced
          // between the panel's subtitle and its first subject. `fl_chart`
          // draws axis titles as real `Text`, so they are read as if they were
          // content. The window is already in the subtitle and the percentages
          // are scale, so all five are noise standing between a reader and the
          // numbers.
          //
          // Verified by walking the semantics tree rather than assumed; the
          // test beside it walks the same tree.
          if (bars.isNotEmpty)
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: SizedBox(
                  height: 160,
                  child: LineChart(_slopeChart(context, bars, window)),
                ),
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

  /// Between a label on the scale and the plot.
  static const double _labelGap = 8;

  /// Two x positions — 0 is the earlier stretch, 1 the recent one — with a
  /// little slack either side so that a dot at 0% or 100% is not half drawn
  /// off the edge of the plot.
  LineChartData _slopeChart(
    BuildContext context,
    List<LineChartBarData> bars,
    TrendWindow window,
  ) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context)!;
    final gridColour = theme.colorScheme.outlineVariant;
    final labelStyle = theme.textTheme.labelSmall;
    // Measured, since the room it takes depends on the device's font as much
    // as on the size of the text.
    final widest = TextPainter(
      text: TextSpan(text: percent(1), style: labelStyle),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final scaleWidth = widest.width.ceilToDouble() + 2 * _labelGap;
    widest.dispose();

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
            reservedSize: scaleWidth,
            getTitlesWidget: (value, meta) => SideTitleWidget(
              meta: meta,
              space: _labelGap,
              child: Text(percent(value), style: labelStyle),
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
                _ when (value - 0).abs() < 0.001 => dayRange(
                    l,
                  window.previousStart,
                  window.previousEnd,
                  relativeTo: window.recentEnd,
                ),
                _ when (value - 1).abs() < 0.001 => dayRange(
                    l,
                  window.recentStart,
                  window.recentEnd,
                  relativeTo: window.recentEnd,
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
    final l = AppLocalizations.of(context)!;
    final detail = trendDetail(l, trend, relativeTo: trend.window.recentEnd);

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
                Text(trendHeadline(l, trend), style: theme.textTheme.bodyMedium),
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
            PanelTitle(icon: icon, title: title),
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

/// The hue a single-series magnitude chart uses.
///
/// Index 0 of the same validated palette, exposed so `volume.dart` does not
/// carry a second copy of a colour that took a lightness band and a CVD check
/// to choose. It marks nothing — one series per plot means the title does the
/// naming — so any of the six would do, and taking the first keeps the two
/// files from drifting to different blues.
Color volumeHue(Brightness brightness) => _subjectPaletteFor(brightness).first;

/// The palette for [brightness].
List<Color> _subjectPaletteFor(Brightness brightness) =>
    brightness == Brightness.dark
        ? _subjectPaletteDark
        : _subjectPaletteLight;
/// The big number on a minutes tile.
///
/// `<1` rather than `0` for a real but very short session: a zero beside the
/// word "minutes" says he did not practise, which is the one question this
/// dashboard exists to answer and the worst one to answer wrongly.
String _minutesValue(Duration spent) {
  if (spent > Duration.zero && spent.inMinutes == 0) return '<1';
  return '${spent.inMinutes}';
}



