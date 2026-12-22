import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/sync/sync_service.dart';

/// Reading a child's school year out of `get_user_data`.
///
/// This decides the two filter values `/tutoring/public/lessons` takes, and
/// getting it wrong is not a visible failure — it is a catalogue full of real
/// lessons for a different year, which looks exactly like an answer. That is
/// why the null cases below are as carefully asserted as the good one.
void main() {
  String userData(Object? formattedGrade) =>
      jsonEncode({'id': 1, 'formatted_grade': formattedGrade});

  test("the account's own year, from the real capture", () {
    // Against the fixture rather than a literal, so a change to what StudyGo
    // actually sends breaks this rather than agreeing with itself.
    final body = File('test/fixtures/get_user_data.json').readAsStringSync();
    expect(jsonDecode(body)['formatted_grade'], '1 havo',
        reason: 'the fixture is what this test is about');

    final year = schoolYearFrom(body);
    expect(year, isNotNull);
    expect(year!.gradeNumber, 1);
    expect(year.schoolTrack, 'havo');
  });

  test('a hyphenated track survives', () {
    // `available_filters.school_track_name` on the catalogue response lists
    // havo, vmbo-g, vmbo-t and vwo. A split that took only the first letters
    // or stopped at a hyphen would quietly ask for the wrong one.
    final year = schoolYearFrom(userData('3 vmbo-g'));
    expect(year!.schoolTrack, 'vmbo-g');
    expect(year.gradeNumber, 3);
  });

  test('the order of the two parts does not matter', () {
    // One sample is not a format. The number is whichever token is one.
    expect(schoolYearFrom(userData('havo 1')), schoolYearFrom(userData('1 havo')));
  });

  test('case and spacing do not matter', () {
    final year = schoolYearFrom(userData('  2   HAVO '));
    expect(year!.schoolTrack, 'havo');
    expect(year.gradeNumber, 2);
  });

  group('it asks for nothing rather than for a guess', () {
    // Every one of these must be null, because the alternative is a request
    // whose answer is indistinguishable from a correct one.
    test('an absent grade', () {
      expect(schoolYearFrom(jsonEncode({'id': 1})), isNull);
    });

    test('a null grade — the account has not filled education details', () {
      // `ProfileSnapshot.formattedGrade` is nullable for exactly this reason:
      // the same response carries `needs_to_fill_education_details`.
      expect(schoolYearFrom(userData(null)), isNull);
    });

    test('a grade that is only a number', () {
      expect(schoolYearFrom(userData('1')), isNull);
    });

    test('a grade that is only a track', () {
      expect(schoolYearFrom(userData('havo')), isNull);
    });

    test('a grade that arrived as a number, not a string', () {
      // The format change `parsers.dart` already warns about for this field.
      expect(schoolYearFrom(userData(1)), isNull);
    });

    test('an empty grade', () {
      expect(schoolYearFrom(userData('   ')), isNull);
    });

    test('a body that is not an object', () {
      expect(schoolYearFrom(jsonEncode([1, 2])), isNull);
    });

    test('a body that is not JSON at all', () {
      // Must not throw, and must not carry the body into an exception
      // message: a `FormatException` quotes its source, and this is a
      // response body.
      expect(schoolYearFrom('<html>gateway timeout</html>'), isNull);
      expect(schoolYearFrom(''), isNull);
    });
  });

  group('the account id, which goes in a path', () {
    test('the real capture', () {
      final body = File('test/fixtures/get_user_data.json').readAsStringSync();
      expect(userIdFrom(body), jsonDecode(body)['id']);
      expect(userIdFrom(body), isA<int>());
    });

    test('it asks for nothing rather than for a guess', () {
      // A guessed id in a path either 404s or — the reason this matters —
      // answers about somebody else's child.
      expect(userIdFrom(jsonEncode({'formatted_grade': '1 havo'})), isNull);
      expect(userIdFrom(jsonEncode({'id': '100000000'})), isNull,
          reason: 'a String id is a format change, not an id');
      expect(userIdFrom(jsonEncode({'id': null})), isNull);
      expect(userIdFrom(jsonEncode([1])), isNull);
      expect(userIdFrom('<html>502</html>'), isNull);
      expect(userIdFrom(''), isNull);
    });
  });
}
