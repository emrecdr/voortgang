import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/practice_detail_screen.dart';
import 'package:voortgang/dashboard/questions_screen.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/practice_detail.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/parser/events.dart';

/// Every string rendered anywhere in the tree, joined.
///
/// Written against the rendered tree rather than the value objects, because
/// "can a person see this" is only answerable about what was actually painted.
/// The same reasoning as `test/sync_panel_test.dart`'s token check.

import '../metrics/time_buckets_test.dart' show EuropeAmsterdam;
import '../support/screen_text.dart';
import '../support/captured.dart';
import '../support/localised.dart';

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
    int topicId = capturedTopicId,
    String topicTitle = capturedTopicTitle,
    String? chapterTitle = capturedChapterTitle,
    String subjectName = capturedSubjectName,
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
        chapterId: chapterTitle == null ? null : capturedChapterId,
        chapterTitle: chapterTitle,
        subjectId: capturedSubjectId,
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

  Future<void> pump(WidgetTester tester, List<StudyGoEvent> events,
          {void Function(int, String)? onAboutTopic, CalendarDay? from}) =>
      tester.pumpWidget(localisedApp(
        home: PracticeDetailScreen(
          title: '25 Aug',
          sessions: engine.practiceBreakdown(events,
              from: from ?? aug25, to: aug25),
          buckets: const TimeBuckets(EuropeAmsterdam()),
          referenceDay: aug25,
          oneDay: from == null,
          onAboutTopic: onAboutTopic,
        ),
      ));

  testWidgets('a topic can say what it is about, and a chapter test cannot',
      (tester) async {
    final asked = <(int, String)>[];
    await pump(
      tester,
      [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        chapterTest(finishedAt: DateTime.utc(2026, 8, 25, 8)),
      ],
      onAboutTopic: (id, title) => asked.add((id, title)),
    );

    await tester.tap(find.text('What is this topic about?'));
    expect(asked, [(capturedTopicId, capturedTopicTitle)]);
  });

  testWidgets('a week says on which day each exercise was', (tester) async {
    // "17:59" in a week or a month is a time without a day.
    await pump(
      tester,
      [
        attempt(exerciseId: 1, finishedAt: DateTime.utc(2025, 12, 30, 7)),
        attempt(exerciseId: 2, finishedAt: DateTime.utc(2026, 8, 24, 7)),
        attempt(exerciseId: 3, finishedAt: DateTime.utc(2026, 8, 24, 8)),
        attempt(exerciseId: 4, finishedAt: DateTime.utc(2026, 8, 25, 7)),
      ],
      from: CalendarDay(2025, 12, 1),
    );

    double top(Finder finder) => tester.getTopLeft(finder).dy;
    final monday = find.text('24 Aug');
    expect(find.text('30 Dec 2025'), findsOneWidget,
        reason: 'the year where it is another one');
    expect(monday, findsOneWidget, reason: 'once for both exercises of a day');
    expect(top(monday), greaterThan(top(find.text('08:00'))));
    expect(top(monday), lessThan(top(find.text('10:00'))));
  });

  testWidgets('a single day is named by the title alone', (tester) async {
    await pump(tester, [attempt(finishedAt: DateTime.utc(2026, 8, 25, 7))]);
    expect(find.textContaining('25 Aug'), findsOneWidget);
  });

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

    expect(find.text(capturedTopicTitle), findsOneWidget);
    expect(find.text('$capturedSubjectName › $capturedChapterTitle'),
        findsOneWidget);
    // Twice: once in the overview at the top and once on the topic itself.
    // With a single topic those are the same numbers, which is the point —
    // the detail has to add up to the total it was opened from.
    //
    // **All three count, and two of them did not.** `6 minutes` and
    // `2 exercises` were `findsWidgets`, which is satisfied by one copy — so
    // the invariant the comment above states was enforced for the question
    // total and merely described for the other two. Checked rather than
    // assumed: asserting one copy reports "Found 2 widgets", so the count is
    // real and a screen that dropped the overview line would now fail here.
    expect(
      find.textContaining('12 of 15 questions right'),
      findsNWidgets(2),
    );
    expect(find.textContaining('6 minutes'), findsNWidgets(2));
    expect(find.textContaining('2 exercises'), findsNWidgets(2));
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

  testWidgets('names a chapter test as a test, by its chapter',
      (tester) async {
    await pump(tester, [
      chapterTest(
          finishedAt: DateTime.utc(2026, 8, 25, 7), chapterTitle: 'Getallen'),
    ]);

    expect(find.text('Chapter test: Getallen'), findsOneWidget);
    // The subject alone: the title already says the chapter.
    expect(find.text('Wiskunde'), findsOneWidget);
    expect(find.textContaining('9 of 12 questions right'), findsNWidgets(2));
  });

  group('a chapter test, topic by topic', () {
    final asked = [
      chapterTestQuestion(1, topicTitle: 'Afronden', correct: true),
      chapterTestQuestion(2, topicTitle: 'Breuken'),
      chapterTestQuestion(3, topicTitle: 'Breuken', correct: true),
      chapterTestQuestion(4, topicTitle: 'Breuken', skipped: true),
    ];

    testWidgets('says how each went, and leads to its questions',
        (tester) async {
      await pump(tester, [
        chapterTest(
            finishedAt: DateTime.utc(2026, 8, 25, 7),
            questionsTotal: 4,
            correctCount: 2),
        ...asked,
      ]);

      final weakest =
          find.text('Breuken · 1 of 3 questions right, 1 skipped');
      final other = find.text('Afronden · 1 of 1 question right');
      expect(tester.getTopLeft(weakest).dy,
          lessThan(tester.getTopLeft(other).dy));
      expect(find.textContaining('add up differently'), findsNothing);

      await tester.tap(weakest);
      await tester.pumpAndSettle();
      expect(find.byType(QuestionsScreen), findsOneWidget);
    });

    testWidgets('says so where the topics do not come to the count above them',
        (tester) async {
      await pump(tester, [
        chapterTest(
            finishedAt: DateTime.utc(2026, 8, 25, 7),
            questionsTotal: 4,
            correctCount: 1),
        ...asked,
      ]);
      final note = find.textContaining('add up differently');
      expect(tester.getTopLeft(note).dy,
          lessThan(tester.getTopLeft(find.textContaining('Breuken · ')).dy));
    });
  });

  testWidgets('does not count a chapter test as a topic', (tester) async {
    final test = chapterTest(finishedAt: DateTime.utc(2026, 8, 25, 7));
    await pump(tester, [test]);
    expect(find.text('1 exercise'), findsOneWidget);
    expect(find.textContaining('across'), findsNothing);

    await pump(tester, [
      test,
      attempt(finishedAt: DateTime.utc(2026, 8, 25, 8)),
    ]);
    expect(find.text('2 exercises across 1 topic'), findsOneWidget);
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
      expectDrawn(tester, 'De afstand van een punt tot een lijn');
      expect(find.textContaining('left open'), findsNothing);
      expect(find.textContaining('Left open'), findsNothing);
    });
  });

  group('which questions were missed', () {
    QuestionOutcome outcome({
      required int questionId,
      String title = 'Bereken de afstand',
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
          givenAnswers: const ['DRIEHOEK-TYPED-BY-THE-CHILD'],
          expectedAnswer: 'THE-MODEL-ANSWER',
          observedAt: DateTime.utc(2026, 8, 26),
        );

    testWidgets('are counted as the questions screen counts them',
        (tester) async {
      // StudyGo can count a skipped question as a wrong one, and its marks say
      // which it was. Two screens a tap apart gave two scores.
      await pump(tester, [
        attempt(
            finishedAt: DateTime.utc(2026, 8, 25, 7),
            questionsTotal: 3,
            correctCount: 1,
            incorrectCount: 2),
        outcome(questionId: 1, correct: true),
        outcome(questionId: 2),
        outcome(questionId: 3, skipped: true),
      ]);

      expect(find.textContaining('1 right, 1 wrong, 1 skipped'),
          findsOneWidget);
    });

    testWidgets('are counted here and named one tap away', (tester) async {
      // This row used to list them inline, by StudyGo's label for each — which
      // against a live account is markup, and a generic instruction repeated
      // once per question. Two screens showing one list was the mistake; the
      // count is the way in and the questions screen does the naming.
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 1, correct: true),
        outcome(questionId: 2),
      ]);

      expect(find.textContaining('8 right, 2 wrong'), findsOneWidget);
      expect(find.textContaining('Got wrong'), findsNothing);
      expect(find.textContaining('Skipped:'), findsNothing);
      // And nothing the child typed, on a screen that never shows answers.
      //
      // Walks spans as well as `Text`. `find.byType(Text)` cannot see a
      // `TextSpan`, so a scrape built on it would pass while an answer was on
      // screen in a rich span — and proving that absence is this assertion's
      // whole purpose. It is not wrong today; it would stop being right the
      // moment this screen rendered one.
      final painted = screenText(tester);
      expect(painted, isNot(contains('DRIEHOEK-TYPED-BY-THE-CHILD')));
      // The model answer too. The fixture has always carried both sentinels
      // and this assertion spent one of them; `events_test`'s
      // "leaks neither the given nor the expected answer" is the standard
      // this file was half of. A summary screen showing the right answer
      // would be a spoiler rather than a privacy breach, which is why it is
      // asserted beside the other and not instead of it.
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
          givenAnswers: const [],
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
      expect(find.text(capturedTopicTitle), findsWidgets);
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
      expect(find.textContaining('Finished 25 Aug at 09:00'), findsOneWidget);
      expect(find.textContaining('Finished 25 Aug at 10:00'), findsOneWidget);
    });

    testWidgets('one exercise gets no second way in', (tester) async {
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        q(questionId: 1, correct: true),
      ]);
      expectDrawn(tester, 'De afstand van een punt tot een lijn');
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

      await tester.pumpWidget(localisedApp(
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
            referenceDay: aug25,
            oneDay: true,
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

    expect(find.textContaining('7 right, 2 wrong, 1 skipped'),
        findsOneWidget);
  });

  testWidgets('and stays quiet when the counts do reconcile', (tester) async {
    await pump(tester, [
      attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          questionsTotal: 10,
          correctCount: 8),
    ]);
    expectDrawn(tester, 'De afstand van een punt tot een lijn');
    expect(find.textContaining('skipped'), findsNothing);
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
