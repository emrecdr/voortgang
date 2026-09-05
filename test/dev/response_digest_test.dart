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
}
