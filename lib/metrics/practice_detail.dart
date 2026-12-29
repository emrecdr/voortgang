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

import 'dart:math' as math;

import '../format/html.dart';
import '../parser/events.dart';

/// One answer StudyGo offered, and whether it was the right one.
///
/// The parser's type, re-exported rather than copied. The copy that stood here
/// justified itself by saying a screen importing `parser/events.dart` "would
/// have `QuestionOutcome` in scope, and the boundary this file exists to draw
/// would be a boundary the UI has already stepped over" — which was true in a
/// way the comment did not intend: `dashboard/dashboard_screen.dart` and
/// `dashboard/export_button.dart` already import that library, for
/// `StudyGoEvent`. The boundary was not being kept, and a duplicate type was
/// being paid for to defend it.
///
/// Re-exporting keeps what was actually wanted — a screen imports only this
/// layer — without a second `==`, a second `hashCode` and a mapper that would
/// silently drop any field added to one and not the other.
typedef QuestionChoice = QuestionOption;

/// One question, as it went — including what was answered.
///
/// **This type carries the child's answer, and that is a reversal.** Every
/// layer above the parser used to refuse it: the rule was "nothing a child
/// typed can reach a screen", and it was kept by types that had no field to
/// put it in.
///
/// The reason it changes here and not everywhere is the reason the rule
/// existed. `metrics.dart` states it as "one step from a chart and two from an
/// export" — the risk being answers reaching a PDF a teacher reads. That risk
/// is unchanged: `csv_export.dart` and `pdf_export.dart` do not import this
/// file, do not import `QuestionOutcome`, and say so in their own library
/// docs. The guarantee that mattered rests on those imports, not on this
/// type's fields.
///
/// What is left is a parent, on their own device, looking at their own child's
/// work — where "answered 4mm, the answer was 40" is a units slip that can be
/// helped with, and "1 wrong" is not. `TopicWeakSpot` and everything in
/// `focus.dart` still hold no answer text and still assert it.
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

  /// The question as StudyGo posed it, still in StudyGo's HTML.
  ///
  /// Null on anything parsed before version 3, which did not carry it. A
  /// replay fills it in from snapshots already on disk — no request needed.
  final String? body;

  /// Every answer StudyGo offered, correct ones marked. Empty when the
  /// question had none listed, or when it was parsed before version 3.
  final List<QuestionChoice> options;

  /// What was answered, one entry per answer StudyGo recorded.
  ///
  /// A list because a multiple-answer question has several, and matching a
  /// joined string against a single option is a match that can never succeed.
  /// Empty for a question answered by drawing, and for a skip.
  final List<String> givenAnswers;

  /// The first correct answer, per StudyGo. See [options] for the rest.
  final String? expectedAnswer;

  /// The topic StudyGo names at the question. Trimmed like [title], and null
  /// where it names none.
  final String? topicTitle;

  const QuestionResult({
    required this.questionId,
    required this.title,
    required this.wasCorrect,
    required this.wasSkipped,
    this.body,
    this.options = const [],
    this.givenAnswers = const [],
    this.expectedAnswer,
    this.topicTitle,
  });

  factory QuestionResult.of(QuestionOutcome outcome) => QuestionResult(
        questionId: outcome.questionId,
        title: outcome.title.trim(),
        wasCorrect: outcome.wasCorrect,
        wasSkipped: outcome.wasSkipped,
        body: outcome.questionBody,
        options: outcome.options,
        givenAnswers: outcome.givenAnswers,
        expectedAnswer: outcome.expectedAnswer,
        topicTitle: switch (outcome.topicTitle?.trim()) {
          '' => null,
          final title => title,
        },
      );

  /// Whether there is anything to show beyond the title and the verdict.
  bool get hasDetail =>
      questionTextKnown || givenAnswers.isNotEmpty;

  /// Every entry as one line, for a screen showing the answer rather than
  /// matching it. Null when nothing textual was recorded.
  String? get givenAnswer =>
      givenAnswers.isEmpty ? null : givenAnswers.join(', ');

  /// Whether [option] is one of the answers given.
  ///
  /// Compared as flattened text: StudyGo's `given_answers` carry no id linking
  /// them to `answers[]`, so text is the only join available. Per entry, which
  /// is the part that used to be impossible — the parser joined them first and
  /// layer 6 tried to unpick the result.
  bool wasGiven(QuestionChoice option) {
    String flatten(String value) =>
        plainText(value).replaceAll(RegExp(r'\s+'), '').toLowerCase();
    final wanted = flatten(option.display);
    return givenAnswers.any((given) => flatten(given) == wanted);
  }

  /// Whether the question itself was stored, as against only how it went.
  ///
  /// False for everything derived before parser version 3, which read
  /// `given_answers` for two booleans and kept neither the question nor the
  /// choices. The bodies were on disk the whole time; only the derivation
  /// discarded them, so a replay recovers this without a request. The screen
  /// says so rather than opening onto a question that is not there.
  bool get questionTextKnown => body != null || options.isNotEmpty;

  /// Answered, and answered wrongly. A skip is neither.
  bool get wasWrong => !wasSkipped && !wasCorrect;

  /// Still redacted here, for the reason `QuestionOutcome.toString` redacts:
  /// a `toString` ends up in logs and crash reports, which are the one place
  /// this content has no business being.
  @override
  String toString() => 'QuestionResult($questionId, '
      '${wasSkipped ? 'skipped' : wasCorrect ? 'right' : 'wrong'}'
      '${hasDetail ? ', detail redacted' : ''})';
}

/// How one exercise went.
typedef Score = ({int right, int wrong, int skipped});

/// How it went by the mark StudyGo puts on every answer, or null where the
/// marks do not come to its own number of questions and of right ones.
///
/// They do not when a tick-all question has one of its two right boxes ticked,
/// which no mark says, or when a question has no answer to carry one. Either
/// made an exercise look cleaner than it was.
Score? scoreByMarks({
  required int total,
  required int correct,
  required Iterable<({bool correct, bool skipped})> marks,
}) {
  // Skipped first: a skipped question still reports an `is_correct`, and
  // counting it as wrong too would charge the child twice for one thing they
  // did not do.
  final skipped = marks.where((mark) => mark.skipped).length;
  final right = marks.where((mark) => !mark.skipped && mark.correct).length;
  if (marks.length != total || right != correct) return null;
  return (right: right, wrong: total - right - skipped, skipped: skipped);
}

/// How it went by StudyGo's own two counters. What they leave of the total was
/// skipped — never less than nothing, which would be a claim about StudyGo's
/// bookkeeping.
Score scoreByCounters({
  required int total,
  required int correct,
  required int incorrect,
}) =>
    (
      right: correct,
      wrong: incorrect,
      skipped: math.max(0, total - correct - incorrect),
    );

/// How one topic went inside an exercise that covers several: a chapter test.
final class TopicResult {
  /// Null for the questions StudyGo names no topic at.
  final String? title;

  /// In the order StudyGo served them.
  final List<QuestionResult> questions;

  const TopicResult({required this.title, required this.questions});

  /// By the marks: StudyGo counts an exercise and not its topics. A skipped
  /// question is not a right one, whatever its mark says.
  int get right =>
      questions.where((q) => !q.wasSkipped && q.wasCorrect).length;

  int get skipped => questions.where((q) => q.wasSkipped).length;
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

  /// The count every screen gives: by the marks, which know which questions
  /// were skipped, or by the counters where the marks do not add up.
  Score get score =>
      _byMarks ??
      scoreByCounters(
          total: questionsTotal,
          correct: questionsCorrect,
          incorrect: questionsIncorrect);

  /// Whether the marks on [questions] come to StudyGo's own count.
  bool get marksAddUp => _byMarks != null;

  Score? get _byMarks => scoreByMarks(
        total: questionsTotal,
        correct: questionsCorrect,
        marks: [
          for (final q in questions)
            (correct: q.wasCorrect, skipped: q.wasSkipped),
        ],
      );

  /// The questions answered wrongly, in the order StudyGo served them.
  Iterable<QuestionResult> get wrongQuestions =>
      questions.where((q) => q.wasWrong);

  /// The questions left untried.
  Iterable<QuestionResult> get skippedQuestions =>
      questions.where((q) => q.wasSkipped);

  /// [questions] by topic, the weakest topic first, or empty where they do not
  /// name more than one: the count over all of them says it then.
  ///
  /// By title, which is all a question carries. See
  /// [QuestionOutcome.topicTitle].
  List<TopicResult> get topics {
    final byTitle = <String?, List<QuestionResult>>{};
    for (final question in questions) {
      (byTitle[question.topicTitle] ??= []).add(question);
    }
    if (byTitle.keys.nonNulls.length < 2) return const [];

    double share(TopicResult topic) => topic.right / topic.questions.length;
    final inOrder = [
      for (final MapEntry(key: title, value: questions) in byTitle.entries)
        TopicResult(title: title, questions: questions),
    ];
    // Topics that went as well as each other keep the order of the test, which
    // `sort` alone does not promise.
    final ranked = inOrder.indexed.toList()
      ..sort((a, b) {
        final byShare = share(a.$2).compareTo(share(b.$2));
        return byShare != 0 ? byShare : a.$1.compareTo(b.$1);
      });
    return [for (final (_, topic) in ranked) topic];
  }

  /// Whether StudyGo's figure was too large to believe and was cut down.
  bool get timeWasCapped => measuredTime > timeSpent;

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

/// Everything done on one topic inside the period being looked at, or one
/// chapter test.
///
/// A chapter test is a session of its own, one per test: it belongs to no
/// topic, and two tests of one chapter are two events a parent asks about
/// separately.
///
/// The grouping is by topic rather than by chapter or subject because a topic
/// is what StudyGo calls the thing being practised, and it is the level at
/// which "how long did that take" has an answer a parent recognises. The
/// chapter and subject travel along as a breadcrumb rather than as a level of
/// their own.
final class TopicSession {
  /// Null for a chapter test, as in [ExerciseAttempt.topicId].
  final int? topicId;
  final String? topicTitle;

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

  const TopicSession._({
    required this.topicId,
    required this.topicTitle,
    required this.chapterId,
    required this.chapterTitle,
    required this.subjectId,
    required this.subjectName,
    required this.runs,
    required this.timeSpent,
    required this.questionsAttempted,
    required this.questionsCorrect,
    required this.questionsIncorrect,
    required this.runsWithCappedTime,
  });

  /// Totals accumulated in one pass.
  ///
  /// An initialiser list cannot hold a loop, so six stored totals meant six
  /// separate walks of the same list and a seventh total would have meant a
  /// seventh walk. A factory can loop, which makes adding one a line inside an
  /// existing loop rather than another pass.
  factory TopicSession({
    required int? topicId,
    required String? topicTitle,
    required int? chapterId,
    required String? chapterTitle,
    required int subjectId,
    required String subjectName,
    required List<ExerciseRun> runs,
  }) {
    assert(runs.isNotEmpty, 'a topic with no exercises is not a session');

    var time = Duration.zero;
    var attempted = 0;
    var correct = 0;
    var incorrect = 0;
    var capped = 0;
    for (final run in runs) {
      time += run.timeSpent;
      attempted += run.questionsTotal;
      correct += run.questionsCorrect;
      incorrect += run.questionsIncorrect;
      if (run.timeWasCapped) capped++;
    }

    return TopicSession._(
      topicId: topicId,
      topicTitle: topicTitle,
      chapterId: chapterId,
      chapterTitle: chapterTitle,
      subjectId: subjectId,
      subjectName: subjectName,
      runs: List.unmodifiable(runs),
      timeSpent: time,
      questionsAttempted: attempted,
      questionsCorrect: correct,
      questionsIncorrect: incorrect,
      runsWithCappedTime: capped,
    );
  }

  /// Whether this is the test of a whole chapter rather than a topic.
  bool get isChapterTest => topicId == null;

  /// How many exercises were done on this topic.
  int get exerciseCount => runs.length;

  /// When the last of them was finished. Safe: the constructor asserts that a
  /// session always has at least one run, which is what makes this total
  /// rather than partial.
  DateTime get lastFinishedAt => runs.last.finishedAt;

  /// Correct over attempted, or null when nothing was attempted.
  double? get accuracy =>
      questionsAttempted == 0 ? null : questionsCorrect / questionsAttempted;

  /// How long one right answer took, on average, or null when there were
  /// none.
  ///
  /// The only number on this screen that relates effort to outcome, and the
  /// gap it fills is real: twenty minutes for four questions and four minutes
  /// for twenty are completely different evenings, and until this existed the
  /// app showed both halves as separate totals — the one presentation that
  /// hides the relationship between them.
  ///
  /// Per *correct* answer rather than per question, deliberately. Pace alone
  /// says how fast he moved; this says what the time bought, which is the
  /// thing a parent can act on. A topic where every answer costs three
  /// minutes is one to sit down with even when the accuracy looks fine.
  ///
  /// Built on [timeSpent] rather than the measured figure, so an exercise
  /// left open over lunch does not read as an hour of struggle. `ExerciseRun`
  /// already decided where the ceiling is and why; this inherits that
  /// decision rather than making a second one.
  ///
  /// Null rather than zero when nothing was right, as everywhere in this
  /// layer: an evening that produced no correct answers did not take zero
  /// seconds per correct answer, and there is no honest number to print.
  Duration? get timePerCorrectAnswer => questionsCorrect == 0
      ? null
      : Duration(
          milliseconds: timeSpent.inMilliseconds ~/ questionsCorrect,
        );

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
  String toString() => 'TopicSession('
      '${topicTitle ?? 'test of $chapterTitle'}, $exerciseCount exercises, '
      '$questionsCorrect/$questionsAttempted, ${timeSpent.inMinutes}m)';
}
