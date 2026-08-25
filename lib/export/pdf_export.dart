/// The reports as a document: something that can be kept, printed, or handed
/// to a teacher.
///
/// Layer 6 beside the dashboard, and it lives under the same rule the widgets
/// do — nothing here computes a metric. Every figure below is a field or a
/// getter on a [PeriodReport] that layer 5 built and layer 5 tested. What this
/// file does is unit conversion and spelling: seconds to minutes, a fraction
/// to a percentage, two [CalendarDay]s to "17-23 Aug 2026". `reports.dart` and
/// `metric_types.dart` both decline those explicitly and leave them to "the
/// layer with the screen"; a document is that layer too. Six decisions shaped
/// what comes out.
///
/// **A document outlives the screen it came from, so the redaction discipline
/// is stricter here, not looser.** A dashboard is gone when the app closes. A
/// PDF gets mailed, printed, and read by somebody who was not in the room. The
/// guarantee is the same one `focus.dart` makes and it is structural rather
/// than a matter of care: `QuestionOutcome` is the only type in the project
/// that holds `givenAnswer` and `expectedAnswer`, it is not imported here, and
/// none of the types that are — [PeriodReport], [StandingMetrics],
/// [TopicWeakSpot], [UpcomingLesson], [SubjectAccuracy], [SubjectTrend] — has
/// a field that could carry either. Topic and subject titles are StudyGo's own
/// labels for material and are the whole of what this document names. It is
/// asserted anyway in `test/export/pdf_export_test.dart`, against a document
/// built by the real engine from events that *do* carry an answer, because
/// "cannot happen" is worth a test exactly when it is cheap.
///
/// **It is a report to a parent, not a school report about a child.** No
/// grade, no traffic light, no colour that means anything, no remark about
/// effort. The dashboard settled this — two of its tests are called *a good
/// day is reported, not celebrated* and *a bad day is reported in the same
/// shape as a good one* — and a document is where the temptation is strongest,
/// because a page has room for a verdict a tile does not. There is one ink
/// colour and one muted grey, and the grey marks a label rather than a
/// judgement. The same sentence shapes carry a good week and a bad one.
///
/// **The two streak numbers stay two numbers.** [StreakStatus] has no `.days`
/// by design, and this file does not reintroduce one. Both are printed, and so
/// is the reason they differ, because the difference is not symmetric —
/// StudyGo counting more than us is the ordinary state of affairs and us
/// counting more than StudyGo is a symptom. See [StreakDivergence].
///
/// **The date is always written out in full, with its year.** The dashboard
/// drops the year when it matches the report's, and it is right to: a parent
/// reading a screen in August knows what year it is. A file on a desktop next
/// April does not carry that context, and neither does a printout in a folder,
/// so every date on this page names its year and the header names the day the
/// document was made.
///
/// **Every string is passed through [_winAnsi] on the way in.** The `pdf`
/// package's standard fonts declare `/WinAnsiEncoding` and encode with
/// `latin1`, and they *throw* on any rune above U+00FF rather than dropping
/// it. Dutch is safe (e-diaeresis is Latin-1) but French vocabulary is not —
/// the ligature in "coeur"'s cousin, U+0153, is one of twenty-seven characters
/// WinAnsi keeps in the 0x80-0x9F block that Latin-1 leaves as controls. Those
/// twenty-seven are mapped rather than replaced, so they render correctly; the
/// rest become a question mark. An export that crashed because a topic title
/// had a dash in it would be the worst possible failure here, since it would
/// only show up on real data.
///
/// **The clock is never read.** [generatedOn] is supplied by the caller for the
/// same reason `MetricsEngine` takes a reference instant: a document that
/// stamped itself from the wall clock could not be tested, and the caller is
/// the layer that already holds a [TimeBuckets] and can say which local day it
/// is. Nothing in this file derives a date from another one.
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../metrics/metric_types.dart';
import '../metrics/reports.dart';
import '../metrics/time_buckets.dart';
import '../metrics/trend_types.dart';

/// Renders [PeriodReport]s as a PDF, one page per report.
///
/// Configured once and reused, because the three things it needs — whose
/// report this is, which day it was made on, how many rows a list may show —
/// are properties of the *export*, not of any one period. A caller offering
/// "day, week and month" from one tap builds one of these and hands it three
/// reports, which is also what keeps the three pages agreeing about the date
/// in their headers.
final class PdfReportExport {
  const PdfReportExport({
    required this.childName,
    required this.generatedOn,
    this.weakSpotLimit = defaultRowLimit,
    this.upcomingLimit = defaultRowLimit,
  });

  /// How many rows a list may show before it says how many it is holding back.
  ///
  /// Eight rather than the dashboard's five. The limit exists for the same
  /// reason it does there — the backfill produces lists nobody reads — but a
  /// sheet of A4 has room a phone does not, and the point of the limit is to
  /// keep a report to one page rather than to fit a viewport. Where it bites,
  /// the section says so in the same words `focus.dart` uses, because a
  /// truncated list that does not admit it is a list a parent will read as
  /// complete.
  static const int defaultRowLimit = 8;

  /// Whose practice this is, printed at the top of every page.
  ///
  /// Supplied by the caller, and it has to be: the child's name never crosses
  /// into this app's event layer. `tool/scrub_fixture.py` strips it from the
  /// fixtures and `ProfileSnapshot` deliberately carries four fields, none of
  /// which is a name — see that type's own doc. So there is nothing here to
  /// read it from, by design, and a document that needs one has to be told.
  final String childName;

  /// The local day this document was made on. See the library doc: the clock
  /// is not read here.
  final CalendarDay generatedOn;

  /// How many weak spots a page lists. See [defaultRowLimit].
  final int weakSpotLimit;

  /// How many upcoming lessons a page lists. See [defaultRowLimit].
  final int upcomingLimit;

  /// The whole document, as bytes ready to be written to a file.
  ///
  /// One page per report in the ordinary case. A page that overruns — a busy
  /// month with a long weak-spot list on a small paper size — flows onto a
  /// second sheet rather than throwing, which is why this uses `MultiPage`
  /// where a fixed `Page` would be a closer reading of "one page per report".
  /// An export that failed because a child had a productive fortnight would be
  /// a worse outcome than a two-sheet report.
  ///
  /// An empty [reports] list still produces a valid document, with a page
  /// saying there was nothing to report. The alternative — a zero-page PDF, or
  /// a thrown error — leaves the caller with a file that will not open and no
  /// way to tell that from a bug.
  Future<Uint8List> render(List<PeriodReport<Object>> reports) async {
    final document = pw.Document(
      title: 'StudyGo practice report',
      author: 'StudyGo Tracker',
      creator: 'StudyGo Tracker',
      subject: _winAnsi(childName),
    );

    if (reports.isEmpty) {
      document.addPage(
        pw.MultiPage(
          pageFormat: _pageFormat,
          margin: _margin,
          footer: (context) => _footer(context, null),
          build: (context) => [
            _nameBlock(),
            _paragraph(
              'No period was selected for this export, so there is nothing '
              'here to report.',
            ),
          ],
        ),
      );
    }

    for (final report in reports) {
      document.addPage(
        pw.MultiPage(
          pageFormat: _pageFormat,
          margin: _margin,
          footer: (context) => _footer(context, report),
          build: (context) => _reportBody(report),
        ),
      );
    }

    return document.save();
  }

  /// The common case, for a caller exporting the period currently on screen.
  Future<Uint8List> renderOne(PeriodReport<Object> report) => render([report]);

  // -------------------------------------------------------------------------
  // Page assembly.
  // -------------------------------------------------------------------------

  static const PdfPageFormat _pageFormat = PdfPageFormat.a4;
  static const pw.EdgeInsets _margin = pw.EdgeInsets.all(32);

  List<pw.Widget> _reportBody(PeriodReport<Object> report) => [
    _nameBlock(),
    _text(
      '${_periodTitle(report.period)}, '
      '${_dayRange(report.firstDay, report.lastDay)}',
      style: _subtitleStyle,
    ),
    pw.SizedBox(height: 3),
    _text(
      'Generated on ${_longDay(generatedOn)}.',
      style: _mutedStyle,
    ),
    ..._reachNotes(report),
    _rule(),
    ..._practiceSection(report),
    _rule(),
    ..._streakSection(report),
    _rule(),
    ..._subjectSection(report),
    _rule(),
    ..._trendSection(report),
    _rule(),
    ..._weakSpotSection(report),
    _rule(),
    ..._upcomingSection(report),
  ];

  pw.Widget _nameBlock() => _text(childName, style: _nameStyle);

  pw.Widget _footer(pw.Context context, PeriodReport<Object>? report) {
    final where = report == null
        ? childName
        : '$childName - ${_dayRange(report.firstDay, report.lastDay)}';
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 12),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          _text(where, style: _footerStyle),
          _text('Page ${context.pageNumber}', style: _footerStyle),
        ],
      ),
    );
  }

  /// What the figures below can and cannot be read as.
  ///
  /// Four states, and every one of them changes what a zero on this page
  /// means, which is why they sit above the figures rather than in a footnote.
  /// The order is the order in which each makes the next irrelevant: with no
  /// record at all the horizon does not matter, and a period that has not
  /// finished is already not fully observed, so [PeriodReport.fullyObserved]
  /// is only worth mentioning for a period that is over.
  List<pw.Widget> _reachNotes(PeriodReport<Object> report) {
    final period = report.period.label;

    if (report.recordStartsOn == null) {
      return [
        _paragraph(
          'Nothing has been synced from StudyGo yet, so this page reports '
          'what this app has seen, which is nothing. It is not a statement '
          'about practice.',
        ),
      ];
    }

    switch (report.horizon) {
      case ReportHorizon.future:
        return [
          _paragraph(
            'This $period has not started yet. Every figure below is zero '
            'because nothing has had the chance to happen.',
          ),
        ];
      case ReportHorizon.inProgress:
        return [
          _paragraph(
            'This $period is not over. The figures below are a running count '
            'as at ${_longDay(report.referenceDay)}, not a final one.',
          ),
        ];
      case ReportHorizon.past:
        if (report.fullyObserved) return const [];
        return [
          _paragraph(
            'This app has no record reaching back to the start of this '
            '$period, so the figures below are a floor rather than a count: '
            'the record begins on ${_longDay(report.recordStartsOn!)}.',
          ),
        ];
    }
  }

  // -------------------------------------------------------------------------
  // Sections.
  // -------------------------------------------------------------------------

  /// Did he practise, and the figures the dashboard leads with.
  List<pw.Widget> _practiceSection(PeriodReport<Object> report) {
    final summary = report.summary;
    return [
      _sectionTitle('Practice'),
      _text(_practiceHeadline(report), style: _headlineStyle),
      pw.SizedBox(height: 6),
      _figure('Time practised', _minutesPhrase(summary.timeSpent)),
      _figure('Exercises finished', _plural(summary.attemptCount, 'exercise')),
      _figure(
        'Questions attempted',
        _plural(summary.questionsAttempted, 'question'),
      ),
      // The unresolved count is normally zero and normally silent. When it is
      // not, correct plus incorrect does not reach the total and a reader
      // checking the arithmetic finds a hole.
      // `PeriodSummary.questionsUnresolved` exists so the hole has a name;
      // printing it beside the two it sits between is the other half of that.
      _figure(
        'Of those',
        '${summary.questionsCorrect} right, '
            '${summary.questionsIncorrect} wrong'
            '${summary.questionsUnresolved == 0 ? '' : ', '
                '${summary.questionsUnresolved} neither right nor wrong'}',
      ),
      _figure('Accuracy', _accuracyPhrase(summary.accuracy)),
      _figure('Topics practised', '${summary.topicsPractised}'),
      // "Touched", never "finished". An attempt proves a chapter was worked
      // on and says nothing about whether it is done — see
      // `PeriodSummary.chaptersTouched`, which asks in as many words not to be
      // relabelled.
      _figure('Chapters touched', '${summary.chaptersTouched}'),
      pw.SizedBox(height: 6),
      ..._comparison(report),
    ];
  }

  /// The period before this one, or why there is nothing to compare with.
  List<pw.Widget> _comparison(PeriodReport<Object> report) {
    final comparison = report.comparison;
    final range = _dayRange(
      comparison.previousFirstDay,
      comparison.previousLastDay,
    );

    switch (comparison) {
      case NoBaseline(:final gap):
        return [_paragraph(_noBaselineReason(gap, range))];
      case PeriodChange(:final previous, :final current):
        return [
          _text('Compared with $range', style: _subheadStyle),
          pw.SizedBox(height: 4),
          _figure(
            'Time practised',
            '${_minutesPhrase(current.timeSpent)}, '
            '${_comparisonPhrase(
              now: current.timeSpent.inMinutes,
              before: previous.timeSpent.inMinutes,
              beforePhrase: _minutesPhrase(previous.timeSpent),
            )}',
          ),
          _figure(
            'Questions attempted',
            '${_plural(current.questionsAttempted, 'question')}, '
            '${_comparisonPhrase(
              now: current.questionsAttempted,
              before: previous.questionsAttempted,
              beforePhrase: _plural(
                previous.questionsAttempted,
                'question',
              ),
            )}',
          ),
          _figure(
            'Accuracy',
            '${_accuracyPhrase(current.accuracy)}, against '
            '${_accuracyPhrase(previous.accuracy)}',
          ),
        ];
    }
  }

  /// Both streak numbers, and the reason they differ.
  List<pw.Widget> _streakSection(PeriodReport<Object> report) {
    final streak = report.standing.streak;
    final reported = streak.reported;
    final ours = streak.computed;

    return [
      _sectionTitle('Streak'),
      if (reported == null)
        _text(
          "StudyGo's own count has not been synced.",
          style: _headlineStyle,
        )
      else ...[
        _text(
          reported.days == 0
              ? "StudyGo counts no streak."
              : "StudyGo counts ${_plural(reported.days, 'day')}.",
          style: _headlineStyle,
        ),
        pw.SizedBox(height: 3),
        // When the snapshot was taken, not how old it is.
        // `ReportedStreak.observedAt` exists so this line can be written at
        // all — thirteen heard last Tuesday is not thirteen today — and on a
        // page that may be read in April a stamp survives where "3 hours ago"
        // does not.
        _text(
          "StudyGo's count, from a snapshot taken "
          '${_instant(reported.observedAt)}.',
          style: _mutedStyle,
        ),
        if (!reported.isActive)
          _paragraph(
            'StudyGo reports this streak as lapsed, so it is a number about '
            'the past.',
          ),
      ],
      pw.SizedBox(height: 6),
      _text(
        ours.days == 0
            ? 'No run in the exercises this app can see.'
            : "${_plural(ours.days, 'day')} in the exercises this app "
                  'can see.',
        style: _subheadStyle,
      ),
      if (ours.lastPractisedDay != null)
        _text(
          'Last practised on ${_longDay(ours.lastPractisedDay!)}.',
          style: _mutedStyle,
        ),
      _paragraph(_divergenceSentence(streak)),
    ];
  }

  /// Accuracy per subject within the period being reported on.
  List<pw.Widget> _subjectSection(PeriodReport<Object> report) {
    final subjects = report.subjects;
    return [
      _sectionTitle('Accuracy by subject, in this period'),
      if (subjects.isEmpty)
        _paragraph('No subject has practice on record in this period.')
      else
        for (final subject in subjects)
          _figure(
            subject.subjectName,
            '${_accuracyPhrase(subject.accuracy)} of '
            '${_plural(subject.questionsAttempted, 'question')}, over '
            '${_plural(subject.attemptCount, 'exercise')}',
          ),
    ];
  }

  /// Whether he is getting better — a rolling window, not this period.
  ///
  /// Scoped differently from the section above it, and the heading says so.
  /// [StandingMetrics.accuracyTrends] is measured from the report's reference
  /// day whatever period the page is about, which is the whole reason
  /// `reports.dart` keeps these on a separate type; a heading that read
  /// "this week" over them would be a lie about what the number means.
  ///
  /// [TrendNotEnoughData] keeps its row rather than being filtered out, for
  /// the reason `trends.dart` gives: dropping the subject would leave a reader
  /// unable to tell "no trend" from "bad trend", and the absence reads as
  /// nothing to worry about.
  List<pw.Widget> _trendSection(PeriodReport<Object> report) {
    final trends = report.standing.accuracyTrends;
    if (trends.isEmpty) {
      return [
        _sectionTitle('Accuracy trend'),
        _paragraph('No subject has any practice on record yet.'),
      ];
    }

    final window = trends.first.window;
    return [
      _sectionTitle('Accuracy trend'),
      _text(
        '${trends.first.windowDays} days to '
        '${_longDay(window.recentEnd)}, against the '
        '${trends.first.windowDays} before. Measured from the day this '
        'report was taken, not from the period above.',
        style: _mutedStyle,
      ),
      pw.SizedBox(height: 4),
      for (final trend in trends)
        _entry(
          title: trend.subjectName,
          lines: [
            _trendHeadline(trend),
            ?_trendDetail(trend),
          ],
        ),
    ];
  }

  /// Topics with recent wrong or skipped answers, in layer 5's order.
  ///
  /// Rendered front to back exactly as given. `MetricsEngine.weakSpots` ranks
  /// by a damped, recency-decayed error rate whose argument runs to most of a
  /// page in `trend_types.dart`; a sort here would silently overrule it, so
  /// there is not one. Truncation is the only thing this file does to a list,
  /// and it says when it has.
  List<pw.Widget> _weakSpotSection(PeriodReport<Object> report) {
    final spots = report.standing.weakSpots;

    return [
      _sectionTitle('Weak spots'),
      _text(
        'Topics with wrong or skipped answers, most recent and most '
        'frequent first.',
        style: _mutedStyle,
      ),
      pw.SizedBox(height: 4),
      if (spots.isEmpty)
        _paragraph(
          'Nothing flagged. No topic has a wrong or skipped answer on record '
          'that a later clean attempt has not already cleared.',
        )
      else ...[
        for (final spot in spots.take(weakSpotLimit))
          _entry(
            title: spot.topicTitle,
            lines: [
              '${spot.subjectName} - ${_evidence(spot)}',
              _history(spot),
              // "also", because layer 5 never lists a topic on this flag
              // alone. The flag broke a near-tie in StudyGo's favour; it did
              // not put the row here.
              if (spot.flaggedDifficult)
                'StudyGo also marks this topic as difficult.',
            ],
          ),
        if (spots.length > weakSpotLimit)
          _text(
            'Showing the $weakSpotLimit highest-ranked of ${spots.length}.',
            style: _mutedStyle,
          ),
      ],
    ];
  }

  /// Lessons after the report's reference instant, soonest first.
  List<pw.Widget> _upcomingSection(PeriodReport<Object> report) {
    final lessons = report.standing.upcoming;

    return [
      _sectionTitle('Upcoming lessons'),
      _text(
        'What StudyGo had on the calendar when this report was taken.',
        style: _mutedStyle,
      ),
      pw.SizedBox(height: 4),
      if (lessons.isEmpty)
        _paragraph(
          'No lessons scheduled. The last sync found nothing booked or '
          'recommended after that point.',
        )
      else ...[
        for (final lesson in lessons.take(upcomingLimit))
          _entry(
            title: lesson.title,
            lines: [
              '${lesson.subjectName} - ${_when(lesson)}',
              // A recommendation with a time on it but no booking behind it.
              // Worth separating from a booked lesson, because only one of the
              // two is something the child has committed to.
              if (!lesson.isPlanned) 'Recommended by StudyGo, not booked.',
              // A gap the app knows it has, named rather than hidden: StudyGo
              // says the series has more occurrences and does not say when.
              if (lesson.hasUnlistedOccurrences)
                'StudyGo counts ${lesson.upcomingCount} upcoming in this '
                    'series; only this one has a time.',
            ],
          ),
        if (lessons.length > upcomingLimit)
          _text(
            'Showing the $upcomingLimit soonest of ${lessons.length}.',
            style: _mutedStyle,
          ),
      ],
    ];
  }

  // -------------------------------------------------------------------------
  // Building blocks. Every string on the page goes through [_text], which is
  // the single point where [_winAnsi] is applied.
  // -------------------------------------------------------------------------

  static const pw.TextStyle _nameStyle = pw.TextStyle(
    fontSize: 20,
    fontWeight: pw.FontWeight.bold,
  );
  static const pw.TextStyle _subtitleStyle = pw.TextStyle(fontSize: 12);
  static const pw.TextStyle _labelStyle = pw.TextStyle(
    fontSize: 8,
    fontWeight: pw.FontWeight.bold,
    letterSpacing: 1.2,
    color: PdfColors.grey700,
  );
  static const pw.TextStyle _headlineStyle = pw.TextStyle(
    fontSize: 12,
    fontWeight: pw.FontWeight.bold,
  );
  static const pw.TextStyle _subheadStyle = pw.TextStyle(
    fontSize: 10,
    fontWeight: pw.FontWeight.bold,
  );
  static const pw.TextStyle _bodyStyle = pw.TextStyle(fontSize: 9);
  static const pw.TextStyle _mutedStyle = pw.TextStyle(
    fontSize: 8.5,
    color: PdfColors.grey700,
  );
  static const pw.TextStyle _footerStyle = pw.TextStyle(
    fontSize: 8,
    color: PdfColors.grey700,
  );

  /// The only way a string reaches the page. See the library doc on [_winAnsi].
  pw.Widget _text(String text, {required pw.TextStyle style}) =>
      pw.Text(_winAnsi(text), style: style);

  pw.Widget _paragraph(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 4),
    child: _text(text, style: _mutedStyle),
  );

  pw.Widget _sectionTitle(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 4),
    child: _text(text.toUpperCase(), style: _labelStyle),
  );

  /// A label and its value, on one line.
  pw.Widget _figure(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 2),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 150,
          child: _text(label, style: _mutedStyle),
        ),
        pw.Expanded(child: _text(value, style: _bodyStyle)),
      ],
    ),
  );

  /// A titled row with its evidence beneath it.
  ///
  /// The evidence is not decoration. A topic title on its own is not something
  /// a parent can act on — `focus.dart` makes the argument at length — and on
  /// a page that may be read by a teacher it is also the honesty check on the
  /// ranking: a row whose evidence reads thinly is a row that can be dismissed.
  pw.Widget _entry({required String title, required List<String> lines}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 6),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            _text(title, style: _subheadStyle),
            for (final line in lines) ...[
              pw.SizedBox(height: 2),
              _text(line, style: _bodyStyle),
            ],
          ],
        ),
      );

  pw.Widget _rule() => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 7),
    child: pw.Divider(height: 1, thickness: 0.5, color: PdfColors.grey400),
  );
}

// ---------------------------------------------------------------------------
// Copy. Pure functions over values layer 5 already computed. Unit conversion
// and spelling only; see the library doc for the line between that and the
// arithmetic that is barred here.
// ---------------------------------------------------------------------------

/// Did he practise, in one sentence.
///
/// One line per period rather than one line with the period's name
/// interpolated, because "No practice in this day" is not English and the
/// screen's own phrasing — `header.dart` writes "Practised today" and "No
/// practice today" — is the shape to hold. The two branches are deliberately
/// the same length and the same grammar: a page that visibly changes register
/// on a bad week is a page that has started arguing.
String _practiceHeadline(PeriodReport<Object> report) =>
    switch (report.period) {
      ReportPeriod.day => report.practised
          ? 'Practised on this day.'
          : 'No practice on this day.',
      ReportPeriod.week => report.practised
          ? 'Practised in this week.'
          : 'No practice in this week.',
      ReportPeriod.month => report.practised
          ? 'Practised in this month.'
          : 'No practice in this month.',
    };

/// "Daily report", "Weekly report", "Monthly report".
///
/// `ReportPeriod.label` is a debug word ("day") and says so; this is the
/// document's own heading, which needs to read as a title.
String _periodTitle(ReportPeriod period) => switch (period) {
  ReportPeriod.day => 'Daily report',
  ReportPeriod.week => 'Weekly report',
  ReportPeriod.month => 'Monthly report',
};

/// "23 August 2026". Always with the year — see the library doc.
String _longDay(CalendarDay day) =>
    '${day.day} ${_monthNames[day.month - 1]} ${day.year}';

/// "23 Aug 2026", "17-23 Aug 2026", "29 Dec 2025 - 4 Jan 2026".
///
/// Inclusive at both ends, as every day pair in `reports.dart` is. The year is
/// printed once when both ends share it and twice when they do not, and it is
/// never dropped: a document read next April has no context to supply it from.
String _dayRange(CalendarDay first, CalendarDay last) {
  if (first == last) return _shortDay(first);
  if (first.year != last.year) {
    return '${_shortDay(first)} - ${_shortDay(last)}';
  }
  if (first.month == last.month) return '${first.day}-${_shortDay(last)}';
  return '${first.day} ${_monthNames3[first.month - 1]} - ${_shortDay(last)}';
}

String _shortDay(CalendarDay day) =>
    '${day.day} ${_monthNames3[day.month - 1]} ${day.year}';

/// An instant, as an ISO 8601 string.
///
/// Deliberately not prose. `StudyGoEvent.observedAt` may arrive UTC from a
/// parser or local from the database — the type does not say which — so any
/// attempt to write it as a wall-clock time in words would be guessing at a
/// zone. ISO 8601 carries its own offset and is the honest rendering of a
/// value whose zone this layer cannot establish.
String _instant(DateTime instant) => instant.toIso8601String();

/// "34 minutes", "1 minute", "under a minute", "no time at all".
///
/// Never rounds a real session down to "0 minutes". `metric_types.dart` keeps
/// `PeriodSummary.timeSpent` exact to the second for exactly this reason, and
/// throwing that away at the last step would print a finished 248-second
/// exercise as a zero.
String _minutesPhrase(Duration spent) {
  if (spent <= Duration.zero) return 'no time at all';
  if (spent.inMinutes == 0) return 'under a minute';
  return _plural(spent.inMinutes, 'minute');
}

/// "67%", or a sentence when there is no accuracy to print.
///
/// Null is not zero and the difference is the whole reason
/// `PeriodSummary.accuracy` is nullable: a period with no questions in it did
/// not score 0%, and "0% accuracy" is a statement about a child that a parent
/// would act on. A dash would be read as zero by half the people who saw it.
String _accuracyPhrase(double? accuracy) => accuracy == null
    ? 'not measured, no questions answered'
    : _percent(accuracy);

/// A fraction as whole percent. Display rounding, which `metric_types.dart`
/// and `trend_types.dart` both decline to do and leave to this layer.
String _percent(double fraction) => '${(fraction * 100).round()}%';

/// "1 question" / "12 questions". English only; the app has no locale yet and
/// inventing one here would be a decision made in the wrong file.
String _plural(int count, String noun) =>
    count == 1 ? '1 $noun' : '$count ${noun}s';

/// "up from 34 minutes", "the same as 34 minutes".
///
/// [now] and [before] are the values *as they will be printed*, not the exact
/// ones. Choosing the word from the rounded figures is what stops a page
/// reading "18 minutes, up from 18 minutes" when the underlying seconds
/// differ by four. This mirrors `trends.dart`, which made the same choice for
/// the same reason.
String _comparisonPhrase({
  required int now,
  required int before,
  required String beforePhrase,
}) {
  if (now > before) return 'up from $beforePhrase';
  if (now < before) return 'down from $beforePhrase';
  return 'the same as $beforePhrase';
}

/// Why there is no comparison, in the parent's terms rather than the type's.
///
/// One sentence per [BaselineGap], because the three invite different actions:
/// press Sync, come back later, or accept that the app was not watching yet.
String _noBaselineReason(BaselineGap gap, String previousRange) =>
    switch (gap) {
      BaselineGap.noRecord =>
        'Nothing has been synced yet, so there is nothing to compare with.',
      BaselineGap.stillRunning =>
        '$previousRange has not happened yet, so there is nothing to '
            'compare with.',
      BaselineGap.recordBeginsLater =>
        'This app has no record reaching back to $previousRange, so there is '
            'nothing to compare with.',
    };

/// One sentence explaining the gap between the two streak numbers.
///
/// Four cases, four sentences, because the difference is not symmetric.
/// StudyGo counting more than this app is the ordinary state of affairs and
/// needs saying so; this app counting more cannot happen through practice and
/// needs saying so differently. See [StreakDivergence].
String _divergenceSentence(StreakStatus streak) => switch (streak.divergence) {
  StreakDivergence.unknown =>
    "StudyGo's own count has not been synced, so there is nothing to compare "
        'this with.',
  StreakDivergence.agree =>
    streak.computed.days == 0
        ? 'StudyGo agrees there is no run going.'
        : "StudyGo's count agrees with this one.",
  // difference is non-null and positive in this case by construction.
  StreakDivergence.unseenActivity =>
    'The ${_plural(streak.difference!, 'day')} of difference is practice '
        'outside exercises - word lists, live battles - which this app '
        'cannot see.',
  StreakDivergence.unexplained =>
    'This app counts more days than StudyGo does, which practice it cannot '
        "see does not explain. StudyGo's count may be out of date, or their "
        'day may end at a different hour.',
};

/// "Tomorrow, 27 August 2026" - the relative phrase and the date together.
///
/// Both, not either. The relative phrase is what a parent plans around and the
/// date is what they check against a calendar. [UpcomingLesson.daysUntil] is
/// layer 5's count of whole local days and is read, not recomputed; zero means
/// later on the day the report was taken, and the `<= 0` guard covers a
/// document read after its own reference instant has been overtaken, where
/// naming only the date is the least misleading thing to do.
String _when(UpcomingLesson lesson) {
  final date = _longDay(lesson.startsOn);
  final days = lesson.daysUntil;
  if (days <= 0) return date;
  if (days == 1) return 'the next day, $date';
  return 'in $days days, $date';
}

/// What was got wrong on a weak spot, in the units the child was asked in.
///
/// Wrong and skipped stay apart. `TopicWeakSpot.skippedWeight` is a paragraph
/// on why "did not try" is weaker evidence than "got it wrong", and a line
/// that added them would throw that away at the last possible moment. The
/// denominator is [TopicWeakSpot.questionsSeen] in both clauses, so the two
/// are comparable rather than two rates against different bases.
///
/// The last branch cannot be reached through `MetricsEngine.weakSpots`, which
/// drops any topic with no misses. It is written out anyway: a row that
/// silently rendered no evidence would be a row that looked like an
/// accusation, and on a page that may go to a school that matters more than
/// it does on a screen.
String _evidence(TopicWeakSpot spot) {
  final seen = _plural(spot.questionsSeen, 'question');
  if (spot.questionsWrong > 0 && spot.questionsSkipped > 0) {
    return '${spot.questionsWrong} of $seen wrong, '
        '${spot.questionsSkipped} skipped';
  }
  if (spot.questionsWrong > 0) return '${spot.questionsWrong} of $seen wrong';
  if (spot.questionsSkipped > 0) {
    return '${spot.questionsSkipped} of $seen skipped';
  }
  return '$seen on record, none wrong or skipped';
}

/// When the misses were, and whether he has been back since.
///
/// Two dates rather than one because they answer different questions.
/// `lastStruggledOn` is what the ranking decayed; `lastPractisedOn` being
/// later means he was asked again and the topic still did not clear. Saying
/// only the first would let a reader think he has not looked at it since.
String _history(TopicWeakSpot spot) {
  final missed = 'Last missed a question on ${_longDay(spot.lastStruggledOn)}';
  if (spot.lastPractisedOn.compareTo(spot.lastStruggledOn) <= 0) {
    return '$missed.';
  }
  return '$missed, practised again on ${_longDay(spot.lastPractisedOn)}.';
}

/// What a subject's trend row says, one sentence per case of [SubjectTrend].
String _trendHeadline(SubjectTrend trend) => switch (trend) {
  TrendComparison() =>
    '${_sampleSentence(trend.recent)}, '
        '${switch (trend.direction) {
          TrendDirection.improving => 'up from',
          TrendDirection.declining => 'down from',
          // Not "the same as". `TrendComparison.direction` answers steady when
          // the move is inside the noise band its own sample sizes imply,
          // which is a statement about how much evidence there is and not a
          // claim that nothing moved.
          TrendDirection.steady => 'against',
        }} '
        '${_sampleSentence(trend.previous)}',
  TrendBaseline() =>
    '${_percent(trend.accuracy)} of '
        '${_plural(trend.recent.questionsAttempted, 'question')}',
  // There is no accuracy on this type to print instead, by design.
  TrendNotEnoughData() => 'Not enough practice to say.',
};

/// The muted second line of a trend row, or null when the headline says
/// everything.
String? _trendDetail(SubjectTrend trend) => switch (trend) {
  TrendComparison(direction: TrendDirection.steady) =>
    'No clear direction at this much practice.',
  TrendComparison() => null,
  TrendBaseline() =>
    trend.noPreviousPractice
        ? 'No practice at all in the stretch before to compare with.'
        : 'Too little practice in the stretch before to compare with.',
  // Counts only - never a percentage, and never the minimums the engine was
  // called with, which the trend does not carry and this file must not guess.
  TrendNotEnoughData() =>
    trend.noRecentPractice
        ? 'No practice in the ${trend.windowDays} days to '
              '${_longDay(trend.window.recentEnd)}.'
        : '${_plural(trend.recent.attemptCount, 'attempt')} over '
              '${_plural(trend.recent.questionsAttempted, 'question')} '
              'in the ${trend.windowDays} days to '
              '${_longDay(trend.window.recentEnd)}.',
};

/// "68% of 25 questions", for one stretch of a trend.
String _sampleSentence(TrendSample sample) {
  final accuracy = sample.accuracy;
  if (accuracy == null) return 'no questions attempted';
  return '${_percent(accuracy)} of '
      '${_plural(sample.questionsAttempted, 'question')}';
}

const List<String> _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const List<String> _monthNames3 = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Every text run in this document goes through here.
///
/// The `pdf` package's standard fonts declare `/WinAnsiEncoding` and write
/// their bytes with `latin1`, and `PdfType1Font.isRuneSupported` — the guard the
/// layout engine consults — answers false for anything above U+00FF and
/// *throws* rather than substituting. So a single character outside Latin-1 in
/// a StudyGo topic title would abort the whole export, and it would only do it
/// on real data: the failure mode is a parent pressing Export and getting an
/// error the app has never seen in a test.
///
/// The 0x80-0x9F block is the interesting part. Latin-1 leaves it as control
/// codes; WinAnsi fills it with the typographic characters that actually turn
/// up in text — curly quotes, the en and em dashes, the ellipsis, the euro
/// sign, and the oe ligature that French vocabulary needs. Those are mapped to
/// their WinAnsi code points rather than replaced, so they render as
/// themselves. Anything else outside the encoding becomes a question mark,
/// which is visibly a substitution rather than a silent deletion, and control
/// characters become spaces so that a stray newline in a title cannot break a
/// line in the middle of a row.
///
/// Applied once, at the single point where a string becomes a widget, so there
/// is no call site that can forget it.
String _winAnsi(String text) {
  final out = StringBuffer();
  for (final rune in text.runes) {
    if ((rune >= 0x20 && rune < 0x7F) || (rune >= 0xA0 && rune <= 0xFF)) {
      out.writeCharCode(rune);
      continue;
    }
    final mapped = _winAnsiHighBlock[rune];
    if (mapped != null) {
      out.writeCharCode(mapped);
      continue;
    }
    out.write(rune < 0x20 || rune == 0x7F ? ' ' : '?');
  }
  return out.toString();
}

/// The whole of WinAnsi's 0x80-0x9F block, by the Unicode code point each
/// entry stands for. Twenty-seven entries; 0x81, 0x8D, 0x8F and 0x90 are
/// undefined in the encoding and so have none.
const Map<int, int> _winAnsiHighBlock = {
  0x20AC: 0x80, // euro sign
  0x201A: 0x82, // single low-9 quotation mark
  0x0192: 0x83, // latin small letter f with hook
  0x201E: 0x84, // double low-9 quotation mark
  0x2026: 0x85, // horizontal ellipsis
  0x2020: 0x86, // dagger
  0x2021: 0x87, // double dagger
  0x02C6: 0x88, // modifier letter circumflex accent
  0x2030: 0x89, // per mille sign
  0x0160: 0x8A, // latin capital letter s with caron
  0x2039: 0x8B, // single left-pointing angle quotation mark
  0x0152: 0x8C, // latin capital ligature oe
  0x017D: 0x8E, // latin capital letter z with caron
  0x2018: 0x91, // left single quotation mark
  0x2019: 0x92, // right single quotation mark
  0x201C: 0x93, // left double quotation mark
  0x201D: 0x94, // right double quotation mark
  0x2022: 0x95, // bullet
  0x2013: 0x96, // en dash
  0x2014: 0x97, // em dash
  0x02DC: 0x98, // small tilde
  0x2122: 0x99, // trade mark sign
  0x0161: 0x9A, // latin small letter s with caron
  0x203A: 0x9B, // single right-pointing angle quotation mark
  0x0153: 0x9C, // latin small ligature oe
  0x017E: 0x9E, // latin small letter z with caron
  0x0178: 0x9F, // latin capital letter y with diaeresis
};
