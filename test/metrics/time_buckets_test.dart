import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/metrics/time_buckets.dart';

/// Europe/Amsterdam, expressed as the EU summer-time rule rather than as a
/// table of dates.
///
/// This fake is the reason the suite is worth running. `DateTime.toLocal()`
/// resolves against the *host* machine's zone, so a test written as "23:30Z is
/// the next day here" asserts something true on the developer's laptop and
/// false on a CI runner set to UTC — it would pass locally, fail in CI, and be
/// silenced by whoever hit it. Supplying the zone makes the Dutch cases mean
/// the same thing on every machine, which is the only form in which they are
/// evidence.
///
/// A rule rather than a table because a table of two instants would have to be
/// trusted, whereas the rule is checked below: the tests assert that the days
/// it computes really are the last Sundays of March and October 2026, so an
/// error in this file cannot quietly become the thing the DST tests prove.
///
/// EU directive 2000/84/EC: summer time runs from 01:00 UTC on the last Sunday
/// in March to 01:00 UTC on the last Sunday in October. The transition happens
/// at the same *instant* across the union, which is why the Dutch wall clock
/// jumps at 02:00 and the British one at 01:00.
class EuropeAmsterdam implements LocalZone {
  const EuropeAmsterdam();

  /// Central European Time, the winter offset.
  static const Duration cet = Duration(hours: 1);

  /// Central European Summer Time.
  static const Duration cest = Duration(hours: 2);

  @override
  Duration offsetAt(DateTime instant) {
    final utc = instant.toUtc();
    final springsForward = lastSundayAt0100Utc(utc.year, DateTime.march);
    final fallsBack = lastSundayAt0100Utc(utc.year, DateTime.october);
    final isSummer = !utc.isBefore(springsForward) && utc.isBefore(fallsBack);
    return isSummer ? cest : cet;
  }
}

/// 01:00 UTC on the last Sunday of [month], the moment EU clocks change.
DateTime lastSundayAt0100Utc(int year, int month) {
  // Day zero of the following month is the last day of this one, which also
  // gets February right in a leap year without asking how long February is.
  final lastDay = DateTime.utc(year, month + 1, 0);
  // weekday is 7 on Sunday, so `% 7` is the number of days to step back.
  final lastSunday = lastDay.day - lastDay.weekday % 7;
  return DateTime.utc(year, month, lastSunday, 1);
}

void main() {
  const amsterdam = TimeBuckets(EuropeAmsterdam());
  const utc = TimeBuckets(FixedOffsetZone.utc);
  // A zone west of UTC, so that "convert first" is tested in both directions
  // rather than only the one where local runs ahead.
  const newYorkIsh = TimeBuckets(FixedOffsetZone(Duration(hours: -5)));

  group('the day boundary is local midnight', () {
    test('23:59 belongs to that day, not the next', () {
      expect(
        utc.dayOf(DateTime.utc(2026, 8, 25, 23, 59, 59, 999)),
        CalendarDay(2026, 8, 25),
      );
      // 23:59 Amsterdam on the same date is 21:59Z.
      expect(
        amsterdam.dayOf(DateTime.utc(2026, 8, 25, 21, 59, 59, 999)),
        CalendarDay(2026, 8, 25),
      );
    });

    test('00:00 belongs to the new day', () {
      expect(utc.dayOf(DateTime.utc(2026, 8, 26)), CalendarDay(2026, 8, 26));
      // Midnight Amsterdam on the 26th is 22:00Z on the 25th.
      expect(
        amsterdam.dayOf(DateTime.utc(2026, 8, 25, 22)),
        CalendarDay(2026, 8, 26),
      );
    });

    test('one millisecond either side of midnight lands on either side', () {
      final justBefore = DateTime.utc(2026, 8, 25, 21, 59, 59, 999);
      final justAfter = DateTime.utc(2026, 8, 25, 22);
      expect(justAfter.difference(justBefore), const Duration(milliseconds: 1));
      expect(amsterdam.dayOf(justBefore), CalendarDay(2026, 8, 25));
      expect(amsterdam.dayOf(justAfter), CalendarDay(2026, 8, 26));
    });
  });

  group('a UTC instant is converted to local before it is bucketed', () {
    // The bug this whole group exists for: `finishedAt` is parsed from an ISO
    // string ending in Z, so a late-evening attempt carries yesterday's date.
    // Reading its fields directly files it under the wrong day.
    test('23:30Z is the next day in Amsterdam, in summer', () {
      final attempt = DateTime.utc(2026, 6, 15, 23, 30);
      expect(amsterdam.dayOf(attempt), CalendarDay(2026, 6, 16));
      // Same instant, unconverted, would have been the 15th.
      expect(utc.dayOf(attempt), CalendarDay(2026, 6, 15));
    });

    test('23:30Z is the next day in Amsterdam, in winter too', () {
      final attempt = DateTime.utc(2026, 1, 15, 23, 30);
      expect(amsterdam.dayOf(attempt), CalendarDay(2026, 1, 16));
      expect(utc.dayOf(attempt), CalendarDay(2026, 1, 15));
    });

    test('and the previous day in a zone behind UTC', () {
      final attempt = DateTime.utc(2026, 6, 15, 2, 30);
      expect(newYorkIsh.dayOf(attempt), CalendarDay(2026, 6, 14));
      expect(utc.dayOf(attempt), CalendarDay(2026, 6, 15));
    });

    test('the isUtc flag of the argument does not change the bucket', () {
      // Drift hands `observedAt` back local while the parser produces UTC.
      // Both describe an instant, and an instant has one local date.
      final asUtc = DateTime.utc(2026, 6, 15, 23, 30);
      final asLocal = DateTime.fromMillisecondsSinceEpoch(
        asUtc.millisecondsSinceEpoch,
      );
      expect(asLocal.isUtc, isFalse);
      expect(amsterdam.dayOf(asLocal), amsterdam.dayOf(asUtc));
      expect(amsterdam.weekOf(asLocal), amsterdam.weekOf(asUtc));
      expect(amsterdam.monthOf(asLocal), amsterdam.monthOf(asUtc));
    });
  });

  group('spring forward: 2026-03-29 is 23 hours long', () {
    // Guards the fake zone against this file's own arithmetic. If these two
    // fail, every assertion below is testing a day that does not exist.
    test('the transition really is the last Sunday of March 2026', () {
      final transition = lastSundayAt0100Utc(2026, DateTime.march);
      expect(transition, DateTime.utc(2026, 3, 29, 1));
      expect(transition.weekday, DateTime.sunday);
      expect(transition.add(const Duration(days: 7)).month, DateTime.april);
    });

    test('the offset steps from +1 to +2 at 01:00Z', () {
      const zone = EuropeAmsterdam();
      expect(zone.offsetAt(DateTime.utc(2026, 3, 29, 0, 59, 59)), EuropeAmsterdam.cet);
      expect(zone.offsetAt(DateTime.utc(2026, 3, 29, 1)), EuropeAmsterdam.cest);
    });

    test('the day begins at 23:00Z and ends at 22:00Z, 23 hours later', () {
      final dayStart = DateTime.utc(2026, 3, 28, 23);
      final nextDayStart = DateTime.utc(2026, 3, 29, 22);

      expect(
        amsterdam.dayOf(dayStart.subtract(const Duration(milliseconds: 1))),
        CalendarDay(2026, 3, 28),
      );
      expect(amsterdam.dayOf(dayStart), CalendarDay(2026, 3, 29));
      expect(
        amsterdam.dayOf(nextDayStart.subtract(const Duration(milliseconds: 1))),
        CalendarDay(2026, 3, 29),
      );
      expect(amsterdam.dayOf(nextDayStart), CalendarDay(2026, 3, 30));

      expect(nextDayStart.difference(dayStart), const Duration(hours: 23));
    });

    test('all 23 hours of it bucket to exactly one day', () {
      final dayStart = DateTime.utc(2026, 3, 28, 23);
      final buckets = <CalendarDay>{
        for (var hour = 0; hour < 23; hour++)
          amsterdam.dayOf(dayStart.add(Duration(hours: hour))),
      };
      expect(buckets, {CalendarDay(2026, 3, 29)});
    });

    test('the hour the wall clock skips changes nothing', () {
      // 01:59:59 CET is followed one second later by 03:00:00 CEST. Local
      // 02:30 never happens, and the day is unbothered by that.
      final beforeJump = DateTime.utc(2026, 3, 29, 0, 59, 59);
      final afterJump = DateTime.utc(2026, 3, 29, 1);
      expect(afterJump.difference(beforeJump), const Duration(seconds: 1));
      expect(amsterdam.dayOf(beforeJump), CalendarDay(2026, 3, 29));
      expect(amsterdam.dayOf(afterJump), CalendarDay(2026, 3, 29));
      expect(amsterdam.weekOf(beforeJump), amsterdam.weekOf(afterJump));
    });
  });

  group('autumn back: 2026-10-25 is 25 hours long', () {
    test('the transition really is the last Sunday of October 2026', () {
      final transition = lastSundayAt0100Utc(2026, DateTime.october);
      expect(transition, DateTime.utc(2026, 10, 25, 1));
      expect(transition.weekday, DateTime.sunday);
      expect(transition.add(const Duration(days: 7)).month, DateTime.november);
    });

    test('the day begins at 22:00Z and ends at 23:00Z, 25 hours later', () {
      final dayStart = DateTime.utc(2026, 10, 24, 22);
      final nextDayStart = DateTime.utc(2026, 10, 25, 23);

      expect(
        amsterdam.dayOf(dayStart.subtract(const Duration(milliseconds: 1))),
        CalendarDay(2026, 10, 24),
      );
      expect(amsterdam.dayOf(dayStart), CalendarDay(2026, 10, 25));
      expect(
        amsterdam.dayOf(nextDayStart.subtract(const Duration(milliseconds: 1))),
        CalendarDay(2026, 10, 25),
      );
      expect(amsterdam.dayOf(nextDayStart), CalendarDay(2026, 10, 26));

      expect(nextDayStart.difference(dayStart), const Duration(hours: 25));
    });

    test('all 25 hours of it bucket to exactly one day', () {
      final dayStart = DateTime.utc(2026, 10, 24, 22);
      final buckets = <CalendarDay>{
        for (var hour = 0; hour < 25; hour++)
          amsterdam.dayOf(dayStart.add(Duration(hours: hour))),
      };
      expect(buckets, {CalendarDay(2026, 10, 25)});
    });

    test('the repeated hour is two instants with one wall clock, one day', () {
      const zone = EuropeAmsterdam();
      // Both of these read 02:30 on a Dutch clock. The first is CEST, the
      // second CET an hour of real time later.
      final firstPass = DateTime.utc(2026, 10, 25, 0, 30);
      final secondPass = DateTime.utc(2026, 10, 25, 1, 30);

      expect(zone.offsetAt(firstPass), EuropeAmsterdam.cest);
      expect(zone.offsetAt(secondPass), EuropeAmsterdam.cet);
      expect(
        firstPass.add(zone.offsetAt(firstPass)),
        secondPass.add(zone.offsetAt(secondPass)),
        reason: 'the two instants share a wall clock',
      );

      expect(amsterdam.dayOf(firstPass), CalendarDay(2026, 10, 25));
      expect(amsterdam.dayOf(secondPass), CalendarDay(2026, 10, 25));
      expect(amsterdam.daysBetween(firstPass, secondPass), 0);
    });
  });

  group('an ISO week runs Monday to Sunday', () {
    test('every day of one week shares a bucket, and the next does not', () {
      final monday = DateTime.utc(2026, 8, 24, 12);
      final week = amsterdam.weekOf(monday);

      expect(week.start, CalendarDay(2026, 8, 24));
      expect(week.start.weekday, DateTime.monday);
      expect(week.end, CalendarDay(2026, 8, 30));
      expect(week.end.weekday, DateTime.sunday);

      for (var offset = 0; offset < 7; offset++) {
        expect(
          amsterdam.weekOf(monday.add(Duration(days: offset))),
          week,
          reason: 'day $offset of the week',
        );
      }
      expect(
        amsterdam.weekOf(monday.add(const Duration(days: 7))),
        isNot(week),
      );
      expect(
        amsterdam.weekOf(monday.subtract(const Duration(days: 1))),
        isNot(week),
      );
    });

    test('a week spanning a month boundary stays one week', () {
      // Monday 31 August to Sunday 6 September 2026.
      final monday = DateTime.utc(2026, 8, 31, 12);
      final sunday = DateTime.utc(2026, 9, 6, 12);

      expect(amsterdam.weekOf(monday), amsterdam.weekOf(sunday));
      expect(amsterdam.weekOf(monday).start, CalendarDay(2026, 8, 31));
      expect(amsterdam.weekOf(monday).weekNumber, 36);
      // ...while the month buckets correctly disagree about the same days.
      expect(amsterdam.monthOf(monday), const CalendarMonth(2026, 8));
      expect(amsterdam.monthOf(sunday), const CalendarMonth(2026, 9));
    });

    test('a week spanning a year boundary belongs to its Thursday year', () {
      // Thursday 31 December 2026 is in 2026-W53; the Friday and Saturday
      // that follow it are in January 2027 and still in 2026-W53.
      final week = amsterdam.weekOf(DateTime.utc(2027, 1, 1, 12));
      expect(week.start, CalendarDay(2026, 12, 28));
      expect(week.end, CalendarDay(2027, 1, 3));
      expect(week.weekYear, 2026);
      expect(week.weekNumber, 53);
      expect(week.toString(), '2026-W53');
      expect(amsterdam.weekOf(DateTime.utc(2026, 12, 31, 12)), week);
      expect(amsterdam.monthOf(DateTime.utc(2027, 1, 1, 12)),
          const CalendarMonth(2027, 1));
    });

    test('week 1 is the week holding the first Thursday, not 1 January', () {
      // 1 January 2026 is a Thursday, so 2026-W01 starts in December 2025.
      final week = amsterdam.weekOf(DateTime.utc(2026, 1, 1, 12));
      expect(week.start, CalendarDay(2025, 12, 29));
      expect(week.weekYear, 2026);
      expect(week.weekNumber, 1);
      // 2025-12-28 is the Sunday before, and belongs to the last week of 2025.
      expect(amsterdam.weekOf(DateTime.utc(2025, 12, 28, 12)).weekNumber, 52);
      expect(amsterdam.weekOf(DateTime.utc(2025, 12, 28, 12)).weekYear, 2025);
    });

    test('a late Sunday evening is bucketed into the coming week, locally', () {
      // Sunday 30 August 2026, 22:30Z, is Monday 00:30 in Amsterdam.
      final instant = DateTime.utc(2026, 8, 30, 22, 30);
      expect(amsterdam.weekOf(instant).start, CalendarDay(2026, 8, 31));
      expect(utc.weekOf(instant).start, CalendarDay(2026, 8, 24));
    });
  });

  group('a month bucket respects local month boundaries', () {
    test('22:30Z on the last of August is September in Amsterdam', () {
      final instant = DateTime.utc(2026, 8, 31, 22, 30);
      expect(amsterdam.monthOf(instant), const CalendarMonth(2026, 9));
      expect(amsterdam.dayOf(instant), CalendarDay(2026, 9, 1));
      expect(utc.monthOf(instant), const CalendarMonth(2026, 8));
    });

    test('23:30Z on the last of November is December in Amsterdam', () {
      // Winter, so the offset is +1 rather than +2 and the boundary moves.
      expect(
        amsterdam.monthOf(DateTime.utc(2026, 11, 30, 23, 30)),
        const CalendarMonth(2026, 12),
      );
      expect(
        amsterdam.monthOf(DateTime.utc(2026, 11, 30, 22, 30)),
        const CalendarMonth(2026, 11),
      );
    });

    test('the year rolls over with the local month', () {
      expect(
        amsterdam.monthOf(DateTime.utc(2026, 12, 31, 23, 30)),
        const CalendarMonth(2027, 1),
      );
      expect(amsterdam.dayOf(DateTime.utc(2026, 12, 31, 23, 30)),
          CalendarDay(2027, 1, 1));
    });

    test('both DST days sit in the month their date names', () {
      expect(
        amsterdam.monthOf(DateTime.utc(2026, 3, 29, 12)),
        const CalendarMonth(2026, 3),
      );
      expect(
        amsterdam.monthOf(DateTime.utc(2026, 10, 25, 12)),
        const CalendarMonth(2026, 10),
      );
    });
  });

  group('daysBetween counts calendar days, not 24-hour periods', () {
    test('the same instant is zero days apart', () {
      final instant = DateTime.utc(2026, 8, 25, 12);
      expect(amsterdam.daysBetween(instant, instant), 0);
    });

    test('23 hours across the short day is one day, not zero', () {
      // Local noon on 28 March is 11:00Z (CET); local noon on the 29th is
      // 10:00Z (CEST). 23 hours elapse; a duration-based count would floor
      // that to 0 and silently break a streak.
      final saturdayNoon = DateTime.utc(2026, 3, 28, 11);
      final sundayNoon = DateTime.utc(2026, 3, 29, 10);

      expect(sundayNoon.difference(saturdayNoon), const Duration(hours: 23));
      expect(amsterdam.daysBetween(saturdayNoon, sundayNoon), 1);
      expect(
        sundayNoon.difference(saturdayNoon).inDays,
        0,
        reason: 'the naive computation this exists to avoid',
      );
    });

    test('24 hours inside the long day is zero days, not one', () {
      // 00:30 on 25 October is CEST (22:30Z the day before); 23:30 the same
      // local evening is CET (22:30Z). Exactly 24 hours, one calendar day.
      final earlyHours = DateTime.utc(2026, 10, 24, 22, 30);
      final lateEvening = DateTime.utc(2026, 10, 25, 22, 30);

      expect(lateEvening.difference(earlyHours), const Duration(hours: 24));
      expect(amsterdam.dayOf(earlyHours), CalendarDay(2026, 10, 25));
      expect(amsterdam.dayOf(lateEvening), CalendarDay(2026, 10, 25));
      expect(amsterdam.daysBetween(earlyHours, lateEvening), 0);
      expect(
        lateEvening.difference(earlyHours).inDays,
        1,
        reason: 'the naive computation this exists to avoid',
      );
    });

    test('a run of days over the spring transition counts every one', () {
      // Friday 27 March through Wednesday 1 April, at local noon each day.
      // A streak that skipped or doubled a day here would be wrong for a week
      // before anyone could tell.
      final localNoons = <DateTime>[
        DateTime.utc(2026, 3, 27, 11),
        DateTime.utc(2026, 3, 28, 11),
        DateTime.utc(2026, 3, 29, 10),
        DateTime.utc(2026, 3, 30, 10),
        DateTime.utc(2026, 3, 31, 10),
        DateTime.utc(2026, 4, 1, 10),
      ];
      for (var i = 1; i < localNoons.length; i++) {
        expect(
          amsterdam.daysBetween(localNoons[i - 1], localNoons[i]),
          1,
          reason: 'day $i of the run',
        );
      }
      expect(amsterdam.daysBetween(localNoons.first, localNoons.last), 5);
    });

    test('it is antisymmetric and spans months and years', () {
      final august = DateTime.utc(2026, 8, 25, 12);
      final september = DateTime.utc(2026, 9, 1, 12);
      expect(amsterdam.daysBetween(august, september), 7);
      expect(amsterdam.daysBetween(september, august), -7);
      expect(
        amsterdam.daysBetween(
          DateTime.utc(2026, 12, 31, 12),
          DateTime.utc(2027, 1, 1, 12),
        ),
        1,
      );
      // 2028 is a leap year, so February has 29 days.
      expect(
        amsterdam.daysBetween(
          DateTime.utc(2028, 2, 28, 12),
          DateTime.utc(2028, 3, 1, 12),
        ),
        2,
      );
    });
  });

  group('CalendarDay arithmetic', () {
    test('addDays crosses months, years and leap days', () {
      expect(CalendarDay(2026, 8, 31).addDays(1), CalendarDay(2026, 9, 1));
      expect(CalendarDay(2026, 12, 31).addDays(1), CalendarDay(2027, 1, 1));
      expect(CalendarDay(2027, 1, 1).addDays(-1), CalendarDay(2026, 12, 31));
      expect(CalendarDay(2028, 2, 28).addDays(1), CalendarDay(2028, 2, 29));
      expect(CalendarDay(2026, 2, 28).addDays(1), CalendarDay(2026, 3, 1));
    });

    test('value equality, ordering and an ISO string', () {
      expect(CalendarDay(2026, 3, 29), CalendarDay(2026, 3, 29));
      expect(CalendarDay(2026, 3, 29).hashCode, CalendarDay(2026, 3, 29).hashCode);
      expect(CalendarDay(2026, 3, 29).compareTo(CalendarDay(2026, 3, 30)), isNegative);
      expect(CalendarDay(2026, 3, 29).toString(), '2026-03-29');
      expect(const CalendarMonth(2026, 3).toString(), '2026-03');
      expect(
        const CalendarMonth(2026, 12).compareTo(const CalendarMonth(2027, 1)),
        isNegative,
      );
    });
  });

  group('the device zone, asserted only where the host cannot change it', () {
    // Nothing in this group names a timezone. Every expectation is either an
    // invariant of the bucketing itself or is derived from `toLocal()` on the
    // spot, so the group is deterministic on a laptop in Amsterdam and on a
    // CI runner in UTC alike. What it proves is that DeviceLocalZone really
    // does follow the platform; what the Amsterdam groups above prove is that
    // the bucketing is right given a zone. Together those are the claim.
    const device = TimeBuckets.device();

    final instants = <DateTime>[
      DateTime.utc(2026, 1, 15, 23, 30),
      DateTime.utc(2026, 3, 29, 0, 30),
      DateTime.utc(2026, 3, 29, 1, 30),
      DateTime.utc(2026, 6, 15, 23, 30),
      DateTime.utc(2026, 8, 25, 12),
      DateTime.utc(2026, 10, 25, 0, 30),
      DateTime.utc(2026, 10, 25, 1, 30),
      DateTime.utc(2026, 12, 31, 23, 30),
    ];

    test('dayOf agrees with the platform conversion', () {
      for (final instant in instants) {
        final local = instant.toLocal();
        expect(
          device.dayOf(instant),
          CalendarDay(local.year, local.month, local.day),
          reason: '$instant in ${local.timeZoneName}',
        );
      }
    });

    test('monthOf agrees with the platform conversion', () {
      for (final instant in instants) {
        final local = instant.toLocal();
        expect(device.monthOf(instant), CalendarMonth(local.year, local.month));
      }
    });

    test('weekOf always starts on a Monday and ends on a Sunday', () {
      for (final instant in instants) {
        final week = device.weekOf(instant);
        expect(week.start.weekday, DateTime.monday, reason: '$instant');
        expect(week.end.weekday, DateTime.sunday, reason: '$instant');
        expect(week.start.daysUntil(week.end), 6);
        expect(week.weekNumber, inInclusiveRange(1, 53));
        expect(week.start.compareTo(device.dayOf(instant)), isNonPositive);
        expect(week.end.compareTo(device.dayOf(instant)), isNonNegative);
      }
    });

    test('daysBetween is reflexive, antisymmetric and ordered', () {
      // Deliberately *not* "consecutive instants are one day apart": two of
      // the instants above straddle a transition an hour apart and are the
      // same local day in most of the world, which is the point of them.
      for (final instant in instants) {
        expect(device.daysBetween(instant, instant), 0);
      }
      for (var i = 1; i < instants.length; i++) {
        final forwards = device.daysBetween(instants[i - 1], instants[i]);
        expect(forwards, -device.daysBetween(instants[i], instants[i - 1]));
        expect(forwards, isNonNegative, reason: 'instants are in order');
        expect(
          forwards == 0,
          device.dayOf(instants[i - 1]) == device.dayOf(instants[i]),
          reason: 'zero days apart means exactly: the same day',
        );
      }
    });
  });

  test('no metric reads the wall clock', () {
    // Phase 4's purity rule, enforced rather than asserted in a comment: a
    // function whose answer depends on when it ran cannot be pinned to a
    // fixture, and the failure mode is a test that passes until midnight.
    // Grepping the source is crude but it is the only check that catches the
    // reintroduction rather than the first symptom, and it covers the whole
    // directory so Tasks 2 onward inherit it without editing this test.
    //
    // Whole-line comments are stripped first, since the doc comments in
    // time_buckets.dart explain the rule and would otherwise trip it.
    final sources = Directory('lib/metrics')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    expect(sources, isNotEmpty, reason: 'run from the package root');

    for (final source in sources) {
      final code = source
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      expect(code, isNot(contains('DateTime.now(')), reason: source.path);
    }
  });

  group('addMonthsClamped', () {
    test('keeps the day of month where the target month is long enough', () {
      expect(CalendarDay(2026, 8, 15).addMonthsClamped(-1),
          CalendarDay(2026, 7, 15));
      expect(CalendarDay(2026, 8, 15).addMonthsClamped(1),
          CalendarDay(2026, 9, 15));
    });

    test('clamps rather than overshooting into the following month', () {
      // The reason this is not plain arithmetic: CalendarDay normalises an
      // out-of-range date forward, so 31 February would become 3 March and a
      // caller stepping months would never leave March.
      expect(CalendarDay(2026, 3, 31).addMonthsClamped(-1),
          CalendarDay(2026, 2, 28));
    });

    test('clamps to the 29th in a leap February', () {
      expect(CalendarDay(2028, 3, 31).addMonthsClamped(-1),
          CalendarDay(2028, 2, 29));
    });

    test('crosses a year boundary in both directions', () {
      expect(CalendarDay(2026, 1, 15).addMonthsClamped(-1),
          CalendarDay(2025, 12, 15));
      expect(CalendarDay(2026, 12, 15).addMonthsClamped(1),
          CalendarDay(2027, 1, 15));
    });

    test('zero is identity', () {
      expect(CalendarDay(2026, 3, 31).addMonthsClamped(0),
          CalendarDay(2026, 3, 31));
    });
  });

}
