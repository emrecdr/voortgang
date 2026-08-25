/// Turning a stream of events into the numbers the user asked for.
///
/// > "Did he practise at all today, Scores and accuracy trends, Weak spots to
/// > act on, Upcoming work and gaps, also daily, weekly & monthly reports,
/// > how many minutes did he used or questions did he solved or chapters he
/// > finished etc..."
///
/// Everything in this file traces back to that sentence. Five decisions
/// shaped it, and each is easier to read once here than to rediscover at
/// every call site.
///
/// **Only a completed attempt is practice.** Six event types reach this
/// layer and exactly one of them — `ExerciseAttempt` — counts. A
/// `ProfileSnapshot` observed at 19:00 means the app was open, not that
/// anything was practised; a `PracticeSuggestion` is StudyGo proposing work,
/// not work done. Phase 3 drew the same line when it deliberately left
/// `recent_items.last_touched` unparsed after finding it measured interaction
/// rather than practice, and the strict reading is the one that survives a
/// parent asking "are you sure?".
///
/// **Nothing reads the clock, at any depth.** Every entry point that needs to
/// know what "today" means takes it as an argument. The alternative is a
/// function whose expected value changes at local midnight, which cannot be
/// pinned to a fixture and whose test suite quietly becomes a clock.
/// `test/metrics/time_buckets_test.dart` enforces this over the whole
/// directory by grepping the source, which is crude and is the only check
/// that catches a reintroduction rather than its first symptom.
///
/// **Nothing assumes the events are in order.** Sync fans out over several
/// endpoints and the store returns what it returns, so anything order
/// dependent here — the run of days in a streak, which name to use for a
/// renamed subject, the order of a report's rows — sorts explicitly first. A
/// metric that assumed an order would be wrong only sometimes, which is the
/// hardest way to be wrong.
///
/// **The zone is a constructor argument, as it is next door.** One engine per
/// report, so a single call site cannot bucket half a report in one zone and
/// half in another; the symptom of that mistake is a week total that does not
/// equal the sum of its days, discovered a month later.
///
/// **`QuestionOutcome` is never touched.** It carries `givenAnswer` and
/// `expectedAnswer` — a child's own words — and this layer is one step from a
/// chart and two from an export. Task 4's weak spots will need it and can
/// take the care then; Tasks 2 and 3 have no use for it, so the safest
/// version of that care is not importing it at all.
library;

import '../parser/events.dart';
import 'metric_types.dart';
import 'time_buckets.dart';

/// Every §6 metric, as pure functions over a stream of events.
///
/// Stateless apart from the injected [buckets], so an instance is free to
/// create and safe to share. Methods take the *whole* event stream rather
/// than pre-filtered attempts: the caller has a list out of the store and
/// should not have to know which of the six types matter to which metric.
///
/// Task 5 adds `report()` here, assembling the pieces below into a
/// `DailyReport`, `WeeklyReport` and `MonthlyReport` with period-on-period
/// comparisons. Task 4 adds trends and weak spots. Neither is here yet.
final class MetricsEngine {
  /// The day, week and month bucketing this engine reports in.
  ///
  /// Public because a caller assembling a report needs to turn its own
  /// reference instant into the bucket to ask about — `buckets.dayOf(now)` —
  /// and because handing out the same instance is what keeps one report in
  /// one zone.
  final TimeBuckets buckets;

  const MetricsEngine(this.buckets);

  /// What the app uses: the timezone the device is set to, per spec §6.
  const MetricsEngine.device() : buckets = const TimeBuckets.device();

  /// The completed attempts in [events], oldest first.
  ///
  /// The one place the "only an attempt is practice" rule is applied, so
  /// every metric below inherits it rather than restating it. Sorted here
  /// once because several callers below need chronological order and none of
  /// them can assume the store gave them any.
  ///
  /// Sorted by `finishedAt` — when the child finished — not by `observedAt`,
  /// which is when the app happened to hear about it. Those come apart
  /// constantly: an attempt from the 23rd first seen on the 25th belongs to
  /// the 23rd in every metric here.
  List<ExerciseAttempt> attemptsOf(Iterable<StudyGoEvent> events) {
    final attempts = events.whereType<ExerciseAttempt>().toList();
    attempts.sort((a, b) => a.finishedAt.compareTo(b.finishedAt));
    return attempts;
  }

  /// The attempts finished on [day], local time.
  List<ExerciseAttempt> attemptsOnDay(
    Iterable<StudyGoEvent> events,
    CalendarDay day,
  ) => attemptsOf(
    events,
  ).where((a) => buckets.dayOf(a.finishedAt) == day).toList();

  /// The attempts finished in [week], Monday through Sunday, local time.
  List<ExerciseAttempt> attemptsInWeek(
    Iterable<StudyGoEvent> events,
    IsoWeek week,
  ) => attemptsOf(
    events,
  ).where((a) => buckets.weekOf(a.finishedAt) == week).toList();

  /// The attempts finished in [month], local time.
  List<ExerciseAttempt> attemptsInMonth(
    Iterable<StudyGoEvent> events,
    CalendarMonth month,
  ) => attemptsOf(
    events,
  ).where((a) => buckets.monthOf(a.finishedAt) == month).toList();

  /// Did he practise on [day]?
  ///
  /// The user's first question, and the cheapest one. True when at least one
  /// attempt was *finished* on that local day — an exercise started at 23:50
  /// and finished at 00:10 counts for the day it was finished, which is the
  /// day the child would name.
  bool practisedOn(Iterable<StudyGoEvent> events, CalendarDay day) =>
      events.whereType<ExerciseAttempt>().any(
        (a) => buckets.dayOf(a.finishedAt) == day,
      );

  /// Everything that happened on one local day.
  ///
  /// Returns a zero-filled summary for a day with no practice rather than
  /// null, because "nothing on the 12th" is an answer and not an absence of
  /// one. See [PeriodSummary.empty].
  DailySummary summariseDay(Iterable<StudyGoEvent> events, CalendarDay day) =>
      _summarise(day, attemptsOnDay(events, day));

  /// Everything that happened in one ISO week.
  ///
  /// Not the sum of [summariseDay] over its seven days, and it matters for
  /// the distinct counts: a topic practised on Monday and again on Sunday is
  /// two topic-days but one topic that week.
  WeeklySummary summariseWeek(Iterable<StudyGoEvent> events, IsoWeek week) =>
      _summarise(week, attemptsInWeek(events, week));

  /// Everything that happened in one calendar month.
  MonthlySummary summariseMonth(
    Iterable<StudyGoEvent> events,
    CalendarMonth month,
  ) => _summarise(month, attemptsInMonth(events, month));

  /// One summary per day that has practice in it, keyed by day.
  ///
  /// Sparse on purpose: days with nothing in them are absent rather than
  /// zero-filled, because this layer does not know what range the caller
  /// means and inventing one would be the difference between "a quiet
  /// fortnight" and "no data yet". A caller that wants a dense series walks
  /// its own date range and asks [summariseDay] for each, which answers zero.
  Map<CalendarDay, DailySummary> dailySummaries(
    Iterable<StudyGoEvent> events,
  ) => _summariseAll(events, buckets.dayOf);

  /// One summary per ISO week that has practice in it.
  Map<IsoWeek, WeeklySummary> weeklySummaries(Iterable<StudyGoEvent> events) =>
      _summariseAll(events, buckets.weekOf);

  /// One summary per calendar month that has practice in it.
  Map<CalendarMonth, MonthlySummary> monthlySummaries(
    Iterable<StudyGoEvent> events,
  ) => _summariseAll(events, buckets.monthOf);

  /// Accuracy per subject over whatever attempts [events] contains.
  ///
  /// The caller decides the window by filtering first —
  /// `accuracyBySubject(attemptsOnDay(events, today))` — because the same
  /// computation answers "how is he doing at maths this week" and "how is he
  /// doing at maths at all", and building the window into the method would
  /// have meant three of them.
  ///
  /// Ordered by questions attempted, descending, then by subject id
  /// ascending. Busiest first is how a report reads; the id tiebreak is what
  /// makes it a *total* order, so the list is the same on every run and a
  /// test can name the whole thing rather than sorting it again first.
  List<SubjectAccuracy> accuracyBySubject(Iterable<StudyGoEvent> events) {
    final byId = <int, _Tally>{};
    for (final attempt in attemptsOf(events)) {
      (byId[attempt.subjectId] ??= _Tally()).add(attempt, attempt.subjectName);
    }
    final rows = [
      for (final entry in byId.entries)
        SubjectAccuracy(
          subjectId: entry.key,
          subjectName: entry.value.label,
          attemptCount: entry.value.attempts,
          questionsAttempted: entry.value.questions,
          questionsCorrect: entry.value.correct,
        ),
    ];
    rows.sort(
      (a, b) => a.questionsAttempted != b.questionsAttempted
          ? b.questionsAttempted.compareTo(a.questionsAttempted)
          : a.subjectId.compareTo(b.subjectId),
    );
    return rows;
  }

  /// Accuracy per topic over whatever attempts [events] contains.
  ///
  /// Same windowing and ordering rules as [accuracyBySubject]. Each row
  /// carries its subject too, because a topic title on its own is not
  /// something a parent can place.
  List<TopicAccuracy> accuracyByTopic(Iterable<StudyGoEvent> events) {
    final byId = <int, _Tally>{};
    final subjects = <int, ExerciseAttempt>{};
    for (final attempt in attemptsOf(events)) {
      (byId[attempt.topicId] ??= _Tally()).add(attempt, attempt.topicTitle);
      // Chronological order, so the last write is the newest attempt — the
      // same newest-wins rule the titles use, applied to the subject a topic
      // is filed under, which StudyGo can also change.
      subjects[attempt.topicId] = attempt;
    }
    final rows = [
      for (final entry in byId.entries)
        TopicAccuracy(
          topicId: entry.key,
          topicTitle: entry.value.label,
          subjectId: subjects[entry.key]!.subjectId,
          subjectName: subjects[entry.key]!.subjectName,
          attemptCount: entry.value.attempts,
          questionsAttempted: entry.value.questions,
          questionsCorrect: entry.value.correct,
        ),
    ];
    rows.sort(
      (a, b) => a.questionsAttempted != b.questionsAttempted
          ? b.questionsAttempted.compareTo(a.questionsAttempted)
          : a.topicId.compareTo(b.topicId),
    );
    return rows;
  }

  /// The streak, ours and StudyGo's, counted back from [reference].
  ///
  /// [reference] is an instant — "now", or any moment a report is about — and
  /// the local day it falls in is the day the count starts from. Attempts
  /// after it are ignored, so a report about last Tuesday reads the same
  /// today as it will next year.
  ///
  /// The two numbers come back side by side and are never merged; see
  /// [StreakStatus] for why that is structural rather than a convention, and
  /// [StreakDivergence] for why the disagreement has a direction.
  StreakStatus streakAt(Iterable<StudyGoEvent> events, DateTime reference) {
    final referenceDay = buckets.dayOf(reference);
    final practised = <CalendarDay>{
      for (final attempt in events.whereType<ExerciseAttempt>())
        buckets.dayOf(attempt.finishedAt),
    }..removeWhere((day) => day.compareTo(referenceDay) > 0);

    CalendarDay? lastPractisedDay;
    for (final day in practised) {
      if (lastPractisedDay == null || day.compareTo(lastPractisedDay) > 0) {
        lastPractisedDay = day;
      }
    }

    var days = 0;
    // A streak survives today not having happened yet — at 08:00 nobody has
    // practised and the run from yesterday is still standing. It does not
    // survive a whole day being missed, so the count starts at the last
    // practised day only when that is today or yesterday. Counting in
    // calendar days rather than elapsed hours is what makes this hold on the
    // 23- and 25-hour days; see CalendarDay.daysUntil.
    if (lastPractisedDay != null &&
        lastPractisedDay.daysUntil(referenceDay) <= 1) {
      var day = lastPractisedDay;
      while (practised.contains(day)) {
        days++;
        day = day.addDays(-1);
      }
    }

    return StreakStatus(
      computed: ComputedStreak(
        days: days,
        referenceDay: referenceDay,
        lastPractisedDay: lastPractisedDay,
      ),
      reported: _reportedStreak(events),
    );
  }

  /// StudyGo's streak from the most recently observed profile snapshot.
  ///
  /// Newest wins, compared with [DateTime.isAfter] rather than `==` or the
  /// order of the list: `observedAt` may arrive UTC from the parser or local
  /// from drift, `DateTime.==` compares the timezone flag as well as the
  /// moment, and a rule built on either would pick the wrong snapshot the
  /// first time the two kinds were mixed. Snapshots are *not* filtered
  /// against the reference instant the way attempts are — a stale profile is
  /// still the only thing StudyGo has told us, and [ReportedStreak.observedAt]
  /// is carried so the caller can say how old it is.
  ReportedStreak? _reportedStreak(Iterable<StudyGoEvent> events) {
    ProfileSnapshot? newest;
    for (final profile in events.whereType<ProfileSnapshot>()) {
      if (newest == null || profile.observedAt.isAfter(newest.observedAt)) {
        newest = profile;
      }
    }
    if (newest == null) return null;
    return ReportedStreak(
      days: newest.streakCount,
      isActive: newest.streakActive,
      observedAt: newest.observedAt,
    );
  }

  /// One bucket's worth of attempts, added up.
  ///
  /// Generic over the bucket because day, week and month differ only in their
  /// label — see the note on [PeriodSummary]. [attempts] must already be
  /// filtered to the bucket; nothing here re-checks, because the callers
  /// above are the only ones and each of them filtered with the same
  /// [buckets] instance.
  PeriodSummary<B> _summarise<B>(B bucket, List<ExerciseAttempt> attempts) {
    if (attempts.isEmpty) return PeriodSummary<B>.empty(bucket);

    var seconds = 0;
    var questions = 0;
    var correct = 0;
    var incorrect = 0;
    final topics = <int>{};
    final chapters = <int>{};
    for (final attempt in attempts) {
      seconds += attempt.elapsedSeconds;
      questions += attempt.questionsTotal;
      correct += attempt.correctCount;
      incorrect += attempt.incorrectCount;
      topics.add(attempt.topicId);
      // Null is skipped rather than counted: an attempt StudyGo filed under
      // no chapter is not a chapter of its own. See PeriodSummary.chaptersTouched
      // for why the ids that are present still over-count across book editions.
      final chapter = attempt.chapterId;
      if (chapter != null) chapters.add(chapter);
    }

    return PeriodSummary<B>(
      bucket: bucket,
      attemptCount: attempts.length,
      timeSpent: Duration(seconds: seconds),
      questionsAttempted: questions,
      questionsCorrect: correct,
      questionsIncorrect: incorrect,
      topicsPractised: topics.length,
      chaptersTouched: chapters.length,
    );
  }

  /// Group every attempt by [bucketOf] and summarise each group.
  Map<B, PeriodSummary<B>> _summariseAll<B>(
    Iterable<StudyGoEvent> events,
    B Function(DateTime) bucketOf,
  ) {
    final grouped = <B, List<ExerciseAttempt>>{};
    for (final attempt in attemptsOf(events)) {
      (grouped[bucketOf(attempt.finishedAt)] ??= []).add(attempt);
    }
    return {
      for (final entry in grouped.entries)
        entry.key: _summarise(entry.key, entry.value),
    };
  }
}

/// A running total for one subject or one topic while grouping.
///
/// Mutable and private, which is the deal this file makes with itself: the
/// types that leave [MetricsEngine] are immutable values, and the
/// accumulation that builds them stays inside. [label] holds the name from
/// the newest attempt seen, which works because the callers feed attempts in
/// chronological order and the last write therefore wins.
final class _Tally {
  int attempts = 0;
  int questions = 0;
  int correct = 0;
  String label = '';

  void add(ExerciseAttempt attempt, String name) {
    attempts++;
    questions += attempt.questionsTotal;
    correct += attempt.correctCount;
    label = name;
  }
}
