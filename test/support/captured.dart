/// The one attempt StudyGo really served, as named values.
///
/// Five test files build `ExerciseAttempt`s, and each says its defaults come
/// from the captured fixture. For the counts that was never quite true and
/// was never meant to be — 10 questions with 5 right is chosen so a reader
/// can check "50%" by eye, where the real capture is 2 of 3 reported as 66.
/// That is a good reason to differ.
///
/// The *identity* fields had no such reason and had drifted anyway: three of
/// the five defaulted to `'De afstand van een punt tot een lijn'`, dropping
/// the `(MW)` the capture actually carries. Nothing failed. The screens under
/// test rendered, and asserted, a title StudyGo has never sent.
///
/// So the identity of the captured attempt lives here once, and
/// `captured_test.dart` parses `test/fixtures/exercise_results.json` and
/// proves these values are that file's. A fixture re-capture that changes a
/// title now fails one test with a name that says so, instead of leaving five
/// builders quietly describing something that no longer exists.
///
/// `observedAt` is deliberately *not* here: it is when the app fetched the
/// attempt, not a property of the attempt, and every file picks one to suit
/// the recency arithmetic it is checking.
///
/// The counts below *are* here, but nothing forces a builder to take them.
/// A test checking round arithmetic should override them openly — 10
/// questions with 5 right, so a reader can verify "50%" by eye — rather than
/// inherit 2-of-3-reported-as-66 by accident. Use the constants when you mean
/// "what StudyGo really sent"; pass your own when you mean "a number I chose".
library;

import 'package:voortgang/parser/events.dart';

/// The exercise the capture is of. Its id comes from `topic_detail.json`,
/// which is where the app learns it before fetching the results.
const int capturedExerciseId = 409016402;

const int capturedTopicId = 1620;

/// Note the `(MW)` — "Moderne wiskunde", the textbook. This is the suffix
/// three builders had lost.
const String capturedTopicTitle = 'De afstand van een punt tot een lijn (MW)';

const int capturedChapterId = 162;
const String capturedChapterTitle = 'Geodriehoek en passer';
const int capturedSubjectId = 28;
const String capturedSubjectName = 'Wiskunde';

/// StudyGo's own numbers for this attempt, kept apart from the identity above
/// because a test that wants round arithmetic should override them openly
/// rather than inherit them by accident.
const int capturedElapsedSeconds = 248;
const int capturedQuestionsTotal = 3;
const int capturedCorrectCount = 2;
const int capturedIncorrectCount = 1;

/// 2 of 3 reported as 66, not 67: StudyGo truncates rather than rounds.
const int capturedPercentage = 66;

const String capturedLocalizedGrade = '7';

/// `DateTime` has no const constructor, so this is a function rather than the
/// constant it would otherwise be.
DateTime capturedFinishedAt() => DateTime.utc(2026, 8, 23, 15, 59, 20);

/// A finished chapter test: an attempt that names a chapter and no topic, as
/// StudyGo sent one on 2026-12-22. The numbers are made up.
ExerciseAttempt chapterTest({
  required DateTime finishedAt,
  int exerciseId = 9001,
  int chapterId = capturedChapterId,
  String chapterTitle = capturedChapterTitle,
  int elapsedSeconds = 300,
  int questionsTotal = 12,
  int correctCount = 9,
  DateTime? observedAt,
}) =>
    ExerciseAttempt(
      exerciseId: exerciseId,
      topicId: null,
      topicTitle: null,
      chapterId: chapterId,
      chapterTitle: chapterTitle,
      subjectId: capturedSubjectId,
      subjectName: capturedSubjectName,
      finishedAt: finishedAt,
      elapsedSeconds: elapsedSeconds,
      questionsTotal: questionsTotal,
      correctCount: correctCount,
      incorrectCount: questionsTotal - correctCount,
      percentage: (correctCount * 100) ~/ questionsTotal,
      localizedGrade: '7,8',
      targetGrade: '8,5',
      observedAt: observedAt ?? DateTime.utc(2026, 8, 26, 6),
    );

/// One question of a [chapterTest]. StudyGo names the topic at each of them,
/// by its title alone.
QuestionOutcome chapterTestQuestion(
  int questionId, {
  required String? topicTitle,
  bool correct = false,
  bool skipped = false,
  int exerciseId = 9001,
}) =>
    QuestionOutcome(
      exerciseId: exerciseId,
      questionId: questionId,
      questionType: 'Question::InYourMind',
      title: 'Vraag $questionId',
      wasCorrect: correct,
      wasSkipped: skipped,
      givenAnswers: const ['TYPED-BY-THE-CHILD'],
      expectedAnswer: 'THE-MODEL-ANSWER',
      topicTitle: topicTitle,
      observedAt: DateTime.utc(2026, 8, 26, 6),
    );
