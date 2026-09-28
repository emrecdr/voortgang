import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dev/response_digest.dart';

void main() {
  group('ResponseDigest', () {
    test('reports dated fields, which is the Phase 2 question', () {
      const body = '{"results":[{"score":8,"created_at":"2026-08-24T18:11:02Z"}]}';
      final digest = ResponseDigest.of(body);
      expect(digest, contains('results[].created_at'));
      expect(digest, contains('2026-08-24T18:11:02Z'));
    });

    test('says so plainly when nothing is dated', () {
      final digest = ResponseDigest.of('{"streak":{"count":13}}');
      expect(digest, contains('DATE FIELDS: none found'));
    });

    test('ignores date-named keys holding non-temporal values', () {
      // `is_active` sits beside `streak`; a bool must not read as history.
      final digest = ResponseDigest.of('{"streak_active":true,"last_seen":false}');
      expect(digest, contains('none found'));
    });

    test('accepts epoch integers', () {
      final digest = ResponseDigest.of('{"updated_at":1756140000}');
      expect(digest, contains('updated_at = 1756140000'));
    });

    test('a long list stays one short line, and an honest count', () {
      // **This test used to be called "samples only the first few list items"
      // and it was protecting the wrong noun.** What it asserts — and all it
      // ever asserted — is that the rendered digest stays short. The scan
      // itself was capped at five elements to achieve that, which was
      // unnecessary (`of` already truncates to three samples) and cost the
      // one number the sweep exists to produce: with the cap, 200 dated items
      // and one `generated_at` both reported a single dated field.
      final items = List.generate(
          200,
          (i) =>
              '{"created_at":"2026-08-${((i % 28) + 1).toString().padLeft(2, '0')}"}')
      .join(',');
      final digest = ResponseDigest.of('[$items]');

      expect(digest, contains('[].created_at'));
      // The constraint that mattered, unchanged.
      expect('\n'.allMatches(digest).length, lessThan(4));
      // And the count is now true: 28 distinct days, not five.
      expect(digest, contains('28 distinct'));
    });

    test('does not throw on a non-JSON body', () {
      expect(ResponseDigest.of('<html>404</html>'), contains('not JSON'));
    });

    test('sketches the top-level shape', () {
      final digest = ResponseDigest.of('{"id":1,"user":{"name":"x"}}');
      expect(digest, contains('id: num'));
      expect(digest, contains('user: {name: str}'));
    });
  });


  group('temporal coverage', () {
    // The question the sweep is for: does this endpoint hold dated practice,
    // or a clock reading? `dateFields` counts *paths*, and every element of a
    // JSON array shares one path, so it answered "one" to both.

    String items(Iterable<String> stamps) =>
        '{"items":[${stamps.map((s) => '{"created_at":"$s"}').join(',')}]}';

    test('a term of practice and a single timestamp are now different', () {
      final history = items([
        for (var d = 1; d <= 28; d++)
          '2026-07-${d.toString().padLeft(2, '0')}T10:00:00Z'
      ]);
      const clock = '{"generated_at":"2026-09-05T10:00:00Z","items":[]}';

      // Identical on the old measure, which is the whole point.
      expect(ResponseDigest.dateFields(history)!.length,
          ResponseDigest.dateFields(clock)!.length);

      expect(ResponseDigest.datedDays(history), hasLength(28));
      expect(ResponseDigest.datedDays(clock), ['2026-09-05']);
    });

    test('many stamps within one day are one day', () {
      // Coverage, not volume. A busy afternoon is not a term of history, and
      // counting instants would say it was.
      final busy = items([
        for (var h = 0; h < 20; h++)
          '2026-09-05T${h.toString().padLeft(2, '0')}:30:00Z'
      ]);

      expect(ResponseDigest.datedDays(busy), ['2026-09-05']);
    });

    test('days come back sorted, so first and last are the span', () {
      final shuffled =
          items(['2026-08-09', '2026-02-11', '2026-09-01', '2026-05-30']);

      final days = ResponseDigest.datedDays(shuffled);

      expect(days.first, '2026-02-11');
      expect(days.last, '2026-09-01');
      expect(days, orderedEquals(['2026-02-11', '2026-05-30', '2026-08-09', '2026-09-01']));
    });

    test('epoch integers become the same kind of day as strings', () {
      // `last_touched` in `recent_items` is epoch seconds, so this is the
      // shape the one endpoint that already resolved a blocking question came
      // back in. Seconds and milliseconds both, since `_looksTemporal` admits
      // both and a mixed body must not produce two calendars.
      const seconds = 1788509400; // 2026-09-04T08:10:00Z, computed not guessed
      const millis = 1788509400000;

      expect(
        ResponseDigest.datedDays('{"last_touched":$seconds}'),
        ResponseDigest.datedDays('{"last_touched":$millis}'),
      );
      expect(ResponseDigest.datedDays('{"last_touched":$seconds}'),
          ['2026-09-04']);
    });

    test('a body with no dates has no days, and does not throw', () {
      expect(ResponseDigest.datedDays('{"folders":[{"name":"a"}]}'), isEmpty);
      expect(ResponseDigest.datedDays('<html>404</html>'), isEmpty);
    });
  });

  group('ResponseDigest durations', () {
    // **The second question, asked 2026-09-27: where is his reading time?**
    // StudyGo shows study time per lesson and chapter, so some response
    // carries it — and the date pass above cannot see it. `study_time_in_
    // seconds: 2430` has a name the date pattern matches ("time") and a value
    // that is not a moment, so it was dropped as not-a-date and reported
    // nowhere. Amounts of time are their own pass, and still names and
    // numbers only, so the digest stays safe to paste.

    test('reports an amount of time, by path, without the content beside it',
        () {
      final digest = ResponseDigest.of(
          '{"chapters":[{"title":"Hoofdstuk 3","study_time_in_seconds":2430}]}');
      expect(digest, contains('DURATION FIELDS (1):'));
      expect(digest, contains('chapters[].study_time_in_seconds = 2430'));
      expect(digest, isNot(contains('Hoofdstuk')),
          reason: 'titles are content, and the digest is pasted to people');
    });

    test('says so plainly when there is none', () {
      expect(ResponseDigest.of('{"streak":{"count":13}}'),
          contains('DURATION FIELDS: none found'));
    });

    test('an estimate is reported, and named as one by its own key', () {
      // StudyGo shows planning estimates too, the same for every student.
      // The digest does not judge a field; it repeats what its name admits,
      // because "is this time he spent?" is the question it is pasted for.
      final digest = ResponseDigest.of(
          '{"time_estimate_in_minutes":10,"remaining_time_estimate_in_minutes":7}');
      expect(digest,
          contains('time_estimate_in_minutes = 10  (named as an estimate)'));
      expect(digest,
          contains('remaining_time_estimate_in_minutes = 7  (named as an estimate)'));
    });

    test('a time-named key without a number is not an amount of time', () {
      expect(
          ResponseDigest.of('{"time_estimate_in_seconds":null,"duration":"long"}'),
          contains('DURATION FIELDS: none found'));
    });

    test('a timestamp is a moment, not an amount', () {
      final digest =
          ResponseDigest.of('{"last_touched":{"timestamp":1787590467}}');
      expect(digest, contains('DURATION FIELDS: none found'));
      expect(digest, contains('last_touched.timestamp'),
          reason: 'still a date, reported by the date pass');
    });

    test('finds the minutes the app already shows, in a real capture', () {
      final fields = ResponseDigest.durationFields(
          File('test/fixtures/exercise_results.json').readAsStringSync())!;
      expect(fields.keys, contains('exercise.elapsed_time_in_seconds'));
      expect(
          ResponseDigest.isNamedAsEstimate('exercise.elapsed_time_in_seconds'),
          isFalse);
    });

    test('and tells a real capture\'s estimate apart from time spent', () {
      final fields = ResponseDigest.durationFields(
          File('test/fixtures/topic_detail.json').readAsStringSync())!;
      expect(fields.keys, contains('topic.streams[].time_estimate_in_seconds'));
      expect(
          fields.keys.every(ResponseDigest.isNamedAsEstimate), isTrue,
          reason: 'a topic carries estimates and nothing he spent');
    });
  });
}
