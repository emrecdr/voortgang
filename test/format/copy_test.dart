import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/format/copy.dart';
import 'package:voortgang/metrics/metric_types.dart';
import 'package:voortgang/metrics/practice_detail.dart';
import 'package:voortgang/metrics/reports.dart';
import 'package:voortgang/metrics/trend_types.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import '../support/localised.dart';

/// The phrasing four files used to own a copy of each.
void main() {
  final l = stringsFor();
  final aug25 = CalendarDay(2026, 8, 25);

  group('month names', () {
    test('short and full are the same month', () {
      expect(monthName(l, 8), 'Aug');
      expect(monthName(l, 8, MonthStyle.full), 'August');
    });

    test('every month resolves in both styles', () {
      for (var m = 1; m <= 12; m++) {
        expect(monthName(l, m), isNotEmpty);
        expect(monthName(l, m, MonthStyle.full), startsWith(monthName(l, m)));
      }
    });
  });

  group('dayLabel', () {
    test('drops the year when it matches the reference', () {
      expect(dayLabel(l, aug25, relativeTo: aug25), '25 Aug');
    });

    test('keeps the year when it does not', () {
      expect(dayLabel(l, CalendarDay(2025, 12, 29), relativeTo: aug25),
          '29 Dec 2025');
    });

    test('keeps the year when there is nothing to compare against', () {
      // What a document wants: a PDF read next April cannot supply the year.
      expect(dayLabel(l, aug25), '25 Aug 2026');
    });

    test('alwaysYear overrides a matching reference', () {
      expect(dayLabel(l, aug25, relativeTo: aug25, alwaysYear: true),
          '25 Aug 2026');
    });
  });

  group('relativeDayName', () {
    test('names today and yesterday', () {
      expect(relativeDayName(l, aug25, relativeTo: aug25), 'today');
      expect(relativeDayName(l, CalendarDay(2026, 8, 24), relativeTo: aug25),
          'yesterday');
    });

    test('uses a weekday inside the last week', () {
      expect(relativeDayName(l, CalendarDay(2026, 8, 23), relativeTo: aug25),
          'Sunday');
    });

    test('falls back to a date once a weekday would be ambiguous', () {
      // On the eighth day "Sunday" means two different Sundays.
      expect(relativeDayName(l, CalendarDay(2026, 8, 18), relativeTo: aug25),
          '18 Aug');
    });

    test('the phrase form can end a sentence', () {
      expect(relativeDayPhrase(l, aug25, relativeTo: aug25), 'today');
      expect(relativeDayPhrase(l, CalendarDay(2026, 8, 23), relativeTo: aug25),
          'on Sunday');
    });
  });

  group('dayRange', () {
    test('one day is just that day', () {
      expect(dayRange(l, aug25, aug25), '25 Aug 2026');
    });

    test('within a month, the month is said once', () {
      expect(dayRange(l, CalendarDay(2026, 7, 1), CalendarDay(2026, 7, 28)),
          '1–28 Jul 2026');
    });

    test('across months, both are named', () {
      expect(dayRange(l, CalendarDay(2026, 7, 29), aug25), '29 Jul – 25 Aug 2026');
    });

    test('across years, the year is said twice', () {
      expect(dayRange(l, CalendarDay(2025, 12, 29), CalendarDay(2026, 1, 4)),
          '29 Dec 2025 – 4 Jan 2026');
    });

    test('a reference year suppresses it, which is what a screen wants', () {
      // "17–23 Aug 2026" in a panel title spends four characters telling a
      // parent what month they are in.
      final aug23 = CalendarDay(2026, 8, 23);
      expect(dayRange(l, CalendarDay(2026, 8, 17), aug23, relativeTo: aug25),
          '17–23 Aug');
      expect(dayRange(l, CalendarDay(2026, 7, 1), CalendarDay(2026, 7, 28),
              relativeTo: aug25),
          '1–28 Jul');
    });

    test('a range from another year keeps its year despite a reference', () {
      expect(dayRange(l, CalendarDay(2025, 8, 17), CalendarDay(2025, 8, 23),
              relativeTo: aug25),
          '17–23 Aug 2025');
    });

    test('the full style spells the months out', () {
      expect(dayRange(l, CalendarDay(2026, 7, 29), aug25, style: MonthStyle.full),
          '29 July – 25 August 2026');
    });
  });

  group('numbers in words', () {
    test('plural agrees with its count', () {
      expect(counted(l, 1, CountedNoun.question), '1 question');
      expect(counted(l, 0, CountedNoun.question), '0 questions');
      expect(counted(l, 12, CountedNoun.question), '12 questions');
    });

    test('percent rounds to whole', () {
      expect(percent(2 / 3), '67%');
      expect(percent(0), '0%');
      expect(percent(1), '100%');
    });

    test('a real but short session is never "0 minutes"', () {
      // metric_types keeps timeSpent exact to the second so this layer can
      // decide; a 40-second session arriving as a zero would answer the app's
      // first question wrongly.
      expect(minutesPhrase(l, Duration.zero), 'no minutes');
      expect(minutesPhrase(l, const Duration(seconds: 40)), 'under a minute');
      expect(minutesPhrase(l, const Duration(minutes: 1)), '1 minute');
      expect(minutesPhrase(l, const Duration(minutes: 18)), '18 minutes');
    });
  });

  group('comparisonPhrase', () {
    test('picks the word from the two numbers given', () {
      expect(
        comparisonPhrase(l, now: 18, before: 12, beforePhrase: '12 minutes'),
        'up from 12 minutes',
      );
      expect(
        comparisonPhrase(l, now: 4, before: 12, beforePhrase: '12 minutes'),
        'down from 12 minutes',
      );
      expect(
        comparisonPhrase(l, now: 12, before: 12, beforePhrase: '12 minutes'),
        'the same as 12 minutes',
      );
    });

    test('equal printed figures read as unchanged, whatever the exact delta', () {
      // 18m30s against 18m10s is a positive delta but prints as 18 both
      // sides. Passing the rounded minutes is what stops the page saying
      // "18 minutes, up from 18 minutes", which reads as a bug rather than
      // as rounding.
      const now = Duration(minutes: 18, seconds: 30);
      const before = Duration(minutes: 18, seconds: 10);
      expect(now - before, greaterThan(Duration.zero));
      expect(
        comparisonPhrase(l, now: now.inMinutes,
          before: before.inMinutes,
          beforePhrase: minutesPhrase(l, before),
        ),
        'the same as 18 minutes',
      );
    });

    test('composes with minutesPhrase for a period with no practice', () {
      expect(
        comparisonPhrase(l, now: 18,
          before: 0,
          beforePhrase: minutesPhrase(l, Duration.zero),
        ),
        'up from no minutes',
      );
    });
  });

  group('noBaselineReason', () {
    test('every gap gets its own sentence', () {
      final said = <String>{
        for (final gap in BaselineGap.values)
          noBaselineReason(l, gap, '18-24 Aug'),
      };
      expect(said, hasLength(BaselineGap.values.length));
    });

    test('names the period rather than saying "no comparison available"', () {
      expect(
        noBaselineReason(l, BaselineGap.stillRunning, '18-24 Aug'),
        startsWith('18-24 Aug'),
      );
      expect(
        noBaselineReason(l, BaselineGap.recordBeginsLater, '18-24 Aug'),
        contains('18-24 Aug'),
      );
    });

    test('nothing synced yet has no period to name', () {
      // The one case where the range is genuinely irrelevant: there is no
      // record at all, so pointing at a week would suggest the week was the
      // problem.
      expect(
        noBaselineReason(l, BaselineGap.noRecord, '18-24 Aug'),
        isNot(contains('18-24 Aug')),
      );
    });

    test('each one ends by saying there is nothing to compare with', () {
      for (final gap in BaselineGap.values) {
        expect(noBaselineReason(l, gap, '18-24 Aug'),
            endsWith('nothing to compare with.'));
      }
    });
  });

  group('durations', () {
    test('describeDuration says hours where minutesPhrase never does', () {
      // Both are kept, and the difference is the point: a period total can be
      // twenty-two hours, where "1340 minutes" answers nothing.
      const long = Duration(hours: 22, minutes: 20);
      expect(describeDuration(l, long), '22 hours 20 minutes');
      expect(minutesPhrase(l, long), '1340 minutes');
    });

    test('describeDuration never rounds a real session to nothing', () {
      expect(describeDuration(l, Duration.zero), 'no time');
      expect(describeDuration(l, const Duration(seconds: 40)), 'under a minute');
      expect(describeDuration(l, const Duration(minutes: 18)), '18 minutes');
      expect(describeDuration(l, const Duration(hours: 2)), '2 hours');
    });

    test('describeAge floors rather than rounding up over the stale line', () {
      // 11h30m must not read as "12 hours ago" while isStale still says false.
      expect(describeAge(l, const Duration(hours: 11, minutes: 30)),
          '11 hours ago');
      expect(describeAge(l, const Duration(seconds: 5)), 'just now');
      expect(describeAge(l, -const Duration(hours: 3)), 'just now');
      expect(describeAge(l, const Duration(days: 2, hours: 20)), '2 days ago');
    });
  });

  group('elapsedPhrase', () {
    test('whole seconds, then minutes', () {
      expect(elapsedPhrase(const Duration(seconds: 12)), '12s');
      expect(elapsedPhrase(const Duration(seconds: 59)), '59s');
      expect(elapsedPhrase(const Duration(minutes: 3, seconds: 7)), '3m 7s');
      expect(elapsedPhrase(const Duration(minutes: 2)), '2m 0s');
    });

    test('no fractions — it is read while it is moving', () {
      // The debug shell's own formatter says "1.2 s", which is right for a
      // finished run reported once and unreadable ticking in front of someone
      // waiting.
      expect(elapsedPhrase(const Duration(milliseconds: 1200)), '1s');
    });
  });

  group('cappedTimeNote', () {
    test('is null when nothing was capped, so no widget is drawn', () {
      expect(cappedTimeNote(l, 0), isNull);
      expect(cappedTimeNote(l, -1), isNull);
    });

    test('agrees with itself in the singular and the plural', () {
      expect(cappedTimeNote(l, 1), startsWith('One exercise was'));
      expect(cappedTimeNote(l, 3), startsWith('3 exercises were'));
      for (final n in [1, 2, 7]) {
        expect(cappedTimeNote(l, n), contains('plausible maximum'));
      }
    });
  });

  group('plainText', () {
    test('drops the markup and keeps the words', () {
      expect(
        plainText('<p>Teken de afstand van punt <em>S</em> tot lijn '
            '<em>m</em>.</p>'),
        'Teken de afstand van punt S tot lijn m.',
      );
    });

    test('block elements become line breaks, not run-on sentences', () {
      expect(
        plainText('<p>Zie de figuur hieronder.</p><p>Teken de afstand.</p>'),
        'Zie de figuur hieronder.\nTeken de afstand.',
      );
      expect(plainText('een<br>twee'), 'een\ntwee');
    });

    test('decodes the entities that actually turn up in Dutch prose', () {
      expect(plainText('40&nbsp;mm'), '40 mm');
      expect(plainText('a &amp; b'), 'a & b');
      expect(plainText('90&deg;'), '90°');
    });

    test('leaves an entity it does not know rather than mangling it', () {
      // "&pound;5" reading oddly beats "5" quietly losing a unit.
      expect(plainText('&pound;5'), '&pound;5');
    });

    test('collapses the whitespace the tags leave behind', () {
      expect(plainText('<p>  a   b  </p>'), 'a b');
      expect(plainText('<p></p><p>only this</p>'), 'only this');
    });

    test('an empty body is empty, not a stray line', () {
      expect(plainText(''), isEmpty);
      expect(plainText('<p></p>'), isEmpty);
    });
  });

  group('hadFigure', () {
    test('spots the questions that are mostly a drawing', () {
      // A geometry question flattens to almost nothing, and the remainder
      // reads as a whole question when it is not.
      expect(hasDrawing('<figure><img src="x"></figure>'), isTrue);
      expect(hasDrawing('<p>Zie de figuur</p><IMG SRC="x">'), isTrue);
      expect(hasDrawing('<svg></svg>'), isTrue);
    });

    test('and leaves prose alone', () {
      expect(hasDrawing('<p>Bereken de afstand in millimeters.</p>'), isFalse);
      // Not fooled by the word itself, only by the markup.
      expect(hasDrawing('<p>Zie de figuur hieronder.</p>'), isFalse);
    });
  });

  group('questionLabel', () {
    QuestionResult question({String? body, String title = '', int id = 4471}) =>
        QuestionResult(
          questionId: id,
          title: title,
          wasCorrect: false,
          wasSkipped: false,
          body: body,
        );

    test('is the question, not StudyGo label for it', () {
      // Against a live account the title is markup and a generic instruction:
      // four questions in one exercise all called "Geef het juiste antwoord",
      // which names none of them.
      expect(
        questionLabel(l, question(
          title: '<p>Geef het juiste antwoord</p>',
          body: '<p>Bereken de oppervlakte van de balk.</p>',
        )),
        'Bereken de oppervlakte van de balk.',
      );
    });

    test('never leaves markup in a label', () {
      expect(questionLabel(l, question(title: '<p>Geef het juiste antwoord</p>')),
          'Geef het juiste antwoord');
      expect(questionLabel(l, question(body: '<p>Punt <em>S</em>.</p>')),
          'Punt S.');
    });

    test('falls back to the title, then to the id', () {
      // Anything parsed before version 3 has no body at all.
      expect(questionLabel(l, question(title: 'Teken de afstand ')),
          'Teken de afstand');
      expect(questionLabel(l, question(id: 4471)), 'Question 4471');
      expect(questionLabel(l, question(title: '   ', body: '<p></p>')),
          'Question 4471');
    });

    test('takes the first line, because a body can be several', () {
      expect(
        questionLabel(l, question(
            body: '<p>Zie de figuur hieronder.</p><p>Teken de afstand.</p>')),
        'Zie de figuur hieronder.',
      );
    });

    test('truncates at a word so a list stays scannable', () {
      final long = questionLabel(l, question(
        body: '<p>Bereken de oppervlakte van de balk en geef het antwoord in '
            'vierkante centimeters, afgerond op een decimaal.</p>',
      ));
      expect(long.length, lessThanOrEqualTo(81));
      expect(long, endsWith('…'));
      // Cut at a space, so the tail is not half a word.
      expect(long, isNot(contains(' …')));
      expect(long, startsWith('Bereken de oppervlakte'));
    });

    test('a single very long word is cut rather than thrown away', () {
      final label = questionLabel(l, question(body: '<p>${'a' * 200}</p>'));
      expect(label.length, lessThanOrEqualTo(81));
      expect(label, endsWith('…'));
    });
  });

  group('trend copy', () {
    final window = TrendWindow(
      recentStart: CalendarDay(2026, 7, 29),
      recentEnd: CalendarDay(2026, 8, 25),
      previousStart: CalendarDay(2026, 7, 1),
      previousEnd: CalendarDay(2026, 7, 28),
    );
    TrendBaseline baseline({required int previousAttempts}) => TrendBaseline(
          subjectId: 28,
          subjectName: 'Wiskunde',
          window: window,
          recent: const TrendSample(
            attemptCount: 4,
            questionsAttempted: 24,
            questionsCorrect: 16,
          ),
          previous: TrendSample(
            attemptCount: previousAttempts,
            questionsAttempted: previousAttempts,
            questionsCorrect: previousAttempts,
          ),
        );

    test('the export names the days instead of "the stretch before"', () {
      // The drift this function was written to end. `pdf_export.dart` said
      // "No practice at all in the stretch before to compare with", against
      // its own rule that a date is always written out in full — and a report
      // read next April has nothing to resolve "the stretch before" against.
      final detail = trendDetail(l, baseline(previousAttempts: 0),
        style: MonthStyle.full,
        alwaysYear: true,
      );
      expect(detail, isNot(contains('the stretch before')));
      expect(detail, contains('1'));
      expect(detail, contains('July 2026'));
      expect(detail, contains('28 July 2026'));
    });

    test('the screen abbreviates and drops the year it can infer', () {
      final detail = trendDetail(l, baseline(previousAttempts: 0),
        relativeTo: window.recentEnd,
      );
      expect(detail, contains('Jul'));
      expect(detail, isNot(contains('2026')));
      expect(detail, isNot(contains('July')));
    });

    test('too little practice is told apart from none at all', () {
      expect(trendDetail(l, baseline(previousAttempts: 0), relativeTo: window.recentEnd),
          startsWith('No practice at all in'));
      expect(trendDetail(l, baseline(previousAttempts: 1), relativeTo: window.recentEnd),
          startsWith('Too little practice in'));
    });

    test('sampleSentence says what an empty sample is, not "0%"', () {
      expect(sampleSentence(l, const TrendSample.empty()), 'no questions attempted');
      expect(
        sampleSentence(l, const TrendSample(
          attemptCount: 4, questionsAttempted: 24, questionsCorrect: 16)),
        '67% of 24 questions',
      );
    });

    test('a baseline headline is the recent accuracy alone', () {
      expect(trendHeadline(l, baseline(previousAttempts: 0)), '67% of 24 questions');
    });
  });

  group('streak copy', () {
    final today = CalendarDay(2026, 8, 25);
    StreakStatus status({required int ours, int? theirs}) => StreakStatus(
          computed: ComputedStreak(
            days: ours,
            referenceDay: today,
            lastPractisedDay: null,
          ),
          reported: theirs == null
              ? null
              : ReportedStreak(
                  days: theirs,
                  isActive: true,
                  observedAt: DateTime.utc(2026, 8, 25, 18),
                ),
        );

    test('one voice, not "we" on screen and "this app" in the export', () {
      // These two lines render one above the other on the header. They used
      // to disagree about who was counting.
      expect(streakRunLine(l, 3), contains('this app'));
      expect(divergenceSentence(l, status(ours: 3, theirs: 1)),
          matches(RegExp('this app', caseSensitive: false)));
      for (final line in [
        streakRunLine(l, 0),
        streakRunLine(l, 3),
        for (final s in [status(ours: 3), status(ours: 3, theirs: 1),
                         status(ours: 3, theirs: 3), status(ours: 0, theirs: 0)])
          divergenceSentence(l, s),
      ]) {
        expect(line, isNot(matches(RegExp(r'\b[Ww]e\b|\bours\b'))),
            reason: 'first person leaked back into: $line');
      }
    });

    test('the run line takes no full stop, so a heading can use it', () {
      // The export appends one; a heading does not carry it.
      expect(streakRunLine(l, 3), isNot(endsWith('.')));
      expect(streakRunLine(l, 0), isNot(endsWith('.')));
    });

    test('every divergence gets its own sentence', () {
      final said = {
        divergenceSentence(l, status(ours: 3)),
        divergenceSentence(l, status(ours: 3, theirs: 3)),
        divergenceSentence(l, status(ours: 1, theirs: 3)),
        divergenceSentence(l, status(ours: 3, theirs: 1)),
      };
      expect(said, hasLength(4));
    });

    test('agreement at zero says there is no run, not "0 days"', () {
      expect(divergenceSentence(l, status(ours: 0, theirs: 0)),
          'StudyGo agrees there is no run going.');
      expect(streakRunLine(l, 0), 'No run in the exercises this app can see');
    });
  });

  group('pacePhrase', () {
    test('says seconds below a minute, where this metric lives', () {
      // describeDuration flattens all of this to "under a minute", which is
      // right for a session total and useless here: 20 seconds and 55 seconds
      // per answer are the difference between fluent and stuck.
      expect(pacePhrase(l, const Duration(seconds: 80), 4),
          '20 seconds per correct answer');
      expect(pacePhrase(l, const Duration(seconds: 220), 4),
          '55 seconds per correct answer');
    });

    test('says minutes above one, and hours above sixty', () {
      expect(pacePhrase(l, const Duration(minutes: 8), 4),
          '2 minutes per correct answer');
      expect(pacePhrase(l, const Duration(hours: 4), 2),
          '2 hours per correct answer');
    });

    test('has nothing to say when nothing was right', () {
      expect(pacePhrase(l, const Duration(minutes: 8), 0), isNull);
      expect(pacePhrase(l, Duration.zero, 4), isNull);
    });

    test('does not round an implausibly fast answer to zero', () {
      // "0 seconds per correct answer" is not a fact about a child.
      expect(pacePhrase(l, const Duration(milliseconds: 400), 4),
          'under a second per answer');
    });
  });
}
