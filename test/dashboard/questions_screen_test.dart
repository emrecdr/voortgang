import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/questions_screen.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/practice_detail.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/parser/events.dart';

import '../metrics/time_buckets_test.dart' show EuropeAmsterdam;
import '../support/screen_text.dart';
import '../support/captured.dart';
import '../support/localised.dart';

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
        topicId: capturedTopicId,
        topicTitle: capturedTopicTitle,
        chapterId: capturedChapterId,
        chapterTitle: capturedChapterTitle,
        subjectId: capturedSubjectId,
        subjectName: capturedSubjectName,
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
    String? given = 'TYPED-BY-THE-CHILD',
    String? expected = 'THE-MODEL-ANSWER',
    String? body,
    List<QuestionOption> options = const [],
  }) =>
      QuestionOutcome(
        exerciseId: exerciseId,
        questionId: questionId,
        questionType: 'Question::InYourMind',
        title: title,
        wasCorrect: correct,
        wasSkipped: skipped,
        givenAnswers: given == null ? const [] : [given],
        expectedAnswer: expected,
        questionBody: body,
        options: options,
        observedAt: DateTime.utc(2026, 8, 26),
      );

  /// Opens every question still shut. The wrong ones already are open.
  Future<void> openAll(WidgetTester tester) async {
    for (final e in find.text('Show his answer').evaluate().toList()) {
      await tester.tap(find.byWidget(e.widget));
      await tester.pumpAndSettle();
    }
  }

  List<TopicSession> sessionsOf(List<StudyGoEvent> events) =>
      engine.practiceBreakdown(events, from: aug25, to: aug25);

  Future<void> pump(WidgetTester tester, List<StudyGoEvent> events) {
    final session = sessionsOf(events).single;
    return tester.pumpWidget(localisedApp(
      home: QuestionsScreen(
        title: session.topicTitle ?? session.chapterTitle!,
        runs: session.runs,
        buckets: const TimeBuckets(EuropeAmsterdam()),
        referenceDay: aug25,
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

  testWidgets('goes by StudyGo\'s own count where the answers say otherwise',
      (tester) async {
    // The screen before this one said "2 right, 1 wrong" and this one, a tap
    // later, "3 right, 0 wrong": a tick-all question with one of its two right
    // boxes ticked carries no mark that says so.
    await pump(tester, [
      attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
      for (var id = 1; id <= 3; id++) outcome(questionId: id, correct: true),
    ]);

    expect(find.textContaining('3 questions · 2 right, 1 wrong'),
        findsOneWidget);
    expect(find.textContaining('add up differently'), findsOneWidget);
  });

  testWidgets('leaves skipped out of the headline when there are none',
      (tester) async {
    await pump(tester, [
      attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          questionsTotal: 2,
          correctCount: 1),
      outcome(questionId: 1, correct: true),
      outcome(questionId: 2),
    ]);
    expectDrawn(tester, '2 questions · 1 right, 1 wrong');
    expect(find.textContaining('skipped'), findsNothing);
    expect(find.textContaining('add up differently'), findsNothing);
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


  testWidgets('a screen reader can reach the toggle, not just the verdict',
      (tester) async {
    // **The fix this file exists to pin.** The row's `Semantics` wrapped the
    // whole `Row` with `excludeSemantics: true`, which drops every descendant
    // node in favour of the one label — and took `_QuestionDetail`'s toggle
    // with it. A parent using VoiceOver heard "Wrong: …" for every miss and
    // could never reach the only control that shows what the child actually
    // answered, on the one screen that exists to show it.
    //
    // Asserting the *action*, not the text: a label alone would be satisfied
    // by a caption, and what was missing was something to press.
    final handle = tester.ensureSemantics();
    await pump(tester, [
      attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
      outcome(questionId: 1, title: 'Bereken de afstand'),
    ]);

    final toggle = find.bySemanticsLabel(RegExp('Hide'));
    expect(toggle, findsOneWidget,
        reason: 'the detail toggle must be its own reachable node');

    // The property that was missing. `excludeSemantics` did not merely rename
    // the node — it removed it, so there was nothing carrying a tap action
    // for a screen reader to activate.
    expect(
      tester.getSemantics(toggle).getSemanticsData().hasAction(
            SemanticsAction.tap,
          ),
      isTrue,
      reason: 'a label with no action is a caption, not a control',
    );

    // And the verdict is still its own node rather than having merged into
    // the toggle's — the failure mode the `container: true` above prevents.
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
    expect(find.textContaining('Finished 25 Aug at 09:00'), findsOneWidget);
    expect(find.textContaining('Finished 25 Aug at 10:00'), findsOneWidget);
  });

  testWidgets('puts the questions of a chapter test under their topics',
      (tester) async {
    await pump(tester, [
      chapterTest(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          questionsTotal: 4,
          correctCount: 2),
      chapterTestQuestion(1, topicTitle: 'Afronden', correct: true),
      chapterTestQuestion(2, topicTitle: 'Breuken'),
      chapterTestQuestion(3, topicTitle: 'Afronden', correct: true),
      chapterTestQuestion(4, topicTitle: null),
    ]);

    final page = [
      'Breuken · 0 of 1 question right',
      'Vraag 2',
      'Topic not named · 0 of 1 question right',
      'Vraag 4',
      'Afronden · 2 of 2 questions right',
      'Vraag 1',
      'Vraag 3',
    ];
    final down = [for (final t in page) tester.getTopLeft(find.text(t)).dy];
    expect(down, [...down]..sort(), reason: 'in this order down the page');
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

  group('copied, to be translated', () {
    // The questions are Dutch, and not every parent reads it.
    String copied = '';

    Future<void> copyAll(WidgetTester tester) async {
      copied = '';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      // The texts offer themselves for selection a frame after they are drawn.
      await tester.pumpAndSettle();
      // What the keys for "select all" and "copy" ask for.
      final inside = tester.element(find.descendant(
          of: find.byType(SelectionArea), matching: find.byType(ListView)));
      Actions.invoke(
          inside, const SelectAllTextIntent(SelectionChangedCause.keyboard));
      await tester.pumpAndSettle();
      Actions.invoke(inside, CopySelectionTextIntent.copy);
      await tester.pumpAndSettle();
    }

    testWidgets('the question and the right answer go along', (tester) async {
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(
            questionId: 1,
            body: '<p>Bereken de afstand in millimeters.</p>',
            given: '4mm',
            expected: '40'),
      ]);
      await copyAll(tester);

      expect(copied, contains('Bereken de afstand in millimeters.'));
      expect(copied, contains('Correct answer: 40'));
    });

    testWidgets('his answer does not', (tester) async {
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 1, body: '<p>Bereken het.</p>'),
        outcome(
          questionId: 2,
          body: '<p>Kies er een.</p>',
          given: 'rood',
          options: const [
            QuestionOption(display: 'rood', isCorrect: false),
            QuestionOption(display: 'blauw', isCorrect: true),
          ],
        ),
      ]);
      expect(screenText(tester), contains('TYPED-BY-THE-CHILD'),
          reason: 'the premise: it is on the screen');
      expect(find.textContaining('given'), findsOneWidget);
      await copyAll(tester);

      expect(copied, contains('blauw'), reason: 'the options are the question');
      expect(copied, isNot(contains('TYPED-BY-THE-CHILD')));
      expect(copied.toLowerCase(), isNot(contains('given')),
          reason: 'nor which option he picked');
    });
  });

  testWidgets('his answer grows with the text size', (tester) async {
    await pump(tester, [
      attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
      outcome(questionId: 1, body: '<p>Bereken het.</p>'),
    ]);
    final answer = find.textContaining('TYPED-BY-THE-CHILD', findRichText: true);
    final before = tester.getSize(answer).height;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.getSize(answer).height, greaterThan(before * 1.5));
  });

  testWidgets('a topic with nothing fetched explains itself', (tester) async {
    await pump(tester, [attempt(finishedAt: DateTime.utc(2026, 8, 25, 7))]);
    expect(find.textContaining('have not been fetched yet'), findsOneWidget);
    expect(find.textContaining('Sync again'), findsOneWidget);
  });

  group('the question itself', () {
    testWidgets('is open where he was wrong, and shut where he was not',
        (tester) async {
      // The wrong ones are what a parent opens this screen for, and each cost
      // a tap. The others stay one line, or thirty questions bury the two.
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(
            questionId: 1,
            body: '<p>Bereken de afstand in millimeters.</p>',
            given: '4mm'),
        outcome(
            questionId: 2,
            body: '<p>Meet de lijn.</p>',
            correct: true,
            given: '12cm'),
        outcome(
            questionId: 3,
            body: '<p>Teken de hoogtelijn.</p>',
            skipped: true,
            expected: '90 graden'),
      ]);

      expect(find.textContaining('4mm', findRichText: true), findsOneWidget);
      expect(find.text('Hide his answer'), findsOneWidget);

      expect(find.text('Meet de lijn.'), findsOneWidget);
      expect(find.text('Teken de hoogtelijn.'), findsOneWidget);
      expect(find.textContaining('12cm', findRichText: true), findsNothing);
      expect(
          find.textContaining('90 graden', findRichText: true), findsNothing);
      expect(find.text('Show his answer'), findsNWidgets(2));
    });

    testWidgets('and shuts when asked', (tester) async {
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(
            questionId: 1,
            body: '<p>Bereken de afstand in millimeters.</p>',
            given: '4mm'),
      ]);

      await tester.tap(find.text('Hide his answer'));
      await tester.pumpAndSettle();

      expect(find.textContaining('4mm', findRichText: true), findsNothing);
      expect(find.text('Bereken de afstand in millimeters.'), findsOneWidget);
    });

    testWidgets('shows what was asked, answered and expected', (tester) async {
      // The captured case, and the whole reason for this screen: "4mm" where
      // the answer was "40" is a units slip a parent can help with, and
      // "1 wrong" is not.
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(
          questionId: 1,
          body: '<p>Teken de afstand van punt <em>P</em> tot lijn a en meet '
              'de afstand in millimeters.</p>',
          given: '4mm',
          expected: '40',
        ),
      ]);
      await openAll(tester);

      // Once, not twice. The heading grows into the whole question when the
      // row opens rather than printing a line of it and then repeating that
      // line underneath — which is what the first draft did.
      expect(
        find.text(
          'Teken de afstand van punt P tot lijn a en meet de afstand in '
          'millimeters.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.textContaining('4mm', findRichText: true), findsOneWidget);
      expect(find.textContaining('40', findRichText: true), findsOneWidget);
    });

    testWidgets('never prints the question twice', (tester) async {
      // The heading is one line of the question when closed and the whole of
      // it when open. Showing both at once printed the first sentence twice.
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(
            questionId: 1,
            correct: true,
            body: '<p>Zie de figuur.</p><p>Teken de afstand.</p>'),
      ]);

      expect(find.text('Zie de figuur.'), findsOneWidget);
      await openAll(tester);
      expect(find.text('Zie de figuur.'), findsNothing,
          reason: 'the one-line heading should have been replaced, not joined');
      expect(
        find.text('Zie de figuur.\nTeken de afstand.', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('does not print the answer for a question he got right',
        (tester) async {
      // "Correct answer: 55" under "Given answer: 55" is a line that tells a
      // reader nothing.
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 1, correct: true, given: '55', expected: '55'),
      ]);
      await openAll(tester);

      expect(find.textContaining('Given answer', findRichText: true),
          findsOneWidget);
      expect(find.textContaining('Correct answer', findRichText: true),
          findsNothing);
    });

    testWidgets('says when the question was a drawing', (tester) async {
      // A geometry question is mostly its figure. The words around it read as
      // a whole question when they are not, and the app does not fetch the
      // image — that would be a fresh request against someone else's server.
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(
          questionId: 1,
          body: '<p>Zie de figuur.</p><figure><img src="x"></figure>',
          given: null,
        ),
      ]);
      await openAll(tester);

      expect(find.textContaining('included a drawing'), findsOneWidget);
      expect(
          find.textContaining('by drawing, so there is no text',
              findRichText: true),
          findsOneWidget);
    });

    testWidgets('tells a skip apart from an empty answer', (tester) async {
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 1, skipped: true, given: null, body: '<p>x</p>'),
      ]);
      await openAll(tester);

      expect(
          find.textContaining('nothing — this one was skipped',
              findRichText: true),
          findsOneWidget);
    });

    testWidgets('lists the options when there was a choice', (tester) async {
      // A multiple-choice question with its distractors removed cannot be
      // understood after the fact.
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(
          questionId: 1,
          body: '<p>Welke is het?</p>',
          given: '30',
          expected: '40',
          options: const [
            QuestionOption(display: '30', isCorrect: false),
            QuestionOption(display: '40', isCorrect: true),
            QuestionOption(display: '50', isCorrect: false),
          ],
        ),
      ]);
      await openAll(tester);

      expect(find.text('The options:'), findsOneWidget);
      for (final option in ['30', '40', '50']) {
        expect(find.text(option, findRichText: true), findsOneWidget,
            reason: 'option $option should be listed');
      }
      // Which one was given, said in words as well as marked — colour and
      // icon together still do not say which of the two marked rows it was.
      expect(find.text('· given'), findsOneWidget);
    });

    testWidgets('and says how to get the question back', (tester) async {
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 1, given: 'AC LIJN', expected: 'AC'),
      ]);

      // The bodies were on disk the whole time; only the derivation discarded
      // them, so this costs a sync and no request to StudyGo.
      expect(find.textContaining('Sync once and it will be recovered'),
          findsOneWidget);
      // And what was kept is still shown.
      expect(find.textContaining('AC LIJN', findRichText: true),
          findsOneWidget);
    });

    testWidgets('stays quiet about it once the question is there',
        (tester) async {
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 1, body: '<p>Bereken de afstand.</p>'),
      ]);
      await openAll(tester);

      expectDrawn(tester, 'Bereken de afstand');

      expect(find.textContaining('Sync once'), findsNothing);
    });

    testWidgets('tells a right answer taken from a right answer missed',
        (tester) async {
      // The two states most worth separating, and both are "correct". They
      // rendered as the same blue tick, distinguished only by a word at the
      // far right of the row — one mark, a saccade from the icon. Filled
      // means chosen, outlined means not.
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(
          questionId: 1,
          body: '<p>Welke zijn ruimtefiguren?</p>',
          given: 'balk',
          expected: 'balk',
          options: const [
            QuestionOption(display: 'balk', isCorrect: true),
            QuestionOption(display: 'kubus', isCorrect: true),
            QuestionOption(display: 'vierkant', isCorrect: false),
          ],
        ),
      ]);
      await openAll(tester);

      // Right and taken, right and missed, wrong and ignored — three shapes.
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      expect(find.byIcon(Icons.circle_outlined), findsOneWidget);
      // The word is still there as a third encoding, beside its option.
      expect(find.text('· given'), findsOneWidget);
    });

    testWidgets('a wrong option he chose is filled too', (tester) async {
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(
          questionId: 1,
          body: '<p>x</p>',
          given: 'vierkant',
          expected: 'balk',
          options: const [
            QuestionOption(display: 'balk', isCorrect: true),
            QuestionOption(display: 'vierkant', isCorrect: false),
          ],
        ),
      ]);
      await openAll(tester);

      expect(find.byIcon(Icons.cancel), findsOneWidget,
          reason: 'wrong and chosen');
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget,
          reason: 'right and missed');
    });

    testWidgets('offers no disclosure when there is nothing behind it',
        (tester) async {
      // Anything parsed before version 3 carries no body and no options.
      await pump(tester, [
        attempt(
            finishedAt: DateTime.utc(2026, 8, 25, 7),
            questionsTotal: 1,
            correctCount: 0),
        outcome(questionId: 1, given: null, expected: null),
      ]);
      expectDrawn(tester, '1 question · 0 right, 1 wrong');
      expect(find.textContaining('his answer'), findsNothing);
    });
  });
}
