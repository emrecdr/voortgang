import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/metrics/trend_types.dart';
import 'package:voortgang/parser/events.dart';
import 'package:voortgang/parser/parsers.dart';

import 'captured.dart';

/// Every event the six real captures parse into.
///
/// Four files wanted this and each grew its own copy: `reports_test`,
/// `csv_export_test`, `pdf_export_test` and `preview_test`. They agreed on the
/// endpoint-to-fixture map and on the two ids in it, so a seventh capture or a
/// fixture rename was four edits — and the copies had already drifted in the
/// way that costs something:
///
/// - two guarded `parserFor` with a reason, two used a bare `!`, which reports
///   a missing parser as "Null check operator used on a null value" without
///   saying which endpoint;
/// - **`preview_test` never checked `result.failures` at all.** A fixture that
///   stopped parsing did not fail that file. It shot a golden screenshot of an
///   empty screen instead, and the golden would have been accepted as the new
///   truth.
///
/// That last one is why this lives in one place now rather than four: the
/// strictest copy is the one everybody gets.
///
/// [observedAt] is when the app is pretending to have fetched these. It stays
/// a parameter because it is the one thing the four callers genuinely
/// disagreed about — the PDF suite dates its run differently from the CSV
/// suite, and both are right.
List<StudyGoEvent> fixtureEvents(DateTime observedAt) {
  final events = <StudyGoEvent>[];
  for (final entry in {
    Endpoints.userData: 'get_user_data.json',
    Endpoints.itemsOverview: 'items_overview.json',
    Endpoints.scheduledLessons: 'scheduled_lessons.json',
    Endpoints.topic(capturedTopicId): 'topic_detail.json',
    Endpoints.exerciseResults(capturedExerciseId): 'exercise_results.json',
    Endpoints.exerciseQuestions(capturedExerciseId): 'exercise_questions.json',
  }.entries) {
    final parser = Parsers.parserFor(entry.key);
    expect(parser, isNotNull, reason: 'no parser for ${entry.key}');
    final result = parser!(
      fixture(entry.value),
      observedAt,
      endpoint: entry.key,
    );
    expect(result.failures, isEmpty,
        reason: '${entry.value} should parse cleanly: ${result.failures}');
    events.addAll(result.events);
  }
  return events;
}

/// The raw text of a file in `test/fixtures/`.
///
/// Deliberately *not* presented as the one place that path is written. Four
/// other test files declare the same one-liner locally and eight more open a
/// fixture by name directly — twelve sites over nine files. Consolidating
/// them was considered and declined: the path cannot drift silently, because
/// moving `test/fixtures/` breaks every one of them loudly and at once, so
/// the churn buys no guard. This exists because [fixtureEvents] needs it, and
/// is public only so a caller assembling its own subset need not repeat it.
String fixture(String name) =>
    File('test/fixtures/$name').readAsStringSync();

/// Two tests at school, as a parent would have entered them: one on a chapter
/// StudyGo counts for, and one on a chapter it no longer names.
List<ChapterTestAhead> fixtureTests(CalendarDay today) => [
      ChapterTestAhead(
        chapterId: 162,
        title: 'Geodriehoek en passer',
        subjectName: 'Wiskunde',
        on: today.addDays(6),
        daysUntil: 6,
        finishedTopics: 3,
        totalTopics: 8,
        testedOn: null,
      ),
      ChapterTestAhead(
        chapterId: 163,
        title: 'Rekenen met breuken en procenten',
        subjectName: 'Wiskunde',
        on: today.addDays(20),
        daysUntil: 20,
        finishedTopics: null,
        totalTopics: null,
        testedOn: today.addDays(-3),
      ),
    ];
