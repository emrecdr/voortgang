import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/parser/events.dart';
import 'package:voortgang/parser/parsers.dart';

/// The tutoring catalogue — what a child *could* sign up for.
///
/// Against the real capture, taken by the account holder on 2026-09-08 while
/// browsing StudyGo's own lesson list. Seven lessons, four subjects, one
/// school track.
///
/// **The reason this is a separate parser at all is one character of JSON.**
/// The catalogue spells a lesson id `"21"` where `scheduled_lessons` spells
/// the same kind of id `7`. That was measured before a line was written:
/// a String id through `Parsers.scheduledLessons` produces zero events and a
/// recorded failure reading `"id" changed type: expected int, got String`.
/// So reuse was never on the table, and the coercion here is load-bearing
/// rather than defensive.
void main() {
  final observedAt = DateTime.utc(2026, 9, 8, 12);
  const endpoint = 'https://api.studygo.com/api/v3/tutoring/public/lessons'
      '?school_track_name=havo&grade_number=1';

  ParseResultLike parse(String body) {
    final result =
        Parsers.publicLessons(body, observedAt, endpoint: endpoint);
    return (
      lessons: result.events.cast<AvailableLesson>(),
      failures: result.failures,
    );
  }

  final capture =
      File('test/fixtures/public_lessons.json').readAsStringSync();

  test('every lesson in the capture is read, and none is a failure', () {
    final result = parse(capture);
    expect(result.failures, isEmpty);
    // `total_count` says 7 and the array holds 7; a parser that read six
    // would still look healthy without this.
    expect(result.lessons, hasLength(7));
    expect(jsonDecode(capture)['total_count'], result.lessons.length,
        reason: "the response's own count is the check on the array");
  });

  test('a String id becomes the int the diary uses', () {
    // The join this whole file exists for: series 51 is "Ruimtefiguren" in
    // both payloads, and only an int on both sides lets "already booked" be
    // subtracted from "on offer".
    final ids = parse(capture).lessons.map((l) => l.lessonId).toList();
    expect(ids, everyElement(isA<int>()));
    expect(ids, contains(454));
    expect(ids, contains(1154));
  });

  test('the fields the diary has no home for survive', () {
    final maths =
        parse(capture).lessons.firstWhere((l) => l.lessonId == 454);
    expect(maths.title, 'Vlakke figuren');
    expect(maths.subjectName, 'Wiskunde');
    expect(maths.subjectId, 28);
    // Neither of these is in `scheduled_lessons`, so a booked lesson's
    // length is knowable only through the catalogue.
    expect(maths.durationMinutes, 50);
    expect(maths.lessonType, 'group');
    expect(maths.upcomingCount, 1);
  });

  test('the +00:00 spelling lands on the same instant Z would', () {
    // The catalogue writes `2026-09-10T15:00:00.000+00:00` where
    // `scheduled_lessons` writes `...Z`. Asserted rather than trusted,
    // because a silent hour's drift here would move a lesson to the wrong
    // day for exactly the households in a non-UTC timezone — which is all of
    // them.
    final maths =
        parse(capture).lessons.firstWhere((l) => l.lessonId == 454);
    expect(maths.startTime, DateTime.utc(2026, 9, 10, 15));
    expect(maths.startTime!.isUtc, isTrue);
  });

  group('a row it cannot use', () {
    String bodyWith(Object? id) => jsonEncode({
          'results': [
            {
              'id': id,
              'title': 'Vlakke figuren',
              'subject': {'id': 28, 'name': 'Wiskunde'},
              'duration_in_minutes': 50,
              'lesson_type': 'group',
              'upcoming_scheduled_lessons_count': 1,
              'upcoming_scheduled_lesson_start_time':
                  '2026-09-10T15:00:00.000+00:00',
            }
          ],
        });

    test('an id that is not a number is reported, not dropped', () {
      // Skipping in silence is the failure mode this project's whole parser
      // is built to avoid: a catalogue quietly short by one row reads as a
      // catalogue.
      final result = parse(bodyWith('not-a-number'));
      expect(result.lessons, isEmpty);
      expect(result.failures, hasLength(1));
      expect(result.failures.single.reason, contains('not a number'));
      expect(result.failures.single.path, 'results[0].id');
    });

    test('an id that is already a number is reported as a type change', () {
      // The mirror of the trap. If StudyGo ever switches this field to an
      // int, this parser must say so rather than start skipping every row —
      // which is precisely what the *other* parser did to a String.
      final result = parse(bodyWith(21));
      expect(result.lessons, isEmpty);
      expect(result.failures.single.reason, contains('changed type'));
    });

    test('the good rows around a bad one still arrive', () {
      final body = jsonEncode({
        'results': [
          {'id': 'x', 'title': 'broken'},
          {
            'id': '454',
            'title': 'Vlakke figuren',
            'subject': {'id': 28, 'name': 'Wiskunde'},
            'duration_in_minutes': 50,
            'lesson_type': 'group',
            'upcoming_scheduled_lessons_count': 1,
            'upcoming_scheduled_lesson_start_time':
                '2026-09-10T15:00:00.000+00:00',
          },
        ],
      });
      final result = parse(body);
      expect(result.lessons, hasLength(1));
      expect(result.lessons.single.lessonId, 454);
      expect(result.failures, isNotEmpty);
    });
  });

  test('a missing results array is a failure, not an empty catalogue', () {
    // "Nothing on offer" and "the response changed shape" must not look the
    // same: one is an answer a parent can act on, the other is a bug.
    final result = parse(jsonEncode({'total_count': 0}));
    expect(result.lessons, isEmpty);
    expect(result.failures, isNotEmpty);
  });

  test('the endpoint routes to this parser and not the diary one', () {
    // The route table is ordered, and `/tutoring/scheduled_lessons` sits
    // directly above `/tutoring/public/lessons`. A prefix mistake would send
    // the catalogue to the parser that cannot read it — and that parser
    // fails loudly, so this would show up, but as a mystery rather than as
    // a routing bug.
    final result = Parsers.parserFor(endpoint);
    expect(result, isNotNull);
    final parsed = result!(capture, observedAt, endpoint: endpoint);
    expect(parsed.events, hasLength(7));
    expect(parsed.events.first, isA<AvailableLesson>());
  });
}

typedef ParseResultLike = ({
  List<AvailableLesson> lessons,
  List<ParseFailure> failures,
});
