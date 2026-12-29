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

/// Re-exported so a caller needs one import for phrasing. The reading itself
/// is `html.dart`, which is shared with the widget that renders spans.
export 'html.dart' show plainText, hasDrawing;

import '../l10n/app_localizations.dart';
import 'html.dart';

import '../metrics/goal.dart';
import '../metrics/metric_types.dart';
import '../metrics/practice_detail.dart';
import '../metrics/reports.dart';
import '../metrics/time_buckets.dart';
import '../metrics/trend_types.dart';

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

/// English month names, hand-written rather than taken from `intl`.
///
/// A month name is not worth a dependency, and the app's own copy is English
/// throughout while the topic and subject titles it renders are Dutch — those
/// are StudyGo's. A Dutch month inside an English sentence would read worse
/// than either language used consistently.
String monthName(AppLocalizations l, int month,
        [MonthStyle style = MonthStyle.short]) =>
    style == MonthStyle.full ? _fullMonth(l, month) : _shortMonth(l, month);

String _shortMonth(AppLocalizations l, int m) => switch (m) {
      1 => l.monthShort1, 2 => l.monthShort2, 3 => l.monthShort3,
      4 => l.monthShort4, 5 => l.monthShort5, 6 => l.monthShort6,
      7 => l.monthShort7, 8 => l.monthShort8, 9 => l.monthShort9,
      10 => l.monthShort10, 11 => l.monthShort11, _ => l.monthShort12,
    };

String _fullMonth(AppLocalizations l, int m) => switch (m) {
      1 => l.monthFull1, 2 => l.monthFull2, 3 => l.monthFull3,
      4 => l.monthFull4, 5 => l.monthFull5, 6 => l.monthFull6,
      7 => l.monthFull7, 8 => l.monthFull8, 9 => l.monthFull9,
      10 => l.monthFull10, 11 => l.monthFull11, _ => l.monthFull12,
    };

/// The weekday, spelled out, in [l]'s language.
///
/// **Not `intl`'s `DateFormat.EEEE`, which was tried first and reverted.**
/// `DateFormat` resolves its names from a global table that
/// `initializeDateFormatting` populates, so it throws `LocaleDataException`
/// until something has done that — and the something is normally
/// `GlobalMaterialLocalizations`, which needs a widget tree. This file is
/// documented as pure, and `pdf_export.dart` calls it with no widget tree at
/// all. Ambient global state is exactly what the rest of this layer refuses:
/// the clock is passed in, the locale is passed in, and now so are the names.
///
/// Seven strings in the bundle beside every other string is also simply
/// where a reader would look for them.
String weekdayName(AppLocalizations l, CalendarDay day) => switch (day.weekday) {
      DateTime.monday => l.weekday1,
      DateTime.tuesday => l.weekday2,
      DateTime.wednesday => l.weekday3,
      DateTime.thursday => l.weekday4,
      DateTime.friday => l.weekday5,
      DateTime.saturday => l.weekday6,
      _ => l.weekday7,
    };

/// The single letter under a mark in the week strip.
///
/// Not `weekdayName(day)[0]`, which would be the same expression written
/// twice and is exactly how the month tables drifted apart before
/// `copy.dart` existed — but also because the letters are not unique.
/// M T W T F S S has two Ts and two Ss, and a reader resolves them by
/// position rather than by letter. That is fine for a fixed Monday-first row
/// and is the reason this is not offered as a general abbreviation: it only
/// works in a context that supplies the order.
String weekdayInitial(AppLocalizations l, CalendarDay day) =>
    weekdayName(l, day).substring(0, 1);

/// The week's practice as a sentence, when no aim has been set.
///
/// The strip already shows which days; this says how many, because reading a
/// count off seven marks is work a sentence can do instead. Phrased as an
/// observation rather than as progress towards anything — there is no target
/// here to be short of, and inventing one in the wording would be the nagging
/// `PracticeGoal` refuses.
///
/// Says "so far" only while the week is unfinished. Once it has ended "three
/// days so far" implies a fourth that is no longer possible — which is why
/// the two cases are separate messages rather than one with a suffix: Dutch
/// does not attach that idea in the same place English does. Sunday is not
/// the end; see [PracticeWeek.over].
String practiceWeekSummary(AppLocalizations l, PracticeWeek week) =>
    week.over
        ? l.practiceWeekSummaryOver(week.daysPractised)
        : l.practiceWeekSummary(week.daysPractised);

/// [counted], a sentence about [week], with how far it was counted when
/// nobody has looked since [lastChecked] — or that instead, when nobody has
/// looked this week at all.
///
/// "No finished exercise yet this week", days after the last answer, is about
/// this app and not about the child.
String asFarAsChecked(AppLocalizations l, String counted, PracticeWeek week,
    CalendarDay? lastChecked) {
  if (lastChecked == null || lastChecked.compareTo(week.through) >= 0) {
    return counted;
  }
  if (_notCheckedYet(week, lastChecked)) return l.weekNotChecked;
  // Measured from the last day of a week that is over, "yesterday" would be
  // that week's Saturday, and is read as the day before today.
  final day = week.over
      ? dayLabel(l, lastChecked, relativeTo: week.through)
      : relativeDayName(l, lastChecked, relativeTo: week.through);
  return '$counted ${l.countedUpTo(day)}';
}

/// Whether nobody has looked at [week] at all, so that nothing about it is
/// known: not its days and not its minutes.
bool _notCheckedYet(PracticeWeek week, CalendarDay? lastChecked) =>
    !week.over &&
    lastChecked != null &&
    lastChecked.compareTo(week.week.start) < 0;

/// What the strip is showing, for a reader who cannot see it.
///
/// One label for the row rather than seven, because a screen reader working
/// through "Monday, practised. Tuesday, practised. Wednesday, not practised…"
/// takes seven times as long to deliver what the eye gets at a glance. Names
/// the days that happened, which is the shorter list on most weeks and the
/// one the strip is for.
///
/// Days that have not arrived are excluded rather than described as unpractised
/// — the distinction the strip draws visually has to survive into the label,
/// or a Thursday would be read out as four failures.
String practiceWeekLabel(AppLocalizations l, PracticeWeek week) {
  final names = [
    for (final day in week.days)
      if (week.practisedOn(day)) weekdayName(l, day),
  ];
  if (names.isEmpty) return l.practiceWeekLabelNone;
  if (names.length == 1) return l.practiceWeekLabelOne(names.single);
  final last = names.removeLast();
  return l.practiceWeekLabelMany(names.join(', '), last);
}

/// "25 Aug", or "25 Aug 2025" when the year needs saying.
///
/// [relativeTo] suppresses the year when it matches, which is the common case
/// and the one where printing it is noise. Pass null — or [alwaysYear] — to
/// force it, which is what a document wants.
String dayLabel(
  AppLocalizations l,
  CalendarDay day, {
  CalendarDay? relativeTo,
  MonthStyle style = MonthStyle.short,
  bool alwaysYear = false,
}) {
  final month = monthName(l, day.month, style);
  final sameYear = relativeTo != null && day.year == relativeTo.year;
  return alwaysYear || !sameYear
      ? l.dayMonthYear(day.day, month, day.year)
      : l.dayMonth(day.day, month);
}

/// How someone would say the day out loud: "today", "yesterday", "Sunday",
/// or a date once it is far enough back to need one.
///
/// A weekday is only unambiguous inside a week. On the eighth day "Sunday"
/// means two different Sundays, so it becomes a date.
String relativeDayName(AppLocalizations l, CalendarDay day,
    {required CalendarDay relativeTo}) {
  final ago = day.daysUntil(relativeTo);
  if (ago == 0) return l.today;
  if (ago == 1) return l.yesterday;
  if (ago >= 2 && ago <= 6) return weekdayName(l, day);
  return dayLabel(l, day, relativeTo: relativeTo);
}

/// The same, in a form that can end a sentence: "today", "on Sunday".
String relativeDayPhrase(AppLocalizations l, CalendarDay day,
    {required CalendarDay relativeTo}) {
  // The day-count decides, not the rendered string. This used to compare the
  // result to the literal 'today' — correct in English and silently wrong in
  // every other language, where the check would never match and every day
  // would get the preposition.
  final ago = day.daysUntil(relativeTo);
  final name = relativeDayName(l, day, relativeTo: relativeTo);
  return ago == 0 ? name : l.onDay(name);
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
  AppLocalizations l,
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
  final withYear =
      !sameYear || relativeTo == null || first.year != relativeTo.year;

  String label(CalendarDay day) {
    final month = monthName(l, day.month, style);
    return withYear
        ? l.dayMonthYear(day.day, month, day.year)
        : l.dayMonth(day.day, month);
  }

  if (first == last) return label(first);

  if (!sameYear) {
    // Both years, because they differ and neither can be inferred.
    return l.rangeAcrossMonths(
      l.dayMonthYear(first.day, monthName(l, first.month, style), first.year),
      label(last),
    );
  }
  if (first.month == last.month) {
    // "1–28 Jul": the month is said once, so only the leading number varies.
    return l.rangeSameMonth(first.day, label(last));
  }
  return l.rangeAcrossMonths(
    l.dayMonth(first.day, monthName(l, first.month, style)),
    label(last),
  );
}

/// The nouns this app ever counts.
///
/// An enum rather than the string the old `counted(l, count, CountedNoun.day)` took, for two
/// reasons. A typo in that string produced "dayss" and nothing could catch it;
/// and the English rule it applied — append an s — is an English rule.
/// Dutch pluralises per noun (dag/dagen, vraag/vragen) and does not pluralise
/// `uur` after a numeral at all, so each noun is now its own message.
enum CountedNoun {
  attempt,
  day,
  exercise,
  hour,
  minute,
  question,
  second,
  session,
  topic,
  week,
}

/// "1 question" / "12 questions", in [l]'s language.
String counted(AppLocalizations l, int count, CountedNoun noun) =>
    switch (noun) {
      CountedNoun.attempt => l.countAttempts(count),
      CountedNoun.day => l.countDays(count),
      CountedNoun.exercise => l.countExercises(count),
      CountedNoun.hour => l.countHours(count),
      CountedNoun.minute => l.countMinutes(count),
      CountedNoun.question => l.countQuestions(count),
      CountedNoun.second => l.countSeconds(count),
      CountedNoun.session => l.countSessions(count),
      CountedNoun.topic => l.countTopics(count),
      CountedNoun.week => l.countWeeks(count),
    };

/// How much was practised and over how many topics, in one phrase.
///
/// A chapter test belongs to no topic, so a period of nothing but tests has
/// none to name, and "across 0 topics" would read as a fault. Shared by the
/// row that opens the practice detail and the detail's own first lines, so the
/// two cannot count the same practice differently.
String exercisesAcross(
  AppLocalizations l, {
  required int exercises,
  required int topics,
}) {
  final practised = counted(l, exercises, CountedNoun.exercise);
  return topics == 0
      ? practised
      : l.exercisesAcrossTopics(
          practised, counted(l, topics, CountedNoun.topic));
}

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
String minutesPhrase(AppLocalizations l, Duration spent) {
  if (spent == Duration.zero) return l.noMinutes;
  if (spent.inMinutes == 0) return l.underAMinute;
  return counted(l, spent.inMinutes, CountedNoun.minute);
}

/// "up from no minutes", "down from 12 questions", "the same as 4 questions".
///
/// [now] and [before] are the values *as they will be printed*, not the exact
/// deltas the report carries — which is why this takes two numbers rather
/// than a `PeriodChange`. Eighteen minutes thirty against eighteen minutes
/// ten is a positive delta and renders as "18, up from 18", reading as a bug
/// in the app rather than as rounding. The word and the numbers beside it
/// have to agree on screen.
///
/// [running] is the period, when it is not over: then the two are not alike,
/// and "12 minutes, down from 36" on a Tuesday sets two days against a whole
/// week. The figure before is given with what it covers, and no direction.
String comparisonPhrase(
  AppLocalizations l, {
  required int now,
  required int before,
  required String beforePhrase,
  ReportPeriod? running,
}) {
  if (running != null) {
    return switch (running) {
      ReportPeriod.day => l.againstYesterday(beforePhrase),
      ReportPeriod.week => l.againstLastWeek(beforePhrase),
      ReportPeriod.month => l.againstLastMonth(beforePhrase),
    };
  }
  if (now > before) return l.upFrom(beforePhrase);
  if (now < before) return l.downFrom(beforePhrase);
  return l.sameAs(beforePhrase);
}

/// Why there is no comparison, in the parent's terms rather than the type's.
///
/// One sentence per [BaselineGap], because they invite different actions:
/// press Sync, come back later, or accept that the app was not watching yet.
///
/// [previousRange] names the period instead of leaving it at "no comparison
/// available". `PeriodComparison` carries the previous period's days on the
/// base class rather than only on `PeriodChange` for exactly this sentence.
String noBaselineReason(
  AppLocalizations l,
  BaselineGap gap,
  String previousRange,
) =>
    switch (gap) {
      BaselineGap.noRecord => l.noBaselineNoRecord,
      BaselineGap.stillRunning => l.noBaselineStillRunning(previousRange),
      BaselineGap.recordBeginsLater =>
        l.noBaselineRecordBeginsLater(previousRange),
      BaselineGap.notChecked => l.noBaselineNotChecked(previousRange),
    };

/// A time of day, zero-padded: "09:14".
///
/// Twenty-four hour, which is what a Dutch household reads and what StudyGo's
/// own site shows. Takes the two numbers rather than a `DateTime` so that
/// converting an instant to a wall clock stays where the time zone is —
/// `TimeBuckets.clockAt` — and cannot be done here by accident with
/// `toLocal()`.
String clockTime(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

/// How far off a lesson is, at day resolution: "Later today", "Tomorrow,
/// 9 Sep", "In 3 days, 12 Sep".
///
/// **The tail both lesson tiles end in.** `OfferedLessonTile.when` was
/// exactly these three branches and `UpcomingLessonTile.when` reached them
/// after its own minute-level ones, so the two lists sat one screen apart in
/// `focus.dart` — the catalogue renders directly below the upcoming lessons —
/// and a change to the "tomorrow" rule in one would have shown up beside the
/// old rule in the other.
///
/// Only the day-level branches are shared. The minute-level ones stay with
/// the upcoming tile, because they rest on `minutesUntilStart` and an
/// [OfferedLesson] does not carry one: nobody is sitting in a lesson they
/// have not booked.
String dayPhrase(AppLocalizations l, int days, String date) {
  if (days <= 0) return l.laterToday(date);
  if (days == 1) return l.tomorrowAt(date);
  return l.inDays(days, date);
}

/// The one line under a lesson's title: subject, when, and the clock time.
///
/// Written character-identically in both lesson tiles. The clock is the part
/// worth protecting — it was missing until 2026-09-08, and a card that names
/// the day but not the hour leaves out the fact a parent needs in order to
/// have a child in front of a screen for it.
///
/// Takes the pieces rather than a lesson, because the two callers hold
/// different types that happen to answer the same three questions.
String lessonHeadline({
  required String subjectName,
  required String when,
  required int hour,
  required int minute,
}) =>
    '$subjectName · $when · ${clockTime(hour, minute)}';

/// Why a time total is smaller than the figure StudyGo reported.
///
/// StudyGo's `elapsed_time_in_seconds` is wall-clock with the exercise open,
/// so an exercise abandoned overnight arrives as most of a day. Layer 5 caps
/// those at a plausible maximum, and a total silently adjusted is a total
/// nobody can reason about.
///
/// [namesThem] is for the one surface that can also *name* the exercises —
/// `PracticeDetailScreen` shows both figures on the row itself. It is a
/// parameter rather than a clause the caller appends, because the tail is
/// count-dependent too: a caller adding it re-decided "one or many" about the
/// same integer this function had just decided, so a plurality change landed
/// in two files.
///
/// Returns null when nothing was capped, so a caller renders no widget at all
/// rather than an empty line.
String? cappedTimeNote(
  AppLocalizations l,
  int count, {
  bool namesThem = false,
}) =>
    switch (count) {
      <= 0 => null,
      1 => l.cappedTimeOne + (namesThem ? l.cappedTimeNamesOne : ''),
      _ => l.cappedTimeMany(count) + (namesThem ? l.cappedTimeNamesMany : ''),
    };

/// How one topic of a chapter test went: "Breuken · 2 of 5 questions right".
///
/// In words shared by the two screens that say it, so a reader who follows the
/// line finds the same one above its questions.
String topicResultLine(AppLocalizations l, TopicResult topic) =>
    '${topic.title ?? l.topicNotNamed} · '
    '${l.correctOfQuestions(topic.right, counted(l, topic.questions.length, CountedNoun.question))}'
    '${topic.skipped == 0 ? '' : ', ${l.answersSkipped(topic.skipped)}'}';

/// What to call a question in a list.
///
/// The question's own words, not StudyGo's label for it. `title` looked like
/// the obvious choice against the captured fixture, where it reads "Teken de
/// afstand" — and against a live account it reads
/// `<p>Geef het juiste antwoord</p>`: markup, and a generic instruction that
/// four different questions in one exercise share. A list of those names
/// nothing.
///
/// So: the first line of the body, which is the question actually asked,
/// falling back to the title when there is no body — anything parsed before
/// version 3 — and to the id when there is neither, so a row is never blank.
///
/// [limit] keeps a list scannable. The whole question is one tap away and is
/// shown in full there; this is the line you run your eye down.
String questionLabel(AppLocalizations l, QuestionResult question,
    {int limit = 80}) {
  String? firstLine(String? html) {
    if (html == null) return null;
    final line = plainText(html).split('\n').first.trim();
    return line.isEmpty ? null : line;
  }

  final label = firstLine(question.body) ?? firstLine(question.title);
  if (label == null) return l.questionNumbered(question.questionId);
  if (label.length <= limit) return label;

  // Cut at a word, so the tail is not half a word and an ellipsis — unless
  // the last space is so early that cutting there would throw most of the
  // line away, which a very long first word can do.
  final space = label.lastIndexOf(' ', limit);
  final cut = space > limit ~/ 2 ? space : limit;
  return '${label.substring(0, cut).trimRight()}…';
}

/// A counter that is still running, for a spinner that says nothing on its own.
///
/// Whole seconds, then minutes. Distinct from the debug shell's own
/// `_formatDuration`, which reports a finished run to a developer and says
/// "204 ms" and "1.2 s" — precision that is worth having once and unreadable
/// when it is ticking in front of someone waiting.
String elapsedPhrase(Duration elapsed) => elapsed.inMinutes < 1
    ? '${elapsed.inSeconds}s'
    : '${elapsed.inMinutes}m ${elapsed.inSeconds % 60}s';

/// A span of practice, in words, including hours.
///
/// Distinct from [minutesPhrase], which never says "hour". A period total can
/// be twenty-two hours and "1340 minutes" is not an answer to a question a
/// parent asked; a single session's comparison line is minutes and turning
/// that into "0 hours 18 minutes" would be worse. The two live side by side
/// here so the difference is a visible choice rather than a per-file accident
/// — which is what it was, one in `header.dart` and one in `trends.dart`,
/// rendering the same `summary.timeSpent` two ways on one screen.
///
/// Never rounds a real session down to "no time": `metric_types.dart` keeps
/// `PeriodSummary.timeSpent` exact to the second for exactly this reason.
String describeDuration(AppLocalizations l, Duration span) {
  if (span <= Duration.zero) return l.noTime;
  if (span < const Duration(minutes: 1)) return l.underAMinute;
  final hours = span.inHours;
  final minutes = span.inMinutes % 60;
  if (hours == 0) return counted(l, minutes, CountedNoun.minute);
  if (minutes == 0) return counted(l, hours, CountedNoun.hour);
  return l.hoursAndMinutes(
    counted(l, hours, CountedNoun.hour),
    counted(l, minutes, CountedNoun.minute),
  );
}

/// The period as a noun inside a sentence: "this week", "Previous month".
///
/// `ReportPeriod.label` still returns English and still should: it names an
/// export file, and a filename that changed with the reader's language would
/// make two exports of the same report look like two different reports.
String periodName(AppLocalizations l, ReportPeriod period) => switch (period) {
      ReportPeriod.day => l.periodDay,
      ReportPeriod.week => l.periodWeek,
      ReportPeriod.month => l.periodMonth,
    };

/// The goal line's number: what was done, against what was aimed at.
String goalHeadline(AppLocalizations l, GoalProgress progress) =>
    l.goalHeadline(progress.daysPractised, progress.goal.daysPerWeek);

/// The sentence under [goalHeadline]: what is being counted, and what is left.
///
/// Names the unit every time rather than only once. "3 of 4 days" is
/// ambiguous on its own — days practised, days remaining, days in the week —
/// and the count is a floor rather than a measurement, because StudyGo counts
/// word lists and quizzes this app never sees. "Days with a finished
/// exercise" is both the disambiguation and the disclaimer, in five words.
///
/// The out-of-reach case is stated as arithmetic and not as a verdict: two
/// days left cannot reach four, which is a fact a parent can act on Friday
/// rather than discover on Monday. No praise on the met case and no
/// admonishment on the missed one — see [PracticeGoal] on tone.
String goalDetail(AppLocalizations l, GoalProgress progress) {
  final counted = l.goalCounted;
  if (progress.met) return l.goalMet(counted);
  // No days left is two states: the week has ended, or it is Sunday and today
  // is already counted. "The week is over" is true only of the first.
  if (progress.daysLeft == 0) {
    return progress.weekOver
        ? l.goalWeekOver(counted)
        : l.goalNoDaysLeft(counted);
  }
  final left = l.days(progress.daysLeft);
  if (!progress.stillPossible) {
    return l.goalOutOfReach(counted, left, progress.goal.daysPerWeek);
  }
  return l.goalDaysLeft(counted, left);
}

/// What the time bought, in words, or null when nothing was right.
///
/// Seconds below a minute rather than deferring to [describeDuration], which
/// flattens everything under sixty seconds to "under a minute". That is the
/// right call for a session total and useless here: twenty seconds and
/// fifty-five seconds per answer are the difference between fluent and stuck,
/// and this metric spends most of its life in that range.
///
/// "Per correct answer" is said in full rather than abbreviated to "each",
/// because the denominator is the whole point — see
/// `TopicSession.timePerCorrectAnswer` — and a reader who thinks it is per
/// question has been told the opposite of what the number means.
String? pacePhrase(AppLocalizations l, Duration spent, int correct) {
  if (correct <= 0 || spent <= Duration.zero) return null;
  final each = Duration(milliseconds: spent.inMilliseconds ~/ correct);
  if (each < const Duration(seconds: 1)) return l.underASecondPerAnswer;
  if (each < const Duration(minutes: 1)) {
    return l.perCorrectAnswer(counted(l, each.inSeconds, CountedNoun.second));
  }
  return l.perCorrectAnswer(describeDuration(l, each));
}

/// How long ago something was, in words.
///
/// Floors at every step, so an eleven-and-a-half-hour-old observation reads as
/// "11 hours ago" rather than being rounded up over `syncStaleAfter` in words
/// while staying under it in `SyncFreshness.isStale`. A negative age — a clock
/// that moved backwards, or an observation stamped in the future — reads as
/// "just now", which is the honest reading of "no time has passed".
String describeAge(AppLocalizations l, Duration age) {
  if (age < const Duration(minutes: 1)) return l.justNow;
  if (age < const Duration(hours: 1)) {
    return l.ago(counted(l, age.inMinutes, CountedNoun.minute));
  }
  if (age < const Duration(days: 1)) {
    return l.ago(counted(l, age.inHours, CountedNoun.hour));
  }
  return l.ago(counted(l, age.inDays, CountedNoun.day));
}

/// "67% of 24 questions", or that no questions were attempted.
String sampleSentence(AppLocalizations l, TrendSample sample) {
  final accuracy = sample.accuracy;
  if (accuracy == null) return l.noQuestionsAttempted;
  return l.percentOfQuestions(percent(accuracy),
      counted(l, sample.questionsAttempted, CountedNoun.question));
}

/// The one line a subject's trend gets.
String trendHeadline(AppLocalizations l, SubjectTrend trend) => switch (trend) {
  TrendComparison() => l.trendPair(
      sampleSentence(l, trend.recent),
      switch (trend.direction) {
          // The bare direction word; `trendPair` supplies the two samples
          // around it, so a language that orders them differently can. Not
          // `upFrom('')`, which is a complete phrase ending in the previous
          // value and left a double space when emptied.
          TrendDirection.improving => l.directionUp,
          TrendDirection.declining => l.directionDown,
          // Not "the same as". `TrendComparison.direction` answers steady when
          // the move is inside the noise band its own sample sizes imply,
          // which is a statement about how much evidence there is and not a
          // claim that nothing moved. "Against" states both numbers and
          // asserts nothing about the gap between them; [trendDetail] explains
          // why no direction is given.
          TrendDirection.steady => l.against,
        },
      sampleSentence(l, trend.previous),
    ),
  TrendBaseline() => l.percentOfQuestions(
      percent(trend.accuracy),
      counted(l, trend.recent.questionsAttempted, CountedNoun.question),
    ),
  // The words the plan asks for, verbatim. There is no accuracy on this type
  // to print instead, by design.
  TrendNotEnoughData() => l.notEnoughPractice,
};

/// The second line, when the headline needs one, or null when it does not.
///
/// The date knobs are the same three [dayLabel] takes, and for the same
/// reason: a screen drops a year it can infer and abbreviates a month, a
/// document can infer nothing and spells both out.
///
/// The export used to say "the stretch before" here instead of naming the
/// days — the one place `pdf_export.dart` contradicted its own rule that "the
/// date is always written out in full". A report read next April cannot
/// resolve "the stretch before" against anything.
String? trendDetail(
  AppLocalizations l,
  SubjectTrend trend, {
  CalendarDay? relativeTo,
  MonthStyle style = MonthStyle.short,
  bool alwaysYear = false,
}) {
  String previousStretch() => dayRange(
    l,
    trend.window.previousStart,
    trend.window.previousEnd,
    relativeTo: relativeTo,
    style: style,
  );
  String recentEnd() => dayLabel(
    l,
    trend.window.recentEnd,
    relativeTo: relativeTo,
    style: style,
    alwaysYear: alwaysYear,
  );

  return switch (trend) {
    TrendComparison(direction: TrendDirection.steady) => l.noClearDirection,
    TrendComparison() => null,
    TrendBaseline() => trend.noPreviousPractice
        ? l.noPracticeToCompare(previousStretch())
        : l.tooLittlePracticeToCompare(previousStretch()),
    // Counts only — never a percentage, and never the minimums the engine was
    // called with, which the trend does not carry and this layer must not
    // guess.
    TrendNotEnoughData() => trend.noRecentPractice
        ? l.noPracticeInWindow(trend.windowDays, recentEnd())
        : l.attemptsOverQuestions(
            counted(l, trend.recent.attemptCount, CountedNoun.attempt),
            counted(l, trend.recent.questionsAttempted, CountedNoun.question),
            trend.windowDays,
            recentEnd(),
          ),
  };
}

/// The run this app can vouch for, as a line.
///
/// No full stop: the screen renders this as a heading, where a heading does
/// not take one, and the export appends it. That was the only real difference
/// between the two copies — the rest was "we can see" on screen against "this
/// app can see" in the export, for the same number.
///
/// "This app" rather than "we": there is no "we" in a single-user app on one
/// device, and the export's phrasing is the one that survives being read by a
/// teacher.
String streakRunLine(AppLocalizations l, int days) => days == 0
    ? l.streakNoRun
    : l.streakRun(counted(l, days, CountedNoun.day));

/// Why the subject panel is empty: never practised, or not lately.
///
/// The panel compares two stretches of [SubjectTrend.defaultWindowDays], and a
/// subject outside both has no row. "On record yet" after a summer off denied
/// the whole school year before it.
String noSubjectPracticeLine(AppLocalizations l, {required bool anyPractice}) =>
    anyPractice
        ? l.noSubjectPracticeLately(2 * SubjectTrend.defaultWindowDays)
        : l.noSubjectPractice;

/// The week, as a paragraph somebody can send.
///
/// Opens with which week it is: a message is read on another day than it was
/// written, and often about a week the cursor had been moved back to.
///
/// **Composed rather than invented.** Every sentence here comes from a
/// function or a metric that already exists: [practiceWeekSummary] counts the
/// days and already knows to drop "so far" once the week is over,
/// [minutesPhrase] refuses to round a real session down to zero, and the
/// topic is the first of `StandingMetrics.weakSpots`, which the focus panel
/// already ranks and shows. Nothing here decides what a weak spot is; that
/// rule stays in one place.
///
/// The topic comes with its subject, its counts and its dates. A weak spot
/// stays one until he practises it again without a mistake, so its last miss
/// can be weeks old, and whoever reads the message has no panel to see that
/// on.
///
/// Returned as lines rather than one string so the block on screen and the
/// text that gets shared are the same sentences in the same order, and
/// neither can drift into saying something the other does not.
///
/// The topic sentence is dropped when there is no weak spot rather than
/// rendered empty. An app that says "worth sitting down with:" and stops has
/// invented a recommendation it does not have.
List<String> weekParagraph(
  AppLocalizations l, {
  required PracticeWeek week,
  required Duration timeSpent,
  TopicWeakSpot? weakest,
  CalendarDay? lastChecked,
}) {
  final heading = l.weekShareHeading(dayRange(
      l, week.week.start, week.week.end,
      style: MonthStyle.full));
  if (_notCheckedYet(week, lastChecked)) return [heading, l.weekNotChecked];
  return [
    heading,
    asFarAsChecked(l, practiceWeekSummary(l, week), week, lastChecked),
    l.weekTotalMinutes(minutesPhrase(l, timeSpent)),
    // Ranked as of today, so not beside a week that is over.
    if (weakest != null && !week.over) ...[
      l.weekWorthSittingWith('${weakest.subjectName} › ${weakest.topicTitle}'),
      '${weakSpotEvidence(l, weakest)}. '
          '${weakSpotHistory(l, weakest, relativeTo: week.week.end, style: MonthStyle.full)}',
    ],
  ];
}

/// What was got wrong on a weak spot, in the units the child was asked in.
///
/// One home for the sentence the focus panel and the PDF both print. The PDF
/// had its own English copy of it, so a Dutch household read "3 of 12 vragen
/// wrong, 2 skipped" on the one page that leaves the device.
///
/// Wrong and skipped are kept apart: `TopicWeakSpot.skippedWeight` is a
/// whole paragraph on why "did not try" is weaker evidence than "got it
/// wrong". The final branch cannot be reached through
/// `MetricsEngine.weakSpots`, which drops topics with no misses; it is
/// written out so a hand-built list cannot render a row with no evidence,
/// which would read as an accusation.
String weakSpotEvidence(AppLocalizations l, TopicWeakSpot spot) {
  final seen = counted(l, spot.questionsSeen, CountedNoun.question);
  if (spot.questionsWrong > 0 && spot.questionsSkipped > 0) {
    return '${l.wrongOfQuestions(spot.questionsWrong, seen)}, '
        '${l.answersSkipped(spot.questionsSkipped)}';
  }
  if (spot.questionsWrong > 0) {
    return l.wrongOfQuestions(spot.questionsWrong, seen);
  }
  if (spot.questionsSkipped > 0) {
    return l.skippedOfQuestions(spot.questionsSkipped, seen);
  }
  return l.noneWrongOrSkipped(seen);
}

/// When a weak spot's misses were, and whether he has been back since.
///
/// Two dates rather than one because they answer different questions:
/// `lastStruggledOn` is what the ranking decayed, and `lastPractisedOn`
/// being later means he was asked again and the topic still did not clear.
/// Saying only the first would let a reader think he has not looked at it
/// since. [relativeTo], [style] and [alwaysYear] are [dayLabel]'s, so a
/// screen can drop the year and a document can keep it.
String weakSpotHistory(
  AppLocalizations l,
  TopicWeakSpot spot, {
  CalendarDay? relativeTo,
  MonthStyle style = MonthStyle.short,
  bool alwaysYear = false,
}) {
  String day(CalendarDay d) => dayLabel(l, d,
      relativeTo: relativeTo, style: style, alwaysYear: alwaysYear);
  final missed = l.lastMissedOn(day(spot.lastStruggledOn));
  if (spot.lastPractisedOn.compareTo(spot.lastStruggledOn) <= 0) {
    return '$missed.';
  }
  return l.lastMissedThenPractised(missed, day(spot.lastPractisedOn));
}

/// "9 right · 3 wrong · 75%" — or null when nothing was attempted.
///
/// One sentence for the header and the period card, so the same arithmetic
/// cannot read two ways on one screen. **Null when nothing was attempted**,
/// which is what [PeriodSummary.accuracy] returning null means: "0 right ·
/// 0 wrong · 0%" would be a claim about the child where the data has none.
///
/// The rate is correct over *attempted*, not over right-plus-wrong — see
/// [PeriodSummary.accuracy] — so a skipped question lowers it: it was put in
/// front of him and not answered. Unanswered is named only when the three
/// counts do not reconcile, and only when positive: [PeriodSummary.
/// questionsUnresolved] is unclamped so a negative can be seen as the
/// bookkeeping finding it is, and a parent's screen is not where that is
/// reported. No comparison: a rate set against the period before is the
/// thin-data comparison the trends refuse to make.
String? answersLine(AppLocalizations l, PeriodSummary<Object?> summary) {
  final accuracy = summary.accuracy;
  if (accuracy == null) return null;
  return [
    l.answersRight(summary.questionsCorrect),
    l.answersWrong(summary.questionsIncorrect),
    if (summary.questionsUnresolved > 0)
      l.answersUnanswered(summary.questionsUnresolved),
    percent(accuracy),
  ].join(' · ');
}
