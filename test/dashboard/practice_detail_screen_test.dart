import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/dashboard/practice_detail_screen.dart';
import 'package:studygo_tracker/dashboard/questions_screen.dart';
import 'package:studygo_tracker/metrics/metrics.dart';
import 'package:studygo_tracker/metrics/practice_detail.dart';
import 'package:studygo_tracker/metrics/time_buckets.dart';
import 'package:studygo_tracker/parser/events.dart';

/// Every string rendered anywhere in the tree, joined.
///
/// Written against the rendered tree rather than the value objects, because
/// "can a person see this" is only answerable about what was actually painted.
/// The same reasoning as `test/sync_panel_test.dart`'s token check.

import '../metrics/time_buckets_test.dart' show EuropeAmsterdam;

/// The drill-down screen.
///
/// Built from real [TopicSession]s rather than from hand-made ones, so the
/// screen is exercised against what the engine actually produces — including
/// the capping, which is the one number here a reader could be misled by.
void main() {
  const engine = MetricsEngine(TimeBuckets(EuropeAmsterdam()));
  final aug25 = CalendarDay(2026, 8, 25);

  ExerciseAttempt attempt({
    required DateTime finishedAt,
    int exerciseId = 1,
    int topicId = 1620,
    String topicTitle = 'De afstand van een punt tot een lijn',
    String? chapterTitle = 'Geodriehoek en passer',
    String subjectName = 'Wiskunde',
    int elapsedSeconds = 240,
    int questionsTotal = 10,
    int correctCount = 8,
    int? incorrectCount,
    String? grade,
    String? targetGrade,
  }) =>
      ExerciseAttempt(
        exerciseId: exerciseId,
        topicId: topicId,
        topicTitle: topicTitle,
        chapterId: chapterTitle == null ? null : 162,
        chapterTitle: chapterTitle,
        subjectId: 28,
        subjectName: subjectName,
        finishedAt: finishedAt,
        elapsedSeconds: elapsedSeconds,
        questionsTotal: questionsTotal,
        correctCount: correctCount,
        incorrectCount: incorrectCount ?? questionsTotal - correctCount,
        percentage:
            questionsTotal == 0 ? 0 : (correctCount * 100) ~/ questionsTotal,
        localizedGrade: grade,
        targetGrade: targetGrade,
        observedAt: DateTime.utc(2026, 8, 26, 6),
      );

  Future<void> pump(WidgetTester tester, List<StudyGoEvent> events) =>
      tester.pumpWidget(MaterialApp(
        home: PracticeDetailScreen(
          title: '25 Aug',
          sessions:
              engine.practiceBreakdown(events, from: aug25, to: aug25),
          buckets: const TimeBuckets(EuropeAmsterdam()),
        ),
      ));

  testWidgets('names the period it was opened for', (tester) async {
    await pump(tester, [attempt(finishedAt: DateTime.utc(2026, 8, 25, 7))]);
    expect(find.text('25 Aug'), findsOneWidget);
  });

  testWidgets('shows the topic, its breadcrumb and its totals',
      (tester) async {
    await pump(tester, [
      attempt(
          exerciseId: 1,
          finishedAt: DateTime.utc(2026, 8, 25, 7, 14),
          questionsTotal: 10,
          correctCount: 8,
          elapsedSeconds: 240),
      attempt(
          exerciseId: 2,
          finishedAt: DateTime.utc(2026, 8, 25, 7, 22),
          questionsTotal: 5,
          correctCount: 4,
          elapsedSeconds: 120),
    ]);

    expect(find.text('De afstand van een punt tot een lijn'), findsOneWidget);
    expect(find.text('Wiskunde › Geodriehoek en passer'), findsOneWidget);
    // Twice: once in the overview at the top and once on the topic itself.
    // With a single topic those are the same numbers, which is the point —
    // the detail has to add up to the total it was opened from.
    expect(
      find.textContaining('12 of 15 questions right'),
      findsNWidgets(2),
    );
    expect(find.textContaining('6 minutes'), findsWidgets);
    expect(find.textContaining('2 exercises'), findsWidgets);
  });

  testWidgets('lists each exercise with the wall-clock time it finished',
      (tester) async {
    // 07:14 UTC is 09:14 in Amsterdam, which is the time the household reads.
    // The screen must never reach for toLocal(); the zone travels with the
    // engine.
    await pump(tester, [
      attempt(exerciseId: 1, finishedAt: DateTime.utc(2026, 8, 25, 7, 14)),
      attempt(exerciseId: 2, finishedAt: DateTime.utc(2026, 8, 25, 7, 22)),
    ]);

    expect(find.text('09:14'), findsOneWidget);
    expect(find.text('09:22'), findsOneWidget);
  });

  testWidgets('says right and wrong per exercise, not just a percentage',
      (tester) async {
    await pump(tester, [
      attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          questionsTotal: 10,
          correctCount: 8),
    ]);

    expect(find.textContaining('8 right, 2 wrong'), findsOneWidget);
  });

  testWidgets('a topic with no chapter shows the subject alone',
      (tester) async {
    await pump(tester, [
      attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7), chapterTitle: null),
    ]);

    expect(find.text('Wiskunde'), findsOneWidget);
    expect(find.textContaining('›'), findsNothing);
  });

  testWidgets("StudyGo's grade is attributed to StudyGo", (tester) async {
    await pump(tester, [
      attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          grade: '8,2',
          targetGrade: '7,0'),
    ]);

    expect(find.textContaining('StudyGo graded it 8,2'), findsOneWidget);
    expect(find.textContaining('target of 7,0'), findsOneWidget);
  });

  group('an exercise left open too long', () {
    final overnight = [
      attempt(
        finishedAt: DateTime.utc(2026, 8, 25, 7),
        questionsTotal: 10,
        elapsedSeconds: 30000,
      ),
    ];

    testWidgets('shows what was counted and what StudyGo reported',
        (tester) async {
      // A total can absorb one absurd figure. A row naming a single exercise
      // cannot — the reader is looking straight at the thing it is about, so
      // the screen says both numbers rather than quietly showing the ceiling.
      await pump(tester, overnight);

      expect(find.textContaining('Left open for'), findsOneWidget);
      expect(find.textContaining('8 hours 20 minutes'), findsOneWidget);
      expect(find.textContaining('counted as 50 minutes'), findsOneWidget);
    });

    testWidgets('is explained once at the top as well', (tester) async {
      await pump(tester, overnight);
      expect(
        find.textContaining('left open far longer than it was worked on'),
        findsOneWidget,
      );
    });

    testWidgets('and an ordinary day says nothing about capping',
        (tester) async {
      await pump(tester, [attempt(finishedAt: DateTime.utc(2026, 8, 25, 7))]);
      expect(find.textContaining('left open'), findsNothing);
      expect(find.textContaining('Left open'), findsNothing);
    });
  });

  group('which questions were missed', () {
    QuestionOutcome outcome({
      required int questionId,
      String title = 'Teken de afstand ',
      bool correct = false,
      bool skipped = false,
    }) =>
        QuestionOutcome(
          exerciseId: 1,
          questionId: questionId,
          questionType: 'Question::InYourMind',
          title: title,
          wasCorrect: correct,
          wasSkipped: skipped,
          givenAnswer: 'DRIEHOEK-TYPED-BY-THE-CHILD',
          expectedAnswer: 'THE-MODEL-ANSWER',
          observedAt: DateTime.utc(2026, 8, 26),
        );

    testWidgets('names them rather than only counting them', (tester) async {
      // The point of the screen, one level down: "two wrong" is a number;
      // "got the two on drawing the distance wrong" is something to act on.
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 1, correct: true, title: 'Noem de formule'),
        outcome(questionId: 2, title: 'Teken de afstand '),
      ]);

      expect(find.textContaining('Got wrong: Teken de afstand'),
          findsOneWidget);
      // A question answered correctly is not something to act on.
      expect(find.textContaining('Noem de formule'), findsNothing);
    });

    testWidgets('keeps a skip apart from a wrong answer', (tester) async {
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 2, title: 'Teken de afstand'),
        outcome(questionId: 3, skipped: true, title: 'Bereken de hoek'),
      ]);

      expect(find.textContaining('Got wrong: Teken de afstand'),
          findsOneWidget);
      expect(find.textContaining('Skipped: Bereken de hoek'), findsOneWidget);
    });

    testWidgets('says nothing when the questions were never fetched',
        (tester) async {
      // Silence is the honest rendering of "not known". Printing that nothing
      // was missed, from a response that never arrived, would be the app
      // inventing good news.
      await pump(tester, [
        attempt(
            finishedAt: DateTime.utc(2026, 8, 25, 7),
            questionsTotal: 10,
            correctCount: 8),
      ]);

      expect(find.textContaining('2 wrong'), findsOneWidget);
      expect(find.textContaining('Got wrong:'), findsNothing);
      expect(find.textContaining('Skipped:'), findsNothing);
    });

    testWidgets('a question StudyGo gave no label is still listed',
        (tester) async {
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 4471, title: '   '),
      ]);
      expect(find.textContaining('Question 4471'), findsOneWidget);
    });

    testWidgets('nothing the child typed reaches the screen', (tester) async {
      // The constraint `focus.dart` states as "nothing a child typed can reach
      // this file", asserted against the rendered tree rather than against the
      // value objects — what a person can see is the only form of the question
      // that matters. `QuestionResult` has no field for an answer, so this
      // test is guarding the boundary rather than a habit.
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 2, title: 'Teken de afstand'),
        outcome(questionId: 3, skipped: true),
      ]);

      final painted = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .join(' | ');
      expect(painted, contains('Teken de afstand'),
          reason: 'the label should be there, so the check below means something');
      expect(painted, isNot(contains('DRIEHOEK-TYPED-BY-THE-CHILD')));
      expect(painted, isNot(contains('THE-MODEL-ANSWER')));
    });
  });

  group('opening the questions behind a count', () {
    QuestionOutcome q({
      required int questionId,
      int exerciseId = 1,
      bool correct = false,
    }) =>
        QuestionOutcome(
          exerciseId: exerciseId,
          questionId: questionId,
          questionType: 'Question::InYourMind',
          title: 'Bereken de afstand',
          wasCorrect: correct,
          wasSkipped: false,
          givenAnswer: null,
          expectedAnswer: null,
          observedAt: DateTime.utc(2026, 8, 26),
        );

    testWidgets('tapping an exercise count opens its questions',
        (tester) async {
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        q(questionId: 1, correct: true),
        q(questionId: 2),
      ]);

      await tester.tap(find.textContaining('8 right, 2 wrong'));
      await tester.pumpAndSettle();

      expect(find.byType(QuestionsScreen), findsOneWidget);
      // Titled the same as the screen it was opened from, so two screens
      // cannot name one topic two ways.
      expect(find.text('De afstand van een punt tot een lijn'), findsWidgets);
    });

    testWidgets('the count is inert when there is nothing behind it',
        (tester) async {
      // An exercise whose questions were never fetched. A control that opened
      // an empty screen would read as the app having lost them.
      await pump(tester, [attempt(finishedAt: DateTime.utc(2026, 8, 25, 7))]);

      await tester.tap(find.textContaining('8 right, 2 wrong'));
      await tester.pumpAndSettle();
      expect(find.byType(QuestionsScreen), findsNothing);
    });

    testWidgets('a topic with several exercises offers all of them at once',
        (tester) async {
      await pump(tester, [
        attempt(exerciseId: 1, finishedAt: DateTime.utc(2026, 8, 25, 7)),
        attempt(exerciseId: 2, finishedAt: DateTime.utc(2026, 8, 25, 8)),
        q(questionId: 1, exerciseId: 1, correct: true),
        q(questionId: 2, exerciseId: 2),
      ]);

      await tester.tap(find.textContaining('All 2 questions on this topic'));
      await tester.pumpAndSettle();

      expect(find.byType(QuestionsScreen), findsOneWidget);
      // Both exercises are on the page, each under its own time.
      expect(find.textContaining('Finished 09:00'), findsOneWidget);
      expect(find.textContaining('Finished 10:00'), findsOneWidget);
    });

    testWidgets('one exercise gets no second way in', (tester) async {
      // With a single exercise the row above already opens exactly these
      // questions; a second control would be a second thing to read.
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        q(questionId: 1, correct: true),
      ]);
      expect(find.textContaining('on this topic'), findsNothing);
    });
  });

  group('the time column', () {
    /// Whether [finder]'s text was given at least the width it wanted.
    ///
    /// `find.text` matches a wrapped string just as happily as an unwrapped
    /// one, and `Text` wraps rather than overflowing, so neither the widget
    /// finder nor an exception can see this. It has to be measured.
    void expectOnOneLine(WidgetTester tester, Finder finder) {
      final rendered = tester.getSize(finder);
      final wanted = (tester.renderObject(finder) as RenderBox)
          .getMaxIntrinsicWidth(double.infinity);
      expect(rendered.width, greaterThanOrEqualTo(wanted - 0.5),
          reason: 'the time wrapped: given ${rendered.width}px, wanted '
              '${wanted}px');
    }

    testWidgets('does not wrap at the default text size', (tester) async {
      // It did. A `SizedBox(width: 44)` held a string that wants 62px, so
      // every row read "09:" over "14" — on every device, at the default
      // scale, past a widget test that only asked whether the text was there.
      await pump(tester, [
        attempt(exerciseId: 1, finishedAt: DateTime.utc(2026, 8, 25, 7, 14)),
      ]);
      expectOnOneLine(tester, find.text('09:14'));
    });

    testWidgets('does not wrap when the reader has scaled the text up',
        (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
          child: PracticeDetailScreen(
            title: '25 Aug',
            sessions: engine.practiceBreakdown(
              [attempt(finishedAt: DateTime.utc(2026, 8, 25, 7, 14))],
              from: aug25,
              to: aug25,
            ),
            buckets: const TimeBuckets(EuropeAmsterdam()),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expectOnOneLine(tester, find.text('09:14'));
      // And nothing overflowed sideways instead, which is the failure the
      // first attempt at this fix traded for the wrapping.
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('names the questions StudyGo counted but did not score',
      (tester) async {
    // StudyGo reports the three counts independently. Ten questions, seven
    // right and two wrong leaves one unaccounted for, and a row that says
    // "7 right, 2 wrong" under a heading saying "7 of 10" reads as the app
    // having lost it.
    await pump(tester, [
      attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          questionsTotal: 10,
          correctCount: 7,
          incorrectCount: 2),
    ]);

    expect(find.textContaining('7 right, 2 wrong, 1 unanswered'),
        findsOneWidget);
  });

  testWidgets('and stays quiet when the counts do reconcile', (tester) async {
    await pump(tester, [
      attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          questionsTotal: 10,
          correctCount: 8),
    ]);
    expect(find.textContaining('unanswered'), findsNothing);
  });

  testWidgets('a period with nothing in it says so rather than showing zeros',
      (tester) async {
    await pump(tester, []);
    expect(find.textContaining('No exercises finished'), findsOneWidget);
  });

  testWidgets('folds all but the most recent topic once there are many',
      (tester) async {
    // Thirty open topics is a wall of rows with the summary buried in it.
    final many = [
      for (var i = 0; i < PracticeDetailScreen.expandAllUpTo + 2; i++)
        attempt(
          exerciseId: i,
          topicId: i,
          topicTitle: 'Topic $i',
          finishedAt: DateTime.utc(2026, 8, 25, 7 + i),
        ),
    ];
    await pump(tester, many);

    // Five topics at 07:00..11:00 UTC, which is 09:00..13:00 in Amsterdam.
    // The newest is open, so its exercise row is on screen; the others are
    // folded, so theirs are not.
    expect(find.text('13:00'), findsOneWidget);
    expect(find.text('09:00'), findsNothing);
  });

  testWidgets('leaves every topic open when there are only a few',
      (tester) async {
    await pump(tester, [
      attempt(
          exerciseId: 1,
          topicId: 1,
          topicTitle: 'One',
          finishedAt: DateTime.utc(2026, 8, 25, 7)),
      attempt(
          exerciseId: 2,
          topicId: 2,
          topicTitle: 'Two',
          finishedAt: DateTime.utc(2026, 8, 25, 8)),
    ]);

    expect(find.text('09:00'), findsOneWidget);
    expect(find.text('10:00'), findsOneWidget);
  });
}
