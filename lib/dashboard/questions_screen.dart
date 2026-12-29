import 'package:flutter/material.dart';

import '../format/copy.dart';
import '../l10n/app_localizations.dart';
import '../metrics/practice_detail.dart';
import '../metrics/time_buckets.dart';
import 'html_text.dart';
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
/// The question text is StudyGo's HTML, rendered by `HtmlText`. A question
/// whose content is a diagram flattens to almost nothing, and the screen says
/// so rather than presenting the remainder as the whole question — the image
/// itself is not fetched, which would be a new request against someone else's
/// server for something a parent can see on StudyGo directly.
///
/// The text can be selected, for a parent who puts a Dutch question into a
/// translator. What the child answered cannot, and neither can the mark on
/// the option he picked: "select all" must not take them off this screen.
class QuestionsScreen extends StatelessWidget {
  const QuestionsScreen({
    super.key,
    required this.title,
    required this.runs,
    required this.buckets,
    required this.referenceDay,
  });

  /// The topic these questions belong to, named as the screen before named it.
  final String title;

  /// One exercise, or every exercise on a topic. A section head appears per
  /// exercise only when there is more than one to tell apart.
  final List<ExerciseRun> runs;

  final TimeBuckets buckets;

  /// Decides only whether a date needs its year printed.
  final CalendarDay referenceDay;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final known = runs.where((run) => run.questionDetailKnown).toList();
    final scores = [for (final run in known) run.score];
    final total = known.fold(0, (sum, run) => sum + run.questionsTotal);
    final right = scores.fold(0, (sum, score) => sum + score.right);
    final wrong = scores.fold(0, (sum, score) => sum + score.wrong);
    final skipped = scores.fold(0, (sum, score) => sum + score.skipped);

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: known.isEmpty
          ? _notFetched(context)
          : SelectionArea(
              child: ListView(
                padding: scrollPadding(
                  context,
                  const EdgeInsets.symmetric(
                    horizontal: Gap.section,
                    vertical: Gap.inner,
                  ),
                ),
                children: [
                  Text(
                    '${counted(l, total, CountedNoun.question)} · '
                    '${l.answersRight(right)}, ${l.answersWrong(wrong)}'
                    '${skipped == 0 ? '' : ', ${l.answersSkipped(skipped)}'}',
                    style: theme.textTheme.titleMedium,
                  ),
                  if (known.any((run) => !run.marksAddUp)) ...[
                    const SizedBox(height: Gap.inner),
                    Text(
                      l.answersAddUpDifferently,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                  // Named when it happened rather than left as an absence. A
                  // topic whose second exercise failed to fetch would otherwise
                  // show one exercise and look complete.
                  if (known.length != runs.length) ...[
                    const SizedBox(height: Gap.inner),
                    Text(
                      l.otherExercisesNotFetched(runs.length - known.length),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                  const SizedBox(height: Gap.section),
                  for (final run in known) ...[
                    // Only when there is more than one exercise to tell apart.
                    // A heading over the only section on the page is furniture.
                    if (known.length > 1)
                      _ExerciseHead(
                        run: run,
                        buckets: buckets,
                        referenceDay: referenceDay,
                      ),
                    ..._questionsOf(context, run),
                    if (run != known.last) const SizedBox(height: Gap.section),
                  ],
                ],
              ),
            ),
    );
  }

  /// A chapter test asks about several topics, and its questions stand under
  /// the lines the screen before this one gave them.
  List<Widget> _questionsOf(BuildContext context, ExerciseRun run) {
    final topics = run.topics;
    if (topics.isEmpty) {
      return [for (final q in run.questions) _QuestionRow(question: q)];
    }
    final l = AppLocalizations.of(context)!;
    return [
      for (final topic in topics) ...[
        Padding(
          padding: const EdgeInsets.only(bottom: Gap.inner),
          child: Text(
            topicResultLine(l, topic),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        for (final q in topic.questions) _QuestionRow(question: q),
      ],
    ];
  }

  Widget _notFetched(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.section),
          child: Text(
            AppLocalizations.of(context)!.questionsNotFetched,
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
  const _ExerciseHead({
    required this.run,
    required this.buckets,
    required this.referenceDay,
  });

  final ExerciseRun run;
  final TimeBuckets buckets;
  final CalendarDay referenceDay;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final at = buckets.clockAt(run.finishedAt);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.inner),
      child: Text(
        l.finishedAtRight(
          dayLabel(l, buckets.dayOf(run.finishedAt), relativeTo: referenceDay),
          clockTime(at.hour, at.minute),
          '${run.questionsCorrect}',
          counted(l, run.questionsTotal, CountedNoun.question),
        ),
        style: theme.textTheme.titleSmall,
      ),
    );
  }
}

/// One question and how it went.
class _QuestionRow extends StatefulWidget {
  const _QuestionRow({required this.question});

  final QuestionResult question;

  @override
  State<_QuestionRow> createState() => _QuestionRowState();
}

class _QuestionRowState extends State<_QuestionRow> {
  /// The wrong ones start open: they are what a parent opens this screen for.
  late bool _open = widget.question.wasWrong;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final question = widget.question;
    final label = questionLabel(l, question);

    // Shape as well as colour. Three states told apart by hue alone are three
    // states a colourblind reader cannot tell apart at all, and this is the
    // one screen where the distinction is the entire content.
    final (IconData icon, Color colour, String state) = switch (question) {
      QuestionResult(wasSkipped: true) => (
          Icons.remove_circle_outline,
          theme.colorScheme.onSurfaceVariant,
          l.answerSkipped,
        ),
      QuestionResult(wasCorrect: true) => (
          Icons.check_circle_outline,
          theme.colorScheme.primary,
          l.answerRight,
        ),
      _ => (Icons.cancel_outlined, theme.colorScheme.error, l.answerWrong),
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.inner),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: colour),
          const SizedBox(width: Gap.inner),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // **The label covers what is read, not what is pressed.**
                // This `Semantics` used to wrap the whole row, and
                // `excludeSemantics` drops every descendant node in favour of
                // the one label — which took the toggle below with it. A
                // parent using VoiceOver heard "Wrong: …" for every miss and
                // could never reach the only control that shows what the
                // child actually answered, on the one screen that exists to
                // show it.
                //
                // Two nodes now: this one says what the question was and how
                // it went, and `_QuestionDetail` keeps its own actionable
                // node. The same correction `_RunRow` in
                // `practice_detail_screen.dart` already documents — merging
                // below the tap target rather than over it.
                Semantics(
                  // `container: true` is load-bearing here and was not needed
                  // before. A bare `Semantics` annotates the nearest node
                  // rather than creating one, which was harmless while this
                  // wrapped the whole row and had nothing to merge with —
                  // now that the toggle is a sibling, without this the two
                  // labels join into a single node and neither is findable
                  // on its own.
                  container: true,
                  label: '$state: $label',
                  excludeSemantics: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  // The heading grows rather than repeating itself. Closed,
                  // it is one line of the question — StudyGo's own label for
                  // it names nothing, since a live account calls four
                  // different questions in one exercise "Geef het juiste
                  // antwoord". Open, it is the whole question, rendered. The
                  // first draft showed the line *and then* the question
                  // underneath it, which printed the first sentence twice.
                  if (question.body case final body? when _open)
                    HtmlText(body, style: theme.textTheme.bodyMedium)
                  else
                    Text(label, style: theme.textTheme.bodyMedium),
                  // The word only where it is news. A check mark reads as
                  // "right" without help, and thirty of them each captioned
                  // "Right" is thirty lines a reader has to skip past to find
                  // the two that matter — the same flag-the-exception idiom
                  // the rest of the app uses. Every row still carries the
                  // state in its [Semantics] label, so a screen reader hears
                  // all three.
                  if (question.wasWrong || question.wasSkipped)
                    Text(
                      state,
                      style: theme.textTheme.bodySmall?.copyWith(color: colour),
                    ),
                    ],
                  ),
                ),
                if (question.hasDetail)
                  _QuestionDetail(
                    question: question,
                    open: _open,
                    onToggle: () => setState(() => _open = !_open),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The question as it was asked, what was answered, and what was expected.
///
/// Shut for a question he had right or skipped, which stays one line: opened
/// too, they would bury the wrong ones this screen is read for.
class _QuestionDetail extends StatelessWidget {
  const _QuestionDetail({
    required this.question,
    required this.open,
    required this.onToggle,
  });

  final QuestionResult question;

  /// Owned by the row above, which shows the whole question in place of its
  /// one-line heading while this is true.
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: onToggle,
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Gap.tight),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  // Not "the question": its first line stands above, open or
                  // shut. His answer is what this folds away.
                  open ? l.hideHisAnswer : l.showHisAnswer,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.primary),
                ),
                Icon(open ? Icons.expand_less : Icons.expand_more,
                    size: 16, color: theme.colorScheme.primary),
              ],
            ),
          ),
        ),
        if (open) ...[
          // Said plainly, with the one action that fixes it. The question was
          // stored the first time it was fetched; only the derivation threw
          // it away, so this costs a sync and no request to StudyGo.
          if (!question.questionTextKnown)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.tight),
              child: Text(
                l.questionTextNotKept,
                style: muted,
              ),
            ),
          // The question itself is the heading above, which grew when this
          // opened. Only what the heading cannot carry belongs here.
          if (question.body case final body? when hasDrawing(body))
            // Said rather than left for the reader to notice. A geometry
            // question is mostly its figure, and the words around it read as
            // a complete question when they are not.
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.inner),
              child: Text(
                l.questionIncludedDrawing,
                style: muted,
              ),
            ),
          // Every option StudyGo offered, always — a question shown without
          // its alternatives cannot be understood after the fact, and a
          // single-option question is an open one whose answer belongs here
          // too rather than on a line of its own.
          // More than one, or it is not a choice. An open question's single
          // "option" is just its answer, and listing it as an option — then
          // repeating it on the "Given answer" line below — says the same
          // thing three ways.
          if (question.options.length > 1) ...[
            Text(l.theOptions, style: muted),
            for (final option in question.options)
              _OptionRow(
                option: option,
                chosen: question.wasGiven(option),
              ),
          ] else if (question.expectedAnswer case final expected?
              when !question.wasCorrect)
            // Nothing was listed, so the one thing known about the answer
            // gets its own line.
            _Line(label: l.correctAnswer, value: plainText(expected)),
          const SizedBox(height: Gap.tight),
          SelectionContainer.disabled(
            child: _Line(
              label: l.givenAnswer,
              // Null means there was no text to record — a drawing, or a skip
              // — rather than an empty answer, and the two read differently.
              value: question.givenAnswer == null
                  ? question.wasSkipped
                      ? l.answeredNothingSkipped
                      : l.answeredByDrawing
                  : plainText(question.givenAnswer!),
              emphasis: !question.wasCorrect && !question.wasSkipped,
            ),
          ),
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
      // Not a bare `RichText`, which keeps its own size whatever text size
      // the reader has set, and cannot be selected.
      child: Text.rich(
        TextSpan(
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
        style: theme.textTheme.bodySmall
            ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}

/// One answer StudyGo offered, marked for whether it was right and whether it
/// was picked.
///
/// Four states, and each needs its own reading: right and picked, right and
/// missed, wrong and picked, wrong and ignored. A tick alone would collapse
/// the middle two, which are the interesting ones.
class _OptionRow extends StatelessWidget {
  const _OptionRow({required this.option, required this.chosen});

  final QuestionChoice option;
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Four states, and the two that matter most are both "correct": one he
    // took and one he missed. Rendering them as the same blue tick and
    // relying on a word at the far right of the row to separate them put the
    // whole distinction in one mark, at the opposite edge from the icon.
    //
    // Filled means he chose it, outlined means he did not; the icon's shape
    // still says right or wrong, and the word stays as a third encoding. A
    // right answer he missed is now visibly hollow beside one he took.
    final (IconData icon, Color colour) = switch ((option.isCorrect, chosen)) {
      (true, true) => (Icons.check_circle, theme.colorScheme.primary),
      (true, false) => (Icons.check_circle_outline, theme.colorScheme.primary),
      (false, true) => (Icons.cancel, theme.colorScheme.error),
      (false, false) => (
          Icons.circle_outlined,
          theme.colorScheme.onSurfaceVariant,
        ),
    };

    return Padding(
      padding: const EdgeInsets.only(left: Gap.inner, top: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: colour),
          const SizedBox(width: Gap.tight),
          Flexible(
            child: HtmlText(
              option.display,
              style: theme.textTheme.bodySmall?.copyWith(
                color: option.isCorrect || chosen
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          // Beside the option rather than at the row's far edge, where it was
          // a saccade away from the icon it qualifies. Matches the "Given
          // answer" label below rather than inventing a second word for it.
          if (chosen)
            Padding(
              padding: const EdgeInsets.only(left: Gap.tight),
              child: SelectionContainer.disabled(
                child: Text(
                  AppLocalizations.of(context)!.givenSuffix,
                  style: theme.textTheme.bodySmall?.copyWith(color: colour),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
