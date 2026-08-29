import 'package:flutter/material.dart';

import '../format/copy.dart';
import '../metrics/practice_detail.dart';
import '../metrics/time_buckets.dart';
import 'theme.dart';

/// The questions themselves — the last thing there is to know.
///
/// Three screens down: the dashboard says how much, the practice detail says
/// what was worked on, and this says which questions went wrong. Each level
/// answers the question the one above it raises, and this is where they stop,
/// because StudyGo does not tell the app anything further that is fit to show.
///
/// **It cannot show what the child typed.** [QuestionResult] has no field for
/// it — `QuestionOutcome.givenAnswer` is dropped at the metrics boundary and
/// never travels here. That is deliberate and structural rather than a habit
/// of this file: the constraint `focus.dart` states as "nothing a child typed
/// can reach this file" is kept by the type, so no future edit here can undo
/// it by accident.
class QuestionsScreen extends StatelessWidget {
  const QuestionsScreen({
    super.key,
    required this.title,
    required this.runs,
    required this.buckets,
  });

  /// The topic these questions belong to, named as the screen before named it.
  final String title;

  /// One exercise, or every exercise on a topic. A section head appears per
  /// exercise only when there is more than one to tell apart.
  final List<ExerciseRun> runs;

  final TimeBuckets buckets;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final known = runs.where((run) => run.questionDetailKnown).toList();
    final questions = known.expand((run) => run.questions).toList();
    final wrong = questions.where((q) => q.wasWrong).length;
    final skipped = questions.where((q) => q.wasSkipped).length;
    final right = questions.length - wrong - skipped;

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: known.isEmpty
          ? _notFetched(context)
          : ListView(
              padding: const EdgeInsets.symmetric(
                horizontal: Gap.section,
                vertical: Gap.inner,
              ),
              children: [
                Text(
                  '${plural(questions.length, 'question')} · $right right, '
                  '$wrong wrong'
                  '${skipped == 0 ? '' : ', $skipped skipped'}',
                  style: theme.textTheme.titleMedium,
                ),
                // Named when it happened rather than left as an absence. A
                // topic whose second exercise failed to fetch would otherwise
                // show one exercise and look complete.
                if (known.length != runs.length) ...[
                  const SizedBox(height: Gap.inner),
                  Text(
                    runs.length - known.length == 1
                        ? 'One other exercise on this topic has not had its '
                            'questions fetched, so it is not listed.'
                        : '${runs.length - known.length} other exercises on '
                            'this topic have not had their questions fetched, '
                            'so they are not listed.',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
                const SizedBox(height: Gap.section),
                for (final run in known) ...[
                  // Only when there is more than one exercise to tell apart.
                  // A heading over the only section on the page is furniture.
                  if (known.length > 1) _ExerciseHead(run: run, buckets: buckets),
                  for (final question in run.questions)
                    _QuestionRow(question: question),
                  if (run != known.last) const SizedBox(height: Gap.section),
                ],
              ],
            ),
    );
  }

  Widget _notFetched(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.section),
          child: Text(
            'The questions for this topic have not been fetched yet. '
            'Sync again and they will appear here.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ),
      );
}

/// Which exercise the questions below belong to.
class _ExerciseHead extends StatelessWidget {
  const _ExerciseHead({required this.run, required this.buckets});

  final ExerciseRun run;
  final TimeBuckets buckets;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = buckets.clockAt(run.finishedAt);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.inner),
      child: Text(
        'Finished ${clockTime(at.hour, at.minute)} · '
        '${run.questionsCorrect} of '
        '${plural(run.questionsTotal, 'question')} right',
        style: theme.textTheme.titleSmall,
      ),
    );
  }
}

/// One question and how it went.
class _QuestionRow extends StatelessWidget {
  const _QuestionRow({required this.question});

  final QuestionResult question;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Shape as well as colour. Three states told apart by hue alone are three
    // states a colourblind reader cannot tell apart at all, and this is the
    // one screen where the distinction is the entire content.
    final (IconData icon, Color colour, String state) = switch (question) {
      QuestionResult(wasSkipped: true) => (
          Icons.remove_circle_outline,
          theme.colorScheme.onSurfaceVariant,
          'Skipped',
        ),
      QuestionResult(wasCorrect: true) => (
          Icons.check_circle_outline,
          theme.colorScheme.primary,
          'Right',
        ),
      _ => (Icons.cancel_outlined, theme.colorScheme.error, 'Wrong'),
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.inner),
      child: Semantics(
        label: '$state: ${question.title}',
        excludeSemantics: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: colour),
            const SizedBox(width: Gap.inner),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    // A question StudyGo gave no label travels as its id
                    // rather than as a blank row.
                    question.title.isEmpty
                        ? 'Question ${question.questionId}'
                        : question.title,
                    style: theme.textTheme.bodyMedium,
                  ),
                  // The word only where it is news. A check mark reads as
                  // "right" without help, and thirty of them each captioned
                  // "Right" is thirty lines a reader has to skip past to find
                  // the two that matter — the same flag-the-exception idiom
                  // the rest of the app uses. Every row still carries the
                  // state in its [Semantics] label, so a screen reader hears
                  // all three.
                  if (!question.wasCorrect || question.wasSkipped)
                    Text(
                      state,
                      style: theme.textTheme.bodySmall?.copyWith(color: colour),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
