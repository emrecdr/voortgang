/// Turning numbers and dates into English, once.
///
/// Layer 6's phrasing lived in four files — `dashboard/trends.dart`,
/// `dashboard/focus.dart`, `dashboard/header.dart` and `export/pdf_export.dart`
/// — each having grown its own copy as it was written. `header.dart` said so
/// at the time and named its own expiry condition: "lifting these into a
/// shared module is the right move once all three exist". All three exist, and
/// the PDF is a fourth.
///
/// It was not free duplication. Three concrete symptoms:
///
/// 1. **`_monthNames` meant different things in different files** —
///    abbreviated in `trends.dart` and `header.dart`, spelled out in
///    `focus.dart`. One dashboard screen therefore showed "18–24 Aug" in a
///    panel title beside "Last missed a question on 24 August" in a tile.
///    Nobody chose that; it fell out of two files defining the same constant.
/// 2. **`_plural` had two implementations** producing the same output by
///    different routes, which is a coin-flip about which one a later fix
///    lands in.
/// 3. **One copy had already drifted.** `pdf_export.dart` printed "No
///    practice at all in the stretch before to compare with" where the
///    dashboard names the actual dates — against the PDF's own stated policy
///    that "the date is always written out in full".
///
/// Layer 6, deliberately, and in its own directory rather than under
/// `dashboard/`: `export/` is the other consumer and neither should import
/// the other. Nothing here reads a clock or takes a locale, and nothing here
/// *builds* a report — it names metrics value types ([CalendarDay],
/// [BaselineGap]) only in order to turn them into words, and stops there.
///
/// That boundary is drawn where it is because the first version of this file
/// drew it at "knows what a report is", and two more duplicated helpers
/// survived the consolidation on the strength of it: [comparisonPhrase] and
/// [noBaselineReason] existed byte-for-byte, doc comments included, in both
/// `trends.dart` and `pdf_export.dart`. Taking a domain enum as an argument
/// is not the same as depending on the engine that produces it.
library;

import '../metrics/reports.dart';
import '../metrics/time_buckets.dart';

/// How much of a month name to write.
///
/// A parameter rather than two tables, because the choice is per surface and
/// not per file. The screen is compact — panel titles sit beside numbers and
/// a spelled-out month pushes the figure off a phone. A document is not: a
/// PDF read next April has no context to supply a year or resolve "Aug", and
/// `pdf_export.dart` argues that at length.
enum MonthStyle {
  /// "Aug". The dashboard.
  short,

  /// "August". Exports.
  full,
}

const _shortMonths = <String>[
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

const _fullMonths = <String>[
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

const _weekdays = <String>[
  'Monday', 'Tuesday', 'Wednesday', 'Thursday',
  'Friday', 'Saturday', 'Sunday',
];

/// English month names, hand-written rather than taken from `intl`.
///
/// A month name is not worth a dependency, and the app's own copy is English
/// throughout while the topic and subject titles it renders are Dutch — those
/// are StudyGo's. A Dutch month inside an English sentence would read worse
/// than either language used consistently.
String monthName(int month, [MonthStyle style = MonthStyle.short]) =>
    (style == MonthStyle.full ? _fullMonths : _shortMonths)[month - 1];

/// The weekday, spelled out.
String weekdayName(CalendarDay day) => _weekdays[day.weekday - 1];

/// "25 Aug", or "25 Aug 2025" when the year needs saying.
///
/// [relativeTo] suppresses the year when it matches, which is the common case
/// and the one where printing it is noise. Pass null — or [alwaysYear] — to
/// force it, which is what a document wants.
String dayLabel(
  CalendarDay day, {
  CalendarDay? relativeTo,
  MonthStyle style = MonthStyle.short,
  bool alwaysYear = false,
}) {
  final label = '${day.day} ${monthName(day.month, style)}';
  final sameYear = relativeTo != null && day.year == relativeTo.year;
  return alwaysYear || !sameYear ? '$label ${day.year}' : label;
}

/// How someone would say the day out loud: "today", "yesterday", "Sunday",
/// or a date once it is far enough back to need one.
///
/// A weekday is only unambiguous inside a week. On the eighth day "Sunday"
/// means two different Sundays, so it becomes a date.
String relativeDayName(CalendarDay day, {required CalendarDay relativeTo}) {
  final ago = day.daysUntil(relativeTo);
  if (ago == 0) return 'today';
  if (ago == 1) return 'yesterday';
  if (ago >= 2 && ago <= 6) return weekdayName(day);
  return dayLabel(day, relativeTo: relativeTo);
}

/// The same, in a form that can end a sentence: "today", "on Sunday".
String relativeDayPhrase(CalendarDay day, {required CalendarDay relativeTo}) {
  final name = relativeDayName(day, relativeTo: relativeTo);
  return name == 'today' ? name : 'on $name';
}

/// "25 Aug", "1–28 Jul", "29 Jul – 25 Aug", "29 Dec 2025 – 4 Jan 2026".
///
/// Inclusive at both ends, as every day pair in `reports.dart` is. The year
/// appears once when both ends share it and twice when they do not.
/// [relativeTo] drops the year when the whole range sits inside it, which is
/// what a screen wants — a panel titled "17–23 Aug 2026" spends four
/// characters telling a parent what month they are in. Omit it, as a document
/// does, and the year is always printed: a PDF read next April has nothing
/// beside it to supply one from.
String dayRange(
  CalendarDay first,
  CalendarDay last, {
  CalendarDay? relativeTo,
  MonthStyle style = MonthStyle.short,
}) {
  final sameYear = first.year == last.year;

  // Decided once, here, rather than left to each `dayLabel` call to infer.
  // `dayLabel` prints the year whenever it has no reference to compare
  // against — the right default for a lone date, and the wrong one for the
  // second half of a range whose first half already said the year.
  final withYear = !sameYear ||
      relativeTo == null ||
      first.year != relativeTo.year;

  String label(CalendarDay day) =>
      '${day.day} ${monthName(day.month, style)}${withYear ? ' ${day.year}' : ''}';

  if (first == last) return label(first);

  if (!sameYear) {
    // Both years, because they differ and neither can be inferred.
    return '${first.day} ${monthName(first.month, style)} ${first.year} – '
        '${label(last)}';
  }
  if (first.month == last.month) {
    // "1–28 Jul": the month is said once, so only the leading number varies.
    return '${first.day}–${label(last)}';
  }
  return '${first.day} ${monthName(first.month, style)} – ${label(last)}';
}

/// "1 question" / "12 questions".
///
/// English only. The app has no locale yet and inventing one here would be a
/// decision made in the wrong file.
String plural(int count, String noun) =>
    count == 1 ? '1 $noun' : '$count ${noun}s';

/// A fraction as whole percent.
///
/// Display rounding, which `metric_types.dart` and `trend_types.dart` both
/// decline to do and leave to this layer.
String percent(double fraction) => '${(fraction * 100).round()}%';

/// A span of practice, in words.
///
/// Never rounds a real session down to "0 minutes". `metric_types.dart` keeps
/// `timeSpent` exact to the second precisely so this layer can decide, and a
/// forty-second session arriving as a zero would answer the app's first
/// question wrongly.
String minutesPhrase(Duration spent) {
  if (spent == Duration.zero) return 'no minutes';
  if (spent.inMinutes == 0) return 'under a minute';
  return plural(spent.inMinutes, 'minute');
}

/// "up from no minutes", "down from 12 questions", "the same as 4 questions".
///
/// [now] and [before] are the values *as they will be printed*, not the exact
/// deltas the report carries — which is why this takes two numbers rather
/// than a `PeriodChange`. Eighteen minutes thirty against eighteen minutes
/// ten is a positive delta and renders as "18, up from 18", reading as a bug
/// in the app rather than as rounding. The word and the numbers beside it
/// have to agree on screen.
String comparisonPhrase({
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
///
/// [previousRange] names the period instead of leaving it at "no comparison
/// available". `PeriodComparison` carries the previous period's days on the
/// base class rather than only on `PeriodChange` for exactly this sentence.
String noBaselineReason(BaselineGap gap, String previousRange) => switch (gap) {
  BaselineGap.noRecord =>
    'Nothing has been synced yet, so there is nothing to compare with.',
  BaselineGap.stillRunning =>
    '$previousRange has not happened yet, so there is nothing to compare '
        'with.',
  BaselineGap.recordBeginsLater =>
    'This app has no record reaching back to $previousRange, so there is '
        'nothing to compare with.',
};
