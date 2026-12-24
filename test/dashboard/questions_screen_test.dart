import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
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

  /// Opens every disclosure on the page.
  ///
  /// Both labels: a question derived before parser v3 has answers and no
  /// question, and its control says so.
  Future<void> openAll(WidgetTester tester) async {
    for (final label in ['Show the question', 'Show his answer']) {
      for (final e in find.text(label).evaluate().toList()) {
        await tester.tap(find.byWidget(e.widget));
        await tester.pumpAndSettle();
      }
    }
  }

  List<TopicSession> sessionsOf(List<StudyGoEvent> events) =>
      engine.practiceBreakdown(events, from: aug25, to: aug25);

  Future<void> pump(WidgetTester tester, List<StudyGoEvent> events) {
    final session = sessionsOf(events).single;
    return tester.pumpWidget(localisedApp(
      home: QuestionsScreen(
        title: session.topicTitle!,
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

    final toggle = find.bySemanticsLabel(RegExp('Show'));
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

  group('the question itself', () {
    testWidgets('is folded shut until asked for', (tester) async {
      // A parent scanning thirty questions for the two wrong ones wants the
      // list; showing all of this to both readers buries the first.
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(
            questionId: 1,
            body: '<p>Bereken de afstand in millimeters.</p>',
            given: '4mm'),
      ]);

      // The label is the question, so it is on screen — that is the point of
      // labelling rows by the body. What is folded away is his answer.
      expect(find.text('Bereken de afstand in millimeters.'), findsOneWidget);
      expect(find.textContaining('4mm', findRichText: true), findsNothing);
      expect(find.text('Show the question'), findsOneWidget);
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

    testWidgets('names the disclosure for what is behind it', (tester) async {
      // Derived before parser v3: the answers were kept, the question was not.
      // "Show the question" over a block that cannot show one is a promise
      // the screen does not keep.
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 1, given: 'AC LIJN', expected: 'AC'),
      ]);

      expect(find.text('Show his answer'), findsOneWidget);
      expect(find.text('Show the question'), findsNothing);
    });

    testWidgets('and says how to get the question back', (tester) async {
      await pump(tester, [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 1, given: 'AC LIJN', expected: 'AC'),
      ]);
      await tester.tap(find.text('Show his answer'));
      await tester.pumpAndSettle();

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
      expect(find.text('Show the question'), findsNothing);
    });
  });

  testWidgets('an answer is never shown without being asked for',
      (tester) async {
    // This screen does show the child's answers — see `QuestionResult` for
    // why the rule changed here and nowhere else. What it must not do is put
    // them on screen unbidden: the list is for scanning, and a reader who has
    // not opened a question has not asked to read his answer.
    await pump(tester, [
      attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
      outcome(
          questionId: 1,
          title: 'Bereken de afstand',
          body: '<p>Bereken de afstand</p>'),
    ]);

    final painted = screenText(tester);
    // Non-vacuous: the question itself is on screen, so the absences below
    // are about the answers and not about an empty page.
    expect(painted, contains('Bereken de afstand'));
    expect(painted, isNot(contains('TYPED-BY-THE-CHILD')));
    expect(painted, isNot(contains('THE-MODEL-ANSWER')));
  });
}
