/// What was actually done, exercise by exercise.
///
/// Everything else in layer 5 aggregates. `PeriodSummary` says twenty-six of
/// thirty-three questions were right; `TopicAccuracy` says which topics they
/// were spread across. Neither can answer "what did he actually sit down and
/// do on Tuesday", which is the question a parent asks after seeing a number
/// they did not expect.
///
/// This is the layer that stops at the attempt instead of summing it. It adds
/// no new measurement — every field here comes off an `ExerciseAttempt` the
/// parser already stored — and it is the only place where StudyGo's per-
/// exercise timing is shown as itself rather than folded into a total.
library;

import '../parser/events.dart';

/// One question, as it went — and deliberately nothing about the answer.
///
/// Not `QuestionOutcome`, which carries `givenAnswer` and `expectedAnswer`.
/// Handing the UI that object would leave the child's own words one property
/// access away from a screen, and `focus.dart` states the rule as "nothing a
/// child typed can reach this file". A narrowed type keeps that rule; a
/// convention only asks for it.
///
/// [title] is StudyGo's short label for the question — "Teken de afstand" —
/// not the question body, which is HTML prose the parser never carries, and
/// not anything the child produced.
final class QuestionResult {
  final int questionId;

  /// Trimmed: the captured payload has trailing spaces on these.
  final String title;

  /// Right, wrong and skipped are three states, not two.
  ///
  /// `wasSkipped` is independent of `wasCorrect` and means "did not try"
  /// rather than "got it wrong" — the rule `MetricsEngine` already applies
  /// when it counts weak spots, and the reason a skip is never shown as an
  /// error the child did not make.
  final bool wasCorrect;
  final bool wasSkipped;

  const QuestionResult({
    required this.questionId,
    required this.title,
    required this.wasCorrect,
    required this.wasSkipped,
  });

  factory QuestionResult.of(QuestionOutcome outcome) => QuestionResult(
        questionId: outcome.questionId,
        title: outcome.title.trim(),
        wasCorrect: outcome.wasCorrect,
        wasSkipped: outcome.wasSkipped,
      );

  /// Answered, and answered wrongly. A skip is neither.
  bool get wasWrong => !wasSkipped && !wasCorrect;

  @override
  String toString() => 'QuestionResult($questionId, '
      '${wasSkipped ? 'skipped' : wasCorrect ? 'right' : 'wrong'})';
}

/// One exercise, as it was done.
final class ExerciseRun {
  final int exerciseId;

  /// When StudyGo says it was finished. The instant, not the local day —
  /// bucketing is the engine's job and it has a time zone to do it with.
  final DateTime finishedAt;

  final int questionsTotal;
  final int questionsCorrect;
  final int questionsIncorrect;

  /// Time as it is counted, which may be less than StudyGo reported.
  ///
  /// See [measuredTime] and [timeWasCapped]. A total can absorb one absurd
  /// figure; a row that names a single exercise cannot, because the reader is
  /// looking straight at the thing the number is about.
  final Duration timeSpent;

  /// What StudyGo actually reported, before capping.
  ///
  /// Kept rather than discarded so the screen can say "left open for 3 hours"
  /// instead of silently showing the ceiling as though it were measured.
  /// `PeriodSummary.attemptsWithCappedTime` counts these without saying which;
  /// this is the layer that can say which.
  final Duration measuredTime;

  /// StudyGo's own grade for the exercise, in its own words, or null.
  final String? grade;

  /// The grade being aimed at, per StudyGo, or null.
  final String? targetGrade;

  /// The individual questions, when StudyGo's `/questions` response for this
  /// exercise was fetched and parsed.
  ///
  /// Empty when it was not — a failed request, or a sync that stopped early.
  /// Empty therefore means "not known", never "nothing was missed", and
  /// [questionDetailKnown] is the difference. Rendering a bare "Missed:
  /// nothing" from an absent response would be the app inventing good news.
  final List<QuestionResult> questions;

  const ExerciseRun({
    required this.exerciseId,
    required this.finishedAt,
    required this.questionsTotal,
    required this.questionsCorrect,
    required this.questionsIncorrect,
    required this.timeSpent,
    required this.measuredTime,
    required this.grade,
    required this.targetGrade,
    this.questions = const [],
  });

  /// Built from the stored attempt, with the caller's ceiling applied.
  ///
  /// [plausibleSeconds] is passed in rather than read off `MetricsEngine`,
  /// which would make this file and the engine import each other. The rule
  /// stays the engine's — it owns `plausibleSecondsFor`, and passing the
  /// answer in is what stops a per-exercise row and the total above it
  /// disagreeing about what counts as plausible.
  factory ExerciseRun.of(
    ExerciseAttempt attempt, {
    required int plausibleSeconds,
    Iterable<QuestionOutcome> outcomes = const [],
  }) {
    final ceiling = plausibleSeconds;
    final measured = attempt.elapsedSeconds;
    return ExerciseRun(
      exerciseId: attempt.exerciseId,
      finishedAt: attempt.finishedAt,
      questionsTotal: attempt.questionsTotal,
      questionsCorrect: attempt.correctCount,
      questionsIncorrect: attempt.incorrectCount,
      timeSpent: Duration(seconds: measured > ceiling ? ceiling : measured),
      measuredTime: Duration(seconds: measured),
      grade: attempt.localizedGrade,
      targetGrade: attempt.targetGrade,
      questions: [for (final o in outcomes) QuestionResult.of(o)],
    );
  }

  /// Whether the per-question detail was fetched at all.
  bool get questionDetailKnown => questions.isNotEmpty;

  /// The questions answered wrongly, in the order StudyGo served them.
  Iterable<QuestionResult> get wrongQuestions =>
      questions.where((q) => q.wasWrong);

  /// The questions left untried.
  Iterable<QuestionResult> get skippedQuestions =>
      questions.where((q) => q.wasSkipped);

  /// Whether StudyGo's figure was too large to believe and was cut down.
  bool get timeWasCapped => measuredTime > timeSpent;

  /// Questions counted in the exercise that came back neither right nor
  /// wrong.
  ///
  /// StudyGo reports the three counts independently and does not promise they
  /// reconcile — `QuestionOutcome` has a `wasSkipped` distinct from
  /// `wasCorrect`, so a skipped question is a real thing in its vocabulary. A
  /// row saying "7 right, 2 wrong" under a heading saying "7 of 10" leaves a
  /// question unaccounted for and the reader to wonder whether the app lost
  /// it.
  ///
  /// Clamped at zero rather than going negative: if StudyGo ever reports more
  /// answers than questions, that is a claim about its own bookkeeping and not
  /// something to render as a negative count.
  int get questionsUnanswered {
    final answered = questionsCorrect + questionsIncorrect;
    return questionsTotal > answered ? questionsTotal - answered : 0;
  }

  /// Correct over attempted, or null when nothing was attempted.
  ///
  /// Null rather than zero, as everywhere else in this layer: an exercise with
  /// no questions in it did not score 0%.
  double? get accuracy =>
      questionsTotal == 0 ? null : questionsCorrect / questionsTotal;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExerciseRun &&
          other.exerciseId == exerciseId &&
          other.finishedAt == finishedAt &&
          other.questionsTotal == questionsTotal &&
          other.questionsCorrect == questionsCorrect &&
          other.questionsIncorrect == questionsIncorrect &&
          other.timeSpent == timeSpent &&
          other.measuredTime == measuredTime &&
          other.grade == grade &&
          other.targetGrade == targetGrade;

  @override
  int get hashCode => Object.hash(exerciseId, finishedAt, questionsTotal,
      questionsCorrect, questionsIncorrect, timeSpent, measuredTime, grade,
      targetGrade);

  @override
  String toString() => 'ExerciseRun($exerciseId, $questionsCorrect/'
      '$questionsTotal, ${timeSpent.inSeconds}s'
      '${timeWasCapped ? ' capped from ${measuredTime.inSeconds}s' : ''})';
}

/// Everything done on one topic inside the period being looked at.
///
/// The grouping is by topic rather than by chapter or subject because a topic
/// is what StudyGo calls the thing being practised, and it is the level at
/// which "how long did that take" has an answer a parent recognises. The
/// chapter and subject travel along as a breadcrumb rather than as a level of
/// their own.
final class TopicSession {
  final int topicId;
  final String topicTitle;

  /// Null when StudyGo filed the attempt under no chapter, which happens.
  final int? chapterId;
  final String? chapterTitle;

  final int subjectId;
  final String subjectName;

  /// The exercises, oldest first.
  ///
  /// Chronological *within* a topic, where the order is the progression
  /// through a sitting and reading it forwards is the point. The topics
  /// themselves are ordered the other way — see
  /// `MetricsEngine.practiceBreakdown`.
  final List<ExerciseRun> runs;

  /// Totals, computed once rather than by a getter that walks [runs] on every
  /// rebuild. A list of these is rendered per frame.
  final Duration timeSpent;
  final int questionsAttempted;
  final int questionsCorrect;
  final int questionsIncorrect;

  /// How many of [runs] had their time cut down. See
  /// [ExerciseRun.timeWasCapped].
  final int runsWithCappedTime;

  /// Questions in this topic that came back neither right nor wrong. See
  /// [ExerciseRun.questionsUnanswered].
  final int questionsUnanswered;

  TopicSession({
    required this.topicId,
    required this.topicTitle,
    required this.chapterId,
    required this.chapterTitle,
    required this.subjectId,
    required this.subjectName,
    required List<ExerciseRun> runs,
  })  : assert(runs.isNotEmpty, 'a topic with no exercises is not a session'),
        runs = List.unmodifiable(runs),
        timeSpent = runs.fold(
          Duration.zero,
          (total, run) => total + run.timeSpent,
        ),
        questionsAttempted =
            runs.fold(0, (total, run) => total + run.questionsTotal),
        questionsCorrect =
            runs.fold(0, (total, run) => total + run.questionsCorrect),
        questionsIncorrect =
            runs.fold(0, (total, run) => total + run.questionsIncorrect),
        runsWithCappedTime = runs.where((run) => run.timeWasCapped).length,
        questionsUnanswered =
            runs.fold(0, (total, run) => total + run.questionsUnanswered);

  /// How many exercises were done on this topic.
  int get exerciseCount => runs.length;

  /// When the last of them was finished. Safe: the constructor asserts that a
  /// session always has at least one run, which is what makes this total
  /// rather than partial.
  DateTime get lastFinishedAt => runs.last.finishedAt;

  /// Correct over attempted, or null when nothing was attempted.
  double? get accuracy =>
      questionsAttempted == 0 ? null : questionsCorrect / questionsAttempted;

  /// Every question across every exercise on this topic, in the order they
  /// were served.
  Iterable<QuestionResult> get allQuestions =>
      runs.expand((run) => run.questions);

  /// Whether any exercise here had its questions fetched.
  ///
  /// Partial is possible and is treated as known: one exercise's questions
  /// arriving and another's failing still tells the reader something, and the
  /// screen shows per-exercise which is which.
  bool get questionDetailKnown =>
      runs.any((run) => run.questionDetailKnown);

  @override
  String toString() => 'TopicSession($topicTitle, $exerciseCount exercises, '
      '$questionsCorrect/$questionsAttempted, ${timeSpent.inMinutes}m)';
}
