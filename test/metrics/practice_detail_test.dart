import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/practice_detail.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/parser/events.dart';

import 'time_buckets_test.dart' show EuropeAmsterdam;
import '../support/captured.dart';

/// The drill-down: what was actually done, rather than what it adds up to.
void main() {
  const engine = MetricsEngine(TimeBuckets(EuropeAmsterdam()));

  /// An attempt with plausible defaults, so each test states only what it is
  /// about.
  ///
  /// The identity — topic, chapter, subject, title — is the captured
  /// fixture's, by way of `support/captured.dart`, which is asserted against
  /// `exercise_results.json`. The counts are not: 10 questions with 5 right
  /// is chosen so a reader can check "50%" without arithmetic, where the real
  /// capture is 2 of 3. Overriding a count is the normal case here.
  ExerciseAttempt attempt({
    required DateTime finishedAt,
    int exerciseId = 1,
    int topicId = capturedTopicId,
    String topicTitle = capturedTopicTitle,
    int? chapterId = capturedChapterId,
    String? chapterTitle = capturedChapterTitle,
    int subjectId = capturedSubjectId,
    String subjectName = capturedSubjectName,
    int elapsedSeconds = 60,
    int questionsTotal = 10,
    int correctCount = 5,
    int? incorrectCount,
    String? grade,
    String? targetGrade,
  }) =>
      ExerciseAttempt(
        exerciseId: exerciseId,
        topicId: topicId,
        topicTitle: topicTitle,
        chapterId: chapterId,
        chapterTitle: chapterTitle,
        subjectId: subjectId,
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

  final aug25 = CalendarDay(2026, 8, 25);

  List<TopicSession> breakdown(
    List<StudyGoEvent> events, {
    CalendarDay? from,
    CalendarDay? to,
  }) =>
      engine.practiceBreakdown(events,
          from: from ?? aug25, to: to ?? aug25);

  group('a chapter test', () {
    List<TopicResult> topicsOf(List<QuestionOutcome> questions) => breakdown([
          chapterTest(
              finishedAt: DateTime.utc(2026, 8, 25, 7),
              questionsTotal: questions.length,
              correctCount: questions.where((q) => q.wasCorrect).length),
          ...questions,
        ]).single.runs.single.topics;

    test('says how each topic went, the weakest first', () {
      final topics = topicsOf([
        chapterTestQuestion(1, topicTitle: 'Afronden', correct: true),
        chapterTestQuestion(2, topicTitle: 'Breuken', correct: true),
        chapterTestQuestion(3, topicTitle: 'Machten', correct: true),
        // The same topic again, further on in the test, and with the space
        // StudyGo leaves behind some titles.
        chapterTestQuestion(4, topicTitle: 'Breuken '),
        chapterTestQuestion(5, topicTitle: 'Breuken', skipped: true),
      ]);

      expect(topics.map((t) => t.title), ['Breuken', 'Afronden', 'Machten'],
          reason: 'topics that went as well as each other stay as asked');
      expect(topics.first.questions.map((q) => q.questionId), [2, 4, 5]);
      expect(topics.first.right, 1);
      expect(topics.first.skipped, 1,
          reason: 'not tried is not the same as wrong');
    });

    test('a skipped question StudyGo calls right was not right', () {
      final topics = topicsOf([
        chapterTestQuestion(1,
            topicTitle: 'Breuken', correct: true, skipped: true),
        chapterTestQuestion(2, topicTitle: 'Machten', correct: true),
      ]);
      expect(topics.first.title, 'Breuken');
      expect(topics.first.right, 0);
    });

    test('loses no question that names no topic', () {
      final topics = topicsOf([
        chapterTestQuestion(1, topicTitle: 'Breuken', correct: true),
        chapterTestQuestion(2, topicTitle: 'Machten', correct: true),
        chapterTestQuestion(3, topicTitle: null),
        chapterTestQuestion(4, topicTitle: ' '),
      ]);
      expect(topics.map((t) => t.title), [null, 'Breuken', 'Machten']);
      expect(topics.first.questions, hasLength(2));
    });

    test('has nothing to split where one topic is all it names', () {
      expect(
          topicsOf([
            chapterTestQuestion(1, topicTitle: 'Breuken', correct: true),
            chapterTestQuestion(2, topicTitle: null),
          ]),
          isEmpty);
      expect(topicsOf([chapterTestQuestion(1, topicTitle: null)]), isEmpty,
          reason: 'as stored before the title was read');
    });

    test('is a session of its own, beside the topics of its chapter', () {
      final sessions = breakdown([
        attempt(exerciseId: 1, finishedAt: DateTime.utc(2026, 8, 25, 7)),
        chapterTest(exerciseId: 2, finishedAt: DateTime.utc(2026, 8, 25, 8)),
      ]);

      expect(sessions, hasLength(2));
      expect(sessions.first.isChapterTest, isTrue);
      expect(sessions.first.topicTitle, isNull);
      expect(sessions.first.chapterTitle, capturedChapterTitle);
      expect(sessions.first.questionsAttempted, 12);
      expect(sessions.last.isChapterTest, isFalse);
    });

    test('is not joined with the test after it', () {
      final sessions = breakdown([
        chapterTest(exerciseId: 1, finishedAt: DateTime.utc(2026, 8, 25, 7)),
        chapterTest(exerciseId: 2, finishedAt: DateTime.utc(2026, 8, 25, 8)),
      ]);

      expect(sessions.map((s) => s.runs.single.exerciseId), [2, 1]);
    });
  });

  group('grouping', () {
    test('one topic gathers all its exercises', () {
      final sessions = breakdown([
        attempt(
            exerciseId: 1, finishedAt: DateTime.utc(2026, 8, 25, 7, 14)),
        attempt(
            exerciseId: 2, finishedAt: DateTime.utc(2026, 8, 25, 7, 22)),
      ]);

      expect(sessions, hasLength(1));
      expect(sessions.single.exerciseCount, 2);
      expect(sessions.single.topicTitle, capturedTopicTitle);
      expect(sessions.single.subjectName, 'Wiskunde');
      expect(sessions.single.chapterTitle, capturedChapterTitle);
    });

    test('different topics are different sessions', () {
      final sessions = breakdown([
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 8),
          topicId: 99,
          topicTitle: 'Persoonsvorm',
          subjectId: 3,
          subjectName: 'Nederlands',
          chapterId: 12,
          chapterTitle: 'Werkwoordspelling',
        ),
      ]);

      expect(sessions, hasLength(2));
      expect(sessions.map((s) => s.topicTitle),
          containsAll([capturedTopicTitle, 'Persoonsvorm']));
    });

    test('topics come back most recently practised first', () {
      // The question is almost always about the latest sitting.
      final sessions = breakdown([
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7), topicId: 1),
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 9), topicId: 2),
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 8), topicId: 3),
      ]);

      expect(sessions.map((s) => s.topicId), [2, 3, 1]);
    });

    test('exercises inside a topic go the other way, oldest first', () {
      // There the order is the progression through the sitting: whether the
      // second attempt beat the first is the thing worth seeing.
      final sessions = breakdown([
        attempt(exerciseId: 2, finishedAt: DateTime.utc(2026, 8, 25, 9)),
        attempt(exerciseId: 1, finishedAt: DateTime.utc(2026, 8, 25, 7)),
        attempt(exerciseId: 3, finishedAt: DateTime.utc(2026, 8, 25, 11)),
      ]);

      expect(sessions.single.runs.map((r) => r.exerciseId), [1, 2, 3]);
    });

    test('the title is the most recent one StudyGo used', () {
      // StudyGo renames things; the current name is the one a parent would
      // recognise. Same rule as `TopicAccuracy.subjectName`.
      final sessions = breakdown([
        attempt(
            finishedAt: DateTime.utc(2026, 8, 25, 7), topicTitle: 'Old name'),
        attempt(
            finishedAt: DateTime.utc(2026, 8, 25, 9), topicTitle: 'New name'),
      ]);

      expect(sessions.single.topicTitle, 'New name');
    });

    test('a topic StudyGo filed under no chapter still groups', () {
      final sessions = breakdown([
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          chapterId: null,
          chapterTitle: null,
        ),
      ]);

      expect(sessions.single.chapterId, isNull);
      expect(sessions.single.chapterTitle, isNull);
    });
  });

  group('totals', () {
    test('add up the exercises they contain', () {
      final sessions = breakdown([
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          elapsedSeconds: 240,
          questionsTotal: 10,
          correctCount: 8,
        ),
        attempt(
          exerciseId: 2,
          finishedAt: DateTime.utc(2026, 8, 25, 8),
          elapsedSeconds: 120,
          questionsTotal: 5,
          correctCount: 4,
        ),
      ]);

      final session = sessions.single;
      expect(session.timeSpent, const Duration(minutes: 6));
      expect(session.questionsAttempted, 15);
      expect(session.questionsCorrect, 12);
      expect(session.questionsIncorrect, 3);
      expect(session.accuracy, closeTo(12 / 15, 1e-9));
    });

    test('accuracy is null, not zero, when nothing was attempted', () {
      // A quiet exercise did not score 0%.
      final sessions = breakdown([
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          questionsTotal: 0,
          correctCount: 0,
        ),
      ]);

      expect(sessions.single.accuracy, isNull);
      expect(sessions.single.runs.single.accuracy, isNull);
    });
  });

  group('time capping', () {
    test('an exercise left open overnight is cut down and marked', () {
      // StudyGo's `elapsed_time_in_seconds` is wall-clock with the exercise
      // open, so an abandoned one arrives as most of a day. The summary counts
      // these without saying which; this is the layer that can say which.
      final sessions = breakdown([
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          questionsTotal: 10,
          elapsedSeconds: 30000,
        ),
      ]);

      final run = sessions.single.runs.single;
      expect(run.timeWasCapped, isTrue);
      expect(run.timeSpent,
          Duration(seconds: MetricsEngine.plausibleSecondsFor(10)));
      expect(run.measuredTime, const Duration(seconds: 30000),
          reason: 'what StudyGo said must survive, so the screen can say it');
      expect(sessions.single.runsWithCappedTime, 1);
    });

    test('an ordinary exercise is left exactly as measured', () {
      final sessions = breakdown([
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7), elapsedSeconds: 248),
      ]);

      final run = sessions.single.runs.single;
      expect(run.timeWasCapped, isFalse);
      expect(run.timeSpent, const Duration(seconds: 248));
      expect(run.measuredTime, run.timeSpent);
      expect(sessions.single.runsWithCappedTime, isZero);
    });

    test('the session total uses the capped figures', () {
      // Otherwise the rows and the total above them would disagree.
      final sessions = breakdown([
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          questionsTotal: 10,
          elapsedSeconds: 30000,
        ),
        attempt(
          exerciseId: 2,
          finishedAt: DateTime.utc(2026, 8, 25, 8),
          elapsedSeconds: 120,
        ),
      ]);

      expect(
        sessions.single.timeSpent,
        Duration(seconds: MetricsEngine.plausibleSecondsFor(10) + 120),
      );
    });

    test('the same ceiling the day summary uses', () {
      // One rule, applied twice, so a drill-down can never contradict the
      // total it was opened from.
      final events = [
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          questionsTotal: 10,
          elapsedSeconds: 30000,
        ),
        attempt(
          exerciseId: 2,
          finishedAt: DateTime.utc(2026, 8, 25, 8),
          elapsedSeconds: 300,
        ),
      ];
      final summary =
          engine.dailyReport(events, DateTime.utc(2026, 8, 26), day: aug25)
              .summary;
      final sessions = breakdown(events);

      expect(
        sessions.fold(Duration.zero, (total, s) => total + s.timeSpent),
        summary.timeSpent,
      );
      expect(sessions.fold(0, (total, s) => total + s.runsWithCappedTime),
          summary.attemptsWithCappedTime);
    });
  });

  group('the range', () {
    test('is inclusive at both ends', () {
      final events = [
        attempt(finishedAt: DateTime.utc(2026, 8, 23, 10), topicId: 1),
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 10), topicId: 2),
      ];

      expect(
        breakdown(events,
                from: CalendarDay(2026, 8, 23), to: CalendarDay(2026, 8, 25))
            .map((s) => s.topicId),
        containsAll([1, 2]),
      );
    });

    test('excludes what falls outside it', () {
      final events = [
        attempt(finishedAt: DateTime.utc(2026, 8, 22, 10), topicId: 1),
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 10), topicId: 2),
      ];

      final sessions = breakdown(events,
          from: CalendarDay(2026, 8, 23), to: CalendarDay(2026, 8, 25));
      expect(sessions.map((s) => s.topicId), [2]);
    });

    test('buckets by local day, not by UTC', () {
      // 22:30 UTC on the 24th is 00:30 Amsterdam on the 25th — the day the
      // child would name.
      final sessions = breakdown(
        [attempt(finishedAt: DateTime.utc(2026, 8, 24, 22, 30))],
        from: aug25,
        to: aug25,
      );
      expect(sessions, hasLength(1));
    });

    test('a period with no practice in it is empty, not zero-filled', () {
      expect(breakdown([]), isEmpty);
      expect(
        breakdown([attempt(finishedAt: DateTime.utc(2026, 8, 20, 10))]),
        isEmpty,
      );
    });

    test('ignores events that are not attempts', () {
      expect(
        breakdown([
          ProfileSnapshot(
            userId: 1,
            streakCount: 13,
            streakActive: true,
            formattedGrade: null,
            observedAt: DateTime.utc(2026, 8, 25, 10),
          ),
        ]),
        isEmpty,
      );
    });
  });

  group('per-question detail', () {
    QuestionOutcome outcome({
      required int questionId,
      int exerciseId = 1,
      String title = 'Teken de afstand ',
      bool correct = false,
      bool skipped = false,
      String? given = 'WHAT THE CHILD TYPED',
      String? expected = 'THE MODEL ANSWER',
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
          observedAt: DateTime.utc(2026, 8, 26),
        );

    test('attaches to the exercise it belongs to', () {
      final sessions = breakdown([
        attempt(exerciseId: 1, finishedAt: DateTime.utc(2026, 8, 25, 7)),
        attempt(exerciseId: 2, finishedAt: DateTime.utc(2026, 8, 25, 8)),
        outcome(questionId: 11, exerciseId: 1),
        outcome(questionId: 22, exerciseId: 2),
        outcome(questionId: 23, exerciseId: 2),
      ]);

      final runs = sessions.single.runs;
      expect(runs.first.questions.map((q) => q.questionId), [11]);
      expect(runs.last.questions.map((q) => q.questionId), [22, 23]);
    });

    test('a skip is not counted as a wrong answer', () {
      // `wasSkipped` is independent of `wasCorrect` and means "did not try".
      // Counting it as an error would invent one the child never made — the
      // rule `MetricsEngine.weakSpots` already applies.
      final sessions = breakdown([
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 1, correct: true),
        outcome(questionId: 2),
        outcome(questionId: 3, skipped: true),
      ]);

      final run = sessions.single.runs.single;
      expect(run.wrongQuestions.map((q) => q.questionId), [2]);
      expect(run.skippedQuestions.map((q) => q.questionId), [3]);
    });

    test('titles arrive trimmed, as the captured payload does not', () {
      final sessions = breakdown([
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 1, title: 'Teken de afstand '),
      ]);
      expect(sessions.single.runs.single.questions.single.title,
          'Teken de afstand');
    });

    test('an exercise whose questions were never fetched says so', () {
      // Empty means "not known", never "nothing was missed". An exercise with
      // two wrong answers and no fetched questions must not read as clean.
      final sessions = breakdown([
        attempt(
            finishedAt: DateTime.utc(2026, 8, 25, 7),
            questionsTotal: 10,
            correctCount: 8),
      ]);

      final run = sessions.single.runs.single;
      expect(run.questionDetailKnown, isFalse);
      expect(run.questionsIncorrect, 2, reason: 'the count is still known');
      expect(run.wrongQuestions, isEmpty);
    });

    test('carries the answers, for the one screen that shows them', () {
      final sessions = breakdown([
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 1),
      ]);

      final result = sessions.single.runs.single.questions.single;
      expect(result.givenAnswer, 'WHAT THE CHILD TYPED');
      expect(result.expectedAnswer, 'THE MODEL ANSWER');
      expect(result.hasDetail, isTrue);
    });

    test('and still keeps them out of toString', () {
      // A `toString` ends up in logs and crash reports, which is the one
      // place this content has no business being — the reason
      // `QuestionOutcome.toString` has always redacted it.
      final sessions = breakdown([
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 1),
      ]);

      final result = sessions.single.runs.single.questions.single;
      expect(result.toString(), isNot(contains('WHAT THE CHILD TYPED')));
      expect(result.toString(), isNot(contains('THE MODEL ANSWER')));
      expect(result.toString(), contains('detail redacted'));
      expect(sessions.single.runs.single.toString(),
          isNot(contains('WHAT THE CHILD TYPED')));
    });

    test('an outcome from before version 3 has no question to show', () {
      // Rows a v2 parser wrote carry no body and no options. They decode as
      // absent rather than failing, and a replay — which the version bump
      // forces — fills them in from snapshots already on disk.
      final sessions = breakdown([
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        outcome(questionId: 1, given: null, expected: null),
      ]);

      final result = sessions.single.runs.single.questions.single;
      expect(result.body, isNull);
      expect(result.options, isEmpty);
      expect(result.hasDetail, isFalse);
    });

    test('outcomes for an exercise nobody attempted are ignored', () {
      expect(
        breakdown([outcome(questionId: 1, exerciseId: 99)]),
        isEmpty,
      );
    });
  });

  group('which option was given', () {
    QuestionOutcome multipleChoice({required List<String> given}) =>
        QuestionOutcome(
          exerciseId: 1,
          questionId: 1,
          questionType: 'Question::MultipleChoiceMultipleAnswers',
          title: 'Kies de juiste antwoorden',
          wasCorrect: false,
          wasSkipped: false,
          givenAnswers: given,
          expectedAnswer: '40',
          questionBody: '<p>Welke kloppen?</p>',
          options: const [
            QuestionOption(display: '30', isCorrect: false),
            QuestionOption(display: '40', isCorrect: true),
            QuestionOption(display: '50', isCorrect: false),
          ],
          observedAt: DateTime.utc(2026, 8, 26),
        );

    QuestionResult resultOf(List<String> given) => breakdown([
          attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
          multipleChoice(given: given),
        ]).single.runs.single.questions.single;

    test('every ticked box is matched, not the joined string', () {
      // The defect this fixes. `MultipleChoiceMultipleAnswers` returns one
      // entry per box ticked; the parser used to join them into "30, 50", and
      // layer 6 compared that to a single option — so nothing was ever marked
      // on the one question type where the options are the whole content.
      final result = resultOf(['30', '50']);
      final marked = [
        for (final option in result.options)
          if (result.wasGiven(option)) option.display,
      ];
      expect(marked, ['30', '50']);
    });

    test('a single answer still matches', () {
      final result = resultOf(['40']);
      expect(result.options.where(result.wasGiven).map((o) => o.display),
          ['40']);
    });

    test('and nothing is marked when nothing was answered', () {
      final result = resultOf(const []);
      expect(result.options.any(result.wasGiven), isFalse);
      expect(result.givenAnswer, isNull);
    });

    test('matching ignores markup and spacing, which the two fields differ in',
        () {
      // `answer_display` is StudyGo's rendering and `answer_text` its record
      // of what was submitted; they need not agree on either.
      final result = breakdown([
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 7)),
        QuestionOutcome(
          exerciseId: 1,
          questionId: 1,
          questionType: 'Question::MultipleChoiceMultipleAnswers',
          title: 'x',
          wasCorrect: false,
          wasSkipped: false,
          givenAnswers: const [' 40 mm '],
          expectedAnswer: null,
          options: const [
            QuestionOption(display: '<p>40&nbsp;mm</p>', isCorrect: true),
          ],
          observedAt: DateTime.utc(2026, 8, 26),
        ),
      ]).single.runs.single.questions.single;

      expect(result.wasGiven(result.options.single), isTrue);
    });

    test('still joins them for display', () {
      expect(resultOf(['30', '50']).givenAnswer, '30, 50');
    });
  });

  group('a week and a month, not only a day', () {
    // `practiceBreakdown` takes a range so one call serves all three periods.
    // The day case was tested from the start; these are the ones where the
    // range and the report's own bucketing could drift apart.
    final spread = [
      attempt(finishedAt: DateTime.utc(2026, 8, 17, 9), exerciseId: 1, topicId: 1),
      attempt(
          finishedAt: DateTime.utc(2026, 8, 20, 9),
          exerciseId: 2,
          topicId: 2,
          questionsTotal: 10,
          elapsedSeconds: 30000),
      // 21:30 UTC on the 23rd is 23:30 in Amsterdam — still inside the week.
      attempt(finishedAt: DateTime.utc(2026, 8, 23, 21, 30), exerciseId: 3, topicId: 3),
    ];

    test('a week breakdown adds up to the week summary', () {
      final report = engine.weeklyReport(spread, DateTime.utc(2026, 8, 26),
          week: engine.buckets.weekOf(DateTime.utc(2026, 8, 18)));
      final sessions = engine.practiceBreakdown(spread,
          from: report.firstDay, to: report.lastDay);

      expect(sessions.fold(Duration.zero, (t, s) => t + s.timeSpent),
          report.summary.timeSpent);
      expect(sessions.fold(0, (n, s) => n + s.questionsAttempted),
          report.summary.questionsAttempted);
      expect(sessions.fold(0, (n, s) => n + s.exerciseCount),
          report.summary.attemptCount);
      expect(sessions.length, report.summary.topicsPractised);
    });

    test('a month breakdown reaches both ends of the month', () {
      final edges = [
        attempt(finishedAt: DateTime.utc(2026, 8, 1, 9), exerciseId: 1, topicId: 1),
        attempt(
            finishedAt: DateTime.utc(2026, 8, 31, 21, 30),
            exerciseId: 2,
            topicId: 2),
      ];
      final report = engine.monthlyReport(edges, DateTime.utc(2026, 9, 2),
          month: engine.buckets.monthOf(DateTime.utc(2026, 8, 15)));
      final sessions = engine.practiceBreakdown(edges,
          from: report.firstDay, to: report.lastDay);

      expect(sessions.fold(0, (n, s) => n + s.exerciseCount),
          report.summary.attemptCount);
      expect(sessions, hasLength(2));
    });
  });

  group('one topic, over the whole history', () {
    List<ExerciseRun> onTopic(List<StudyGoEvent> events) => engine
        .runsOnTopic(events, capturedTopicId, through: aug25);

    test('is every exercise on it, the latest first', () {
      final runs = onTopic([
        attempt(exerciseId: 1, finishedAt: DateTime.utc(2025, 11, 3, 7)),
        attempt(exerciseId: 2, finishedAt: DateTime.utc(2026, 8, 25, 7)),
        attempt(
            exerciseId: 3, topicId: 9, finishedAt: DateTime.utc(2026, 8, 24)),
        chapterTest(exerciseId: 4, finishedAt: DateTime.utc(2026, 8, 24, 8)),
        attempt(exerciseId: 5, finishedAt: DateTime.utc(2026, 8, 20, 7)),
      ]);
      expect([for (final run in runs) run.exerciseId], [2, 5, 1]);
    });

    test('stops at the day asked about, as the weak spots do', () {
      // 22:30 UTC on the 25th is already the 26th in Amsterdam.
      expect(
        onTopic([
          attempt(finishedAt: DateTime.utc(2026, 8, 25, 22, 30)),
        ]),
        isEmpty,
      );
    });

    test('carries the questions of each exercise', () {
      final runs = onTopic([
        attempt(exerciseId: 1, finishedAt: DateTime.utc(2026, 8, 25, 7)),
        QuestionOutcome(
          exerciseId: 1,
          questionId: 71,
          questionType: 'Question::Open',
          title: 'Bereken de afstand',
          wasCorrect: false,
          wasSkipped: false,
          givenAnswers: const [],
          expectedAnswer: null,
          questionBody: null,
          options: const [],
          observedAt: DateTime.utc(2026, 8, 26),
        ),
      ]);
      expect(runs.single.questions, hasLength(1));
    });
  });

  group('questions StudyGo counted but did not score', () {
    test('are named rather than left as arithmetic', () {
      // The three counts come off the payload independently and StudyGo does
      // not promise they reconcile — `QuestionOutcome.wasSkipped` is a real
      // thing in its vocabulary.
      final sessions = breakdown([
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          questionsTotal: 10,
          correctCount: 7,
          incorrectCount: 2,
        ),
      ]);

      expect(sessions.single.runs.single.score.skipped, 1);
    });

    test('are zero when the counts reconcile', () {
      final sessions = breakdown([
        attempt(
            finishedAt: DateTime.utc(2026, 8, 25, 7),
            questionsTotal: 10,
            correctCount: 8),
      ]);
      expect(sessions.single.runs.single.score.skipped, isZero);
    });

    test('never go negative on a payload that over-counts', () {
      // If StudyGo ever reports more answers than questions, that is a claim
      // about its own bookkeeping, not a negative number to render.
      final sessions = breakdown([
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          questionsTotal: 3,
          correctCount: 3,
          incorrectCount: 2,
        ),
      ]);
      expect(sessions.single.runs.single.score.skipped, isZero);
    });
  });

  test('a session with no exercises is refused rather than half-built', () {
    // `lastFinishedAt` reads `runs.last`, so an empty session used to
    // construct happily and then throw StateError when anything asked it when
    // it happened. The doc claimed it could not happen; now the constructor
    // makes that true.
    expect(
      () => TopicSession(
        topicId: 1,
        topicTitle: 'x',
        chapterId: null,
        chapterTitle: null,
        subjectId: 1,
        subjectName: 'y',
        runs: const [],
      ),
      throwsA(isA<AssertionError>()),
    );
  });

  group('what StudyGo said about the exercise', () {
    test('grades travel through when present', () {
      final sessions = breakdown([
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 7),
          grade: '8,2',
          targetGrade: '7,0',
        ),
      ]);

      expect(sessions.single.runs.single.grade, '8,2');
      expect(sessions.single.runs.single.targetGrade, '7,0');
    });

    test('and are null when StudyGo gave none', () {
      final sessions =
          breakdown([attempt(finishedAt: DateTime.utc(2026, 8, 25, 7))]);
      expect(sessions.single.runs.single.grade, isNull);
      expect(sessions.single.runs.single.targetGrade, isNull);
    });
  });

  group('what the time bought', () {
    test('divides the session total by the answers that were right', () {
      // 8 minutes, 4 right, so 2 minutes each. Stated in numbers a reader can
      // check without arithmetic, which is the same trade the `attempt`
      // builder above makes.
      final session = breakdown([
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 10),
          elapsedSeconds: 480,
          questionsTotal: 10,
          correctCount: 4,
        ),
      ]).single;
      expect(session.timePerCorrectAnswer, const Duration(minutes: 2));
    });

    test('an evening that produced nothing right has no pace', () {
      // Null rather than zero, as everywhere in this layer: it did not take
      // zero seconds per correct answer, there simply is no number.
      final session = breakdown([
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 10),
          elapsedSeconds: 480,
          questionsTotal: 10,
          correctCount: 0,
        ),
      ]).single;
      expect(session.timePerCorrectAnswer, isNull);
    });

    test('it inherits the cap rather than deciding again', () {
      // An exercise left open over lunch must not read as an hour of struggle
      // per answer. `ExerciseRun` already ruled on the ceiling; this must use
      // the capped figure, so a wildly over-long measurement changes nothing.
      final session = breakdown([
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 10),
          elapsedSeconds: 60 * 60 * 5,
          questionsTotal: 10,
          correctCount: 4,
        ),
      ]).single;
      expect(session.runsWithCappedTime, 1,
          reason: 'the cap must actually have fired, or this proves nothing');
      expect(session.timePerCorrectAnswer,
          Duration(milliseconds: session.timeSpent.inMilliseconds ~/ 4));
      expect(session.timePerCorrectAnswer!.inHours, lessThan(1));
    });
  });
}
