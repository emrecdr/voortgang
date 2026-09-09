import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/parser/events.dart';
import 'package:voortgang/parser/parsers.dart';

/// The account's own recommendations — a *second* recommender.
///
/// **This endpoint was catalogued as deliberately unused and that was wrong.**
/// The claim was that it returns what `scheduled_lessons` already carries. The
/// store disagrees: across every sync on record, `scheduled_lessons`
/// recommended series 7 and 384 and never 51, and this endpoint recommends 51.
/// The responses even label themselves differently — `title: null` against
/// `"Op basis van je boeken"`.
///
/// Two captures nine days apart are not proof that the sets differ. They are
/// proof that the equivalence was asserted without evidence, which is the
/// thing worth not repeating.
void main() {
  final observedAt = DateTime.utc(2026, 9, 8, 12);
  // Not a real account id. The path carries one; nothing stored does.
  const endpoint = 'https://api.studygo.com'
      '/api/v3/tutoring/users/1/recommended_lessons';

  final capture = File('test/fixtures/user_recommended_lessons.json')
      .readAsStringSync();

  test('the capture reads as one recommendation, not a booking', () {
    final result =
        Parsers.userRecommendedLessons(capture, observedAt, endpoint: endpoint);

    expect(result.failures, isEmpty);
    final lessons = result.events.cast<PlannedLesson>();
    expect(lessons, hasLength(1));

    final maths = lessons.single;
    expect(maths.lessonId, 51);
    expect(maths.title, 'Ruimtefiguren');
    expect(maths.subjectName, 'Wiskunde');
    expect(maths.startTime, DateTime.utc(2026, 9, 10, 16));
    // The whole point: nobody has booked this.
    expect(maths.isPlanned, isFalse);
    expect(maths.scheduledLessonId, isNull);
  });

  test('an id here is an int, unlike the catalogue', () {
    // `public/lessons` spells the same kind of id `"51"`. This one spells it
    // `51`, which is why it shares the diary's reader and not the
    // catalogue's.
    final lessons = Parsers
        .userRecommendedLessons(capture, observedAt, endpoint: endpoint)
        .events
        .cast<PlannedLesson>();
    expect(lessons.single.lessonId, isA<int>());
  });

  test('a missing array is a failure, not an empty recommendation list', () {
    final result = Parsers.userRecommendedLessons('{"title":"x"}', observedAt,
        endpoint: endpoint);
    expect(result.events, isEmpty);
    expect(result.failures, isNotEmpty);
  });

  test('the path routes here, and not to the diary or the catalogue', () {
    // Three tutoring routes now sit next to each other and two of them start
    // `/api/v3/tutoring/`. A prefix mistake sends this to a parser that wants
    // `planned_lessons` too and would report a failure for a healthy response.
    final parser = Parsers.parserFor(
        'https://api.studygo.com${Endpoints.recommendedLessonsFor(189)}');
    expect(parser, isNotNull);

    final parsed = parser!(capture, observedAt, endpoint: endpoint);
    expect(parsed.failures, isEmpty);
    expect(parsed.events.single, isA<PlannedLesson>());
  });

  test('the diary parser still needs both of its arrays', () {
    // The relaxation this file's parser makes must not leak into the other
    // one: `scheduled_lessons` returning only recommendations means the
    // bookings went missing, and that is a failure worth reporting.
    final result = Parsers.scheduledLessons(capture, observedAt,
        endpoint: 'https://api.studygo.com/api/v3/tutoring/scheduled_lessons');
    expect(result.failures, isNotEmpty,
        reason: 'a diary with no planned_lessons key is not a healthy diary');
  });
}
