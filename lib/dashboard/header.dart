/// The top of the dashboard: did he practise today, what the two streak
/// numbers are, and how old all of it is.
///
/// Layer 6, and the first file in it. Everything below is a rendering of
/// values `lib/metrics/` already produced; the widget owns the sentence and
/// layer 5 owns the fact. Five decisions shaped what follows.
///
/// **Nothing here computes a metric; some of it composes a sentence.** The
/// phase rule is that no arithmetic happens in a `build()`, and it is a rule
/// about *facts* — sums of seconds, rates, deltas between periods — every one
/// of which belongs where it can be tested against events rather than against
/// a pumped widget. It is not a rule about English. "18 minutes", "yesterday"
/// and "2 days ago" are renderings of numbers layer 5 already handed over, and
/// `metric_types.dart` is explicit that the rounding and the locale are for
/// "the layer with the screen" to choose. So the copy lives in small pure
/// functions at the bottom of this file, `build()` calls them and does nothing
/// else, and the one subtraction that survives — an instant minus an instant,
/// to age an observation — happens in [SyncFreshness] rather than in a widget.
///
/// **A zero is not a fact until the record reaches back to it.** A day with no
/// attempts and a day nobody looked at are the same zero, and only one of them
/// is news about a child. [PeriodReport.recordStartsOn] is the edge of what
/// this app can say, exactly as `NoBaseline` uses it, so a null there gets its
/// own headline — "Nothing on record yet" — and never "No practice today".
/// Getting this wrong would put the app's silence into a parent's mouth as an
/// accusation.
///
/// **The two streak numbers stay two numbers.** [StreakStatus] deliberately
/// has no `.days`, and this file must not reintroduce one by picking a winner
/// or splitting a difference. StudyGo's is the headline because it is what the
/// child sees and what any argument at the kitchen table will be about; ours
/// sits beneath it because it is the one that can name its days. Where they
/// disagree the screen says why in a sentence, and the two directions of
/// disagreement get different sentences, because only one of them is
/// explainable — see [StreakDivergence].
///
/// **Staleness is a headline, not a footnote.** The worst thing this screen
/// can do is show yesterday's numbers as though they were today's, and it can
/// do that silently: every panel renders perfectly from a store nobody has
/// refreshed since Tuesday. So the age of the newest observation is always on
/// screen, and past [syncStaleAfter] the screen states plainly that anything
/// practised since is not on it.
///
/// **The tone is a report.** The child knows this exists; it is still the
/// parent's view, read over coffee. Nothing here congratulates, nags, or
/// decorates a number with an emoji. "Practised today" and "No practice today"
/// are the same shape of sentence on purpose — a screen that gets visibly
/// happier on the good days is a screen that is arguing, and a parent stops
/// reading an instrument that argues.
library;

import 'package:flutter/material.dart';

import 'theme.dart';

import '../dev/practice_day.dart';
import '../metrics/metric_types.dart';
import '../metrics/reports.dart';
import '../metrics/time_buckets.dart';

/// Past this age, the newest observation is old enough that today's numbers
/// could be wrong, and the header says so.
///
/// **Provisional, and argued from this household rather than measured.** The
/// practice this app tracks happens after school and before bed — call it
/// four hours in the evening. Twelve is the smallest round number that cannot
/// fit inside the gap between two of those windows: an observation younger
/// than twelve hours was taken either during today's window or after
/// yesterday's closed, so today's total is at worst incomplete-in-progress. An
/// observation older than that has a whole unwatched evening behind it, and
/// "0 minutes today" then means "nobody looked", which is a different
/// statement and needs a different sentence.
///
/// Deliberately not a "sync every N hours" policy in disguise. Nothing here
/// triggers a sync; the threshold only decides when the screen stops
/// presenting its numbers as current. Revisit it when there is a habit to
/// measure rather than a household to reason about, the same way
/// `realEffort` in `practice_day.dart` is waiting on a backfill.
const Duration syncStaleAfter = Duration(hours: 12);

/// How old the numbers on screen are, and what the last sync could not do.
///
/// Not a `SyncReport`, though two of its fields come from one. A report
/// describes a *run*; this describes the *store's* standing, which is what a
/// parent is actually asking about — a flawless sync that ran on Tuesday and a
/// failed one that ran a minute ago leave the screen in different states and
/// neither is captured by "the last run went fine". Keeping this a small value
/// type also keeps `lib/dashboard/` off `lib/sync/`, and lets a widget test
/// state a staleness case in one line instead of constructing eighteen fields.
///
/// [age] and [newestObservation] are null together or not at all. The two
/// constructors are the only way to build one, which is what makes that hold:
/// a caller cannot hand over an age without saying what it is the age of.
final class SyncFreshness {
  /// When the newest thing in the store was observed, or null when the store
  /// holds nothing.
  ///
  /// The newest *observation*, not the last time Sync was pressed. A run that
  /// fetched nothing new moves the second and not the first, and it is the
  /// first that decides whether the numbers on screen can be trusted.
  final DateTime? newestObservation;

  /// How old [newestObservation] was at the report's reference instant, or
  /// null when there is nothing to age.
  ///
  /// Derived on the way in rather than in a `build()`, and derived from an
  /// instant difference rather than from calendar fields: `observedAt` may
  /// arrive UTC from the parser or local from drift — see
  /// `StudyGoEvent.observedAt` — and `DateTime.difference` is correct across
  /// that where any comparison of fields would not be.
  final Duration? age;

  /// The last run is known not to have seen everything. See
  /// `SyncReport.incomplete`.
  final bool incomplete;

  /// The last run stopped on a 401. See `SyncReport.sessionExpired`.
  final bool sessionExpired;

  /// Nothing has ever been observed.
  ///
  /// The flags still apply: a first sync that hit an expired session leaves an
  /// empty store *and* a reason for it, and showing the emptiness without the
  /// reason would send a parent looking for a child who had done nothing.
  const SyncFreshness.never({
    this.incomplete = false,
    this.sessionExpired = false,
  }) : newestObservation = null,
       age = null;

  /// Something has been observed, at [newest], as measured from [reference].
  ///
  /// [reference] is the report's reference instant rather than the wall clock,
  /// so the header renders the same way in a test as it does at midnight.
  SyncFreshness.observed({
    required DateTime newest,
    required DateTime reference,
    this.incomplete = false,
    this.sessionExpired = false,
  }) : newestObservation = newest,
       age = reference.difference(newest);

  /// Whether the store has never held an observation.
  bool get neverSynced => age == null;

  /// Whether the newest observation is old enough to stop presenting the
  /// numbers as current. See [syncStaleAfter].
  bool get isStale {
    final observed = age;
    return observed != null && observed >= syncStaleAfter;
  }

  @override
  String toString() =>
      'SyncFreshness(${newestObservation ?? 'never'}'
      '${age == null ? '' : ', $age old'}'
      '${incomplete ? ', incomplete' : ''}'
      '${sessionExpired ? ', session expired' : ''})';
}

/// The answer-in-one-second block at the top of the dashboard.
///
/// Three stacked facts, in the order a parent needs them: today, the streaks,
/// and how old both of those are. It takes a whole [DailyReport] rather than
/// the four fields it reads, because the fields have to come from *one*
/// report — a summary from today beside a streak measured from last Tuesday
/// would render without complaint and be wrong in a way nobody could see.
class DashboardHeader extends StatelessWidget {
  const DashboardHeader({
    super.key,
    required this.report,
    required this.freshness,
  });

  /// The day being reported on. Normally today; the header says which day it
  /// is about whenever `report.bucket` is not `report.referenceDay`, so a
  /// report about last Tuesday cannot be read as a report about now.
  final DailyReport report;

  /// How current the store behind [report] is.
  final SyncFreshness freshness;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Two panels rather than three text blocks separated by rules. The rules
    // were doing the grouping a container does better: a horizontal line
    // drawn across a reading column reads as an interruption, where a filled
    // panel reads as "these belong together". The same treatment the weak
    // spots and lessons already had, applied to the half of the screen that
    // did not have it — the inconsistency was the loudest thing here.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(Gap.section),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TodayStatus(report: report, freshness: freshness),
                const SizedBox(height: Gap.section),
                Divider(height: 1, color: theme.colorScheme.outlineVariant),
                const SizedBox(height: Gap.section),
                _Streaks(
                    streak: report.standing.streak,
                    reference: report.reference),
              ],
            ),
          ),
        ),
        const SizedBox(height: Gap.inner),
        // Outside the panel and quieter than everything in it: the age of the
        // data qualifies the whole screen rather than belonging to any one
        // figure on it.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.tight),
          child: _LastSynced(freshness: freshness),
        ),
      ],
    );
  }
}

/// "Did he practise today", in the largest type on the screen.
class _TodayStatus extends StatelessWidget {
  const _TodayStatus({required this.report, required this.freshness});

  final DailyReport report;
  final SyncFreshness freshness;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = report.summary;
    final when = _dayPhrase(report.bucket, relativeTo: report.referenceDay);

    final String headline;
    final String? detail;

    if (report.recordStartsOn == null) {
      // The app's own silence, kept out of the child's mouth. See the library
      // doc: a null record start is "nobody was looking", not "he did nothing".
      headline = 'Nothing on record yet';
      detail = freshness.neverSynced
          ? 'Nothing has been synced from StudyGo yet.'
          : 'No completed exercises in what has been synced so far.';
    } else {
      switch (classifyDay(summary)) {
        case PracticeDay.none:
          headline = 'No practice $when';
          detail = _lastPractisedLine(report);
        case PracticeDay.token:
          // classifyDay's own word for this is "token": something happened,
          // little enough to be worth saying so. "Short" states the same fact
          // without the sneer that "barely" would carry.
          headline = 'A short session $when';
          detail = _effortLine(summary);
        case PracticeDay.real:
          headline = 'Practised $when';
          detail = _effortLine(summary);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(headline, style: theme.textTheme.displaySmall),
        if (detail != null) ...[
          const SizedBox(height: 6),
          Text(
            detail,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  /// "18 minutes · 24 questions" — the two numbers the user asked for first.
  String _effortLine(DailySummary summary) =>
      '${_describeDuration(summary.timeSpent)} · '
      '${_plural(summary.questionsAttempted, 'question')}';

  /// What to say on a day with nothing in it.
  ///
  /// The useful fact on an empty day is not the zero, which is already the
  /// headline, but when the last non-empty day was. Null when the record holds
  /// no practice at or before the reference day, in which case there is
  /// genuinely nothing to add and the header adds nothing.
  String? _lastPractisedLine(DailyReport report) {
    final last = report.standing.streak.computed.lastPractisedDay;
    if (last == null) return null;
    return 'Last practised ${_dayName(last, relativeTo: report.referenceDay)}.';
  }
}

/// Both streak numbers, and why they differ when they do.
class _Streaks extends StatelessWidget {
  const _Streaks({required this.streak, required this.reference});

  final StreakStatus streak;

  /// The report's reference instant, used only to age StudyGo's snapshot.
  final DateTime reference;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final reported = streak.reported;
    final ours = streak.computed.days;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'STREAK',
          style: theme.textTheme.labelSmall?.copyWith(
            color: muted,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 4),
        if (reported == null)
          Text(
            'Not synced',
            style: theme.textTheme.headlineSmall?.copyWith(color: muted),
          )
        else ...[
          Text(
            reported.days == 0 ? 'No streak' : _plural(reported.days, 'day'),
            style: theme.textTheme.headlineMedium,
          ),
          const SizedBox(height: 2),
          // ReportedStreak.observedAt exists precisely so this line can be
          // written: 13 heard last Tuesday is not 13 today.
          Text(
            "StudyGo's count, as of "
            '${_describeAge(reference.difference(reported.observedAt))}.',
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
          if (!reported.isActive)
            Text(
              'StudyGo reports this streak as lapsed, so it is a number '
              'about the past.',
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
        ],
        const SizedBox(height: 10),
        Text(
          ours == 0
              ? 'No run in the exercises we can see'
              : '${_plural(ours, 'day')} from exercises we can see',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Text(
          _divergenceSentence(streak),
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
      ],
    );
  }
}

/// The age of the store, and anything the last run could not do.
class _LastSynced extends StatelessWidget {
  const _LastSynced({required this.freshness});

  final SyncFreshness freshness;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final age = freshness.age;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          age == null ? 'Never synced.' : 'Synced ${_describeAge(age)}.',
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        if (freshness.isStale) ...[
          const SizedBox(height: 6),
          _Note(
            icon: Icons.schedule,
            text: 'Anything practised since then is not on this screen.',
            colour: theme.colorScheme.error,
          ),
        ],
        // sessionExpired is the specific cause of an incomplete run, and
        // SyncReport sets both. Saying "did not get everything" underneath
        // "the session expired" adds a sentence and no information.
        if (freshness.sessionExpired) ...[
          const SizedBox(height: 6),
          _Note(
            icon: Icons.error_outline,
            text: 'The StudyGo session has expired. Sign in again to sync.',
            colour: theme.colorScheme.error,
          ),
        ] else if (freshness.incomplete) ...[
          const SizedBox(height: 6),
          _Note(
            icon: Icons.info_outline,
            text:
                'The last sync did not get everything, so these numbers '
                'may be low.',
            colour: muted,
          ),
        ],
      ],
    );
  }
}

/// One short line with a neutral icon beside it.
///
/// An icon rather than nothing because these lines have to be findable in a
/// glance, and a *neutral* one — a clock, an outline — rather than anything
/// that reads as praise or alarm. There is no flame on this screen.
class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, required this.colour});

  final IconData icon;
  final String text;
  final Color colour;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: colour);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: colour),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: style)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Copy. Pure functions over values layer 5 already computed — see the library
// doc for why these are allowed to exist here and arithmetic is not. Private
// on purpose: `trends.dart` and `focus.dart` need some of the same phrasing,
// and two files exporting a `describeDuration` into one import scope is a
// build break waiting for Task 5. Lifting these into a shared
// `lib/dashboard/copy.dart` is the right move once all three exist.
// ---------------------------------------------------------------------------

const List<String> _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const List<String> _monthNames = [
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

/// "3 days", "1 day" — a count with its noun, agreeing in number.
String _plural(int count, String noun) =>
    '$count $noun${count == 1 ? '' : 's'}';

/// Names a day the way someone would say it out loud.
///
/// "today", "yesterday", then the weekday for the rest of the last week, then
/// a date. The weekday band is what makes an empty day readable at a glance:
/// "Last practised Sunday" is a fact a parent can place, where "Last practised
/// 2026-08-23" needs a calendar. Past six days a weekday stops being unique
/// and the date takes over, and the year joins it only when it differs from
/// the reference year — a bare "23 Aug" for a date fourteen months back would
/// read as this year's.
String _dayName(CalendarDay day, {required CalendarDay relativeTo}) {
  final ago = day.daysUntil(relativeTo);
  if (ago == 0) return 'today';
  if (ago == 1) return 'yesterday';
  if (ago >= 2 && ago <= 6) return _weekdayNames[day.weekday - 1];
  final date = '${day.day} ${_monthNames[day.month - 1]}';
  return day.year == relativeTo.year ? date : '$date ${day.year}';
}

/// The same name, in a form that can end a headline: "today", "on Sunday".
String _dayPhrase(CalendarDay day, {required CalendarDay relativeTo}) {
  final name = _dayName(day, relativeTo: relativeTo);
  return name == 'today' ? name : 'on $name';
}

/// A span of practice, in words.
///
/// Never rounds a real session down to "0 minutes". `metric_types.dart` keeps
/// [PeriodSummary.timeSpent] exact to the second for exactly this reason, and
/// throwing that away at the last step would render the captured 248-second
/// attempt as a zero on the one screen that matters.
String _describeDuration(Duration span) {
  if (span <= Duration.zero) return 'no time';
  if (span < const Duration(minutes: 1)) return 'under a minute';
  final hours = span.inHours;
  final minutes = span.inMinutes % 60;
  if (hours == 0) return _plural(minutes, 'minute');
  if (minutes == 0) return _plural(hours, 'hour');
  return '${_plural(hours, 'hour')} ${_plural(minutes, 'minute')}';
}

/// How long ago something was, in words.
///
/// Floors at every step, so an eleven-and-a-half-hour-old observation reads as
/// "11 hours ago" rather than being rounded up over [syncStaleAfter] in words
/// while staying under it in [SyncFreshness.isStale]. A negative age — a clock
/// that moved backwards, or an observation stamped in the future — reads as
/// "just now", which is the honest reading of "no time has passed".
String _describeAge(Duration age) {
  if (age < const Duration(minutes: 1)) return 'just now';
  if (age < const Duration(hours: 1)) {
    return '${_plural(age.inMinutes, 'minute')} ago';
  }
  if (age < const Duration(days: 1)) {
    return '${_plural(age.inHours, 'hour')} ago';
  }
  return '${_plural(age.inDays, 'day')} ago';
}

/// One sentence explaining the gap between the two streak numbers.
///
/// Explains rather than restates: both numbers are already on screen directly
/// above this line, so repeating them here — as the plan's example sentence
/// does — would say each of them three times. The plan's sentence is rendered
/// as *layout* instead, and this carries the half of it a layout cannot: the
/// reason.
///
/// The four cases get four sentences because the difference is not symmetric.
/// StudyGo counting more than us is the ordinary state of affairs and needs
/// reassuring; us counting more than StudyGo cannot happen through practice
/// and needs saying so. See [StreakDivergence].
String _divergenceSentence(StreakStatus streak) {
  switch (streak.divergence) {
    case StreakDivergence.unknown:
      return "StudyGo's own count has not been synced yet, so there is "
          'nothing to compare this with.';
    case StreakDivergence.agree:
      return streak.computed.days == 0
          ? 'StudyGo agrees there is no run going.'
          : "StudyGo's count agrees with ours.";
    case StreakDivergence.unseenActivity:
      // difference is non-null and positive in this case by construction.
      return 'The ${_plural(streak.difference!, 'day')} of difference is '
          'practice outside exercises — word lists, live battles — which '
          'this app cannot see.';
    case StreakDivergence.unexplained:
      return 'We count more days than StudyGo does, which practice we cannot '
          "see does not explain. StudyGo's count may be out of date, or "
          'their day may end at a different hour than ours.';
  }
}
