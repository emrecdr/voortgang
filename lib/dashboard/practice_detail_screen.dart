import 'package:flutter/material.dart';

import '../format/copy.dart';
import '../metrics/practice_detail.dart';
import '../metrics/time_buckets.dart';
import 'questions_screen.dart';
import 'theme.dart';

/// What was actually done, exercise by exercise.
///
/// The screen behind every total on the dashboard. The three panels there
/// answer "how much" and "how well"; the question they raise and cannot answer
/// is "doing what?" — which is the one a parent asks the moment a number looks
/// wrong, and the one this screen exists for.
///
/// A separate screen rather than a fourth panel. A day with a real evening of
/// practice in it runs to a dozen rows, and a panel that long pushes weak
/// spots and upcoming lessons off the bottom of a phone — trading the summary
/// the dashboard is for against detail almost nobody needs on first look.
///
/// Renders only. Every number here is a field on a [TopicSession] that layer 5
/// computed, including the capping, so this screen cannot disagree with the
/// total it was opened from.
class PracticeDetailScreen extends StatelessWidget {
  const PracticeDetailScreen({
    super.key,
    required this.title,
    required this.sessions,
    required this.buckets,
  });

  /// What the period is called, in the words the dashboard used for it.
  ///
  /// Passed in rather than derived, so the screen the user arrived from and
  /// the screen they arrive at cannot name the same period two ways.
  final String title;

  /// Most recently practised topic first — see `MetricsEngine.practiceBreakdown`.
  final List<TopicSession> sessions;

  /// For turning an instant into the wall clock a household reads. The screen
  /// never calls `toLocal()`: the zone is the engine's and travels with it.
  final TimeBuckets buckets;

  /// How many topics may all stand open before the screen starts folding them.
  ///
  /// Three. A day is usually one or two topics and expanding them is what the
  /// reader came for; a month is thirty, and thirty open topics is a wall of
  /// rows with the summary buried in it. Past the threshold only the most
  /// recent stays open, which is the one most likely to be the reason for the
  /// visit.
  static const int expandAllUpTo = 3;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: sessions.isEmpty
          ? _nothing(context)
          : ListView.separated(
              padding: const EdgeInsets.symmetric(
                horizontal: Gap.section,
                vertical: Gap.inner,
              ),
              itemCount: sessions.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: Gap.inner),
              itemBuilder: (context, index) => index == 0
                  ? _Overview(sessions: sessions)
                  : _TopicTile(
                      session: sessions[index - 1],
                      buckets: buckets,
                      // The header row is index 0, so the first topic is 1.
                      startsOpen: index == 1 ||
                          sessions.length <= expandAllUpTo,
                    ),
            ),
    );
  }

  Widget _nothing(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.section),
          child: Text(
            'No exercises finished in this period.',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
            textAlign: TextAlign.center,
          ),
        ),
      );
}

/// The totals, restated at the top so the detail has something to add up to.
class _Overview extends StatelessWidget {
  const _Overview({required this.sessions});

  final List<TopicSession> sessions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final exercises = sessions.fold(0, (n, s) => n + s.exerciseCount);
    final attempted = sessions.fold(0, (n, s) => n + s.questionsAttempted);
    final correct = sessions.fold(0, (n, s) => n + s.questionsCorrect);
    final time = sessions.fold(Duration.zero, (t, s) => t + s.timeSpent);
    final capped = sessions.fold(0, (n, s) => n + s.runsWithCappedTime);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${describeDuration(time)} · $correct of '
          '${plural(attempted, 'question')} right',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: Gap.tight),
        Text(
          '${plural(exercises, 'exercise')} across '
          '${plural(sessions.length, 'topic')}',
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        if (capped > 0) ...[
          const SizedBox(height: Gap.inner),
          // The shared stem, plus the one thing only this screen can add:
          // it knows which exercises they were and shows both figures on the
          // row itself.
          _CappedNote(
            '${cappedTimeNote(capped)!} '
            '${capped == 1 ? 'What StudyGo reported is shown beside it below.'
                : 'What StudyGo reported is shown beside each below.'}',
          ),
        ],
      ],
    );
  }
}

/// One topic, with its exercises folded underneath.
class _TopicTile extends StatelessWidget {
  const _TopicTile({
    required this.session,
    required this.buckets,
    required this.startsOpen,
  });

  final TopicSession session;
  final TimeBuckets buckets;
  final bool startsOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accuracy = session.accuracy;

    // Subject and chapter as a breadcrumb rather than as levels of their own:
    // the grouping is by topic, and a chapter heading with one topic under it
    // would be a level of nesting carrying no information.
    final breadcrumb = session.chapterTitle == null
        ? session.subjectName
        : '${session.subjectName} › ${session.chapterTitle}';

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: startsOpen,
        tilePadding: const EdgeInsets.symmetric(horizontal: Gap.section),
        childrenPadding: const EdgeInsets.only(
          left: Gap.section,
          right: Gap.section,
          bottom: Gap.inner,
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        title: Text(session.topicTitle, style: theme.textTheme.titleSmall),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: Gap.tight),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                breadcrumb,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: Gap.tight),
              Text(
                // Accuracy is null only when nothing was attempted, which the
                // count beside it already says; printing "0%" there would be
                // a claim about the child rather than about the data.
                '${session.questionsCorrect} of '
                '${plural(session.questionsAttempted, 'question')} right'
                '${accuracy == null ? '' : ' (${percent(accuracy)})'} · '
                '${describeDuration(session.timeSpent)} · '
                '${plural(session.exerciseCount, 'exercise')}',
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
        children: [
          for (final run in session.runs)
            _RunRow(
              run: run,
              buckets: buckets,
              topicTitle: session.topicTitle,
            ),
          // Only when there is more than one exercise, since with one the
          // row above already opens exactly these questions and a second way
          // in would just be a second thing to read.
          if (session.questionDetailKnown && session.exerciseCount > 1)
            _AllQuestionsRow(
              onTap: () => _openQuestions(
                context,
                session.topicTitle,
                session.runs,
                buckets,
              ),
              label: plural(session.allQuestions.length, 'question'),
            ),
        ],
      ),
    );
  }
}

/// One exercise: when, how it went, how long it took.
class _RunRow extends StatelessWidget {
  const _RunRow({
    required this.run,
    required this.buckets,
    required this.topicTitle,
  });

  final ExerciseRun run;
  final TimeBuckets buckets;

  /// Carried down so the screen this row opens is titled the same as the one
  /// it was opened from.
  final String topicTitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted =
        theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final at = buckets.clockAt(run.finishedAt);
    final accuracy = run.accuracy;

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.inner),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // No fixed width, and no wrapping. The times align because
          // `clockTime` zero-pads them — every row's first child is five
          // characters of tabular digits and therefore exactly as wide as
          // every other, at any text scale.
          //
          // A `SizedBox(width: 44)` did this job until it was measured: the
          // text wants 62px at the default scale and 92px at 1.5, so it was
          // wrapping to "09:" over "14" on every row, on every device. It
          // raised no overflow error because `Text` wraps rather than
          // overflowing, and `find.text` matches a wrapped string, so both
          // the widget test and the eye passed it.
          Text(
            clockTime(at.hour, at.minute),
            style: muted,
            softWrap: false,
          ),
          const SizedBox(width: Gap.inner),
          // Everything else goes in the one flexible child, including the
          // duration. It used to sit outside as a third element pinned to the
          // right, which reads well at the default text size and cannot fit at
          // all at 1.5x on a narrow phone — three rigid children in a Row
          // leave nothing to give. Inside the column it simply wraps.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The counts are the way into the questions behind them, when
                // there are any. Coloured and underlined rather than left as
                // plain text a reader would have to discover by pressing:
                // this is the only tappable thing in the row.
                _Tappable(
                  onTap: run.questionDetailKnown
                      ? () =>
                          _openQuestions(context, topicTitle, [run], buckets)
                      : null,
                  child: Text(
                    '${run.questionsCorrect} right, '
                    '${run.questionsIncorrect} wrong'
                    // Named rather than left as arithmetic the reader has to
                    // do and then distrust. Only appears when StudyGo's three
                    // counts do not reconcile.
                    '${run.questionsUnanswered == 0 ? '' : ', '
                        '${run.questionsUnanswered} unanswered'}'
                    '${accuracy == null ? '' : ' · ${percent(accuracy)}'}'
                    ' · ${describeDuration(run.timeSpent)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: run.questionDetailKnown
                          ? theme.colorScheme.primary
                          : null,
                    ),
                  ),
                ),
                if (run.grade != null)
                  Text(
                    run.targetGrade == null
                        ? 'StudyGo graded it ${run.grade}'
                        : 'StudyGo graded it ${run.grade}, '
                            'against a target of ${run.targetGrade}',
                    style: muted,
                  ),
                if (run.timeWasCapped)
                  Text(
                    'Left open for ${describeDuration(run.measuredTime)}, '
                    'counted as ${describeDuration(run.timeSpent)}',
                    style: muted,
                  ),
                // Only when the questions were actually fetched. An exercise
                // whose `/questions` response never arrived has no list, and
                // printing nothing is right — printing "missed nothing" from
                // an absent response would be the app inventing good news.
                if (run.questionDetailKnown) ...[
                  if (run.wrongQuestions.isNotEmpty)
                    _QuestionList(
                      label: 'Got wrong',
                      questions: run.wrongQuestions,
                    ),
                  // Separate from wrong, because they are different things.
                  // A skip is "did not try", and counting it as an error
                  // would invent one the child never made — the same rule the
                  // weak-spot ranking applies.
                  if (run.skippedQuestions.isNotEmpty)
                    _QuestionList(
                      label: 'Skipped',
                      questions: run.skippedQuestions,
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The disclaimer that travels with a capped total.
class _CappedNote extends StatelessWidget {
  const _CappedNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline,
            size: 16, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: Gap.inner),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

/// The questions behind a count, named.
///
/// The point of the whole screen, one level further down: "two wrong" is a
/// number, and "got the two on drawing the distance wrong" is something a
/// parent can do about it.
///
/// Only ever StudyGo's own short label for the question. Not the question
/// body, which the parser does not carry, and not a syllable of what the
/// child typed — [QuestionResult] has no field for it, which is why this
/// widget cannot leak one by accident.
class _QuestionList extends StatelessWidget {
  const _QuestionList({required this.label, required this.questions});

  final String label;
  final Iterable<QuestionResult> questions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // A question StudyGo gave no label travels as its id rather than as a
    // blank bullet, so a row never silently loses one.
    final named = [
      for (final q in questions)
        q.title.isEmpty ? 'Question ${q.questionId}' : q.title,
    ];

    return Padding(
      padding: const EdgeInsets.only(top: Gap.tight),
      child: Text(
        '$label: ${named.join(' · ')}',
        style: theme.textTheme.bodySmall
            ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}

/// Opens the question-level view for one exercise or for a whole topic.
void _openQuestions(
  BuildContext context,
  String title,
  List<ExerciseRun> runs,
  TimeBuckets buckets,
) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          QuestionsScreen(title: title, runs: runs, buckets: buckets),
    ),
  );
}

/// A tap target that looks like one, or plain text when there is nothing
/// behind it.
class _Tappable extends StatelessWidget {
  const _Tappable({required this.onTap, required this.child});

  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => onTap == null
      ? child
      : InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          child: child,
        );
}

/// The way into every question on a topic at once.
class _AllQuestionsRow extends StatelessWidget {
  const _AllQuestionsRow({required this.onTap, required this.label});

  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Gap.inner),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'All $label on this topic',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
            ),
            Icon(Icons.chevron_right,
                size: 20, color: theme.colorScheme.primary),
          ],
        ),
      ),
    );
  }
}
