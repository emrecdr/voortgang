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
/// **This screen shows the child's own answers, and it is the only one that
/// does.** See [QuestionResult] for why the rule changed here and nowhere
/// else: the risk the rule guarded was answers reaching an export, and the
/// exports still do not import any type that could carry one. `focus.dart`
/// and everything it renders still hold none, and still assert it.
///
/// The question text is StudyGo's HTML, flattened by `plainText`. A question
/// whose content is a diagram flattens to almost nothing, and the screen says
/// so rather than presenting the remainder as the whole question — the image
/// itself is not fetched, which would be a new request against someone else's
/// server for something a parent can see on StudyGo directly.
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
                  if (question.hasDetail) _QuestionDetail(question: question),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The question as it was asked, what was answered, and what was expected.
///
/// Folded shut by default. A parent scanning for the two wrong answers among
/// thirty wants the list; a parent who has found one wants all of this, and
/// showing it to both would bury the first inside the second.
class _QuestionDetail extends StatefulWidget {
  const _QuestionDetail({required this.question});

  final QuestionResult question;

  @override
  State<_QuestionDetail> createState() => _QuestionDetailState();
}

class _QuestionDetailState extends State<_QuestionDetail> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final question = widget.question;
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => setState(() => _open = !_open),
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Gap.tight),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _open ? 'Hide the question' : 'Show the question',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.primary),
                ),
                Icon(_open ? Icons.expand_less : Icons.expand_more,
                    size: 16, color: theme.colorScheme.primary),
              ],
            ),
          ),
        ),
        if (_open) ...[
          if (question.body case final body?) ...[
            Text(plainText(body), style: theme.textTheme.bodyMedium),
            // Said rather than left for the reader to notice. A geometry
            // question is mostly its figure, and the words around it read as
            // a complete question when they are not.
            if (hadFigure(body))
              Padding(
                padding: const EdgeInsets.only(top: Gap.tight),
                child: Text(
                  'This question included a drawing, which the app does not '
                  'fetch. StudyGo shows it in full.',
                  style: muted,
                ),
              ),
            const SizedBox(height: Gap.inner),
          ],
          // Every option, correct one marked — a multiple-choice question with
          // its distractors removed cannot be understood after the fact.
          if (question.options.length > 1) ...[
            Text('The options were:', style: muted),
            for (final option in question.options)
              Padding(
                padding: const EdgeInsets.only(left: Gap.inner, top: 2),
                child: Text(
                  '${option.isCorrect ? '✓' : '·'} ${plainText(option.display)}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: Gap.inner),
          ],
          _Line(
            label: 'He answered',
            // Null means there was no text to record — a drawing, or a skip —
            // rather than an empty answer, and the two read differently.
            value: question.givenAnswer == null
                ? question.wasSkipped
                    ? 'nothing — this one was skipped'
                    : 'by drawing, so there is no text to show'
                : plainText(question.givenAnswer!),
            emphasis: !question.wasCorrect && !question.wasSkipped,
          ),
          if (question.expectedAnswer case final expected?
              when !question.wasCorrect)
            _Line(label: 'The answer was', value: plainText(expected)),
        ],
      ],
    );
  }
}

/// One labelled line of the detail block.
class _Line extends StatelessWidget {
  const _Line({
    required this.label,
    required this.value,
    this.emphasis = false,
  });

  final String label;
  final String value;

  /// Colours the value where it is the thing the reader came for — the wrong
  /// answer itself. Never the only encoding: the label says what it is.
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: RichText(
        text: TextSpan(
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          children: [
            TextSpan(text: '$label: '),
            TextSpan(
              text: value,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: emphasis
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
