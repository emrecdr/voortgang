import 'package:flutter/material.dart';

import '../export/export_service.dart';
import '../format/copy.dart';
import '../l10n/app_localizations.dart';
import '../metrics/metric_types.dart';
import '../metrics/time_buckets.dart';
import '../metrics/trend_types.dart';
import 'theme.dart';

/// The week in a few sentences, and a way to send them.
///
/// **The value here is the sending, not the saying.** Every number in it is
/// already on the screen somewhere: the header counts the days, the trends
/// panel has the minutes, the focus panel ranks the topics. What a parent
/// cannot do is put those into a message to a teacher or to the other parent
/// without retyping them — which is exactly what the export's CSV and PDF are
/// wrong for. Those are for a spreadsheet, not for a sentence on a Sunday
/// evening.
///
/// Shown on the Week view only, and it describes **the week the cursor is
/// on**, not necessarily this one. The header's own strip is always the
/// current week and answers a different question; a block on a screen showing
/// August that talked about September would be worse than no block at all.
///
/// No notification and no scheduled mail. The parent opens the app, which is
/// this project's stance everywhere else and the reason `PracticeGoal`
/// refuses to nag.
class WeekSummaryCard extends StatelessWidget {
  const WeekSummaryCard({
    super.key,
    required this.week,
    required this.timeSpent,
    this.weakest,
    this.lastChecked,
    this.service,
  });

  final PracticeWeek week;
  final Duration timeSpent;

  /// The highest-ranked weak spot, or null when there is none.
  ///
  /// Chosen by `StandingMetrics.weakSpots`, which the focus panel already
  /// ranks and renders — so the topic named here is the one the app was
  /// already pointing at rather than a second opinion computed for one
  /// paragraph.
  final TopicWeakSpot? weakest;

  /// The day practice was last looked for on. See [asFarAsChecked].
  final CalendarDay? lastChecked;

  /// Overridable so a test needs no share plugin.
  final ExportService? service;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final lines = weekParagraph(
      l,
      week: week,
      timeSpent: timeSpent,
      weakest: weakest,
      lastChecked: lastChecked,
    );

    // A plain card rather than `focus.dart`'s `_SectionCard`, which is private
    // to that file and shaped around empty states and a "showing 5 of 12"
    // line that this has neither of.
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Gap.section),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    // "so far" only while the week is still running, the same
                    // distinction `practiceWeekSummary` draws in the sentence
                    // below — once the week has ended "this week so far"
                    // implies days that are no longer coming.
                    week.over ? l.weekWhole : l.weekSoFar,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => (service ?? ExportService())
                      .shareText(lines.join('\n'), subject: l.shareSubject),
                  icon: const Icon(Icons.ios_share, size: 18),
                  label: Text(l.shareThisWeek),
                ),
              ],
            ),
            const SizedBox(height: Gap.tight),
            // The same list, in the same order, as the text that gets shared.
            // Built from one call so the two cannot drift into disagreeing
            // about what the week was.
            for (final line in lines) ...[
              Text(line, style: theme.textTheme.bodyMedium),
              const SizedBox(height: Gap.tight),
            ],
          ],
        ),
      ),
    );
  }
}
