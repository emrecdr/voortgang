import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/format/copy.dart';
import 'package:studygo_tracker/metrics/reports.dart';
import 'package:studygo_tracker/metrics/time_buckets.dart';

/// The phrasing four files used to own a copy of each.
void main() {
  final aug25 = CalendarDay(2026, 8, 25);

  group('month names', () {
    test('short and full are the same month', () {
      expect(monthName(8), 'Aug');
      expect(monthName(8, MonthStyle.full), 'August');
    });

    test('every month resolves in both styles', () {
      for (var m = 1; m <= 12; m++) {
        expect(monthName(m), isNotEmpty);
        expect(monthName(m, MonthStyle.full), startsWith(monthName(m)));
      }
    });
  });

  group('dayLabel', () {
    test('drops the year when it matches the reference', () {
      expect(dayLabel(aug25, relativeTo: aug25), '25 Aug');
    });

    test('keeps the year when it does not', () {
      expect(dayLabel(CalendarDay(2025, 12, 29), relativeTo: aug25),
          '29 Dec 2025');
    });

    test('keeps the year when there is nothing to compare against', () {
      // What a document wants: a PDF read next April cannot supply the year.
      expect(dayLabel(aug25), '25 Aug 2026');
    });

    test('alwaysYear overrides a matching reference', () {
      expect(dayLabel(aug25, relativeTo: aug25, alwaysYear: true),
          '25 Aug 2026');
    });
  });

  group('relativeDayName', () {
    test('names today and yesterday', () {
      expect(relativeDayName(aug25, relativeTo: aug25), 'today');
      expect(relativeDayName(CalendarDay(2026, 8, 24), relativeTo: aug25),
          'yesterday');
    });

    test('uses a weekday inside the last week', () {
      expect(relativeDayName(CalendarDay(2026, 8, 23), relativeTo: aug25),
          'Sunday');
    });

    test('falls back to a date once a weekday would be ambiguous', () {
      // On the eighth day "Sunday" means two different Sundays.
      expect(relativeDayName(CalendarDay(2026, 8, 18), relativeTo: aug25),
          '18 Aug');
    });

    test('the phrase form can end a sentence', () {
      expect(relativeDayPhrase(aug25, relativeTo: aug25), 'today');
      expect(relativeDayPhrase(CalendarDay(2026, 8, 23), relativeTo: aug25),
          'on Sunday');
    });
  });

  group('dayRange', () {
    test('one day is just that day', () {
      expect(dayRange(aug25, aug25), '25 Aug 2026');
    });

    test('within a month, the month is said once', () {
      expect(dayRange(CalendarDay(2026, 7, 1), CalendarDay(2026, 7, 28)),
          '1–28 Jul 2026');
    });

    test('across months, both are named', () {
      expect(dayRange(CalendarDay(2026, 7, 29), aug25), '29 Jul – 25 Aug 2026');
    });

    test('across years, the year is said twice', () {
      expect(dayRange(CalendarDay(2025, 12, 29), CalendarDay(2026, 1, 4)),
          '29 Dec 2025 – 4 Jan 2026');
    });

    test('a reference year suppresses it, which is what a screen wants', () {
      // "17–23 Aug 2026" in a panel title spends four characters telling a
      // parent what month they are in.
      final aug23 = CalendarDay(2026, 8, 23);
      expect(dayRange(CalendarDay(2026, 8, 17), aug23, relativeTo: aug25),
          '17–23 Aug');
      expect(dayRange(CalendarDay(2026, 7, 1), CalendarDay(2026, 7, 28),
              relativeTo: aug25),
          '1–28 Jul');
    });

    test('a range from another year keeps its year despite a reference', () {
      expect(dayRange(CalendarDay(2025, 8, 17), CalendarDay(2025, 8, 23),
              relativeTo: aug25),
          '17–23 Aug 2025');
    });

    test('the full style spells the months out', () {
      expect(dayRange(CalendarDay(2026, 7, 29), aug25, style: MonthStyle.full),
          '29 July – 25 August 2026');
    });
  });

  group('numbers in words', () {
    test('plural agrees with its count', () {
      expect(plural(1, 'question'), '1 question');
      expect(plural(0, 'question'), '0 questions');
      expect(plural(12, 'question'), '12 questions');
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
      expect(minutesPhrase(Duration.zero), 'no minutes');
      expect(minutesPhrase(const Duration(seconds: 40)), 'under a minute');
      expect(minutesPhrase(const Duration(minutes: 1)), '1 minute');
      expect(minutesPhrase(const Duration(minutes: 18)), '18 minutes');
    });
  });

  group('comparisonPhrase', () {
    test('picks the word from the two numbers given', () {
      expect(
        comparisonPhrase(now: 18, before: 12, beforePhrase: '12 minutes'),
        'up from 12 minutes',
      );
      expect(
        comparisonPhrase(now: 4, before: 12, beforePhrase: '12 minutes'),
        'down from 12 minutes',
      );
      expect(
        comparisonPhrase(now: 12, before: 12, beforePhrase: '12 minutes'),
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
        comparisonPhrase(
          now: now.inMinutes,
          before: before.inMinutes,
          beforePhrase: minutesPhrase(before),
        ),
        'the same as 18 minutes',
      );
    });

    test('composes with minutesPhrase for a period with no practice', () {
      expect(
        comparisonPhrase(
          now: 18,
          before: 0,
          beforePhrase: minutesPhrase(Duration.zero),
        ),
        'up from no minutes',
      );
    });
  });

  group('noBaselineReason', () {
    test('every gap gets its own sentence', () {
      final said = <String>{
        for (final gap in BaselineGap.values)
          noBaselineReason(gap, '18-24 Aug'),
      };
      expect(said, hasLength(BaselineGap.values.length));
    });

    test('names the period rather than saying "no comparison available"', () {
      expect(
        noBaselineReason(BaselineGap.stillRunning, '18-24 Aug'),
        startsWith('18-24 Aug'),
      );
      expect(
        noBaselineReason(BaselineGap.recordBeginsLater, '18-24 Aug'),
        contains('18-24 Aug'),
      );
    });

    test('nothing synced yet has no period to name', () {
      // The one case where the range is genuinely irrelevant: there is no
      // record at all, so pointing at a week would suggest the week was the
      // problem.
      expect(
        noBaselineReason(BaselineGap.noRecord, '18-24 Aug'),
        isNot(contains('18-24 Aug')),
      );
    });

    test('each one ends by saying there is nothing to compare with', () {
      for (final gap in BaselineGap.values) {
        expect(noBaselineReason(gap, '18-24 Aug'),
            endsWith('nothing to compare with.'));
      }
    });
  });
}
