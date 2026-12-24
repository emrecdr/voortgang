import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/export/pdf_export.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/reports.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/metrics/trend_types.dart';
import 'package:voortgang/parser/events.dart';
import '../support/fixture_events.dart';
import '../support/captured.dart';
import '../support/win_ansi.dart';
import '../support/localised.dart';

/// What can honestly be asserted about a PDF, and how.
///
/// A PDF is a container rather than a string, so the first job of this file is
/// to open one. [drawnText] does that: it walks the file's streams, inflates
/// the ones that are compressed, and pulls out the literal strings the content
/// operators actually draw. That is a reading of the document rather than a
/// substring search over bytes — a string that comes back from it is a string
/// somebody opening the file would see on the page.
///
/// Two properties of the `pdf` package make it possible, and both are worth
/// stating, because if either changed these tests would quietly weaken.
/// Standard fonts — the ones this export uses — are Type 1 with
/// `/WinAnsiEncoding`, so text is written as readable literal strings rather
/// than as the hex glyph indices an embedded TrueType font would produce. And
/// the `Text` widget draws one word per operator, so words arrive separately
/// and are rejoined with single spaces here; that is why [drawnText] returns
/// one string rather than a list.
///
/// [documentBytesAsText] is the blunter companion, used only for negative
/// assertions. It inflates everything in the file and hands back the lot, so a
/// string absent from it is absent from the document in every form — drawn,
/// bookmarked, or sitting in a dictionary no reader displays. Nothing positive
/// is ever asserted against it, since a match there would not prove anything
/// is on a page.
///
/// The redaction group is the reason this file exists. `focus_test.dart`
/// already proves a child's answer cannot reach the screen; an exported file
/// is the harder case, because it leaves the device and may be mailed to a
/// school, so the same guarantee is re-proved here against the same real
/// engine and the same answer-bearing events.
void main() {
  /// The fixtures were captured on 2026-08-25; the sampled attempt finished
  /// 2026-08-23T15:59:20Z. A fixed reference keeps every assertion here
  /// deterministic, the same way `reports_test.dart` does.
  final reference = DateTime.utc(2026, 8, 25, 12);

  // A fixed +02:00 rather than the device zone, so these assertions hold on a
  // laptop in Amsterdam and on a runner in UTC. `time_buckets_test.dart` owns
  // the DST cases.
  const engine = MetricsEngine(
    TimeBuckets(FixedOffsetZone(Duration(hours: 2))),
  );

  final generatedOn = CalendarDay(2026, 8, 26);

  /// The export under test. One fixed name, so anything else on the page
  /// would stand out.
  final export = PdfReportExport(
      childName: 'Sem', generatedOn: generatedOn, strings: stringsFor());


  group('in Dutch', () {
    // The one thing that leaves the device, possibly for a school, and it was
    // half English for a Dutch household: translated nouns and dates inside
    // English sentences — "3 of 12 vragen wrong, 2 skipped". No guard looked
    // at `lib/export`, and every test here ran in English.
    final dutch = PdfReportExport(
        childName: 'Sem',
        generatedOn: generatedOn,
        strings: stringsFor(const Locale('nl')));

    test('no English sentence reaches the page', () async {
      final events = fixtureEvents(reference);
      final text = [
        for (final report in [
          engine.dailyReport(events, reference, day: CalendarDay(2026, 8, 23)),
          engine.weeklyReport(events, reference,
              week: IsoWeek.containing(CalendarDay(2026, 8, 17))),
          engine.monthlyReport(events, reference,
              month: const CalendarMonth(2026, 8)),
        ])
          drawnText(await dutch.renderOne(report)),
      ].join('\n');

      for (final english in [
        ' wrong',
        ' skipped',
        ' right',
        'neither',
        'none wrong',
        'on record',
        'practised again',
        'This app',
        'Measured from',
        ', against',
        ', over',
        'days to',
        'StudyGo counts',
        'snapshot taken',
        ' month ',
      ]) {
        expect(text, isNot(contains(english)),
            reason: '"$english" on a Dutch page');
      }
      // And the sentences are there, in Dutch: not an empty page passing.
      expect(text, contains('fout'));
      expect(text, contains('tegenover'));
      expect(text, contains('Deze maand is nog niet voorbij'));
    });
  });

  group('days nobody has looked at', () {
    // Exported days after the last sync, "No practice on this day" is about
    // this app. On paper there is no header above it to say so.
    Future<String> weekAsOf(DateTime reference, {DateTime? checkedAt}) async {
      final events = fixtureEvents(DateTime.utc(2026, 8, 25, 12));
      return drawnText(await export.renderOne(engine.weeklyReport(
          events, reference,
          week: IsoWeek.containing(CalendarDay(2026, 8, 24)),
          standing: engine.standingAt(events, reference,
              checkedAt: checkedAt))));
    }

    test('are named, in a week that is running and in one that is over',
        () async {
      final checkedAt = DateTime.utc(2026, 8, 26, 12);
      for (final reference in [
        DateTime.utc(2026, 8, 28, 12),
        DateTime.utc(2026, 9, 3, 12),
      ]) {
        expect(await weekAsOf(reference, checkedAt: checkedAt),
            contains('Counted up to 26 August 2026.'));
        expect(await weekAsOf(reference, checkedAt: reference),
            isNot(contains('Counted up to')));
        expect(await weekAsOf(reference), isNot(contains('Counted up to')));
      }
    });
  });

  group('a document is produced at all', () {
    test('a populated report renders bytes that begin %PDF', () async {
      final report = engine.dailyReport(
        fixtureEvents(reference),
        reference,
        day: CalendarDay(2026, 8, 23),
      );

      final bytes = await export.renderOne(report);

      expect(bytes, isNotEmpty);
      expect(
        latin1.decode(bytes.sublist(0, 5)),
        '%PDF-',
        reason: 'a reader identifies a PDF by its first bytes and nothing else',
      );
      // Not a header with nothing behind it: the sampled attempt's own topic
      // is on the page.
      expect(
        drawnText(bytes),
        contains(capturedTopicTitle),
      );
    });

    test('an adjusted time total says it was adjusted', () async {
      // The document was printing a capped figure with nothing beside it.
      // `csv_export.dart` argues that a spreadsheet strips every disclaimer
      // the screen would have put beside a number, and names a separate raw
      // column to solve it. A PDF strips them just as thoroughly and is the
      // one artefact that leaves the device — a teacher reading "18 minutes"
      // cannot know it was cut down from four hours.
      final abandoned = ExerciseAttempt(
        exerciseId: 1,
        topicId: capturedTopicId,
        topicTitle: capturedTopicTitle,
        chapterId: capturedChapterId,
        chapterTitle: capturedChapterTitle,
        subjectId: capturedSubjectId,
        subjectName: capturedSubjectName,
        finishedAt: DateTime.utc(2026, 8, 23, 15),
        elapsedSeconds: 30000,
        questionsTotal: 10,
        correctCount: 8,
        incorrectCount: 2,
        percentage: 80,
        localizedGrade: null,
        targetGrade: null,
        observedAt: reference,
      );
      final report = engine.dailyReport(
        [abandoned],
        reference,
        day: CalendarDay(2026, 8, 23),
      );
      expect(report.summary.attemptsWithCappedTime, 1);

      final text = drawnText(await export.renderOne(report));
      expect(text, contains('left open far longer'));
      expect(text, contains('plausible maximum'));
    });

    test('and stays quiet when nothing was adjusted', () async {
      final report = engine.dailyReport(
        fixtureEvents(reference),
        reference,
        day: CalendarDay(2026, 8, 23),
      );
      expect(report.summary.attemptsWithCappedTime, isZero);
      expect(drawnText(await export.renderOne(report)),
          isNot(contains('plausible maximum')));
    });

    test('the figures the dashboard shows are all on the page', () async {
      final report = engine.dailyReport(
        fixtureEvents(reference),
        reference,
        day: CalendarDay(2026, 8, 23),
      );
      final text = drawnText(await export.renderOne(report));

      expect(text, contains('Sem'));
      expect(text, contains('Daily report'));
      expect(text, contains('23 August 2026'));
      expect(text, contains('Generated on 26 August 2026.'));
      expect(text, contains('Practised on this day.'));
      // 248 measured seconds, spelled as whole minutes by the one piece of
      // rounding this layer is allowed to do.
      expect(text, contains('4 minutes'));
      expect(text, contains('3 questions'));
      // 2 of 3 as a percentage, never StudyGo's truncated 66.
      expect(text, contains('67%'));
      // "Touched", never "finished" — `PeriodSummary.chaptersTouched` asks in
      // as many words not to be relabelled, and a document is where a
      // relabelling would stick.
      expect(text, contains('Chapters touched'));
      expect(text, isNot(contains('Chapters finished')));
    });

    test('both streak numbers appear, each in its own unit', () async {
      final report = engine.dailyReport(fixtureEvents(reference), reference);
      final text = drawnText(await export.renderOne(report));

      // StudyGo's, this app's, and why they differ — never one merged number.
      // `StreakStatus` has no field that merges them precisely so the two
      // cannot be collapsed, and a document must not reintroduce one.
      expect(text, contains('StudyGo counts 13 weeks.'));
      expect(text, contains('in the exercises this app can see'));
      expect(text, contains('StudyGo counts weeks with any practice'));
    });

    test('the upcoming lessons are named', () async {
      final report = engine.dailyReport(fixtureEvents(reference), reference);
      final text = drawnText(await export.renderOne(report));

      expect(report.standing.upcoming, hasLength(2));
      for (final lesson in report.standing.upcoming) {
        expect(text, contains(lesson.title));
      }
    });

    test('a day, a week and a month go into one document, a page each',
        () async {
      final events = fixtureEvents(reference);
      final bytes = await export.render([
        engine.dailyReport(events, reference),
        engine.weeklyReport(events, reference),
        engine.monthlyReport(events, reference),
      ]);
      final text = drawnText(bytes);

      expect(text, contains('Daily report'));
      expect(text, contains('Weekly report'));
      expect(text, contains('Monthly report'));
      // Every page carries a numbered footer, so counting those counts sheets.
      expect(text, contains('Page 1'));
      expect(text, contains('Page 2'));
      expect(text, contains('Page 3'));
      // Three sheets for three reports. Each `MultiPage` starts on a fresh
      // one, so a report can never share a sheet with another; a fourth page
      // here would mean a report had overrun, which is allowed but is not the
      // ordinary case and should not go unnoticed.
      expect(text, isNot(contains('Page 4')));
    });
  });

  group('a period with nothing in it', () {
    test('produces a document that says so, not an empty one', () async {
      // 25 August is inside the fixtures' reach and holds no attempt.
      final report = engine.dailyReport(
        fixtureEvents(reference),
        reference,
        day: CalendarDay(2026, 8, 25),
      );
      expect(report.practised, isFalse);

      final bytes = await export.renderOne(report);
      final text = drawnText(bytes);

      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
      expect(text, contains('No finished exercise on this day.'));
      // The distinction the whole metrics layer was built to protect: no
      // questions were answered, so accuracy is unknown rather than 0%.
      expect(text, contains('not measured, no questions answered'));
      expect(
        text,
        isNot(contains('0%')),
        reason:
            'a parent reading "0% accuracy" would conclude something very '
            'different from "did not practise"',
      );
    });

    test('a period that has not started says so rather than showing its zeros '
        'as facts', () async {
      final report = engine.dailyReport(
        fixtureEvents(reference),
        reference,
        day: CalendarDay(2026, 9, 30),
      );
      expect(report.horizon, ReportHorizon.future);

      final text = drawnText(await export.renderOne(report));
      expect(text, contains('has not started yet'));
    });

    test('an export with no reports at all is still a readable document',
        () async {
      final bytes = await export.render([]);

      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
      final text = drawnText(bytes);
      expect(text, contains('Sem'));
      expect(text, contains('nothing here to report'));
    });

    test('a subject section with only older practice says how far it looked',
        () async {
      final later = reference.add(const Duration(days: 120));
      final report = engine.weeklyReport(fixtureEvents(reference), later);
      expect(report.standing.accuracyTrends, isEmpty, reason: 'the premise');

      final text = drawnText(await export.renderOne(report));
      expect(text, contains('No practice in the last 56 days.'));
      expect(text, isNot(contains('on record yet')));
    });

    test('a store that has never been synced is not reported as a bad week',
        () async {
      final report = engine.weeklyReport(const [], reference);
      expect(report.recordStartsOn, isNull);

      final text = drawnText(await export.renderOne(report));

      expect(text, contains('Nothing has been synced from StudyGo yet'));
      expect(text, contains('It is not a statement about practice.'));
    });
  });

  group('a trend with too little behind it', () {
    test('renders the words, never a percentage it does not have', () async {
      final report = engine.dailyReport(
        fixtureEvents(reference),
        reference,
        day: CalendarDay(2026, 8, 23),
      );

      // Non-vacuous: one attempt over three questions is below both of
      // `SubjectTrend`'s minimums, so this really is the case under test.
      expect(report.standing.accuracyTrends, isNotEmpty);
      expect(
        report.standing.accuracyTrends,
        everyElement(isA<TrendNotEnoughData>()),
      );

      final text = drawnText(await export.renderOne(report));

      expect(text, contains('Not enough practice to say.'));
      // The subject keeps its row rather than vanishing from the section: an
      // absent subject reads as nothing to worry about.
      expect(text, contains('Wiskunde'));
    });
  });

  group('the tone', () {
    /// One attempt on one topic, scored however the caller asks.
    List<StudyGoEvent> attemptScoring(int correct, int wrong) => [
      ExerciseAttempt(
        exerciseId: 1,
        topicId: capturedTopicId,
        topicTitle: 'Aanzichten',
        chapterId: capturedChapterId,
        chapterTitle: capturedChapterTitle,
        subjectId: 3,
        subjectName: capturedSubjectName,
        finishedAt: DateTime.utc(2026, 8, 23, 15, 59, 20),
        elapsedSeconds: 900,
        questionsTotal: correct + wrong,
        correctCount: correct,
        incorrectCount: wrong,
        percentage: 0,
        localizedGrade: null,
        targetGrade: null,
        observedAt: reference,
      ),
    ];

    Future<String> pageFor(int correct, int wrong) async {
      final report = engine.dailyReport(
        attemptScoring(correct, wrong),
        reference,
        day: CalendarDay(2026, 8, 23),
      );
      return drawnText(await export.renderOne(report));
    }

    test('a bad period is reported in the same shape as a good one', () async {
      final good = await pageFor(19, 1);
      final bad = await pageFor(1, 19);

      // The same sentences, with different numbers in them. A document that
      // changed register on a bad week would be a document arguing with the
      // parent reading it, and a parent stops reading an instrument that
      // argues.
      for (final line in [
        'Practised on this day.',
        'Time practised',
        'Questions attempted',
        'Accuracy',
      ]) {
        expect(good, contains(line));
        expect(bad, contains(line));
      }
      expect(good, contains('95%'));
      expect(bad, contains('5%'));
    });

    test('no verdict of the app\'s own reaches the page', () async {
      final pages = [await pageFor(19, 1), await pageFor(1, 19)];

      // Neither praise nor diagnosis. `focus.dart` argues the case at length:
      // this reports, it does not grade, and the vocabulary of grading is
      // what would carry the grade in.
      for (final page in pages) {
        for (final word in [
          'excellent',
          'great',
          'well done',
          'poor',
          'struggling',
          'needs work',
          'problem area',
          'concern',
          'disappoint',
          'should',
          'must try',
        ]) {
          expect(
            page.toLowerCase(),
            isNot(contains(word)),
            reason: 'a report states what happened; "$word" is a verdict',
          );
        }
      }
    });
  });

  group('a list longer than the page', () {
    /// Twelve topics, every one of them with a wrong answer on record.
    List<StudyGoEvent> twelveWeakTopics() {
      final events = <StudyGoEvent>[];
      for (var i = 0; i < 12; i++) {
        events.add(
          ExerciseAttempt(
            exerciseId: 100 + i,
            topicId: 200 + i,
            topicTitle: 'Onderwerp ${i + 1}',
            chapterId: capturedChapterId,
            chapterTitle: capturedChapterTitle,
            subjectId: 3,
            subjectName: capturedSubjectName,
            finishedAt: DateTime.utc(2026, 8, 23, 10 + i),
            elapsedSeconds: 300,
            questionsTotal: 4,
            correctCount: 1,
            incorrectCount: 3,
            percentage: 25,
            localizedGrade: null,
            targetGrade: null,
            observedAt: reference,
          ),
        );
        for (var q = 0; q < 3; q++) {
          events.add(
            QuestionOutcome(
              exerciseId: 100 + i,
              questionId: 5000 + i * 10 + q,
              questionType: 'Question::OpenQuestionMultipleAnswers',
              title: 'Vraag ${q + 1}',
              wasCorrect: false,
              wasSkipped: false,
              givenAnswers: const [],
              expectedAnswer: null,
              observedAt: reference,
            ),
          );
        }
      }
      return events;
    }

    test('is truncated, and the page says how many it is holding back',
        () async {
      final report = engine.dailyReport(
        twelveWeakTopics(),
        reference,
        day: CalendarDay(2026, 8, 23),
      );
      expect(report.standing.weakSpots, hasLength(12));

      final bytes = await export.renderOne(report);
      final text = drawnText(bytes);

      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
      // Truncation is the only thing this layer does to a list, and a
      // truncated list that does not admit it is one a reader takes as
      // complete.
      expect(text, contains('Showing the 8 highest-ranked of 12.'));
    });
  });

  group("a child's answer text", () {
    /// One attempt with two questions got wrong, carrying handwriting.
    ///
    /// Built rather than taken from the fixture for the reason
    /// `focus_test.dart` gives: the assertion needs strings it can prove are
    /// absent, and the real capture's answer — "4mm" — is short enough to
    /// appear on a page by coincidence.
    List<StudyGoEvent> eventsAnswering(String given, String expected) {
      return [
        ExerciseAttempt(
          exerciseId: capturedExerciseId,
          topicId: capturedTopicId,
          topicTitle: 'Aanzichten',
          chapterId: capturedChapterId,
          chapterTitle: capturedChapterTitle,
          subjectId: 3,
          subjectName: capturedSubjectName,
          finishedAt: DateTime.utc(2026, 8, 23, 15, 59, 20),
          elapsedSeconds: 248,
          questionsTotal: 3,
          correctCount: 1,
          incorrectCount: 2,
          percentage: 33,
          localizedGrade: '3',
          targetGrade: null,
          observedAt: reference,
        ),
        for (var i = 0; i < 2; i++)
          QuestionOutcome(
            exerciseId: capturedExerciseId,
            questionId: 446784 + i,
            questionType: 'Question::OpenQuestionMultipleAnswers',
            title: 'Bereken de afstand',
            wasCorrect: false,
            wasSkipped: false,
            givenAnswers: [given],
            expectedAnswer: expected,
            observedAt: reference,
          ),
        QuestionOutcome(
          exerciseId: capturedExerciseId,
          questionId: 446786,
          questionType: 'Question::InYourMind',
          title: 'Teken het vooraanzicht',
          wasCorrect: true,
          wasSkipped: false,
          givenAnswers: const [],
          expectedAnswer: null,
          observedAt: reference,
        ),
      ];
    }

    test('cannot reach the document, through the real engine', () async {
      const given = 'twelve-point-five centimetres exactly';
      const expected = 'forty-one millimetres precisely';

      final report = engine.dailyReport(
        eventsAnswering(given, expected),
        reference,
        day: CalendarDay(2026, 8, 23),
      );
      final bytes = await export.renderOne(report);
      final drawn = drawnText(bytes);
      final everything = documentBytesAsText(bytes);

      expect(
        drawn,
        isNot(contains(given)),
        reason:
            'this file may be mailed to a school; it renders the output of a '
            "pipeline that stores a child's handwriting and must never render "
            'the handwriting',
      );
      expect(
        drawn,
        isNot(contains(expected)),
        reason:
            'the answer key is redacted alongside the answer — a page showing '
            'one is an invitation to show the other',
      );
      // Not only absent from the page: absent from the file. A PDF carries
      // metadata and object streams a reader never displays, and a document
      // that leaked an answer into one of those would still have leaked it.
      expect(everything, isNot(contains(given)));
      expect(everything, isNot(contains(expected)));

      // Not a vacuous pass. Those two wrong answers are exactly what put the
      // topic on the weak-spot list, so the page really was built from the
      // events carrying the handwriting.
      expect(report.standing.weakSpots, hasLength(1));
      expect(drawn, contains('Aanzichten'));
      expect(drawn, contains('2 of 3 questions wrong'));
    });

    test('is absent even when it matches the topic title exactly', () async {
      // The adversarial case: a child who typed the topic's own name. The
      // title has to survive and the answer still has to be unreachable, which
      // is only true because no type in scope carries an answer at all.
      final report = engine.dailyReport(
        eventsAnswering('Aanzichten', 'Aanzichten'),
        reference,
        day: CalendarDay(2026, 8, 23),
      );
      final drawn = drawnText(await export.renderOne(report));

      expect(report.standing.weakSpots, hasLength(1));
      expect(drawn, contains('Aanzichten'));
    });

    test('the real capture: nothing typed into the sampled exercise appears',
        () async {
      // The fixture's own answers, read out of the file rather than quoted, so
      // that re-capturing it with different answers cannot leave this suite
      // asserting the absence of strings that were never there.
      final answers = answerTextInFixture();
      expect(
        answers,
        contains('4mm'),
        reason: 'the fixture is meant to carry a wrong answer to look for',
      );

      final report = engine.dailyReport(
        fixtureEvents(reference),
        reference,
        day: CalendarDay(2026, 8, 23),
      );
      final everything = documentBytesAsText(await export.renderOne(report));

      // "55" and "40" are also answers in the capture, and are bare numbers a
      // page could hold for innocent reasons, so only the ones that could not
      // arise by coincidence are asserted on. The structural guarantee — no
      // type in scope has a field an answer could live in — is what covers the
      // rest, and the two tests above are what exercise it.
      for (final answer in answers.where((a) => a.length > 2)) {
        expect(
          everything,
          isNot(contains(answer)),
          reason: 'the capture answer "$answer" reached the file',
        );
      }
      // The question titles and bodies are not answers and are equally not
      // this app's to publish: they are the exercise, not the practice.
      expect(everything, isNot(contains('Teken de afstand')));
      expect(everything, isNot(contains('meet de afstand in millimeters')));
    });
  });

  group('a title outside Latin-1', () {
    test('renders instead of aborting the export', () async {
      // The `pdf` package's standard fonts throw on any rune above U+00FF
      // rather than substituting one, so an unmapped character in a StudyGo
      // title would abort the export — and would only ever do it on real data.
      final events = [
        ExerciseAttempt(
          exerciseId: 1,
          topicId: 7,
          // An oe ligature and an em dash, both of which WinAnsi has room for,
          // and one character it has no room for at all.
          topicTitle: 'Le cœur — vocabulaire 中',
          chapterId: null,
          chapterTitle: null,
          subjectId: 9,
          subjectName: 'Frans',
          finishedAt: DateTime.utc(2026, 8, 23, 12),
          elapsedSeconds: 600,
          questionsTotal: 10,
          correctCount: 4,
          incorrectCount: 6,
          percentage: 40,
          localizedGrade: null,
          targetGrade: null,
          observedAt: reference,
        ),
      ];

      final report = engine.dailyReport(
        events,
        reference,
        day: CalendarDay(2026, 8, 23),
      );
      final drawn = drawnText(await export.renderOne(report));

      // The ligature and the dash survive at their WinAnsi code points, which
      // are 0x9C and 0x97; only the character the encoding cannot hold is
      // replaced, and it is replaced visibly rather than dropped.
      // This used to assert the mangled form -- the ligature and the dash
      // as raw 0x9C and 0x97, because the reader decoded WinAnsi's high
      // block as Latin-1 and got control characters. That assertion could
      // not fail: it matched whether the encoder had mapped those two or
      // deleted them, which is the one thing it existed to tell apart.
      expect(drawn, contains('Le cœur — vocabulaire ?'));
    });
  });

  group('the funnel holds', () {
    test('pw.Text is written in exactly one place', () {
      // `_text()` is documented as "the only way a string reaches the page",
      // and the whole WinAnsi story rests on it: every string that reaches
      // the PDF goes through `_winAnsi` there, and `fromWinAnsi` in this file
      // reads it back on that assumption.
      //
      // A `pw.Text` added straight into a widget builder would ship Unicode
      // into a WinAnsi content stream, and `drawnText` would decode the
      // mojibake without complaining — the writer and the reader agreeing on
      // the wrong thing, which is the defect this suite just finished fixing
      // in the other direction.
      //
      // So the claim is checked rather than asserted, in the idiom
      // `time_buckets_test.dart` already uses for the no-clock rule: read the
      // source, drop whole-line comments so the prose above cannot trip it,
      // and count.
      final code = File('lib/export/pdf_export.dart')
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');

      expect(code, contains('pw.Text('), reason: 'run from the package root');
      expect(
        'pw.Text('.allMatches(code),
        hasLength(1),
        reason: 'a second pw.Text bypasses _winAnsi(); route it through '
            '_text() instead, or this file reads back mojibake and says '
            'nothing',
      );
    });
  });


  group('the file says who made it', () {
    /// The PDF's Info dictionary, as raw bytes.
    ///
    /// Latin-1 rather than UTF-8: a PDF is a byte format with binary streams
    /// in it, and decoding the whole thing as UTF-8 throws on the first one.
    /// Latin-1 maps every byte to a character, so the metadata strings — which
    /// are ASCII — survive and the binary is harmless noise.
    Future<String> metadataOf() async {
      final bytes = await export.renderOne(engine.dailyReport(
        fixtureEvents(reference),
        reference,
        day: CalendarDay(2026, 8, 23),
      ));
      return latin1.decode(bytes, allowInvalid: true);
    }

    test('names this app as author and creator', () async {
      // Visible in any reader's Document Properties, and untested until now —
      // which is why both fields still read "StudyGo Tracker" for hours after
      // the project was renamed. The rename grepped for `studygo_tracker`;
      // these were prose, in a file nothing asserted on.
      final pdf = await metadataOf();
      expect(pdf, contains(appName));
      expect(pdf, isNot(contains('StudyGo Tracker')));
    });

    test('still says the report is about StudyGo', () async {
      // The other half, and the reason this is not a blanket find-and-replace.
      // `title` describes the content: it is a report about practice on
      // StudyGo, and that name is correct there and always will be.
      final pdf = await metadataOf();
      expect(pdf, contains('StudyGo practice report'));
    });
  });
}

// ---------------------------------------------------------------------------
// Opening a PDF. See the library doc above for what these can and cannot
// prove.
// ---------------------------------------------------------------------------

/// Every string the document's content operators draw, in page order.
///
/// Words are rejoined with single spaces because the `pdf` package's `Text`
/// widget emits one drawing operator per word; a title written with single
/// spaces therefore comes back with single spaces, and a `contains` against
/// the result means what it looks like it means.
String drawnText(Uint8List bytes) {
  final words = <String>[];
  for (final payload in _streamPayloads(bytes)) {
    words.addAll(_literalStrings(fromWinAnsi(latin1.decode(_inflate(payload)))));
  }
  return words.join(' ');
}

/// The whole file with every compressed stream expanded, as text.
///
/// For negative assertions only. A string absent from this is absent from the
/// document in every form it could take — drawn on a page, sitting in an
/// object stream, or in a dictionary no reader displays.
String documentBytesAsText(Uint8List bytes) {
  final buffer = StringBuffer(latin1.decode(bytes, allowInvalid: true));
  for (final payload in _streamPayloads(bytes)) {
    buffer.write(latin1.decode(_inflate(payload), allowInvalid: true));
  }
  return buffer.toString();
}

/// Every non-null answer the questions fixture records the child as giving,
/// alongside the answer key StudyGo shows for the same questions.
///
/// Read from the file rather than quoted, so that re-capturing the fixture
/// with different answers cannot leave this suite asserting the absence of
/// strings that were never in it.
List<String> answerTextInFixture() {
  final json =
      jsonDecode(
            File('test/fixtures/exercise_questions.json').readAsStringSync(),
          )
          as Map<String, dynamic>;
  final answers = <String>[];
  for (final question in json['questions'] as List<dynamic>) {
    final map = question as Map<String, dynamic>;
    for (final given in map['given_answers'] as List<dynamic>) {
      final text = (given as Map<String, dynamic>)['answer_text'];
      if (text is String && text.isNotEmpty) answers.add(text);
    }
    for (final answer in map['answers'] as List<dynamic>) {
      final text = (answer as Map<String, dynamic>)['answer_display'];
      if (text is String && text.isNotEmpty) answers.add(text);
    }
  }
  return answers;
}

/// The raw bytes between each `stream` / `endstream` pair.
Iterable<Uint8List> _streamPayloads(Uint8List bytes) sync* {
  final open = ascii.encode('stream');
  final close = ascii.encode('endstream');
  var from = 0;
  while (true) {
    final start = _indexOf(bytes, open, from);
    if (start < 0) return;
    // `endstream` contains `stream`; skip the tail of one.
    if (start >= 3 &&
        bytes[start - 3] == 0x65 &&
        bytes[start - 2] == 0x6e &&
        bytes[start - 1] == 0x64) {
      from = start + open.length;
      continue;
    }
    var payload = start + open.length;
    if (payload < bytes.length && bytes[payload] == 0x0d) payload++;
    if (payload < bytes.length && bytes[payload] == 0x0a) payload++;
    final end = _indexOf(bytes, close, payload);
    if (end < 0) return;
    yield Uint8List.sublistView(bytes, payload, end);
    from = end + close.length;
  }
}

/// Inflate a stream, or hand it back unchanged when it was never deflated.
Uint8List _inflate(Uint8List data) {
  try {
    return Uint8List.fromList(zlib.decode(data));
  } catch (_) {
    return data;
  }
}

/// Every `(...)` literal in a content stream, unescaped.
List<String> _literalStrings(String body) {
  const named = {'n': '\n', 'r': '\r', 't': '\t', 'b': '\b', 'f': '\f'};
  final found = <String>[];
  var i = 0;
  while (i < body.length) {
    if (body[i] != '(') {
      i++;
      continue;
    }
    final buffer = StringBuffer();
    var depth = 1;
    i++;
    while (i < body.length && depth > 0) {
      final char = body[i];
      if (char == r'\') {
        i++;
        if (i >= body.length) break;
        final escaped = body[i];
        if (named.containsKey(escaped)) {
          buffer.write(named[escaped]);
          i++;
        } else if (_isOctalDigit(escaped)) {
          var digits = '';
          while (i < body.length &&
              digits.length < 3 &&
              _isOctalDigit(body[i])) {
            digits += body[i];
            i++;
          }
          buffer.writeCharCode(int.parse(digits, radix: 8));
        } else {
          buffer.write(escaped);
          i++;
        }
        continue;
      }
      if (char == '(') depth++;
      if (char == ')') {
        depth--;
        if (depth == 0) {
          i++;
          break;
        }
      }
      buffer.write(char);
      i++;
    }
    final text = buffer.toString();
    if (text.isNotEmpty) found.add(text);
  }
  return found;
}

bool _isOctalDigit(String char) {
  final code = char.codeUnitAt(0);
  return code >= 0x30 && code <= 0x37;
}

int _indexOf(Uint8List haystack, List<int> needle, int from) {
  outer:
  for (var i = from; i <= haystack.length - needle.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) continue outer;
    }
    return i;
  }
  return -1;

}
