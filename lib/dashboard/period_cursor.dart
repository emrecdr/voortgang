import '../metrics/reports.dart';
import '../metrics/time_buckets.dart';

/// Which period the dashboard is looking at, and how it moves.
///
/// The screen used to render whatever bucket `DateTime.now()` fell in, with
/// no way to ask about yesterday. The engine never had that limitation —
/// `dailyReport`, `weeklyReport` and `monthlyReport` all take the bucket as
/// an optional argument — so the restriction lived entirely in the UI.
///
/// A cursor rather than three nullable fields, because switching Day → Week
/// has to decide *which* week, and the honest answer depends on where you
/// were: from 12 August it should be the week containing 12 August, not this
/// week. Keeping the anchor day and deriving the other buckets from it is
/// what makes that fall out rather than needing a rule.
class PeriodCursor {
  /// The day the cursor sits on. Week and month are derived from it.
  final CalendarDay anchor;

  final ReportPeriod period;

  const PeriodCursor({required this.anchor, required this.period});

  /// Starts on the week [now] falls in, which is what a dashboard opens to.
  ///
  /// Not on the day: the header above it is about today, so the day's card
  /// said the same minutes and questions a second time, and the one sentence
  /// that says what to do about them stood a tap away on the week's.
  factory PeriodCursor.now(TimeBuckets buckets, DateTime now) =>
      PeriodCursor(anchor: buckets.dayOf(now), period: ReportPeriod.week);

  /// The week the anchor falls in.
  ///
  /// Took a `TimeBuckets` it never read. The zone genuinely does not matter
  /// here — [anchor] is already a local calendar day — and a parameter
  /// claiming a dependency the code does not have invites a caller to believe
  /// the zone is being honoured somewhere it is not.
  IsoWeek get week => IsoWeek.containing(anchor);

  /// The month the anchor falls in.
  CalendarMonth get month => CalendarMonth(anchor.year, anchor.month);

  /// One period earlier or later, in whatever unit is selected.
  ///
  /// Steps the *anchor* by the selected unit, so moving a week and then
  /// switching to Day lands on the same weekday a week ago rather than on
  /// some arbitrary day of that week.
  PeriodCursor step(int delta) => PeriodCursor(
        period: period,
        anchor: switch (period) {
          ReportPeriod.day => anchor.addDays(delta),
          ReportPeriod.week => anchor.addDays(delta * 7),
          ReportPeriod.month => anchor.addMonthsClamped(delta),
        },
      );

  /// Switches unit without moving in time.
  PeriodCursor withPeriod(ReportPeriod next) =>
      PeriodCursor(anchor: anchor, period: next);

  /// Whether stepping forward would leave the record entirely.
  ///
  /// Compared on the *bucket*, not the day: on 26 August the month cursor is
  /// already inside the current month, so "next" is disabled even though 26
  /// August is not the 31st. Comparing days would leave a Next button that
  /// looked live and moved into a month with nothing in it.
  bool isAtOrAfter(TimeBuckets buckets, DateTime now) {
    final today = buckets.dayOf(now);
    return switch (period) {
      ReportPeriod.day => anchor.compareTo(today) >= 0,
      ReportPeriod.week =>
        week.compareTo(IsoWeek.containing(today)) >= 0,
      ReportPeriod.month =>
        month.compareTo(CalendarMonth(today.year, today.month)) >= 0,
    };
  }


  @override
  bool operator ==(Object other) =>
      other is PeriodCursor &&
      other.anchor == anchor &&
      other.period == period;

  @override
  int get hashCode => Object.hash(anchor, period);

  @override
  String toString() => 'PeriodCursor($anchor, ${period.label})';
}
