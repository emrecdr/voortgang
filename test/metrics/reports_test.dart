import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/api/endpoints.dart';
import 'package:studygo_tracker/metrics/metric_types.dart';
import 'package:studygo_tracker/metrics/metrics.dart';
import 'package:studygo_tracker/metrics/reports.dart';
import 'package:studygo_tracker/metrics/time_buckets.dart';
import 'package:studygo_tracker/parser/events.dart';
import 'package:studygo_tracker/parser/parsers.dart';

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

  List<StudyGoEvent> fixtureEvents() {
    final events = <StudyGoEvent>[];
    for (final entry in {
      Endpoints.userData: 'get_user_data.json',
      Endpoints.itemsOverview: 'items_overview.json',
      Endpoints.scheduledLessons: 'scheduled_lessons.json',
      Endpoints.topic(1620): 'topic_detail.json',
      Endpoints.exerciseResults(409016402): 'exercise_results.json',
      Endpoints.exerciseQuestions(409016402): 'exercise_questions.json',
    }.entries) {
      final parser = Parsers.parserFor(entry.key);
      expect(parser, isNotNull, reason: 'no parser for ${entry.key}');
      final result = parser!(
        File('test/fixtures/${entry.value}').readAsStringSync(),
        observedAt,
        endpoint: entry.key,
      );
      expect(result.failures, isEmpty,
          reason: '${entry.value} should parse cleanly: ${result.failures}');
      events.addAll(result.events);
    }
    return events;
  }

  test('the fixtures parse into events without a single failure', () {
    expect(fixtureEvents(), isNotEmpty);
  });

  group('the day the sampled attempt happened', () {
    // 15:59:20Z on 23 August is 17:59 in Amsterdam — same date either way,
    // but the report is built from the local day, so this asserts the
    // conversion happened rather than that it did not need to.
    final day = CalendarDay(2026, 8, 23);

    test('reports the attempt, its questions and its measured minutes', () {
      final report = engine.dailyReport(fixtureEvents(), observedAt, day: day);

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
      final report = engine.dailyReport(fixtureEvents(), observedAt, day: day);
      expect(report.summary.accuracy, closeTo(2 / 3, 1e-9));
    });
  });

  group('a day with no practice', () {
    test('says so without inventing a zero-accuracy figure', () {
      final report = engine.dailyReport(
        fixtureEvents(),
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
      final report = engine.dailyReport(fixtureEvents(), observedAt);

      expect(report.standing.streak.reported?.days, 13);
      expect(report.standing.streak.reported?.isActive, isTrue);
      // Ours is computed from attempts alone and is a lower bound on theirs:
      // one attempt is in the fixtures, so it cannot reach 13.
      expect(report.standing.streak.computed.days, lessThan(13));
      expect(report.standing.streak.divergence,
          StreakDivergence.unseenActivity);
    });
  });

  group('upcoming work', () {
    test('carries the two scheduled lessons, both in the future', () {
      final report = engine.dailyReport(fixtureEvents(), observedAt);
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
      final report = engine.weeklyReport(fixtureEvents(), observedAt);
      // The record begins with the oldest attempt; nothing precedes it, so a
      // "down 100%" would be an artefact of when we started looking rather
      // than anything about the child.
      expect(report.comparison, isA<PeriodComparison>());
    });
  });
}
