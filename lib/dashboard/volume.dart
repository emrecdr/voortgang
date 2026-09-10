import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../metrics/metric_types.dart';
import '../metrics/time_buckets.dart';
import 'theme.dart';
import 'trends.dart' show volumeHue;

/// How much practice there was, week by week.
///
/// Answers the one question the accuracy panel cannot: *is he doing more or
/// less than last month?* Accuracy says how well the practice went and is
/// silent about whether there was any.
///
/// **Two charts, not two lines on one.** Minutes and questions are different
/// scales, and putting them on one plot needs a second y-axis — which is the
/// most reliable way to make a chart say something untrue, because the
/// crossing point where one series appears to overtake the other is an
/// artefact of where the axes were pinned. Two stacked plots sharing an x
/// position let the same week be read in both without either scale lying
/// about the other.
///
/// **No tooltips**, following `trends.dart`: every value a bar carries is a
/// number the rest of the dashboard already writes out, and a tooltip is a
/// second place for the same fact to be wrong in.
///
/// Colour marks nothing here. There is one series per chart, so the hue is not
/// carrying identity and the title does the naming — which is why both plots
/// use the same one rather than being told apart by colour they do not need.
class VolumeSection extends StatelessWidget {
  const VolumeSection({super.key, required this.weeks});

  /// One entry per ISO week that has practice in it, in any order.
  ///
  /// Sparse, as `MetricsEngine.weeklySummaries` returns it. The gaps are
  /// filled in here rather than there for the reason that method documents:
  /// the metrics layer does not know what range the caller means, and a week
  /// missing from the map is "no practice" only once somebody has decided
  /// where the series starts.
  final Map<IsoWeek, WeeklySummary> weeks;

  /// The least that can show a shape rather than a number.
  static const int minimumWeeks = 2;

  /// The most weeks drawn, oldest trimmed away.
  ///
  /// **Half a year, because the series is otherwise unbounded.** [weeks] is
  /// every ISO week the store has ever recorded, growing by about 52 a year,
  /// and [_dense] fills every gap between the first and the last — so a single
  /// stray attempt from before regular practice began synthesises the whole
  /// intervening span, and each of those weeks is a bar object, three list
  /// walks and an entry in the semantic label.
  ///
  /// 26 answers the question this panel exists to ask — *is he doing more or
  /// less than last month?* — with months to spare, and it is the older end
  /// that goes, because that is the end nobody is asking about. At 6 logical
  /// pixels a bar it also stays legible on a 320dp phone, which a third year
  /// of history would not.
  static const int maximumWeeks = 26;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final series = _dense(weeks);

    // One card, two possible bodies. The title and subtitle were written
    // twice, once per branch, which is two places for the same heading to be
    // changed in and one of them to be missed.
    return _Card(
      title: l.practiceOverTime,
      subtitle: l.practiceOverTimeSubtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: series.length < minimumWeeks
            ? [
                Text(l.notEnoughWeeks, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 2),
                Text(
                  l.notEnoughWeeksDetail,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ]
            : [
                _Plot(
                  label: l.volumeMinutes,
                  values: [
                    for (final week in series)
                      week.timeSpent.inMinutes.toDouble(),
                  ],
                ),
                const SizedBox(height: Gap.inner),
                _Plot(
                  label: l.volumeQuestions,
                  values: [
                    for (final week in series)
                      week.questionsAttempted.toDouble(),
                  ],
                ),
              ],
      ),
    );
  }

  /// [weeks] with the gaps filled, oldest first.
  ///
  /// A week with no practice is a real zero and has to occupy a slot: dropping
  /// it would put a quiet fortnight and a busy one side by side and call the
  /// gap continuous, which is the one thing a bar-per-week chart must not do.
  ///
  /// Summaries rather than week/summary pairs: the week is needed in here, to
  /// build the empty one, and by nothing outside. Returning it anyway made
  /// every reader write `.$2` and read as though the key mattered.
  static List<WeeklySummary> _dense(Map<IsoWeek, WeeklySummary> weeks) {
    if (weeks.isEmpty) return const [];
    final present = weeks.keys.toList()..sort();
    final last = present.last;
    // Windowed from the recent end. Trimming the oldest rather than the
    // newest is the only choice that keeps answering the panel's question:
    // the weeks a parent is comparing against are the ones just behind them.
    final earliest = last.addWeeks(1 - maximumWeeks);
    var first = present.first;
    if (first.compareTo(earliest) < 0) first = earliest;

    final out = <WeeklySummary>[];
    for (var week = first;
        week.compareTo(last) <= 0;
        week = week.addWeeks(1)) {
      out.add(weeks[week] ?? PeriodSummary.empty(week));
    }
    return out;
  }
}

/// One measure, as bars.
class _Plot extends StatelessWidget {
  const _Plot({required this.label, required this.values});

  final String label;
  final List<double> values;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hue = volumeHue(theme.brightness);
    // A ceiling with headroom, so the tallest bar does not touch the top and
    // read as clipped. Never zero: an all-quiet range would divide by it.
    final peak = values.fold<double>(0, (a, b) => b > a ? b : a);
    final ceiling = peak <= 0 ? 1.0 : peak * 1.15;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: Gap.tight),
        SizedBox(
          height: 64,
          child: Semantics(
            // One label for the plot rather than a node per bar, the same
            // trade the week strip in `header.dart` makes: a screen reader
            // working through twenty bars delivers nothing the sentence
            // below does not.
            container: true,
            excludeSemantics: true,
            label: '$label: ${values.map((v) => v.round()).join(', ')}',
            child: BarChart(
              BarChartData(
                maxY: ceiling,
                minY: 0,
                // No tooltips, for the reason `trends.dart` gives.
                barTouchData: BarTouchData(enabled: false),
                borderData: FlBorderData(show: false),
                gridData: const FlGridData(show: false),
                titlesData: const FlTitlesData(show: false),
                barGroups: [
                  for (var i = 0; i < values.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: values[i],
                          color: hue,
                          width: 6,
                          // Rounded at the top and square on the baseline: a
                          // bar is anchored to zero, and rounding that end
                          // would lift it off its own axis.
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(3),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The panel shell, matching the other cards on this screen.
class _Card extends StatelessWidget {
  const _Card({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(Gap.section),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PanelTitle(icon: Icons.bar_chart, title: title),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: Gap.inner + Gap.tight),
            child,
          ],
        ),
      ),
    );
  }
}
