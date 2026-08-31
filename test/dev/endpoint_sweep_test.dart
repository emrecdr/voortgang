import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/api/endpoints.dart';
import 'package:studygo_tracker/dev/endpoint_sweep.dart';

/// The sweep that turns the streak gap from an afternoon into a tap.
void main() {
  group('a swept row', () {
    test('counts the dated fields that decide whether to read on', () {
      final row = SweepRow.of(
        '/api/v3/user_quizzes/683160',
        statusCode: 200,
        body: '{"quiz":{"id":1,"finished_at":"2026-08-23T15:59:20.000Z",'
            '"created_at":"2026-08-01T09:00:00.000Z"}}',
      );
      expect(row.dateFieldCount, 2);
      expect(row.carriesDates, isTrue);
      expect(row.shape, contains('quiz'));
    });

    test('a 200 with no dates is not worth reading', () {
      // The whole point of the count: an endpoint can have a rich shape and
      // still be unable to supply history.
      final row = SweepRow.of('/api/v3/folders',
          statusCode: 200, body: '{"folders":[{"id":1,"name":"Frans"}]}');
      expect(row.dateFieldCount, 0);
      expect(row.carriesDates, isFalse);
    });

    test('dates behind a non-2xx do not count as a find', () {
      // A 401 body can carry a timestamp and mean nothing but "sign in".
      final row = SweepRow.of('/api/v3/folders',
          statusCode: 401, body: '{"error_at":"2026-08-23T15:59:20.000Z"}');
      expect(row.dateFieldCount, 1);
      expect(row.carriesDates, isFalse);
    });

    test('a body that is not JSON says so rather than reporting zero', () {
      // Zero dated fields and "we could not look" are different answers, and
      // a maintenance page is the case that produces the second.
      final row = SweepRow.of('/api/v3/folders',
          statusCode: 200, body: '<html>maintenance</html>');
      expect(row.dateFieldCount, isNull);
      expect(row.carriesDates, isFalse);
      expect(row.toString(), contains('not JSON'));
    });

    test('a transport failure is a row, not a gap in the table', () {
      final row = SweepRow.of('/api/v3/folders', error: 'SocketException');
      expect(row.statusCode, isNull);
      expect(row.toString(), contains('SocketException'));
    });

    test('no content reaches the line', () {
      // The property that makes a sweep safe to copy out of the shell and
      // paste into a plan. `ResponseDigest` reports key names and date values
      // only; a vocabulary word or an answer must not survive into the row.
      const answer = 'twelve-point-five centimetres exactly';
      final row = SweepRow.of(
        '/api/v3/user_quizzes/683160',
        statusCode: 200,
        body: '{"quiz":{"given_answer":"$answer",'
            '"finished_at":"2026-08-23T15:59:20.000Z"}}',
      );
      expect(row.toString(), isNot(contains(answer)));
      // Not a vacuous pass: the key name is expected to survive, and does.
      expect(row.toString(), contains('given_answer'));
    });
  });

  group('the sweep list is the catalogue', () {
    test('every swept path is one Endpoints produced', () {
      // Cheap and total: the catalogue's own values, checked against the
      // list rather than assumed equal to it.
      final catalogued = {
        Endpoints.userData,
        Endpoints.itemsOverview,
        Endpoints.recentItems,
        Endpoints.scheduledLessons,
        Endpoints.folders,
        Endpoints.addedItems,
        Endpoints.practiceableItemsCreated,
        Endpoints.suggestedSubjects,
        for (final id in [1620]) Endpoints.topic(id),
        for (final id in [409016402]) ...[
          Endpoints.exerciseResults(id),
          Endpoints.exerciseQuestions(id),
        ],
        for (final id in [683160]) Endpoints.userQuiz(id),
        for (final id in [28]) Endpoints.subject(id),
      };
      expect(
        [...EndpointSweep.mapped, ...EndpointSweep.unmapped],
        everyElement(isIn(catalogued)),
      );
    });

    test('and the file names none of them itself', () {
      // The guard that matters, because the test above would keep passing if
      // somebody pasted a literal back in beside the constants. `Endpoints`
      // exists so that "have we only ever called what we observed?" is
      // answerable by reading one file; a second copy of a path anywhere
      // quietly undoes that, and the debug shell carried fourteen of them
      // until 2026-08-31.
      //
      // Comments are stripped first: the doc on `unmapped` discusses paths,
      // and prose about a rule is not a breach of it.
      final code = File('lib/dev/endpoint_sweep.dart')
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      expect(code, contains('Endpoints.'), reason: 'run from the package root');
      // A quote then the path, which is how a Dart string literal holding an
      // endpoint begins. Matching a bare `/api/` instead caught this file's
      // own `import '../api/endpoints.dart'` — the one occurrence that is the
      // opposite of the problem.
      expect(
        code,
        isNot(contains("'/api/")),
        reason: 'a path spelled out here is a call the catalogue does not '
            'sanction; name it in Endpoints and reference it',
      );
    });
  });
}
