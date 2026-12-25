import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/metrics/trend_types.dart';
import 'package:voortgang/parser/events.dart';

// Both borrowed rather than copied, for the reason the Task 2 suite gives:
// a second Amsterdam rule living here could drift from the one that file
// validates against real calendar facts, and a second `attempt` builder could
// drift from the captured fixture its defaults come from. Importing a test
// library does not run its `main`.
import 'metrics_test.dart' show attempt;
import 'time_buckets_test.dart' show EuropeAmsterdam;
import '../support/captured.dart';

/// One answered question, joined to its attempt by [exerciseId].
///
/// [givenAnswer] and [expectedAnswer] default to a child's real words from
/// the captured fixture — "4mm" where "40" was expected — so that the test
/// asserting nothing leaks them is asserting against something real.
QuestionOutcome answer({
  required int exerciseId,
  int questionId = 1,
  bool wasCorrect = true,
  bool wasSkipped = false,
  String? givenAnswer = '4mm',
  String? expectedAnswer = '40',
  DateTime? observedAt,
}) {
  return QuestionOutcome(
    exerciseId: exerciseId,
    questionId: questionId,
    questionType: 'Question::OpenQuestionMultipleAnswers',
    title: 'Bereken de afstand ',
    wasCorrect: wasCorrect,
    wasSkipped: wasSkipped,
    givenAnswers: givenAnswer == null ? const [] : [givenAnswer],
    expectedAnswer: expectedAnswer,
    observedAt: observedAt ?? DateTime.utc(2026, 8, 25, 18),
  );
}

/// [count] questions for one exercise, the first [wrong] of them incorrect and
/// the next [skipped] of them passed over.
List<QuestionOutcome> answers({
  required int exerciseId,
  required int count,
  int wrong = 0,
  int skipped = 0,
}) => [
  for (var i = 0; i < count; i++)
    answer(
      exerciseId: exerciseId,
      questionId: i + 1,
      wasCorrect: i >= wrong,
      wasSkipped: i >= wrong && i < wrong + skipped,
    ),
];

TopicSnapshot topicSnapshot({
  required int topicId,
  bool isDifficult = false,
  String title = capturedTopicTitle,
  int subjectId = capturedSubjectId,
  String subjectName = capturedSubjectName,
  DateTime? observedAt,
}) {
  return TopicSnapshot(
    topicId: topicId,
    title: title,
    subjectId: subjectId,
    subjectName: subjectName,
    bookName: 'Moderne wiskunde',
    chapterId: 17881,
    chapterTitle: 'Lijnen en cirkels',
    lastPracticedAt: null,
    isDifficult: isDifficult,
    timeEstimateSeconds: null,
    exerciseIds: const [],
    observedAt: observedAt ?? DateTime.utc(2026, 8, 25, 18),
  );
}

PracticeSuggestion suggestion({
  required int topicId,
  String title = 'Samenleven (Nectar)',
  int subjectId = 29,
  String subjectName = 'Biologie',
  int? estimateMinutes = 10,
  int? remainingMinutes = 10,
  DateTime? observedAt,
}) {
  return PracticeSuggestion(
    topicId: topicId,
    title: title,
    subjectId: subjectId,
    subjectName: subjectName,
    estimateMinutes: estimateMinutes,
    remainingMinutes: remainingMinutes,
    observedAt: observedAt ?? DateTime.utc(2026, 8, 25, 18),
  );
}

PlannedLesson lesson({
  int lessonId = 7,
  int? scheduledLessonId = 6362,
  String title = 'Planten en dieren',
  int subjectId = 29,
  String subjectName = 'Biologie',
  DateTime? startTime,
  bool isPlanned = true,
  int upcomingCount = 1,
  DateTime? observedAt,
}) {
  return PlannedLesson(
    lessonId: lessonId,
    scheduledLessonId: scheduledLessonId,
    title: title,
    subjectId: subjectId,
    subjectName: subjectName,
    startTime: startTime,
    isPlanned: isPlanned,
    upcomingCount: upcomingCount,
    observedAt: observedAt ?? DateTime.utc(2026, 8, 25, 18),
  );
}

/// [count] attempts of [questionsTotal] questions on one day, each with
/// [correctCount] right, so a stretch can be given a size in one line.
List<ExerciseAttempt> burst({
  required DateTime finishedAt,
  required int count,
  int questionsTotal = 10,
  int correctCount = 5,
  int topicId = capturedTopicId,
  int subjectId = capturedSubjectId,
  String subjectName = capturedSubjectName,
  int firstExerciseId = 1,
}) => [
  for (var i = 0; i < count; i++)
    attempt(
      finishedAt: finishedAt,
      exerciseId: firstExerciseId + i,
      topicId: topicId,
      subjectId: subjectId,
      subjectName: subjectName,
      questionsTotal: questionsTotal,
      correctCount: correctCount,
    ),
];

void main() {
  const amsterdam = MetricsEngine(TimeBuckets(EuropeAmsterdam()));
  const utc = MetricsEngine(TimeBuckets(FixedOffsetZone.utc));

  // 14:00 on a Tuesday in Amsterdam. Every test below counts back from here,
  // and nothing anywhere reads a clock to find it.
  final reference = DateTime.utc(2026, 8, 25, 12);
  final referenceDay = CalendarDay(2026, 8, 25);

  group('the trend window is four weeks, and why', () {
    test('it is the reference day and the 27 days before it', () {
      final window = TrendWindow.endingOn(referenceDay, 28);
      expect(window.recentEnd, CalendarDay(2026, 8, 25));
      expect(window.recentStart, CalendarDay(2026, 7, 29));
      expect(window.previousEnd, CalendarDay(2026, 7, 28));
      expect(window.previousStart, CalendarDay(2026, 7, 1));
    });

    test('the two stretches are equal, adjacent and do not overlap', () {
      // Overlap would put the same attempt on both sides of the comparison
      // and damp every change toward zero.
      final window = TrendWindow.endingOn(referenceDay, 28);
      expect(window.recentStart.daysUntil(window.recentEnd), 27);
      expect(window.previousStart.daysUntil(window.previousEnd), 27);
      expect(window.previousEnd.addDays(1), window.recentStart);
      expect(window.containsPrevious(window.recentStart), isFalse);
      expect(window.containsRecent(window.previousEnd), isFalse);
    });

    test('a week has nothing to compare against in the real history', () {
      // The captured practice is 2 Jul, 6 Jul, 3 Aug, 23 Aug, 24 Aug. A
      // seven-day window ending on 25 Aug has two bursts in the recent
      // stretch and an entirely empty one behind it, so the metric would have
      // no answer at all on the day a parent most wants one.
      final week = TrendWindow.endingOn(referenceDay, 7);
      final practice = [
        CalendarDay(2026, 7, 2),
        CalendarDay(2026, 7, 6),
        CalendarDay(2026, 8, 3),
        CalendarDay(2026, 8, 23),
        CalendarDay(2026, 8, 24),
      ];
      expect(practice.where(week.containsRecent), hasLength(2));
      expect(practice.where(week.containsPrevious), isEmpty);
    });

    test('four weeks puts practice on both sides of the real history', () {
      final month = TrendWindow.endingOn(referenceDay, 28);
      final practice = [
        CalendarDay(2026, 7, 2),
        CalendarDay(2026, 7, 6),
        CalendarDay(2026, 8, 3),
        CalendarDay(2026, 8, 23),
        CalendarDay(2026, 8, 24),
      ];
      expect(practice.where(month.containsRecent), [
        CalendarDay(2026, 8, 3),
        CalendarDay(2026, 8, 23),
        CalendarDay(2026, 8, 24),
      ]);
      expect(practice.where(month.containsPrevious), [
        CalendarDay(2026, 7, 2),
        CalendarDay(2026, 7, 6),
      ]);
    });

    test('it is a whole number of weeks, so weekends fall evenly', () {
      // A window that is not a multiple of seven contains an uneven number of
      // weekends, and for a child who practises on weekday evenings that
      // alone would move the comparison.
      final window = TrendWindow.endingOn(referenceDay, 28);
      expect(window.recentStart.weekday, window.recentEnd.addDays(1).weekday);
      expect(window.previousStart.weekday, window.recentStart.weekday);
    });
  });

  group('not enough data is an outcome, not a number', () {
    test('a single one-question attempt scored 0% is not a slide', () {
      // The case the whole gate exists for. Arithmetically this is 0% against
      // 80%, a hundred-point drop, and reporting it would send a parent to
      // have a conversation about nothing.
      final events = [
        ...burst(
          finishedAt: DateTime.utc(2026, 7, 10, 12),
          count: 3,
          questionsTotal: 10,
          correctCount: 8,
        ),
        attempt(
          finishedAt: DateTime.utc(2026, 8, 20, 12),
          exerciseId: 50,
          questionsTotal: 1,
          correctCount: 0,
        ),
      ];
      final rows = amsterdam.accuracyTrendBySubject(events, reference);
      expect(rows, hasLength(1));
      expect(rows.single, isA<TrendNotEnoughData>());
    });

    test('there is no accuracy on the type to print', () {
      // Structural, not a convention: the sealed switch below does not
      // compile with an accuracy read on the first arm, which is the whole
      // reason "not enough data" is a type rather than a null or a -1.
      final rows = amsterdam.accuracyTrendBySubject([
        attempt(
          finishedAt: DateTime.utc(2026, 8, 20, 12),
          questionsTotal: 1,
          correctCount: 0,
        ),
      ], reference);
      final printable = switch (rows.single) {
        TrendNotEnoughData() => null,
        TrendBaseline(:final accuracy) => accuracy,
        TrendComparison(:final recent) => recent.accuracy,
      };
      expect(printable, isNull);
    });

    test('one sitting is not a pattern, two are', () {
      // Twenty questions in one evening is plenty of questions and still one
      // evening, which can be spoiled by tiredness or a single hard topic.
      final oneSitting = [
        attempt(
          finishedAt: DateTime.utc(2026, 8, 20, 12),
          questionsTotal: 20,
          correctCount: 15,
        ),
      ];
      expect(
        amsterdam.accuracyTrendBySubject(oneSitting, reference).single,
        isA<TrendNotEnoughData>(),
      );

      final twoSittings = [
        ...oneSitting,
        attempt(
          finishedAt: DateTime.utc(2026, 8, 21, 12),
          exerciseId: 2,
          questionsTotal: 20,
          correctCount: 15,
        ),
      ];
      expect(
        amsterdam.accuracyTrendBySubject(twoSittings, reference).single,
        isA<TrendBaseline>(),
      );
    });

    test('six questions is the floor, and four is below it', () {
      final four = burst(
        finishedAt: DateTime.utc(2026, 8, 20, 12),
        count: 2,
        questionsTotal: 2,
        correctCount: 1,
      );
      expect(
        amsterdam.accuracyTrendBySubject(four, reference).single,
        isA<TrendNotEnoughData>(),
      );

      final six = burst(
        finishedAt: DateTime.utc(2026, 8, 20, 12),
        count: 2,
        questionsTotal: 3,
        correctCount: 2,
      );
      expect(
        amsterdam.accuracyTrendBySubject(six, reference).single,
        isA<TrendBaseline>(),
      );
    });

    test('a subject he has stopped doing is reported, not dropped', () {
      // Silence about a subject that fell off a month ago is the wrong answer
      // to "upcoming work and gaps".
      final events = burst(
        finishedAt: DateTime.utc(2026, 7, 6, 12),
        count: 3,
        questionsTotal: 13,
        correctCount: 10,
        subjectId: 29,
        subjectName: 'Biologie',
      );
      final row = amsterdam.accuracyTrendBySubject(events, reference).single;
      expect(row, isA<TrendNotEnoughData>());
      expect((row as TrendNotEnoughData).noRecentPractice, isTrue);
      expect(row.previous.questionsAttempted, 39);
    });

    test('an empty stream is an empty list, not a crash', () {
      expect(amsterdam.accuracyTrendBySubject(const [], reference), isEmpty);
    });
  });

  group('a solid number with nothing to compare it to', () {
    test('reports the accuracy and says there is no earlier period', () {
      final events = burst(
        finishedAt: DateTime.utc(2026, 8, 20, 12),
        count: 3,
        questionsTotal: 4,
        correctCount: 3,
      );
      final row = amsterdam.accuracyTrendBySubject(events, reference).single;
      expect(row, isA<TrendBaseline>());
      final baseline = row as TrendBaseline;
      expect(baseline.recent.questionsAttempted, 12);
      expect(baseline.accuracy, 0.75);
      expect(baseline.noPreviousPractice, isTrue);
      expect(baseline.subjectName, 'Wiskunde');
    });
  });

  group('a direction is claimed only when the numbers can carry one', () {
    // 40 questions each side, hand-checkable: 20 of 40 against 36 of 40.
    List<ExerciseAttempt> twoStretches({
      required int recentCorrect,
      required int previousCorrect,
      int attemptsEachSide = 4,
      int questionsEach = 10,
    }) => [
      ...burst(
        finishedAt: DateTime.utc(2026, 7, 10, 12),
        count: attemptsEachSide,
        questionsTotal: questionsEach,
        correctCount: previousCorrect,
        firstExerciseId: 100,
      ),
      ...burst(
        finishedAt: DateTime.utc(2026, 8, 20, 12),
        count: attemptsEachSide,
        questionsTotal: questionsEach,
        correctCount: recentCorrect,
        firstExerciseId: 200,
      ),
    ];

    test('a forty-point fall over forty questions a side is declining', () {
      final row =
          amsterdam
                  .accuracyTrendBySubject(
                    twoStretches(recentCorrect: 5, previousCorrect: 9),
                    reference,
                  )
                  .single
              as TrendComparison;
      expect(
        row.recent,
        const TrendSample(
          attemptCount: 4,
          questionsAttempted: 40,
          questionsCorrect: 20,
        ),
      );
      expect(row.previous.questionsCorrect, 36);
      expect(row.change, closeTo(-0.40, 1e-9));
      // Pooled p = 56/80 = 0.7; se = sqrt(.7*.3*(1/40+1/40)) = 0.1025;
      // band = 1.28 * 0.1025 = 0.131.
      expect(row.noiseThreshold, closeTo(0.1312, 1e-3));
      expect(row.direction, TrendDirection.declining);
    });

    test('the same forty points the other way is improving', () {
      final row =
          amsterdam
                  .accuracyTrendBySubject(
                    twoStretches(recentCorrect: 9, previousCorrect: 5),
                    reference,
                  )
                  .single
              as TrendComparison;
      expect(row.change, closeTo(0.40, 1e-9));
      expect(row.direction, TrendDirection.improving);
    });

    test('a ten-point move over twenty questions a side is steady', () {
      // Not "no change" — a real ten-point move lands here, because twenty
      // questions cannot tell one from an unlucky fortnight.
      final row =
          amsterdam
                  .accuracyTrendBySubject(
                    twoStretches(
                      recentCorrect: 15,
                      previousCorrect: 13,
                      attemptsEachSide: 2,
                      questionsEach: 20,
                    ),
                    reference,
                  )
                  .single
              as TrendComparison;
      expect(row.recent.questionsAttempted, 40);
      expect(row.change, closeTo(0.10, 1e-9));
      expect(row.direction, TrendDirection.steady);
    });

    test('the same ten points over a hundred a side is declining', () {
      // The pair that shows the band is doing real work: identical change,
      // opposite verdict, decided by how much evidence stands behind it. No
      // threshold expressed in points can tell these two apart.
      final row =
          amsterdam
                  .accuracyTrendBySubject(
                    twoStretches(
                      recentCorrect: 65,
                      previousCorrect: 75,
                      attemptsEachSide: 10,
                      questionsEach: 100,
                    ),
                    reference,
                  )
                  .single
              as TrendComparison;
      expect(row.recent.questionsAttempted, 1000);
      expect(row.change, closeTo(-0.10, 1e-9));
      expect(row.noiseThreshold, lessThan(0.10));
      expect(row.direction, TrendDirection.declining);
    });

    test('a floor stops a huge sample calling two points a slide', () {
      final row =
          amsterdam
                  .accuracyTrendBySubject(
                    twoStretches(
                      recentCorrect: 72,
                      previousCorrect: 70,
                      attemptsEachSide: 50,
                      questionsEach: 100,
                    ),
                    reference,
                  )
                  .single
              as TrendComparison;
      expect(row.change, closeTo(0.02, 1e-9));
      expect(row.noiseThreshold, TrendComparison.minimumChange);
      expect(row.direction, TrendDirection.steady);
    });
  });

  group('trend bookkeeping', () {
    test('subjects are ordered busiest first, then by id', () {
      final events = [
        ...burst(
          finishedAt: DateTime.utc(2026, 8, 20, 12),
          count: 2,
          questionsTotal: 5,
          firstExerciseId: 1,
          subjectId: capturedSubjectId,
          subjectName: capturedSubjectName,
        ),
        ...burst(
          finishedAt: DateTime.utc(2026, 8, 21, 12),
          count: 2,
          questionsTotal: 9,
          firstExerciseId: 10,
          subjectId: 29,
          subjectName: 'Biologie',
          topicId: 2125,
        ),
      ];
      final rows = amsterdam.accuracyTrendBySubject(events, reference);
      expect(rows.map((r) => r.subjectId), [29, 28]);
      expect(rows.first.recent.questionsAttempted, 18);
    });

    test('an attempt after the reference day is ignored entirely', () {
      // A report about last Tuesday must read the same today as next year.
      final events = [
        ...burst(
          finishedAt: DateTime.utc(2026, 8, 20, 12),
          count: 2,
          questionsTotal: 5,
          correctCount: 5,
        ),
        ...burst(
          finishedAt: DateTime.utc(2026, 8, 26, 12),
          count: 4,
          questionsTotal: 20,
          correctCount: 0,
          firstExerciseId: 90,
        ),
      ];
      final row =
          amsterdam.accuracyTrendBySubject(events, reference).single
              as TrendBaseline;
      expect(row.recent.questionsAttempted, 10);
      expect(row.accuracy, 1.0);
    });

    test('a 23:30Z attempt lands in a different window in each zone', () {
      // 2026-07-28 23:30Z is 29 July in Amsterdam — the first day of the
      // recent stretch — and still 28 July in UTC, the last day of the one
      // before. The honest failure mode of bucketing the UTC fields.
      final events = [
        ...burst(
          finishedAt: DateTime.utc(2026, 7, 28, 23, 30),
          count: 2,
          questionsTotal: 5,
        ),
      ];
      expect(
        (amsterdam.accuracyTrendBySubject(events, reference).single
                as TrendBaseline)
            .recent
            .questionsAttempted,
        10,
      );
      final inUtc = utc.accuracyTrendBySubject(events, reference).single;
      expect(inUtc, isA<TrendNotEnoughData>());
      expect(inUtc.previous.questionsAttempted, 10);
    });
  });

  group('weak spots are ranked by recency, not just by frequency', () {
    // 18 Aug is 7 days back, 6 Jul is 50. At a 21-day half-life those weigh
    // 0.794 and 0.192.
    final lastWeek = DateTime.utc(2026, 8, 18, 12);
    final inJuly = DateTime.utc(2026, 7, 6, 12);

    test('failed once last week outranks failed twice in July', () {
      final events = [
        attempt(
          finishedAt: lastWeek,
          exerciseId: 1,
          topicId: 100,
          topicTitle: 'Aanzichten',
          questionsTotal: 4,
          correctCount: 3,
        ),
        attempt(
          finishedAt: inJuly,
          exerciseId: 2,
          topicId: 200,
          topicTitle: 'Samenleven',
          questionsTotal: 8,
          correctCount: 6,
        ),
      ];
      final rows = amsterdam.weakSpots(events, reference);
      expect(rows.map((r) => r.topicId), [100, 200]);
      // 0.794 / (4*0.794 + 5) against 2*0.192 / (8*0.192 + 5).
      expect(rows[0].score, closeTo(0.0971, 1e-4));
      expect(rows[1].score, closeTo(0.0587, 1e-4));
      // And the older topic really does have more wrong answers behind it,
      // so this is the decay doing the work rather than the counts.
      expect(rows[1].questionsWrong, greaterThan(rows[0].questionsWrong));
    });

    test('at equal recency the order reverses, which is the control', () {
      final events = [
        attempt(
          finishedAt: lastWeek,
          exerciseId: 1,
          topicId: 100,
          questionsTotal: 4,
          correctCount: 3,
        ),
        attempt(
          finishedAt: lastWeek,
          exerciseId: 2,
          topicId: 200,
          questionsTotal: 8,
          correctCount: 6,
        ),
      ];
      expect(amsterdam.weakSpots(events, reference).map((r) => r.topicId), [
        200,
        100,
      ]);
    });

    test('the day a topic was last struggled with is carried', () {
      // He has been back since and still has not cleared it: the return
      // visit went well but was two questions long, below the floor that
      // counts as having been re-tested. "Last got this wrong on 6 July" is
      // the sentence a parent needs and the score compresses it away.
      final events = [
        attempt(
          finishedAt: inJuly,
          exerciseId: 1,
          topicId: 100,
          questionsTotal: 4,
          correctCount: 3,
        ),
        attempt(
          finishedAt: lastWeek,
          exerciseId: 2,
          topicId: 100,
          questionsTotal: 2,
          correctCount: 2,
        ),
      ];
      final row = amsterdam.weakSpots(events, reference).single;
      expect(row.lastStruggledOn, CalendarDay(2026, 7, 6));
      expect(row.lastPractisedOn, CalendarDay(2026, 8, 18));
      expect(row.questionsSeen, 6);
      expect(row.questionsWrong, 1);
    });
  });

  group('weak spots: count against rate', () {
    // Everything here is finished on the reference day, so every decay is
    // exactly 1 and the scores are the bare damped rates.
    final today = DateTime.utc(2026, 8, 25, 8);

    List<StudyGoEvent> threeTopics() => [
      attempt(
        finishedAt: today,
        exerciseId: 1,
        topicId: 400,
        topicTitle: 'Thirteen questions, three wrong',
        questionsTotal: 13,
        correctCount: 10,
      ),
      attempt(
        finishedAt: today,
        exerciseId: 2,
        topicId: 500,
        topicTitle: 'Three questions, two wrong',
        questionsTotal: 3,
        correctCount: 1,
      ),
      attempt(
        finishedAt: today,
        exerciseId: 3,
        topicId: 600,
        topicTitle: 'One question, one wrong',
        questionsTotal: 1,
        correctCount: 0,
      ),
    ];

    test('two wrong of three outranks three wrong of thirteen', () {
      // The case the plan asked to decide. 2/(3+5) = 0.250 against
      // 3/(13+5) = 0.167: the short topic wins, and the claim behind that is
      // about children rather than arithmetic — two wrong out of three is a
      // lesson that did not land, three out of thirteen is ordinary learning.
      final rows = amsterdam.weakSpots(threeTopics(), reference);
      expect(rows.first.topicId, 500);
      expect(rows.first.score, closeTo(0.25, 1e-9));
      // Ranking by raw count would have put 400 first: it has the most wrong
      // answers of the three.
      expect(rows.first.questionsWrong, 2);
      expect(
        rows.firstWhere((r) => r.topicId == 400).questionsWrong,
        greaterThan(rows.first.questionsWrong),
      );
    });

    test('a single wrong answer on a single question does not top it', () {
      // Ranking by raw rate would have put 600 first at 100% wrong. The
      // damping puts it level with the thirteen-question topic on score and
      // below it on the evidence tiebreak.
      final rows = amsterdam.weakSpots(threeTopics(), reference);
      expect(rows.map((r) => r.topicId), [500, 400, 600]);
      expect(rows[1].score, rows[2].score);
      expect(rows[1].weightedWrong, greaterThan(rows[2].weightedWrong));
      expect(rows[2].errorRate, 1.0);
    });
  });

  group('weak spots drop off when they stop being weak', () {
    final inJuly = DateTime.utc(2026, 7, 6, 12);
    final recently = DateTime.utc(2026, 8, 24, 12);

    ExerciseAttempt badInJuly() => attempt(
      finishedAt: inJuly,
      exerciseId: 1,
      topicId: 300,
      questionsTotal: 5,
      correctCount: 2,
    );

    test('a topic re-tested clean is gone from the list', () {
      final events = [
        badInJuly(),
        attempt(
          finishedAt: recently,
          exerciseId: 2,
          topicId: 300,
          questionsTotal: 5,
          correctCount: 5,
        ),
      ];
      expect(amsterdam.weakSpots(events, reference), isEmpty);
    });

    test('answers that look better than StudyGo\'s own count clear nothing', () {
      // Two ways the marks come out clean over an exercise that was not: a
      // tick-all question half answered is marked right, and a question with
      // no answer at all has no mark.
      for (final marked in [5, 4]) {
        final events = [
          badInJuly(),
          attempt(
            finishedAt: recently,
            exerciseId: 2,
            topicId: 300,
            questionsTotal: 5,
            correctCount: 4,
          ),
          ...answers(exerciseId: 2, count: marked),
        ];
        final spot = amsterdam.weakSpots(events, reference).single;
        expect(spot.questionsWrong, 4, reason: '3 in July and 1 now');
        expect(spot.questionsSeen, 10);
      }
    });

    test('without the clean re-test the same topic is listed', () {
      // The control, so the previous test is about recovery rather than about
      // the topic never having qualified.
      expect(amsterdam.weakSpots([badInJuly()], reference).single.topicId, 300);
    });

    test('one lucky answer does not clear a topic', () {
      // Two questions is below the shortest exercise StudyGo serves, so "he
      // got them all right" is not yet evidence of anything.
      final events = [
        badInJuly(),
        attempt(
          finishedAt: recently,
          exerciseId: 2,
          topicId: 300,
          questionsTotal: 2,
          correctCount: 2,
        ),
      ];
      expect(amsterdam.weakSpots(events, reference).single.topicId, 300);
    });

    test('a topic he has never got wrong is not on the list at all', () {
      final events = [
        attempt(
          finishedAt: recently,
          topicId: 700,
          questionsTotal: 10,
          correctCount: 10,
        ),
      ];
      expect(amsterdam.weakSpots(events, reference), isEmpty);
    });

    test('an empty stream is an empty list', () {
      expect(amsterdam.weakSpots(const [], reference), isEmpty);
    });
  });

  group("StudyGo's own difficult flag contributes", () {
    final today = DateTime.utc(2026, 8, 25, 8);

    List<StudyGoEvent> twins() => [
      attempt(
        finishedAt: today,
        exerciseId: 1,
        topicId: 800,
        questionsTotal: 6,
        correctCount: 4,
      ),
      attempt(
        finishedAt: today,
        exerciseId: 2,
        topicId: 900,
        questionsTotal: 6,
        correctCount: 4,
      ),
    ];

    test('two identical topics tie until StudyGo breaks the tie', () {
      final tied = amsterdam.weakSpots(twins(), reference);
      expect(tied.map((r) => r.topicId), [800, 900]);
      expect(tied[0].score, tied[1].score);

      final flagged = amsterdam.weakSpots([
        ...twins(),
        topicSnapshot(topicId: 900, isDifficult: true),
      ], reference);
      expect(flagged.map((r) => r.topicId), [900, 800]);
      expect(flagged.first.flaggedDifficult, isTrue);
      expect(
        flagged.first.score,
        closeTo(flagged.last.score * TopicWeakSpot.difficultBoost, 1e-12),
      );
    });

    test('the flag adjusts an order, it never nominates a topic', () {
      // A flagged topic with nothing wrong is a suggestion, not a weak spot,
      // and belongs in notStartedTopics or nowhere.
      final events = <StudyGoEvent>[
        attempt(
          finishedAt: today,
          topicId: 900,
          questionsTotal: 6,
          correctCount: 6,
        ),
        topicSnapshot(topicId: 900, isDifficult: true),
      ];
      expect(amsterdam.weakSpots(events, reference), isEmpty);
    });

    test('the newest snapshot wins when StudyGo changes its mind', () {
      final events = <StudyGoEvent>[
        ...twins(),
        topicSnapshot(
          topicId: 900,
          isDifficult: true,
          observedAt: DateTime.utc(2026, 8, 1, 9),
        ),
        topicSnapshot(
          topicId: 900,
          isDifficult: false,
          observedAt: DateTime.utc(2026, 8, 24, 9),
        ),
      ];
      final rows = amsterdam.weakSpots(events, reference);
      expect(
        rows.firstWhere((r) => r.topicId == 900).flaggedDifficult,
        isFalse,
      );
      expect(rows.map((r) => r.topicId), [800, 900]);
    });
  });

  group('weak spots read questions where they were synced', () {
    final today = DateTime.utc(2026, 8, 25, 8);

    test('per-question outcomes win over the attempt counters', () {
      // No double counting: the attempt claims five wrong, and the questions
      // know that three of those were skipped.
      final events = <StudyGoEvent>[
        attempt(
          finishedAt: today,
          exerciseId: 11,
          topicId: 100,
          questionsTotal: 10,
          correctCount: 5,
        ),
        ...answers(exerciseId: 11, count: 10, wrong: 2, skipped: 3),
      ];
      final row = amsterdam.weakSpots(events, reference).single;
      expect(row.questionsSeen, 10);
      expect(row.questionsWrong, 2);
      expect(row.questionsSkipped, 3);
    });

    test("the attempt's own counters stand in when they were not", () {
      final events = [
        attempt(
          finishedAt: today,
          exerciseId: 11,
          topicId: 100,
          questionsTotal: 10,
          correctCount: 5,
        ),
      ];
      final row = amsterdam.weakSpots(events, reference).single;
      expect(row.questionsSeen, 10);
      expect(row.questionsWrong, 5);
    });

    test('a skipped question counts half a wrong one, and still counts', () {
      // "Got it wrong" and "did not try" are different signals about a child.
      // Half is a judgement and the arithmetic says so exactly.
      final skipped = <StudyGoEvent>[
        attempt(
          finishedAt: today,
          exerciseId: 11,
          topicId: 100,
          questionsTotal: 4,
          correctCount: 3,
        ),
        ...answers(exerciseId: 11, count: 4, skipped: 1),
      ];
      final wrong = <StudyGoEvent>[
        attempt(
          finishedAt: today,
          exerciseId: 21,
          topicId: 200,
          questionsTotal: 4,
          correctCount: 3,
        ),
        ...answers(exerciseId: 21, count: 4, wrong: 1),
      ];

      final rows = amsterdam.weakSpots([...skipped, ...wrong], reference);
      expect(rows.map((r) => r.topicId), [200, 100]);
      final passedOver = rows.firstWhere((r) => r.topicId == 100);
      expect(passedOver.questionsSkipped, 1);
      expect(passedOver.questionsWrong, 0);
      expect(passedOver.weightedWrong, TopicWeakSpot.skippedWeight);
      // The skip stays in the denominator: it was served to the child.
      expect(passedOver.questionsSeen, 4);
      expect(passedOver.weightedSeen, 4);
    });

    test('a skipped question is not also counted as a wrong one', () {
      // StudyGo reports an `is_correct` for a skipped question anyway, so
      // both flags are false together constantly.
      final events = <StudyGoEvent>[
        attempt(
          finishedAt: today,
          exerciseId: 11,
          topicId: 100,
          questionsTotal: 2,
          correctCount: 1,
        ),
        answer(exerciseId: 11, questionId: 1, wasCorrect: true),
        answer(
          exerciseId: 11,
          questionId: 2,
          wasCorrect: false,
          wasSkipped: true,
        ),
      ];
      final row = amsterdam.weakSpots(events, reference).single;
      expect(row.questionsWrong, 0);
      expect(row.questionsSkipped, 1);
      expect(row.questionsMissed, 1);
    });

    test('questions the attempt counted but neither scored are skips', () {
      final events = [
        attempt(
          finishedAt: today,
          exerciseId: 11,
          topicId: 100,
          questionsTotal: 10,
          correctCount: 5,
          incorrectCount: 3,
        ),
      ];
      final row = amsterdam.weakSpots(events, reference).single;
      expect(row.questionsWrong, 3);
      expect(row.questionsSkipped, 2);
      expect(row.weightedWrong, 3 + 2 * TopicWeakSpot.skippedWeight);
    });

    test('outcomes with no attempt behind them are ignored, not fatal', () {
      // Without the attempt there is no topic to file them under and no date
      // to age them by.
      final events = answers(exerciseId: 999, count: 3, wrong: 3);
      expect(amsterdam.weakSpots(events, reference), isEmpty);
    });

    test('an attempt after the reference day is ignored', () {
      final events = [
        attempt(
          finishedAt: DateTime.utc(2026, 8, 26, 12),
          topicId: 100,
          questionsTotal: 10,
          correctCount: 0,
        ),
      ];
      expect(amsterdam.weakSpots(events, reference), isEmpty);
    });
  });

  test('a weak spot never carries what the child typed', () {
    // The fixture's real wrong answer was "4mm" where "40" was expected — the
    // child measured correctly and wrote the wrong unit. That is the most
    // personal thing this app holds, this layer is one step from a chart and
    // two from an export, and no field on the row could carry it.
    final events = <StudyGoEvent>[
      attempt(
        finishedAt: DateTime.utc(2026, 8, 25, 8),
        exerciseId: 11,
        topicId: 100,
        questionsTotal: 3,
        correctCount: 2,
      ),
      answer(
        exerciseId: 11,
        wasCorrect: false,
        givenAnswer: 'vier millimeter',
        expectedAnswer: 'veertig',
      ),
      answer(exerciseId: 11, questionId: 2),
      answer(exerciseId: 11, questionId: 3),
    ];
    final row = amsterdam.weakSpots(events, reference).single;
    expect(row.questionsWrong, 1);
    expect(row.toString(), isNot(contains('vier millimeter')));
    expect(row.toString(), isNot(contains('veertig')));
  });

  group('not started: work StudyGo suggests and he has not done', () {
    test('a suggested topic with no attempt is a gap', () {
      final events = <StudyGoEvent>[
        suggestion(topicId: 2125, title: 'Samenleven (Nectar)'),
        suggestion(topicId: capturedTopicId, title: 'Geodriehoek'),
        attempt(finishedAt: DateTime.utc(2026, 8, 23, 15), topicId: 1620),
      ];
      final rows = amsterdam.notStartedTopics(events, reference);
      expect(rows.map((r) => r.topicId), [2125]);
      expect(rows.single.title, 'Samenleven (Nectar)');
      expect(rows.single.subjectName, 'Biologie');
    });

    test('an attempt after the reference day does not count as started', () {
      final events = <StudyGoEvent>[
        suggestion(topicId: 1620),
        attempt(finishedAt: DateTime.utc(2026, 8, 26, 15), topicId: 1620),
      ];
      expect(
        amsterdam.notStartedTopics(events, reference).map((r) => r.topicId),
        [1620],
      );
    });

    test('the newest observation of a standing suggestion wins', () {
      final events = [
        suggestion(
          topicId: 2125,
          remainingMinutes: 10,
          observedAt: DateTime.utc(2026, 8, 20, 9),
        ),
        suggestion(
          topicId: 2125,
          remainingMinutes: 4,
          observedAt: DateTime.utc(2026, 8, 24, 9),
        ),
      ];
      final row = amsterdam.notStartedTopics(events, reference).single;
      expect(row.remainingMinutes, 4);
      expect(row.suggestedAt, DateTime.utc(2026, 8, 24, 9));
      expect(row.isPartlyDone, isTrue);
    });

    test('an untouched topic is not reported as part done', () {
      final row = amsterdam.notStartedTopics([
        suggestion(topicId: 2125),
      ], reference).single;
      expect(row.isPartlyDone, isFalse);
    });

    test("StudyGo's difficult flag rides along and sorts first", () {
      // Not started *and* already flagged hard is the most actionable row in
      // the whole report.
      final events = <StudyGoEvent>[
        suggestion(topicId: 10, remainingMinutes: 2, estimateMinutes: 2),
        suggestion(topicId: 20, remainingMinutes: 30, estimateMinutes: 30),
        topicSnapshot(topicId: 20, isDifficult: true),
      ];
      final rows = amsterdam.notStartedTopics(events, reference);
      expect(rows.map((r) => r.topicId), [20, 10]);
      expect(rows.first.flaggedDifficult, isTrue);
    });

    test('otherwise the shortest thing he could do next comes first', () {
      final events = [
        suggestion(topicId: 10, remainingMinutes: 30, estimateMinutes: 30),
        suggestion(topicId: 20, remainingMinutes: null, estimateMinutes: null),
        suggestion(topicId: 30, remainingMinutes: 5, estimateMinutes: 5),
      ];
      // An unknown length is not a short one, so it sorts after both.
      expect(
        amsterdam.notStartedTopics(events, reference).map((r) => r.topicId),
        [30, 10, 20],
      );
    });

    test('an empty stream is an empty list', () {
      expect(amsterdam.notStartedTopics(const [], reference), isEmpty);
    });
  });

  group('upcoming lessons are compared by the clock, not by the day', () {
    // The real capture: series 384, one booking, 2026-08-27T16:00:00Z.
    final lessonStart = DateTime.utc(2026, 8, 27, 16);

    test('this afternoon is upcoming at two and finished by six', () {
      final events = [lesson(startTime: lessonStart)];
      expect(
        amsterdam.upcomingLessons(events, DateTime.utc(2026, 8, 27, 14)),
        hasLength(1),
      );
      expect(
        amsterdam.upcomingLessons(events, DateTime.utc(2026, 8, 27, 18)),
        isEmpty,
      );
    });

    test('a lesson under way is kept, and reports how long ago it began', () {
      // A live capture caught StudyGo reporting minutes_until_start: -9 for a
      // lesson in progress. The filter used to require a start strictly after
      // the reference, so the parent opening the app at that moment was told
      // nothing about what their child was doing right then.
      final events = [lesson(startTime: lessonStart)];
      final rows = amsterdam.upcomingLessons(
        events,
        lessonStart.add(const Duration(minutes: 9)),
      );

      expect(rows, hasLength(1));
      expect(rows.single.minutesUntilStart, -9);
      expect(rows.single.isInProgress, isTrue);
    });

    test('it drops once a 45-minute lesson must have finished', () {
      // Lessons run 30–45 minutes; MetricsEngine.inProgressGrace is 45.
      // Keeping it longer would state confidently that a child is in a lesson
      // that ended.
      final events = [lesson(startTime: lessonStart)];

      expect(
        amsterdam.upcomingLessons(
          events,
          lessonStart.add(const Duration(minutes: 44)),
        ),
        hasLength(1),
      );
      expect(
        amsterdam.upcomingLessons(
          events,
          lessonStart.add(const Duration(minutes: 46)),
        ),
        isEmpty,
      );
    });

    test('two views of one lesson minutes apart are not equal', () {
      // minutesUntilStart was added late and left out of ==/hashCode, so a
      // lesson under way compared equal to the same lesson still ahead —
      // invisible to any set, map or equality-based test.
      final events = [lesson(startTime: lessonStart)];
      final ahead = amsterdam
          .upcomingLessons(events, lessonStart.subtract(const Duration(minutes: 10)))
          .single;
      final running = amsterdam
          .upcomingLessons(events, lessonStart.add(const Duration(minutes: 10)))
          .single;

      expect(ahead.isInProgress, isFalse);
      expect(running.isInProgress, isTrue);
      expect(ahead, isNot(running));
      expect({ahead, running}, hasLength(2));
    });

    test('a lesson still ahead reports positive minutes', () {
      final events = [lesson(startTime: lessonStart)];
      final rows = amsterdam.upcomingLessons(
        events,
        lessonStart.subtract(const Duration(minutes: 25)),
      );

      expect(rows.single.minutesUntilStart, 25);
      expect(rows.single.isInProgress, isFalse);
    });

    test('later today is zero days away, and tomorrow is one', () {
      final events = [
        lesson(startTime: lessonStart),
        lesson(
          lessonId: 8,
          scheduledLessonId: 6363,
          startTime: DateTime.utc(2026, 8, 28, 16),
        ),
      ];
      final rows = amsterdam.upcomingLessons(
        events,
        DateTime.utc(2026, 8, 27, 14),
      );
      expect(rows.map((r) => r.daysUntil), [0, 1]);
      expect(rows.first.startsOn, CalendarDay(2026, 8, 27));
    });

    test('a lesson with no start time is not upcoming work', () {
      final events = [
        lesson(startTime: null, isPlanned: false, scheduledLessonId: null),
      ];
      expect(amsterdam.upcomingLessons(events, reference), isEmpty);
    });

    test('soonest first, and the order is total', () {
      final events = [
        lesson(
          lessonId: 9,
          scheduledLessonId: 3,
          startTime: DateTime.utc(2026, 9, 3, 16),
        ),
        lesson(lessonId: 7, scheduledLessonId: 1, startTime: lessonStart),
        lesson(lessonId: 8, scheduledLessonId: 2, startTime: lessonStart),
      ];
      expect(
        amsterdam.upcomingLessons(events, reference).map((r) => r.lessonId),
        [7, 8, 9],
      );
    });

    test('a booked series is listed once, as the booking', () {
      // StudyGo shares `lessonId` between a booking and the same series'
      // standing recommendation, and a recommendation already acted on is not
      // a second piece of upcoming work.
      final events = [
        lesson(lessonId: 384, scheduledLessonId: 6362, startTime: lessonStart),
        lesson(
          lessonId: 384,
          scheduledLessonId: null,
          startTime: lessonStart,
          isPlanned: false,
        ),
      ];
      final rows = amsterdam.upcomingLessons(events, reference);
      expect(rows, hasLength(1));
      expect(rows.single.isPlanned, isTrue);
      expect(rows.single.scheduledLessonId, 6362);
    });

    test('a booking that has passed does not hide a new recommendation', () {
      final rows = amsterdam.upcomingLessons([
        lesson(
          lessonId: 384,
          scheduledLessonId: 6362,
          startTime: reference.subtract(const Duration(days: 7)),
        ),
        lesson(
          lessonId: 384,
          scheduledLessonId: null,
          startTime: lessonStart,
          isPlanned: false,
        ),
      ], reference);
      expect(rows.single.isPlanned, isFalse);
    });

    test('a booking without a date still hides it', () {
      // The card says nobody has signed up.
      final rows = amsterdam.upcomingLessons([
        lesson(lessonId: 384, scheduledLessonId: 6362, startTime: null),
        lesson(
          lessonId: 384,
          scheduledLessonId: null,
          startTime: lessonStart,
          isPlanned: false,
        ),
      ], reference);
      expect(rows, isEmpty);
    });

    test('two bookings in one series stay two lessons', () {
      final events = [
        lesson(lessonId: 384, scheduledLessonId: 6362, startTime: lessonStart),
        lesson(
          lessonId: 384,
          scheduledLessonId: 6363,
          startTime: DateTime.utc(2026, 9, 3, 16),
        ),
      ];
      expect(amsterdam.upcomingLessons(events, reference), hasLength(2));
    });

    test('the same booking seen twice is deduplicated, newest winning', () {
      final events = [
        lesson(
          startTime: lessonStart,
          upcomingCount: 2,
          observedAt: DateTime.utc(2026, 8, 20, 9),
        ),
        lesson(
          startTime: lessonStart,
          upcomingCount: 1,
          observedAt: DateTime.utc(2026, 8, 24, 9),
        ),
      ];
      final rows = amsterdam.upcomingLessons(events, reference);
      expect(rows, hasLength(1));
      expect(rows.single.upcomingCount, 1);
      expect(rows.single.hasUnlistedOccurrences, isFalse);
    });

    test('StudyGo saying there are more is carried, not swallowed', () {
      // The captured series has upcoming_scheduled_lessons_count: 2 and one
      // start time. The second lesson is simply not in the payload, and a
      // report that showed one where StudyGo said two would be quietly wrong.
      final rows = amsterdam.upcomingLessons([
        lesson(startTime: lessonStart, upcomingCount: 2),
      ], reference);
      expect(rows.single.upcomingCount, 2);
      expect(rows.single.hasUnlistedOccurrences, isTrue);
    });

    test('an empty stream is an empty list', () {
      expect(amsterdam.upcomingLessons(const [], reference), isEmpty);
    });
  });

  group('what he had and has not been back to', () {
    // 25 Aug is the reference. 6 Jul is 50 days back, 3 Aug is 22, 18 Aug is
    // 7. At the 21-day single-session half-life those are 0.192, 0.485 and
    // 0.794 of a session's knowledge left.
    final inJuly = DateTime.utc(2026, 7, 6, 12);
    final julyEarlier = DateTime.utc(2026, 7, 2, 12);
    final lastWeek = DateTime.utc(2026, 8, 18, 12);

    List<FadingTopic> fading(List<StudyGoEvent> events) =>
        amsterdam.fadingTopics(events, reference, excluding: const []);

    test('a topic he got right in July and never reopened is named', () {
      final rows = fading([
        attempt(
          finishedAt: inJuly,
          topicId: 100,
          topicTitle: 'Aanzichten',
          questionsTotal: 4,
          correctCount: 4,
        ),
      ]);
      final row = rows.single;
      expect(row.topicId, 100);
      expect(row.daysSince, 50);
      expect(row.sessionDays, 1);
      expect(row.questionsCorrect, 4);
      // 0.5 ^ (50 / 21).
      expect(row.retention, closeTo(0.1920, 1e-4));
      expect(row.lastPractisedOn, CalendarDay(2026, 7, 6));
    });

    test('a topic from the last school year is not', () {
      // The oldest rank first and the panel shows a handful, so topics nobody
      // is taught any more took every row from the ones worth an evening.
      List<int> daysSince(int days) => fading([
            attempt(
                finishedAt: reference.subtract(Duration(days: days)),
                topicId: 100,
                questionsTotal: 4,
                correctCount: 4),
          ]).map((row) => row.daysSince).toList();

      expect(daysSince(FadingTopic.maximumAgeDays), [90]);
      expect(daysSince(FadingTopic.maximumAgeDays + 1), isEmpty);
    });

    test('a topic he practised last week is not', () {
      // 0.794 is above the three-fifths threshold, and there is nothing to do
      // about a topic he saw on Tuesday. A panel that named it anyway would
      // be noise a reader learns to skip.
      expect(fading([attempt(finishedAt: lastWeek, topicId: 100)]), isEmpty);
    });

    test('two sessions a few days apart outlast one, at the same age', () {
      // Both topics were last touched on 6 July, so age is held constant and
      // the only difference is that one was practised on two separate days.
      // This is the entire spacing claim, isolated.
      final rows = fading([
        attempt(finishedAt: inJuly, exerciseId: 1, topicId: 100,
            questionsTotal: 4, correctCount: 4),
        attempt(finishedAt: julyEarlier, exerciseId: 2, topicId: 200,
            questionsTotal: 4, correctCount: 4),
        attempt(finishedAt: inJuly, exerciseId: 3, topicId: 200,
            questionsTotal: 4, correctCount: 4),
      ]);
      expect(rows.map((r) => r.topicId), [100, 200]);
      expect(rows[0].sessionDays, 1);
      expect(rows[1].sessionDays, 2);
      // 21 days against 42.
      expect(rows[0].halfLifeDays, 21);
      expect(rows[1].halfLifeDays, 42);
      expect(rows[0].retention, closeTo(0.1920, 1e-4));
      expect(rows[1].retention, closeTo(0.4381, 1e-4));
    });

    test('three exercises in one evening are one session, not three', () {
      // The control for the test above, and the reason `_FadingTally` keeps a
      // set of days rather than a count of attempts. Cramming must not buy
      // durability — that is the one thing the spacing effect is about.
      final crammed = fading([
        for (var i = 0; i < 3; i++)
          attempt(finishedAt: inJuly, exerciseId: i, topicId: 100,
              questionsTotal: 4, correctCount: 4),
      ]).single;
      final spaced = fading([
        attempt(finishedAt: julyEarlier, exerciseId: 1, topicId: 100,
            questionsTotal: 4, correctCount: 4),
        attempt(finishedAt: inJuly, exerciseId: 2, topicId: 100,
            questionsTotal: 4, correctCount: 4),
      ]).single;

      expect(crammed.sessionDays, 1);
      expect(spaced.sessionDays, 2);
      expect(crammed.questionsAttempted, greaterThan(spaced.questionsAttempted),
          reason: 'the crammed topic must have more practice behind it, or '
              'this proves nothing about how it is counted');
      expect(crammed.score, greaterThan(spaced.score));
    });

    test('a topic with fewer than three questions is not evidence', () {
      // Below one short StudyGo exercise, "he knew this" rests on one or two
      // answers, and a list of things to revisit should not be built out of
      // things he may never have known.
      expect(
        fading([
          attempt(finishedAt: inJuly, topicId: 100,
              questionsTotal: 2, correctCount: 2),
        ]),
        isEmpty,
      );
    });

    test('practice after the reference day is not counted', () {
      // A report about the past must not know about the future — the rule
      // `notStartedTopics` states. Without it, asking about July would find
      // topics fresh because of August.
      final rows = amsterdam.fadingTopics(
        [
          attempt(finishedAt: julyEarlier, exerciseId: 1, topicId: 100,
              questionsTotal: 4, correctCount: 4),
          attempt(finishedAt: lastWeek, exerciseId: 2, topicId: 100,
              questionsTotal: 4, correctCount: 4),
        ],
        DateTime.utc(2026, 7, 20, 12),
        excluding: const [],
      );
      expect(rows.single.lastPractisedOn, CalendarDay(2026, 7, 2));
      expect(rows.single.sessionDays, 1);
    });

    test('a weak spot is never also a fading topic', () {
      // The partition. One topic in two panels under two different reasons
      // would make a parent reconcile them, and "he is getting this wrong" is
      // the more urgent framing of the two.
      final events = [
        attempt(finishedAt: inJuly, exerciseId: 1, topicId: 100,
            questionsTotal: 4, correctCount: 1),
        attempt(finishedAt: inJuly, exerciseId: 2, topicId: 200,
            questionsTotal: 4, correctCount: 4),
      ];
      final spots = amsterdam.weakSpots(events, reference);
      expect(spots.map((s) => s.topicId), contains(100));

      final rows = amsterdam.fadingTopics(events, reference, excluding: spots);
      expect(rows.map((r) => r.topicId), [200]);
    });

    test('the two lists stay disjoint over a whole standing report', () {
      // Asserted against what the dashboard actually builds, rather than
      // against a hand-picked exclusion list, because the partition is a
      // property of `standingAt` wiring the two together correctly.
      final standing = amsterdam.standingAt([
        attempt(finishedAt: inJuly, exerciseId: 1, topicId: 100,
            questionsTotal: 4, correctCount: 1),
        attempt(finishedAt: inJuly, exerciseId: 2, topicId: 200,
            questionsTotal: 4, correctCount: 4),
        attempt(finishedAt: julyEarlier, exerciseId: 3, topicId: 300,
            questionsTotal: 8, correctCount: 8),
      ], reference);

      final spots = {for (final s in standing.weakSpots) s.topicId};
      final faded = {for (final f in standing.fading) f.topicId};
      expect(spots, isNotEmpty);
      expect(faded, isNotEmpty);
      expect(spots.intersection(faded), isEmpty);
    });

  });
}
