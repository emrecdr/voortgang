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
/// sits beneath it because it is the one that can name its days. They are in
/// different units, weeks and days, and the screen says so behind a tap.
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

import '../format/copy.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'trends.dart';

import 'practice_day.dart';
import '../metrics/goal.dart';
import '../nestwatch/earned.dart';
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
  /// The last time StudyGo sent the list of practice, not the last time Sync
  /// was pressed. A run that was refused or failed moves the second and not
  /// the first, and it is the first that decides whether the numbers on
  /// screen can be trusted. A run that succeeded and found nothing new moves
  /// it: it established that there was nothing new.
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
  ///
  /// It outlives a restart, as the shortfall does. See `LastSync`.
  final bool incomplete;

  /// The last run got no answer from StudyGo. See `SyncReport.unreachable`.
  final bool unreachable;

  /// Some practice arrived in a shape this app could not read. See
  /// `ParsedEventStore.practiceUnreadSince`.
  final bool unread;

  /// What there is to say about the StudyGo sign-in. See [SignInStanding].
  final SignInStanding signIn;

  /// Nothing has ever been observed.
  ///
  /// The flags still apply: a first sync that hit an expired session leaves an
  /// empty store *and* a reason for it, and showing the emptiness without the
  /// reason would send a parent looking for a child who had done nothing.
  const SyncFreshness.never({
    this.incomplete = false,
    this.unreachable = false,
    this.unread = false,
    this.signIn = const SignInFine(),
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
    this.unreachable = false,
    this.unread = false,
    this.signIn = const SignInFine(),
  }) : newestObservation = newest,
       age = reference.difference(newest);

  /// Whether the store has never held an observation.
  bool get neverSynced => age == null;

  /// The day practice was last looked for on, or null if it never was. An
  /// empty day after this one is a day nobody looked at.
  CalendarDay? get checkedOn => switch (newestObservation) {
        final at? => const TimeBuckets.device().dayOf(at),
        null => null,
      };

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
      '${unreachable ? ', unreachable' : ''}'
      '${unread ? ', unread' : ''}'
      '${signIn is SignInFine ? '' : ', $signIn'})';
}

/// What the header has to say about the StudyGo sign-in — at most one thing,
/// the most urgent already chosen.
///
/// **One value, not a flag per fact.** It was three — expired, signed out,
/// days left — carried side by side through the dashboard and its frame
/// cache, so a fourth fact was nine edits, and two could be true at once
/// with the header deciding which to believe. They exclude each other, so the
/// composition root decides once, in the order the remedies call for: a
/// session already dead, then none at all, then one about to run out. All
/// three offer the same remedy, *Sign in*.
///
/// Declared here rather than in `lib/session/` so `lib/dashboard/` stays off
/// it, the boundary this file keeps with `lib/sync/`.
sealed class SignInStanding {
  const SignInStanding();
}

/// Nothing to say: signed in and not about to run out — or not yet known,
/// while the saved session is still being read.
final class SignInFine extends SignInStanding {
  const SignInFine();
}

/// A session is held and known to be unusable: a sync stopped on a 401
/// (`SyncReport.sessionExpired`), or the token's own `exp` has passed
/// (`TokenInfo.isExpiredAt`). The first needs a sync to have been attempted;
/// the second is there on a cold launch, before any request, which is when a
/// parent returning after a week most needs it.
final class SignInExpired extends SignInStanding {
  const SignInExpired();

  @override
  String toString() => 'SignInExpired';
}

/// There is no session at all, and the saved one has been looked for — so
/// "nobody is signed in", not "still reading the keychain".
///
/// Arrives with data in two ordinary ways: a backup restored on a new device,
/// and Clear session. Either way the sync button has nothing to sync with and
/// is withheld, so until 2026-09-26 the screen showed old numbers with no way
/// to refresh them and nothing saying why.
final class SignedOut extends SignInStanding {
  const SignedOut();

  @override
  String toString() => 'SignedOut';
}

/// The sign-in runs out in [days] calendar days — 0 today, 1 tomorrow —
/// inside the warning window. See `daysUntilSignInRunsOut`.
///
/// Said ahead because since Nestwatch deferred its own check, meeting expiry
/// as a failed sync is an evening the child is held short.
final class SignInRunsOut extends SignInStanding {
  const SignInRunsOut(this.days);

  final int days;

  @override
  String toString() => 'SignInRunsOut($days)';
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
    required this.week,
    this.goal,
    this.earned,
    this.questionsToday = 0,
    this.rewardMinutes,
    this.pcUnreached = false,
    this.onSignIn,
    this.onSync,
    this.onSeeDay,
  });

  /// Opens StudyGo's login page, offered on the strip that says the session
  /// has expired or that nobody is signed in — and only there, because those
  /// are the sentences on this header that tell somebody to do something. Null draws no button, for
  /// the reason `DashboardScreen.onLogin` gives.
  final Future<void> Function()? onSignIn;

  /// Syncs, offered on the strip that says the numbers are behind — the
  /// sentence after a sign-in has been renewed, which had nothing beside it to
  /// press. Null draws no button.
  final Future<void> Function()? onSync;

  /// Opens what was practised on a day: [report]'s own, or on an empty one the
  /// last with practice. Drawn only when there is something to open.
  ///
  /// Here because a phone shows the header on opening; on the period card
  /// alone, the way in sat under the fold of the screen it describes.
  final ValueChanged<CalendarDay>? onSeeDay;

  /// The day being reported on. Normally today; the header says which day it
  /// is about whenever `report.bucket` is not `report.referenceDay`, so a
  /// report about last Tuesday cannot be read as a report about now.
  final DailyReport report;

  /// How current the store behind [report] is.
  final SyncFreshness freshness;

  /// This week against the aim somebody set, or null when none is.
  ///
  /// Null is the ordinary state and renders nothing at all. A line saying "no
  /// aim set" would be a standing invitation to set one, which is the point
  /// at which an app of this kind starts nagging — see `PracticeGoal` on
  /// tone. The way in is the app-bar control, not a gap in the header.
  ///
  /// About *this* week regardless of which period the cursor is on, for the
  /// same reason [report] is about today: the header answers standing
  /// questions, and an aim that changed as you browsed backwards would be
  /// answering a different one each time.
  final GoalProgress? goal;

  /// Which days of this week had a finished exercise.
  ///
  /// Required and non-null, unlike [goal]. The dashboard derives this from the
  /// same event list the rest of the header is built from and cannot be
  /// holding one without the other — the screen returns early when there are
  /// no events at all. A nullable field here would be a state the app cannot
  /// reach, described in the signature as though it could.
  ///
  /// Separate from [goal] and not derived from it, because it does not depend
  /// on one: which days he practised is an observation, and a parent who has
  /// never set an aim should still see the week. When both are present they
  /// are computed from the same [PracticeWeek], so the count under the strip
  /// cannot disagree with the marks in it.
  final PracticeWeek week;

  /// Today's progress toward the PC-time bar, or null when no Nestwatch is
  /// linked.
  ///
  /// Null renders nothing, like [goal]. A household with no PC to earn time on
  /// has no bar to fall short of, and a line saying so would advertise a
  /// feature at the top of a screen that is about the child.
  ///
  /// **This is the only place the earning rule is visible.** Until it existed
  /// the bar lived entirely in `EarnedProgress` and on the pairing screen: PC
  /// time appeared or it did not, and neither the parent nor the child could
  /// see how close the day had come. A rule nobody can see is one nobody can
  /// discuss, which — on the evidence about co-created rules — is the version
  /// that produces arguments rather than practice.
  final EarnedProgress? earned;

  /// Every question answered today, whether or not it counted.
  ///
  /// Only used to explain the gap when the pace floor rejected some. Without
  /// it the header can show "4 of 20 questions towards PC time" on a day the
  /// panel below calls thirty questions, and the two numbers disagree on the
  /// same screen with nothing to reconcile them.
  final int questionsToday;

  /// Minutes the paired PC adds when the bar is cleared, as Nestwatch last
  /// reported them, or null when it has not said.
  ///
  /// **Null renders the shorter sentence rather than a guess.** The reward is
  /// configured on the PC per integration; this app has never had a right to
  /// invent it, and the one time it tried — reading a local `earnMinutes` that
  /// nothing ever set — it announced thirty minutes whatever was granted.
  final int? rewardMinutes;

  /// The last attempt to tell the PC did not get through. Said beside a bar
  /// that has been cleared, where "enough practice" over a locked PC otherwise
  /// leaves the two to be reconciled by whoever is standing at it.
  final bool pcUnreached;

  /// The strip above the numbers, if there is one: what the sign-in standing
  /// says, or — when it says nothing — that StudyGo could not be reached, or
  /// that the numbers are merely old. A sign-in that still works for a few
  /// days waits for the connection.
  Widget? _strip(AppLocalizations l) {
    final signIn = switch (onSignIn) {
      final open? => (label: l.stepSignIn, onPressed: open),
      null => null,
    };
    return switch (freshness.signIn) {
      SignInExpired() => Interrupt.panel(
          icon: Icons.error_outline, text: l.sessionExpired, action: signIn),
      SignedOut() => Interrupt.panel(
          icon: Icons.error_outline, text: l.notSignedIn, action: signIn),
      _ when freshness.unreachable => Interrupt.panel(
          icon: Icons.cloud_off,
          text: l.studyGoUnreachable,
          action: switch (onSync) {
            final sync? => (label: l.tryAgain, onPressed: sync),
            null => null,
          }),
      // A notice, not a fault: the sign-in still works.
      SignInRunsOut(:final days) => Interrupt.panel(
          icon: Icons.schedule,
          text: l.signInRunsOut(days),
          action: signIn,
          advisory: true),
      SignInFine() when freshness.isStale => Interrupt.panel(
          icon: Icons.schedule,
          text: l.staleWarning,
          advisory: true,
          action: switch (onSync) {
            final sync? => (label: l.syncNow, onPressed: sync),
            null => null,
          }),
      SignInFine() => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    // Two panels rather than three text blocks separated by rules. The rules
    // were doing the grouping a container does better: a horizontal line
    // drawn across a reading column reads as an interruption, where a filled
    // panel reads as "these belong together". The same treatment the weak
    // spots and lessons already had, applied to the half of the screen that
    // did not have it — the inconsistency was the loudest thing here.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // **Above the numbers it invalidates**, which is what the rule at the
        // top of this file asks for and what the placement below did not
        // give it.
        //
        // The two comments in this file were not in agreement. "Staleness is
        // a headline, not a footnote" sits at line 37; `_LastSynced` is
        // placed "outside the panel and quieter than everything in it". Both
        // are right about different things, and separating them is the fix:
        // the *age* of the data qualifies the screen and can stay quiet
        // underneath, but a store nobody has refreshed in twelve hours, or a
        // session that can no longer refresh one, means the figures below may
        // be wrong — and a caveat read after the number it invalidates has
        // already failed.
        //
        // The realistic session is a parent opening this after five days.
        // They get "No practice today" in the largest type on the screen and
        // a muted line below the card saying it is five days old. This is the
        // order that answer has to be read in.
        //
        // Deliberately not a [_Note], which is the quiet icon-and-text row
        // used for caveats *inside* a panel. This is the opposite job: it sits
        // above the panel, on a filled error surface, because it says the
        // numbers below it may not be what they look like.
        // One strip, the most specific fact winning: whatever the sign-in
        // standing says, then numbers that are merely old.
        if (_strip(l) case final strip?) ...[
          strip,
          const SizedBox(height: Gap.inner),
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(Gap.section),
            // Three answers to three standing questions — what happened
            // today, how the run is going, and where the week stands — which
            // are peers rather than a sequence.
            //
            // Stacked, they took roughly 730 of a 1900-pixel window's height
            // and used about a fifth of its width, while everything below had
            // already split into two columns. That is not a layout choice, it
            // is the absence of one: the header simply did not know the window
            // was wide, because the breakpoint lived as a literal inside
            // `DashboardScreen`. It is [wideLayoutWidth] now, in one place, so
            // the header and the body cannot disagree about what "wide" means.
            child: LayoutBuilder(builder: (context, constraints) {
              final blocks = [
                _TodayStatus(
                    report: report,
                    freshness: freshness,
                    earned: earned,
                    questionsToday: questionsToday,
                    rewardMinutes: rewardMinutes,
                    pcUnreached: pcUnreached,
                    onSeeDay: onSeeDay),
                _Streaks(
                    streak: report.standing.streak,
                    reference: report.reference),
                _ThisWeek(
                    week: week, goal: goal, checkedOn: freshness.checkedOn),
              ];
              return constraints.maxWidth >= wideLayoutWidth
                  ? _SideBySide(blocks: blocks)
                  : _Stacked(blocks: blocks);
            }),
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
  const _TodayStatus({
    required this.report,
    required this.freshness,
    required this.earned,
    required this.questionsToday,
    required this.rewardMinutes,
    required this.pcUnreached,
    required this.onSeeDay,
  });

  final DailyReport report;
  final SyncFreshness freshness;
  final EarnedProgress? earned;
  final int questionsToday;
  final int? rewardMinutes;
  final bool pcUnreached;
  final ValueChanged<CalendarDay>? onSeeDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context)!;
    final summary = report.summary;
    final last = report.standing.streak.computed.lastPractisedDay;
    final lastName = last == null
        ? null
        : relativeDayName(l, last, relativeTo: report.referenceDay);
    final when =
        relativeDayPhrase(l, report.bucket, relativeTo: report.referenceDay);

    final String headline;
    final String? detail;
    String? lastLine;
    String? unseenLine;
    var unchecked = false;

    if (report.recordStartsOn == null) {
      // The app's own silence, kept out of the child's mouth. See the library
      // doc: a null record start is "nobody was looking", not "he did nothing".
      headline = l.headlineNothingOnRecord;
      detail = freshness.neverSynced
          ? l.nothingSyncedYet
          : l.noCompletedExercises;
    } else {
      final checkedOn = freshness.checkedOn;
      switch (classifyDay(summary)) {
        // Empty because nobody has looked, which is not news about a child.
        case PracticeDay.none
            when checkedOn != null &&
                report.bucket == report.referenceDay &&
                checkedOn.compareTo(report.bucket) < 0:
          unchecked = true;
          headline = l.headlineNotChecked;
          detail = l.lastSyncedOn(relativeDayName(l, checkedOn,
              relativeTo: report.referenceDay));
          if (lastName != null) lastLine = l.lastPracticeOnRecord(lastName);
        case PracticeDay.none:
          headline = l.headlineNoPractice(when);
          // The useful fact on an empty day is not the zero, which is already
          // the headline, but when the last non-empty day was. Nothing when
          // the record holds no practice at all.
          detail = null;
          if (lastName != null) lastLine = l.lastPractised(lastName);
          // Only about today: "this week" is the week the screen is read in.
          // And not after a run that is known to have missed something, which
          // may be the very practice StudyGo counted.
          if (report.bucket == report.referenceDay &&
              !freshness.incomplete &&
              !freshness.unread &&
              report.standing.practiceUnseenThisWeek) {
            unseenLine = l.practiceUnseenThisWeek;
          }
        case PracticeDay.token:
          // classifyDay's own word for this is "token": something happened,
          // little enough to be worth saying so. "Short" states the same fact
          // without the sneer that "barely" would carry.
          headline = l.headlineShortSession(when);
          detail = _effortLine(l, summary);
        case PracticeDay.real:
          headline = l.headlinePractised(when);
          detail = _effortLine(l, summary);
      }
    }

    // Only where there is practice to describe: the two branches that set an
    // effort line are the two that attempted anything, and `_accuracyLine`
    // returns null for the rest anyway.
    final accuracyLine = _accuracyLine(l, summary);
    // Nothing towards PC time is as unfounded as nothing practised.
    final earnedLine = unchecked ? null : _earnedLine(l);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Capped at 1.5x, and only this line. At 2x a 36sp headline took
        // three lines of a phone's first screen, which then held a strip and
        // a headline and nothing else; at 1.5x it is still the largest type
        // on the screen, and everything else scales in full.
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.5,
          child: Text(headline, style: theme.textTheme.displaySmall),
        ),
        if (detail != null) ...[
          const SizedBox(height: 6),
          Text(
            detail,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (lastLine != null)
          if ((onSeeDay, last) case (final see?, final day?))
            DrillDownRow(label: lastLine, onTap: () => see(day))
          else ...[
            const SizedBox(height: 6),
            Text(
              lastLine,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        if (unseenLine != null) ...[
          const SizedBox(height: 6),
          Text(
            unseenLine,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (detail != null && accuracyLine != null) ...[
          const SizedBox(height: 6),
          Text(
            accuracyLine,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (earnedLine != null) ...[
          const SizedBox(height: 6),
          Text(
            earnedLine,
            // Quieter than the effort line above it, and deliberately not
            // coloured. Reaching the bar is not an achievement the app should
            // congratulate and falling short is not a fault it should flag —
            // it is a fact about the day, in the same voice as the rest.
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        ?practisedDrillDown(
          l,
          summary,
          switch (onSeeDay) {
            null => null,
            final see => () => see(report.bucket),
          },
        ),
      ],
    );
  }

  /// How today stands against the PC-time bar, or null when there is no bar.
  ///
  /// Three states and no fourth: no Nestwatch (null), cleared, and short of
  /// it. "Cleared" says *enough practice*, not *time added* — this widget
  /// knows what was practised and nothing about what the PC said, and the
  /// grant is reported where it happens.
  ///
  /// The second sentence exists because two question counts on one screen
  /// that disagree is worse than one number. `EarnedProgress` only counts
  /// attempts that took at least eight seconds a question, so a day of fast
  /// clicking shows a total in the panel below and almost nothing here; the
  /// gap is the whole point of the rule, and stating it is what makes the
  /// smaller number readable rather than suspicious.
  String? _earnedLine(AppLocalizations l) {
    final progress = earned;
    if (progress == null) return null;
    if (progress.earned) {
      return pcUnreached
          ? '${l.earnedTimeReached} ${l.pcNotReached}'
          : l.earnedTimeReached;
    }

    // The reward when the PC has said what it is, and the shorter sentence
    // when it has not. Stating "towards 25 minutes of PC time" is quoting the
    // rule, not promising tonight — which is the distinction that lets this
    // appear at all in an app that reports rather than predicts.
    final reward = rewardMinutes;
    final line = reward == null
        ? l.earnedTimeProgress(progress.honestQuestions, progress.required)
        : l.earnedTimeProgressReward(
            progress.honestQuestions, progress.required, reward);
    final skipped = questionsToday - progress.honestQuestions;
    return skipped > 0 ? '$line ${l.earnedTimeTooFast(skipped)}' : line;
  }

  /// "18 minutes · 24 questions" — the two numbers the user asked for first.
  String _effortLine(AppLocalizations l, DailySummary summary) =>
      '${describeDuration(l, summary.timeSpent)} · '
      '${counted(l, summary.questionsAttempted, CountedNoun.question)}';

  /// How today's questions came out: right, wrong, and the rate.
  ///
  /// A line of its own rather than appended to [_effortLine]. That line is
  /// `titleMedium`, and the two together wrap on a 390 dp phone — so folding
  /// them in costs the same height as a second line and reads worse for it.
  /// Rendered quieter than the effort line for the reason the earned line is
  /// quieter still: this is a fact about the day, not a verdict on it.
  ///
  /// The words and the arithmetic are [answersLine]'s, which the period card
  /// prints too, and which deliberately matches the per-run line in
  /// `practice_detail_screen.dart`: two counts on one screen must not
  /// disagree.
  String? _accuracyLine(AppLocalizations l, DailySummary summary) =>
      answersLine(l, summary);
}

/// Both streak numbers, and why they differ when they do.
class _Streaks extends StatelessWidget {
  const _Streaks({required this.streak, required this.reference});

  final StreakStatus streak;

  /// The report's reference instant, used only to age StudyGo's snapshot.
  final DateTime reference;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final reported = streak.reported;
    final ours = streak.computed.days;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The label and the way to the explanation, on one line.
        //
        // **The explanation used to be a paragraph under the streak, drawn on
        // every open.** It says the same thing every day, and on a phone it
        // was the longest text on the first screen — enough of the viewport
        // that "Synced 3 hours ago" started below the fold. Nobody needs to
        // be told daily why two numbers differ; they need to be able to find
        // out once.
        Row(
          children: [
            Text(
              l.streak,
              style: theme.textTheme.labelSmall?.copyWith(
                color: muted,
                letterSpacing: 1.2,
              ),
            ),
            // A tap target rather than a `Tooltip`: a tooltip on a phone
            // needs a long press, which is not an affordance anybody goes
            // looking for.
            IconButton(
              tooltip: l.whyStreaksDiffer,
              icon: Icon(Icons.info_outline, size: 16, color: muted),
              // A 16px glyph in a 48dp target. The first version shrank the
              // target with the icon and `accessibility_test.dart` caught it
              // on both platform guidelines — Android's 48dp is the stricter
              // and this app ships there. The row is taller than the label
              // alone needs, and still far shorter than the paragraph this
              // replaced.
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: EdgeInsets.zero,
              onPressed: () => showDialog<void>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: Text(l.whyStreaksDiffer),
                  content: Text(l.streaksExplained),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: Text(l.close),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (reported == null)
          Text(
            l.notSynced,
            style: theme.textTheme.headlineSmall?.copyWith(color: muted),
          )
        else ...[
          Text(
            reported.weeks == 0
                ? l.noStreak
                : counted(l, reported.weeks, CountedNoun.week),
            style: theme.textTheme.headlineMedium,
          ),
          const SizedBox(height: 2),
          // ReportedStreak.observedAt exists precisely so this line can be
          // written: 13 heard last Tuesday is not 13 today.
          Text(
            l.studyGoCountAsOf(
                describeAge(l, reference.difference(reported.observedAt))),
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
          if (!reported.isActive)
            Text(
              l.streakNotThisWeekYet,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
        ],
        const SizedBox(height: 10),
        Text(
          streakRunLine(l, ours),
          style: theme.textTheme.titleMedium,
        ),
      ],
    );
  }
}

/// The narrow arrangement: one column, rules between.
///
/// A filled card already groups these three; the rules separate them inside
/// it. Kept as a separate widget from [_SideBySide] rather than a flag,
/// because the two differ in more than an axis — a horizontal rule has a
/// height and a vertical one needs to know how tall its neighbours are.
class _Stacked extends StatelessWidget {
  const _Stacked({required this.blocks});

  final List<Widget> blocks;

  @override
  Widget build(BuildContext context) {
    final rule = Theme.of(context).colorScheme.outlineVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) ...[
            const SizedBox(height: Gap.section),
            Divider(height: 1, color: rule),
            const SizedBox(height: Gap.section),
          ],
          blocks[i],
        ],
      ],
    );
  }
}

/// The wide arrangement: three equal columns, rules between.
///
/// Equal thirds rather than sized to content. The blocks change length as the
/// week goes on — a streak note appears, a goal line grows a
/// clause — and columns that resized with them would move the other two every
/// time, on a screen somebody reads at a glance every morning.
///
/// [IntrinsicHeight] is what lets the rules run the full height of the
/// tallest column. It is the expensive layout widget and it is affordable
/// here for the reason it usually is not: three children, once per dashboard
/// derivation, inside a memoised subtree.
class _SideBySide extends StatelessWidget {
  const _SideBySide({required this.blocks});

  final List<Widget> blocks;

  @override
  Widget build(BuildContext context) {
    final rule = Theme.of(context).colorScheme.outlineVariant;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < blocks.length; i++) ...[
            if (i > 0)
              VerticalDivider(width: Gap.panel * 2, thickness: 1, color: rule),
            Expanded(child: blocks[i]),
          ],
        ],
      ),
    );
  }
}

/// This week: seven marks, and the aim if somebody set one.
///
/// **The strip came first and the count reads off it.** "0 of 4 days" is a
/// true sentence that answers a question nobody asked — three days in a week
/// is a different week depending on whether they were consecutive, and
/// `PracticeGoal` picked days-per-week precisely because *distribution* is
/// what the retrieval-practice evidence supports. A count cannot show
/// distribution. Seven marks can, in less vertical space than the sentence
/// they sit above.
///
/// **No colour carries meaning here.** `_Goal`, which this replaced, stated
/// the rule and it still holds: a goal is where a progress app reaches for a
/// ring or a green that turns on, and each of those turns a report into a
/// scoreboard the child is on the wrong side of. The marks differ by *fill*,
/// not by hue — a practised day is solid, an empty one is an outline, and
/// nothing on the row is red or green in either theme.
///
/// **A day that has not happened is drawn differently from one that was
/// skipped.** On a Wednesday the last four marks are not four failures. This
/// is the whole reason [PracticeWeek] carries `through` rather than just a
/// set of days, and getting it wrong would make every week look worst on
/// Monday.
class _ThisWeek extends StatelessWidget {
  const _ThisWeek({required this.week, this.goal, this.checkedOn});

  final PracticeWeek week;
  final GoalProgress? goal;

  /// See [SyncFreshness.checkedOn].
  final CalendarDay? checkedOn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final l = AppLocalizations.of(context)!;

    final checkedOn = this.checkedOn;
    bool checked(CalendarDay day) =>
        checkedOn == null || day.compareTo(checkedOn) <= 0;
    String qualified(String counted) =>
        asFarAsChecked(l, counted, week, checkedOn);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.thisWeek,
          style: theme.textTheme.labelSmall?.copyWith(
            color: muted,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: Gap.inner),
        // One label for the row, not seven. See `practiceWeekLabel`.
        Semantics(
          label: qualified(practiceWeekLabel(l, week)),
          // `container: true` so this owns a node rather than merging its
          // label into whatever ancestor happens to have one; `excludeSemantics`
          // so the seven letters underneath are not also announced, which would
          // deliver the same row twice in two forms.
          container: true,
          excludeSemantics: true,
          child: Row(
            children: [
              for (final day in week.days)
                Padding(
                  padding: const EdgeInsets.only(right: Gap.inner),
                  child: _DayMark(
                    day: day,
                    strings: l,
                    practised: week.practisedOn(day),
                    settled: week.hasHappened(day) && checked(day),
                    today: !week.over && day == week.through,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Gap.inner),
        if (goal case final progress?) ...[
          // The count stays, below the shape rather than instead of it, and
          // is counted from the same `PracticeWeek` the marks are drawn from.
          Text(goalHeadline(l, progress),
              style: theme.textTheme.headlineMedium),
          const SizedBox(height: Gap.tight),
          Text(
            // What is left to reach the aim cannot be counted from days
            // nobody has looked at.
            checked(week.through)
                ? goalDetail(l, progress)
                : qualified(l.goalMet(l.goalCounted)),
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        ] else
          // Without an aim there is no fraction to state, so the row gets a
          // plain observation instead of a line inviting one to be set.
          Text(
            qualified(practiceWeekSummary(l, week)),
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
      ],
    );
  }
}

/// One day of the week strip: a mark, and the letter under it.
///
/// Three states in two visual properties. A practised day is a filled disc; a
/// day that has happened without one is a ring; a day still to come, or one
/// nobody has checked, is a fainter ring. Fill separates the first from the other two and weight
/// separates those from each other, so the row is readable without relying on
/// colour at all — which is both the tone `PracticeGoal` asks for and what
/// makes it survive a colour-vision deficiency.
class _DayMark extends StatelessWidget {
  const _DayMark({
    required this.day,
    required this.strings,
    required this.practised,
    required this.settled,
    this.today = false,
  });

  final CalendarDay day;

  /// Passed rather than read from context, so the letter under a mark cannot
  /// come from a different locale than the label above the row.
  final AppLocalizations strings;
  final bool practised;

  /// Whether an empty mark is an answer: the day has come, and StudyGo has been
  /// asked since.
  final bool settled;

  /// Whether this is today, whose letter is set heavier so the strip says
  /// where in the week it is being read — the marks alone did not.
  final bool today;

  /// The diameter of a mark.
  ///
  /// A literal rather than a [Gap] step, for the reason `Gap` gives: this is
  /// an optical dimension inside one composite widget, not part of the rhythm
  /// between elements, and it must not reflow when the spacing scale changes.
  static const double _size = 14;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: _size,
          height: _size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: practised ? scheme.onSurface : Colors.transparent,
            border: practised
                ? null
                : Border.all(
                    // `outline` for a day that passed without practice and
                    // `outlineVariant` for one still to come or to be checked:
                    // the fainter of the two reads as "not yet", which is what
                    // it is.
                    color: settled ? scheme.outline : scheme.outlineVariant,
                    width: 1.5,
                  ),
          ),
        ),
        const SizedBox(height: Gap.tight),
        Text(
          weekdayInitial(strings, day),
          style: theme.textTheme.labelSmall?.copyWith(
            // The letters are furniture, not data. `onSurfaceVariant` is one
            // of the pairs `contrast_test.dart` checks, so this stays inside
            // the palette that has been measured; today's is `onSurface`,
            // which is too.
            color: today ? scheme.onSurface : scheme.onSurfaceVariant,
            fontWeight: today ? FontWeight.w700 : null,
          ),
        ),
      ],
    );
  }
}

class _LastSynced extends StatelessWidget {
  const _LastSynced({required this.freshness});

  final SyncFreshness freshness;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final age = freshness.age;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          age == null ? l.neverSynced : l.syncedAgo(describeAge(l, age)),
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        // Staleness and expiry are said above the panel now, where they
        // qualify the figures before those figures are read. Repeating them
        // here would be the same sentence twice on one screen.
        //
        // `incomplete` stays: it describes a gap in what was fetched rather
        // than a reason to distrust everything on screen, and it is only
        // shown when an expiry has not already explained it — SyncReport sets
        // both, and "did not get everything" underneath "the session expired"
        // adds a sentence and no information. The same goes for a StudyGo that
        // could not be reached.
        if (freshness.signIn is! SignInExpired &&
            !freshness.unreachable &&
            freshness.incomplete) ...[
          const SizedBox(height: 6),
          _Note(l.syncIncomplete),
        ],
        if (freshness.unread) ...[
          const SizedBox(height: 6),
          _Note(l.practiceUnread),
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
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Both were parameters, and both had exactly one caller passing exactly
    // one value: two of the three sites this widget served moved up to
    // `Interrupt.panel`, and the survivor is the only thing it renders. A
    // parameter nothing varies is a choice the reader has to go looking for
    // before finding out nobody makes it.
    final muted = theme.colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline, size: 16, color: muted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        ),
      ],
    );
  }
}
