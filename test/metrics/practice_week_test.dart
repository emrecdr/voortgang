import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/metrics/goal.dart';
import 'package:voortgang/metrics/metric_types.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/parser/events.dart';

import 'time_buckets_test.dart' show EuropeAmsterdam;
import '../support/captured.dart';

/// The shape behind the count.
///
/// 25 August 2026 is a Tuesday, so the ISO week under test runs Monday 24th
/// to Sunday 30th — the same week `goal_test.dart` uses, deliberately, so the
/// two files can be read against each other.
void main() {
  const engine = MetricsEngine(TimeBuckets(EuropeAmsterdam()));
  final tuesday = DateTime.utc(2026, 8, 25, 12);

  ExerciseAttempt on(DateTime finishedAt, {int exerciseId = 1}) =>
      ExerciseAttempt(
        exerciseId: exerciseId,
        topicId: capturedTopicId,
        topicTitle: capturedTopicTitle,
        chapterId: capturedChapterId,
        chapterTitle: capturedChapterTitle,
        subjectId: capturedSubjectId,
        subjectName: capturedSubjectName,
        finishedAt: finishedAt,
        elapsedSeconds: 120,
        questionsTotal: 4,
        correctCount: 3,
        incorrectCount: 1,
        percentage: 75,
        localizedGrade: null,
        targetGrade: null,
        observedAt: DateTime.utc(2026, 8, 25, 18),
      );

  PracticeWeek week(List<StudyGoEvent> events, {DateTime? reference}) =>
      engine.practiceWeek(events, reference ?? tuesday);

  group('the week itself', () {
    test('is the ISO week, Monday to Sunday', () {
      expect(week([]).week.start, CalendarDay(2026, 8, 24));
      expect(week([]).week.end, CalendarDay(2026, 8, 30));
    });

    test('always offers seven days, however early in the week it is', () {
      // The strip must not grow from one column on Monday to seven on Sunday:
      // it would move everything below it every day of the week.
      final monday = week([], reference: DateTime.utc(2026, 8, 24, 9));
      expect(monday.days, hasLength(7));
      expect(monday.days.first, CalendarDay(2026, 8, 24));
      expect(monday.days.last, CalendarDay(2026, 8, 30));
    });

    test('the days run Monday first and are consecutive', () {
      final days = week([]).days;
      for (var i = 0; i < 7; i++) {
        expect(days[i], CalendarDay(2026, 8, 24 + i));
        expect(days[i].weekday, i + 1);
      }
    });
  });

  group('which days have happened', () {
    test('midweek, the days after today have not', () {
      final observed = week([]);
      expect(observed.hasHappened(CalendarDay(2026, 8, 24)), isTrue);
      expect(observed.hasHappened(CalendarDay(2026, 8, 25)), isTrue,
          reason: 'today has happened; it is not the future');
      expect(observed.hasHappened(CalendarDay(2026, 8, 26)), isFalse);
      expect(observed.daysElapsed, 2);
    });

    test('in a week that is over, all seven have', () {
      // Reference a fortnight later, so the week under test is finished.
      final observed = week([], reference: DateTime.utc(2026, 9, 8, 12));
      expect(observed.week.start, CalendarDay(2026, 9, 7),
          reason: 'the reference moved to its own week');

      // Midday UTC, not 23:00. In Amsterdam (CEST, UTC+2) 23:00 UTC on
      // Sunday the 30th is 01:00 on Monday the 31st — the following ISO week
      // — and this project has already lost an afternoon to that once.
      final past = engine.practiceWeek(
        [on(DateTime.utc(2026, 8, 26, 10))],
        DateTime.utc(2026, 8, 30, 12),
      );
      expect(past.through, CalendarDay(2026, 8, 30));
      expect(past.daysElapsed, 7);
      expect(past.days.every(past.hasHappened), isTrue);
    });

    test('a day with no practice is told apart from a day not yet reached',
        () {
      // The distinction the whole type exists for. Both render as an empty
      // mark otherwise, and they mean opposite things.
      final observed = week([on(DateTime.utc(2026, 8, 24, 10))]);
      final wednesday = CalendarDay(2026, 8, 26);

      expect(observed.practisedOn(wednesday), isFalse);
      expect(observed.hasHappened(wednesday), isFalse,
          reason: 'Wednesday has not happened on a Tuesday');
    });
  });

  group('which days were practised', () {
    test('an empty stream practised on no days', () {
      expect(week([]).practised, isEmpty);
      expect(week([]).daysPractised, 0);
    });

    test('names the day, not just the count', () {
      final observed = week([
        on(DateTime.utc(2026, 8, 24, 10)),
        on(DateTime.utc(2026, 8, 25, 8), exerciseId: 2),
      ]);
      expect(observed.practised, {
        CalendarDay(2026, 8, 24),
        CalendarDay(2026, 8, 25),
      });
      expect(observed.practisedOn(CalendarDay(2026, 8, 24)), isTrue);
    });

    test('two attempts on one day are one day', () {
      final observed = week([
        on(DateTime.utc(2026, 8, 24, 9)),
        on(DateTime.utc(2026, 8, 24, 19), exerciseId: 2),
      ]);
      expect(observed.daysPractised, 1);
    });

    test('attempts outside the week are not counted', () {
      final observed = week([
        on(DateTime.utc(2026, 8, 23, 12)), // the Sunday before
        on(DateTime.utc(2026, 8, 31, 12), exerciseId: 2), // the Monday after
      ]);
      expect(observed.practised, isEmpty);
    });

    test('an attempt later this week than today is not counted', () {
      // Cannot arise from a clock that agrees with StudyGo's, and one that
      // does not is exactly when a silently-counted future day would be
      // wrong. Bounded at `through` for the same reason `GoalProgress` is.
      final observed = week([on(DateTime.utc(2026, 8, 28, 12))]);
      expect(observed.practised, isEmpty);
      expect(observed.daysPractised, 0);
    });

    test('only exercise attempts count, not every event', () {
      // The same floor `GoalProgress` documents: a question outcome on its
      // own is not a finished exercise.
      final observed = week([
        QuestionOutcome(
          exerciseId: 1,
          questionId: 2,
          questionType: 'Question::Open',
          title: 'x',
          wasCorrect: true,
          wasSkipped: false,
          givenAnswers: const [],
          expectedAnswer: null,
          observedAt: DateTime.utc(2026, 8, 24, 10),
        ),
      ]);
      expect(observed.practised, isEmpty);
    });
  });

  group('local time, not UTC', () {
    test('an attempt at 23:30 UTC on Sunday is Monday in Amsterdam', () {
      // 23:30 UTC on Sunday 23 August is 01:30 on Monday 24 August in
      // Amsterdam (CEST, UTC+2). Bucketing in UTC would put this in the
      // previous week and the strip would show an empty Monday.
      final observed = week([on(DateTime.utc(2026, 8, 23, 23, 30))]);
      expect(observed.practised, {CalendarDay(2026, 8, 24)});
    });

    test('the DST changeover does not shift a day', () {
      // 25 October 2026 is the Sunday the clocks go back in Amsterdam. The
      // week is Monday 19th to Sunday 25th, and that Sunday is 25 hours long.
      // Both instants are late on Sunday the 25th *in Amsterdam*: after the
      // change the offset is UTC+1, so 22:30 UTC is 23:30 local and 22:45 UTC
      // is 23:45 local. Fifteen minutes later in UTC would be Monday local.
      final observed = engine.practiceWeek(
        [on(DateTime.utc(2026, 10, 25, 22, 30))],
        DateTime.utc(2026, 10, 25, 22, 45),
      );
      expect(observed.week.start, CalendarDay(2026, 10, 19));
      // 22:30 UTC on the 25th is 23:30 local (CET, UTC+1 after the change).
      expect(observed.practised, {CalendarDay(2026, 10, 25)});
    });
  });

  group('the aim reads from the week rather than recounting it', () {
    test('a supplied week gives the same answer as deriving one', () {
      final events = [
        on(DateTime.utc(2026, 8, 24, 10)),
        on(DateTime.utc(2026, 8, 25, 10), exerciseId: 2),
      ];
      final derived =
          engine.goalProgress(events, tuesday, goal: const PracticeGoal(4));
      final supplied = engine.goalProgress(events, tuesday,
          goal: const PracticeGoal(4), week: week(events));

      expect(supplied, derived,
          reason: 'passing the week must be an optimisation, not a behaviour '
              'change');
    });

    test('the count under the strip is the number of marks in it', () {
      // The correctness property the shared derivation buys. If these could
      // disagree a parent would see three filled marks over the words "2 of
      // 4 days" and have no way to tell which was wrong.
      final events = [
        on(DateTime.utc(2026, 8, 24, 10)),
        on(DateTime.utc(2026, 8, 25, 10), exerciseId: 2),
      ];
      final observed = week(events);
      final aim = engine.goalProgress(events, tuesday,
          goal: const PracticeGoal(4), week: observed);

      expect(aim.daysPractised,
          observed.days.where(observed.practisedOn).length);
    });
  });

  group('value semantics', () {
    test('two weeks built from the same events are equal', () {
      final events = [on(DateTime.utc(2026, 8, 24, 10))];
      expect(week(events), week(events));
      expect(week(events).hashCode, week(events).hashCode);
    });

    test('a different set of days is a different week', () {
      expect(week([on(DateTime.utc(2026, 8, 24, 10))]),
          isNot(week([on(DateTime.utc(2026, 8, 25, 10))])));
    });

    test('the same days on a later reference is a different week', () {
      // The dashboard memoises on value equality, so a week that compared
      // equal across days would freeze the strip mid-week.
      final events = [on(DateTime.utc(2026, 8, 24, 10))];
      expect(week(events),
          isNot(week(events, reference: DateTime.utc(2026, 8, 26, 12))));
    });
  });
}
