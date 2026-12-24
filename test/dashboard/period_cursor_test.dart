import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/period_cursor.dart';
import 'package:voortgang/metrics/reports.dart';
import 'package:voortgang/metrics/time_buckets.dart';

void main() {
  const buckets = TimeBuckets(FixedOffsetZone(Duration(hours: 2)));
  final now = DateTime.utc(2026, 8, 26, 10);

  PeriodCursor at(int y, int m, int d, ReportPeriod p) =>
      PeriodCursor(anchor: CalendarDay(y, m, d), period: p);

  group('opening', () {
    test('starts on today, showing the week', () {
      final cursor = PeriodCursor.now(buckets, now);
      expect(cursor.anchor, CalendarDay(2026, 8, 26));
      expect(cursor.period, ReportPeriod.week,
          reason: 'the header already says today');
    });
  });

  group('stepping', () {
    test('a day at a time', () {
      expect(at(2026, 8, 26, ReportPeriod.day).step(-1).anchor,
          CalendarDay(2026, 8, 25));
    });

    test('across a month boundary', () {
      expect(at(2026, 9, 1, ReportPeriod.day).step(-1).anchor,
          CalendarDay(2026, 8, 31));
    });

    test('a week moves seven days, keeping the weekday', () {
      // Landing on the same weekday matters: switching back to Day after
      // stepping a week should show last Wednesday, not an arbitrary day.
      final wednesday = at(2026, 8, 26, ReportPeriod.week);
      expect(wednesday.anchor.weekday, DateTime.wednesday);
      expect(wednesday.step(-1).anchor, CalendarDay(2026, 8, 19));
      expect(wednesday.step(-1).anchor.weekday, DateTime.wednesday);
    });

    test('a month at a time', () {
      expect(at(2026, 8, 15, ReportPeriod.month).step(-1).anchor,
          CalendarDay(2026, 7, 15));
    });

    test('a month back from the 31st clamps instead of overshooting', () {
      // 31 March minus a month has no 31 February to land on, and letting
      // CalendarDay normalise forward would put it on 3 March and show March
      // again — a Previous button that appears not to work.
      final cursor = at(2026, 3, 31, ReportPeriod.month).step(-1);
      expect(cursor.anchor.month, DateTime.february);
      expect(cursor.anchor, CalendarDay(2026, 2, 28));
    });

    test('a month back from the 31st of a leap February clamps to the 29th',
        () {
      expect(at(2028, 3, 31, ReportPeriod.month).step(-1).anchor,
          CalendarDay(2028, 2, 29));
    });
  });

  group('switching unit', () {
    test('does not move in time', () {
      final day = at(2026, 8, 12, ReportPeriod.day);
      expect(day.withPeriod(ReportPeriod.week).anchor, day.anchor);
    });

    test('shows the week the anchor is in, not this week', () {
      // The reason the cursor keeps an anchor day rather than three buckets.
      final past = at(2026, 8, 12, ReportPeriod.day)
          .withPeriod(ReportPeriod.week);
      expect(past.week, IsoWeek.containing(CalendarDay(2026, 8, 12)));
      expect(past.week.start, CalendarDay(2026, 8, 10));
    });

    test('shows the month the anchor is in', () {
      final past = at(2026, 7, 4, ReportPeriod.day)
          .withPeriod(ReportPeriod.month);
      expect(past.month, const CalendarMonth(2026, 7));
    });
  });

  group('the forward edge', () {
    test('today is the end of the road for days', () {
      expect(at(2026, 8, 26, ReportPeriod.day).isAtOrAfter(buckets, now),
          isTrue);
      expect(at(2026, 8, 25, ReportPeriod.day).isAtOrAfter(buckets, now),
          isFalse);
    });

    test('a mid-week day is already in this week, so week cannot advance', () {
      // Compared on the bucket, not the day. 26 August is not Sunday, but the
      // week containing it is the current week and there is nothing after it.
      expect(at(2026, 8, 26, ReportPeriod.week).isAtOrAfter(buckets, now),
          isTrue);
      expect(at(2026, 8, 19, ReportPeriod.week).isAtOrAfter(buckets, now),
          isFalse);
    });

    test('a mid-month day is already in this month', () {
      expect(at(2026, 8, 26, ReportPeriod.month).isAtOrAfter(buckets, now),
          isTrue);
      expect(at(2026, 7, 31, ReportPeriod.month).isAtOrAfter(buckets, now),
          isFalse);
    });
  });

  test('value equality, so a rebuild with the same cursor is a no-op', () {
    expect(at(2026, 8, 26, ReportPeriod.day), at(2026, 8, 26, ReportPeriod.day));
    expect(at(2026, 8, 26, ReportPeriod.day).hashCode,
        at(2026, 8, 26, ReportPeriod.day).hashCode);
  });
}
