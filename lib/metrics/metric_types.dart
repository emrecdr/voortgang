/// The answers, as values: what a bucket of practice adds up to.
///
/// Layer 5's vocabulary, in the same relationship to [MetricsEngine] that
/// `lib/parser/events.dart` has to the parsers — the types are here, the
/// computation is next door, and nothing in this file does any arithmetic
/// over events. Four decisions shaped everything below.
///
/// **Accuracy is nullable, and that is the whole point.** A bucket can
/// contain attempts and no questions, and the honest answer to "how accurate
/// was he" is then *there isn't one*. The two alternatives are both worse:
/// `0 / 0` is a NaN that propagates silently through every average and chart
/// downstream, and a hard-coded `0.0` reads as "got everything wrong", which
/// is a different fact about a child and one a parent would act on
/// differently. `null` forces the caller to decide what to print, which is
/// where that decision belongs.
///
/// **Accuracy is a fraction, not StudyGo's percentage.** `ExerciseAttempt`
/// carries `percentage`, and it is truncated: the captured 2-of-3 attempt is
/// reported as 66. Deriving from the counts instead means totals agree with
/// their parts — an average of per-attempt percentages would weight a
/// 2-question attempt as heavily as a 20-question one, and would drift from
/// the sum by a point or two, which is exactly the kind of small
/// inconsistency that makes a parent stop trusting the numbers. Where the app
/// wants to echo what the child was *shown*, it should print StudyGo's
/// percentage from the attempt and say so.
///
/// **One summary type for day, week and month.** The numbers are identical in
/// shape and only the label differs, so three near-identical classes would
/// triple the code, triple the tests, and turn "this week equals the sum of
/// its days" into an assertion across types. [PeriodSummary] is generic over
/// the bucket and the three names below are aliases for it.
///
/// **Nothing here is a display string.** No rounding to whole minutes, no
/// percentage formatting, no "18 minutes, down from 34". Those need a locale
/// and a sense of how much room is on the screen, neither of which this layer
/// has. [PeriodSummary.timeSpent] is exact to the second so that the layer
/// with the screen can choose; rounding here would mean a 40-second session
/// arriving in Phase 5 as a zero.
library;

import 'time_buckets.dart';

/// Everything one bucket of practice adds up to.
///
/// [B] is the bucket type — [CalendarDay], [IsoWeek] or [CalendarMonth] — and
/// [bucket] carries the identity along with the numbers so a row in a report
/// can label itself without the caller keeping a parallel key.
///
/// Distinct counts ([topicsPractised], [chaptersTouched]) are counts rather
/// than the id sets they came from. The sets would have to be defended
/// against mutation and given a deep equality to keep this a value type, and
/// no report shows them: the question the user asked was *how many* chapters,
/// not which. Task 4 works from the attempts, not from here.
final class PeriodSummary<B> {
  /// The day, week or month these numbers describe.
  final B bucket;

  /// Completed exercise attempts in the bucket.
  ///
  /// Not the same as [topicsPractised] and the gap is informative: five
  /// attempts on one topic is a child grinding at something hard, and five
  /// attempts on five topics is a child skimming.
  final int attemptCount;

  /// Sum of `elapsed_time_in_seconds`, with implausible attempts capped.
  ///
  /// StudyGo measures this rather than the app estimating it, which is what
  /// makes "how many minutes did he use" answerable at all. But it is
  /// **wall-clock time with the exercise open**, not time on task: an
  /// exercise left open counts every idle minute.
  ///
  /// This used to be summed raw, on the reasoning that a clamp would need a
  /// threshold nobody had evidence for. A live store of 101 attempts supplied
  /// the evidence and overturned it. The median is 24 seconds a question and
  /// the 95th percentile 160, but the top two are 19 and 107 *minutes* a
  /// question — one of them 23.2 hours over 13 questions. Those two were
  /// **80% of the total**, so an unclamped sum reported 30 hours of practice
  /// where about 6 had happened.
  ///
  /// Capped at `MetricsEngine.maxPlausibleSecondsPerQuestion`. See
  /// [attemptsWithCappedTime], which travels with this so the adjustment is
  /// visible rather than silent, and note that even a capped figure is an
  /// over-estimate: nothing in the payload separates thinking from a tab left
  /// open. The raw value is untouched in the snapshot, so a better rule can
  /// be replayed across all of history.
  final Duration timeSpent;

  /// How many attempts in this bucket had their time capped.
  ///
  /// Carried rather than swallowed. A total quietly adjusted is a total a
  /// parent cannot reason about, and "of which one was cut back" is the
  /// difference between a figure and a figure you can trust.
  final int attemptsWithCappedTime;

  /// Sum of `questions_total_count`.
  final int questionsAttempted;

  /// Sum of `correct_answers_count`.
  final int questionsCorrect;

  /// Sum of `incorrect_answers_count`.
  final int questionsIncorrect;

  /// Distinct `topicId` values in the bucket.
  ///
  /// Distinct across the *whole* bucket, so a week is not the sum of its
  /// days: a topic practised on Monday and again on Sunday is one topic that
  /// week and one on each of two days.
  final int topicsPractised;

  /// Distinct non-null `chapterId` values in the bucket.
  ///
  /// Two warnings, both from the data rather than from taste. An attempt can
  /// carry no chapter at all, and those contribute nothing rather than
  /// counting as a chapter named "null". And a chapter id belongs to a *book
  /// edition*, not to a topic — topic 1620 is chapter 162 in edition 1462 and
  /// chapter 17881 in edition 1691 — so the same material practised from two
  /// editions counts twice. Deduplicating by title would be worse, because
  /// different chapters share titles across books.
  ///
  /// The user asked for "chapters he finished". This is *touched*, not
  /// finished: an attempt proves a chapter was worked on and says nothing
  /// about whether it is done. Phase 5 must not relabel it.
  final int chaptersTouched;

  const PeriodSummary({
    required this.bucket,
    required this.attemptCount,
    required this.timeSpent,
    this.attemptsWithCappedTime = 0,
    required this.questionsAttempted,
    required this.questionsCorrect,
    required this.questionsIncorrect,
    required this.topicsPractised,
    required this.chaptersTouched,
  });

  /// A bucket in which nothing was practised.
  ///
  /// Exists so that "did he practise on the 12th" has an answer for every
  /// date rather than only for the ones in the data. A `null` summary would
  /// push a `??` onto every call site, and the fourth one would be forgotten.
  PeriodSummary.empty(this.bucket)
    : attemptCount = 0,
      timeSpent = Duration.zero,
      attemptsWithCappedTime = 0,
      questionsAttempted = 0,
      questionsCorrect = 0,
      questionsIncorrect = 0,
      topicsPractised = 0,
      chaptersTouched = 0;

  /// Whether there was any practice at all — the user's first question.
  bool get practised => attemptCount > 0;

  /// Correct over attempted, or null when nothing was attempted.
  ///
  /// See the library doc for why this is null rather than zero, and why it is
  /// derived from the counts rather than from StudyGo's `percentage`.
  double? get accuracy =>
      questionsAttempted == 0 ? null : questionsCorrect / questionsAttempted;

  /// Questions counted in the total that came back neither right nor wrong.
  ///
  /// Normally zero. StudyGo's question payload carries a `skipped` flag, so a
  /// question can be in `questions_total_count` and in neither counter, and
  /// that gap has to go somewhere. Folding it into [questionsIncorrect] would
  /// invent wrong answers the child never gave; leaving it unnamed would let
  /// a caller assume correct plus incorrect is the total. It is named
  /// instead. A negative value would mean StudyGo double-counted something
  /// and is a finding, so it is not clamped away.
  int get questionsUnresolved =>
      questionsAttempted - questionsCorrect - questionsIncorrect;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PeriodSummary<B> &&
          other.bucket == bucket &&
          other.attemptCount == attemptCount &&
          other.timeSpent == timeSpent &&
          other.questionsAttempted == questionsAttempted &&
          other.questionsCorrect == questionsCorrect &&
          other.questionsIncorrect == questionsIncorrect &&
          other.topicsPractised == topicsPractised &&
          other.chaptersTouched == chaptersTouched;

  @override
  int get hashCode => Object.hash(
    bucket,
    attemptCount,
    timeSpent,
    questionsAttempted,
    questionsCorrect,
    questionsIncorrect,
    topicsPractised,
    chaptersTouched,
  );

  @override
  String toString() =>
      'PeriodSummary($bucket: $attemptCount attempts, '
      '${timeSpent.inSeconds}s, '
      '$questionsCorrect/$questionsAttempted correct, '
      '$topicsPractised topics, $chaptersTouched chapters)';
}

/// One local day's practice.
typedef DailySummary = PeriodSummary<CalendarDay>;

/// One ISO week's practice, Monday through Sunday.
typedef WeeklySummary = PeriodSummary<IsoWeek>;

/// One calendar month's practice.
typedef MonthlySummary = PeriodSummary<CalendarMonth>;

/// How one subject went over some set of attempts.
///
/// The set is whatever the caller passed in — a day, a week, all of history.
/// This type deliberately does not record which, because the same shape
/// answers "how is he doing at maths this week" and "how is he doing at maths
/// at all", and a bucket field would make one of those a lie.
final class SubjectAccuracy {
  final int subjectId;

  /// The name from the most recent attempt on this subject.
  ///
  /// Most recent rather than first, because StudyGo can rename a subject
  /// between syncs and the current name is the one the child sees in the app.
  /// Picking arbitrarily would make a report's labels depend on the order
  /// events happened to arrive from sync, which fans out over several
  /// endpoints and guarantees no order at all.
  final String subjectName;

  final int attemptCount;
  final int questionsAttempted;
  final int questionsCorrect;

  const SubjectAccuracy({
    required this.subjectId,
    required this.subjectName,
    required this.attemptCount,
    required this.questionsAttempted,
    required this.questionsCorrect,
  });

  /// Correct over attempted, or null when nothing was attempted.
  double? get accuracy =>
      questionsAttempted == 0 ? null : questionsCorrect / questionsAttempted;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SubjectAccuracy &&
          other.subjectId == subjectId &&
          other.subjectName == subjectName &&
          other.attemptCount == attemptCount &&
          other.questionsAttempted == questionsAttempted &&
          other.questionsCorrect == questionsCorrect;

  @override
  int get hashCode => Object.hash(
    subjectId,
    subjectName,
    attemptCount,
    questionsAttempted,
    questionsCorrect,
  );

  @override
  String toString() =>
      'SubjectAccuracy($subjectId "$subjectName", '
      '$questionsCorrect/$questionsAttempted over $attemptCount attempts)';
}

/// How one topic went over some set of attempts.
///
/// Carries the subject as well as the topic because a title on its own is not
/// a thing a parent can act on: "De afstand van een punt tot een lijn (MW)"
/// means something once it is filed under Wiskunde and nothing before that.
final class TopicAccuracy {
  final int topicId;

  /// The title from the most recent attempt. See [SubjectAccuracy.subjectName].
  final String topicTitle;

  final int subjectId;
  final String subjectName;

  final int attemptCount;
  final int questionsAttempted;
  final int questionsCorrect;

  const TopicAccuracy({
    required this.topicId,
    required this.topicTitle,
    required this.subjectId,
    required this.subjectName,
    required this.attemptCount,
    required this.questionsAttempted,
    required this.questionsCorrect,
  });

  /// Correct over attempted, or null when nothing was attempted.
  double? get accuracy =>
      questionsAttempted == 0 ? null : questionsCorrect / questionsAttempted;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TopicAccuracy &&
          other.topicId == topicId &&
          other.topicTitle == topicTitle &&
          other.subjectId == subjectId &&
          other.subjectName == subjectName &&
          other.attemptCount == attemptCount &&
          other.questionsAttempted == questionsAttempted &&
          other.questionsCorrect == questionsCorrect;

  @override
  int get hashCode => Object.hash(
    topicId,
    topicTitle,
    subjectId,
    subjectName,
    attemptCount,
    questionsAttempted,
    questionsCorrect,
  );

  @override
  String toString() =>
      'TopicAccuracy($topicId "$topicTitle", $subjectName, '
      '$questionsCorrect/$questionsAttempted over $attemptCount attempts)';
}

/// The streak this app can prove, from the attempts it can see.
///
/// "Consecutive local days with at least one completed attempt, counted back
/// from a reference day the caller supplies." Every word of that is load
/// bearing: *local* because a 23:30Z attempt is tomorrow in Amsterdam,
/// *calendar days* because two of them each year are not 24 hours long, and
/// *caller-supplied reference* because a streak that read the wall clock
/// could not be tested and would change while a report was on screen.
final class ComputedStreak {
  /// Length of the unbroken run, in days. Zero when the run has been broken.
  final int days;

  /// The day the count was taken from — "today" from the caller's point of
  /// view. Attempts after it are ignored entirely, so a report about last
  /// Tuesday says the same thing today as it will next year.
  final CalendarDay referenceDay;

  /// The most recent day with an attempt, at or before [referenceDay], or
  /// null if there are none.
  ///
  /// Kept even when [days] is zero, because "he last practised on the 12th"
  /// is the useful thing to say to a parent whose streak has just gone.
  final CalendarDay? lastPractisedDay;

  const ComputedStreak({
    required this.days,
    required this.referenceDay,
    required this.lastPractisedDay,
  });

  /// Whether the reference day itself has practice in it.
  bool get extendedOnReferenceDay => lastPractisedDay == referenceDay;

  /// A live streak that today has not yet extended.
  ///
  /// The state a parent opening the app over breakfast is actually in, and
  /// the reason [days] alone is not enough: a streak of 5 that already has
  /// today in it and a streak of 5 that will end at midnight are the same
  /// number and completely different news.
  bool get isAtRisk => days > 0 && !extendedOnReferenceDay;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ComputedStreak &&
          other.days == days &&
          other.referenceDay == referenceDay &&
          other.lastPractisedDay == lastPractisedDay;

  @override
  int get hashCode => Object.hash(days, referenceDay, lastPractisedDay);

  @override
  String toString() =>
      'ComputedStreak($days days to $referenceDay, '
      'last practised ${lastPractisedDay ?? 'never'}'
      '${isAtRisk ? ', at risk' : ''})';
}

/// StudyGo's own streak, as they reported it, with the moment we heard it.
///
/// [observedAt] is not decoration. A profile fetched last Tuesday still says
/// 13, and a dashboard that prints 13 today without saying when it heard so
/// is showing a stale number as a current one. Phase 5 needs the date to
/// write "13, as of Tuesday".
final class ReportedStreak {
  /// `streak.count` — 13 in the captured payload.
  final int days;

  /// `streak.is_active`. False with a non-zero [days] is StudyGo saying the
  /// streak has lapsed and not yet been reset to zero, which makes [days] a
  /// number about the past. Showing it as a headline in that state would be
  /// worse than showing nothing.
  final bool isActive;

  /// When the snapshot carrying this was fetched. May be UTC or local — see
  /// `StudyGoEvent.observedAt` — so compare it as an instant, never with
  /// `==`.
  final DateTime observedAt;

  const ReportedStreak({
    required this.days,
    required this.isActive,
    required this.observedAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportedStreak &&
          other.days == days &&
          other.isActive == isActive &&
          other.observedAt == observedAt;

  @override
  int get hashCode => Object.hash(days, isActive, observedAt);

  @override
  String toString() =>
      'ReportedStreak($days days, '
      'active: $isActive, observed $observedAt)';
}

/// Why the two streak numbers differ, when they do.
///
/// The classification exists because the difference is *not symmetric*, and
/// treating it as a plain mismatch throws that away. StudyGo counts activity
/// this app cannot see — word lists, live battles, item types outside the
/// exercise endpoints — so their number can legitimately exceed ours by any
/// amount. Nothing makes ours legitimately exceed theirs. One direction is
/// therefore expected and the other is a symptom, and a parent asking "why
/// does it say 13 here and 3 there" deserves an answer that knows which.
enum StreakDivergence {
  /// No `ProfileSnapshot` in the stream, so there is nothing to compare
  /// against. Distinct from agreement at zero.
  unknown,

  /// The two numbers match.
  agree,

  /// StudyGo counts more days than we do — the expected direction. Our
  /// number is a lower bound on theirs, and the gap is the activity that
  /// never reaches the exercise endpoints.
  unseenActivity,

  /// We count more days than StudyGo does, which unseen activity cannot
  /// explain. Something else is true instead: the snapshot is stale, their
  /// day boundary is not the device's, or their streak lapsed and reset while
  /// our attempts kept accumulating. Worth surfacing rather than averaging
  /// away.
  unexplained,
}

/// Both streaks, side by side, with no way to read one number.
///
/// This is the shape the reconciliation question resolves to. There is
/// deliberately no `StreakStatus.days`: a single field would be a merge, and
/// whichever rule it implemented — prefer theirs, prefer ours, take the max —
/// would be a number a parent could not get an explanation for. Provenance is
/// structural here rather than documented, because a comment saying "do not
/// merge these" is one refactor away from being ignored.
///
/// The two are not interchangeable. [reported] is what the child sees in
/// StudyGo, so it is what a dashboard should lead with or an argument
/// follows. [computed] is the one this app can justify day by day, and it is
/// the one that can say *which* days.
final class StreakStatus {
  /// Our number, from the attempts in the stream.
  final ComputedStreak computed;

  /// StudyGo's number, from the most recently observed `ProfileSnapshot`, or
  /// null if the stream contains none.
  final ReportedStreak? reported;

  const StreakStatus({required this.computed, this.reported});

  /// How the two relate. See [StreakDivergence].
  StreakDivergence get divergence {
    final theirs = reported;
    if (theirs == null) return StreakDivergence.unknown;
    if (theirs.days == computed.days) return StreakDivergence.agree;
    return theirs.days > computed.days
        ? StreakDivergence.unseenActivity
        : StreakDivergence.unexplained;
  }

  /// Their number minus ours, or null when there is nothing to compare.
  ///
  /// Positive is the ordinary case: days of practice this app never saw.
  int? get difference =>
      reported == null ? null : reported!.days - computed.days;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StreakStatus &&
          other.computed == computed &&
          other.reported == reported;

  @override
  int get hashCode => Object.hash(computed, reported);

  @override
  String toString() =>
      'StreakStatus(computed: $computed, '
      'reported: ${reported ?? 'none'}, $divergence)';
}

/// Which days of one week had a finished exercise, and which have happened.
///
/// The shape behind the count. [GoalProgress] already reduced this to
/// "3 of 4 days" and threw the rest away — it computed exactly this set
/// internally and returned only its size — which is enough to say whether an
/// aim was met and not enough to say anything else. Three practice days in a
/// week is a different week depending on whether they were Monday, Tuesday,
/// Wednesday or Monday, Thursday, Sunday, and the distributed-practice
/// argument in [PracticeGoal] is the reason it matters: the same total spread
/// across the week is worth more than the same total in a block. A count
/// cannot show that. Seven marks can.
///
/// **Independent of any goal, deliberately.** Which days he practised is an
/// observation; a target is not. `GoalProgress` cannot exist until somebody
/// has chosen a number, and a parent who never sets one should still be able
/// to see the week. So this stands on its own and the goal reads from it,
/// rather than this hanging off the goal.
///
/// **[through] is the honest half.** Without it a Wednesday looks identical to
/// a week in which Thursday through Sunday were skipped, because both have
/// four days with nothing in them. The days that have not happened yet are not
/// days without practice, and anything rendering this has to be able to tell
/// them apart.
final class PracticeWeek {
  final IsoWeek week;

  /// The last day of [week] that has happened, inclusive.
  ///
  /// The reference day inside the week, or the week's last day once it is
  /// over. Never outside the week.
  final CalendarDay through;

  /// The days in [week] with at least one finished exercise, at or before
  /// [through].
  ///
  /// "Finished exercise" and not "practice", the same floor [GoalProgress]
  /// documents: StudyGo counts word lists, quizzes and live battles that never
  /// reach the endpoints this app reads.
  final Set<CalendarDay> practised;

  /// Whether the week has ended, as opposed to having reached its last day.
  ///
  /// [through] cannot say: it is the reference day, or the week's last day
  /// once the week is over, so on a Sunday the two read the same. And they
  /// mean different things — a Sunday still has a day in it, and "the week is
  /// over" or "practised on three days" (without "so far") said on Sunday
  /// morning tells a parent there is nothing left to act on. False for the
  /// week containing now, which is the week the header shows.
  final bool over;

  const PracticeWeek({
    required this.week,
    required this.through,
    required this.practised,
    this.over = false,
  });

  /// All seven days, Monday first, whether or not they have happened.
  ///
  /// The full week rather than only the elapsed part, because a strip that
  /// grew from one mark on Monday to seven on Sunday would move every other
  /// element on the screen as the week went on.
  List<CalendarDay> get days =>
      [for (var i = 0; i < 7; i++) week.start.addDays(i)];

  bool practisedOn(CalendarDay day) => practised.contains(day);

  /// Whether [day] has happened, so an empty mark can mean "not yet" rather
  /// than "no".
  bool hasHappened(CalendarDay day) => day.compareTo(through) <= 0;

  int get daysPractised => practised.length;

  /// How many of the week's seven days have happened, including [through].
  int get daysElapsed => (week.start.daysUntil(through) + 1).clamp(0, 7);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PracticeWeek &&
          other.week == week &&
          other.through == through &&
          other.over == over &&
          // Set equality, not identity: two engines given the same events
          // must produce equal weeks, and the dashboard's memo compares by
          // value.
          other.practised.length == practised.length &&
          other.practised.containsAll(practised);

  @override
  int get hashCode => Object.hash(
        week,
        through,
        over,
        // Order-independent, so a set that hashes the same is the same week
        // however it was built.
        practised.fold<int>(0, (a, d) => a ^ d.hashCode),
      );

  @override
  String toString() => 'PracticeWeek($week, through $through, '
      '$daysPractised of $daysElapsed days practised${over ? ', over' : ''})';
}
