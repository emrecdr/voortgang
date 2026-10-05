import 'time_buckets.dart';

/// What "enough" was decided to mean.
///
/// The first thing in this app that is not an observation. Every other number
/// here describes what happened; this one describes what somebody wanted to
/// happen, and the difference is the difference between a monitor and a tool.
/// Without it the dashboard can say "he practised on three days" and can never
/// say whether three was the point.
///
/// **Days per week, not minutes.** Three reasons, in order of weight.
///
/// The first is that it is the measure the evidence supports. Retrieval-
/// practice research is consistent that how practice is *distributed* predicts
/// retention better than how much time it totals — which is the same finding
/// `FadingTopic` is built on, applied to the target rather than to the
/// ranking. Four short sittings across a week beat one long one, and a
/// minutes-per-week goal would score them the other way round.
///
/// The second is that it is the measure this app reports most honestly.
/// Minutes are StudyGo's figure and are capped when implausible; questions are
/// undercounted wherever the exercise endpoints cannot see practice. "Was
/// there a finished exercise on this day" is the most robust fact in the
/// store, and a target should be set in the units the answer is solid in.
///
/// The third is that it is the one a household can actually act on. "Twenty
/// minutes a day" is a stopwatch; "four evenings a week" is a plan.
///
/// **Not gamification, deliberately.** No streak of goal-hits, no ring, no
/// celebration, no notification when it lapses. `focus.dart` states the tone
/// this project holds to — *it reports; it does not diagnose* — and a goal is
/// exactly where an app of this kind starts nagging. The whole feature is one
/// line of arithmetic and one line of text.
final class PracticeGoal {
  /// The narrowest useful target. Zero is not a goal, it is the absence of
  /// one, and is represented by having no [PracticeGoal] at all rather than
  /// by a goal of nothing.
  static const int minDays = 1;

  /// Every day. Above this there is no week left to aim at.
  static const int maxDays = 7;

  final int daysPerWeek;

  const PracticeGoal(this.daysPerWeek)
      : assert(daysPerWeek >= minDays && daysPerWeek <= maxDays,
            'a target outside 1..7 is not a week');

  /// [days] as a goal, or null when it is outside the range or absent.
  ///
  /// The parsing seam: a value read back from storage is whatever was
  /// written, and a database that has been edited by hand should produce "no
  /// goal" rather than an assertion failure in release, where asserts do not
  /// run and the range would otherwise go unchecked.
  static PracticeGoal? fromStored(int? days) =>
      days == null || days < minDays || days > maxDays
          ? null
          : PracticeGoal(days);

  @override
  bool operator ==(Object other) =>
      other is PracticeGoal && other.daysPerWeek == daysPerWeek;

  @override
  int get hashCode => daysPerWeek.hashCode;

  @override
  String toString() => 'PracticeGoal($daysPerWeek days/week)';
}

/// A goal and the week measured against it.
///
/// Pure, like everything in this layer: the reference instant is supplied and
/// nothing here reads a clock.
final class GoalProgress {
  final PracticeGoal goal;

  /// The week being measured.
  final IsoWeek week;

  /// Days in [week] with at least one finished exercise, at or before the
  /// reference day.
  ///
  /// "Finished exercise" and not "practice", and the distinction is the
  /// honest one: StudyGo counts word lists, quizzes and live battles that
  /// never reach the endpoints this app reads, so this is a floor on what the
  /// child did rather than a measurement of it. The same blind spot that lets
  /// StudyGo's streak legitimately exceed ours — see `StreakDivergence`.
  final int daysPractised;

  /// How many of the week's seven days have happened, including the reference
  /// day itself.
  ///
  /// Seven for any week that is over. The distinction is what lets a shortfall
  /// on Wednesday read differently from the same shortfall on Sunday night.
  final int daysElapsed;

  /// Whether the reference day can still add a day: the week is not over and
  /// nothing is finished on that day yet.
  ///
  /// [daysElapsed] counts the reference day, so without this a Sunday morning
  /// had no days left and read "The week is over", and a Saturday morning
  /// two short read as out of reach — with both days still to come.
  final bool todayOpen;

  /// Whether the week has ended, rather than reached its last day. See
  /// `PracticeWeek.over`.
  final bool weekOver;

  const GoalProgress({
    required this.goal,
    required this.week,
    required this.daysPractised,
    required this.daysElapsed,
    this.todayOpen = false,
    this.weekOver = false,
  });

  /// Whether the target has been reached. Never un-reached by later days.
  bool get met => daysPractised >= goal.daysPerWeek;

  /// Days of this week that can still add one: those still to come, and the
  /// reference day itself while nothing is finished on it. Zero once the
  /// week is over.
  int get daysLeft => 7 - daysElapsed + (todayOpen ? 1 : 0);

  /// How many more days are needed. Zero once [met].
  int get shortfall =>
      met ? 0 : goal.daysPerWeek - daysPractised;

  /// Whether the target can still be reached in the days that remain.
  ///
  /// False is a fact, not a verdict, and the copy that renders it says so
  /// plainly rather than softening it. A parent who wants to know on Friday
  /// that the week is already short is exactly who this feature is for; one
  /// who finds out on Monday cannot do anything about it.
  bool get stillPossible => met || shortfall <= daysLeft;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GoalProgress &&
          other.goal == goal &&
          other.week == week &&
          other.daysPractised == daysPractised &&
          other.daysElapsed == daysElapsed &&
          other.todayOpen == todayOpen &&
          other.weekOver == weekOver;

  @override
  int get hashCode => Object.hash(
      goal, week, daysPractised, daysElapsed, todayOpen, weekOver);

  @override
  String toString() => 'GoalProgress($daysPractised of ${goal.daysPerWeek} '
      'in $week, day $daysElapsed of 7'
      '${met ? ', met' : stillPossible ? '' : ', out of reach'})';
}
