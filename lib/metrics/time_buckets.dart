/// Placing an instant on a calendar, in the timezone the child actually lives
/// in.
///
/// Layer 5 begins here, and it begins with dates rather than metrics because
/// every metric spec §6 asks for is a *bucketed* one — minutes today, accuracy
/// this week, questions this month, a streak of consecutive days. None of
/// those questions can be answered until "which day is this" has an exact
/// answer, and in a country that observes DST that question is harder than it
/// looks. Four decisions shaped this file.
///
/// **The instant is UTC; the bucket is local.** `ExerciseAttempt.finishedAt`
/// is parsed from an ISO string ending in `Z`, so an attempt finished at
/// 00:30 on a Dutch summer evening carries `22:30Z` *the previous date*.
/// Bucketing that value by its own fields would file a quarter of a typical
/// evening's practice under yesterday. Every entry point here therefore
/// converts before it reads a single field, and there is no overload that
/// skips the conversion — the conversion is not a step a caller can forget,
/// because callers do forget.
///
/// **A day is a calendar date, not 24 hours.** Sunday 2026-03-29 is 23 hours
/// long in Amsterdam and Sunday 2026-10-25 is 25. Any arithmetic of the form
/// `difference(a, b).inDays` is therefore wrong twice a year: it reports 0
/// across the short day when a boundary really was crossed, and 1 across the
/// long day when none was. So nothing here subtracts instants. Instants are
/// resolved to calendar dates *first*, and all counting happens between dates
/// — see [CalendarDay.daysUntil], which is what makes a streak survive March.
///
/// **The zone is injected, not ambient.** `DateTime.toLocal()` reads the
/// host's timezone, which is the right answer in production and an
/// untestable one in a suite: an assertion about Amsterdam passes on a laptop
/// in Amsterdam and fails in UTC CI, and a test that only passes in one
/// timezone is not evidence of anything. [LocalZone] is the seam.
/// [DeviceLocalZone] is what the app uses and is still exactly the built-in
/// conversion the plan asked for; the DST tests supply their own Amsterdam
/// rule and so assert the same thing everywhere. The cost is one indirection
/// and one small honesty: the tests prove the *bucketing* is right given a
/// zone, and separately that [DeviceLocalZone] agrees with `toLocal()`. They
/// do not re-prove Dart's tz database.
///
/// **Nothing here reads the clock.** No `DateTime.now()`, at any depth. "Is
/// today a practice day" is a question about a reference instant the caller
/// supplies, not about when the function happened to run; the alternative is
/// a metric whose expected value changes at midnight, which cannot be pinned
/// to a fixture. Phase 4's purity rule starts in this file.
library;

/// The rule mapping an instant onto a wall clock.
///
/// One method, and deliberately this one. The tempting shape is
/// wall-clock-to-instant — "when was local midnight?" — and it is the shape
/// that has no total answer: on 2026-03-29 the wall clock 02:30 never occurs
/// in Amsterdam, and on 2026-10-25 it occurs twice. Instant-to-offset is
/// total. Every instant that has ever existed has exactly one offset, the
/// repeated hour included, so no implementation of this interface ever has to
/// return null or pick a winner.
abstract interface class LocalZone {
  /// How far ahead of UTC the wall clock stands at [instant].
  ///
  /// Asked about a moment, not about a date, because that is the only form of
  /// the question with a unique answer during a transition hour.
  Duration offsetAt(DateTime instant);
}

/// The zone the device is set to. What the app runs on.
///
/// Delegates to Dart's own `toLocal()`, which reads the platform tz database,
/// so historical and future DST rules are the OS's problem rather than a
/// table in this repository that would rot the next time the EU revisits
/// summer time. Following the device is also the behaviour a family app
/// wants: the numbers should mean what they mean to the person holding the
/// phone. A child practising at 00:15 on holiday in Athens has that attempt
/// filed under the Athens date, which is the date they would name if asked.
///
/// The flip side is that a report is not zone-stable — travel far enough and
/// yesterday's totals can shift by an attempt. Spec §6 chose device-local
/// with both eyes open, and for one household in one country the alternative
/// (pinning Europe/Amsterdam, which needs a bundled tz database and a package
/// to read it) buys nothing.
final class DeviceLocalZone implements LocalZone {
  const DeviceLocalZone();

  @override
  Duration offsetAt(DateTime instant) => instant.toLocal().timeZoneOffset;
}

/// A zone with one offset and no transitions.
///
/// Exists for tests, and says so rather than pretending otherwise: it is what
/// lets a case that has nothing to do with DST — "23:59 belongs to today" —
/// be stated without dragging a transition table in, and what lets `UTC` be
/// named as a zone at all. Production uses [DeviceLocalZone].
final class FixedOffsetZone implements LocalZone {
  /// How far ahead of UTC this zone always stands. Negative for the Americas.
  final Duration offset;

  const FixedOffsetZone(this.offset);

  /// UTC itself.
  static const FixedOffsetZone utc = FixedOffsetZone(Duration.zero);

  @override
  Duration offsetAt(DateTime instant) => offset;

  @override
  String toString() => 'FixedOffsetZone($offset)';
}

/// A date on a calendar: a year, a month and a day, with no time and no zone.
///
/// The type exists to make a category error impossible to write. "The day an
/// attempt belongs to" is not a moment — it has no hour, and asking what
/// instant it started at only has an answer once a zone is named. Modelling
/// it as a `DateTime` invites exactly the arithmetic that breaks on the two
/// transition days, because a `DateTime` offers `.add(Duration(days: 1))` and
/// that operation does not mean "tomorrow".
///
/// Internally a date *is* stored as a UTC midnight, which sounds like the
/// mistake just described and is the opposite of it. The zone was already
/// resolved before this object was constructed; UTC here is not a claim about
/// where anyone is, it is a calendar with no transitions in it, which makes
/// `+ 24 hours` and `next day` the same operation again and hands the
/// weekday and the leap years to code that is already correct.
final class CalendarDay implements Comparable<CalendarDay> {
  /// Midnight UTC on this date. See the class doc for why UTC.
  final DateTime _midnight;

  /// Out-of-range values normalise the way `DateTime.utc` normalises them, so
  /// `CalendarDay(2026, 12, 32)` is 2027-01-01 rather than an error. That is
  /// what makes [addDays] month- and year-crossing without a special case.
  CalendarDay(int year, int month, int day)
    : _midnight = DateTime.utc(year, month, day);

  CalendarDay._(this._midnight);

  /// Reads back what [toString] writes, or null for anything else.
  static CalendarDay? tryParse(String text) {
    final at = DateTime.tryParse(text);
    return at == null ? null : CalendarDay(at.year, at.month, at.day);
  }

  int get year => _midnight.year;
  int get month => _midnight.month;
  int get day => _midnight.day;

  /// `DateTime.monday` (1) through `DateTime.sunday` (7).
  int get weekday => _midnight.weekday;

  /// The date [days] later, or earlier when negative.
  ///
  /// Exact across DST because the underlying value is UTC: there is no
  /// 23-hour day in the calendar this is counted on, only in the one people
  /// live in, and the two were separated on the way in.
  CalendarDay addDays(int days) =>
      CalendarDay._(_midnight.add(Duration(days: days)));

  /// The same day-of-month [months] later, clamped to the month's length.
  ///
  /// The counterpart to [addDays], and the reason it is separate: 31 March
  /// minus one month has no 31 February to land on. This class normalises an
  /// out-of-range date *forward*, so the naive arithmetic lands on 3 March —
  /// which for a caller stepping through months means the month never
  /// changed, and a Previous control that appears not to work.
  ///
  /// Clamping to the last valid day keeps the month moving, which is what
  /// anything counting in months is actually asking for. February in a leap
  /// year falls out of [CalendarMonth.lastDay] rather than out of a table of
  /// month lengths kept here.
  CalendarDay addMonthsClamped(int months) {
    final target = CalendarMonth(year, month).addMonths(months);
    final lastDay = target.lastDay.day;
    return CalendarDay(
      target.year,
      target.month,
      day <= lastDay ? day : lastDay,
    );
  }

  /// Whole calendar days from this date to [other]; negative if [other] is
  /// earlier.
  ///
  /// This, and not any subtraction of instants, is what a streak counts. Two
  /// attempts 23 hours apart are on consecutive days if a local midnight fell
  /// between them, and on the same day if one did not; only a comparison of
  /// dates knows which.
  int daysUntil(CalendarDay other) =>
      other._midnight.difference(_midnight).inDays;

  @override
  int compareTo(CalendarDay other) => _midnight.compareTo(other._midnight);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CalendarDay && other._midnight == _midnight;

  @override
  int get hashCode => _midnight.hashCode;

  /// ISO 8601 date, so a failing expectation reads as `2026-03-29` rather
  /// than as an object identity.
  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';
}

/// One ISO 8601 week: Monday through Sunday.
///
/// ISO rather than a locale's idea of a week, and the difference is not
/// cosmetic. A week that started on Sunday would put a Sunday evening's
/// practice at the *start* of the coming week rather than the end of the one
/// being reported, which is the opposite of how the household experienced it.
///
/// Identity is the Monday it starts on, which is the only field bucketing
/// needs. [weekYear] and [weekNumber] are derived for display and they are
/// the reason this is a type rather than a bare [CalendarDay]: the week
/// containing 2027-01-01 is *2026*-W53, and a report that labelled it 2027-W1
/// would be wrong in a way nobody notices until the year-end summary is
/// missing four days.
final class IsoWeek implements Comparable<IsoWeek> {
  /// The Monday this week begins on.
  final CalendarDay start;

  IsoWeek._(this.start);

  /// The week containing [day].
  ///
  /// The counterpart to [addWeeks], and it exists for the same reason: a
  /// caller holding a calendar day should not have to invent an instant to
  /// ask which week it falls in. Navigation needs exactly this — the cursor
  /// keeps an anchor day so that switching Day → Week shows the week that
  /// day belongs to rather than jumping to today's.
  ///
  /// ISO weeks start on Monday, so this walks back to the Monday on or
  /// before [day]. `weekday` is 1 for Monday, hence the subtraction of one.
  factory IsoWeek.containing(CalendarDay day) =>
      IsoWeek._(day.addDays(1 - day.weekday));

  /// The Sunday this week ends on.
  CalendarDay get end => start.addDays(6);

  /// The week [weeks] later, or earlier when negative.
  ///
  /// Exists because a report needs the week *before* the one it is about and
  /// has no instant to ask [TimeBuckets.weekOf] for. Going back through an
  /// instant would mean inventing one — noon on the Monday, say — and then
  /// converting it in a zone that may be fourteen hours from UTC, which lands
  /// on the wrong date for exactly the households furthest from Greenwich.
  /// Stepping seven days on the transition-free calendar [CalendarDay] keeps
  /// has no such failure mode.
  IsoWeek addWeeks(int weeks) => IsoWeek._(start.addDays(weeks * 7));

  /// The Thursday, which is what decides [weekYear] and [weekNumber].
  ///
  /// ISO 8601 defines week 1 as the one containing the year's first Thursday,
  /// which is equivalent to saying a week belongs to whichever year holds its
  /// Thursday. Every boundary oddity — a week owned by the previous year, a
  /// 53-week year — falls out of that one rule, so the rule is applied once
  /// here rather than being special-cased twice below.
  CalendarDay get _thursday => start.addDays(3);

  /// The year this week belongs to, which is not always the year its Monday
  /// falls in.
  int get weekYear => _thursday.year;

  /// 1 through 52, or 53 in a long year such as 2026.
  int get weekNumber {
    final thursday = _thursday;
    final dayOfYear = CalendarDay(thursday.year, 1, 1).daysUntil(thursday);
    return dayOfYear ~/ 7 + 1;
  }

  @override
  int compareTo(IsoWeek other) => start.compareTo(other.start);

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is IsoWeek && other.start == start;

  @override
  int get hashCode => start.hashCode;

  @override
  String toString() =>
      '${weekYear.toString().padLeft(4, '0')}-'
      'W${weekNumber.toString().padLeft(2, '0')}';
}

/// One calendar month.
final class CalendarMonth implements Comparable<CalendarMonth> {
  final int year;

  /// 1 through 12, matching `DateTime.month`.
  final int month;

  const CalendarMonth(this.year, this.month);

  /// The first of the month.
  CalendarDay get firstDay => CalendarDay(year, month, 1);

  /// The last day of the month, whichever length this one is.
  ///
  /// Day zero of the following month, which is how [CalendarDay] normalises
  /// an out-of-range date — so February in a leap year falls out of the
  /// calendar rather than out of a table of month lengths kept here.
  CalendarDay get lastDay => CalendarDay(year, month + 1, 0);

  /// The month [months] later, or earlier when negative.
  ///
  /// Handed to `DateTime.utc`, which normalises an out-of-range month the way
  /// [CalendarDay] relies on for out-of-range days — so December + 1 and
  /// January - 1 cross the year without a special case, and in the direction
  /// arithmetic on a raw month number gets wrong.
  CalendarMonth addMonths(int months) {
    final shifted = DateTime.utc(year, month + months);
    return CalendarMonth(shifted.year, shifted.month);
  }

  @override
  int compareTo(CalendarMonth other) =>
      year != other.year ? year.compareTo(other.year) : month.compareTo(other.month);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CalendarMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';
}

/// Puts instants into day, week and month buckets in a given zone.
///
/// Construct once per report and pass it down. The zone is a constructor
/// argument rather than a parameter on every method so that a single call
/// site cannot bucket half a report in one zone and half in another — with
/// per-call zones that is a plausible-looking mistake, and its symptom is a
/// week total that does not equal the sum of its days.
final class TimeBuckets {
  final LocalZone zone;

  const TimeBuckets(this.zone);

  /// What the app uses: the timezone the device is set to, per spec §6.
  const TimeBuckets.device() : zone = const DeviceLocalZone();

  /// The wall clock at [instant], as fields on a value whose `isUtc` flag is
  /// **a lie** — which is why this is private and why nothing returns it.
  ///
  /// It is built by adding the zone's offset to the true UTC instant, so its
  /// `.year`/`.month`/`.day`/`.hour` read as the local date and time while
  /// the flag still says UTC. Kept that way on purpose: a local-flagged
  /// `DateTime` re-derives its fields through the *host* zone, which would
  /// undo the injection this whole file rests on. Only [CalendarDay] and
  /// [CalendarMonth] are built from it, and both take fields, never the
  /// instant.
  DateTime _wallClock(DateTime instant) {
    // toUtc() first, because callers pass both kinds: `finishedAt` arrives
    // UTC from the parser, while drift hands `observedAt` back local.
    final utc = instant.toUtc();
    return utc.add(zone.offsetAt(utc));
  }

  /// The local date [instant] falls on.
  ///
  /// 23:59 local is today and 00:00 local is tomorrow, which is the whole
  /// contract, and it holds on the two days a year that are not 24 hours long
  /// because the offset is looked up per instant rather than per date.
  CalendarDay dayOf(DateTime instant) {
    final wall = _wallClock(instant);
    return CalendarDay(wall.year, wall.month, wall.day);
  }

  /// What a wall clock in this zone read at [instant], as hour and minute.
  ///
  /// A record rather than a `DateTime`, deliberately. A `DateTime` carrying
  /// local wall-clock fields while tagged UTC is exactly the footgun
  /// `_wallClock` is private to avoid — nothing downstream can mistake this
  /// pair for an instant and go on doing arithmetic with it.
  ///
  /// Correct across a transition for the same reason [dayOf] is: the offset is
  /// looked up per instant, so 02:30 on the morning the clocks go back reads
  /// as whichever 02:30 it actually was.
  ({int hour, int minute}) clockAt(DateTime instant) {
    final wall = _wallClock(instant);
    return (hour: wall.hour, minute: wall.minute);
  }

  /// The ISO week (Monday–Sunday) [instant] falls in.
  IsoWeek weekOf(DateTime instant) {
    final day = dayOf(instant);
    // weekday is 1 on Monday, so this steps back 0 days on a Monday and 6 on
    // a Sunday.
    return IsoWeek._(day.addDays(DateTime.monday - day.weekday));
  }

  /// The local month [instant] falls in.
  CalendarMonth monthOf(DateTime instant) {
    final wall = _wallClock(instant);
    return CalendarMonth(wall.year, wall.month);
  }

  /// Whole local days from [a] to [b]; negative if [b] is earlier.
  ///
  /// Same day is 0, next day is 1, regardless of how many hours actually
  /// elapsed. On 2026-10-25 two attempts a full 24 hours apart can both be
  /// the same local day, and on 2026-03-29 two attempts 23 hours apart are
  /// two days; a duration-based version gets both backwards, and a streak
  /// built on it either breaks or double-counts once each spring and autumn.
  int daysBetween(DateTime a, DateTime b) => dayOf(a).daysUntil(dayOf(b));
}
