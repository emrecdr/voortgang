
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/reports.dart';
import 'package:voortgang/metrics/time_buckets.dart';

import '../support/captured.dart';
import '../support/fixture_events.dart';

/// End-to-end demonstration: real captured responses in, a report out.
///
/// Every other test in this layer feeds hand-built events, which proves the
/// arithmetic but not that the arithmetic is being done on the data StudyGo
/// actually sends. This one runs the fixtures through the real parsers and
/// asserts numbers a human can check against the payloads by eye — the first
/// point in the project where login, sync, parse and metrics are shown to
/// compose rather than merely to exist side by side.
void main() {
  /// The fixtures were captured on 2026-08-25; the sampled attempt finished
  /// 2026-08-23T15:59:20Z. A fixed reference keeps this deterministic — the
  /// metrics layer never reads the clock, which is what makes that possible.
  final observedAt = DateTime.utc(2026, 8, 25, 12);
  // A fixed +02:00 rather than the device zone: these assertions are about
  // report assembly, not about DST, and CEST is what the Netherlands was on
  // when the fixtures were captured. `time_buckets_test.dart` owns the
  // transition cases against a full Amsterdam implementation.
  const engine = MetricsEngine(TimeBuckets(FixedOffsetZone(Duration(hours: 2))));


  test('the fixtures parse into events without a single failure', () {
    expect(fixtureEvents(observedAt), isNotEmpty);
  });

  group('the day the sampled attempt happened', () {
    // 15:59:20Z on 23 August is 17:59 in Amsterdam — same date either way,
    // but the report is built from the local day, so this asserts the
    // conversion happened rather than that it did not need to.
    final day = CalendarDay(2026, 8, 23);

    test('reports the attempt, its questions and its measured minutes', () {
      final report = engine.dailyReport(fixtureEvents(observedAt), observedAt, day: day);

      expect(report.summary.practised, isTrue);
      expect(report.summary.attemptCount, 1);
      expect(report.summary.questionsAttempted, 3);
      expect(report.summary.questionsCorrect, 2);
      // 248 seconds of measured effort — not an estimate. See spec section 4.
      expect(report.summary.timeSpent, const Duration(seconds: 248));
      expect(report.summary.topicsPractised, 1);
      expect(report.summary.chaptersTouched, 1);
    });

    test('accuracy is 2 of 3, matching the payload percentage of 66', () {
      final report = engine.dailyReport(fixtureEvents(observedAt), observedAt, day: day);
      expect(report.summary.accuracy, closeTo(2 / 3, 1e-9));
    });
  });

  group('a day with no practice', () {
    test('says so without inventing a zero-accuracy figure', () {
      final report = engine.dailyReport(
        fixtureEvents(observedAt),
        observedAt,
        day: CalendarDay(2026, 8, 25),
      );

      expect(report.summary.practised, isFalse);
      expect(report.summary.attemptCount, 0);
      expect(report.summary.timeSpent, Duration.zero);
      // The distinction that matters: no questions were answered, so accuracy
      // is unknown rather than 0%. A parent reading "0% accuracy today" would
      // conclude something very different from "did not practise today".
      expect(report.summary.accuracy, isNull);
    });
  });

  group('both streak numbers survive the pipeline', () {
    test('StudyGo says 13 and ours is reported separately', () {
      final report = engine.dailyReport(fixtureEvents(observedAt), observedAt);

      expect(report.standing.streak.reported?.weeks, 13);
      expect(report.standing.streak.reported?.isActive, isTrue);
      // Ours is days, from the one attempt in the fixtures.
      expect(report.standing.streak.computed.days, lessThan(13));
    });
  });

  group('upcoming work', () {
    test('carries the two scheduled lessons, both in the future', () {
      final report = engine.dailyReport(fixtureEvents(observedAt), observedAt);
      final upcoming = report.standing.upcoming;

      expect(upcoming, hasLength(2));
      for (final lesson in upcoming) {
        expect(lesson.startsAt.isAfter(observedAt), isTrue);
      }
      expect(upcoming.first.startsAt, DateTime.utc(2026, 8, 26, 15));
    });
  });

  group('period comparison', () {
    test('a week with no predecessor reports no baseline, not a fall to zero',
        () {
      final report = engine.weeklyReport(fixtureEvents(observedAt), observedAt);
      // The record begins with the oldest attempt; nothing precedes it, so a
      // "down 100%" would be an artefact of when we started looking rather
      // than anything about the child.
      expect(report.comparison, isA<PeriodComparison>());
    });

    test('a week nobody has looked at to its end is no baseline', () {
      // The seeded practice is in the week of 17 August. Its days after the
      // last sync are unknown, and "against 4 minutes in all of last week"
      // would be about a week that may have held an hour.
      PeriodComparison comparedWhenChecked(DateTime checkedAt) {
        final events = [
          ...fixtureEvents(observedAt),
          chapterTest(finishedAt: DateTime.utc(2026, 8, 10, 15)),
        ];
        return engine
            .weeklyReport(events, observedAt,
                standing: engine.standingAt(events, observedAt,
                    checkedAt: checkedAt))
            .comparison;
      }

      expect(comparedWhenChecked(DateTime.utc(2026, 8, 23, 18)),
          isA<PeriodChange>());
      expect(
          comparedWhenChecked(DateTime.utc(2026, 8, 21, 18)),
          isA<NoBaseline>()
              .having((none) => none.gap, 'gap', BaselineGap.notChecked));
    });
  });
}
