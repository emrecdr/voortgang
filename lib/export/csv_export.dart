/// Layer 6's first serialiser: two tables a parent can open in a spreadsheet.
///
/// The rule from `reports.dart` holds with more force here, not less. **This
/// file computes nothing.** Every number below is read off an
/// [ExerciseAttempt] or off something layer 5 already assembled; there is not
/// one `+`, `/` or `*` applied to a metric anywhere in it. An export is the
/// furthest a number travels from the code that produced it — it lands in a
/// spreadsheet where nobody can check it against the app, and it stays there
/// after the screen it came from is gone. A division done here would be
/// unreviewable in exactly the place it matters most.
///
/// Six decisions shaped what follows.
///
/// **Two tables, because they answer different questions.** One row per
/// *attempt* is the raw material: a parent who wants to pivot by chapter, or
/// see whether the 20-minute sessions score better than the 3-minute ones, can
/// only do that from rows the app has not already summarised. One row per
/// *period* is the table the app is otherwise showing on screen — "one row per
/// day for the last month" — and it is what gets mailed. Neither is derivable
/// from the other in a spreadsheet: the attempt rows cannot produce
/// [PeriodSummary.topicsPractised], because distinct-counting across a week is
/// not a column sum, and the period rows cannot be un-summed.
///
/// **Semicolon-separated with a UTF-8 BOM, by default.** The full argument is
/// on [CsvDialect]. In short: this household is in the Netherlands, Dutch
/// Excel splits on `;` and reads `,` as a decimal point, and a file that opens
/// with every row crammed into column A is not an export, it is a support
/// call. [CsvDialect.rfc4180] is there and tested for everything else.
///
/// **Nothing is nullable-flattened.** A null accuracy is an empty cell, never
/// a zero. That rule is inherited rather than invented — `PeriodSummary`,
/// `SubjectAccuracy`, `TopicAccuracy` and `PeriodChange.accuracyDelta` are all
/// nullable for the same reason, and the whole point of carrying a null
/// through four layers is lost if the file at the end of them writes `0`. In a
/// spreadsheet the difference is not cosmetic: a zero is included in an
/// AVERAGE and an empty cell is not, so flattening one null would drag a
/// month's average down and there would be no way to see why.
///
/// **A child's answer text cannot reach this file.** Not "is not written" —
/// cannot. The only event types read below are [ExerciseAttempt] and
/// [TopicSnapshot], and neither has a field that holds what he typed;
/// `QuestionOutcome.givenAnswer` lives on a type this file never destructures,
/// and `QuestionResult` — which does now carry answers, for the screen that
/// explains a wrong one — is not imported here at all.
/// Both exporters take the whole event stream, answers included, precisely so
/// that the test can hand them the answers and prove none comes out.
///
/// **Rounding is allowed; arithmetic is not.** They look similar and are not.
/// `_accuracy` renders a fraction to four decimal places, which is a decision
/// about how many digits fit in a cell — the same class of decision as picking
/// a delimiter, and squarely this layer's job per `metric_types.dart`. What is
/// barred is producing a *number that did not exist*: a per-attempt accuracy,
/// a minutes figure, a percentage of a fraction. Where one of those is wanted
/// the fix is a getter in layer 4 or 5 with tests of its own.
///
/// **Formula injection is a known risk and is deliberately not mitigated.** A
/// cell beginning `=`, `+`, `-` or `@` is evaluated by Excel, so a hostile
/// topic title could in principle run something. The usual guard — prefixing
/// an apostrophe to any text field starting with one of those — was rejected
/// because it corrupts titles that are plausibly real: a Dutch maths topic
/// called "+ en − sommen" is an ordinary thing for a first-year book to
/// contain, and mangling it on every export is a certain cost against a threat
/// that requires StudyGo to serve hostile content to a household already
/// running their app. Revisit if titles ever come from somewhere less trusted.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../metrics/reports.dart';
import '../metrics/time_buckets.dart';
import '../parser/events.dart';

/// Which reader the file is being written for.
///
/// Three properties that have to agree with each other, which is why they are
/// one object rather than three parameters. A `;`-separated file whose decimals
/// use `.` is worse than either consistent choice: Dutch Excel would split the
/// columns correctly and then treat every accuracy as text, and the parent
/// would get a column they cannot average.
///
/// **The default is [dutchExcel], and the reasoning is specific to this app.**
/// It tracks one child, in the Netherlands, and the person opening the file is
/// his parent on a Dutch-locale machine. Excel picks its delimiter from the
/// system list separator, which is `;` on that locale — so a comma-separated
/// file double-clicked there puts the entire row in column A, every time,
/// regardless of anything in the file's content.
///
/// **A BOM is not a fix for that**, and the plan's phrasing invites the
/// confusion. The BOM fixes a *different* failure: without it Excel reads the
/// bytes as the legacy code page and "quotiënt" arrives as "quotiënt". Both
/// failures are real, they are independent, and they need one fix each. The
/// encoding fix costs three bytes and is invisible to every modern reader; the
/// delimiter fix costs strict RFC 4180 conformance, which is why the other
/// dialect exists.
///
/// [rfc4180] is the choice for anything that is not Excel-on-Dutch — Google
/// Sheets, LibreOffice, pandas, a school's own import. It is the letter of the
/// specification: comma, no BOM, `.` for decimals. It is not the default only
/// because nobody in this household is its audience.
final class CsvDialect {
  /// The character between fields. One character; the quoting rules below
  /// treat it as literal text, not a pattern.
  final String delimiter;

  /// What separates a decimal's whole part from its fraction.
  ///
  /// Only [CsvExport] reads this, and only for the two fraction columns. Every
  /// other number in both tables is an integer and needs no separator, which
  /// is a small mercy: a thousands separator would be a genuinely hard call.
  final String decimalSeparator;

  /// Whether to lead the file with U+FEFF encoded as `EF BB BF`.
  ///
  /// A property of the *bytes*, not of the text. [CsvExport.attemptRowsText]
  /// and its sibling never include it, and that is the whole distinction: a
  /// BOM asserted against a Dart `String` is an assertion about a character
  /// somebody put in a string, and says nothing about the file.
  final bool byteOrderMark;

  const CsvDialect({
    required this.delimiter,
    required this.decimalSeparator,
    required this.byteOrderMark,
  });

  /// Semicolons, comma decimals, BOM. Opens correctly by double-click on a
  /// Dutch-locale Excel, which is the only machine this app's file has a
  /// named destination on. See the class doc.
  static const CsvDialect dutchExcel = CsvDialect(
    delimiter: ';',
    decimalSeparator: ',',
    byteOrderMark: true,
  );

  /// The specification: commas, dot decimals, no BOM.
  ///
  /// Under this dialect the Dutch topic title "Product, quotiënt, som en
  /// verschil" is quoted rather than passed through, which is the case RFC
  /// 4180 exists for and the one the tests lean on hardest.
  static const CsvDialect rfc4180 = CsvDialect(
    delimiter: ',',
    decimalSeparator: '.',
    byteOrderMark: false,
  );

  @override
  String toString() =>
      // l10n-ok: a debug description; no parent is shown a dialect.
      'CsvDialect(delimiter "$delimiter", decimal "$decimalSeparator", '
      'BOM: $byteOrderMark)';
}

/// The three bytes of a UTF-8 encoded U+FEFF.
const List<int> utf8Bom = [0xEF, 0xBB, 0xBF];

/// RFC 4180 §2.1: records end with CRLF.
///
/// Both dialects use it. A bare LF is what every tool on this developer's
/// machine would produce and what Excel on Windows renders as one long line in
/// the formula bar; the specification is unambiguous and costs a byte a row.
const String csvLineTerminator = '\r\n';

/// Serialises attempts and period reports as delimited text.
///
/// Holds a [TimeBuckets] because one column needs it — the local date an
/// attempt belongs to — and that conversion must not be improvised at the call
/// site. `finishedAt` arrives as an instant; 2026-08-23T22:30Z is the 24th in
/// Amsterdam, and a row filed under the 23rd would disagree with the daily
/// report covering the same attempt. Same instance, same zone, same answer:
/// the reason `TimeBuckets` takes its zone in the constructor rather than per
/// call applies here unchanged.
final class CsvExport {
  /// The zone every date column is resolved in. Pass the same one the reports
  /// were built with, or the two exports will disagree with each other.
  final TimeBuckets buckets;

  /// Which reader the bytes are for. See [CsvDialect].
  final CsvDialect dialect;

  const CsvExport({
    required this.buckets,
    this.dialect = CsvDialect.dutchExcel,
  });

  /// Header row of the attempt table, in order.
  ///
  /// `studygo_percentage` rather than `accuracy`, and the difference is a
  /// finding rather than a preference. Every summary type in layer 5 carries a
  /// nullable `accuracy` derived from its counts; [ExerciseAttempt] carries no
  /// accuracy at all, only [ExerciseAttempt.percentage] — StudyGo's own figure,
  /// *truncated*, which reports the sampled 2-of-3 attempt as 66 rather than
  /// 67. Deriving a real accuracy here would be the arithmetic this layer is
  /// barred from, so the column states what it is: the number the child was
  /// shown, which `metric_types.dart` explicitly says to print and to label as
  /// such. The exact ratio is one spreadsheet column away, because
  /// `questions_correct` and `questions_attempted` are sitting beside it.
  ///
  /// `questions_incorrect` is not in the plan's list and is here because
  /// without it the table lies by omission: correct plus incorrect does not
  /// have to equal attempted — StudyGo's payload has a `skipped` flag, which is
  /// what `PeriodSummary.questionsUnresolved` exists for — and a parent
  /// subtracting two columns to get the third would silently turn skipped
  /// questions into wrong answers.
  ///
  /// `exercise_id` is here because without it two rows can be identical in
  /// every visible field: the same topic practised twice on one day, to the
  /// same score, in the same number of seconds, is a real thing a child does.
  /// A table whose rows cannot be told apart cannot be diffed against last
  /// month's export, and deduplicating it would delete real practice.
  ///
  /// `topic` and `book` are empty for a chapter test, which has a chapter and
  /// no topic. The book is found through the topic, so it goes with it.
  static const List<String> attemptColumns = [
    'date',
    'subject',
    'book',
    'chapter',
    'topic',
    'questions_attempted',
    'questions_correct',
    'questions_incorrect',
    'studygo_percentage',
    // Named apart from the period table's `seconds_spent` on purpose. This
    // is StudyGo's raw `elapsed_time_in_seconds` — wall-clock with the
    // exercise open, which for an exercise abandoned overnight is 23 hours.
    // The period table reports the *capped* figure the dashboard shows.
    // Sharing one name meant a spreadsheet could sum one sheet to 30 hours
    // and read 6 on the other, with nothing on the page explaining it.
    'seconds_open_raw',
    'grade',
    'target_grade',
    'exercise_id',
  ];

  /// Header row of the period table, in order.
  ///
  /// `horizon` and `fully_observed` are carried because the totals mean
  /// different things without them, and a spreadsheet strips every disclaimer
  /// the dashboard would have put beside a number. A zero row for a period
  /// that has not started, a running total for one still in progress, and a
  /// final count for a finished week are three different facts that look
  /// identical in a cell. `reports.dart` went to some trouble to keep them
  /// apart; dropping the distinction at the file boundary would waste that.
  ///
  /// The four `_delta` columns and `comparison` come from `PeriodChange`,
  /// which already computes them. They are here rather than left to the reader
  /// because a single-period export has no adjacent row to subtract from, and
  /// because `accuracy_delta` is null when *either* period lacks an accuracy —
  /// a rule a spreadsheet subtraction gets exactly backwards, reporting a
  /// collapse to zero every time a quiet week ends.
  static const List<String> periodColumns = [
    'period_type',
    'period',
    'first_day',
    'last_day',
    'horizon',
    'fully_observed',
    'attempts',
    'seconds_spent',
    // The disclaimer the dashboard prints beside this number. The header doc
    // above argues that a spreadsheet strips every disclaimer; leaving this
    // out made that true of the one that matters most.
    'attempts_with_capped_time',
    'questions_attempted',
    'questions_correct',
    'questions_incorrect',
    'questions_unresolved',
    'accuracy',
    'topics_practised',
    'chapters_touched',
    'previous_period',
    'comparison',
    'attempts_delta',
    'seconds_spent_delta',
    'questions_attempted_delta',
    'accuracy_delta',
  ];

  /// One row per completed exercise attempt, as file bytes.
  ///
  /// Takes the whole event stream rather than a filtered list of attempts, for
  /// two reasons. It is what a caller has — sync produces one heterogeneous
  /// list and filtering it correctly is this file's problem, not the screen's.
  /// And it is what makes the redaction guarantee testable: the questions the
  /// child answered go *in*, so a test can prove they do not come out.
  Uint8List attemptRows(Iterable<StudyGoEvent> events) =>
      _bytes(attemptRowsText(events));

  /// The same table as text, with no BOM under any dialect.
  ///
  /// Split out for the tests and for anything that wants the content rather
  /// than the file. The BOM is deliberately absent: it is a byte-order mark,
  /// it marks the order of bytes, and a Dart `String` has none to mark.
  String attemptRowsText(Iterable<StudyGoEvent> events) {
    final books = _bookNamesByTopic(events);
    final attempts = events.whereType<ExerciseAttempt>().toList()
      // Oldest first, then by id, so two exports of the same data are the same
      // file. `DateTime.compareTo` orders by instant, which matters because
      // `finishedAt` arrives UTC and nothing guarantees the stream is sorted —
      // sync fans out over several endpoints and finishes them in any order.
      ..sort((a, b) {
        final byTime = a.finishedAt.compareTo(b.finishedAt);
        return byTime != 0 ? byTime : a.exerciseId.compareTo(b.exerciseId);
      });

    return _table(attemptColumns, [
      for (final attempt in attempts)
        [
          _text('${buckets.dayOf(attempt.finishedAt)}'),
          _text(attempt.subjectName),
          _text(books[attempt.topicId]),
          _text(attempt.chapterTitle),
          _text(attempt.topicTitle),
          _int(attempt.questionsTotal),
          _int(attempt.correctCount),
          _int(attempt.incorrectCount),
          // Blanked when there were no questions rather than passed through.
          // StudyGo sends a percentage regardless, and 0 out of nothing is the
          // one number this project has consistently refused to print: it
          // reads as "got everything wrong" and it means "there was nothing to
          // get". The check is a comparison, not a calculation.
          attempt.questionsTotal == 0 ? '' : _int(attempt.percentage),
          _int(attempt.elapsedSeconds),
          // Already localized by StudyGo — "7,5" in nl-NL, comma and all,
          // which is why it is text here and why the RFC dialect has to quote
          // it. Reformatting it would be a locale bet placed two layers below
          // the one holding the locale.
          _text(attempt.localizedGrade),
          _text(attempt.targetGrade),
          _int(attempt.exerciseId),
        ],
    ]);
  }

  /// One row per period, as file bytes.
  ///
  /// Accepts a mixed list — `PeriodReport<Object?>` admits day, week and month
  /// reports together through Dart's covariant generics — because `period_type`
  /// is a column and there is no reason a parent should get three files when
  /// one table answers the question. Rows come out in the order given; the
  /// caller knows what order it wants and this file would only be guessing.
  Uint8List periodRows(Iterable<PeriodReport<Object?>> reports) =>
      _bytes(periodRowsText(reports));

  /// The same table as text, with no BOM. See [attemptRowsText].
  String periodRowsText(Iterable<PeriodReport<Object?>> reports) =>
      _table(periodColumns, [for (final report in reports) _periodRow(report)]);

  List<String> _periodRow(PeriodReport<Object?> report) {
    final summary = report.summary;
    final comparison = report.comparison;

    // Everything about the previous period, resolved once. The sealed switch
    // is what stops a delta being read off a comparison that has none — the
    // same guarantee `NoBaseline` carries no summary for.
    final String comparisonLabel;
    final String attemptsDelta;
    final String secondsDelta;
    final String questionsDelta;
    final String accuracyDelta;
    switch (comparison) {
      case final PeriodChange<Object?> change:
        comparisonLabel = 'change';
        attemptsDelta = _int(change.attemptCountDelta);
        secondsDelta = _int(change.timeSpentDelta.inSeconds);
        questionsDelta = _int(change.questionsAttemptedDelta);
        // Null when either period had no questions, and empty rather than
        // zero for it. A quiet week is not a week he got everything wrong.
        accuracyDelta = _accuracy(change.accuracyDelta);
      case NoBaseline(:final gap):
        comparisonLabel = switch (gap) {
          BaselineGap.noRecord => 'no_record',
          BaselineGap.stillRunning => 'still_running',
          BaselineGap.recordBeginsLater => 'record_begins_later',
          BaselineGap.notChecked => 'not_checked',
        };
        attemptsDelta = '';
        secondsDelta = '';
        questionsDelta = '';
        accuracyDelta = '';
    }

    return [
      _text(report.period.label),
      _text('${report.bucket}'),
      _text('${report.firstDay}'),
      _text('${report.lastDay}'),
      _text(switch (report.horizon) {
        ReportHorizon.past => 'past',
        ReportHorizon.inProgress => 'in_progress',
        ReportHorizon.future => 'future',
      }),
      // Written as a bare literal rather than TRUE/FALSE on purpose: Excel
      // coerces those to a locale's boolean (WAAR/ONWAAR on Dutch) and a value
      // that changes shape depending on who opens the file is worse in a data
      // column than a word that stays a word.
      _text('${report.fullyObserved}'),
      _int(summary.attemptCount),
      _int(summary.timeSpent.inSeconds),
      _int(summary.attemptsWithCappedTime),
      _int(summary.questionsAttempted),
      _int(summary.questionsCorrect),
      _int(summary.questionsIncorrect),
      _int(summary.questionsUnresolved),
      _accuracy(summary.accuracy),
      _int(summary.topicsPractised),
      _int(summary.chaptersTouched),
      _text('${comparison.previousBucket}'),
      _text(comparisonLabel),
      attemptsDelta,
      secondsDelta,
      questionsDelta,
      accuracyDelta,
    ];
  }

  /// Book name per topic id, from the most recently observed [TopicSnapshot].
  ///
  /// The book column the plan asks for is **not on the attempt**, and that is
  /// worth stating rather than papering over. `exercise_results.json` does
  /// carry it — `breadcrumbs[]` names book 1462 "Moderne wiskunde" with its
  /// edition in `names: ["1 vmbo-t/havo", "12e editie"]` — but the parser does
  /// not read breadcrumbs, so nothing of it reaches [ExerciseAttempt]. The
  /// nearest available source is [TopicSnapshot.bookName], and it is a weaker
  /// thing: the book *currently selected* for the topic, carried without its
  /// edition. So a row can name a chapter from the 12e editie beside a book
  /// resolved against the 13e. The label stays true — the two editions share a
  /// name — but the join is a view of today's setup, not a record of what he
  /// practised from, and a parent pivoting by book should know that.
  ///
  /// Most recent wins, matching `SubjectAccuracy.subjectName`'s rule for the
  /// same reason: picking arbitrarily would make a column depend on the order
  /// sync happened to finish its requests in. Most recent *snapshot*, not most
  /// recent non-null — a rule that skipped nulls would resurrect a stale book
  /// name for a topic StudyGo has since detached from one, and "no book" is an
  /// answer.
  Map<int, String?> _bookNamesByTopic(Iterable<StudyGoEvent> events) {
    final books = <int, String?>{};
    final seenAt = <int, DateTime>{};
    for (final event in events.whereType<TopicSnapshot>()) {
      final previous = seenAt[event.topicId];
      // isAfter compares instants, which observedAt requires: it arrives UTC
      // from a live fetch and local from drift, and `==` on DateTime compares
      // the timezone flag as well as the moment.
      if (previous == null || event.observedAt.isAfter(previous)) {
        seenAt[event.topicId] = event.observedAt;
        books[event.topicId] = event.bookName;
      }
    }
    return books;
  }

  /// Header plus rows, terminated per RFC 4180.
  ///
  /// An empty table is a header and nothing else, not an empty file. Zero
  /// bytes is indistinguishable from a failed write, and "he practised
  /// nothing this month" is a real answer that deserves a file saying so in
  /// named columns — which is also what Task 4's empty-state honesty rests on.
  String _table(List<String> header, List<List<String>> rows) {
    // A row shorter or longer than the header shifts every column after the
    // gap, and a CSV gives no sign of it: the file still parses, the numbers
    // are still numbers, and a reader gets `grade` out of the `exercise_id`
    // column. Nothing downstream can detect that, so it is caught here, at
    // the one place a table is assembled.
    assert(
      rows.every((row) => row.length == header.length),
      // l10n-ok: an assertion message, for whoever broke the table.
      'a row has ${rows.map((r) => r.length).toSet()} cells for '
      '${header.length} columns',
    );
    final buffer = StringBuffer()
      ..write(header.map(_text).join(dialect.delimiter))
      ..write(csvLineTerminator);
    for (final row in rows) {
      buffer
        ..write(row.join(dialect.delimiter))
        ..write(csvLineTerminator);
    }
    return buffer.toString();
  }

  /// UTF-8, with the dialect's BOM in front of it.
  ///
  /// The only place bytes are made, so the only place a BOM can appear.
  Uint8List _bytes(String text) {
    final body = utf8.encode(text);
    if (!dialect.byteOrderMark) return Uint8List.fromList(body);
    return Uint8List.fromList([...utf8Bom, ...body]);
  }

  /// One text field, quoted per RFC 4180 §2 when it has to be.
  ///
  /// Quoted when it contains the delimiter, a double quote, CR or LF — the
  /// specification's list — and additionally when it has leading or trailing
  /// whitespace, which the specification says to preserve and many readers
  /// trim anyway. Quoting costs two bytes and removes the question.
  ///
  /// A null and an empty string both come out as an empty unquoted field. They
  /// are not distinguishable in CSV by any encoding, so this file does not
  /// pretend otherwise: a missing chapter and a chapter named "" are the same
  /// cell, and the columns that carry a real absence — accuracy, the deltas —
  /// carry it as emptiness for the same reason.
  String _text(String? value) {
    if (value == null || value.isEmpty) return '';
    final needsQuoting =
        value.contains(dialect.delimiter) ||
        value.contains('"') ||
        value.contains('\r') ||
        value.contains('\n') ||
        value.trim().length != value.length;
    if (!needsQuoting) return value;
    return '"${value.replaceAll('"', '""')}"';
  }

  /// One integer field.
  ///
  /// Never quoted and never localized. Dart renders an `int` as ASCII digits
  /// with an optional leading minus, none of which is special in either
  /// dialect, and a thousands separator would make the cell text in every
  /// spreadsheet that reads it.
  String _int(int value) => '$value';

  /// One accuracy or accuracy delta, as a fraction, or an empty cell for null.
  ///
  /// A *fraction* rather than a percentage, because that is what a spreadsheet
  /// wants: applying percent formatting to 0,6667 shows 66,67%, whereas doing
  /// it to a 66,67 that is already a percentage shows 6667%. Converting here
  /// would also be the one thing this file must not do — multiplying a metric
  /// by a hundred is still arithmetic on a number nobody else computed.
  ///
  /// Four decimal places, which is a hundredth of a percentage point and more
  /// than any of these numbers can support. It is a rounding decision, not a
  /// calculation: the unrounded double prints as 0.6666666666666666, eighteen
  /// characters of precision that the underlying 2-of-3 does not have. The
  /// counts are in the neighbouring columns for anyone who wants the exact
  /// value back.
  String _accuracy(double? value) => value == null
      ? ''
      : value.toStringAsFixed(4).replaceFirst('.', dialect.decimalSeparator);
}
