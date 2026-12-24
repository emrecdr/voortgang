import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/parser/events.dart';

// The Amsterdam rule is imported from the Task 1 suite rather than copied.
// A second copy of the EU summer-time rule living here could drift from the
// one that file validates against real calendar facts ("the transition really
// is the last Sunday of March 2026"), and the DST streak case below would then
// be asserting against a fake that nobody checks. Importing a test library
// does not run its `main`; only `EuropeAmsterdam` crosses over.
import 'time_buckets_test.dart' show EuropeAmsterdam;
import '../support/captured.dart';

/// An attempt with plausible defaults, so each test states only the fields it
/// is actually about.
///
/// The identity — topic, chapter, subject, title — comes from
/// `support/captured.dart`, whose values are asserted against
/// `exercise_results.json`, so a test reading `attempt(finishedAt: ...)`
/// names something StudyGo really served.
///
/// The counts are chosen, not captured: 10 questions with 5 right makes
/// "50%" checkable by eye, where the capture is 2 of 3 reported as 66. The
/// truncation that 66 shows is asserted separately, below.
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
  DateTime? observedAt,
}) {
  return ExerciseAttempt(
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
    // StudyGo truncates rather than rounds; the fixture is 2 of 3 reported as
    // 66. Mirrored here so a test can prove the engine ignores it.
    percentage: questionsTotal == 0 ? 0 : (correctCount * 100) ~/ questionsTotal,
    localizedGrade: null,
    targetGrade: null,
    observedAt: observedAt ?? DateTime.utc(2026, 8, 25, 18),
  );
}

ProfileSnapshot profile({
  int streakCount = 13,
  bool streakActive = true,
  required DateTime observedAt,
}) {
  return ProfileSnapshot(
    userId: 100000000,
    streakCount: streakCount,
    streakActive: streakActive,
    formattedGrade: '1 havo',
    observedAt: observedAt,
  );
}

void main() {
  const amsterdam = MetricsEngine(TimeBuckets(EuropeAmsterdam()));
  const utc = MetricsEngine(TimeBuckets(FixedOffsetZone.utc));

  group('an empty stream is zero, never a crash and never a NaN', () {
    final day = CalendarDay(2026, 8, 25);

    test('every count in the day summary is zero', () {
      final summary = utc.summariseDay(const [], day);
      expect(summary.bucket, day);
      expect(summary.attemptCount, 0);
      expect(summary.timeSpent, Duration.zero);
      expect(summary.questionsAttempted, 0);
      expect(summary.questionsCorrect, 0);
      expect(summary.questionsIncorrect, 0);
      expect(summary.topicsPractised, 0);
      expect(summary.chaptersTouched, 0);
    });

    test('accuracy is absent rather than zero', () {
      // Zero would read as "got everything wrong", which is a different fact
      // about a child than "did not practise" and would be acted on
      // differently. Absence is the only honest answer.
      expect(utc.summariseDay(const [], day).accuracy, isNull);
    });

    test('practisedOn answers false rather than throwing', () {
      expect(utc.practisedOn(const [], day), isFalse);
    });

    test('the breakdowns and the grouped summaries are empty', () {
      expect(utc.accuracyBySubject(const []), isEmpty);
      expect(utc.accuracyByTopic(const []), isEmpty);
      expect(utc.dailySummaries(const []), isEmpty);
      expect(utc.weeklySummaries(const []), isEmpty);
      expect(utc.monthlySummaries(const []), isEmpty);
    });

    test('the streak is zero with no last practised day', () {
      final status = utc.streakAt(const [], DateTime.utc(2026, 8, 25, 12));
      expect(status.computed.days, 0);
      expect(status.computed.lastPractisedDay, isNull);
      expect(status.computed.referenceDay, day);
      expect(status.computed.isAtRisk, isFalse);
      expect(status.reported, isNull);
    });
  });

  group('did he practise at all today', () {
    test('a 23:30Z attempt is the next local day in Amsterdam', () {
      final events = [attempt(finishedAt: DateTime.utc(2026, 8, 24, 23, 30))];
      expect(amsterdam.practisedOn(events, CalendarDay(2026, 8, 25)), isTrue);
      expect(amsterdam.practisedOn(events, CalendarDay(2026, 8, 24)), isFalse);
      // Same instant, same events, a different zone: the honest failure mode
      // of a metric that bucketed the UTC fields directly.
      expect(utc.practisedOn(events, CalendarDay(2026, 8, 24)), isTrue);
    });

    test('only a finished attempt counts, not any other kind of event', () {
      // Phase 3 established that `recent_items.last_touched` measures
      // interaction rather than practice, and left it unparsed for that
      // reason. The same line is drawn here: opening the app, having a
      // suggestion, or carrying a streak counter is not practising.
      final observedToday = DateTime.utc(2026, 8, 25, 19);
      final events = <StudyGoEvent>[
        profile(observedAt: observedToday),
        PracticeSuggestion(
          topicId: capturedTopicId,
          title: capturedTopicTitle,
          subjectId: capturedSubjectId,
          subjectName: capturedSubjectName,
          estimateMinutes: 10,
          remainingMinutes: 10,
          observedAt: observedToday,
        ),
      ];
      expect(utc.practisedOn(events, CalendarDay(2026, 8, 25)), isFalse);
      expect(utc.summariseDay(events, CalendarDay(2026, 8, 25)).attemptCount, 0);
    });
  });

  group('a day adds up to numbers that can be checked by hand', () {
    // 248 + 120 + 60 = 428 seconds; 3 + 5 + 2 = 10 questions;
    // 2 + 4 + 1 = 7 correct; 1 + 1 + 1 = 3 incorrect.
    final events = <StudyGoEvent>[
      attempt(
        finishedAt: DateTime.utc(2026, 8, 25, 15, 59, 20),
        exerciseId: 1,
        elapsedSeconds: 248,
        questionsTotal: 3,
        correctCount: 2,
      ),
      attempt(
        finishedAt: DateTime.utc(2026, 8, 25, 16, 30),
        exerciseId: 2,
        topicId: 1621,
        chapterId: 163,
        elapsedSeconds: 120,
        questionsTotal: 5,
        correctCount: 4,
      ),
      attempt(
        finishedAt: DateTime.utc(2026, 8, 25, 17),
        exerciseId: 3,
        topicId: 1622,
        chapterId: 163,
        elapsedSeconds: 60,
        questionsTotal: 2,
        correctCount: 1,
      ),
    ];
    final summary = utc.summariseDay(events, CalendarDay(2026, 8, 25));

    test('minutes are the exact sum of elapsed seconds', () {
      expect(summary.timeSpent, const Duration(seconds: 428));
      expect(summary.timeSpent.inMinutes, 7);
    });

    test('questions attempted and correct are summed', () {
      expect(summary.attemptCount, 3);
      expect(summary.questionsAttempted, 10);
      expect(summary.questionsCorrect, 7);
      expect(summary.questionsIncorrect, 3);
    });

    test('accuracy is derived from the counts, not from StudyGo percentages', () {
      // The three attempts report 66, 80 and 50. Averaging those gives 65.3;
      // the truth is 7 of 10. An average of percentages weights a 2-question
      // attempt as heavily as a 20-question one.
      expect(summary.accuracy, 0.7);
      expect(events.whereType<ExerciseAttempt>().map((a) => a.percentage),
          [66, 80, 50]);
    });

    test('distinct topics and chapters are counted, not attempts', () {
      expect(summary.topicsPractised, 3);
      expect(summary.chaptersTouched, 2);
    });

    test('a day outside the bucket sees none of it', () {
      final other = utc.summariseDay(events, CalendarDay(2026, 8, 26));
      expect(other.attemptCount, 0);
      expect(other.timeSpent, Duration.zero);
    });
  });

  group('two attempts on one topic are two attempts and one topic', () {
    final events = <StudyGoEvent>[
      attempt(
        finishedAt: DateTime.utc(2026, 8, 25, 10),
        exerciseId: 1,
        questionsTotal: 4,
        correctCount: 1,
      ),
      attempt(
        finishedAt: DateTime.utc(2026, 8, 25, 16),
        exerciseId: 2,
        questionsTotal: 4,
        correctCount: 3,
      ),
    ];

    test('the topic count does not double', () {
      final summary = utc.summariseDay(events, CalendarDay(2026, 8, 25));
      expect(summary.attemptCount, 2);
      expect(summary.topicsPractised, 1);
      expect(summary.chaptersTouched, 1);
      expect(summary.questionsAttempted, 8);
    });

    test('the topic breakdown pools both attempts into one row', () {
      final rows = utc.accuracyByTopic(events);
      expect(rows, hasLength(1));
      expect(rows.single.topicId, 1620);
      expect(rows.single.attemptCount, 2);
      expect(rows.single.questionsAttempted, 8);
      expect(rows.single.questionsCorrect, 4);
      expect(rows.single.accuracy, 0.5);
    });
  });

  group('a chapter test is practice, and not a topic', () {
    final day = DateTime.utc(2026, 8, 25, 10);
    final reference = DateTime.utc(2026, 8, 25, 18);
    final events = [
      attempt(finishedAt: day, elapsedSeconds: 120, chapterId: 7),
      chapterTest(
          finishedAt: day.add(const Duration(hours: 1)),
          chapterId: 8,
          elapsedSeconds: 300,
          questionsTotal: 12,
          correctCount: 9),
    ];

    test('it counts toward the day: time, questions and the chapter', () {
      final summary =
          amsterdam.summariseDay(events, amsterdam.buckets.dayOf(day));

      expect(summary.attemptCount, 2);
      expect(summary.timeSpent, const Duration(minutes: 7));
      expect(summary.questionsAttempted, 22);
      expect(summary.questionsCorrect, 14);
      expect(summary.chaptersTouched, 2);
      expect(summary.topicsPractised, 1);
    });

    test('on its own it is a day practised', () {
      expect(
          amsterdam.practisedOn(
              [chapterTest(finishedAt: day)], amsterdam.buckets.dayOf(day)),
          isTrue);
    });

    test('it counts toward its subject and toward no topic', () {
      expect(amsterdam.accuracyBySubject(events).single.questionsAttempted, 22);
      final topic = amsterdam.accuracyByTopic(events).single;
      expect(topic.topicId, capturedTopicId);
      expect(topic.questionsAttempted, 10);
    });

    test('its mistakes are not laid at the door of a topic', () {
      final spots = amsterdam.weakSpots(events, reference);
      expect(spots.map((s) => s.topicId), [capturedTopicId]);
      expect(spots.single.questionsWrong, 5);
      expect(
          amsterdam.weakSpots([chapterTest(finishedAt: day)], reference),
          isEmpty);
    });

    test('it does not fade as a topic does', () {
      // Long enough to have faded, and within `FadingTopic.maximumAgeDays`.
      final longAgo = DateTime.utc(2026, 7, 2, 10);
      expect(
        amsterdam.fadingTopics([
          chapterTest(finishedAt: longAgo, questionsTotal: 40, correctCount: 40),
        ], reference, excluding: const []),
        isEmpty,
      );
      // The same work on a topic does fade, so the line above says something.
      expect(
        amsterdam.fadingTopics([
          attempt(finishedAt: longAgo, questionsTotal: 40, correctCount: 40),
        ], reference, excluding: const []),
        hasLength(1),
      );
    });
  });

  group('chapters are counted only where StudyGo names one', () {
    test('an attempt with no chapter contributes no chapter', () {
      final events = <StudyGoEvent>[
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 10),
          chapterId: null,
          chapterTitle: null,
        ),
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 11),
          exerciseId: 2,
          topicId: 1621,
        ),
      ];
      final summary = utc.summariseDay(events, CalendarDay(2026, 8, 25));
      expect(summary.topicsPractised, 2);
      // Not 2, and not 3: a missing chapter is absent, not a chapter of its
      // own called "null".
      expect(summary.chaptersTouched, 1);
    });

    test('one topic under two book editions counts as two chapters', () {
      // Documented rather than fixed. Topic 1620 is chapter 162 in edition
      // 1462 and chapter 17881 in edition 1691 — the same material, two ids.
      // The count is of chapter ids touched, which is what the data supports;
      // deduplicating by title would merge genuinely different chapters that
      // happen to share a name. Phase 5 must not label this "chapters
      // finished".
      final events = <StudyGoEvent>[
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 10), chapterId: 162),
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 11),
          exerciseId: 2,
          chapterId: 17881,
          chapterTitle: 'Lijnen en cirkels',
        ),
      ];
      final summary = utc.summariseDay(events, CalendarDay(2026, 8, 25));
      expect(summary.topicsPractised, 1);
      expect(summary.chaptersTouched, 2);
    });
  });

  group('a bucket with attempts but no questions does not divide by zero', () {
    final events = <StudyGoEvent>[
      attempt(
        finishedAt: DateTime.utc(2026, 8, 25, 10),
        elapsedSeconds: 30,
        questionsTotal: 0,
        correctCount: 0,
        incorrectCount: 0,
      ),
    ];

    test('the day summary reports the attempt and no accuracy', () {
      final summary = utc.summariseDay(events, CalendarDay(2026, 8, 25));
      expect(summary.attemptCount, 1);
      expect(summary.timeSpent, const Duration(seconds: 30));
      expect(summary.questionsAttempted, 0);
      expect(summary.accuracy, isNull);
      expect(
        summary.questionsCorrect / summary.questionsAttempted,
        isNaN,
        reason: 'the naive computation this exists to avoid',
      );
    });

    test('the subject and topic breakdowns report no accuracy either', () {
      expect(utc.accuracyBySubject(events).single.accuracy, isNull);
      expect(utc.accuracyByTopic(events).single.accuracy, isNull);
    });

    test('a zero-question attempt does not drag a real accuracy down', () {
      final mixed = <StudyGoEvent>[
        ...events,
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 11),
          exerciseId: 2,
          questionsTotal: 4,
          correctCount: 3,
        ),
      ];
      expect(utc.summariseDay(mixed, CalendarDay(2026, 8, 25)).accuracy, 0.75);
    });

    test('questionsUnresolved names the gap between total and answered', () {
      // StudyGo lets a question be skipped, and a skipped question is in
      // `questions_total_count` but in neither counter. Accuracy therefore
      // divides by the total — matching the percentage the child was shown —
      // and this field is what keeps the difference visible rather than
      // silently folded into "incorrect".
      final skipped = <StudyGoEvent>[
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 10),
          questionsTotal: 5,
          correctCount: 2,
          incorrectCount: 1,
        ),
      ];
      final summary = utc.summariseDay(skipped, CalendarDay(2026, 8, 25));
      expect(summary.questionsAttempted, 5);
      expect(summary.questionsCorrect, 2);
      expect(summary.questionsIncorrect, 1);
      expect(summary.questionsUnresolved, 2);
      expect(summary.accuracy, 0.4);
    });
  });

  group('attempts arriving out of chronological order change nothing', () {
    final chronological = <StudyGoEvent>[
      attempt(
        finishedAt: DateTime.utc(2026, 8, 25, 9),
        exerciseId: 1,
        elapsedSeconds: 100,
        questionsTotal: 4,
        correctCount: 1,
      ),
      attempt(
        finishedAt: DateTime.utc(2026, 8, 25, 12),
        exerciseId: 2,
        topicId: 1621,
        elapsedSeconds: 200,
        questionsTotal: 6,
        correctCount: 5,
      ),
      attempt(
        finishedAt: DateTime.utc(2026, 8, 25, 20),
        exerciseId: 3,
        topicId: 1622,
        elapsedSeconds: 50,
        questionsTotal: 2,
        correctCount: 2,
      ),
    ];

    test('a reversed stream produces an identical summary', () {
      // Sync fans out over several endpoints, so nothing guarantees the order
      // events reach this layer. A metric that quietly assumed one would be
      // wrong only sometimes, which is the worst way to be wrong.
      expect(
        utc.summariseDay(chronological.reversed.toList(), CalendarDay(2026, 8, 25)),
        utc.summariseDay(chronological, CalendarDay(2026, 8, 25)),
      );
    });

    test('the breakdowns come back in the same order either way', () {
      expect(
        utc.accuracyByTopic(chronological.reversed.toList()),
        utc.accuracyByTopic(chronological),
      );
      expect(
        utc.accuracyBySubject(chronological.reversed.toList()),
        utc.accuracyBySubject(chronological),
      );
    });

    test('a renamed subject takes the name from its most recent attempt', () {
      // StudyGo can rename a subject or a topic between syncs, and the two
      // attempts then disagree about what to call the same id. The newest
      // name wins because it is the one the child sees in the app now; an
      // arbitrary choice would make the label depend on stream order.
      final renamed = <StudyGoEvent>[
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 20),
          exerciseId: 2,
          subjectName: 'Wiskunde B',
          topicTitle: 'Afstand punt-lijn',
        ),
        attempt(
          finishedAt: DateTime.utc(2026, 8, 25, 9),
          exerciseId: 1,
          subjectName: capturedSubjectName,
          topicTitle: capturedTopicTitle,
        ),
      ];
      expect(utc.accuracyBySubject(renamed).single.subjectName, 'Wiskunde B');
      expect(utc.accuracyByTopic(renamed).single.topicTitle, 'Afstand punt-lijn');
    });
  });

  group('the breakdowns are ordered so a report can be read top-down', () {
    final events = <StudyGoEvent>[
      attempt(
        finishedAt: DateTime.utc(2026, 8, 25, 9),
        exerciseId: 1,
        subjectId: capturedSubjectId,
        subjectName: capturedSubjectName,
        topicId: capturedTopicId,
        questionsTotal: 3,
        correctCount: 2,
      ),
      attempt(
        finishedAt: DateTime.utc(2026, 8, 25, 10),
        exerciseId: 2,
        subjectId: 7,
        subjectName: 'Engels',
        topicId: 900,
        topicTitle: 'Irregular verbs',
        questionsTotal: 10,
        correctCount: 9,
      ),
      attempt(
        finishedAt: DateTime.utc(2026, 8, 25, 11),
        exerciseId: 3,
        subjectId: 12,
        subjectName: 'Frans',
        topicId: 500,
        topicTitle: 'Les couleurs',
        questionsTotal: 3,
        correctCount: 0,
      ),
    ];

    test('busiest subject first, then by id so the order is total', () {
      final rows = utc.accuracyBySubject(events);
      expect(rows.map((r) => r.subjectName), ['Engels', 'Frans', 'Wiskunde']);
      expect(rows.map((r) => r.questionsAttempted), [10, 3, 3]);
      expect(rows.map((r) => r.accuracy), [0.9, 0.0, 2 / 3]);
    });

    test('a topic row carries its subject, because a title alone is not enough', () {
      final rows = utc.accuracyByTopic(events);
      expect(rows.map((r) => r.topicId), [900, 500, 1620]);
      expect(rows.first.subjectId, 7);
      expect(rows.first.subjectName, 'Engels');
    });

    test('an accuracy of zero is a number, and is not confused with absence', () {
      final frans = utc.accuracyBySubject(events)
          .singleWhere((r) => r.subjectId == 12);
      expect(frans.accuracy, 0.0);
      expect(frans.accuracy, isNotNull);
    });
  });

  group('week and month buckets', () {
    // Monday 24 August through Sunday 30 August 2026, then one attempt in
    // September so the month boundary has something to separate.
    final events = <StudyGoEvent>[
      attempt(
        finishedAt: DateTime.utc(2026, 8, 24, 12),
        exerciseId: 1,
        elapsedSeconds: 300,
        questionsTotal: 5,
        correctCount: 3,
      ),
      attempt(
        finishedAt: DateTime.utc(2026, 8, 27, 12),
        exerciseId: 2,
        topicId: 1621,
        elapsedSeconds: 600,
        questionsTotal: 10,
        correctCount: 8,
      ),
      attempt(
        finishedAt: DateTime.utc(2026, 8, 30, 12),
        exerciseId: 3,
        topicId: capturedTopicId,
        elapsedSeconds: 120,
        questionsTotal: 5,
        correctCount: 5,
      ),
      attempt(
        finishedAt: DateTime.utc(2026, 9, 2, 12),
        exerciseId: 4,
        topicId: 1622,
        elapsedSeconds: 60,
        questionsTotal: 2,
        correctCount: 0,
      ),
    ];

    test('a week total is exactly the sum of its days', () {
      final week = utc.buckets.weekOf(DateTime.utc(2026, 8, 26, 12));
      final weekly = utc.summariseWeek(events, week);
      expect(weekly.timeSpent, const Duration(seconds: 1020));
      expect(weekly.questionsAttempted, 20);
      expect(weekly.questionsCorrect, 16);
      expect(weekly.accuracy, 0.8);
      // Distinct across the whole week, not the sum of the daily distincts:
      // topic 1620 was practised on the Monday and again on the Sunday.
      expect(weekly.attemptCount, 3);
      expect(weekly.topicsPractised, 2);

      final daily = utc.dailySummaries(events);
      final inWeek = daily.values.where(
        (d) =>
            week.start.compareTo(d.bucket) <= 0 &&
            d.bucket.compareTo(week.end) <= 0,
      );
      expect(
        inWeek.fold(Duration.zero, (sum, d) => sum + d.timeSpent),
        weekly.timeSpent,
      );
      expect(
        inWeek.fold(0, (sum, d) => sum + d.questionsAttempted),
        weekly.questionsAttempted,
      );
    });

    test('a month bucket stops at the month boundary', () {
      final august = utc.summariseMonth(events, const CalendarMonth(2026, 8));
      final september = utc.summariseMonth(events, const CalendarMonth(2026, 9));
      expect(august.attemptCount, 3);
      expect(september.attemptCount, 1);
      expect(september.accuracy, 0.0);
      expect(august.timeSpent + september.timeSpent,
          const Duration(seconds: 1080));
    });

    test('the grouped summaries hold one entry per bucket that has practice', () {
      // Sparse on purpose: a day with no attempts is not in the map, because
      // this layer does not know what range the caller means. Asking for a
      // specific empty day still answers zero.
      final daily = utc.dailySummaries(events);
      expect(daily.keys, hasLength(4));
      expect(daily.containsKey(CalendarDay(2026, 8, 25)), isFalse);
      expect(utc.summariseDay(events, CalendarDay(2026, 8, 25)).attemptCount, 0);

      expect(utc.weeklySummaries(events).keys, hasLength(2));
      expect(utc.monthlySummaries(events).keys, hasLength(2));
    });

    test('a late Sunday evening lands in the coming week, locally', () {
      // 22:30Z on Sunday 30 August is Monday 00:30 in Amsterdam.
      final sundayNight = [attempt(finishedAt: DateTime.utc(2026, 8, 30, 22, 30))];
      expect(
        amsterdam.weeklySummaries(sundayNight).keys.single.start,
        CalendarDay(2026, 8, 31),
      );
      expect(
        utc.weeklySummaries(sundayNight).keys.single.start,
        CalendarDay(2026, 8, 24),
      );
    });
  });

  group('the streak counts consecutive local days', () {
    test('one day of practice is a streak of one', () {
      final events = [attempt(finishedAt: DateTime.utc(2026, 8, 25, 12))];
      final status = utc.streakAt(events, DateTime.utc(2026, 8, 25, 20));
      expect(status.computed.days, 1);
      expect(status.computed.lastPractisedDay, CalendarDay(2026, 8, 25));
      expect(status.computed.extendedOnReferenceDay, isTrue);
      expect(status.computed.isAtRisk, isFalse);
    });

    test('several attempts in one day are still one day', () {
      final events = [
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 9), exerciseId: 1),
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 12), exerciseId: 2),
        attempt(finishedAt: DateTime.utc(2026, 8, 25, 20), exerciseId: 3),
      ];
      expect(utc.streakAt(events, DateTime.utc(2026, 8, 25, 21)).computed.days, 1);
    });

    test('a run of four days counts four', () {
      final events = [
        for (var day = 22; day <= 25; day++)
          attempt(
            finishedAt: DateTime.utc(2026, 8, day, 12),
            exerciseId: day,
          ),
      ];
      expect(utc.streakAt(events, DateTime.utc(2026, 8, 25, 20)).computed.days, 4);
    });

    test('a broken run counts only back to the gap', () {
      // Practice on 20, 21, then nothing on 22, then 23, 24, 25.
      final events = [
        for (final day in [20, 21, 23, 24, 25])
          attempt(
            finishedAt: DateTime.utc(2026, 8, day, 12),
            exerciseId: day,
          ),
      ];
      final status = utc.streakAt(events, DateTime.utc(2026, 8, 25, 20));
      expect(status.computed.days, 3);
      expect(status.computed.lastPractisedDay, CalendarDay(2026, 8, 25));
    });

    test('today missing but yesterday present is alive and not yet extended', () {
      // The distinction a parent looking at the app over breakfast needs:
      // the streak still stands, and it will not survive the day unless he
      // practises. Reporting 0 here would be wrong, and reporting it the same
      // way as a streak already extended would be useless.
      final events = [
        for (final day in [23, 24])
          attempt(
            finishedAt: DateTime.utc(2026, 8, day, 12),
            exerciseId: day,
          ),
      ];
      final status = utc.streakAt(events, DateTime.utc(2026, 8, 25, 8));
      expect(status.computed.days, 2);
      expect(status.computed.lastPractisedDay, CalendarDay(2026, 8, 24));
      expect(status.computed.extendedOnReferenceDay, isFalse);
      expect(status.computed.isAtRisk, isTrue);
    });

    test('two days missing breaks the streak but keeps the last day', () {
      final events = [
        for (final day in [22, 23])
          attempt(
            finishedAt: DateTime.utc(2026, 8, day, 12),
            exerciseId: day,
          ),
      ];
      final status = utc.streakAt(events, DateTime.utc(2026, 8, 25, 8));
      expect(status.computed.days, 0);
      expect(status.computed.lastPractisedDay, CalendarDay(2026, 8, 23));
      expect(status.computed.isAtRisk, isFalse);
    });

    test('attempts after the reference day are not counted', () {
      // The caller asked about a past day. Letting a later attempt extend the
      // answer would silently answer a different question, and would make a
      // historical report change every time it was regenerated.
      final events = [
        for (final day in [24, 25, 26, 27])
          attempt(
            finishedAt: DateTime.utc(2026, 8, day, 12),
            exerciseId: day,
          ),
      ];
      final status = utc.streakAt(events, DateTime.utc(2026, 8, 25, 20));
      expect(status.computed.days, 2);
      expect(status.computed.lastPractisedDay, CalendarDay(2026, 8, 25));
    });

    test('the stream order does not matter', () {
      final events = [
        for (final day in [24, 22, 25, 23])
          attempt(
            finishedAt: DateTime.utc(2026, 8, day, 12),
            exerciseId: day,
          ),
      ];
      expect(utc.streakAt(events, DateTime.utc(2026, 8, 25, 20)).computed.days, 4);
    });

    test('a late-evening attempt counts for the local day, not the UTC one', () {
      // 22:30Z on the 24th is 00:30 on the 25th in Amsterdam. In UTC the same
      // events are a two-day run ending yesterday; in Amsterdam they are a
      // two-day run ending today.
      final events = [
        attempt(finishedAt: DateTime.utc(2026, 8, 23, 22, 30), exerciseId: 1),
        attempt(finishedAt: DateTime.utc(2026, 8, 24, 22, 30), exerciseId: 2),
      ];
      final reference = DateTime.utc(2026, 8, 25, 10);
      final dutch = amsterdam.streakAt(events, reference).computed;
      expect(dutch.days, 2);
      expect(dutch.lastPractisedDay, CalendarDay(2026, 8, 25));
      expect(dutch.extendedOnReferenceDay, isTrue);

      final naive = utc.streakAt(events, reference).computed;
      expect(naive.lastPractisedDay, CalendarDay(2026, 8, 24));
      expect(naive.isAtRisk, isTrue);
    });
  });

  group('the streak survives the days that are not 24 hours long', () {
    test('a run over the spring transition counts every day', () {
      // Friday 27 March to Wednesday 1 April 2026, at local noon each day.
      // Saturday noon to Sunday noon is only 23 real hours because the clocks
      // go forward; counting elapsed time rather than calendar days would
      // drop that day and halve the streak.
      final localNoons = <DateTime>[
        DateTime.utc(2026, 3, 27, 11),
        DateTime.utc(2026, 3, 28, 11),
        DateTime.utc(2026, 3, 29, 10),
        DateTime.utc(2026, 3, 30, 10),
        DateTime.utc(2026, 3, 31, 10),
        DateTime.utc(2026, 4, 1, 10),
      ];
      final events = [
        for (var i = 0; i < localNoons.length; i++)
          attempt(finishedAt: localNoons[i], exerciseId: i),
      ];
      final status = amsterdam.streakAt(events, DateTime.utc(2026, 4, 1, 18));
      expect(status.computed.days, 6);
      expect(status.computed.lastPractisedDay, CalendarDay(2026, 4, 1));
    });

    test('a gap on the spring transition day really is a gap', () {
      // Practice on the 28th and the 30th, nothing on the 29th. The 28th and
      // the 30th are 47 real hours apart rather than 48, and a duration-based
      // streak would count them as consecutive and report a run the child did
      // not earn.
      final events = [
        attempt(finishedAt: DateTime.utc(2026, 3, 28, 11), exerciseId: 1),
        attempt(finishedAt: DateTime.utc(2026, 3, 30, 10), exerciseId: 2),
      ];
      expect(
        DateTime.utc(2026, 3, 30, 10).difference(DateTime.utc(2026, 3, 28, 11)),
        const Duration(hours: 47),
      );
      final status = amsterdam.streakAt(events, DateTime.utc(2026, 3, 30, 18));
      expect(status.computed.days, 1);
      expect(status.computed.lastPractisedDay, CalendarDay(2026, 3, 30));
    });

    test('two attempts 24 hours apart over the autumn transition are one day', () {
      // 25 October 2026 is 25 hours long in Amsterdam, so 00:30 and 23:30 on
      // that local date are a full 24 hours apart and still the same day. A
      // duration-based streak would call this a two-day run.
      final events = [
        attempt(finishedAt: DateTime.utc(2026, 10, 24, 22, 30), exerciseId: 1),
        attempt(finishedAt: DateTime.utc(2026, 10, 25, 22, 30), exerciseId: 2),
      ];
      final status = amsterdam.streakAt(events, DateTime.utc(2026, 10, 25, 22, 45));
      expect(status.computed.days, 1);
      expect(status.computed.extendedOnReferenceDay, isTrue);
      expect(status.computed.lastPractisedDay, CalendarDay(2026, 10, 25));
    });
  });

  group('our streak and StudyGo their streak are reported side by side', () {
    final week = [
      for (final day in [23, 24, 25])
        attempt(finishedAt: DateTime.utc(2026, 8, day, 12), exerciseId: day),
    ];

    test('both numbers survive, and neither is folded into the other', () {
      // The fixture's own value: StudyGo said 13 weeks while the events we
      // can see support 3 days. Both are true, in different units and about
      // different evidence, and the whole point of this type is that there
      // is no single field to read that would let a caller lose that.
      final events = <StudyGoEvent>[
        ...week,
        profile(streakCount: 13, observedAt: DateTime.utc(2026, 8, 25, 19)),
      ];
      final status = utc.streakAt(events, DateTime.utc(2026, 8, 25, 20));
      expect(status.computed.days, 3);
      expect(status.reported!.weeks, 13);
      expect(status.reported!.isActive, isTrue);
      expect(status.reported!.observedAt, DateTime.utc(2026, 8, 25, 19));
    });

    test('a week StudyGo has counted nothing in yet keeps the count', () {
      // `is_active` false with a non-zero count is how every week starts:
      // the weeks before it stand and this one has no practice yet.
      final events = <StudyGoEvent>[
        profile(
          streakCount: 13,
          streakActive: false,
          observedAt: DateTime.utc(2026, 8, 25, 19),
        ),
      ];
      final status = utc.streakAt(events, DateTime.utc(2026, 8, 25, 20));
      expect(status.reported!.weeks, 13);
      expect(status.reported!.isActive, isFalse);
      expect(status.computed.days, 0);
    });

    test('the newest profile snapshot wins and its age is carried', () {
      // A report generated today from a profile fetched last week must be
      // able to say so; a headline of "13" with no date is a stale number
      // presented as a current one.
      final events = <StudyGoEvent>[
        profile(streakCount: 9, observedAt: DateTime.utc(2026, 8, 20, 19)),
        profile(streakCount: 13, observedAt: DateTime.utc(2026, 8, 25, 19)),
        profile(streakCount: 11, observedAt: DateTime.utc(2026, 8, 22, 19)),
      ];
      final status = utc.streakAt(events, DateTime.utc(2026, 8, 25, 20));
      expect(status.reported!.weeks, 13);
      expect(status.reported!.observedAt, DateTime.utc(2026, 8, 25, 19));
    });

    test('a local-flagged observedAt is compared as an instant, not a flag', () {
      // Drift hands `observedAt` back in local time while the parser produces
      // UTC, and `DateTime.==` compares the flag as well as the moment. A
      // newest-wins rule built on `==` or on field order would pick the wrong
      // snapshot as soon as the two kinds were mixed.
      final localLater = DateTime.fromMillisecondsSinceEpoch(
        DateTime.utc(2026, 8, 25, 19).millisecondsSinceEpoch,
      );
      expect(localLater.isUtc, isFalse);
      final events = <StudyGoEvent>[
        profile(streakCount: 13, observedAt: localLater),
        profile(streakCount: 9, observedAt: DateTime.utc(2026, 8, 20, 19)),
      ];
      final status = utc.streakAt(events, DateTime.utc(2026, 8, 25, 20));
      expect(status.reported!.weeks, 13);
    });

    test("no profile snapshot leaves StudyGo's count unknown, not zero", () {
      final status = utc.streakAt(week, DateTime.utc(2026, 8, 25, 20));
      expect(status.computed.days, 3);
      expect(status.reported, isNull);
    });
  });

  group('practice StudyGo counted and this app cannot see', () {
    // Monday 30 November 2026, the evening this rule is for: a chapter test
    // done, StudyGo's streak active, and no exercise anywhere on record.
    final monday = DateTime.utc(2026, 11, 30, 18, 25);

    bool unseen(List<StudyGoEvent> events, {DateTime? at}) =>
        utc.practiceUnseenThisWeek(events, at ?? monday);

    test('an active week with no exercise in it is unseen practice', () {
      expect(unseen([profile(streakCount: 27, observedAt: monday)]), isTrue);
    });

    test('an exercise finished before StudyGo was asked explains the count',
        () {
      final events = <StudyGoEvent>[
        attempt(finishedAt: DateTime.utc(2026, 11, 30, 15)),
        profile(streakCount: 27, observedAt: monday),
      ];
      expect(unseen(events), isFalse);
    });

    test('an exercise finished after StudyGo was asked does not', () {
      final events = <StudyGoEvent>[
        profile(streakCount: 27, observedAt: monday),
        attempt(finishedAt: DateTime.utc(2026, 12, 3, 15)),
      ];
      expect(unseen(events, at: DateTime.utc(2026, 12, 4, 18)), isTrue);
    });

    test('nor does one from the week before', () {
      final events = <StudyGoEvent>[
        attempt(finishedAt: DateTime.utc(2026, 11, 29, 15)),
        profile(streakCount: 27, observedAt: monday),
      ];
      expect(unseen(events), isTrue);
    });

    test('a week StudyGo has counted nothing in yet says nothing', () {
      final events = <StudyGoEvent>[
        profile(streakCount: 26, streakActive: false, observedAt: monday),
      ];
      expect(unseen(events), isFalse);
      expect(unseen(const []), isFalse);
    });

    test('an answer from an earlier week says nothing about this one', () {
      final events = <StudyGoEvent>[
        profile(streakCount: 26, observedAt: DateTime.utc(2026, 11, 29, 18)),
      ];
      expect(unseen(events), isFalse);
    });

    test("the week turns at midnight UTC, not at the household's midnight", () {
      // 23:51 UTC on Sunday is 00:51 on Monday in Amsterdam. StudyGo answered
      // an active streak at such a moment on 14 September, with the count of
      // the week that was ending.
      final events = <StudyGoEvent>[
        profile(
            streakCount: 26, observedAt: DateTime.utc(2026, 11, 29, 23, 51)),
      ];
      expect(amsterdam.practiceUnseenThisWeek(events, monday), isFalse);
    });

    test("last week's practice is not called this week's after midnight", () {
      // 23:30 UTC on Sunday is 00:30 on Monday in Amsterdam: StudyGo's week is
      // still the old one, and the week on the screen has just begun.
      final events = <StudyGoEvent>[
        profile(streakCount: 26, observedAt: DateTime.utc(2026, 11, 28, 18)),
      ];
      final night = DateTime.utc(2026, 11, 29, 23, 30);
      expect(utc.practiceUnseenThisWeek(events, night), isTrue);
      expect(amsterdam.practiceUnseenThisWeek(events, night), isFalse);
    });

    test('a device clock that runs slow does not hide the exercise', () {
      // `finishedAt` is StudyGo's clock and `observedAt` is this device's.
      final events = <StudyGoEvent>[
        attempt(finishedAt: monday.add(const Duration(minutes: 3))),
        profile(streakCount: 27, observedAt: monday),
      ];
      expect(unseen(events, at: DateTime.utc(2026, 12, 1, 18)), isFalse);
    });
  });

  group('the result types are values', () {
    test('two summaries over the same events are equal', () {
      final events = [attempt(finishedAt: DateTime.utc(2026, 8, 25, 12))];
      final a = utc.summariseDay(events, CalendarDay(2026, 8, 25));
      final b = utc.summariseDay(events, CalendarDay(2026, 8, 25));
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(utc.summariseDay(events, CalendarDay(2026, 8, 26))));
    });

    test('accuracy rows and streaks compare by value', () {
      final events = [attempt(finishedAt: DateTime.utc(2026, 8, 25, 12))];
      expect(utc.accuracyBySubject(events), utc.accuracyBySubject(events));
      expect(utc.accuracyByTopic(events), utc.accuracyByTopic(events));
      final reference = DateTime.utc(2026, 8, 25, 20);
      expect(utc.streakAt(events, reference), utc.streakAt(events, reference));
      expect(
        utc.streakAt(events, reference).hashCode,
        utc.streakAt(events, reference).hashCode,
      );
    });

    test('toString is readable and carries no answer text', () {
      // The whole layer is one step from a chart and two from an export, and
      // the constraint that no child's answer leaves the parser holds here
      // too: nothing in this file has ever seen a QuestionOutcome.
      final events = [attempt(finishedAt: DateTime.utc(2026, 8, 25, 12))];
      final summary = utc.summariseDay(events, CalendarDay(2026, 8, 25));
      expect(summary.toString(), contains('2026-08-25'));
      expect(summary.toString(), contains('5/10'));
    });
  });

  group('implausible elapsed times', () {
    // `elapsed_time_in_seconds` is wall-clock with the exercise open, not
    // time on task. The live store made that concrete: across 101 attempts
    // the median is 24 seconds a question, and the worst is 23.2 hours over
    // 13 questions — an exercise left open overnight. Summed raw, those
    // outliers were 80% of the reported total.

    test('the real outlier is capped instead of counting as a day', () {
      final events = [
        attempt(
          finishedAt: DateTime.utc(2026, 7, 1, 18),
          elapsedSeconds: 83370, // 23.2 hours, from the live store
          questionsTotal: 13,
        ),
      ];

      final summary =
          amsterdam.summariseDay(events, CalendarDay(2026, 7, 1));

      expect(summary.timeSpent.inHours, lessThan(2));
      expect(summary.timeSpent,
          Duration(seconds: MetricsEngine.plausibleSecondsFor(13)));
      expect(summary.attemptsWithCappedTime, 1);
    });

    test('an ordinary attempt is untouched', () {
      // The captured 248s over 3 questions — 83 seconds a question, well
      // inside the 95th percentile. A cap that moved this would be cutting
      // real practice.
      final events = [
        attempt(
          finishedAt: DateTime.utc(2026, 8, 23, 17),
          elapsedSeconds: 248,
          questionsTotal: 3,
        ),
      ];

      final summary =
          amsterdam.summariseDay(events, CalendarDay(2026, 8, 23));

      expect(summary.timeSpent, const Duration(seconds: 248));
      expect(summary.attemptsWithCappedTime, 0);
    });

    test('the ceiling scales with the questions, not a flat number', () {
      // A sixteen-question exercise may honestly run longer than a
      // two-question one; a flat cap would either cut the first or let the
      // second through.
      expect(MetricsEngine.plausibleSecondsFor(2),
          lessThan(MetricsEngine.plausibleSecondsFor(16)));
    });

    test('an attempt reporting no questions still gets a ceiling', () {
      // It took some time. Zero would be as wrong as a day.
      expect(MetricsEngine.plausibleSecondsFor(0), greaterThan(0));
    });

    test('exactly on the ceiling is not capped', () {
      final ceiling = MetricsEngine.plausibleSecondsFor(4);
      final events = [
        attempt(
          finishedAt: DateTime.utc(2026, 8, 23, 17),
          elapsedSeconds: ceiling,
          questionsTotal: 4,
        ),
      ];

      final summary =
          amsterdam.summariseDay(events, CalendarDay(2026, 8, 23));

      expect(summary.attemptsWithCappedTime, 0);
      expect(summary.timeSpent, Duration(seconds: ceiling));
    });

    test('a week counts each capped attempt once', () {
      final events = [
        attempt(
          finishedAt: DateTime.utc(2026, 8, 18, 17),
          elapsedSeconds: 83370,
          questionsTotal: 13,
        ),
        attempt(
          exerciseId: 2,
          finishedAt: DateTime.utc(2026, 8, 20, 17),
          elapsedSeconds: 5722,
          questionsTotal: 5,
        ),
        attempt(
          exerciseId: 3,
          finishedAt: DateTime.utc(2026, 8, 21, 17),
          elapsedSeconds: 248,
          questionsTotal: 3,
        ),
      ];

      final summary = amsterdam.summariseWeek(
          events, IsoWeek.containing(CalendarDay(2026, 8, 18)));

      expect(summary.attemptsWithCappedTime, 2);
      expect(summary.attemptCount, 3);
    });
  });

}
