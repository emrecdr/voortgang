import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/dev/response_digest.dart';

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

    test('samples only the first few list items', () {
      final items = List.generate(
          200,
          (i) =>
              '{"created_at":"2026-08-${((i % 28) + 1).toString().padLeft(2, '0')}"}')
      .join(',');
      final digest = ResponseDigest.of('[$items]');
      // Five sampled, at most three shown.
      expect(digest, contains('[].created_at'));
      expect('\n'.allMatches(digest).length, lessThan(4));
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
}
