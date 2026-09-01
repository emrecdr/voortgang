import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/format/copy.dart';
import 'package:voortgang/metrics/goal.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/parser/events.dart';

import 'time_buckets_test.dart' show EuropeAmsterdam;
import '../support/captured.dart';
import '../support/localised.dart';

/// The first number in this app that is not an observation.
///
/// 25 August 2026 is a Tuesday, so the ISO week under test runs Monday 24th
/// to Sunday 30th. Every reference below is inside it unless a test says
/// otherwise, and the two-days-elapsed arithmetic that follows is why: on
/// Tuesday, two of the week's seven days have happened.
void main() {
  final l = stringsFor();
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

  GoalProgress progress(List<StudyGoEvent> events,
          {int days = 4, DateTime? reference}) =>
      engine.goalProgress(events, reference ?? tuesday,
          goal: PracticeGoal(days));

  group('the week measured against the aim', () {
    test('the week is the ISO one, Monday to Sunday', () {
      final result = progress([]);
      expect(result.week.start, CalendarDay(2026, 8, 24));
      expect(result.week.end, CalendarDay(2026, 8, 30));
    });

    test('Tuesday means two days have happened, not one and not seven', () {
      // Inclusive of the reference day. The distinction is what lets a
      // shortfall on Tuesday read differently from the same one on Sunday.
      final result = progress([]);
      expect(result.daysElapsed, 2);
      expect(result.daysLeft, 5);
    });

    test('four exercises in one evening are one day', () {
      // The whole reason the target is in days: a target that counted
      // attempts would be met by cramming, which is the one thing the
      // spacing evidence says does not work.
      final result = progress([
        for (var i = 0; i < 4; i++)
          on(DateTime.utc(2026, 8, 25, 17 + i), exerciseId: i),
      ]);
      expect(result.daysPractised, 1);
    });

    test('practice in the previous week does not count', () {
      // 23 Aug is the Sunday before, and the captured history's busiest day.
      // Without the lower bound every week would inherit the one before it.
      final result = progress([on(DateTime.utc(2026, 8, 23, 15))]);
      expect(result.daysPractised, 0);
    });

    test('practice later in the same week does not count yet', () {
      // A report about Tuesday must not know about Thursday, the rule every
      // other metric in this engine follows.
      final result = progress([
        on(DateTime.utc(2026, 8, 24, 15), exerciseId: 1),
        on(DateTime.utc(2026, 8, 27, 15), exerciseId: 2),
      ]);
      expect(result.daysPractised, 1);
    });

    test('a week that is over counts all seven days', () {
      final result = progress(
        [
          on(DateTime.utc(2026, 8, 24, 15), exerciseId: 1),
          on(DateTime.utc(2026, 8, 30, 15), exerciseId: 2),
        ],
        // Midday UTC, not late evening: 30 Aug 23:00 UTC is 31 Aug 01:00 in
        // Amsterdam, which is the *following* Monday and a different week
        // entirely. The engine was right and the first version of this test
        // was not.
        reference: DateTime.utc(2026, 8, 30, 12),
      );
      expect(result.daysElapsed, 7);
      expect(result.daysLeft, 0);
      expect(result.daysPractised, 2);
    });
  });

  group('whether the aim is still reachable', () {
    test('met stays met however many days are left', () {
      final result = progress(
        [
          on(DateTime.utc(2026, 8, 24, 15), exerciseId: 1),
          on(DateTime.utc(2026, 8, 25, 15), exerciseId: 2),
        ],
        days: 2,
      );
      expect(result.met, isTrue);
      expect(result.shortfall, 0);
      expect(result.stillPossible, isTrue);
    });

    test('short but reachable is not the same as short', () {
      // Two more days needed, five left. The state a parent can act on.
      final result = progress([
        on(DateTime.utc(2026, 8, 24, 15), exerciseId: 1),
        on(DateTime.utc(2026, 8, 25, 15), exerciseId: 2),
      ]);
      expect(result.met, isFalse);
      expect(result.shortfall, 2);
      expect(result.stillPossible, isTrue);
    });

    test('an aim of seven is already out of reach by Tuesday with none done',
        () {
      // Seven needed, five days left. Arithmetic, not a judgement, and the
      // point of surfacing it on Tuesday rather than the following Monday.
      final result = progress([], days: 7);
      expect(result.shortfall, 7);
      expect(result.daysLeft, 5);
      expect(result.stillPossible, isFalse);
    });

    test('exactly enough days left still counts as reachable', () {
      // The boundary, and the direction it must fall: five needed with five
      // left is possible, and an off-by-one here would tell a parent on
      // Tuesday that a perfectly ordinary week was already lost.
      final result = progress([
        on(DateTime.utc(2026, 8, 24, 15), exerciseId: 1),
        on(DateTime.utc(2026, 8, 25, 15), exerciseId: 2),
      ], days: 7);
      expect(result.shortfall, 5);
      expect(result.daysLeft, 5);
      expect(result.stillPossible, isTrue);
    });
  });

  group('a goal read back from storage', () {
    test('a value outside one to seven is no goal rather than a crash', () {
      // Validated rather than asserted, because asserts do not run in release
      // and a hand-edited database should degrade to "no aim" on launch.
      expect(PracticeGoal.fromStored(0), isNull);
      expect(PracticeGoal.fromStored(8), isNull);
      expect(PracticeGoal.fromStored(-1), isNull);
      expect(PracticeGoal.fromStored(null), isNull);
      expect(PracticeGoal.fromStored(4), const PracticeGoal(4));
    });
  });

  group('what the line says', () {
    test('the headline names both numbers', () {
      expect(goalHeadline(l, progress([on(DateTime.utc(2026, 8, 25, 15))])),
          '1 of 4 days');
    });

    test('the detail names the unit, because the headline cannot', () {
      // "3 of 4 days" is ambiguous alone -- practised, remaining, in the week
      // -- and the count is a floor rather than a measurement, since StudyGo
      // counts word lists this app never sees. One phrase does both jobs.
      expect(goalDetail(l, progress([])),
          startsWith('Days this week with a finished exercise'));
    });

    test('it says how long is left while there is time', () {
      expect(goalDetail(l, progress([])), contains('5 days left'));
    });

    test('it says so plainly when the days left cannot reach the aim', () {
      expect(goalDetail(l, progress([], days: 7)),
          contains('5 days left, which cannot reach 7'));
    });

    test('a met aim gets no praise and no extra clause', () {
      final met = progress([
        on(DateTime.utc(2026, 8, 24, 15), exerciseId: 1),
        on(DateTime.utc(2026, 8, 25, 15), exerciseId: 2),
      ], days: 2);
      expect(goalDetail(l, met), 'Days this week with a finished exercise.');
    });

    test('a finished week says so rather than counting down to nothing', () {
      final over = progress(
        [on(DateTime.utc(2026, 8, 24, 15))],
        reference: DateTime.utc(2026, 8, 30, 12),
      );
      expect(goalDetail(l, over), contains('The week is over.'));
    });
  });

  group('value equality, which the dashboard memo depends on', () {
    // `DashboardScreen._buildView` caches on `_goal == _cachedGoal`. A
    // `PracticeGoal` whose `==` ignored `daysPerWeek` would leave the aim
    // frozen on screen after somebody changed it — the memo would report a
    // hit and hand back the previous week's fraction. Coverage found this
    // pair untested; nothing else in the suite constructs two goals and
    // compares them.
    test('two goals of the same size are equal and hash alike', () {
      expect(const PracticeGoal(4), const PracticeGoal(4));
      expect(const PracticeGoal(4).hashCode, const PracticeGoal(4).hashCode);
    });

    test('a different size is a different goal', () {
      expect(const PracticeGoal(4), isNot(const PracticeGoal(5)));
      expect(const PracticeGoal(4).hashCode,
          isNot(const PracticeGoal(5).hashCode));
    });

    test('a goal is not equal to some other value that holds a 4', () {
      // `==` has to test the type as well as the field. Without the type
      // check this passes for anything with a matching hash.
      expect(const PracticeGoal(4), isNot(4));
    });

    test('progress compares every field it carries', () {
      GoalProgress p({int target = 4, int practised = 2, int elapsed = 2}) =>
          GoalProgress(
            goal: PracticeGoal(target),
            week: IsoWeek.containing(CalendarDay(2026, 8, 25)),
            daysPractised: practised,
            daysElapsed: elapsed,
          );
      expect(p(), p());
      expect(p(), isNot(p(target: 5)));
      expect(p(), isNot(p(practised: 3)));
      expect(p(), isNot(p(elapsed: 3)),
          reason: 'days elapsed changes "5 days left", so it is not '
              'incidental to the value');
    });
  });
}
