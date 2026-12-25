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
/// **`QuestionOutcome` is read for one bit and never carried.** It holds
/// `givenAnswer` and `expectedAnswer` — a child's own words — and this layer
/// is one step from a chart and two from an export. Only
/// [MetricsEngine.weakSpots] touches
/// it, only to ask `wasCorrect` and `wasSkipped`, and nothing it produces has
/// a field those strings could travel in: a weak spot names a topic and
/// counts questions. The rule the earlier tasks kept by not importing the
/// type at all, this one keeps by never widening the two booleans it reads.
library;

import 'dart:math' as math;

import '../parser/events.dart';
import 'goal.dart';
import 'practice_detail.dart';
import 'metric_types.dart';
import 'reports.dart';
import 'time_buckets.dart';
import 'trend_types.dart';

/// Every §6 metric, as pure functions over a stream of events.
///
/// Stateless apart from the injected [buckets], so an instance is free to
/// create and safe to share. Methods take the *whole* event stream rather
/// than pre-filtered attempts: the caller has a list out of the store and
/// should not have to know which of the six types matter to which metric.
///
/// [dailyReport], [weeklyReport] and [monthlyReport] assemble everything
/// below into a `DailyReport`, `WeeklyReport` or `MonthlyReport` — one call
/// per period, so the dashboard never has to know which metric answers which
/// part of the question.
///
/// The Task 4 metrics — [accuracyTrendBySubject], [weakSpots],
/// [notStartedTopics] and [upcomingLessons] — all take the reference instant
/// as an argument where the Task 2 metrics took a bucket, because each of
/// them measures a distance *from* something rather than the contents of a
/// named period. They also share a rule the earlier ones did not need: an
/// attempt finished after the reference day is ignored entirely, exactly as
/// [streakAt] ignores it, so a report about last Tuesday reads the same today
/// as it will next year. The one deliberate exception is [upcomingLessons],
/// which compares instants rather than days — see there for why.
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

  /// What was practised between [from] and [to], grouped by topic.
  ///
  /// The drill-down behind every total on the dashboard. `PeriodSummary` says
  /// how many questions were right and `TopicAccuracy` says which topics they
  /// were spread over; neither can say what was actually sat down and done,
  /// which is the next question once a number looks wrong.
  ///
  /// Inclusive at both ends, like every day pair in `reports.dart`, and taking
  /// a range rather than a bucket so that one call serves a day, a week and a
  /// month — `PeriodReport` already carries `firstDay` and `lastDay`, and a
  /// period that has not finished simply has no attempts in its remaining
  /// days.
  ///
  /// Topics come back most recently practised first, because the question is
  /// almost always about the latest sitting. The exercises *inside* a topic go
  /// the other way, oldest first: there the order is the progression through
  /// the sitting, and whether the second attempt beat the first is the thing
  /// worth seeing.
  ///
  /// Titles are taken from the most recent attempt on the topic, for the
  /// reason `TopicAccuracy.subjectName` gives: StudyGo renames things, and the
  /// current name is the one a parent would recognise.
  ///
  /// Per-question outcomes are attached where they were fetched, so a row can
  /// name which questions were missed. Nothing the child typed travels with
  /// them — see [QuestionResult], which exists to make that structural.
  List<TopicSession> practiceBreakdown(
    Iterable<StudyGoEvent> events, {
    required CalendarDay from,
    required CalendarDay to,
  }) {
    // `attemptsOf` sorts by finishedAt, so each group comes out chronological
    // without sorting again. A chapter test has no topic to join, and stands
    // alone under its own exercise id — see [TopicSession].
    final bySession = <({int? topic, int? test}), List<ExerciseAttempt>>{};
    for (final attempt in attemptsOf(events)) {
      final day = buckets.dayOf(attempt.finishedAt);
      if (day.compareTo(from) < 0 || day.compareTo(to) > 0) continue;
      final session = attempt.isChapterTest
          ? (topic: null, test: attempt.exerciseId)
          : (topic: attempt.topicId, test: null);
      (bySession[session] ??= <ExerciseAttempt>[]).add(attempt);
    }

    final answers =
        _answersTo(events, bySession.values.expand((group) => group));
    final sessions = <TopicSession>[];
    for (final group in bySession.values) {
      final newest = group.last;
      sessions.add(TopicSession(
        topicId: newest.topicId,
        topicTitle: newest.topicTitle,
        chapterId: newest.chapterId,
        chapterTitle: newest.chapterTitle,
        subjectId: newest.subjectId,
        subjectName: newest.subjectName,
        runs: [for (final attempt in group) _runOf(attempt, answers)],
      ));
    }
    sessions.sort((a, b) => b.lastFinishedAt.compareTo(a.lastFinishedAt));
    return sessions;
  }

  /// Every exercise on one topic, the latest first, with its questions.
  ///
  /// What stands behind a weak spot, which counts a topic's whole history and
  /// not a period of it. [through] is the day that ranking was taken on, for
  /// the same reason [weakSpots] stops there.
  List<ExerciseRun> runsOnTopic(
    Iterable<StudyGoEvent> events,
    int topicId, {
    required CalendarDay through,
  }) {
    final attempts = [
      for (final attempt in attemptsOf(events).reversed)
        if (attempt.topicId == topicId &&
            buckets.dayOf(attempt.finishedAt).compareTo(through) <= 0)
          attempt,
    ];
    final answers = _answersTo(events, attempts);
    return [for (final attempt in attempts) _runOf(attempt, answers)];
  }

  /// The questions put in [attempts], by exercise.
  ///
  /// Keyed by exercise, the same join `weakSpots` makes — but only for the
  /// exercises asked about. Bucketing every outcome the store has ever seen,
  /// to reach the thirty a Tuesday needs, is work done in the tap handler
  /// that opens the screen: it lands in the frame that starts the page
  /// transition, and it grows with the whole history rather than with the
  /// part being looked at.
  ///
  /// An exercise whose `/questions` response was never fetched simply has no
  /// entry, and `ExerciseRun` renders that as "not known" rather than as
  /// "nothing missed".
  Map<int, List<QuestionOutcome>> _answersTo(
    Iterable<StudyGoEvent> events,
    Iterable<ExerciseAttempt> attempts,
  ) {
    final wanted = {for (final attempt in attempts) attempt.exerciseId};
    final answers = <int, List<QuestionOutcome>>{};
    for (final outcome in events.whereType<QuestionOutcome>()) {
      if (!wanted.contains(outcome.exerciseId)) continue;
      (answers[outcome.exerciseId] ??= <QuestionOutcome>[]).add(outcome);
    }
    return answers;
  }

  ExerciseRun _runOf(
    ExerciseAttempt attempt,
    Map<int, List<QuestionOutcome>> answers,
  ) =>
      ExerciseRun.of(
        attempt,
        plausibleSeconds: plausibleSecondsFor(attempt.questionsTotal),
        outcomes: answers[attempt.exerciseId] ?? const [],
      );

  /// Did he practise on [day]?
  ///
  /// The user's first question, and the cheapest one. True when at least one
  /// attempt was *finished* on that local day — an exercise started at 23:50
  /// and finished at 00:10 counts for the day it was finished, which is the
  /// day the child would name.
  bool practisedOn(Iterable<StudyGoEvent> events, CalendarDay day) => events
      .whereType<ExerciseAttempt>()
      .any((a) => buckets.dayOf(a.finishedAt) == day);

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

  /// The attempts that practised one topic, oldest first, each with the topic
  /// it names.
  ///
  /// A chapter test is left out, and this is the one place that says so for
  /// every ranking of topics. Its questions come from several topics and
  /// StudyGo does not say which by id, so its result describes the subject and
  /// the day and no single topic.
  Iterable<({ExerciseAttempt attempt, int topicId, String title})>
      _topicAttemptsOf(Iterable<StudyGoEvent> events) sync* {
    for (final attempt in attemptsOf(events)) {
      if (attempt
          case ExerciseAttempt(:final topicId?, topicTitle: final title?)) {
        yield (attempt: attempt, topicId: topicId, title: title);
      }
    }
  }

  /// Accuracy per topic over whatever attempts [events] contains.
  ///
  /// Same windowing and ordering rules as [accuracyBySubject]. Each row
  /// carries its subject too, because a topic title on its own is not
  /// something a parent can place.
  List<TopicAccuracy> accuracyByTopic(Iterable<StudyGoEvent> events) {
    final byId = <int, _Tally>{};
    final subjects = <int, ExerciseAttempt>{};
    for (final (:attempt, :topicId, :title) in _topicAttemptsOf(events)) {
      (byId[topicId] ??= _Tally()).add(attempt, title);
      // Chronological order, so the last write is the newest attempt — the
      // same newest-wins rule the titles use, applied to the subject a topic
      // is filed under, which StudyGo can also change.
      subjects[topicId] = attempt;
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
  /// [StreakStatus] for why that is structural rather than a convention.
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
      weeks: newest.streakCount,
      isActive: newest.streakActive,
      observedAt: newest.observedAt,
    );
  }

  /// Whether StudyGo has counted practice in the week of [reference] that no
  /// attempt on record accounts for.
  ///
  /// The one thing this app can say about work it cannot read. StudyGo's
  /// streak turns active with the week's first practice of any kind, so an
  /// active answer with no exercise finished before it is practice that never
  /// reached the exercise endpoints. On 2026-11-30 it was a chapter test,
  /// before sync could reach those, and the headline said only that no
  /// exercise was finished.
  ///
  /// The earliest active answer decides, so this needs every profile and not
  /// just the one that stands now: an exercise on Thursday does not explain
  /// what StudyGo had counted by Monday.
  ///
  /// It sees the first practice of a week and nothing after it. False is
  /// therefore "nothing to say", never "nothing was missed". Nor does it say
  /// anything in the hours when StudyGo's week and the household's are not the
  /// same one: "this week" on the screen is the household's.
  bool practiceUnseenThisWeek(
    Iterable<StudyGoEvent> events,
    DateTime reference,
  ) {
    final weekStart = _studyGoWeekStart(reference);
    final studyGoWeek = IsoWeek.containing(
        CalendarDay(weekStart.year, weekStart.month, weekStart.day));
    if (buckets.weekOf(reference) != studyGoWeek) return false;

    bool inWeekBy(DateTime moment, DateTime until) =>
        !moment.isBefore(weekStart) && !moment.isAfter(until);

    DateTime? counted;
    for (final profile in events.whereType<ProfileSnapshot>()) {
      if (!profile.streakActive) continue;
      if (!inWeekBy(profile.observedAt, reference)) continue;
      if (counted == null || profile.observedAt.isBefore(counted)) {
        counted = profile.observedAt;
      }
    }
    if (counted == null) return false;

    final by = counted.add(_deviceClockMargin);
    return !events
        .whereType<ExerciseAttempt>()
        .any((attempt) => inWeekBy(attempt.finishedAt, by));
  }

  /// How far this device's clock may run behind StudyGo's before an exercise
  /// seems to have been finished after the answer that counted it.
  ///
  /// Too wide costs a sentence that could have been said; too narrow says a
  /// false one.
  static const _deviceClockMargin = Duration(minutes: 10);

  /// Monday 00:00 UTC of the week [instant] is in, which is when StudyGo's
  /// week turns.
  ///
  /// Not [buckets], whose zone is the household's: an answer stored at 01:51
  /// on a Monday in Amsterdam still carried the ending week's active streak.
  static DateTime _studyGoWeekStart(DateTime instant) {
    final utc = instant.toUtc();
    return DateTime.utc(utc.year, utc.month, utc.day - (utc.weekday - 1));
  }

  /// Accuracy per subject over a rolling window, against the window before it.
  ///
  /// The user asked for "scores and accuracy trends", and a trend is a
  /// comparison: this returns two equal, back-to-back stretches of calendar
  /// ending on the local day [reference] falls in, and one row per subject
  /// that appears in either. See [SubjectTrend.defaultWindowDays] for why the
  /// stretch is four weeks and [SubjectTrend.defaultMinimumQuestions] for why
  /// the bar for having an answer at all is as low as it is.
  ///
  /// Three outcomes, and the type says which: [TrendComparison] when both
  /// stretches hold enough practice, [TrendBaseline] when only the recent one
  /// does, and [TrendNotEnoughData] when the recent one does not. A caller
  /// cannot read an accuracy off the third or a direction off the second,
  /// which is the point — a single one-question attempt scored 0% is
  /// arithmetically a hundred-point slide, and there is no field here that
  /// would let anyone print it as one.
  ///
  /// A subject that was practised last month and not this one comes back as
  /// [TrendNotEnoughData] rather than being dropped. Silence about a subject
  /// he has stopped doing is the wrong answer to "upcoming work and gaps".
  ///
  /// Ordered by questions in the recent stretch, descending, then by subject
  /// id — the same rule as [accuracyBySubject], so a report can put the two
  /// lists side by side and have the rows line up.
  List<SubjectTrend> accuracyTrendBySubject(
    Iterable<StudyGoEvent> events,
    DateTime reference, {
    int windowDays = SubjectTrend.defaultWindowDays,
    int minimumAttempts = SubjectTrend.defaultMinimumAttempts,
    int minimumQuestions = SubjectTrend.defaultMinimumQuestions,
  }) {
    final window = TrendWindow.endingOn(buckets.dayOf(reference), windowDays);
    final recent = <int, _Tally>{};
    final previous = <int, _Tally>{};
    final names = <int, String>{};

    // Chronological, so the last name written for a subject is the newest
    // one — the same newest-wins rule accuracyBySubject uses, and the reason
    // attempts outside both stretches are skipped before the name is
    // recorded: an attempt from after the reference day must not get a vote
    // on what the subject is called in a report about the past.
    for (final attempt in attemptsOf(events)) {
      final day = buckets.dayOf(attempt.finishedAt);
      if (window.containsRecent(day)) {
        (recent[attempt.subjectId] ??= _Tally()).add(
          attempt,
          attempt.subjectName,
        );
      } else if (window.containsPrevious(day)) {
        (previous[attempt.subjectId] ??= _Tally()).add(
          attempt,
          attempt.subjectName,
        );
      } else {
        continue;
      }
      names[attempt.subjectId] = attempt.subjectName;
    }

    final rows = <SubjectTrend>[];
    for (final subjectId in {...recent.keys, ...previous.keys}) {
      final recentSample = _sampleOf(recent[subjectId]);
      final previousSample = _sampleOf(previous[subjectId]);
      final name = names[subjectId]!;
      bool enough(TrendSample sample) => sample.meets(
        minimumAttempts: minimumAttempts,
        minimumQuestions: minimumQuestions,
      );

      if (!enough(recentSample)) {
        rows.add(
          TrendNotEnoughData(
            subjectId: subjectId,
            subjectName: name,
            window: window,
            recent: recentSample,
            previous: previousSample,
          ),
        );
      } else if (!enough(previousSample)) {
        rows.add(
          TrendBaseline(
            subjectId: subjectId,
            subjectName: name,
            window: window,
            recent: recentSample,
            previous: previousSample,
          ),
        );
      } else {
        rows.add(
          TrendComparison(
            subjectId: subjectId,
            subjectName: name,
            window: window,
            recent: recentSample,
            previous: previousSample,
          ),
        );
      }
    }

    rows.sort(
      (a, b) => a.recent.questionsAttempted != b.recent.questionsAttempted
          ? b.recent.questionsAttempted.compareTo(a.recent.questionsAttempted)
          : a.subjectId.compareTo(b.subjectId),
    );
    return rows;
  }

  /// Topics the child is getting wrong, worst first, weighted toward recent
  /// struggles.
  ///
  /// "Weak spots to act on", and the two words doing the work are *weak* and
  /// *act*. [TopicWeakSpot.score] carries the full argument for why the
  /// ranking is a damped error rate rather than a count of wrong answers or a
  /// raw rate; [TopicWeakSpot.defaultHalfLifeDays] carries the argument for
  /// three weeks. What is decided here rather than there is what counts as
  /// evidence in the first place, and there are four rules.
  ///
  /// **Per-question outcomes win; the attempt's own counters are the
  /// fallback.** A [QuestionOutcome] separates a wrong answer from a skipped
  /// one and an [ExerciseAttempt] does not, so where the questions were
  /// synced they are used and where they were not the attempt's
  /// `correctCount`/`incorrectCount` stand in, with the gap between them and
  /// `questionsTotal` treated as skips. Using both would double-count every
  /// question StudyGo served. The cost is that an exercise whose questions
  /// were only *partly* synced is counted at its partial length, which
  /// understates it slightly; the alternative — trusting the larger of the
  /// two — would overstate every fully synced exercise instead, and
  /// understating a weak spot is the safer direction to be wrong in.
  ///
  /// **A topic with no wrong or skipped answers is not listed.** Not at score
  /// zero, not at the bottom: absent. The list is read as "things to do
  /// something about" and a row on it is a claim.
  ///
  /// **A topic re-tested clean drops off.** If the most recent attempt on a
  /// topic was error-free over at least [TopicWeakSpot.recoveryQuestions]
  /// questions, the topic is gone from the list however badly it went in
  /// July. He was asked again and got it right, which is stronger and more
  /// specific evidence than any decay curve — the curve only knows that time
  /// has passed, and this knows what happened in it. The length floor is what
  /// stops one lucky answer from clearing a topic.
  ///
  /// **StudyGo's `difficult` flag adjusts, never nominates.** See
  /// [TopicWeakSpot.difficultBoost]. A flagged topic with no observed errors
  /// stays off the list, because a topic nobody has got wrong is a
  /// suggestion, not a weak spot, and [notStartedTopics] is where suggestions
  /// go.
  ///
  /// Attempts finished after the reference day are ignored, as in [streakAt].
  /// Question outcomes whose exercise has no attempt in [events] are ignored
  /// too, silently: without the attempt there is no topic to file them under
  /// and no date to age them by, so there is nothing to be done with them
  /// here beyond noticing, and Phase 3's sync report is where an incomplete
  /// fetch is already visible.
  ///
  /// The list is not truncated. A caller wanting the top three takes three.
  List<TopicWeakSpot> weakSpots(
    Iterable<StudyGoEvent> events,
    DateTime reference, {
    double halfLifeDays = TopicWeakSpot.defaultHalfLifeDays,
    double priorQuestions = TopicWeakSpot.defaultPriorQuestions,
  }) {
    final referenceDay = buckets.dayOf(reference);
    final answers = <int, List<QuestionOutcome>>{};
    for (final outcome in events.whereType<QuestionOutcome>()) {
      (answers[outcome.exerciseId] ??= []).add(outcome);
    }
    final snapshots = _newestTopicSnapshots(events);

    final byTopic = <int, _WeakSpotTally>{};
    for (final (:attempt, :topicId, :title) in _topicAttemptsOf(events)) {
      final day = buckets.dayOf(attempt.finishedAt);
      if (day.compareTo(referenceDay) > 0) continue;
      // Age in whole *calendar* days, not elapsed hours, so the two days a
      // year that are 23 and 25 hours long do not shift a topic's weight.
      final decay = math.pow(0.5, day.daysUntil(referenceDay) / halfLifeDays);
      (byTopic[topicId] ??= _WeakSpotTally()).add(
        attempt,
        title,
        answers[attempt.exerciseId],
        day,
        decay.toDouble(),
      );
    }

    final rows = <TopicWeakSpot>[];
    for (final entry in byTopic.entries) {
      final tally = entry.value;
      final struggledOn = tally.lastStruggledOn;
      // Nothing wrong ever, cleared since, or evidence so old the decay has
      // underflowed to nothing. None of the three is a thing to act on.
      if (struggledOn == null || tally.recovered || tally.weightedWrong <= 0) {
        continue;
      }
      final flagged = snapshots[entry.key]?.isDifficult ?? false;
      final rate = tally.weightedWrong / (tally.weightedSeen + priorQuestions);
      rows.add(
        TopicWeakSpot(
          topicId: entry.key,
          topicTitle: tally.title,
          subjectId: tally.subjectId,
          subjectName: tally.subjectName,
          questionsSeen: tally.seen,
          questionsWrong: tally.wrong,
          questionsSkipped: tally.skipped,
          lastStruggledOn: struggledOn,
          lastPractisedOn: tally.lastPractisedOn!,
          flaggedDifficult: flagged,
          weightedWrong: tally.weightedWrong,
          weightedSeen: tally.weightedSeen,
          score: flagged ? rate * TopicWeakSpot.difficultBoost : rate,
        ),
      );
    }

    // Score first. The tiebreak is the weight of evidence, so that when a
    // one-question miss and a thirteen-question topic land on the same
    // damped rate — which the arithmetic makes them do exactly — the one
    // with three wrong answers behind it comes first. Topic id last, so the
    // order is total and a test can name the whole list.
    rows.sort((a, b) {
      if (a.score != b.score) return b.score.compareTo(a.score);
      if (a.weightedWrong != b.weightedWrong) {
        return b.weightedWrong.compareTo(a.weightedWrong);
      }
      return a.topicId.compareTo(b.topicId);
    });
    return rows;
  }


  /// Which days of a week had a finished exercise, as of [reference].
  ///
  /// The observation [goalProgress] is a verdict on, and separated from it so
  /// that it can be shown without one. See [PracticeWeek].
  ///
  /// [week] is the week containing [reference] unless one is given. The
  /// dashboard gives one when the parent has stepped back to an earlier week,
  /// and passes now as [reference]: that is what lets the week say it is
  /// over, which a reference inside it — its own Sunday — cannot.
  ///
  /// Pure, like everything in this file: [reference] is supplied and no clock
  /// is read.
  PracticeWeek practiceWeek(
    Iterable<StudyGoEvent> events,
    DateTime reference, {
    IsoWeek? week,
  }) {
    final referenceDay = buckets.dayOf(reference);
    final measured = week ?? IsoWeek.containing(referenceDay);
    final over = referenceDay.compareTo(measured.end) > 0;
    // Clamped to the week, so a week that is over counts all seven days and
    // one in progress counts only what has happened.
    final through = over ? measured.end : referenceDay;

    final days = <CalendarDay>{};
    for (final attempt in attemptsOf(events)) {
      final day = buckets.dayOf(attempt.finishedAt);
      if (day.compareTo(measured.start) < 0 || day.compareTo(through) > 0) {
        continue;
      }
      days.add(day);
    }

    return PracticeWeek(
        week: measured, through: through, practised: days, over: over);
  }

  /// The week containing [reference], measured against [goal].
  ///
  /// Counts *days with a finished exercise*, not attempts: four exercises on
  /// one evening are one day, which is the entire point of a target expressed
  /// in days. See [PracticeGoal] for why that is the unit.
  ///
  /// Days after the reference day are excluded, so a week in progress reports
  /// what has happened rather than what the whole week will hold — and a
  /// report about a past week counts all seven.
  GoalProgress goalProgress(
    Iterable<StudyGoEvent> events,
    DateTime reference, {
    required PracticeGoal goal,

    /// Supplied when a caller already has the week, which the dashboard does:
    /// it renders the strip and the aim from one derivation rather than
    /// walking the event stream twice for the same set of days.
    ///
    /// The same trade `_assemble` makes with `standing`, and it buys the same
    /// correctness property — the number under the strip cannot disagree with
    /// the marks above it, because it is counted from them.
    PracticeWeek? week,
  }) {
    final observed = week ?? practiceWeek(events, reference);
    return GoalProgress(
      goal: goal,
      week: observed.week,
      daysPractised: observed.daysPractised,
      // Inclusive of the reference day itself: on Monday one day has
      // happened, not none.
      daysElapsed: observed.daysElapsed,
      todayOpen: !observed.over && !observed.practisedOn(observed.through),
      weekOver: observed.over,
    );
  }

  /// Topics he had, and has not been back to.
  ///
  /// The other half of "what is worth an evening". [weakSpots] can only rank
  /// topics with errors on them, so a topic answered well in July and never
  /// opened since scores nothing there and is invisible in every panel on the
  /// dashboard. This finds those.
  ///
  /// **[excluding] is required, and is what makes the two lists a partition.**
  /// A topic cannot be both a weak spot and a fading one: if there are
  /// un-recovered errors on it, "he is getting this wrong" is the more urgent
  /// and more actionable framing, and showing one topic in two panels under
  /// two different reasons would make a parent do the work of reconciling
  /// them. Passed in rather than recomputed here so the exclusion is visible
  /// at the call site and so the caller does not pay for [weakSpots] twice —
  /// the same trade `_assemble` makes with `standing`.
  ///
  /// Pure, like everything else in this file: [reference] is supplied and no
  /// clock is read. The ranking model is [FadingTopic.scoreFor] and lives
  /// with the constants it is made of.
  List<FadingTopic> fadingTopics(
    Iterable<StudyGoEvent> events,
    DateTime reference, {
    required List<TopicWeakSpot> excluding,
    double refresherBelow = FadingTopic.refresherBelow,
  }) {
    final referenceDay = buckets.dayOf(reference);
    final skip = {for (final spot in excluding) spot.topicId};

    final byTopic = <int, _FadingTally>{};
    for (final (:attempt, :topicId, :title) in _topicAttemptsOf(events)) {
      if (skip.contains(topicId)) continue;
      final day = buckets.dayOf(attempt.finishedAt);
      // A report about the past must not count practice that had not happened
      // yet, for the reason `notStartedTopics` gives.
      if (day.compareTo(referenceDay) > 0) continue;
      (byTopic[topicId] ??= _FadingTally()).add(attempt, title, day);
    }

    final rows = <FadingTopic>[];
    for (final entry in byTopic.entries) {
      final tally = entry.value;
      if (tally.questions < FadingTopic.minimumQuestions) continue;

      final lastOn = tally.lastPractisedOn!;
      final daysSince = lastOn.daysUntil(referenceDay);
      if (daysSince > FadingTopic.maximumAgeDays) continue;
      final score = FadingTopic.scoreFor(
        daysSince: daysSince,
        sessionDays: tally.days.length,
      );
      // Still fresh enough that there is nothing to do about it.
      if (score <= 1 - refresherBelow) continue;

      rows.add(FadingTopic(
        topicId: entry.key,
        topicTitle: tally.title,
        subjectId: tally.subjectId,
        subjectName: tally.subjectName,
        lastPractisedOn: lastOn,
        daysSince: daysSince,
        sessionDays: tally.days.length,
        questionsAttempted: tally.questions,
        questionsCorrect: tally.correct,
        score: score,
      ));
    }

    // Most faded first. The tiebreak is how much he knew, because two topics
    // equally far gone are not equally worth an evening — there is more to
    // recover on the one he had. Topic id last, so the order is total and a
    // test can name the whole list.
    rows.sort((a, b) {
      if (a.score != b.score) return b.score.compareTo(a.score);
      if (a.questionsCorrect != b.questionsCorrect) {
        return b.questionsCorrect.compareTo(a.questionsCorrect);
      }
      return a.topicId.compareTo(b.topicId);
    });
    return rows;
  }

  /// The chapters StudyGo suggests, in the order it lists them.
  ///
  /// The newest entry for a chapter wins, for the reason [notStartedTopics]
  /// gives. Its order is kept because it is the only ranking there is: an
  /// entry carries no estimate and no difficulty flag to sort on.
  List<SuggestedChapter> suggestedChapters(Iterable<StudyGoEvent> events) {
    final newest = <int, ChapterSuggestion>{};
    for (final chapter in events.whereType<ChapterSuggestion>()) {
      final seen = newest[chapter.chapterId];
      if (seen == null || chapter.observedAt.isAfter(seen.observedAt)) {
        newest[chapter.chapterId] = chapter;
      }
    }
    return [
      for (final chapter in newest.values)
        SuggestedChapter(
          chapterId: chapter.chapterId,
          title: chapter.title,
          subjectName: chapter.subjectName,
          finishedTopics: chapter.finishedTopics,
          totalTopics: chapter.totalTopics,
        ),
    ];
  }

  /// The chapters a test can be about: the ones StudyGo suggests now, in its
  /// order, then every other one on record, latest first.
  List<KnownChapter> knownChapters(
      Iterable<StudyGoEvent> events, StandingMetrics standing) {
    final latest = <int, (DateTime, KnownChapter)>{};
    void see(int id, String title, String subjectName, DateTime at) {
      final seen = latest[id];
      if (seen == null || at.isAfter(seen.$1)) {
        latest[id] = (at, (id: id, title: title, subjectName: subjectName));
      }
    }

    for (final event in events) {
      switch (event) {
        case ChapterSuggestion():
          see(event.chapterId, event.title, event.subjectName,
              event.observedAt);
        case ExerciseAttempt(:final chapterId?, :final chapterTitle?):
          see(chapterId, chapterTitle, event.subjectName, event.finishedAt);
        default:
      }
    }
    final suggested = [
      for (final chapter in standing.suggestedChapters)
        ?latest.remove(chapter.chapterId)?.$2,
    ];
    final others = latest.values.toList()
      ..sort((a, b) => b.$1.compareTo(a.$1));
    return [...suggested, for (final (_, chapter) in others) chapter];
  }

  /// The tests at school still to come, soonest first.
  ///
  /// A test stands through its own day. [dates] is by chapter id, as the
  /// parent entered them.
  List<ChapterTestAhead> testsAhead(
    Iterable<StudyGoEvent> events,
    StandingMetrics standing, {
    required Map<int, CalendarDay> dates,
  }) {
    if (dates.isEmpty) return const [];
    final today = standing.referenceDay;
    final testedOn = <int, CalendarDay>{};
    for (final attempt in events.whereType<ExerciseAttempt>()) {
      final chapterId = attempt.chapterId;
      if (!attempt.isChapterTest || chapterId == null) continue;
      final day = buckets.dayOf(attempt.finishedAt);
      final seen = testedOn[chapterId];
      if (seen == null || day.compareTo(seen) > 0) testedOn[chapterId] = day;
    }
    final suggested = {
      for (final chapter in standing.suggestedChapters)
        chapter.chapterId: chapter,
    };
    return [
      for (final chapter in knownChapters(events, standing))
        if (dates[chapter.id] case final on? when on.compareTo(today) >= 0)
          ChapterTestAhead(
            chapterId: chapter.id,
            title: chapter.title,
            subjectName: chapter.subjectName,
            on: on,
            daysUntil: today.daysUntil(on),
            finishedTopics: suggested[chapter.id]?.finishedTopics,
            totalTopics: suggested[chapter.id]?.totalTopics,
            testedOn: testedOn[chapter.id],
          ),
    ]..sort((a, b) => a.on.compareTo(b.on));
  }

  /// Topics StudyGo suggests that this app has never seen an attempt for.
  ///
  /// Half of "upcoming work and gaps". A suggestion describes no moment of
  /// its own, so the same topic recurs in every sync; the newest observation
  /// of each wins, on `observedAt` compared as an instant rather than with
  /// `==`, for the reason [_reportedStreak] gives.
  ///
  /// "Never seen an attempt" means never before the reference day, so a
  /// report about the past does not quietly count practice that had not
  /// happened yet. It is also a claim about what sync can see rather than
  /// about the child — work that never reaches the exercise endpoints is
  /// invisible here.
  ///
  /// Ordered so that the top of the list is the thing to do next: topics
  /// StudyGo already flags as difficult first, then the shortest remaining
  /// estimate, then topic id. The two facts that make a suggestion actionable
  /// are that it is known to be hard and that it is short enough to actually
  /// get done this evening. Topics with no estimate sort after those that
  /// have one — an unknown length is not a short one.
  List<NotStartedTopic> notStartedTopics(
    Iterable<StudyGoEvent> events,
    DateTime reference,
  ) {
    final referenceDay = buckets.dayOf(reference);
    final practised = <int>{
      for (final attempt in events.whereType<ExerciseAttempt>())
        if (buckets.dayOf(attempt.finishedAt).compareTo(referenceDay) <= 0)
          ?attempt.topicId,
    };

    final newest = <int, PracticeSuggestion>{};
    for (final suggestion in events.whereType<PracticeSuggestion>()) {
      if (practised.contains(suggestion.topicId)) continue;
      final seen = newest[suggestion.topicId];
      if (seen == null || suggestion.observedAt.isAfter(seen.observedAt)) {
        newest[suggestion.topicId] = suggestion;
      }
    }

    final snapshots = _newestTopicSnapshots(events);
    final rows = [
      for (final suggestion in newest.values)
        NotStartedTopic(
          topicId: suggestion.topicId,
          title: suggestion.title,
          subjectId: suggestion.subjectId,
          subjectName: suggestion.subjectName,
          estimateMinutes: suggestion.estimateMinutes,
          remainingMinutes: suggestion.remainingMinutes,
          flaggedDifficult: snapshots[suggestion.topicId]?.isDifficult ?? false,
          suggestedAt: suggestion.observedAt,
        ),
    ];

    rows.sort((a, b) {
      if (a.flaggedDifficult != b.flaggedDifficult) {
        return a.flaggedDifficult ? -1 : 1;
      }
      final left = a.remainingMinutes;
      final right = b.remainingMinutes;
      if (left != right) {
        if (left == null) return 1;
        if (right == null) return -1;
        return left.compareTo(right);
      }
      return a.topicId.compareTo(b.topicId);
    });
    return rows;
  }

  /// How long after its start time a lesson is still worth showing.
  ///
  /// Forty-five minutes, which is how long StudyGo's lessons actually run.
  ///
  /// The payload carries no duration, so this came from the account holder
  /// rather than from the API: lessons are 30–45 minutes. An earlier guess of
  /// ninety was cautious in the wrong direction — it would have shown a
  /// lesson as ongoing for the better part of an hour after it finished,
  /// which is a confident statement about a child that happens to be false.
  ///
  /// Forty-five rather than thirty because the longer figure is the one that
  /// keeps a genuinely-running lesson listed; a lesson still on screen five
  /// minutes after it ended costs a stale line, where one dropped ten minutes
  /// before it ended costs the answer to "where is he right now".
  static const Duration inProgressGrace = Duration(minutes: 45);

  /// The catalogue, minus everything this household has already acted on.
  ///
  /// The third of three lesson lists, and **disjoint from the other two by
  /// construction**. [upcomingLessons] holds the bookings and StudyGo's
  /// recommendations; this holds what is left of `tutoring/public/lessons`
  /// once the series it shows have been subtracted. Showing a lesson under two
  /// headings would make a parent reconcile the lists by hand, which is the
  /// same argument `focus.dart` already makes for splitting booked from
  /// recommended.
  ///
  /// Subtracted by `lessonId`, which is why `Parsers.publicLessons` coerces
  /// StudyGo's String id to an int: the catalogue spells series 51 `"51"` and
  /// the diary spells it `51`, and without the coercion the two id spaces
  /// would never join and every booked lesson would also show as available.
  ///
  /// **Only what that list shows is subtracted, and [_bookedSeries].** A
  /// booking or a suggestion whose time has passed is in neither list, and
  /// StudyGo repeats a series: subtracting those too left its next date in no
  /// list at all.
  ///
  /// Same time rules as [upcomingLessons], for the same reasons: an offer
  /// with no start time cannot be sorted into a list ordered by time, and one
  /// that has just begun is kept for [inProgressGrace] rather than dropped at
  /// the stroke of its start.
  ///
  /// Newest observation wins per series, so a re-sync that moved a lesson's
  /// next occurrence forward replaces the older row rather than joining it.
  List<OfferedLesson> offeredLessons(
    Iterable<StudyGoEvent> events,
    DateTime reference,
  ) {
    final referenceDay = buckets.dayOf(reference);

    final spokenFor = <int>{
      for (final lesson in upcomingLessons(events, reference)) lesson.lessonId,
      ..._bookedSeries(events, reference),
    };

    final newest = <int, AvailableLesson>{};
    for (final lesson in events.whereType<AvailableLesson>()) {
      if (spokenFor.contains(lesson.lessonId)) continue;
      final start = lesson.startTime;
      if (start == null || _isOver(start, reference)) continue;
      final seen = newest[lesson.lessonId];
      if (seen == null || lesson.observedAt.isAfter(seen.observedAt)) {
        newest[lesson.lessonId] = lesson;
      }
    }

    final rows = [
      for (final lesson in newest.values)
        OfferedLesson(
          lessonId: lesson.lessonId,
          title: lesson.title,
          subjectId: lesson.subjectId,
          subjectName: lesson.subjectName,
          durationMinutes: lesson.durationMinutes,
          lessonType: lesson.lessonType,
          startsAt: lesson.startTime!,
          startsOn: buckets.dayOf(lesson.startTime!),
          startsAtClock: buckets.clockAt(lesson.startTime!),
          daysUntil:
              referenceDay.daysUntil(buckets.dayOf(lesson.startTime!)),
          upcomingCount: lesson.upcomingCount,
        ),
    ];

    rows.sort((a, b) {
      if (!a.startsAt.isAtSameMomentAs(b.startsAt)) {
        return a.startsAt.compareTo(b.startsAt);
      }
      // Ties broken by id so the order is total and a rebuild cannot reorder
      // two lessons that start at the same minute — which the capture has:
      // "The world around you" and "Vlakke figuren" both at 15:00 on 10 Sep.
      return a.lessonId.compareTo(b.lessonId);
    });
    return rows;
  }

  /// Whether a lesson that starts at [start] is over by [reference]. One
  /// without a date is not known to be.
  static bool _isOver(DateTime? start, DateTime reference) =>
      start != null && start.isBefore(reference.subtract(inProgressGrace));

  /// The series somebody has signed up for and that are not over.
  ///
  /// A booking without a date counts: it cannot be listed, but a card that
  /// says nobody has signed up must not hold its series.
  static Set<int> _bookedSeries(
    Iterable<StudyGoEvent> events,
    DateTime reference,
  ) =>
      {
        for (final lesson in events.whereType<PlannedLesson>())
          if (lesson.isPlanned && !_isOver(lesson.startTime, reference))
            lesson.lessonId,
      };

  /// Lessons that have not happened yet, soonest first.
  ///
  /// The other half of "upcoming work and gaps". This is the one metric in
  /// the file that compares *instants* rather than local days, and the
  /// asymmetry is deliberate: a lesson at four o'clock is upcoming at two and
  /// over by six, so a day-granular comparison would show this afternoon's
  /// lesson as upcoming all evening. Past practice is bucketed by day because
  /// a day is the unit a parent asks about; a future appointment is compared
  /// by the clock because that is the unit it happens in.
  ///
  /// Entries with no start time are dropped. A recommendation nobody has
  /// booked has no place in a list ordered by when things happen, and
  /// [UpcomingLesson.startsAt] is non-nullable so that no caller has to
  /// wonder. A series with both a booking and a standing recommendation is
  /// listed once, as the booking: StudyGo shares `lessonId` between the two,
  /// and a recommendation the child has already acted on is not a second
  /// piece of upcoming work.
  ///
  /// [UpcomingLesson.upcomingCount] above one means StudyGo knows about
  /// further occurrences whose times are simply not in the payload — a gap
  /// the app can name rather than one it does not know it has.
  List<UpcomingLesson> upcomingLessons(
    Iterable<StudyGoEvent> events,
    DateTime reference,
  ) {
    final referenceDay = buckets.dayOf(reference);
    final booked = _bookedSeries(events, reference);

    // Keyed by series *and* booking, because two bookings in one series are
    // two lessons; keeping only the series id would merge them.
    final newest = <(int, int?), PlannedLesson>{};
    for (final lesson in events.whereType<PlannedLesson>()) {
      final start = lesson.startTime;
      // A lesson that has just started is kept, not dropped.
      //
      // `!start.isAfter(reference)` discarded a lesson one second after it
      // began, which is exactly backwards: a live capture caught StudyGo
      // reporting `minutes_until_start: -9` for a lesson in progress, and a
      // parent opening the app at that moment got told nothing about the
      // thing their child was doing right then. The most relevant entry in
      // the list was the one guaranteed to be missing from it.
      //
      // [inProgressGrace] rather than a duration, because the payload does
      // not carry one. StudyGo signals the end differently — it drops
      // `upcoming_scheduled_lessons_count` to zero and rewrites its own
      // status text from "is nog niet begonnen" to "Welkom bij de les" — but
      // that text is untranslated free prose and a poor thing to depend on.
      if (start == null || _isOver(start, reference)) continue;
      if (!lesson.isPlanned && booked.contains(lesson.lessonId)) continue;
      final key = (lesson.lessonId, lesson.scheduledLessonId);
      final seen = newest[key];
      if (seen == null || lesson.observedAt.isAfter(seen.observedAt)) {
        newest[key] = lesson;
      }
    }

    final rows = [
      for (final lesson in newest.values)
        UpcomingLesson(
          lessonId: lesson.lessonId,
          scheduledLessonId: lesson.scheduledLessonId,
          title: lesson.title,
          subjectId: lesson.subjectId,
          subjectName: lesson.subjectName,
          startsAt: lesson.startTime!,
          startsOn: buckets.dayOf(lesson.startTime!),
          daysUntil: referenceDay.daysUntil(buckets.dayOf(lesson.startTime!)),
          minutesUntilStart:
              lesson.startTime!.difference(reference).inMinutes,
          startsAtClock: buckets.clockAt(lesson.startTime!),
          isPlanned: lesson.isPlanned,
          upcomingCount: lesson.upcomingCount,
        ),
    ];

    rows.sort((a, b) {
      if (!a.startsAt.isAtSameMomentAs(b.startsAt)) {
        return a.startsAt.compareTo(b.startsAt);
      }
      if (a.lessonId != b.lessonId) return a.lessonId.compareTo(b.lessonId);
      final left = a.scheduledLessonId;
      final right = b.scheduledLessonId;
      if (left == right) return 0;
      if (left == null) return -1;
      if (right == null) return 1;
      return left.compareTo(right);
    });
    return rows;
  }

  /// One local day, against the day before it.
  ///
  /// [day] defaults to the one [reference] falls in, which is the ordinary
  /// case — "how did today go". Naming a different day is what makes a report
  /// about the past, or about a day that has not happened; both are honest
  /// answers here rather than special cases, because the coverage rule on
  /// [PeriodReport.coversDays] already knows the record cannot reach past
  /// [reference] in either direction.
  DailyReport dailyReport(
    Iterable<StudyGoEvent> events,
    DateTime reference, {
    CalendarDay? day,
    StandingMetrics? standing,
  }) {
    final bucket = day ?? buckets.dayOf(reference);
    final previous = bucket.addDays(-1);
    return _assemble(
      standing: standing,
      events: events,
      reference: reference,
      period: ReportPeriod.day,
      bucket: bucket,
      previousBucket: previous,
      days: (bucket, bucket),
      previousDays: (previous, previous),
      attemptsIn: (b) => attemptsOnDay(events, b),
    );
  }

  /// One ISO week, Monday through Sunday, against the week before it.
  WeeklyReport weeklyReport(
    Iterable<StudyGoEvent> events,
    DateTime reference, {
    IsoWeek? week,
    StandingMetrics? standing,
  }) {
    final bucket = week ?? buckets.weekOf(reference);
    final previous = bucket.addWeeks(-1);
    return _assemble(
      standing: standing,
      events: events,
      reference: reference,
      period: ReportPeriod.week,
      bucket: bucket,
      previousBucket: previous,
      days: (bucket.start, bucket.end),
      previousDays: (previous.start, previous.end),
      attemptsIn: (b) => attemptsInWeek(events, b),
    );
  }

  /// One calendar month, against the month before it.
  MonthlyReport monthlyReport(
    Iterable<StudyGoEvent> events,
    DateTime reference, {
    CalendarMonth? month,
    StandingMetrics? standing,
  }) {
    final bucket = month ?? buckets.monthOf(reference);
    final previous = bucket.addMonths(-1);
    return _assemble(
      standing: standing,
      events: events,
      reference: reference,
      period: ReportPeriod.month,
      bucket: bucket,
      previousBucket: previous,
      days: (bucket.firstDay, bucket.lastDay),
      previousDays: (previous.firstDay, previous.lastDay),
      attemptsIn: (b) => attemptsInMonth(events, b),
    );
  }

  /// The four metrics that describe *now* rather than a period.
  ///
  /// Public as well as being attached to every report, so that a screen
  /// showing today, this week and this month can compute it once. Three
  /// reports taken at one instant carry three equal copies of this, and equal
  /// is the point — a weak spot list that differed between the day tab and the
  /// week tab would be a bug in the reader's understanding, not in the data.
  StandingMetrics standingAt(
    Iterable<StudyGoEvent> events,
    DateTime reference, {

    /// The events that [standsNow] and that StudyGo's latest answer still
    /// carries, each with the time of that answer in UTC — see
    /// `ParsedEventStore.allEventsWithCurrent`. Null treats every event as
    /// current, which is what a caller with no store behind it has.
    Map<StudyGoEvent, DateTime>? current,

    /// When practice was last looked for. See [StandingMetrics.checkedOn].
    DateTime? checkedAt,
  }) {
    final now = _standingNow(events, current);
    // Bound once and passed on, because `fadingTopics` excludes what this
    // list already covers and computing it twice would be both wasteful and
    // a way for the two lists to disagree about what is in them.
    final spots = weakSpots(events, reference);
    return StandingMetrics(
      reference: reference,
      referenceDay: buckets.dayOf(reference),
      streak: streakAt(now, reference),
      practiceUnseenThisWeek: practiceUnseenThisWeek(events, reference),
      accuracyTrends: accuracyTrendBySubject(events, reference),
      weakSpots: spots,
      fading: fadingTopics(events, reference, excluding: spots),
      notStarted: notStartedTopics(now, reference),
      suggestedChapters: suggestedChapters(now),
      upcoming: upcomingLessons(now, reference),
      offered: offeredLessons(now, reference),
      // Any lesson, of any kind, at any time — including ones long past and
      // ones merely on offer. See `StandingMetrics.tutoringSeen` for why this
      // is not `upcoming.isNotEmpty || offered.isNotEmpty`.
      tutoringSeen: events
          .any((e) => e is PlannedLesson || e is AvailableLesson),
      checkedOn: checkedAt == null ? null : buckets.dayOf(checkedAt),
    );
  }

  /// Whether [event] describes how things stand now — StudyGo's streak count,
  /// a booking, a lesson on offer, a suggestion — rather than something that
  /// happened.
  ///
  /// Only the latest answer's copy of such a fact is true: a cancelled
  /// booking, a withdrawn suggestion or a streak that ended is said by StudyGo
  /// *leaving it out* or *answering as before*, and neither adds an event.
  /// Attempts, outcomes and topic bodies are records and stay true.
  static bool standsNow(StudyGoEvent event) =>
      event is ProfileSnapshot ||
      event is PlannedLesson ||
      event is AvailableLesson ||
      event is PracticeSuggestion ||
      event is ChapterSuggestion;

  /// [events] with the facts that no longer stand left out, and StudyGo's
  /// streak count dated by the answer that last said it.
  ///
  /// The date matters on its own: a body StudyGo served again carries the
  /// time it was *first* seen, so a count confirmed a minute ago read "as of
  /// three days ago".
  static List<StudyGoEvent> _standingNow(
    Iterable<StudyGoEvent> events,
    Map<StudyGoEvent, DateTime>? current,
  ) {
    if (current == null) return events.toList();
    return [
      for (final event in events)
        if (!standsNow(event))
          event
        else if (current[event] case final at?)
          event is ProfileSnapshot
              ? ProfileSnapshot(
                  userId: event.userId,
                  streakCount: event.streakCount,
                  streakActive: event.streakActive,
                  formattedGrade: event.formattedGrade,
                  observedAt: at,
                )
              : event,
    ];
  }

  /// One period's report, whichever kind of bucket it is.
  ///
  /// Generic for the reason [_summarise] is: the three periods differ in how
  /// their bucket is named and their attempts selected, and in nothing else.
  /// Those two differences arrive as [days] and [attemptsIn]; everything below
  /// them — the coverage rule, the comparison, the breakdowns, the standing
  /// metrics — is written once, so a fix to any of it cannot land on two of
  /// the three periods and be forgotten on the third.
  PeriodReport<B> _assemble<B>({
    required Iterable<StudyGoEvent> events,
    required DateTime reference,
    required ReportPeriod period,
    required B bucket,
    required B previousBucket,
    required (CalendarDay, CalendarDay) days,
    required (CalendarDay, CalendarDay) previousDays,
    required List<ExerciseAttempt> Function(B) attemptsIn,

    /// Supplied when a caller is building several reports against the same
    /// reference and would otherwise recompute an identical value.
    ///
    /// [standingAt]'s own doc offers this — "so that a screen showing today,
    /// this week and this month can compute it once" — but there was no
    /// parameter to pass one in, so no caller could take it. It is the
    /// expensive half of a report: five passes over the whole stream, twice
    /// per dashboard frame, for two values equal by construction.
    ///
    /// Still pure. The caller supplies the value; nothing is cached and no
    /// clock is read. It also buys a correctness property `StandingMetrics`
    /// argues for — one weak-spot list across the tabs, rather than three
    /// that merely happen to agree.
    StandingMetrics? standing,
  }) {
    final referenceDay = buckets.dayOf(reference);
    final recordStartsOn = _recordStartsOn(events, referenceDay);
    final attempts = attemptsIn(bucket);
    final summary = _summarise(bucket, attempts);
    final now = standing ?? standingAt(events, reference);

    // Why the previous period cannot be compared with, or null when it can.
    // The record spans a stretch when it began at or before the stretch's
    // first day and the stretch ended at or before the reference: earlier than
    // its start nobody was watching, later than the reference nothing has
    // happened. And when somebody has looked since: `coversDays` is this rule.
    final start = recordStartsOn;
    final checkedOn = now.checkedOn;
    final gap = start == null
        ? BaselineGap.noRecord
        : previousDays.$2.compareTo(referenceDay) > 0
        ? BaselineGap.stillRunning
        : start.compareTo(previousDays.$1) > 0
        ? BaselineGap.recordBeginsLater
        : checkedOn != null && previousDays.$2.compareTo(checkedOn) > 0
        ? BaselineGap.notChecked
        : null;

    return PeriodReport<B>(
      period: period,
      bucket: bucket,
      firstDay: days.$1,
      lastDay: days.$2,
      reference: reference,
      referenceDay: referenceDay,
      summary: summary,
      comparison: gap == null
          ? PeriodChange(
              previousBucket: previousBucket,
              previousFirstDay: previousDays.$1,
              previousLastDay: previousDays.$2,
              current: summary,
              // Computed only in this branch. Summarising the previous period
              // unconditionally and then discarding it would put a real,
              // printable zero one field access away from every caller that
              // was told there was nothing to compare with.
              previous: _summarise(previousBucket, attemptsIn(previousBucket)),
            )
          : NoBaseline(
              previousBucket: previousBucket,
              previousFirstDay: previousDays.$1,
              previousLastDay: previousDays.$2,
              gap: gap,
            ),
      subjects: accuracyBySubject(attempts),
      topics: accuracyByTopic(attempts),
      standing: now,
      recordStartsOn: recordStartsOn,
    );
  }

  /// The earliest local day carrying an attempt, at or before [referenceDay].
  ///
  /// The near edge of what this app can say anything about. Capped at the
  /// reference for the same reason every Task 4 metric is: a report about last
  /// Tuesday must not have its answer changed by practice that happened after
  /// it. See [PeriodReport.recordStartsOn] for why the oldest attempt is a
  /// conservative stand-in for "when the record begins".
  CalendarDay? _recordStartsOn(
    Iterable<StudyGoEvent> events,
    CalendarDay referenceDay,
  ) {
    CalendarDay? earliest;
    for (final attempt in events.whereType<ExerciseAttempt>()) {
      final day = buckets.dayOf(attempt.finishedAt);
      if (day.compareTo(referenceDay) > 0) continue;
      if (earliest == null || day.compareTo(earliest) < 0) earliest = day;
    }
    return earliest;
  }

  /// The newest [TopicSnapshot] seen for each topic, by `observedAt`.
  ///
  /// Newest wins, compared as an instant for the reason [_reportedStreak]
  /// gives: `observedAt` arrives UTC from the parser and local from drift,
  /// and `DateTime.==` compares the timezone flag as well as the moment.
  /// Snapshots are not filtered against the reference instant — `isDifficult`
  /// is StudyGo's standing opinion rather than a dated event, and a stale one
  /// is still the only opinion they have given us.
  Map<int, TopicSnapshot> _newestTopicSnapshots(Iterable<StudyGoEvent> events) {
    final newest = <int, TopicSnapshot>{};
    for (final snapshot in events.whereType<TopicSnapshot>()) {
      final seen = newest[snapshot.topicId];
      if (seen == null || snapshot.observedAt.isAfter(seen.observedAt)) {
        newest[snapshot.topicId] = snapshot;
      }
    }
    return newest;
  }

  /// A [_Tally] as the value type a trend row carries, or an empty stretch.
  TrendSample _sampleOf(_Tally? tally) => tally == null
      ? const TrendSample.empty()
      : TrendSample(
          attemptCount: tally.attempts,
          questionsAttempted: tally.questions,
          questionsCorrect: tally.correct,
        );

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
    var capped = 0;
    var questions = 0;
    var correct = 0;
    var incorrect = 0;
    final topics = <int>{};
    final chapters = <int>{};
    for (final attempt in attempts) {
      final measured = attempt.elapsedSeconds;
      final ceiling = plausibleSecondsFor(attempt.questionsTotal);
      if (measured > ceiling) capped++;
      seconds += measured > ceiling ? ceiling : measured;
      questions += attempt.questionsTotal;
      correct += attempt.correctCount;
      incorrect += attempt.incorrectCount;
      // Null for a chapter test, which is practice and not a topic.
      final topic = attempt.topicId;
      if (topic != null) topics.add(topic);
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
      attemptsWithCappedTime: capped,
      questionsAttempted: questions,
      questionsCorrect: correct,
      questionsIncorrect: incorrect,
      topicsPractised: topics.length,
      chaptersTouched: chapters.length,
    );
  }

  /// Seconds per question above which a measured time is not working time.
  ///
  /// **`elapsed_time_in_seconds` is wall-clock, not time on task.** The live
  /// store settles it: across 101 attempts the median is 24 seconds per
  /// question and the 95th percentile is 160, but the top two are 19 and 107
  /// *minutes* per question — one of them 23.2 hours over 13 questions. That
  /// is an exercise left open overnight, and summing it told a parent their
  /// child had practised for a day.
  ///
  /// The damage was not marginal. Those outliers were **80% of the reported
  /// total**: 30.3 hours of "practice" that is really 6 once they are cut.
  ///
  /// Five minutes a question is where the data separates. It leaves the 95th
  /// percentile untouched — normal work is under three minutes a question —
  /// and catches exactly the two abandonments. It is a ceiling on what will
  /// be *counted*, not a claim that he worked that long; the raw value stays
  /// in the snapshot, so a better rule can be replayed over all of history.
  ///
  /// A capped total is still an over-estimate. Nothing in the payload
  /// distinguishes thinking from a tab left open, so this bounds the lie
  /// rather than removing it — which is why the count of capped attempts
  /// travels with the figure instead of being swallowed.
  static const int maxPlausibleSecondsPerQuestion = 300;

  /// The ceiling for an attempt of [questions] questions.
  ///
  /// Per question rather than a flat cap, so a sixteen-question exercise is
  /// allowed longer than a two-question one. A flat ceiling would either cut
  /// legitimate long exercises or let short abandoned ones through.
  ///
  /// An attempt reporting no questions still gets one question's worth: it
  /// took *some* time, and zero would be as wrong as a day.
  static int plausibleSecondsFor(int questions) =>
      maxPlausibleSecondsPerQuestion * (questions > 0 ? questions : 1);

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

/// Accumulator for [MetricsEngine.fadingTopics].
///
/// Keeps a *set* of days rather than a count of attempts, because the spacing
/// effect is about separate sittings: three exercises in one evening are one
/// session however StudyGo files them. See [FadingTopic.spacingGain].
final class _FadingTally {
  final Set<CalendarDay> days = {};
  int questions = 0;
  int correct = 0;
  String title = '';
  int subjectId = 0;
  String subjectName = '';
  CalendarDay? lastPractisedOn;

  void add(ExerciseAttempt attempt, String topicTitle, CalendarDay day) {
    days.add(day);
    questions += attempt.questionsTotal;
    correct += attempt.correctCount;
    // Newest wins, so the row is named as the most recent attempt named it —
    // the rule `TopicAccuracy.topicTitle` states.
    final last = lastPractisedOn;
    if (last == null || day.compareTo(last) >= 0) {
      lastPractisedOn = day;
      title = topicTitle;
      subjectId = attempt.subjectId;
      subjectName = attempt.subjectName;
    }
  }
}

/// A running total for one topic while ranking weak spots.
///
/// The mutable counterpart to [TopicWeakSpot], on the same terms as [_Tally]:
/// the type that leaves [MetricsEngine] is an immutable value and the
/// accumulation that builds it stays in this file. Fed attempts in
/// chronological order, which is what makes [title], [lastPractisedOn] and —
/// most importantly — [recovered] mean "as of the newest attempt" without any
/// of them comparing dates.
///
/// Nothing here holds a question's text. [add] reads `wasCorrect` and
/// `wasSkipped` off each [QuestionOutcome] and keeps neither the answer the
/// child gave nor the one expected; see the library doc.
final class _WeakSpotTally {
  int seen = 0;
  int wrong = 0;
  int skipped = 0;
  double weightedSeen = 0;
  double weightedWrong = 0;

  String title = '';
  int subjectId = 0;
  String subjectName = '';

  /// The newest day carrying a wrong or skipped answer, or null for a topic
  /// that has only ever gone well.
  CalendarDay? lastStruggledOn;

  /// The newest day with any attempt. Non-null once [add] has run.
  CalendarDay? lastPractisedOn;

  /// Whether the *most recent* attempt was error-free and long enough to
  /// count. Overwritten by every attempt, so chronological order makes the
  /// last one win — which is the whole rule: what happened last is what is
  /// true now.
  bool recovered = false;

  /// Fold one attempt in, by the marks on its [answers] where they add up and
  /// by its own counters where they do not or were never fetched.
  void add(
    ExerciseAttempt attempt,
    String topicTitle,
    List<QuestionOutcome>? answers,
    CalendarDay day,
    double decay,
  ) {
    final questions = attempt.questionsTotal;
    final (right: _, wrong: incorrect, skipped: passed) = scoreByMarks(
          total: questions,
          correct: attempt.correctCount,
          marks: [
            for (final answer in answers ?? const <QuestionOutcome>[])
              (correct: answer.wasCorrect, skipped: answer.wasSkipped),
          ],
        ) ??
        scoreByCounters(
          total: questions,
          correct: attempt.correctCount,
          incorrect: attempt.incorrectCount,
        );

    final missed = incorrect + passed * TopicWeakSpot.skippedWeight;
    seen += questions;
    wrong += incorrect;
    skipped += passed;
    weightedSeen += questions * decay;
    weightedWrong += missed * decay;

    title = topicTitle;
    subjectId = attempt.subjectId;
    subjectName = attempt.subjectName;
    lastPractisedOn = day;
    if (incorrect > 0 || passed > 0) lastStruggledOn = day;
    recovered =
        incorrect == 0 &&
        passed == 0 &&
        questions >= TopicWeakSpot.recoveryQuestions;
  }
}
