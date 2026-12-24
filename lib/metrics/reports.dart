/// One period's practice, with the period before it for context — the shape
/// Phase 5 renders.
///
/// The last file in layer 5, and the only one that assembles rather than
/// computes. Everything here is a rearrangement of what `metrics.dart`
/// already produces; no new arithmetic over events happens in this file, and
/// the one number it does derive — a change from one period to the next — is
/// a subtraction of two summaries the engine built. That is deliberate: a
/// report is where mistakes become *visible*, so it should be the place
/// where the least is going on.
///
/// The user asked for "daily, weekly & monthly reports". Four decisions
/// shaped what one is.
///
/// **A comparison is a type, not a nullable summary.** "18 minutes, down from
/// 34" needs a previous 34 to exist, and there are two quite different reasons
/// it might not: the app has no record reaching back that far, or the period
/// has not finished. Both would arrive as a zero if the previous summary were
/// simply computed and handed over, and a zero is a claim — "he did nothing
/// last week" — that neither of them supports. [PeriodComparison] is sealed
/// over the cases so a caller cannot read a number that was never observed,
/// the same move `StreakStatus` made by having no `.days` and `SubjectTrend`
/// made by having no accuracy on [TrendNotEnoughData].
///
/// **The record has an edge, and the report says where it is.** This app knows
/// nothing about the days before its first synced attempt. It is not that
/// there was no practice then; it is that nobody was looking. Every coverage
/// question in this file — is this period comparable, is that one complete —
/// is the same predicate applied twice: *does the record span these days*,
/// where the record runs from [PeriodReport.recordStartsOn] to the reference
/// day and no further in either direction. One rule, stated once, and the
/// three edge cases the plan names fall out of it rather than being handled.
///
/// **Some of a report is not about its period.** A streak, an accuracy trend,
/// a weak spot and an upcoming lesson are all measured from the reference
/// instant, not from the bucket: the weak spots on a report about last Tuesday
/// are today's weak spots, because a recency-weighted ranking anchored on last
/// Tuesday would answer a question nobody asked. Folding them in beside the
/// day's totals would let Phase 5 render "today's weak spots", which would be
/// a lie about what the number means. They live in [StandingMetrics] instead,
/// and the type's name is the disclaimer.
///
/// **Still nothing here is a display string.** Same rule as the two files
/// beside it. No "down 16 minutes", no locale, no rounding — [PeriodChange]
/// hands over exact deltas and a relative change that is *null* rather than
/// infinite when there is nothing to divide by, and the layer with the screen
/// decides what to print.
library;

import 'metric_types.dart';
import 'time_buckets.dart';
import 'trend_types.dart';

/// Which of the three buckets a report is about.
///
/// Exists so that `MetricsEngine.report` can be one call rather than three,
/// which is what the plan asked for: Phase 5 renders a period the user picked
/// from a segmented control and should not need a switch to ask for it.
enum ReportPeriod {
  day,
  week,
  month;

  /// A short label for a debug readout. Not a display string in the sense the
  /// library doc forbids — there is no locale in it and no number.
  String get label => switch (this) {
    ReportPeriod.day => 'day',
    ReportPeriod.week => 'week',
    ReportPeriod.month => 'month',
  };
}

/// Where a period sits relative to the instant the report was taken at.
///
/// The distinction the totals cannot make on their own: a zero for a period
/// that has not started is not the same fact as a zero for one that is over,
/// and a parent shown "0 minutes" for next month would reasonably conclude
/// something was broken.
enum ReportHorizon {
  /// The period ended before the reference day. Its totals are final.
  past,

  /// The reference day falls inside the period, so the totals are a running
  /// count of something unfinished. Comparing a half-finished month against a
  /// whole one is the mistake this value exists to make visible.
  inProgress,

  /// The period has not begun. Every total is zero because nothing has had
  /// the chance to happen, not because nothing did.
  future,
}

/// Why a period has nothing to be compared against.
///
/// Kept apart because each has its own sentence. "You have only been tracking since Sunday" invites patience; "this
/// week is not over" invites coming back on Monday; "nothing has been synced
/// yet" invites pressing Sync.
enum BaselineGap {
  /// No completed attempt has ever been observed, so there is no record at
  /// all. Distinct from a record that simply starts late: this is the state a
  /// freshly installed app is in, and the answer to almost every question in
  /// it is "sync first".
  noRecord,

  /// The period has not finished — it is in progress, or has not started.
  /// Whatever the record holds, the period's own totals are not final yet.
  stillRunning,

  /// The record begins after the period did, so part of it went unobserved.
  /// The totals for it would be a lower bound, and a lower bound printed as
  /// "down from 34" is a number a parent would act on and could not check.
  recordBeginsLater,

  /// Nobody has looked since before the period ended, so what came after is
  /// not in its totals. See [StandingMetrics.checkedOn].
  notChecked,
}

/// How a period compares with the one immediately before it.
///
/// Sealed over two cases, and which one you get is decided by a single
/// predicate: does the record span every day of the previous period. See the
/// library doc for the rule and [BaselineGap] for the ways it fails.
///
/// [previousBucket] and its two days are on the base class rather than only on
/// [PeriodChange], because naming the period there is nothing to say about is
/// how Phase 5 writes "nothing from the week of 10 August to compare with" —
/// which is a more useful sentence than "no comparison available".
sealed class PeriodComparison<B> {
  /// The day, week or month being compared against.
  final B previousBucket;

  /// First day of that period, inclusive.
  final CalendarDay previousFirstDay;

  /// Last day of that period, inclusive.
  final CalendarDay previousLastDay;

  const PeriodComparison({
    required this.previousBucket,
    required this.previousFirstDay,
    required this.previousLastDay,
  });
}

/// There is no previous period to compare against, and [gap] says why.
///
/// Deliberately carries no summary, not even a zero-filled one. A zero
/// available on this class would be printed by the first caller in a hurry,
/// and "0 minutes last week" is a statement about a child rather than about
/// the app's reach.
final class NoBaseline<B> extends PeriodComparison<B> {
  /// Which reason applies. Where more than one is true the order is
  /// [BaselineGap.noRecord], then [BaselineGap.stillRunning], then
  /// [BaselineGap.recordBeginsLater], then [BaselineGap.notChecked]: first
  /// whether there is anything at all, then whether the period has happened,
  /// then whether it was watched from its start, and then to its end.
  final BaselineGap gap;

  const NoBaseline({
    required super.previousBucket,
    required super.previousFirstDay,
    required super.previousLastDay,
    required this.gap,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NoBaseline<B> &&
          other.previousBucket == previousBucket &&
          other.previousFirstDay == previousFirstDay &&
          other.previousLastDay == previousLastDay &&
          other.gap == gap;

  @override
  int get hashCode =>
      Object.hash(previousBucket, previousFirstDay, previousLastDay, gap);

  @override
  String toString() => 'NoBaseline($previousBucket, $gap)';
}

/// Both periods are fully in the record, so the change between them is a fact.
///
/// Carries [current] as well as [previous] — the same value as
/// `PeriodReport.summary`, shared rather than copied, because a comparison
/// that travels on its own into a chart row or a notification has to be able
/// to state both ends of what it is comparing. A delta with only one end
/// attached is the kind of number that gets rendered against the wrong period
/// once and then believed.
final class PeriodChange<B> extends PeriodComparison<B> {
  /// The period the report is about.
  final PeriodSummary<B> current;

  /// The period before it. Its `bucket` is [previousBucket].
  final PeriodSummary<B> previous;

  const PeriodChange({
    required super.previousBucket,
    required super.previousFirstDay,
    required super.previousLastDay,
    required this.current,
    required this.previous,
  });

  int get attemptCountDelta => current.attemptCount - previous.attemptCount;

  /// Exact, to the second. The "18 minutes, down from 34" of the plan is this
  /// minus sixteen, with the rounding left to whoever has the screen.
  Duration get timeSpentDelta => current.timeSpent - previous.timeSpent;

  int get questionsAttemptedDelta =>
      current.questionsAttempted - previous.questionsAttempted;

  /// The change in accuracy, in fraction points, or null when either period
  /// has no accuracy to speak of.
  ///
  /// Null rather than zero for the reason `PeriodSummary.accuracy` is
  /// nullable: a week with no questions in it did not score 0%, and a change
  /// computed against that would report a full-scale collapse every time a
  /// quiet week ended.
  double? get accuracyDelta {
    final now = current.accuracy;
    final before = previous.accuracy;
    return now == null || before == null ? null : now - before;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PeriodChange<B> &&
          other.previousBucket == previousBucket &&
          other.previousFirstDay == previousFirstDay &&
          other.previousLastDay == previousLastDay &&
          other.current == current &&
          other.previous == previous;

  @override
  int get hashCode => Object.hash(
    previousBucket,
    previousFirstDay,
    previousLastDay,
    current,
    previous,
  );

  @override
  String toString() =>
      'PeriodChange(vs $previousBucket: '
      '${timeSpentDelta.inSeconds >= 0 ? '+' : ''}'
      '${timeSpentDelta.inSeconds}s, '
      '${questionsAttemptedDelta >= 0 ? '+' : ''}'
      '$questionsAttemptedDelta questions)';
}

/// The metrics that are about *now* rather than about the report's period.
///
/// Four of the things the user asked for do not belong to a bucket. A streak
/// runs up to today whatever week you are looking at; an accuracy trend is a
/// rolling window ending at the reference day; a weak spot is ranked by how
/// recently the struggle was, measured from the reference day; an upcoming
/// lesson is upcoming relative to the reference *instant*. Attaching them to
/// a `DailyReport` without a name of their own would invite exactly one
/// mistake, and it is the mistake that matters: rendering them under the
/// heading "today" and thereby claiming they describe today's practice.
///
/// The same instance is valid for all three of a day, a week and a month
/// report taken at one instant, which is the other reason it is a separate
/// object — a caller showing all three shows one set of weak spots, not three
/// identical ones under three headings.
final class StandingMetrics {
  /// The instant everything here was measured from.
  final DateTime reference;

  /// The local day [reference] falls in.
  final CalendarDay referenceDay;

  /// Ours and StudyGo's, side by side and never merged. See [StreakStatus].
  final StreakStatus streak;

  /// StudyGo has counted practice this week that no attempt accounts for. See
  /// `MetricsEngine.practiceUnseenThisWeek`.
  final bool practiceUnseenThisWeek;

  /// One row per subject practised in either half of the rolling window,
  /// busiest first. Sealed over three outcomes — see [SubjectTrend].
  final List<SubjectTrend> accuracyTrends;

  /// Topics to act on, worst first, untruncated. Names topics and counts
  /// questions; carries nothing a child typed.
  final List<TopicWeakSpot> weakSpots;

  /// Topics practised well and not returned to, most faded first.
  /// Untruncated, and disjoint from [weakSpots] by construction — see
  /// `MetricsEngine.fadingTopics`.
  final List<FadingTopic> fading;

  /// Suggested topics with no attempt on record. Untruncated.
  final List<NotStartedTopic> notStarted;

  /// Chapters StudyGo suggests, in its own order. Untruncated.
  final List<SuggestedChapter> suggestedChapters;

  /// Lessons after [reference], soonest first.
  final List<UpcomingLesson> upcoming;

  /// Lessons on offer that nobody has booked and StudyGo has not
  /// recommended, soonest first. Disjoint from [upcoming] by construction —
  /// see `MetricsEngine.offeredLessons`.
  final List<OfferedLesson> offered;

  /// Whether this account has any relationship with StudyGo tutoring at all.
  ///
  /// True when a lesson of *any* kind has ever been seen — booked, suggested,
  /// or merely on offer for the child's year — regardless of whether any of
  /// them is still upcoming.
  ///
  /// **It decides whether the lesson sections exist, not whether they are
  /// empty**, and those are different questions. A household that uses
  /// tutoring and has nothing booked this week needs to be told so: "nothing
  /// booked" is the answer to a question they are asking. A household that
  /// has never had a lesson is not asking it, and three cards saying nothing
  /// are three cards of furniture on a screen already taller than the phone
  /// it renders on — measured at 992dp against an 811dp viewport with every
  /// section empty.
  ///
  /// Deliberately not derived from [upcoming] or [offered] being non-empty:
  /// both are filtered to the future, so a household mid-term-break would
  /// lose the sections and then get them back, which reads as breakage.
  final bool tutoringSeen;

  /// The last day practice was looked for on, or null when that is not known.
  /// The record says nothing about a day after it.
  final CalendarDay? checkedOn;

  const StandingMetrics({
    required this.reference,
    required this.referenceDay,
    required this.streak,
    required this.practiceUnseenThisWeek,
    required this.accuracyTrends,
    required this.weakSpots,
    required this.fading,
    required this.notStarted,
    required this.suggestedChapters,
    required this.upcoming,
    required this.offered,
    required this.tutoringSeen,
    this.checkedOn,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StandingMetrics &&
          other.reference == reference &&
          other.referenceDay == referenceDay &&
          other.streak == streak &&
          other.practiceUnseenThisWeek == practiceUnseenThisWeek &&
          _sameList(other.accuracyTrends, accuracyTrends) &&
          _sameList(other.weakSpots, weakSpots) &&
          _sameList(other.fading, fading) &&
          _sameList(other.notStarted, notStarted) &&
          _sameList(other.suggestedChapters, suggestedChapters) &&
          _sameList(other.upcoming, upcoming) &&
          _sameList(other.offered, offered) &&
          other.tutoringSeen == tutoringSeen &&
          other.checkedOn == checkedOn;

  @override
  int get hashCode => Object.hash(
    reference,
    referenceDay,
    streak,
    practiceUnseenThisWeek,
    Object.hashAll(accuracyTrends),
    Object.hashAll(weakSpots),
    Object.hashAll(fading),
    Object.hashAll(notStarted),
    Object.hashAll(suggestedChapters),
    Object.hashAll(upcoming),
    Object.hashAll(offered),
    tutoringSeen,
    checkedOn,
  );

  @override
  String toString() =>
      'StandingMetrics(at $referenceDay: $streak, '
      '${accuracyTrends.length} trends, ${weakSpots.length} weak spots, '
      '${fading.length} fading, '
      '${notStarted.length} not started, '
      '${suggestedChapters.length} chapters, ${upcoming.length} upcoming, '
      '${offered.length} offered)';
}

/// Everything one period adds up to, plus how it compares and where things
/// stand.
///
/// Generic over the bucket for the reason [PeriodSummary] is: a day, a week
/// and a month differ in their label and in nothing else, and three
/// near-identical classes would triple the code, triple the tests, and turn
/// "a week is not the sum of its days" into an assertion across types. The
/// three names the plan asks for are typedefs below.
///
/// Assembled by `MetricsEngine.report` and its three typed siblings. Nothing
/// constructs one by hand except a test.
final class PeriodReport<B> {
  /// Which kind of bucket this is, for a caller holding a
  /// `PeriodReport<Object>` back from the dispatching entry point.
  final ReportPeriod period;

  /// The day, week or month this report is about.
  final B bucket;

  /// First day of [bucket], inclusive. For a day report the two are the same
  /// date; carried anyway so that every report can state its range the same
  /// way and Phase 5 needs one code path rather than three.
  final CalendarDay firstDay;

  /// Last day of [bucket], inclusive.
  final CalendarDay lastDay;

  /// The instant the report was taken at — "now" for a live screen, or any
  /// moment a report is about. Everything in [standing] is measured from it,
  /// and it is what decides [horizon] and the coverage rules.
  final DateTime reference;

  /// The local day [reference] falls in.
  final CalendarDay referenceDay;

  /// The totals for [bucket].
  final PeriodSummary<B> summary;

  /// How [summary] compares with the period before it, or why it cannot.
  final PeriodComparison<B> comparison;

  /// Accuracy per subject *within this period*, busiest first.
  ///
  /// Scoped to the bucket, unlike [StandingMetrics.accuracyTrends], which is a
  /// rolling window. Both are "scores and accuracy" and they answer different
  /// questions: this one is what happened in the week being reported, that one
  /// is whether he is getting better.
  final List<SubjectAccuracy> subjects;

  /// Accuracy per topic within this period, busiest first.
  final List<TopicAccuracy> topics;

  /// The metrics measured from [reference] rather than from [bucket]. See
  /// [StandingMetrics] for why they are not inlined here.
  final StandingMetrics standing;

  /// The first local day this app has any practice evidence for, or null when
  /// it has none.
  ///
  /// The near edge of what can be said. Before it the app was not watching,
  /// so a zero there is silence rather than a fact — which is the whole of
  /// [BaselineGap.recordBeginsLater] and of [fullyObserved].
  ///
  /// It is a *lower bound* on the record's reach and worth being honest about:
  /// the record may well extend earlier and simply have found nothing, because
  /// how far back StudyGo's own history goes is not something sync can ask.
  /// Treating the oldest attempt as the edge is therefore conservative — it
  /// withholds a comparison the app might have been entitled to make, which is
  /// the safe direction for a number a parent will act on.
  final CalendarDay? recordStartsOn;

  const PeriodReport({
    required this.period,
    required this.bucket,
    required this.firstDay,
    required this.lastDay,
    required this.reference,
    required this.referenceDay,
    required this.summary,
    required this.comparison,
    required this.subjects,
    required this.topics,
    required this.standing,
    required this.recordStartsOn,
  });

  /// Did he practise in this period at all — the user's first question.
  bool get practised => summary.practised;

  /// Where this period sits relative to [referenceDay].
  ReportHorizon get horizon {
    if (referenceDay.compareTo(firstDay) < 0) return ReportHorizon.future;
    if (referenceDay.compareTo(lastDay) > 0) return ReportHorizon.past;
    return ReportHorizon.inProgress;
  }

  /// Whether the record spans every day of this period.
  ///
  /// False for a period that started before the app did, and false for one
  /// that has not finished. In both states the totals are a floor rather than
  /// a count, and Phase 5 should say so rather than presenting them as final.
  bool get fullyObserved => coversDays(firstDay, lastDay);

  /// Whether the record spans [first]..[last] inclusive.
  ///
  /// The one coverage predicate, applied to this period by [fullyObserved] and
  /// to the previous one when the comparison is chosen. The record runs from
  /// [recordStartsOn] to [referenceDay] and no further in either direction:
  /// earlier than its start nobody was watching, and later than the reference
  /// nothing has happened yet. It ends sooner when nobody has looked since:
  /// see [StandingMetrics.checkedOn].
  bool coversDays(CalendarDay first, CalendarDay last) {
    final start = recordStartsOn;
    final checkedOn = standing.checkedOn;
    return start != null &&
        start.compareTo(first) <= 0 &&
        last.compareTo(referenceDay) <= 0 &&
        (checkedOn == null || last.compareTo(checkedOn) <= 0);
  }

  /// The day the figures of this period were counted up to, when that is
  /// before its last one that has begun. Null when they are whole that far.
  CalendarDay? get countedUpTo {
    final checkedOn = standing.checkedOn;
    if (checkedOn == null || horizon == ReportHorizon.future) return null;
    final through =
        lastDay.compareTo(referenceDay) < 0 ? lastDay : referenceDay;
    return checkedOn.compareTo(through) < 0 ? checkedOn : null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PeriodReport<B> &&
          other.period == period &&
          other.bucket == bucket &&
          other.firstDay == firstDay &&
          other.lastDay == lastDay &&
          other.reference == reference &&
          other.referenceDay == referenceDay &&
          other.summary == summary &&
          other.comparison == comparison &&
          _sameList(other.subjects, subjects) &&
          _sameList(other.topics, topics) &&
          other.standing == standing &&
          other.recordStartsOn == recordStartsOn;

  @override
  int get hashCode => Object.hash(
    period,
    bucket,
    firstDay,
    lastDay,
    reference,
    referenceDay,
    summary,
    comparison,
    Object.hashAll(subjects),
    Object.hashAll(topics),
    standing,
    recordStartsOn,
  );

  @override
  String toString() =>
      'PeriodReport(${period.label} $bucket, $horizon, '
      '$summary, $comparison)';
}

/// One local day's report.
typedef DailyReport = PeriodReport<CalendarDay>;

/// One ISO week's report, Monday through Sunday.
typedef WeeklyReport = PeriodReport<IsoWeek>;

/// One calendar month's report.
typedef MonthlyReport = PeriodReport<CalendarMonth>;

/// Element-wise equality for the value lists the two composite types hold.
///
/// Hand-written rather than pulled from a package, because adding a dependency
/// for six lines would be a pin change and this phase does not make those. It
/// is only ever called on lists of the immutable value types in
/// `metric_types.dart` and `trend_types.dart`, every one of which defines
/// `==`, so element equality is real equality and not identity.
bool _sameList<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
