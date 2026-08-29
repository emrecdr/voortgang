import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/dashboard/questions_screen.dart';
import 'package:studygo_tracker/metrics/metrics.dart';
import 'package:studygo_tracker/metrics/practice_detail.dart';
import 'package:studygo_tracker/metrics/time_buckets.dart';
import 'package:studygo_tracker/parser/events.dart';

import '../metrics/time_buckets_test.dart' show EuropeAmsterdam;

/// The third screen down: which questions, and how each went.
void main() {
  const engine = MetricsEngine(TimeBuckets(EuropeAmsterdam()));
  final aug25 = CalendarDay(2026, 8, 25);

  ExerciseAttempt attempt({
    required DateTime finishedAt,
    int exerciseId = 1,
    int questionsTotal = 3,
    int correctCount = 2,
  }) =>
      ExerciseAttempt(
        exerciseId: exerciseId,
        topicId: 1620,
        topicTitle: 'De afstand van een punt tot een lijn',
        chapterId: 162,
        chapterTitle: 'Geodriehoek en passer',
        subjectId: 28,
        subjectName: 'Wiskunde',
        finishedAt: finishedAt,
        elapsedSeconds: 240,
        questionsTotal: questionsTotal,
        correctCount: correctCount,
        incorrectCount: questionsTotal - correctCount,
        percentage: 67,
        localizedGrade: null,
        targetGrade: null,
        observedAt: DateTime.utc(2026, 8, 26),
      );

  QuestionOutcome outcome({
    required int questionId,
    int exerciseId = 1,
    String title = 'Bereken de afstand',
    bool correct = false,
    bool skipped = false,
  }) =>
      QuestionOutcome(
        exerciseId: exerciseId,
        questionId: questionId,
        questionType: 'Question::InYourMind',
        title: title,
        wasCorrect: correct,
        wasSkipped: skipped,
        givenAnswer: 'TYPED-BY-THE-CHILD',
        expectedAnswer: 'THE-MODEL-ANSWER',
        observedAt: DateTime.utc(2026, 8, 26),
      );

  List<TopicSession> sessionsOf(List<StudyGoEvent> events) =>
      engine.practiceBreakdown(events, from: aug25, to: aug25);

  Future<void> pump(WidgetTester tester, List<StudyGoEvent> events) {
    final session = sessionsOf(events).single;
    return tester.pumpWidget(MaterialApp(
      home: QuestionsScreen(
        title: session.topicTitle,
        runs: session.runs,
        buckets: const TimeBuckets(EuropeAmsterdam()),
      ),
    ));
  }

  testWidgets('counts the three states apart', (tester) async {
    await pump(tester, [
      attempt(finishedAt: DateTime.utc(2026, 8, 25, 7), questionsTotal: 4),
      outcome(questionId: 1, correct: true),
      outcome(questionId: 2, correct: true),
      outcome(questionId: 3),
      outcome(questionId: 4, skipped: true),
    ]);

    expect(find.textContaining('4 questions · 2 right, 1 wrong, 1 skipped'),
        findsOneWidget);
  });

  testWidgets('leaves skipped out of the headline when there are none',
      (tester) async {
    await pump(tester, [
      attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
      outcome(questionId: 1, correct: true),
      outcome(questionId: 2),
    ]);
    expect(find.textContaining('skipped'), findsNothing);
  });

  testWidgets('names every question, right ones included', (tester) async {
    // The wrong ones are why a reader came, but a list that showed only those
    // could not be checked against the count above it.
    await pump(tester, [
      attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
      outcome(questionId: 1, correct: true, title: 'Teken de afstand'),
      outcome(questionId: 2, title: 'Bereken de afstand'),
    ]);

    expect(find.text('Teken de afstand'), findsOneWidget);
    expect(find.text('Bereken de afstand'), findsOneWidget);
  });

  testWidgets('labels the exceptions and lets a check mark speak for itself',
      (tester) async {
    await pump(tester, [
      attempt(finishedAt: DateTime.utc(2026, 8, 25, 7), questionsTotal: 3),
      outcome(questionId: 1, correct: true),
      outcome(questionId: 2),
      outcome(questionId: 3, skipped: true),
    ]);

    expect(find.text('Wrong'), findsOneWidget);
    expect(find.text('Skipped'), findsOneWidget);
    // Thirty rows each captioned "Right" is thirty lines to skip past.
    expect(find.text('Right'), findsNothing);
  });

  testWidgets('a screen reader still hears all three states', (tester) async {
    // The word is dropped from the correct rows visually, not semantically.
    final handle = tester.ensureSemantics();
    await pump(tester, [
      attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
      outcome(questionId: 1, correct: true, title: 'Teken de afstand'),
      outcome(questionId: 2, title: 'Bereken de afstand'),
    ]);

    expect(find.bySemanticsLabel('Right: Teken de afstand'), findsOneWidget);
    expect(find.bySemanticsLabel('Wrong: Bereken de afstand'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('heads each exercise only when there is more than one',
      (tester) async {
    await pump(tester, [
      attempt(exerciseId: 1, finishedAt: DateTime.utc(2026, 8, 25, 7)),
      outcome(questionId: 1, exerciseId: 1, correct: true),
    ]);
    expect(find.textContaining('Finished'), findsNothing);

    await pump(tester, [
      attempt(exerciseId: 1, finishedAt: DateTime.utc(2026, 8, 25, 7)),
      attempt(exerciseId: 2, finishedAt: DateTime.utc(2026, 8, 25, 8)),
      outcome(questionId: 1, exerciseId: 1, correct: true),
      outcome(questionId: 2, exerciseId: 2),
    ]);
    expect(find.textContaining('Finished 09:00'), findsOneWidget);
    expect(find.textContaining('Finished 10:00'), findsOneWidget);
  });

  testWidgets('says which exercises are missing rather than looking complete',
      (tester) async {
    // One exercise fetched, one not. Listing only the fetched one without
    // saying so would present a partial page as the whole story.
    await pump(tester, [
      attempt(exerciseId: 1, finishedAt: DateTime.utc(2026, 8, 25, 7)),
      attempt(exerciseId: 2, finishedAt: DateTime.utc(2026, 8, 25, 8)),
      outcome(questionId: 1, exerciseId: 1, correct: true),
    ]);

    expect(
      find.textContaining('One other exercise on this topic has not had its '
          'questions fetched'),
      findsOneWidget,
    );
  });

  testWidgets('a topic with nothing fetched explains itself', (tester) async {
    await pump(tester, [attempt(finishedAt: DateTime.utc(2026, 8, 25, 7))]);
    expect(find.textContaining('have not been fetched yet'), findsOneWidget);
    expect(find.textContaining('Sync again'), findsOneWidget);
  });

  testWidgets('nothing the child typed reaches this screen either',
      (tester) async {
    // Asserted here as well as one screen up. `QuestionResult` has no field
    // for an answer, so this guards the boundary rather than the habit — but
    // this is the screen a future edit would be most tempted to enrich.
    await pump(tester, [
      attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
      outcome(questionId: 1, title: 'Bereken de afstand'),
    ]);

    final painted = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .join(' | ');
    expect(painted, contains('Bereken de afstand'));
    expect(painted, isNot(contains('TYPED-BY-THE-CHILD')));
    expect(painted, isNot(contains('THE-MODEL-ANSWER')));
  });
}
