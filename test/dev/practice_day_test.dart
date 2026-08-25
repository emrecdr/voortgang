import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/dev/practice_day.dart';
import 'package:studygo_tracker/metrics/metric_types.dart';
import 'package:studygo_tracker/metrics/time_buckets.dart';

DailySummary summary({
  int attempts = 1,
  Duration time = Duration.zero,
  int questions = 0,
  int correct = 0,
}) =>
    DailySummary(
      bucket: CalendarDay(2026, 8, 23),
      attemptCount: attempts,
      timeSpent: time,
      questionsAttempted: questions,
      questionsCorrect: correct,
      questionsIncorrect: questions - correct,
      topicsPractised: attempts > 0 ? 1 : 0,
      chaptersTouched: attempts > 0 ? 1 : 0,
    );

void main() {
  group('classifyDay', () {
    test('no attempts is none', () {
      expect(classifyDay(summary(attempts: 0)), PracticeDay.none);
    });

    test('the real captured attempt counts as real practice', () {
      // 248 seconds, 3 questions — a complete exercise. Calling this "token"
      // would be the classifier lying to look strict.
      final day = summary(time: const Duration(seconds: 248), questions: 3);
      expect(classifyDay(day), PracticeDay.real);
    });

    test('a brief tap at one question is a token', () {
      final day = summary(time: const Duration(seconds: 40), questions: 1);
      expect(classifyDay(day), PracticeDay.token);
    });

    test('volume alone reaches real, however fast he was', () {
      // Fluency must not read as failure: ten quick correct answers are
      // practice even though they took under three minutes.
      final day = summary(time: const Duration(seconds: 90), questions: 10);
      expect(classifyDay(day), PracticeDay.real);
    });

    test('duration alone reaches real, on however few questions', () {
      final day = summary(time: const Duration(minutes: 12), questions: 2);
      expect(classifyDay(day), PracticeDay.real);
    });

    test('exactly on either threshold counts as real', () {
      expect(classifyDay(summary(time: realEffort)), PracticeDay.real);
      expect(classifyDay(summary(questions: realQuestions)), PracticeDay.real);
    });

    test('an attempt with no measured time or questions is still a token', () {
      // Defends against a zeroed payload reading as "none" and hiding the
      // fact that something was fetched at all.
      expect(classifyDay(summary()), PracticeDay.token);
    });
  });
}
