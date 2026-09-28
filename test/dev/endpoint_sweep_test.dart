import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/session/session_cookies.dart';
import 'package:voortgang/sync/sync_service.dart';
import 'package:voortgang/dev/endpoint_sweep.dart';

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

  group('the sweep itself', () {
    /// A client answering every path with the same body, and recording what
    /// it was asked for.
    StudyGoClient clientAnswering(String body, {int status = 200}) {
      return StudyGoClient(
        httpClient: MockClient((request) async =>
            http.Response(body, status, headers: const {})),
        session: SessionCookies(const {'__Host-token-master': 't'}),
      );
    }

    test('probes every unmapped endpoint, in the catalogue order', () async {
      final asked = <String>[];
      final client = StudyGoClient(
        httpClient: MockClient((request) async {
          asked.add(request.url.path +
              (request.url.query.isEmpty ? '' : '?${request.url.query}'));
          return http.Response('{}', 200);
        }),
        session: SessionCookies(const {'__Host-token-master': 't'}),
      );

      final rows = await EndpointSweep.run(client, delay: (_) async {});
      expect(rows, hasLength(EndpointSweep.unmapped.length));
      expect(asked, EndpointSweep.unmapped);
    });

    test('paces every request but the first', () async {
      // Asserted on what was awaited rather than on a stopwatch: the trade
      // SyncService makes, and a stronger claim than elapsed time could be.
      final waits = <Duration>[];
      await EndpointSweep.run(
        clientAnswering('{}'),
        delay: (d) async => waits.add(d),
      );
      expect(waits, hasLength(EndpointSweep.unmapped.length - 1));
      expect(waits, everyElement(SyncService.defaultRequestInterval));
    });

    test('reports progress as it goes, so a screen can fill in', () async {
      final seen = <int>[];
      await EndpointSweep.run(clientAnswering('{}'),
          delay: (_) async {}, onProgress: (rows) => seen.add(rows.length));
      expect(seen, [for (var i = 1; i <= EndpointSweep.unmapped.length; i++) i]);
    });

    test('a request that throws becomes a row rather than ending the sweep',
        () async {
      var calls = 0;
      final client = StudyGoClient(
        httpClient: MockClient((request) async {
          if (++calls == 1) throw const SocketException('no route');
          return http.Response('{}', 200);
        }),
        session: SessionCookies(const {'__Host-token-master': 't'}),
      );

      final rows = await EndpointSweep.run(client, delay: (_) async {});
      expect(rows, hasLength(EndpointSweep.unmapped.length));
      expect(rows.first.error, isNotNull);
      expect(rows.first.toString(), contains('SocketException'));
    });
  });

  group('the report', () {
    /// Real date key names, not generated ones. `ResponseDigest` matches on
    /// the *name* — `_at$`, `_on$`, `timestamp` and so on — so a first draft
    /// of this helper emitting `finished_at_0` produced a body with no dated
    /// fields in it and a test that failed for the wrong reason. The digest
    /// was right.
    const dateKeys = ['finished_at', 'created_at', 'updated_at', 'started_at'];

    SweepRow row(String endpoint, {int dates = 0}) => SweepRow.of(
          endpoint,
          statusCode: 200,
          body: dates == 0
              ? '{"a":1}'
              : '{${[
                  for (final key in dateKeys.take(dates))
                    '"$key":"2026-08-23T15:59:20.000Z"'
                ].join(',')}}',
        );

    test('names the endpoints worth reading, above the detail', () async {
      final text = EndpointSweep.report([
        row('/a'),
        row('/b', dates: 2),
      ]);
      final lines = text.split('\n');
      expect(lines.first, 'Swept 2 of ${EndpointSweep.unmapped.length}.');
      expect(lines[1], 'Carries dated fields, so worth reading properly:');
      // The day count rides along, because the verdict is a ranking now and a
      // rank with no number beside it asks a reader to trust the order.
      expect(lines[2], '  /b  — 1 day');
      // The verdict precedes every detail line, which is the whole ordering
      // claim: after six probes the question is which one to read.
      expect(text.indexOf('  /b'), lessThan(text.indexOf('/a  ->')));
    });


    test('the verdict is ordered by how many days each covers', () {
      // `carriesDates` is deliberately weak — one dated field passes — and
      // most APIs stamp something, so an unordered verdict can name every
      // endpoint and answer nothing. The order is the answer.
      SweepRow dated(String endpoint, List<String> days) => SweepRow.of(
            endpoint,
            statusCode: 200,
            body: '{"items":[${days.map((d) => '{"created_at":"${d}T09:00:00Z"}').join(',')}]}',
          );

      final text = EndpointSweep.report([
        dated('/clock', ['2026-09-05']),
        dated('/history', [
          for (var d = 1; d <= 20; d++)
            '2026-07-${d.toString().padLeft(2, '0')}'
        ]),
        dated('/two', ['2026-08-01', '2026-08-02']),
      ]);

      final verdict = text
          .split('\n')
          .skipWhile((line) => !line.startsWith('Carries'))
          .skip(1)
          .takeWhile((line) => line.startsWith('  /'))
          .toList();

      expect(verdict, [
        '  /history  — 20 days',
        '  /two  — 2 days',
        '  /clock  — 1 day',
      ]);
    });

    test('endpoints tie-break by name, so the order is total', () {
      SweepRow same(String endpoint) => SweepRow.of(endpoint,
          statusCode: 200, body: '{"created_at":"2026-09-05T09:00:00Z"}');

      final text = EndpointSweep.report([same('/z'), same('/a'), same('/m')]);
      final verdict = text
          .split('\n')
          .skipWhile((line) => !line.startsWith('Carries'))
          .skip(1)
          .takeWhile((line) => line.startsWith('  /'))
          .toList();

      expect(verdict, [
        '  /a  — 1 day',
        '  /m  — 1 day',
        '  /z  — 1 day',
      ]);
    });
    test('a finished sweep with no dates anywhere says so', () {
      final text = EndpointSweep.report(
          [for (final e in EndpointSweep.unmapped) row(e)]);
      expect(text, contains('The streak gap is not in these.'));
    });

    test('a partial sweep does not claim anything about what it skipped', () {
      // The endpoints not yet probed could hold the answer, and a verdict
      // over two of six would be a conclusion drawn from a third of the
      // evidence.
      final text = EndpointSweep.report([row('/a'), row('/b')]);
      expect(text, isNot(contains('The streak gap is not in these.')));
      expect(text, startsWith('Swept 2 of'));
    });
  });


  group('temporal coverage on the line', () {
    // The sweep exists to answer one question in one tap: which of six
    // catalogued endpoints holds the practice the streak counts and this app
    // cannot see. Until now its line could not distinguish a term of history
    // from a clock reading — both printed "1 dated field".

    String dated(Iterable<String> days) =>
        '{"items":[${days.map((d) => '{"created_at":"${d}T10:00:00Z"}').join(',')}]}';

    test('a spread of days reads as a span', () {
      final row = SweepRow.of('/api/v3/user_quizzes/1',
          statusCode: 200,
          body: dated(['2026-02-11', '2026-05-30', '2026-09-01']));

      expect(row.toString(), contains('3 days 2026-02-11…2026-09-01'));
    });

    test('one day says so in the singular, and states which', () {
      final row = SweepRow.of('/x',
          statusCode: 200, body: dated(['2026-09-05']));

      // The first line only: the second is the shape sketch, which uses an
      // ellipsis of its own for nesting it declined to descend into. The
      // first version of this asserted against the whole string and failed
      // on that, which is a test reading the wrong line rather than a bug.
      final summary = row.toString().split('\n').first;
      expect(summary, contains('1 day 2026-09-05'));
      expect(summary, isNot(contains('…')),
          reason: 'one day is not a span and should not be printed as one');
    });

    test('nothing dated adds nothing, rather than "0 days"', () {
      // The field count already said it. Repeating it would push the shape,
      // which is the other half of the decision, off the end of the line.
      final row = SweepRow.of('/x',
          statusCode: 200, body: '{"folders":[{"name":"a"}]}');

      expect(row.toString(), contains('0 dated fields'));
      expect(row.toString(), isNot(contains('days')));
      expect(row.days, isEmpty);
    });

    test('a body that is not JSON has no days and does not throw', () {
      final row =
          SweepRow.of('/x', statusCode: 200, body: '<html>404</html>');

      expect(row.days, isEmpty);
      expect(row.toString(), contains('not JSON'));
    });

    test('the coverage carries dates and nothing else', () {
      // What makes a sweep safe to paste into a plan. The body below holds a
      // child's answer and a vocabulary word beside the date; neither may
      // appear in the line.
      final row = SweepRow.of('/x', statusCode: 200, body:
          '{"items":[{"created_at":"2026-09-01T10:00:00Z",'
          '"given_answer":"hetzelfde","word":"gleich"}]}');

      final line = row.toString();
      expect(line, contains('1 day 2026-09-01'));
      expect(line, isNot(contains('hetzelfde')));
      expect(row.days, ['2026-09-01']);
    });
  });

  group('amounts of time', () {
    // Asked 2026-09-27: StudyGo shows study time per lesson and chapter, and
    // the parent wants all of it — reading lessons, not only exercises. The
    // sweep answered "is there history here?" and nothing about time, so the
    // one press that probes all six unmapped endpoints could not say which of
    // them holds it. Names and numbers only, like everything else here.

    test('a row lists its amounts of time by name, never by content', () {
      final row = SweepRow.of('/x',
          statusCode: 200,
          body: '{"chapters":[{"title":"H3","study_time_in_seconds":2430}],'
              '"time_estimate_in_minutes":10}');
      expect(row.durationPaths,
          ['chapters[].study_time_in_seconds', 'time_estimate_in_minutes']);
      expect(row.carriesTimeSpent, isTrue);
      expect(row.toString(), contains('2 time fields'));
      expect(row.toString(), isNot(contains('H3')));
    });

    test('estimates alone are not a find', () {
      // A forecast is the same for every student. An endpoint holding only
      // those is the answer "what he spent is not here".
      final row = SweepRow.of('/x',
          statusCode: 200, body: '{"time_estimate_in_minutes":10}');
      expect(row.carriesTimeSpent, isFalse);
    });

    test('time behind a non-2xx does not count', () {
      final row = SweepRow.of('/x',
          statusCode: 404, body: '{"seconds_spent":60}');
      expect(row.carriesTimeSpent, isFalse);
    });

    test('the report names where time is, and which field', () {
      final text = EndpointSweep.report([
        SweepRow.of('/folders',
            statusCode: 200, body: '{"items":[{"seconds_spent":60}]}'),
        SweepRow.of('/quiz',
            statusCode: 200, body: '{"time_estimate_in_minutes":5}'),
      ]);
      expect(text,
          contains('Time amounts not named as estimates — possibly time spent:'));
      expect(text, contains('  /folders: items[].seconds_spent'));
      expect(text, isNot(contains('  /quiz:')),
          reason: 'an endpoint with only estimates is not listed as a find');
    });

    test('and says so when a full sweep finds none', () {
      final text = EndpointSweep.report([
        for (final path in EndpointSweep.unmapped)
          SweepRow.of(path, statusCode: 200, body: '{"a":1}'),
      ]);
      expect(text,
          contains('None of them carries an amount of time except estimates.'));
    });
  });
}
