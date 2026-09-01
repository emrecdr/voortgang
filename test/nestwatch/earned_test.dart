import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/nestwatch/earned.dart';
import 'package:voortgang/parser/events.dart';

import '../support/captured.dart';

/// The pace floor is the whole design, so it is the most tested thing here.
/// Both exploits that shaped it are asserted directly: an abandoned exercise
/// earns nothing, and a mashed one earns nothing, while honest work at and
/// below the observed median earns.
void main() {
  // Built inline from the captured identity, like the other five builders in
  // this suite — the counts are chosen per test, which is exactly what this
  // feature turns on, so inheriting them would hide the point.
  ExerciseAttempt attempt({required int questions, required int seconds}) =>
      ExerciseAttempt(
        exerciseId: capturedExerciseId,
        topicId: capturedTopicId,
        topicTitle: capturedTopicTitle,
        chapterId: capturedChapterId,
        chapterTitle: capturedChapterTitle,
        subjectId: capturedSubjectId,
        subjectName: capturedSubjectName,
        finishedAt: DateTime.utc(2026, 8, 24, 10),
        elapsedSeconds: seconds,
        questionsTotal: questions,
        correctCount: 0,
        incorrectCount: questions,
        percentage: 0,
        localizedGrade: null,
        targetGrade: null,
        observedAt: DateTime.utc(2026, 8, 24, 18),
      );

  group('the pace floor separates practice from gaming', () {
    test('an abandoned exercise earns nothing, however long it was open', () {
      // Three questions, open four hours: the minutes exploit. Zero pace-valid
      // questions, because 4h/3q is far above the floor but the *count* is
      // what earns, and this is only three.
      final progress = EarnedProgress.of(
        [attempt(questions: 3, seconds: 4 * 3600)],
        required: 20,
      );
      expect(progress.honestQuestions, 3);
      expect(progress.earned, isFalse);
    });

    test('a mashed exercise earns nothing — fast questions do not count', () {
      // Twenty questions in sixty seconds is three seconds each, under the
      // eight-second floor, so none of them count.
      final progress = EarnedProgress.of(
        [attempt(questions: 20, seconds: 60)],
        required: 20,
      );
      expect(progress.honestQuestions, 0);
      expect(progress.earned, isFalse);
    });

    test('honest work at the median pace earns', () {
      // Twenty questions at twenty-four seconds each — the live-store median.
      final progress = EarnedProgress.of(
        [attempt(questions: 20, seconds: 20 * 24)],
        required: 20,
      );
      expect(progress.honestQuestions, 20);
      expect(progress.earned, isTrue);
    });

    test('exactly the floor counts; a hair under does not', () {
      // The boundary is `elapsed >= questions * 8`. Ten questions:
      final justOver = EarnedProgress.of([attempt(questions: 10, seconds: 80)]);
      final justUnder = EarnedProgress.of([attempt(questions: 10, seconds: 79)]);
      expect(justOver.honestQuestions, 10, reason: '80/10 = 8, at the floor');
      expect(justUnder.honestQuestions, 0, reason: '79/10 < 8, under it');
    });

    test('honest and mashed attempts in one day are judged apart', () {
      final progress = EarnedProgress.of([
        attempt(questions: 12, seconds: 12 * 30), // honest, counts
        attempt(questions: 20, seconds: 60), // mash, does not
      ]);
      expect(progress.honestQuestions, 12);
    });

    test('a zero-question attempt is skipped, not divided by', () {
      final progress = EarnedProgress.of([attempt(questions: 0, seconds: 0)]);
      expect(progress.honestQuestions, 0);
    });
  });

  group('the bar', () {
    test('defaults to 20 when the household set none', () {
      final progress = EarnedProgress.of([attempt(questions: 20, seconds: 600)]);
      expect(progress.required, EarnedProgress.defaultQuestions);
      expect(progress.earned, isTrue);
    });

    test('a household can set it lower', () {
      final progress = EarnedProgress.of(
        [attempt(questions: 8, seconds: 8 * 20)],
        required: 5,
      );
      expect(progress.earned, isTrue, reason: '8 honest questions clears a bar of 5');
    });
  });
}
