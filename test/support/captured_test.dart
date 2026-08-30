import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/api/endpoints.dart';
import 'package:studygo_tracker/parser/events.dart';
import 'package:studygo_tracker/parser/parsers.dart';

import 'captured.dart';

/// Proves the values in `captured.dart` are the fixture's.
///
/// Without this the constants are just five builders' drift gathered into one
/// file — tidier, equally unchecked. The chain that makes them trustworthy
/// has two links: `parsers_test` proves the parser reads the fixture
/// correctly, and this proves the constants match what it read.
///
/// It asserts the whole object rather than field by field on purpose. A
/// per-field test only covers the fields someone remembered to list, and the
/// failure this guards against is a field nobody thought about.
void main() {
  test('the captured constants are exactly what the fixture parses to', () {
    final observedAt = DateTime.utc(2026, 8, 25, 12);
    final result = Parsers.exerciseResults(
      File('test/fixtures/exercise_results.json').readAsStringSync(),
      observedAt,
      endpoint: Endpoints.exerciseResults(capturedExerciseId),
    );

    expect(result.failures, isEmpty);

    expect(
      result.events.single,
      ExerciseAttempt(
        exerciseId: capturedExerciseId,
        topicId: capturedTopicId,
        topicTitle: capturedTopicTitle,
        chapterId: capturedChapterId,
        chapterTitle: capturedChapterTitle,
        subjectId: capturedSubjectId,
        subjectName: capturedSubjectName,
        finishedAt: capturedFinishedAt(),
        elapsedSeconds: capturedElapsedSeconds,
        questionsTotal: capturedQuestionsTotal,
        correctCount: capturedCorrectCount,
        incorrectCount: capturedIncorrectCount,
        percentage: capturedPercentage,
        localizedGrade: capturedLocalizedGrade,
        targetGrade: null,
        observedAt: observedAt,
      ),
      reason: 'a constant here no longer matches test/fixtures/'
          'exercise_results.json — update the constant, and expect the '
          'builders that use it to start describing the new capture',
    );
  });
}
