import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/export/csv_export.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/parser/events.dart';
import '../support/fixture_events.dart';
import '../support/captured.dart';

/// A CSV file is only correct if something else can read it back.
///
/// Every quoting assertion below goes through [_parseCsv] rather than matching
/// the raw text, because "the file contains a quote in the right place" and
/// "a reader recovers the original string" are different claims and only the
/// second one matters. The reader is written here rather than pulled from a
/// package: this phase adds no dependencies, and an independently written
/// parser is a better check on the writer than one that shares its author's
/// assumptions would be.
void main() {
  // +02:00 rather than the device zone. CEST is what the Netherlands was on
  // when the fixtures were captured, and a fixed offset keeps these
  // deterministic wherever they run. `time_buckets_test.dart` owns DST.
  const zone = FixedOffsetZone(Duration(hours: 2));
  const buckets = TimeBuckets(zone);
  const engine = MetricsEngine(buckets);

  const dutch = CsvExport(buckets: buckets);
  const rfc = CsvExport(buckets: buckets, dialect: CsvDialect.rfc4180);

  group('RFC 4180 quoting', () {
    test('a topic title containing commas round-trips through a parser', () {
      // The real one. StudyGo's Dutch maths titles contain commas, and this is
      // the field that would silently split a row into extra columns.
      const title = 'Product, quotiënt, som en verschil';
      final text = rfc.attemptRowsText([_attempt(topicTitle: title)]);

      final rows = _parseCsv(text, delimiter: ',');
      expect(rows, hasLength(2), reason: 'header plus one attempt');
      expect(_cell(rows, 'topic'), title);
      // And the quoting is real rather than the parser being forgiving.
      expect(text, contains('"Product, quotiënt, som en verschil"'));
    });

    test('a field containing a double quote is doubled and recovers', () {
      const title = 'Het woord "kwadraat" uitgelegd';
      final text = rfc.attemptRowsText([_attempt(topicTitle: title)]);

      expect(text, contains('"Het woord ""kwadraat"" uitgelegd"'));
      expect(_cell(_parseCsv(text, delimiter: ','), 'topic'), title);
    });

    test('a field containing a newline stays one field', () {
      const title = 'Eerste regel\nTweede regel';
      final text = rfc.attemptRowsText([_attempt(topicTitle: title)]);

      final rows = _parseCsv(text, delimiter: ',');
      // The newline is inside quotes, so it must not have started a record.
      expect(rows, hasLength(2));
      expect(_cell(rows, 'topic'), title);
    });

    test('a field containing a carriage return stays one field', () {
      const title = 'Eerste regel\r\nTweede regel';
      final rows = _parseCsv(
        rfc.attemptRowsText([_attempt(topicTitle: title)]),
        delimiter: ',',
      );

      expect(rows, hasLength(2));
      expect(_cell(rows, 'topic'), title);
    });

    test('non-ASCII survives in Dutch, French and German', () {
      // Three of the languages this child actually practises. Each character
      // here is multi-byte in UTF-8 and mangled by any code-page guess.
      const titles = ['Product, quotiënt', 'Être et avoir', 'Fußball größer'];
      final text = rfc.attemptRowsText([
        for (var i = 0; i < titles.length; i++)
          _attempt(
            exerciseId: i,
            topicTitle: titles[i],
            finishedAt: DateTime.utc(2026, 8, 23, 10 + i),
          ),
      ]);

      final rows = _parseCsv(text, delimiter: ',');
      expect(rows.skip(1).map((r) => r[_index(rows, 'topic')]), titles);
    });

    test('leading and trailing spaces are quoted so a trimmer cannot eat '
        'them', () {
      // "Bereken de afstand " — StudyGo's own labels carry trailing spaces.
      const title = ' De afstand ';
      final text = rfc.attemptRowsText([_attempt(topicTitle: title)]);

      expect(text, contains('" De afstand "'));
      expect(_cell(_parseCsv(text, delimiter: ','), 'topic'), title);
    });

    test('the localized grade "7,5" is quoted under the comma dialect and '
        'bare under the semicolon one', () {
      // Not a hypothetical: nl-NL writes half grades with a comma, which is
      // why `ExerciseAttempt.localizedGrade` is text rather than a double.
      final commaText = rfc.attemptRowsText([_attempt(localizedGrade: '7,5')]);
      expect(commaText, contains('"7,5"'));
      expect(_cell(_parseCsv(commaText, delimiter: ','), 'grade'), '7,5');

      final dutchText = dutch.attemptRowsText([
        _attempt(localizedGrade: '7,5'),
      ]);
      // Under ';' a comma is ordinary text, and Dutch Excel reads the cell as
      // the number 7,5 — which is the point of choosing that dialect.
      expect(dutchText, contains(';7,5;'));
      expect(_cell(_parseCsv(dutchText, delimiter: ';'), 'grade'), '7,5');
    });

    test('the semicolon dialect quotes semicolons and passes commas '
        'through', () {
      const title = 'Meetkunde; deel 2, herhaling';
      final text = dutch.attemptRowsText([_attempt(topicTitle: title)]);

      expect(text, contains('"Meetkunde; deel 2, herhaling"'));
      expect(_cell(_parseCsv(text, delimiter: ';'), 'topic'), title);
    });

    test('every record ends CRLF, including the last', () {
      final text = rfc.attemptRowsText([_attempt()]);
      expect(text.split('\r\n'), hasLength(3), reason: 'header, row, empty');
      expect(text.endsWith('\r\n'), isTrue);
      // No bare LF anywhere: every newline is part of a CRLF pair.
      expect('\n'.allMatches(text).length, 2);
    });
  });

  group('the bytes, not the string', () {
    test('the Dutch dialect writes a UTF-8 BOM as the first three bytes', () {
      final bytes = dutch.attemptRows([_attempt()]);
      expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
    });

    test('the RFC dialect writes no BOM', () {
      final bytes = rfc.attemptRows([_attempt()]);
      expect(bytes.sublist(0, 3), isNot([0xEF, 0xBB, 0xBF]));
      // 'd' of the "date" header, straight away.
      expect(bytes.first, 0x64);
    });

    test('the text form carries no U+FEFF under either dialect', () {
      // The trap this whole group exists for: a BOM is a property of a byte
      // stream. Putting U+FEFF into a Dart String would satisfy a naive
      // assertion and produce a file with a stray character in cell A1.
      for (final export in [dutch, rfc]) {
        expect(export.attemptRowsText([_attempt()]), isNot(contains('﻿')));
      }
    });

    test('the bytes after the BOM decode to exactly the text form', () {
      final attempts = [_attempt(topicTitle: 'Product, quotiënt')];
      final bytes = dutch.attemptRows(attempts);

      expect(utf8.decode(bytes.sublist(3)), dutch.attemptRowsText(attempts));
    });

    test('ë is written as two UTF-8 bytes, not one code-page byte', () {
      final bytes = dutch.attemptRows([_attempt(topicTitle: 'quotiënt')]);
      // U+00EB is C3 AB in UTF-8 and a bare EB in latin-1/cp1252. Finding EB
      // alone would mean something had transcoded the file on the way out.
      expect(_containsSequence(bytes, [0xC3, 0xAB]), isTrue);
    });

    test('the period export gets the same BOM treatment', () {
      final report = engine.dailyReport(
        [_attempt()],
        DateTime.utc(2026, 8, 25, 12),
        day: CalendarDay(2026, 8, 23),
      );
      expect(dutch.periodRows([report]).sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      expect(rfc.periodRows([report]).sublist(0, 3), isNot([0xEF, 0xBB, 0xBF]));
    });
  });

  group('a null accuracy is an empty cell, never a zero', () {
    final reference = DateTime.utc(2026, 8, 25, 12);

    test('a day with no practice has no accuracy but a real zero attempt '
        'count', () {
      final report = engine.dailyReport(
        [_attempt()],
        reference,
        day: CalendarDay(2026, 8, 24),
      );
      final rows = _parseCsv(rfc.periodRowsText([report]), delimiter: ',');

      expect(_cell(rows, 'attempts'), '0');
      expect(_cell(rows, 'questions_attempted'), '0');
      // The distinction the whole stack has carried for four layers: he did
      // not score 0%, there is no percentage to score. In a spreadsheet a 0
      // joins the AVERAGE and an empty cell does not.
      expect(_cell(rows, 'accuracy'), '');
    });

    test('a day with practice renders the fraction, localized per dialect', () {
      final report = engine.dailyReport(
        [_attempt()],
        reference,
        day: CalendarDay(2026, 8, 23),
      );

      // 2 of 3, to four places. A fraction rather than a percentage, so that
      // Excel's percent format shows 66,67% rather than 6667%.
      expect(
        _cell(
          _parseCsv(rfc.periodRowsText([report]), delimiter: ','),
          'accuracy',
        ),
        '0.6667',
      );
      expect(
        _cell(
          _parseCsv(dutch.periodRowsText([report]), delimiter: ';'),
          'accuracy',
        ),
        '0,6667',
      );
    });

    test('an attempt with no questions leaves the percentage empty', () {
      // StudyGo would send a percentage anyway. Zero out of nothing is the
      // number this project refuses to print.
      final rows = _parseCsv(
        rfc.attemptRowsText([
          _attempt(
            questionsTotal: 0,
            correctCount: 0,
            incorrectCount: 0,
            percentage: 0,
          ),
        ]),
        delimiter: ',',
      );

      expect(_cell(rows, 'questions_attempted'), '0');
      expect(_cell(rows, 'studygo_percentage'), '');
      // Seconds are still real: he opened it and sat there for four minutes.
      expect(_cell(rows, 'seconds_open_raw'), '248');
    });

    test('no baseline leaves all four delta cells empty and names the '
        'gap', () {
      // Nothing at all in the stream, so there is no record to compare with.
      final report = engine.dailyReport(
        const <StudyGoEvent>[],
        reference,
        day: CalendarDay(2026, 8, 23),
      );
      final rows = _parseCsv(rfc.periodRowsText([report]), delimiter: ',');

      expect(_cell(rows, 'comparison'), 'no_record');
      expect(_cell(rows, 'attempts_delta'), '');
      expect(_cell(rows, 'seconds_spent_delta'), '');
      expect(_cell(rows, 'questions_attempted_delta'), '');
      expect(_cell(rows, 'accuracy_delta'), '');
      // And the period it would have compared against is still named, which
      // is what lets a reader see which day is missing.
      expect(_cell(rows, 'previous_period'), '2026-08-22');
    });

    test('a real change fills the deltas', () {
      final events = [
        _attempt(exerciseId: 1, finishedAt: DateTime.utc(2026, 8, 22, 10)),
        _attempt(
          exerciseId: 2,
          finishedAt: DateTime.utc(2026, 8, 23, 10),
          elapsedSeconds: 100,
          questionsTotal: 4,
          correctCount: 4,
          incorrectCount: 0,
        ),
      ];
      final report = engine.dailyReport(
        events,
        reference,
        day: CalendarDay(2026, 8, 23),
      );
      final rows = _parseCsv(rfc.periodRowsText([report]), delimiter: ',');

      expect(_cell(rows, 'comparison'), 'change');
      expect(_cell(rows, 'attempts_delta'), '0');
      expect(_cell(rows, 'seconds_spent_delta'), '-148');
      expect(_cell(rows, 'questions_attempted_delta'), '1');
      // 1.0 - 2/3, to four places.
      expect(_cell(rows, 'accuracy_delta'), '0.3333');
      expect(_cell(rows, 'accuracy'), '1.0000');
    });

    test('a delta against a period with no questions is empty, not a '
        'collapse', () {
      // The failure a spreadsheet subtraction produces on its own: the
      // previous day has no accuracy, so "down 100%" is the wrong answer and
      // so is "down 0%".
      final events = [
        _attempt(
          exerciseId: 1,
          finishedAt: DateTime.utc(2026, 8, 22, 10),
          questionsTotal: 0,
          correctCount: 0,
          incorrectCount: 0,
          percentage: 0,
        ),
        _attempt(exerciseId: 2, finishedAt: DateTime.utc(2026, 8, 23, 10)),
      ];
      final rows = _parseCsv(
        rfc.periodRowsText([
          engine.dailyReport(events, reference, day: CalendarDay(2026, 8, 23)),
        ]),
        delimiter: ',',
      );

      expect(_cell(rows, 'comparison'), 'change');
      expect(_cell(rows, 'attempts_delta'), '0');
      expect(_cell(rows, 'accuracy_delta'), '');
    });
  });

  group('the header and the rows agree', () {
    // A column added without its cell — or a cell without its column — shifts
    // every field after the gap, and a CSV gives no sign of it. The file
    // still parses, the numbers are still numbers, and a reader takes `grade`
    // out of the `exercise_id` column. `_table` now asserts on it at the one
    // place a table is assembled; these check that the two real tables
    // satisfy it, and reach the three period columns nothing else reads.
    final reference = DateTime.utc(2026, 8, 25, 12);

    test('every attempt row has exactly one cell per column', () {
      final rows = _parseCsv(
        rfc.attemptRowsText([
          _attempt(),
          _attempt(exerciseId: 2, chapterTitle: null, localizedGrade: null),
        ]),
        delimiter: ',',
      );

      expect(rows.first, CsvExport.attemptColumns,
          reason: 'the header is the column list, in order');
      for (final row in rows) {
        expect(row, hasLength(CsvExport.attemptColumns.length));
      }
    });

    test('every period row has exactly one cell per column', () {
      final events = [_attempt()];
      final rows = _parseCsv(
        rfc.periodRowsText([
          engine.dailyReport(events, reference),
          engine.weeklyReport(events, reference),
          engine.monthlyReport(events, reference),
        ]),
        delimiter: ',',
      );

      expect(rows.first, CsvExport.periodColumns);
      expect(rows, hasLength(4), reason: 'a header and three periods');
      for (final row in rows) {
        expect(row, hasLength(CsvExport.periodColumns.length));
      }
    });

    test('every period column carries the right value', () {
      // This replaced a test that named three columns — first_day, last_day
      // and questions_unresolved — because they were the ones nobody read.
      // Naming the gaps by hand is the method that created them: it missed
      // `questions_correct` and `questions_incorrect`, and swapping those two
      // in the writer passed all 896 tests. The period export would have told
      // a parent his son got one right and two wrong.
      //
      // So the enumeration is now total. Every column in `periodColumns`
      // appears below, and a column added without a line here fails the
      // count assertion at the end rather than slipping in unread.
      //
      // The attempt is dated inside the week on purpose. `_attempt()` finished
      // on the 23rd, which is the *previous* week, so a report built from it
      // is all zeros — which is exactly why the old test could only assert
      // three columns, and why a zero row cannot tell `correct` from
      // `incorrect`.
      final rows = _parseCsv(
        rfc.periodRowsText([
          engine.weeklyReport(
            [_attempt(finishedAt: DateTime.utc(2026, 8, 25, 10))],
            reference,
          ),
        ]),
        delimiter: ',',
      );

      // The week 2026-W35 runs Monday to Sunday; the reference is a Tuesday.
      expect(_cell(rows, 'period_type'), 'week');
      expect(_cell(rows, 'period'), '2026-W35');
      expect(_cell(rows, 'first_day'), '2026-08-24');
      expect(_cell(rows, 'last_day'), '2026-08-30');
      expect(_cell(rows, 'horizon'), 'in_progress');
      expect(_cell(rows, 'fully_observed'), 'false');

      expect(_cell(rows, 'attempts'), '1');
      expect(_cell(rows, 'seconds_spent'), '248');
      expect(_cell(rows, 'attempts_with_capped_time'), '0');

      // 2 right and 1 wrong of 3. Distinct values, so the two columns cannot
      // be swapped without this failing — which is the point of the test.
      expect(_cell(rows, 'questions_attempted'), '3');
      expect(_cell(rows, 'questions_correct'), '2');
      expect(_cell(rows, 'questions_incorrect'), '1');

      // Nothing left over: the column that would carry a StudyGo total
      // exceeding the answers it reported, which the real store has not done.
      expect(_cell(rows, 'questions_unresolved'), '0');

      // 2/3 to four places, not StudyGo's truncated 66. The attempt table's
      // `studygo_percentage` carries their number; this carries ours, and the
      // two disagreeing is the whole reason both columns exist.
      expect(_cell(rows, 'accuracy'), '0.6667');

      expect(_cell(rows, 'topics_practised'), '1');
      expect(_cell(rows, 'chapters_touched'), '1');

      expect(_cell(rows, 'previous_period'), '2026-W34');
      expect(_cell(rows, 'comparison'), 'record_begins_later');

      // Empty rather than zero: there is no previous week to compare against,
      // and a 0 would join a spreadsheet's AVERAGE while an empty cell does
      // not. Same argument as `accuracy` on a day with no practice.
      expect(_cell(rows, 'attempts_delta'), '');
      expect(_cell(rows, 'seconds_spent_delta'), '');
      expect(_cell(rows, 'questions_attempted_delta'), '');
      expect(_cell(rows, 'accuracy_delta'), '');

      // The line that makes the enumeration self-maintaining: 22 columns
      // named above, and adding a 23rd fails here until it is named too.
      expect(CsvExport.periodColumns, hasLength(22));
    });
  });

  group('an empty export', () {
    test('attempt rows are a header and nothing else, with the BOM', () {
      final bytes = dutch.attemptRows(const <StudyGoEvent>[]);
      final text = utf8.decode(bytes.sublist(3));

      expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      expect(text, '${CsvExport.attemptColumns.join(';')}\r\n');
      // A header-only file is a valid table with no rows. A zero-byte file is
      // indistinguishable from a write that failed.
      expect(_parseCsv(text, delimiter: ';'), hasLength(1));
    });

    test('period rows are a header and nothing else', () {
      final text = rfc.periodRowsText(const []);
      expect(text, '${CsvExport.periodColumns.join(',')}\r\n');
      expect(_parseCsv(text, delimiter: ','), hasLength(1));
    });

    test('a stream with events but no attempts still exports a header', () {
      // Everything the app knows and not one completed attempt — a freshly
      // synced account that has never practised.
      final rows = _parseCsv(
        rfc.attemptRowsText([_topicSnapshot()]),
        delimiter: ',',
      );
      expect(rows, hasLength(1));
      expect(rows.single, CsvExport.attemptColumns);
    });

    test('a stream of nothing but answered questions produces no rows', () {
      // The structural half of the redaction guarantee. A `QuestionOutcome`
      // is the only event type that holds what the child typed, and it does
      // not contribute a row, a cell or a character to either table — so
      // there is no path by which one could arrive.
      final answers = [
        _outcome(givenAnswer: '4mm', expectedAnswer: '40'),
        _outcome(questionId: 446803, givenAnswer: '55', expectedAnswer: '55'),
      ];

      expect(
        rfc.attemptRowsText(answers),
        '${CsvExport.attemptColumns.join(',')}\r\n',
      );
      // And no column in either table is even named for one.
      for (final column in [
        ...CsvExport.attemptColumns,
        ...CsvExport.periodColumns,
      ]) {
        expect(column, isNot(contains('answer')));
      }
    });
  });

  group('rows say what happened', () {
    test('columns land in the plan\'s order with the plan\'s values', () {
      final rows = _parseCsv(
        rfc.attemptRowsText([_attempt(), _topicSnapshot()]),
        delimiter: ',',
      );

      expect(rows.first, CsvExport.attemptColumns);
      expect(_cell(rows, 'date'), '2026-08-23');
      expect(_cell(rows, 'subject'), 'Wiskunde');
      expect(_cell(rows, 'book'), 'Moderne wiskunde');
      expect(_cell(rows, 'chapter'), capturedChapterTitle);
      expect(_cell(rows, 'topic'), capturedTopicTitle);
      expect(_cell(rows, 'questions_attempted'), '3');
      expect(_cell(rows, 'questions_correct'), '2');
      expect(_cell(rows, 'questions_incorrect'), '1');
      expect(_cell(rows, 'studygo_percentage'), '66');
      expect(_cell(rows, 'seconds_open_raw'), '248');
      expect(_cell(rows, 'grade'), '7');
      expect(_cell(rows, 'target_grade'), '');
      expect(_cell(rows, 'exercise_id'), '409016402');
    });

    test('a chapter test has a chapter, and no topic or book', () {
      final rows = _parseCsv(
        rfc.attemptRowsText([
          chapterTest(finishedAt: DateTime.utc(2026, 8, 23, 10)),
          _topicSnapshot(),
        ]),
        delimiter: ',',
      );

      expect(_cell(rows, 'chapter'), capturedChapterTitle);
      expect(_cell(rows, 'topic'), '');
      expect(_cell(rows, 'book'), '');
      expect(_cell(rows, 'questions_attempted'), '12');
      expect(_cell(rows, 'target_grade'), '8,5');
    });

    test('the date column is the local day, not the UTC one', () {
      // 22:30Z on the 23rd is 00:30 on the 24th in Amsterdam. Filing it under
      // the 23rd would put the row in a different day from the daily report
      // covering the same attempt.
      final rows = _parseCsv(
        rfc.attemptRowsText([
          _attempt(finishedAt: DateTime.utc(2026, 8, 23, 22, 30)),
        ]),
        delimiter: ',',
      );
      expect(_cell(rows, 'date'), '2026-08-24');
    });

    test('rows come out oldest first however the stream arrived', () {
      final events = [
        _attempt(exerciseId: 3, finishedAt: DateTime.utc(2026, 8, 24, 9)),
        _attempt(exerciseId: 1, finishedAt: DateTime.utc(2026, 8, 22, 9)),
        _attempt(exerciseId: 2, finishedAt: DateTime.utc(2026, 8, 23, 9)),
      ];
      final rows = _parseCsv(rfc.attemptRowsText(events), delimiter: ',');

      expect(rows.skip(1).map((r) => r[_index(rows, 'exercise_id')]), [
        '1',
        '2',
        '3',
      ]);
      // Sync fans out over several endpoints and finishes in no order, so two
      // exports of one database have to be the same file to be diffable.
      expect(
        rfc.attemptRowsText(events.reversed.toList()),
        rfc.attemptRowsText(events),
      );
    });

    test('two attempts identical in every visible field are still two '
        'rows', () {
      final events = [_attempt(exerciseId: 11), _attempt(exerciseId: 12)];
      final rows = _parseCsv(rfc.attemptRowsText(events), delimiter: ',');

      expect(rows, hasLength(3));
      expect(rows.skip(1).map((r) => r[_index(rows, 'exercise_id')]), [
        '11',
        '12',
      ]);
    });

    test('the book comes from the most recent topic snapshot, or is '
        'empty', () {
      final events = [
        _attempt(),
        _topicSnapshot(
          bookName: 'Getal en Ruimte',
          observedAt: DateTime.utc(2026, 8, 20),
        ),
        _topicSnapshot(
          bookName: 'Moderne wiskunde',
          observedAt: DateTime.utc(2026, 8, 24),
        ),
      ];
      expect(
        _cell(_parseCsv(rfc.attemptRowsText(events), delimiter: ','), 'book'),
        'Moderne wiskunde',
      );

      // Most recent snapshot wins even when its book is null — "no book" is
      // an answer, and resurrecting a stale name would be a quieter lie.
      final detached = [
        _attempt(),
        _topicSnapshot(
          bookName: 'Moderne wiskunde',
          observedAt: DateTime.utc(2026, 8, 20),
        ),
        _topicSnapshot(bookName: null, observedAt: DateTime.utc(2026, 8, 24)),
      ];
      expect(
        _cell(_parseCsv(rfc.attemptRowsText(detached), delimiter: ','), 'book'),
        '',
      );

      // And an attempt on a topic never snapshotted has no book at all.
      expect(
        _cell(
          _parseCsv(rfc.attemptRowsText([_attempt()]), delimiter: ','),
          'book',
        ),
        '',
      );
    });

    test('a period row states its horizon and whether it was fully '
        'observed', () {
      final events = [_attempt()];
      final reference = DateTime.utc(2026, 8, 25, 12);

      final past = _parseCsv(
        rfc.periodRowsText([
          engine.dailyReport(events, reference, day: CalendarDay(2026, 8, 24)),
        ]),
        delimiter: ',',
      );
      expect(_cell(past, 'horizon'), 'past');
      expect(_cell(past, 'fully_observed'), 'true');

      final unchecked = _parseCsv(
        rfc.periodRowsText([
          engine.dailyReport(events, reference,
              day: CalendarDay(2026, 8, 24),
              standing: engine.standingAt(events, reference,
                  checkedAt: DateTime.utc(2026, 8, 23, 18))),
        ]),
        delimiter: ',',
      );
      expect(_cell(unchecked, 'fully_observed'), 'false',
          reason: 'nobody has looked since the day before');

      final ahead = _parseCsv(
        rfc.periodRowsText([
          engine.dailyReport(events, reference, day: CalendarDay(2026, 8, 26)),
        ]),
        delimiter: ',',
      );
      // Zero attempts on a day that has not happened is not the same fact as
      // zero on a day that has, and the file has to keep them apart.
      expect(_cell(ahead, 'horizon'), 'future');
      expect(_cell(ahead, 'fully_observed'), 'false');
      expect(_cell(ahead, 'attempts'), '0');
    });

    test('day, week and month reports share one table', () {
      final events = [_attempt()];
      final reference = DateTime.utc(2026, 8, 25, 12);
      final rows = _parseCsv(
        rfc.periodRowsText([
          engine.dailyReport(events, reference, day: CalendarDay(2026, 8, 23)),
          engine.weeklyReport(
            events,
            reference,
            week: buckets.weekOf(DateTime.utc(2026, 8, 23, 12)),
          ),
          engine.monthlyReport(
            events,
            reference,
            month: const CalendarMonth(2026, 8),
          ),
        ]),
        delimiter: ',',
      );

      expect(rows, hasLength(4));
      final typeAt = _index(rows, 'period_type');
      final periodAt = _index(rows, 'period');
      expect(rows.skip(1).map((r) => r[typeAt]), ['day', 'week', 'month']);
      expect(rows.skip(1).map((r) => r[periodAt]), [
        '2026-08-23',
        '2026-W34',
        '2026-08',
      ]);
      // The week is not the sum of its days and the file does not claim it
      // is: one attempt appears once in each of the three rows.
      expect(rows.skip(1).map((r) => r[_index(rows, 'attempts')]), [
        '1',
        '1',
        '1',
      ]);
    });
  });

  group('the real fixtures, end to end', () {
    // The fixtures were captured on 2026-08-25; the sampled attempt finished
    // 2026-08-23T15:59:20Z.
    final observedAt = DateTime.utc(2026, 8, 25, 12);


    test('the captured attempt exports as one checkable row', () {
      final rows = _parseCsv(
        rfc.attemptRowsText(fixtureEvents(observedAt)),
        delimiter: ',',
      );

      expect(rows, hasLength(2));
      expect(_cell(rows, 'date'), '2026-08-23');
      expect(_cell(rows, 'subject'), 'Wiskunde');
      expect(_cell(rows, 'topic'), capturedTopicTitle);
      // Chapter 162 from the attempt's own edition (12e), beside the book from
      // the topic snapshot's edition (13e). Both true, and the reason the book
      // column's doc comment says what it says.
      expect(_cell(rows, 'chapter'), capturedChapterTitle);
      expect(_cell(rows, 'book'), 'Moderne wiskunde');
      expect(_cell(rows, 'questions_attempted'), '3');
      expect(_cell(rows, 'questions_correct'), '2');
      expect(_cell(rows, 'seconds_open_raw'), '248');
      expect(_cell(rows, 'grade'), '7');
    });

    test('no answer text reaches the file, in either export', () {
      final events = fixtureEvents(observedAt);

      // The negative assertion below is worthless unless the answers were
      // actually handed over, so prove that first.
      final outcomes = events.whereType<QuestionOutcome>().toList();
      expect(outcomes, isNotEmpty);
      final answers = [
        for (final outcome in outcomes) ...[
          outcome.givenAnswer,
          outcome.expectedAnswer,
          // Parser v3 carries the question as StudyGo posed it. It is
          // StudyGo's prose rather than the child's, and it has no business
          // in a spreadsheet either.
          outcome.questionBody,
          for (final option in outcome.options) option.display,
        ],
      ].nonNulls.toSet();
      expect(answers, contains('4mm'), reason: 'the wrong answer he typed');
      expect(answers.length, greaterThan(1));

      final attemptText = rfc.attemptRowsText(events);
      final periodText = rfc.periodRowsText([
        engine.dailyReport(events, observedAt, day: CalendarDay(2026, 8, 23)),
        engine.weeklyReport(events, observedAt),
        engine.monthlyReport(events, observedAt),
      ]);

      // Each table gets an anchor of its own, so the negative assertions below
      // cannot pass against an empty file. The attempt table names the topic;
      // the period table has no titles in it at all, so its anchor is the
      // attempt's own measured 248 seconds.
      for (final (text, anchor) in [
        (attemptText, capturedTopicTitle),
        (periodText, ',248,'),
      ]) {
        final rows = _parseCsv(text, delimiter: ',');
        // Non-vacuous: rows derived from these very events are in the file.
        expect(rows.length, greaterThan(1));
        expect(text, contains(anchor));

        for (final answer in answers) {
          // Two shapes of answer need two shapes of check. "4mm" cannot be
          // mistaken for anything this file writes, so nothing anywhere in it
          // may contain that substring. "40" and "55" are bare numbers and do
          // collide — exercise 409016402 contains "40" — so a substring check
          // on those would fail against correct output and prove nothing.
          // For those the honest assertion is equality per cell: an answer
          // that leaked would be a value in its own right, not a fragment of
          // an id, because there is no column that holds part of a string.
          for (final row in rows) {
            for (final cell in row) {
              expect(
                cell,
                isNot(answer),
                reason: 'answer "$answer" reached a cell',
              );
            }
          }
          if (answer.contains(RegExp('[^0-9]'))) {
            expect(
              text,
              isNot(contains(answer)),
              reason: 'answer "$answer" reached the file',
            );
          }
        }

        // Nothing else from the questions payload either — not the question
        // labels, not StudyGo's type names.
        expect(text, isNot(contains('Bereken de afstand')));
        expect(text, isNot(contains('Question::')));
      }
    });

    test('a month with only the one attempt reports it once, honestly', () {
      final rows = _parseCsv(
        rfc.periodRowsText([engine.monthlyReport(fixtureEvents(observedAt), observedAt)]),
        delimiter: ',',
      );

      expect(_cell(rows, 'period'), '2026-08');
      expect(_cell(rows, 'attempts'), '1');
      expect(_cell(rows, 'seconds_spent'), '248');
      // The capped-time disclaimer the dashboard prints, carried into the
      // file so a spreadsheet cannot present the total without it.
      expect(_cell(rows, 'attempts_with_capped_time'), '0');
      expect(_cell(rows, 'accuracy'), '0.6667');
      expect(_cell(rows, 'topics_practised'), '1');
      expect(_cell(rows, 'chapters_touched'), '1');
      // August is not over on the 25th, so its totals are a running count and
      // the file says so rather than presenting them as final.
      expect(_cell(rows, 'horizon'), 'in_progress');
      expect(_cell(rows, 'fully_observed'), 'false');
      // And July went unobserved entirely, so there is no comparison.
      expect(_cell(rows, 'comparison'), 'record_begins_later');
      expect(_cell(rows, 'previous_period'), '2026-07');
    });
  });
}

// ---------------------------------------------------------------------------
// Builders. Defaults are the captured attempt, so a test names only the field
// it is about and every other value stays something a human can check against
// `test/fixtures/exercise_results.json`.
// ---------------------------------------------------------------------------

ExerciseAttempt _attempt({
  int exerciseId = capturedExerciseId,
  int topicId = capturedTopicId,
  String topicTitle = capturedTopicTitle,
  int? chapterId = capturedChapterId,
  String? chapterTitle = capturedChapterTitle,
  int subjectId = capturedSubjectId,
  String subjectName = capturedSubjectName,
  DateTime? finishedAt,
  int elapsedSeconds = capturedElapsedSeconds,
  int questionsTotal = capturedQuestionsTotal,
  int correctCount = capturedCorrectCount,
  int incorrectCount = capturedIncorrectCount,
  int percentage = capturedPercentage,
  String? localizedGrade = capturedLocalizedGrade,
  String? targetGrade,
  DateTime? observedAt,
}) => ExerciseAttempt(
  exerciseId: exerciseId,
  topicId: topicId,
  topicTitle: topicTitle,
  chapterId: chapterId,
  chapterTitle: chapterTitle,
  subjectId: subjectId,
  subjectName: subjectName,
  finishedAt: finishedAt ?? capturedFinishedAt(),
  elapsedSeconds: elapsedSeconds,
  questionsTotal: questionsTotal,
  correctCount: correctCount,
  incorrectCount: incorrectCount,
  percentage: percentage,
  localizedGrade: localizedGrade,
  targetGrade: targetGrade,
  observedAt: observedAt ?? DateTime.utc(2026, 8, 25, 12),
);

TopicSnapshot _topicSnapshot({
  int topicId = capturedTopicId,
  String? bookName = 'Moderne wiskunde',
  DateTime? observedAt,
}) => TopicSnapshot(
  topicId: topicId,
  title: capturedTopicTitle,
  subjectId: capturedSubjectId,
  subjectName: capturedSubjectName,
  bookName: bookName,
  chapterId: 17881,
  chapterTitle: 'Lijnen en cirkels',
  lastPracticedAt: DateTime.utc(2026, 8, 23, 15, 59, 20),
  isDifficult: false,
  timeEstimateSeconds: null,
  exerciseIds: const [409016402],
  observedAt: observedAt ?? DateTime.utc(2026, 8, 25, 12),
);

QuestionOutcome _outcome({
  int exerciseId = capturedExerciseId,
  int questionId = 446784,
  String? givenAnswer,
  String? expectedAnswer,
}) => QuestionOutcome(
  exerciseId: exerciseId,
  questionId: questionId,
  questionType: 'Question::OpenQuestionMultipleAnswers',
  title: 'Bereken de afstand ',
  wasCorrect: givenAnswer == expectedAnswer,
  wasSkipped: false,
  givenAnswers: givenAnswer == null ? const [] : [givenAnswer],
  expectedAnswer: expectedAnswer,
  observedAt: DateTime.utc(2026, 8, 25, 12),
);

// ---------------------------------------------------------------------------
// A reader, written here on purpose. See the file doc.
// ---------------------------------------------------------------------------

/// RFC 4180 §2, enough of it to read anything this exporter writes.
///
/// Handles quoted fields, doubled quotes inside them, and CR or LF inside
/// them. Records are separated by CRLF; a trailing one does not produce an
/// empty record, which is what makes `hasLength(2)` mean "header plus one row"
/// throughout.
List<List<String>> _parseCsv(String text, {required String delimiter}) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  var i = 0;

  while (i < text.length) {
    final char = text[i];
    if (quoted) {
      if (char == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i += 2;
          continue;
        }
        quoted = false;
        i++;
        continue;
      }
      field.write(char);
      i++;
      continue;
    }
    if (char == '"') {
      quoted = true;
      i++;
      continue;
    }
    if (char == delimiter) {
      row.add(field.toString());
      field.clear();
      i++;
      continue;
    }
    if (char == '\r' && i + 1 < text.length && text[i + 1] == '\n') {
      row.add(field.toString());
      field.clear();
      rows.add(row);
      row = <String>[];
      i += 2;
      continue;
    }
    field.write(char);
    i++;
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    rows.add(row);
  }
  return rows;
}

/// The position of [column] in the header row.
int _index(List<List<String>> rows, String column) {
  final at = rows.first.indexOf(column);
  expect(at, isNonNegative, reason: 'no column named "$column"');
  return at;
}

/// The value of [column] in the single data row of [rows].
String _cell(List<List<String>> rows, String column) {
  expect(rows, hasLength(2), reason: 'expected exactly one data row');
  return rows[1][_index(rows, column)];
}

bool _containsSequence(List<int> haystack, List<int> needle) {
  for (var i = 0; i + needle.length <= haystack.length; i++) {
    var matches = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        matches = false;
        break;
      }
    }
    if (matches) return true;
  }
  return false;
}
