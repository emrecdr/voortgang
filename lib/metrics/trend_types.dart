/// The three metrics with judgement in them, as values: is he getting better,
/// what is he getting wrong, and what has he not done yet.
///
/// A second vocabulary file beside `metric_types.dart` rather than more of
/// it, for one reason: everything there is arithmetic nobody can argue with —
/// a sum of seconds, a count of distinct ids — and everything here rests on a
/// number somebody chose. A window length, a half-life, a minimum sample, a
/// weight for a skipped question. Those choices are the substance of this
/// file, they are all written down beside the constants that encode them, and
/// keeping them together is what lets a future reader disagree with one of
/// them without reading the other six hundred lines. Five decisions shaped
/// what follows.
///
/// **"Not enough data" is a type, not a sentinel.** [SubjectTrend] is sealed
/// and the case with no answer — [TrendNotEnoughData] — has no accuracy field
/// to read. That is the same move `StreakStatus` made in dropping `.days`: a
/// nullable double or a `-1` would let a caller print a trend that was never
/// computed, and the caller that got it wrong would be a chart four layers
/// away from here. The compiler refuses instead.
///
/// **A direction is only claimed when the numbers can carry one.** Accuracy
/// over a few dozen questions is a noisy estimate, and the difference of two
/// noisy estimates is noisier still. [TrendComparison] therefore compares its
/// change against a band derived from its own sample sizes rather than
/// against a fixed number of points, and answers `steady` inside it — see
/// [TrendComparison.noiseThreshold] for the arithmetic and for why the band
/// is deliberately weaker than a paper's.
///
/// **A weak spot is a rate, damped, not a count.** The full argument is on
/// [TopicWeakSpot.score]. In one line: a count ranks whatever was practised
/// most, a raw rate ranks whatever was practised least, and neither is a
/// thing to act on.
///
/// **Nothing here holds a child's answer text.** [TopicWeakSpot] names a
/// topic and counts questions. It is one step from a chart and two from an
/// export, and `QuestionOutcome.givenAnswer` — the child's own words — is
/// read to decide whether a question was wrong and then dropped on the floor.
/// There is no field on any type in this file that could carry it.
///
/// **Nothing here is a display string.** Same rule as next door: no rounding,
/// no "down 6 points since July", no locale. [TopicWeakSpot.score] is a bare
/// number whose only meaning is the order it induces, and Phase 5 is expected
/// to show the counts beside it rather than the score itself.
library;

import 'dart:math' as math;

import 'time_buckets.dart';

/// The two stretches of calendar a trend compares, both inclusive.
///
/// Carried on every [SubjectTrend] rather than returned once beside the list,
/// because a row that travels — into a report, into a chart, into a
/// notification — has to be able to say what it is a trend *over*. "Down 8
/// points" is not a fact until "since when" is attached to it.
final class TrendWindow {
  /// First day of the recent stretch, inclusive.
  final CalendarDay recentStart;

  /// Last day of the recent stretch, inclusive — the reference day itself.
  final CalendarDay recentEnd;

  /// First day of the stretch immediately before it, inclusive.
  final CalendarDay previousStart;

  /// Last day of that stretch, inclusive — the day before [recentStart].
  final CalendarDay previousEnd;

  const TrendWindow({
    required this.recentStart,
    required this.recentEnd,
    required this.previousStart,
    required this.previousEnd,
  });

  /// The two equal stretches of [days] ending on [referenceDay].
  ///
  /// Back-to-back and non-overlapping by construction, which is the property
  /// that makes the comparison mean anything: an overlap would put the same
  /// attempt on both sides and damp every change toward zero.
  factory TrendWindow.endingOn(CalendarDay referenceDay, int days) {
    assert(days > 0, 'a window of $days days has no contents to compare');
    final recentStart = referenceDay.addDays(-(days - 1));
    return TrendWindow(
      recentStart: recentStart,
      recentEnd: referenceDay,
      previousStart: recentStart.addDays(-days),
      previousEnd: recentStart.addDays(-1),
    );
  }

  /// Whether [day] falls in the recent stretch.
  bool containsRecent(CalendarDay day) =>
      day.compareTo(recentStart) >= 0 && day.compareTo(recentEnd) <= 0;

  /// Whether [day] falls in the stretch before it.
  bool containsPrevious(CalendarDay day) =>
      day.compareTo(previousStart) >= 0 && day.compareTo(previousEnd) <= 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrendWindow &&
          other.recentStart == recentStart &&
          other.recentEnd == recentEnd &&
          other.previousStart == previousStart &&
          other.previousEnd == previousEnd;

  @override
  int get hashCode =>
      Object.hash(recentStart, recentEnd, previousStart, previousEnd);

  @override
  String toString() =>
      'TrendWindow($previousStart..$previousEnd -> $recentStart..$recentEnd)';
}

/// What one subject did in one stretch of the calendar.
///
/// Deliberately raw. It carries the counts a trend was computed from so that
/// a report can show its working — "74% over 27 questions, up from 61% over
/// 22" is a sentence a parent can check, and "up 13 points" on its own is one
/// they have to take on trust.
final class TrendSample {
  final int attemptCount;
  final int questionsAttempted;
  final int questionsCorrect;

  const TrendSample({
    required this.attemptCount,
    required this.questionsAttempted,
    required this.questionsCorrect,
  });

  /// A stretch with no practice in it.
  const TrendSample.empty()
    : attemptCount = 0,
      questionsAttempted = 0,
      questionsCorrect = 0;

  /// Correct over attempted, or null when nothing was attempted.
  ///
  /// Null rather than zero for the reason `PeriodSummary.accuracy` gives:
  /// zero reads as "got everything wrong", which is a different fact about a
  /// child than "did not practise" and one a parent would act on differently.
  double? get accuracy =>
      questionsAttempted == 0 ? null : questionsCorrect / questionsAttempted;

  /// Whether this stretch holds enough practice to be worth a number.
  ///
  /// The `questionsAttempted > 0` clause is not redundant with the minimums:
  /// it is what lets the sealed subclasses below expose a non-null accuracy
  /// without a bang that could ever fire, whatever minimums a caller passes.
  bool meets({required int minimumAttempts, required int minimumQuestions}) =>
      questionsAttempted > 0 &&
      attemptCount >= minimumAttempts &&
      questionsAttempted >= minimumQuestions;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrendSample &&
          other.attemptCount == attemptCount &&
          other.questionsAttempted == questionsAttempted &&
          other.questionsCorrect == questionsCorrect;

  @override
  int get hashCode =>
      Object.hash(attemptCount, questionsAttempted, questionsCorrect);

  @override
  String toString() =>
      'TrendSample($questionsCorrect/$questionsAttempted '
      'over $attemptCount attempts)';
}

/// Which way a subject is going, once the numbers can carry an answer.
enum TrendDirection {
  /// Accuracy rose by more than the sample sizes can explain as noise.
  improving,

  /// The change is inside the noise band. Not "no change" — a real 6-point
  /// move over forty questions lands here, because forty questions cannot
  /// tell a real 6-point move from an unlucky fortnight.
  steady,

  /// Accuracy fell by more than the sample sizes can explain as noise.
  declining,
}

/// How one subject's accuracy compares with the stretch before it.
///
/// Sealed, with three cases, where the plan asked for two. The third
/// ([TrendBaseline]) is the state the real data spends most of its time in:
/// a burst of practice this month and nothing comparable last month. Folding
/// it into "not enough data" would throw away a perfectly good current
/// accuracy, and folding it into a comparison would mean inventing a prior
/// number to compare against. It is its own answer, and it is the honest one:
/// *here is where he is; there is nothing to compare it with yet.*
///
/// The window bounds and both samples are on the base class rather than only
/// on the cases that use them, because the interesting question about a
/// [TrendNotEnoughData] is usually *how* short it fell — one attempt, or
/// none at all.
sealed class SubjectTrend {
  /// How long the rolling window is, in days, and the length of the stretch
  /// it is compared against.
  ///
  /// Four weeks, and the reason is this child rather than a round number.
  /// The captured history has practice on 2 July, 6 July, 3 August, 23 August
  /// and 24 August — bursts, not a daily habit. Take 25 August as the day a
  /// parent opens the app and run the three candidate windows against that
  /// real calendar:
  ///
  /// | Window | Recent stretch | Previous stretch |
  /// |---|---|---|
  /// | 7 days | 19–25 Aug: two bursts | 12–18 Aug: **empty** |
  /// | 14 days | 12–25 Aug: two bursts | 29 Jul–11 Aug: one burst |
  /// | 28 days | 29 Jul–25 Aug: three bursts | 1–28 Jul: two bursts |
  ///
  /// A week has no comparison to make at all, which is the "too short is
  /// noise" failure in its terminal form: no answer, most of the time. Four
  /// weeks is the shortest window that puts a comparable amount of practice
  /// on both sides for a child who practises like this one.
  ///
  /// It is capped there rather than extended because the other failure is
  /// real too. A term-long window would still have most of July in it at the
  /// end of September, and a slide that began in September would be averaged
  /// against the summer until it was too late to matter.
  ///
  /// Twenty-eight is also a whole number of weeks, so both stretches contain
  /// exactly four of each weekday. Any window that is not a multiple of seven
  /// contains an uneven number of weekends, and for a child who practises
  /// mostly on weekday evenings that alone would move the comparison — an
  /// artefact of the calendar arriving as if it were news about the child.
  static const int defaultWindowDays = 28;

  /// The fewest attempts a stretch may hold and still be given a number.
  ///
  /// Two, because one attempt is one sitting, and a sitting can be spoiled by
  /// a bad evening, a phone, or a single topic that happened to be hard. Two
  /// separate sittings is the least that can be called a pattern rather than
  /// an evening.
  static const int defaultMinimumAttempts = 2;

  /// The fewest questions a stretch may hold and still be given a number.
  ///
  /// Six, which is two of the short exercises StudyGo actually serves: the
  /// captured topics run to 3, 3, 4 and 13 questions, so a threshold set for
  /// a textbook sample size would report "not enough data" forever and the
  /// metric would never fire at all.
  ///
  /// It is set this low on purpose, and the slack is taken up elsewhere. The
  /// gate answers "is there anything here"; whether a *difference* is real is
  /// [TrendComparison.noiseThreshold]'s job, and that one scales with the
  /// sample rather than being a constant. Six questions clears the case the
  /// gate exists for — a single one-question attempt scored 0% is not a
  /// hundred-point slide — and leaves the harder judgement to the part of the
  /// design that can actually make it.
  static const int defaultMinimumQuestions = 6;

  final int subjectId;

  /// The name from the most recent attempt, per `SubjectAccuracy.subjectName`.
  final String subjectName;

  /// The two stretches this row is about.
  final TrendWindow window;

  /// Practice inside [TrendWindow.recentStart]..[TrendWindow.recentEnd].
  final TrendSample recent;

  /// Practice inside the stretch immediately before it.
  final TrendSample previous;

  const SubjectTrend({
    required this.subjectId,
    required this.subjectName,
    required this.window,
    required this.recent,
    required this.previous,
  });

  /// How long the recent stretch is, in days. Both stretches are this long.
  int get windowDays => window.recentStart.daysUntil(window.recentEnd) + 1;
}

/// Not enough recent practice to report an accuracy at all.
///
/// A distinct type rather than a null or a zero because the alternative
/// misinforms in a specific and damaging way: a single one-question attempt
/// scored 0% is arithmetically 0% accuracy and a 100-point drop, and printing
/// that would send a parent to have a conversation about nothing. There is no
/// accuracy on this class to print.
final class TrendNotEnoughData extends SubjectTrend {
  const TrendNotEnoughData({
    required super.subjectId,
    required super.subjectName,
    required super.window,
    required super.recent,
    required super.previous,
  });

  /// Nothing at all in the recent stretch — he has stopped, rather than done
  /// a little. Worth saying differently, and the only reason this class
  /// carries its samples.
  bool get noRecentPractice => recent.attemptCount == 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrendNotEnoughData &&
          other.subjectId == subjectId &&
          other.subjectName == subjectName &&
          other.window == window &&
          other.recent == recent &&
          other.previous == previous;

  @override
  int get hashCode =>
      Object.hash(subjectId, subjectName, window, recent, previous);

  @override
  String toString() =>
      'TrendNotEnoughData($subjectId "$subjectName", recent: $recent)';
}

/// A solid recent accuracy with nothing comparable to hold it against.
///
/// The shape of a child who took July off, or who started a subject this
/// term. [accuracy] is a real number and safe to show; what must not be shown
/// beside it is a direction, because there is no earlier number to have moved
/// from.
final class TrendBaseline extends SubjectTrend {
  const TrendBaseline({
    required super.subjectId,
    required super.subjectName,
    required super.window,
    required super.recent,
    required super.previous,
  });

  /// Correct over attempted in the recent stretch. Non-null by construction:
  /// this class is only built when [TrendSample.meets] held, and that
  /// requires at least one question.
  double get accuracy => recent.accuracy!;

  /// No practice at all in the earlier stretch, as against a little.
  bool get noPreviousPractice => previous.attemptCount == 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrendBaseline &&
          other.subjectId == subjectId &&
          other.subjectName == subjectName &&
          other.window == window &&
          other.recent == recent &&
          other.previous == previous;

  @override
  int get hashCode =>
      Object.hash(subjectId, subjectName, window, recent, previous);

  @override
  String toString() =>
      'TrendBaseline($subjectId "$subjectName", '
      '${(accuracy * 100).toStringAsFixed(0)}% over '
      '${recent.questionsAttempted} questions, no prior period)';
}

/// Both stretches hold enough practice, so the two can be compared.
///
/// [change] is always available and is the number a chart plots. [direction]
/// is the number a *sentence* is written from, and it is the conservative
/// one: it answers `steady` unless the move is bigger than the sample sizes
/// can explain away.
final class TrendComparison extends SubjectTrend {
  const TrendComparison({
    required super.subjectId,
    required super.subjectName,
    required super.window,
    required super.recent,
    required super.previous,
  });

  /// How many standard errors a change must clear to be called a direction.
  ///
  /// 1.28 is the two-sided 80% band, and it is deliberately weaker than the
  /// 1.96 (95%) a paper would use. The costs here are not symmetric: a false
  /// "declining" costs one unnecessary conversation over dinner, and a missed
  /// slide costs a term of drifting. Roughly one call in five lands on the
  /// wrong side of that trade at this setting, which is the right way round.
  /// A stricter band was tried against this child's real volumes — three or
  /// four short exercises a fortnight — and reported `steady` for every
  /// change short of forty points, which is a metric that has stopped being a
  /// metric.
  static const double confidenceZ = 1.28;

  /// The smallest change ever called a direction, whatever the sample size.
  ///
  /// Without a floor the band shrinks with the square root of the sample, and
  /// a child who one day practises in volume would start getting "declining"
  /// for a one-point move. Five points is one question in twenty — the
  /// smallest change any single answer could have caused — and nothing a
  /// parent could do differently would move a number by less.
  static const double minimumChange = 0.05;

  /// Recent accuracy minus previous accuracy, in fraction units.
  ///
  /// Positive is better. Both are non-null by construction; see
  /// [TrendBaseline.accuracy].
  double get change => recent.accuracy! - previous.accuracy!;

  /// How big a change these two samples could produce by chance alone.
  ///
  /// The standard error of a difference of two proportions, under the null
  /// hypothesis that both stretches came from the same underlying accuracy —
  /// so the two are pooled to estimate it — scaled by [confidenceZ] and
  /// floored at [minimumChange].
  ///
  /// This is the answer to "a window too short is noise". The window length
  /// is fixed at four weeks for calendar reasons (see
  /// [SubjectTrend.defaultWindowDays]), so it cannot also be tuned to
  /// control noise; the noise is handled here instead, where it can adapt to
  /// how much practice the four weeks actually contained. Twenty questions a
  /// side gives a band of about 25 points, a hundred a side about 11, and the
  /// same change is therefore reported differently depending on how much
  /// evidence stands behind it — which is exactly right, and is not
  /// something a fixed threshold in points can do.
  double get noiseThreshold {
    final total = recent.questionsAttempted + previous.questionsAttempted;
    final pooled =
        (recent.questionsCorrect + previous.questionsCorrect) / total;
    final variance =
        pooled *
        (1 - pooled) *
        (1 / recent.questionsAttempted + 1 / previous.questionsAttempted);
    return math.max(confidenceZ * math.sqrt(variance), minimumChange);
  }

  /// Which way this subject is going, or [TrendDirection.steady] when the
  /// move is inside [noiseThreshold].
  TrendDirection get direction {
    final delta = change;
    if (delta.abs() < noiseThreshold) return TrendDirection.steady;
    return delta > 0 ? TrendDirection.improving : TrendDirection.declining;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrendComparison &&
          other.subjectId == subjectId &&
          other.subjectName == subjectName &&
          other.window == window &&
          other.recent == recent &&
          other.previous == previous;

  @override
  int get hashCode =>
      Object.hash(subjectId, subjectName, window, recent, previous);

  @override
  String toString() =>
      'TrendComparison($subjectId "$subjectName", $direction, '
      '${(change * 100).toStringAsFixed(1)} points '
      'against a ${(noiseThreshold * 100).toStringAsFixed(1)} band, '
      '$recent vs $previous)';
}

/// One topic the child is getting wrong, with the evidence behind the claim.
///
/// The row a parent acts on, so every field on it is something that can be
/// said out loud: *"Aanzichten — 3 of 7 wrong, last struggled on 24 August,
/// and StudyGo flags it as difficult too."* [score] is the only field that
/// cannot be said out loud, and it exists only to induce the order.
final class TopicWeakSpot {
  /// How long it takes a struggle to lose half its weight, in days.
  ///
  /// Three weeks, chosen from how this child actually practises rather than
  /// from a round number. The captured history has bursts on 2 July, 6 July,
  /// 3 August, 23 August and 24 August: the gaps *between bursts* are 28 and
  /// 20 days, so about three weeks is the interval at which the next session
  /// arrives.
  ///
  /// Setting the half-life to that interval gives the property the metric
  /// needs. When a new burst happens, the previous burst still carries half
  /// its weight — present in the ranking, and outrankable by anything from
  /// today. A much shorter half-life (a week, say) would erase the previous
  /// burst before the next one began, and the list would be redrawn from
  /// scratch every session, which is not a weak-spot report, it is a report
  /// on the last hour. A much longer one (a term) would leave July at four
  /// fifths of its weight in late August and bury a struggle that started
  /// last week under one that is over.
  ///
  /// Concretely, at three weeks: today counts 1.00, a week ago 0.79, three
  /// weeks ago 0.50, six weeks ago 0.25, a term ago 0.10.
  static const double defaultHalfLifeDays = 21;

  /// Questions of imaginary all-correct evidence every topic starts with.
  ///
  /// This is what stops a thin sample from winning, and it is the whole
  /// answer to "count or rate" — see [score]. Five is one short StudyGo
  /// exercise: the captured topics are 3, 3, 4 and 13 questions, so five is
  /// "about one sitting" in the units this child actually practises in.
  ///
  /// The effect is that a topic has to be practised properly before a bad
  /// rate can lift it to the top. One wrong answer out of one question scores
  /// 1/(1+5); two wrong out of three scores 2/(3+5), nearly half as much
  /// again. The first is a slip, the second is a lesson that did not land,
  /// and the ranking now knows the difference.
  static const double defaultPriorQuestions = 5;

  /// What a skipped question counts for, against 1.0 for a wrong one.
  ///
  /// `QuestionOutcome.wasSkipped` is independent of `wasCorrect` and means
  /// something different: not "got it wrong" but "did not try". Counting a
  /// skip as a wrong answer would invent an error the child never made, and
  /// ignoring it would throw away the clearest avoidance signal in the data —
  /// a child who skips five questions on one topic is telling you something
  /// about that topic. Half is a judgement, and it is stated as one: skipping
  /// is real evidence of trouble and weaker evidence than answering wrongly,
  /// because a skip can also be a tired evening or a clock running out.
  ///
  /// Skips stay in the denominator. They were served to the child and are
  /// part of what he was asked; leaving them out would let a topic he skipped
  /// wholesale score above 1.0, which is not a rate.
  static const double skippedWeight = 0.5;

  /// How much StudyGo's own `difficult` flag lifts a topic's [score].
  ///
  /// A second opinion, not an observation. StudyGo will not say how it
  /// decided or when, so the flag adjusts the order of topics this app
  /// already has evidence about and never invents one: a flagged topic with
  /// no wrong answers is not a weak spot, it is a suggestion, and it belongs
  /// in [NotStartedTopic] or nowhere. A quarter is enough to break a near-tie
  /// in StudyGo's favour and not enough to lift a topic the child is
  /// demonstrably fine at.
  static const double difficultBoost = 1.25;

  /// How long a clean attempt has to be to clear a topic off the list.
  ///
  /// Three questions, which is the shortest exercise StudyGo actually serves
  /// in the captured data. Below that, "he got them all right" is one lucky
  /// answer.
  static const int recoveryQuestions = 3;

  final int topicId;

  /// The title from the most recent attempt, per `TopicAccuracy.topicTitle`.
  final String topicTitle;

  final int subjectId;
  final String subjectName;

  /// Questions served on this topic, at or before the reference day.
  ///
  /// Raw counts, undecayed, because these are what a report shows. The
  /// decayed versions below are what the ranking used and are carried so the
  /// order can be explained rather than only obeyed.
  final int questionsSeen;

  /// Questions answered wrongly, excluding skips.
  final int questionsWrong;

  /// Questions the child skipped. See [skippedWeight].
  final int questionsSkipped;

  /// The most recent local day carrying a wrong or skipped answer.
  ///
  /// The single most useful field here for a parent: "he last got this wrong
  /// on 6 July" is a different conversation from "he last got this wrong
  /// yesterday", and the [score] deliberately compresses that difference into
  /// a number nobody can read.
  final CalendarDay lastStruggledOn;

  /// The most recent local day with any attempt on this topic.
  ///
  /// Later than [lastStruggledOn] means he has been back since and still has
  /// not cleared it — the attempt was not error-free, or was too short to
  /// count as recovery.
  final CalendarDay lastPractisedOn;

  /// StudyGo's own `difficult` flag, from the newest snapshot of this topic,
  /// or false when no snapshot has been seen.
  final bool flaggedDifficult;

  /// Decayed wrong-and-skipped weight — the evidence in the numerator.
  final double weightedWrong;

  /// Decayed question count — the evidence in the denominator.
  final double weightedSeen;

  /// The ranking number. Meaningless on its own; only the order matters.
  ///
  /// **Count or rate?** Neither, alone, and the case that decides it is the
  /// one worth writing down: a 13-question topic with 3 wrong against a
  /// 3-question topic with 2 wrong.
  ///
  /// Ranking by raw count puts the 13-question topic first, and count ranks
  /// whatever was practised most. A child grinding away at a long topic
  /// accumulates errors at 90% accuracy and would sit permanently at the top
  /// of a list titled "weak spots to act on", while the topic he did once and
  /// bounced off never appears.
  ///
  /// Ranking by raw rate puts a one-question topic answered wrongly at 100%,
  /// above everything, forever. Rate ranks whatever was practised *least*,
  /// and the top of the list fills with noise.
  ///
  /// So: a rate, damped by [defaultPriorQuestions] questions of imaginary
  /// clean evidence, over recency-decayed counts —
  ///
  ///     weightedWrong / (weightedSeen + prior), times the difficult boost
  ///
  /// On the deciding case, at equal recency, that is 3/(13+5) = 0.167 against
  /// 2/(3+5) = 0.250, and the short topic wins. That is the intended answer
  /// and it is a claim about children rather than about arithmetic: two wrong
  /// out of three is a lesson that did not land, and three wrong out of
  /// thirteen is ordinary learning. The same formula puts a single wrong
  /// answer on a single question at 1/(1+5) = 0.167 — level with the
  /// 13-question topic on score, and below it on the tiebreak, because it has
  /// less evidence behind it.
  ///
  /// The decay does the rest. Because the prior is *not* decayed, a topic
  /// whose evidence has faded is compared against a constant that has not,
  /// so its score falls faster than its counts do, and a topic last touched
  /// in July settles toward zero rather than toward its old rate.
  final double score;

  const TopicWeakSpot({
    required this.topicId,
    required this.topicTitle,
    required this.subjectId,
    required this.subjectName,
    required this.questionsSeen,
    required this.questionsWrong,
    required this.questionsSkipped,
    required this.lastStruggledOn,
    required this.lastPractisedOn,
    required this.flaggedDifficult,
    required this.weightedWrong,
    required this.weightedSeen,
    required this.score,
  });

  /// Wrong plus skipped, which is what [weightedWrong] decays.
  int get questionsMissed => questionsWrong + questionsSkipped;

  /// The plain observed error rate, undecayed, for a report to show.
  ///
  /// Not what the ranking used, and named so that nobody mistakes it for
  /// that. `questionsSeen` is never zero on a row that exists — a topic with
  /// no questions has no evidence and is not listed — so this does not divide
  /// by zero.
  double get errorRate => questionsMissed / questionsSeen;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TopicWeakSpot &&
          other.topicId == topicId &&
          other.topicTitle == topicTitle &&
          other.subjectId == subjectId &&
          other.subjectName == subjectName &&
          other.questionsSeen == questionsSeen &&
          other.questionsWrong == questionsWrong &&
          other.questionsSkipped == questionsSkipped &&
          other.lastStruggledOn == lastStruggledOn &&
          other.lastPractisedOn == lastPractisedOn &&
          other.flaggedDifficult == flaggedDifficult &&
          other.weightedWrong == weightedWrong &&
          other.weightedSeen == weightedSeen &&
          other.score == score;

  @override
  int get hashCode => Object.hash(
    topicId,
    topicTitle,
    subjectId,
    subjectName,
    questionsSeen,
    questionsWrong,
    questionsSkipped,
    lastStruggledOn,
    lastPractisedOn,
    flaggedDifficult,
    weightedWrong,
    weightedSeen,
    score,
  );

  /// Names the topic and counts questions. Never what the child answered —
  /// see the library doc, and `QuestionOutcome.toString`.
  @override
  String toString() =>
      'TopicWeakSpot($topicId "$topicTitle", $subjectName, '
      '$questionsWrong wrong + $questionsSkipped skipped of $questionsSeen, '
      'last struggled $lastStruggledOn'
      '${flaggedDifficult ? ', flagged difficult' : ''}, '
      'score ${score.toStringAsFixed(4)})';
}

/// A topic StudyGo suggests and this app has never seen an attempt for.
///
/// Half of the user's "upcoming work and gaps": the work that is waiting.
/// "Never seen an attempt" is the honest phrasing — sync only fetches the
/// exercises a topic snapshot lists, so a topic practised in a way that never
/// reaches the exercise endpoints would appear here wrongly.
final class NotStartedTopic {
  final int topicId;
  final String title;
  final int subjectId;
  final String subjectName;

  /// StudyGo's estimate for the whole topic, in **minutes** — note the unit,
  /// which differs from `TopicSnapshot.timeEstimateSeconds`.
  final int? estimateMinutes;

  /// What is left of that estimate given progress already made.
  final int? remainingMinutes;

  /// StudyGo's own `difficult` flag from the newest snapshot of this topic,
  /// or false when no snapshot has been seen.
  ///
  /// The most actionable combination in the whole report is a topic that is
  /// both not started and already flagged hard, which is why the flag is
  /// carried here as well as on [TopicWeakSpot].
  final bool flaggedDifficult;

  /// When the suggestion carrying this was fetched.
  ///
  /// A `PracticeSuggestion` describes no moment of its own — it is a standing
  /// recommendation, true until acted on — so the only date it has is when we
  /// heard it, and a stale suggestion should be shown as one.
  final DateTime suggestedAt;

  const NotStartedTopic({
    required this.topicId,
    required this.title,
    required this.subjectId,
    required this.subjectName,
    required this.estimateMinutes,
    required this.remainingMinutes,
    required this.flaggedDifficult,
    required this.suggestedAt,
  });

  /// Started but not finished, according to StudyGo's own remaining estimate.
  ///
  /// A topic can be part-done without this app having seen an attempt: the
  /// child may have answered a few questions without completing an exercise,
  /// and only the shrinking remaining-minutes figure shows it. Worth
  /// distinguishing, because "half done" and "never opened" are different
  /// asks.
  bool get isPartlyDone {
    final estimate = estimateMinutes;
    final remaining = remainingMinutes;
    return estimate != null && remaining != null && remaining < estimate;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NotStartedTopic &&
          other.topicId == topicId &&
          other.title == title &&
          other.subjectId == subjectId &&
          other.subjectName == subjectName &&
          other.estimateMinutes == estimateMinutes &&
          other.remainingMinutes == remainingMinutes &&
          other.flaggedDifficult == flaggedDifficult &&
          other.suggestedAt == suggestedAt;

  @override
  int get hashCode => Object.hash(
    topicId,
    title,
    subjectId,
    subjectName,
    estimateMinutes,
    remainingMinutes,
    flaggedDifficult,
    suggestedAt,
  );

  @override
  String toString() =>
      'NotStartedTopic($topicId "$title", $subjectName, '
      '${remainingMinutes ?? '?'} of ${estimateMinutes ?? '?'} min left'
      '${flaggedDifficult ? ', flagged difficult' : ''})';
}

/// A chapter by name, without a claim about how far anybody is in it.
typedef KnownChapter = ({int id, String title, String subjectName});

/// A test at school that has not been yet, on the day a parent entered.
final class ChapterTestAhead {
  final int chapterId;
  final String title;
  final String subjectName;
  final CalendarDay on;

  /// Zero on the day itself.
  final int daysUntil;

  /// StudyGo's own counts, or null when it does not suggest the chapter now:
  /// the last count it gave would read as today's.
  final int? finishedTopics;
  final int? totalTopics;

  /// The last StudyGo test of this chapter on record, or null.
  final CalendarDay? testedOn;

  const ChapterTestAhead({
    required this.chapterId,
    required this.title,
    required this.subjectName,
    required this.on,
    required this.daysUntil,
    required this.finishedTopics,
    required this.totalTopics,
    required this.testedOn,
  });
}

/// A chapter StudyGo suggests, and how far it says the child is in it.
///
/// Unlike [NotStartedTopic] this is not filtered by what is on record: the
/// entry names no topics, so there is nothing to compare attempts with. The
/// counts are StudyGo's own.
final class SuggestedChapter {
  final int chapterId;
  final String title;
  final String subjectName;
  final int? finishedTopics;
  final int? totalTopics;

  const SuggestedChapter({
    required this.chapterId,
    required this.title,
    required this.subjectName,
    required this.finishedTopics,
    required this.totalTopics,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SuggestedChapter &&
          other.chapterId == chapterId &&
          other.title == title &&
          other.subjectName == subjectName &&
          other.finishedTopics == finishedTopics &&
          other.totalTopics == totalTopics;

  @override
  int get hashCode => Object.hash(
      chapterId, title, subjectName, finishedTopics, totalTopics);

  @override
  String toString() => 'SuggestedChapter($chapterId "$title", $subjectName, '
      '${finishedTopics ?? '?'} of ${totalTopics ?? '?'} topics)';
}

/// A tutoring lesson on offer that nobody in this household has acted on.
///
/// The third of three lists a parent reads, and the three are disjoint by
/// construction: [UpcomingLesson] holds the bookings and the recommendations
/// (told apart by `isPlanned`), and this holds what is left of the catalogue
/// once both have been subtracted. A lesson that appears twice under two
/// headings is a lesson a parent has to reconcile by hand.
///
/// Carries [durationMinutes], which no other lesson type can: `scheduled_lessons`
/// does not report it, so how long a lesson runs is knowable only through the
/// catalogue.
///
/// Like [UpcomingLesson], every instance has a [startsAt] — an offer with no
/// date cannot be sorted into a list ordered by date, so those are filtered
/// out on the way in rather than carried as a null nobody can place.
final class OfferedLesson {
  /// The lesson series id, shared with [UpcomingLesson.lessonId]. The join
  /// that makes "already booked" subtractable.
  final int lessonId;

  final String title;
  final int subjectId;
  final String subjectName;

  /// How long one session runs, from `duration_in_minutes`.
  final int durationMinutes;

  /// StudyGo's own word for the format, `"group"` in every observation.
  final String lessonType;

  final DateTime startsAt;
  final CalendarDay startsOn;

  /// The local wall-clock time it starts at, e.g. `(hour: 18, minute: 0)`.
  ///
  /// **Computed here rather than on the screen**, because converting an
  /// instant to a wall clock needs the timezone and the widgets do not have
  /// one — `copy.dart`'s `clockTime` takes two ints for exactly this reason,
  /// so that nobody can reach for `toLocal()` and silently render the host's
  /// zone instead of the child's.
  ///
  /// A record, not a `DateTime`, matching `TimeBuckets.clockAt`: a DateTime
  /// carrying local fields while tagged UTC is the footgun that API exists to
  /// avoid.
  final ({int hour, int minute}) startsAtClock;

  /// Whole local days from the reference day to [startsOn]. Zero means later
  /// today.
  final int daysUntil;

  /// How many occurrences StudyGo says are upcoming for this series. Above
  /// one means [startsAt] is the first of several and the rest are not in the
  /// payload — the same gap [UpcomingLesson.upcomingCount] names.
  final int upcomingCount;

  const OfferedLesson({
    required this.lessonId,
    required this.title,
    required this.subjectId,
    required this.subjectName,
    required this.durationMinutes,
    required this.lessonType,
    required this.startsAt,
    required this.startsOn,
    required this.startsAtClock,
    required this.daysUntil,
    required this.upcomingCount,
  });

  /// StudyGo says there are more occurrences than the one described here.
  bool get hasUnlistedOccurrences => upcomingCount > 1;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OfferedLesson &&
          other.lessonId == lessonId &&
          other.title == title &&
          other.subjectId == subjectId &&
          other.subjectName == subjectName &&
          other.durationMinutes == durationMinutes &&
          other.lessonType == lessonType &&
          other.startsAt == startsAt &&
          other.startsOn == startsOn &&
          other.startsAtClock == startsAtClock &&
          other.daysUntil == daysUntil &&
          other.upcomingCount == upcomingCount;

  @override
  int get hashCode => Object.hash(lessonId, title, subjectId, subjectName,
      durationMinutes, lessonType, startsAt, startsOn, startsAtClock,
      daysUntil, upcomingCount);

  @override
  String toString() => 'OfferedLesson($lessonId "$title", $subjectName, '
      '${durationMinutes}min, starts $startsAt (+$daysUntil days), '
      'upcoming: $upcomingCount)';
}

/// A lesson that has not happened yet, at the moment the report was asked for.
///
/// The other half of "upcoming work and gaps". [startsAt] is non-nullable
/// here where `PlannedLesson.startTime` is not, and that is the point of the
/// type: a list sorted by time cannot hold an entry with no time, so the
/// unscheduled ones are filtered out on the way in and the ones that survive
/// carry a promise.
final class UpcomingLesson {
  /// The lesson *series* id, shared by every occurrence.
  final int lessonId;

  /// The individual booking's id, or null for a recommendation with no
  /// booking behind it.
  final int? scheduledLessonId;

  final String title;
  final int subjectId;
  final String subjectName;

  /// When it starts.
  ///
  /// May be slightly in the past: a lesson already under way is kept for
  /// `MetricsEngine.inProgressGrace`, because "he is in a Biology lesson
  /// right now" is the most useful thing this list can say and dropping it
  /// the moment the clock passed the start time made it the one entry
  /// guaranteed to be missing.
  final DateTime startsAt;

  /// The local day it starts on.
  final CalendarDay startsOn;

  /// Minutes from the reference instant to [startsAt]. Negative once it has
  /// begun.
  ///
  /// Computed here rather than read from StudyGo's own `minutes_until_start`,
  /// which is relative to their clock at fetch time and is already stale by
  /// the time anything renders it. This one is relative to the instant the
  /// report was built.
  final int minutesUntilStart;

  /// Whether it has started and is probably still running.
  ///
  /// Lessons run 30–45 minutes, so a start time in the last
  /// `MetricsEngine.inProgressGrace` means "he is in it now" — the single
  /// most useful thing this list can say, and the one it used to drop.
  bool get isInProgress => minutesUntilStart <= 0;

  /// Whole local days from the reference day to [startsOn].
  ///
  /// Zero means later today, which is why the filter that builds these
  /// compares *instants* while everything else in this layer compares days:
  /// a lesson at four o'clock is upcoming at two and finished at six, and a
  /// day-granular comparison could not tell those apart.
  final int daysUntil;

  /// The local wall-clock time it starts at, e.g. `(hour: 18, minute: 0)`.
  ///
  /// **Computed here rather than on the screen**, because converting an
  /// instant to a wall clock needs the timezone and the widgets do not have
  /// one — `copy.dart`'s `clockTime` takes two ints for exactly this reason,
  /// so that nobody can reach for `toLocal()` and silently render the host's
  /// zone instead of the child's.
  ///
  /// A record, not a `DateTime`, matching `TimeBuckets.clockAt`: a DateTime
  /// carrying local fields while tagged UTC is the footgun that API exists to
  /// avoid.
  final ({int hour, int minute}) startsAtClock;

  /// True for an entry from `planned_lessons`, false for a recommendation.
  final bool isPlanned;

  /// How many occurrences StudyGo says are upcoming for this series.
  ///
  /// Greater than one means [startsAt] is the first of several and the rest
  /// are not in the payload at all. Carried so the gap is one the app knows
  /// about: a report that showed one lesson where StudyGo said two would be
  /// quietly wrong.
  final int upcomingCount;

  const UpcomingLesson({
    required this.lessonId,
    required this.scheduledLessonId,
    required this.title,
    required this.subjectId,
    required this.subjectName,
    required this.startsAt,
    required this.startsOn,
    required this.daysUntil,
    required this.minutesUntilStart,
    required this.startsAtClock,
    required this.isPlanned,
    required this.upcomingCount,
  });

  /// StudyGo says there are more occurrences than the one described here.
  bool get hasUnlistedOccurrences => upcomingCount > 1;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UpcomingLesson &&
          other.lessonId == lessonId &&
          other.scheduledLessonId == scheduledLessonId &&
          other.title == title &&
          other.subjectId == subjectId &&
          other.subjectName == subjectName &&
          other.startsAt == startsAt &&
          other.startsOn == startsOn &&
          other.daysUntil == daysUntil &&
          other.minutesUntilStart == minutesUntilStart &&
          other.isPlanned == isPlanned &&
          other.upcomingCount == upcomingCount;

  @override
  int get hashCode => Object.hash(
    lessonId,
    scheduledLessonId,
    title,
    subjectId,
    subjectName,
    startsAt,
    startsOn,
    daysUntil,
    minutesUntilStart,
    isPlanned,
    upcomingCount,
  );

  @override
  String toString() =>
      'UpcomingLesson(series $lessonId'
      '${scheduledLessonId == null ? '' : '/booking $scheduledLessonId'}, '
      '"$title", $subjectName, starts $startsAt '
      '($daysUntil days, $minutesUntilStart min), '
      'planned: $isPlanned, upcoming: $upcomingCount)';
}

/// A topic he had, and has not been back to since.
///
/// The gap [TopicWeakSpot] cannot cover, and it is a large one. That metric
/// ranks by *errors*, so a topic answered well and then left alone scores
/// nothing and never appears — the child is as likely to have lost it as any
/// other, and the whole report is silent about it. Weak spots answer "what
/// went wrong"; this answers "what has probably gone quiet", and the two
/// together are the difference between a record of the past and a suggestion
/// about this evening.
///
/// **What this is not.** It is not FSRS, and porting FSRS was considered and
/// rejected rather than skipped. That algorithm's forgetting curve is fitted
/// to hundreds of millions of reviews and is not in doubt; what it needs is a
/// per-item *grade* on every review — again / hard / good / easy — from which
/// it updates a stability. StudyGo reports an accuracy percentage on an
/// exercise, which is a different measurement, and converting one into the
/// other would be an invention sitting underneath a number that looked
/// authoritative because of where the shape came from. This project has spent
/// its life refusing that trade: `StreakStatus` has no `days` field for
/// exactly the same reason.
///
/// **So the model is small enough to argue with, and only orders the list.**
/// One session's knowledge is assumed to half-live over
/// [singleSessionHalfLifeDays]; each further session on a *separate day*
/// multiplies that half-life by [spacingGain]. That is the spacing effect and
/// nothing more. Two parameters, both named, both stated as judgements.
///
/// **Nothing derived from them reaches the screen.** [score] is the only
/// field that cannot be said out loud — the same rule [TopicWeakSpot.score]
/// follows — and it exists to induce the order. What a parent reads is
/// observation: *"Aanzichten — last practised 29 days ago, 9 of 10 right, one
/// session."* Every one of those is a fact, and a parent who disagrees with
/// the ordering can still act on the row.
final class FadingTopic {
  /// How long one session's worth of knowledge takes to half-fade, in days.
  ///
  /// Three weeks, from this child's own return interval: the captured history
  /// has bursts on 2 July, 6 July, 3 August, 23 August and 24 August, so the
  /// gaps between bursts are 28 and 20 days. A topic seen once and not seen
  /// again by the next burst has had about one half-life to fade in, which is
  /// the point at which it is worth naming.
  ///
  /// **The same number as [TopicWeakSpot.defaultHalfLifeDays] and not the
  /// same decision.** That one governs how fast *evidence of a struggle*
  /// loses weight in a ranking; this one is a claim about *memory*. They
  /// happen to be calibrated against the same practice cadence and would move
  /// independently — tightening one because the list felt stale must not
  /// silently retune the other, which is why this is a second constant rather
  /// than a reference to the first.
  static const double singleSessionHalfLifeDays = 21;

  /// What each additional practice day multiplies the half-life by.
  ///
  /// **The weakest number in this file, and worth saying so.** Doubling is
  /// the classic expanding-interval assumption — practise a thing twice, a
  /// week apart, and it lasts roughly twice as long — and it is the one
  /// parameter here with nothing in this child's own data to pin it to,
  /// because the captured history has almost no topic practised on three
  /// separate days. It is a defensible default rather than a measurement, and
  /// it is the first thing to revisit once a year of history exists.
  ///
  /// Counted in *days*, not attempts. Three exercises in one evening are one
  /// study session however StudyGo files them, and counting them as three
  /// would award durability to cramming — the precise thing the spacing
  /// effect says does not work.
  static const double spacingGain = 2;

  /// Questions a topic needs before it can be called faded.
  ///
  /// Three, the shortest exercise StudyGo actually serves in the captured
  /// data — the same floor and the same reasoning as
  /// [TopicWeakSpot.recoveryQuestions]. Below it, "he knew this" rests on one
  /// or two answers, and a list of things to revisit should not be built out
  /// of things he may never have known.
  static const int minimumQuestions = 3;

  /// How far retention must have fallen before a topic is worth naming.
  ///
  /// Three fifths. Above it there is nothing to do — a topic he saw last week
  /// does not need revisiting, and a panel that said so every day would be
  /// noise a reader learns to skip. Below it the row earns its place.
  ///
  /// A threshold rather than a top-N truncation, so the panel is empty when
  /// there is genuinely nothing to revisit. An empty panel that says why is
  /// an answer; five rows padded out to fill a box is not.
  static const double refresherBelow = 0.6;

  /// How long ago a topic may have been practised last and still be worth
  /// going back to, in days.
  ///
  /// About a term. The list is ranked oldest first and only its top is shown,
  /// so without an end to it last school year's topics took every row. It also
  /// ends the list for a topic practised on many days, which fades later than
  /// this: by then the class has moved on from it.
  static const int maximumAgeDays = 90;

  final int topicId;

  /// The title from the most recent attempt, per `TopicAccuracy.topicTitle`.
  final String topicTitle;

  final int subjectId;
  final String subjectName;

  /// The last local day an attempt on this topic finished.
  final CalendarDay lastPractisedOn;

  /// Whole calendar days from [lastPractisedOn] to the reference day.
  ///
  /// Calendar days rather than elapsed hours, for the reason
  /// `MetricsEngine.weakSpots` gives: the two days a year that are 23 and 25
  /// hours long must not shift a topic in the ranking.
  final int daysSince;

  /// Distinct local days this topic was practised on, ever.
  ///
  /// The spacing signal, and the input to [halfLifeDays].
  final int sessionDays;

  /// Lifetime questions on this topic, at or before the reference day.
  final int questionsAttempted;
  final int questionsCorrect;

  /// How faded, as `1 - retention`. Higher is more urgent.
  ///
  /// Oriented to match [TopicWeakSpot.score] so that "higher is more worth
  /// your evening" holds across both panels, and a reader of one does not
  /// have to remember that the other runs the other way.
  ///
  /// Not for display. See the class doc.
  final double score;

  const FadingTopic({
    required this.topicId,
    required this.topicTitle,
    required this.subjectId,
    required this.subjectName,
    required this.lastPractisedOn,
    required this.daysSince,
    required this.sessionDays,
    required this.questionsAttempted,
    required this.questionsCorrect,
    required this.score,
  });

  /// How well he had it, over every attempt on record.
  ///
  /// Lifetime rather than last-session, because one exercise is three
  /// questions and a single session's percentage is mostly luck. Never
  /// divides by zero: a topic with no questions cannot reach this list at all
  /// — see [minimumQuestions].
  double get accuracy => questionsCorrect / questionsAttempted;

  /// The whole model, in two functions, living here rather than in
  /// `MetricsEngine`.
  ///
  /// The engine used to compute the half-life itself to derive [score], while
  /// this class computed it again to expose it — one fact with two
  /// implementations and nothing that fails when they disagree, which is the
  /// defect this codebase keeps finding in itself. The constants are here, so
  /// the arithmetic over them is here too, and the engine asks.
  static double halfLifeFor(int sessionDays) =>
      singleSessionHalfLifeDays * math.pow(spacingGain, sessionDays - 1);

  /// `1 - retention`, from the two things retention depends on.
  ///
  /// `sessionDays` is at least 1 for any topic that reaches this list, so the
  /// exponent in [halfLifeFor] is never negative and the half-life is never
  /// shorter than the base.
  static double scoreFor({required int daysSince, required int sessionDays}) =>
      1 - math.pow(0.5, daysSince / halfLifeFor(sessionDays)).toDouble();

  /// This topic's half-life in days, given how many separate days it was
  /// practised on.
  double get halfLifeDays => halfLifeFor(sessionDays);

  /// The estimated share still held, between 0 and 1.
  ///
  /// The inverse of [score], exposed because a test asserting on the model
  /// should read the model's own units rather than one minus them. Still not
  /// for display.
  double get retention => 1 - score;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FadingTopic &&
          other.topicId == topicId &&
          other.topicTitle == topicTitle &&
          other.subjectId == subjectId &&
          other.subjectName == subjectName &&
          other.lastPractisedOn == lastPractisedOn &&
          other.daysSince == daysSince &&
          other.sessionDays == sessionDays &&
          other.questionsAttempted == questionsAttempted &&
          other.questionsCorrect == questionsCorrect &&
          other.score == score;

  @override
  int get hashCode => Object.hash(
    topicId,
    topicTitle,
    subjectId,
    subjectName,
    lastPractisedOn,
    daysSince,
    sessionDays,
    questionsAttempted,
    questionsCorrect,
    score,
  );

  @override
  String toString() =>
      'FadingTopic($topicId "$topicTitle", $subjectName, '
      'last $lastPractisedOn ($daysSince days, $sessionDays sessions), '
      '$questionsCorrect/$questionsAttempted, '
      'score ${score.toStringAsFixed(4)})';
}
