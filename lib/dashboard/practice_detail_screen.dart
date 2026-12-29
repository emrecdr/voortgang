import 'package:flutter/material.dart';

import '../format/copy.dart';
import '../l10n/app_localizations.dart';
import '../metrics/practice_detail.dart';
import '../metrics/time_buckets.dart';
import 'questions_screen.dart';
import 'theme.dart';
import 'topic_text_screen.dart';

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
    required this.referenceDay,
    required this.oneDay,
    this.onAboutTopic,
  });

  final AboutTopic? onAboutTopic;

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

  /// Decides only whether a date needs its year printed.
  final CalendarDay referenceDay;

  /// Whether the whole screen is one day, which [title] then names. Anything
  /// longer names the day above its exercises: a time alone does not say when
  /// in a month something was.
  final bool oneDay;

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
              padding: scrollPadding(
                context,
                const EdgeInsets.symmetric(
                  horizontal: Gap.section,
                  vertical: Gap.inner,
                ),
              ),
              itemCount: sessions.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: Gap.inner),
              itemBuilder: (context, index) => index == 0
                  ? _Overview(sessions: sessions)
                  : _TopicTile(
                      session: sessions[index - 1],
                      buckets: buckets,
                      referenceDay: referenceDay,
                      oneDay: oneDay,
                      onAboutTopic: onAboutTopic,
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
            AppLocalizations.of(context)!.noExercisesInPeriod,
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
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    // One pass. This is built inside a `ListView.itemBuilder`, so five folds
    // here were five walks per rebuild — and `TopicSession`'s own doc defends
    // storing its totals precisely to avoid that.
    var exercises = 0;
    var topics = 0;
    var attempted = 0;
    var correct = 0;
    var capped = 0;
    var time = Duration.zero;
    for (final session in sessions) {
      exercises += session.exerciseCount;
      if (!session.isChapterTest) topics++;
      attempted += session.questionsAttempted;
      correct += session.questionsCorrect;
      capped += session.runsWithCappedTime;
      time += session.timeSpent;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${describeDuration(l, time)} · '
          '${l.correctOfQuestions(correct, counted(l, attempted, CountedNoun.question))}',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: Gap.tight),
        Text(
          exercisesAcross(l, exercises: exercises, topics: topics),
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        // What the time bought, for the period as a whole. Under the counts
        // rather than folded into them: it is a different kind of statement,
        // and the sentence above is already three facts long.
        if (pacePhrase(l, time, correct) case final pace?) ...[
          const SizedBox(height: Gap.tight),
          Text(
            pace,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
        if (capped > 0) ...[
          const SizedBox(height: Gap.inner),
          _CappedNote(cappedTimeNote(l, capped, namesThem: true)!),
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
    required this.referenceDay,
    required this.oneDay,
    required this.startsOpen,
    required this.onAboutTopic,
  });

  final AboutTopic? onAboutTopic;

  final TopicSession session;
  final TimeBuckets buckets;
  final CalendarDay referenceDay;
  final bool oneDay;
  final bool startsOpen;

  /// The day of the run at [index], where it is another one than that of the
  /// run before it. The runs of a topic come in the order they were done.
  CalendarDay? _newDay(int index) {
    if (oneDay) return null;
    final day = buckets.dayOf(session.runs[index].finishedAt);
    return index > 0 &&
            day == buckets.dayOf(session.runs[index - 1].finishedAt)
        ? null
        : day;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final accuracy = session.accuracy;

    // A chapter test is named by its chapter, and says that it is a test:
    // the chapter alone would read as one more topic.
    final title = session.topicTitle ??
        l.chapterTest(session.chapterTitle ?? session.subjectName);

    // Subject and chapter as a breadcrumb rather than as levels of their own:
    // the grouping is by topic, and a chapter heading with one topic under it
    // would be a level of nesting carrying no information.
    final breadcrumb = session.isChapterTest || session.chapterTitle == null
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
        title: Text(title, style: theme.textTheme.titleSmall),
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
                '${l.correctOfQuestions(session.questionsCorrect, counted(l, session.questionsAttempted, CountedNoun.question))}'
                '${accuracy == null ? '' : ' (${percent(accuracy)})'} · '
                '${describeDuration(l, session.timeSpent)} · '
                '${counted(l, session.exerciseCount, CountedNoun.exercise)}',
                style: theme.textTheme.bodyMedium,
              ),
              if (pacePhrase(l, session.timeSpent, session.questionsCorrect)
                  case final pace?) ...[
                const SizedBox(height: Gap.tight),
                Text(
                  pace,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
        children: [
          for (final (index, run) in session.runs.indexed) ...[
            if (_newDay(index) case final day?)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.tight),
                child: Text(
                  dayLabel(l, day, relativeTo: referenceDay),
                  style: theme.textTheme.labelLarge,
                ),
              ),
            _RunRow(
              run: run,
              buckets: buckets,
              referenceDay: referenceDay,
              topicTitle: title,
            ),
          ],
          // Only when there is more than one exercise, since with one the
          // row above already opens exactly these questions and a second way
          // in would just be a second thing to read.
          if (session.questionDetailKnown && session.exerciseCount > 1)
            DrillDownRow(
              onTap: () => _openQuestions(
                context,
                title,
                session.runs,
                buckets,
                referenceDay,
              ),
              label: l.allQuestionsOnTopic(counted(
                  l, session.allQuestions.length, CountedNoun.question)),
            ),
          if ((onAboutTopic, session.topicId) case (final about?, final id?))
            DrillDownRow(
              onTap: () => about(id, title),
              label: l.aboutTopic,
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
    required this.referenceDay,
    required this.topicTitle,
  });

  final ExerciseRun run;
  final TimeBuckets buckets;
  final CalendarDay referenceDay;

  /// Carried down so the screen this row opens is titled the same as the one
  /// it was opened from.
  final String topicTitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context)!;
    final muted =
        theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final at = buckets.clockAt(run.finishedAt);
    final accuracy = run.accuracy;
    final score = run.score;
    final topics = run.topics;

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.inner),
      // The whole row is the target, not the sentence inside it.
      //
      // It used to be just the counts text, which measured 213 x 20 — a link
      // one line of `bodyMedium` tall, on a phone, in a list where the rows
      // above and below it go somewhere else. That was never noticed because
      // no test looked and the mouse pointer this was developed with is a
      // single pixel; `test/dashboard/accessibility_test.dart` now looks.
      //
      // Widening the target rather than padding the text keeps the affordance
      // where the design put it — the counts stay coloured, and stay the only
      // thing that reads as tappable — while the area that answers a thumb is
      // the row a thumb was aiming at anyway. When there is no question detail
      // behind it, `_wrapTap` still yields the bare row and nothing is
      // tappable at all.
      // Merged so the row announces as one thing.
      //
      // Widening the target from the counts text to the row moved the tap
      // action onto a node whose own label was the first text under it — the
      // clock. A screen reader would have offered "17:59", and activating it
      // would have opened a question list: the kind of control that is
      // technically labelled and practically unusable.
      // `labeledTapTargetGuideline` cannot catch that — it asks whether a
      // label exists, not whether it describes what happens.
      //
      // Outside the tap wrapper rather than inside it, which was the first
      // attempt and measured worse: merging *below* the `InkWell` leaves the
      // tap node with no label of its own and the text in a child it has
      // absorbed, so the row announced as nothing at all. Outside, the tap
      // action and every string in the row resolve to one node.
      child: MergeSemantics(
        child: _wrapTap(
          enabled: run.questionDetailKnown,
          onTap: () => _openQuestions(
              context, topicTitle, [run], buckets, referenceDay),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: minimumTapTarget),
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
                // there are any. Coloured rather than left as plain text a
                // reader would have to discover by pressing: this is what
                // reads as tappable, even though the target is the whole row.
                Text(
                  '${l.answersRight(score.right)}, '
                  '${l.answersWrong(score.wrong)}'
                  // Named rather than left as arithmetic the reader has to
                  // do and then distrust.
                  '${score.skipped == 0 ? '' : ', '
                      '${l.answersSkipped(score.skipped)}'}'
                  '${accuracy == null ? '' : ' · ${percent(accuracy)}'}'
                  ' · ${describeDuration(l, run.timeSpent)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: run.questionDetailKnown
                        ? theme.colorScheme.primary
                        : null,
                  ),
                ),
                if (run.grade != null)
                  Text(
                    run.targetGrade == null
                        ? l.studyGoGraded('${run.grade}')
                        : l.studyGoGradedTarget(
                            '${run.grade}', '${run.targetGrade}'),
                    style: muted,
                  ),
                if (run.timeWasCapped)
                  Text(
                    l.leftOpenCountedAs(describeDuration(l, run.measuredTime),
                        describeDuration(l, run.timeSpent)),
                    style: muted,
                  ),
                // Which topic of a chapter test to sit down with. The count
                // above is one figure for the whole chapter.
                if (topics.isNotEmpty) ...[
                  const SizedBox(height: Gap.tight),
                  if (!run.marksAddUp)
                    Text(l.answersAddUpDifferently, style: muted),
                  for (final topic in topics)
                    Text(
                      topicResultLine(l, topic),
                      style: theme.textTheme.bodyMedium,
                    ),
                ],
                // The questions themselves are one tap away and are shown
                // there properly. This row used to list the missed ones by
                // StudyGo's label for them, which against a live account is
                // markup — "<p>Geef het juiste antwoord</p>" — repeated once
                // per question because it is a generic instruction rather
                // than a name. Two places showing one list was the mistake;
                // the counts above are the way in.
              ],
            ),
          ),
              ],
            ),
          ),
        ),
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


/// Opens the question-level view for one exercise or for a whole topic.
void _openQuestions(
  BuildContext context,
  String title,
  List<ExerciseRun> runs,
  TimeBuckets buckets,
  CalendarDay referenceDay,
) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => QuestionsScreen(
        title: title,
        runs: runs,
        buckets: buckets,
        referenceDay: referenceDay,
      ),
    ),
  );
}

/// [child], tappable when there is something behind it.
Widget _wrapTap({
  required bool enabled,
  required VoidCallback onTap,
  required Widget child,
}) =>
    enabled
        ? InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(4),
            child: child,
          )
        : child;

