import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/header.dart';
import 'package:voortgang/metrics/goal.dart';
import 'package:voortgang/nestwatch/earned.dart';
import 'package:voortgang/metrics/metric_types.dart';
import 'package:voortgang/metrics/reports.dart';
import 'package:voortgang/metrics/time_buckets.dart';

import '../support/screen_text.dart';
import '../support/localised.dart';

/// The dashboard header, pumped against hand-built reports.
///
/// Everything asserted here is a *sentence*, not a number, because the header
/// computes no numbers — layer 5 does, and `test/metrics/` already proves them
/// against events. What is left to get wrong is the wording, and the wording is
/// where this screen can do real damage: a zero presented as a fact about a
/// child, two streaks merged into one, or yesterday's totals shown as today's.
///
/// Three tests carry more weight than the rest. One asserts that an empty
/// record reads as "nothing on record" rather than "no practice today". One
/// asserts that the two streak numbers stay two numbers whatever they are. One
/// asserts that a stale store says so on screen.
void main() {

  // A Tuesday morning, half past nine. Fixed, because a header that renders
  // differently after midnight cannot be asserted about.
  final reference = DateTime.utc(2026, 8, 25, 9, 30);
  final today = CalendarDay(2026, 8, 25);

  DailySummary summaryFor(
    CalendarDay day, {
    int attempts = 0,
    Duration time = Duration.zero,
    int questions = 0,
    int correct = 0,
    // Defaults so the three counts reconcile, which is the ordinary case.
    // Passed explicitly to build the day StudyGo's `skipped` flag produces,
    // where a question is in the total and in neither counter.
    int? incorrect,
  }) => DailySummary(
    bucket: day,
    attemptCount: attempts,
    timeSpent: time,
    questionsAttempted: questions,
    questionsCorrect: correct,
    questionsIncorrect: incorrect ?? questions - correct,
    topicsPractised: attempts == 0 ? 0 : 1,
    chaptersTouched: attempts == 0 ? 0 : 1,
  );

  StreakStatus streakStatus({
    int ours = 0,
    CalendarDay? lastPractised,
    int? theirs,
    bool active = true,
    DateTime? observedAt,
  }) => StreakStatus(
    computed: ComputedStreak(
      days: ours,
      referenceDay: today,
      lastPractisedDay: lastPractised,
    ),
    reported: theirs == null
        ? null
        : ReportedStreak(
            weeks: theirs,
            isActive: active,
            observedAt: observedAt ?? reference,
          ),
  );

  /// A daily report with everything Task 2 does not read left empty.
  DailyReport reportOf({
    CalendarDay? bucket,
    DailySummary? summary,
    StreakStatus? streak,
    bool unseen = false,
    bool noRecord = false,
  }) {
    final day = bucket ?? today;
    return DailyReport(
      period: ReportPeriod.day,
      bucket: day,
      firstDay: day,
      lastDay: day,
      reference: reference,
      referenceDay: today,
      summary: summary ?? summaryFor(day),
      comparison: NoBaseline<CalendarDay>(
        previousBucket: day.addDays(-1),
        previousFirstDay: day.addDays(-1),
        previousLastDay: day.addDays(-1),
        gap: BaselineGap.noRecord,
      ),
      subjects: const [],
      topics: const [],
      standing: StandingMetrics(
        reference: reference,
        referenceDay: today,
        streak: streak ?? streakStatus(),
        practiceUnseenThisWeek: unseen,
        accuracyTrends: const [],
        weakSpots: const [],
        fading: const [],
        notStarted: const [],
        suggestedChapters: const [],
        upcoming: const [],
        offered: const [],
        tutoringSeen: true,
      ),
      // A report about a day the app was already watching, unless the case
      // under test is the one where it was not.
      recordStartsOn: noRecord ? null : day.addDays(-30),
    );
  }

  /// A week whose marks agree with whatever [GoalProgress] a test supplies.
  ///
  /// The strip and the count are drawn from one `PracticeWeek` in the app, so
  /// a fixture that let them disagree would be testing a state the dashboard
  /// cannot produce. [practised] days are filled from Monday; they are not
  /// the real days, only the right number of them, which is all the count
  /// under the strip depends on.
  PracticeWeek weekOf({int practised = 0, int elapsed = 2}) {
    final week = IsoWeek.containing(today);
    return PracticeWeek(
      week: week,
      through: week.start.addDays(elapsed - 1),
      practised: {
        for (var i = 0; i < practised; i++) week.start.addDays(i),
      },
    );
  }

  Future<void> pump(
    WidgetTester tester,
    DailyReport report, {
    SyncFreshness? freshness,
    GoalProgress? goal,
    PracticeWeek? week,
    EarnedProgress? earned,
    int questionsToday = 0,
    int? rewardMinutes,
    bool pcUnreached = false,
    Locale locale = const Locale('en'),
    Future<void> Function()? onSync,
    ValueChanged<CalendarDay>? onSeeDay,
  }) {
    final shown = week ??
        weekOf(
          practised: goal?.daysPractised ?? 0,
          elapsed: goal?.daysElapsed ?? 2,
        );
    return tester.pumpWidget(
    localisedApp(
      locale: locale,
      theme: ThemeData(useMaterial3: true),
      home: Scaffold(
        // Scrolled so a tall header on a small test surface is a layout
        // detail rather than an overflow failure. Task 5 owns the real
        // layout; this test is about words.
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: DashboardHeader(
            report: report,
            freshness:
                freshness ??
                SyncFreshness.observed(
                  // Checked on the last day the week shows, which a fixture
                  // may put after the reference day.
                  newest: shown.through.compareTo(today) > 0
                      ? DateTime(shown.through.year, shown.through.month,
                          shown.through.day)
                      : reference.subtract(const Duration(minutes: 5)),
                  reference: reference,
                ),
            week: shown,
            goal: goal,
            earned: earned,
            questionsToday: questionsToday,
            rewardMinutes: rewardMinutes,
            pcUnreached: pcUnreached,
            onSync: onSync,
            onSeeDay: onSeeDay,
          ),
        ),
      ),
    ),
    );
  }


  /// Today's answers, under the effort line.
  ///
  /// Asked for directly: the header said how many questions and how long, and
  /// not how they came out. The three facts are right, wrong and the rate.
  ///
  /// The phrasing matches the per-run line in `practice_detail_screen.dart`
  /// on purpose — that screen is the drill-down from this one, and this
  /// library's rule is that two counts on one screen must not disagree.
  group("today's answers", () {
    testWidgets('says how the questions came out, not only how many',
        (tester) async {
      await pump(
        tester,
        reportOf(
          summary: summaryFor(today,
              attempts: 1,
              time: const Duration(minutes: 52),
              questions: 64,
              correct: 48),
        ),
      );

      final text = screenText(tester);
      expect(text, contains('64 questions'), reason: 'the effort line stays');
      expect(text, contains('48 right · 16 wrong · 75%'));
    });

    testWidgets('names the gap when the three counts do not reconcile',
        (tester) async {
      // StudyGo's payload carries a `skipped` flag, so a question can be in
      // the total and in neither counter. Folding it into "wrong" would
      // invent wrong answers the child never gave; leaving it out would let a
      // parent add 48 and 14 and get 62 against a stated 64.
      await pump(
        tester,
        reportOf(
          summary: summaryFor(today,
              attempts: 1,
              time: const Duration(minutes: 52),
              questions: 64,
              correct: 48,
              incorrect: 14),
        ),
      );

      expect(screenText(tester),
          contains('48 right · 14 wrong · 2 unanswered · 75%'));
    });

    testWidgets('the rate is over everything attempted, not over the answers',
        (tester) async {
      // **The assertion that makes the others mean something.** 48 of 64 is
      // 75%; 48 of the 62 he actually answered would be 77%. The lower one is
      // the honest reading — a question put in front of him and skipped is
      // not one he got right — and it is the denominator the drill-down and
      // the accuracy panel already use.
      await pump(
        tester,
        reportOf(
          summary: summaryFor(today,
              attempts: 1,
              time: const Duration(minutes: 52),
              questions: 64,
              correct: 48,
              incorrect: 14),
        ),
      );

      final text = screenText(tester);
      expect(text, contains('75%'));
      expect(text, isNot(contains('77%')));
    });

    testWidgets('never shows a negative, however StudyGo counts', (tester) async {
      // `questionsUnresolved` is deliberately NOT clamped — its own doc says a
      // negative "would mean StudyGo double-counted something and is a
      // finding". That is right for a caller and wrong for this line: a
      // parent reading "-3 unanswered" on the home screen learns nothing
      // about his day and cannot act on it. The rate still shows, because
      // 8 of 10 is still 8 of 10.
      await pump(
        tester,
        reportOf(
          summary: summaryFor(today,
              attempts: 1,
              time: const Duration(minutes: 30),
              questions: 10,
              correct: 8,
              incorrect: 5),
        ),
      );

      final text = screenText(tester);
      expect(text, contains('8 right · 5 wrong · 80%'));
      expect(text, isNot(contains('unanswered')));
      expect(text, isNot(contains('-3')));
    });

    testWidgets('says nothing at all on a day with no practice',
        (tester) async {
      // `accuracy` is null when nothing was attempted. "0 right · 0 wrong ·
      // 0%" would be a claim about the child where the data has none to make,
      // and the headline already says he did not practise.
      await pump(tester, reportOf());

      final text = screenText(tester);
      expectDrawn(tester, 'No finished exercise today');
      expect(text, isNot(contains('right')));
      expect(text, isNot(contains('0%')));
    });

    testWidgets('and reads in Dutch', (tester) async {
      await pump(
        tester,
        reportOf(
          summary: summaryFor(today,
              attempts: 1,
              time: const Duration(minutes: 52),
              questions: 64,
              correct: 48),
        ),
        locale: const Locale('nl'),
      );
      await tester.pumpAndSettle();

      expect(screenText(tester), contains('48 goed · 16 fout · 75%'));
    });
  });

  group('today', () {
    testWidgets('an empty record reads as nothing on record, not as no '
        'practice', (tester) async {
      await pump(
        tester,
        reportOf(noRecord: true),
        freshness: const SyncFreshness.never(),
      );

      expect(find.text('Nothing on record yet'), findsOneWidget);
      expect(
        find.text('Nothing has been synced from StudyGo yet.'),
        findsOneWidget,
      );
      // The whole point: the app's silence must not be reported as the
      // child's inactivity.
      expect(find.text('No finished exercise today'), findsNothing);
    });

    testWidgets('an empty record after a sync says the sync found nothing', (
      tester,
    ) async {
      await pump(tester, reportOf(noRecord: true));

      expect(find.text('Nothing on record yet'), findsOneWidget);
      expect(
        find.text('No completed exercises in what has been synced so far.'),
        findsOneWidget,
      );
    });

    testWidgets('a real session reads as practised today, with minutes and '
        'questions', (tester) async {
      await pump(
        tester,
        reportOf(
          summary: summaryFor(
            today,
            attempts: 3,
            time: const Duration(minutes: 18),
            questions: 24,
            correct: 19,
          ),
        ),
      );

      expect(find.text('Practised today'), findsOneWidget);
      expect(find.text('18 minutes · 24 questions'), findsOneWidget);
    });

    testWidgets('a long session reads in hours and minutes', (tester) async {
      await pump(
        tester,
        reportOf(
          summary: summaryFor(
            today,
            attempts: 9,
            time: const Duration(hours: 1, minutes: 5),
            questions: 60,
          ),
        ),
      );

      expect(find.text('1 hour 5 minutes · 60 questions'), findsOneWidget);
    });

    testWidgets('a token day reads as a short session and never as zero '
        'minutes', (tester) async {
      await pump(
        tester,
        reportOf(
          summary: summaryFor(
            today,
            attempts: 1,
            time: const Duration(seconds: 40),
            questions: 1,
            correct: 1,
          ),
        ),
      );

      expect(find.text('A short session today'), findsOneWidget);
      // PeriodSummary.timeSpent is exact to the second precisely so this is
      // not rendered as "0 minutes".
      expect(find.text('under a minute · 1 question'), findsOneWidget);
      expect(find.textContaining('0 minutes'), findsNothing);
    });

    testWidgets('a day with nothing in it says when the last one was', (
      tester,
    ) async {
      await pump(
        tester,
        reportOf(streak: streakStatus(lastPractised: today.addDays(-1))),
      );

      expect(find.text('No finished exercise today'), findsOneWidget);
      expect(find.text('Last practised yesterday.'), findsOneWidget);
    });

    testWidgets('names the last practice day by weekday inside the last week', (
      tester,
    ) async {
      await pump(
        tester,
        // 2026-08-22 is a Saturday, three days before the reference Tuesday.
        reportOf(streak: streakStatus(lastPractised: CalendarDay(2026, 8, 22))),
      );

      expect(find.text('Last practised Saturday.'), findsOneWidget);
    });

    testWidgets('falls back to a date once a weekday is no longer unique', (
      tester,
    ) async {
      await pump(
        tester,
        reportOf(streak: streakStatus(lastPractised: CalendarDay(2026, 8, 12))),
      );

      expect(find.text('Last practised 12 Aug.'), findsOneWidget);
    });

    testWidgets('carries the year on a date from another year', (tester) async {
      await pump(
        tester,
        reportOf(streak: streakStatus(lastPractised: CalendarDay(2025, 6, 30))),
      );

      expect(find.text('Last practised 30 Jun 2025.'), findsOneWidget);
    });

    testWidgets('says nothing about a last practice day it does not have', (
      tester,
    ) async {
      await pump(tester, reportOf());

      expect(find.text('No finished exercise today'), findsOneWidget);
      expect(find.textContaining('Last practised'), findsNothing);
    });

    testWidgets('a report about an earlier day says which day', (tester) async {
      await pump(
        tester,
        // A Sunday report opened on the Tuesday. "No finished exercise today" here
        // would be a claim about the wrong day.
        reportOf(bucket: CalendarDay(2026, 8, 22)),
      );

      expect(find.text('No finished exercise on Saturday'), findsOneWidget);
      expect(find.text('No finished exercise today'), findsNothing);
    });
  });

  group('a day nobody has looked at yet', () {
    // The reference is a Tuesday. An empty day after the last sync is this
    // app's silence, and the largest type on the screen called it his.
    final saturday = DateTime(2026, 8, 22, 21);

    SyncFreshness checkedOn(DateTime at) =>
        SyncFreshness.observed(newest: at, reference: reference);

    testWidgets('is not called a day without practice', (tester) async {
      await pump(
        tester,
        reportOf(
            unseen: true,
            streak: streakStatus(lastPractised: CalendarDay(2026, 8, 20))),
        freshness: checkedOn(saturday),
        earned: const EarnedProgress(
            honestQuestions: 0, honestMinutes: 0, required: 20),
      );

      final text = screenText(tester);
      expect(text, contains('Not checked today'));
      expect(text,
          contains('Last synced Saturday.\nLast practice on record: Thursday.'));
      expect(text, isNot(contains('No finished exercise')));
      expect(text, isNot(contains('PC time')));
      expect(text, isNot(contains('cannot see')));
    });

    testWidgets('says only when it was checked if there is no practice on '
        'record', (tester) async {
      await pump(tester, reportOf(), freshness: checkedOn(saturday));

      expect(find.text('Last synced Saturday.'), findsOneWidget);
    });

    testWidgets('one look today is enough, however long ago', (tester) async {
      await pump(tester, reportOf(),
          freshness: checkedOn(DateTime(2026, 8, 25, 0, 1)));

      expect(find.text('No finished exercise today'), findsOneWidget);
    });

    testWidgets('is drawn as faintly as one still to come', (tester) async {
      // Checked on the Monday, read on the Tuesday.
      await pump(tester, reportOf(),
          freshness: checkedOn(DateTime(2026, 8, 24, 21)));

      final scheme = Theme.of(tester.element(find.byType(DashboardHeader)))
          .colorScheme;
      final rings = [
        for (final box in tester
            .widgetList<Container>(find.byType(Container))
            .map((c) => c.decoration)
            .whereType<BoxDecoration>())
          if (box.shape == BoxShape.circle) (box.border! as Border).top.color
      ];
      expect(rings, [scheme.outline, for (var i = 0; i < 6; i++) scheme.outlineVariant]);
      expect(find.text('No finished exercise yet this week. '
          'Counted up to yesterday.'), findsOneWidget);
    });

    testWidgets('a week nobody has looked at has no count to give',
        (tester) async {
      await pump(tester, reportOf(), freshness: checkedOn(saturday));

      expect(find.text('Not checked yet this week.'), findsOneWidget);
      expect(screenText(tester), isNot(contains('yet this week. ')));
      expect(find.bySemanticsLabel('Not checked yet this week.'),
          findsAtLeastNWidgets(1));
    });

    testWidgets('an aim is not out of reach on days nobody looked at',
        (tester) async {
      final week = weekOf(practised: 0, elapsed: 5);
      await pump(
        tester,
        reportOf(),
        week: week,
        goal: GoalProgress(
            goal: const PracticeGoal(5),
            week: week.week,
            daysPractised: 0,
            daysElapsed: 5),
        freshness: checkedOn(DateTime(2026, 8, 24, 21)),
      );

      final text = screenText(tester);
      expect(text, contains('0 of 5 days'));
      expect(text, isNot(contains('cannot reach')));
      expect(text, contains('Counted up to'));
    });
  });

  testWidgets('practice that could not be read is said, not left out',
      (tester) async {
    await pump(
      tester,
      reportOf(unseen: true),
      freshness: SyncFreshness.observed(
          newest: reference, reference: reference, unread: true),
    );

    expect(
        find.text('StudyGo sent something this app could not read. '
            'Some practice may be missing.'),
        findsOneWidget);
    expect(find.textContaining('such as a word list'), findsNothing,
        reason: 'the practice StudyGo counted may be what could not be read');
  });

  group('StudyGo could not be reached', () {
    SyncFreshness unreachable({SignInStanding signIn = const SignInFine()}) =>
        SyncFreshness.observed(
          newest: reference.subtract(const Duration(hours: 2)),
          reference: reference,
          incomplete: true,
          unreachable: true,
          signIn: signIn,
        );

    testWidgets('is said on the strip, with a way to try again',
        (tester) async {
      var synced = false;
      await pump(tester, reportOf(),
          freshness: unreachable(), onSync: () async => synced = true);

      expect(
          find.text('Could not reach StudyGo. Check the internet connection, '
              'or try again later.'),
          findsOneWidget);
      expect(find.textContaining('did not get everything'), findsNothing,
          reason: 'the strip has said why');
      await tester.tap(find.widgetWithText(TextButton, 'Try again'));
      await tester.pumpAndSettle();
      expect(synced, isTrue);
    });

    testWidgets('outranks a sign-in that still works, not one that does not',
        (tester) async {
      await pump(tester, reportOf(),
          freshness: unreachable(signIn: const SignInRunsOut(2)));
      expect(find.textContaining('Could not reach'), findsOneWidget);
      expect(find.textContaining('runs out'), findsNothing);

      await pump(tester, reportOf(),
          freshness: unreachable(signIn: const SignInExpired()));
      expect(find.textContaining('Could not reach'), findsNothing);
      expect(find.textContaining('sign-in has expired'), findsOneWidget);
    });
  });

  group('practice StudyGo counted and this app cannot see', () {
    const line = 'StudyGo did count practice this week that this app cannot '
        'see, such as a word list.';

    testWidgets('is said under an empty day', (tester) async {
      await pump(tester, reportOf(unseen: true));

      expect(find.text('No finished exercise today'), findsOneWidget);
      expect(find.text(line), findsOneWidget);
    });

    testWidgets('is not said when there is none', (tester) async {
      await pump(tester, reportOf());

      expect(find.text(line), findsNothing);
    });

    testWidgets('is not said on a day with practice to show', (tester) async {
      await pump(
        tester,
        reportOf(
          unseen: true,
          summary: summaryFor(today,
              attempts: 1, time: const Duration(minutes: 18), questions: 24),
        ),
      );

      expect(find.text(line), findsNothing);
    });

    testWidgets('is not said while the last sync is known to be unfinished',
        (tester) async {
      // The profile is the first thing a sync stores and the exercises are the
      // last, so the practice StudyGo counted may be one still to be fetched.
      await pump(
        tester,
        reportOf(unseen: true),
        freshness: SyncFreshness.observed(
          newest: reference,
          reference: reference,
          incomplete: true,
        ),
      );

      expect(find.text('No finished exercise today'), findsOneWidget);
      expect(find.text(line), findsNothing);
    });

    testWidgets('is not said about another day than today', (tester) async {
      // "This week" is the week the screen is read in, not the one on it.
      await pump(tester, reportOf(bucket: today.addDays(-8), unseen: true));

      expect(find.text(line), findsNothing);
    });
  });

  group('streaks', () {
    const explanation = 'StudyGo counts weeks with any practice, including '
        'kinds this app cannot see, such as word lists. '
        'This app counts days in a row with a finished exercise.';

    testWidgets("StudyGo's count is weeks and this app's is days", (
      tester,
    ) async {
      // Read as days until 2026-12-22. Eighteen consecutive weeks in the real
      // store went up by exactly one each, with practice on several days in
      // most of them.
      await pump(tester, reportOf(streak: streakStatus(ours: 3, theirs: 13)));

      expect(find.text('13 weeks'), findsOneWidget);
      expect(find.text('3 days in the exercises this app can see'), findsOneWidget);
      expect(find.text('13 days'), findsNothing);
    });

    testWidgets('one week is named in the singular', (tester) async {
      await pump(tester, reportOf(streak: streakStatus(ours: 3, theirs: 1)));

      expect(find.text('1 week'), findsOneWidget);
    });

    // Neither number bounds the other, so no comparison of the two decides
    // what the explanation says.
    for (final (ours, theirs) in [(3, 13), (3, 1), (3, 3), (0, 0), (3, null)]) {
      testWidgets('the explanation is the units, with $ours against $theirs', (
        tester,
      ) async {
        await pump(
            tester, reportOf(streak: streakStatus(ours: ours, theirs: theirs)));

        await tester.tap(find.byTooltip('Why the two numbers differ'));
        await tester.pumpAndSettle();

        expect(find.text(explanation), findsOneWidget);
      });
    }

    testWidgets('no run on either side is said in words, not as a zero', (
      tester,
    ) async {
      await pump(tester, reportOf(streak: streakStatus(ours: 0, theirs: 0)));

      expect(find.text('No streak'), findsOneWidget);
      expect(find.text('No run in the exercises this app can see'), findsOneWidget);
    });

    testWidgets('an unsynced StudyGo count leaves the headline empty rather '
        'than promoting ours', (tester) async {
      await pump(tester, reportOf(streak: streakStatus(ours: 3)));

      expect(find.text('Not synced'), findsOneWidget);
      expect(find.text('3 days in the exercises this app can see'), findsOneWidget);
      // Ours must not slide into the slot the parent reads as StudyGo's.
      expect(find.text('3 days'), findsNothing);
    });

    testWidgets("dates StudyGo's count so a stale 13 is not read as today's", (
      tester,
    ) async {
      await pump(
        tester,
        reportOf(
          streak: streakStatus(
            ours: 3,
            theirs: 13,
            observedAt: reference.subtract(const Duration(days: 2)),
          ),
        ),
      );

      expect(find.text("StudyGo's count, as of 2 days ago."), findsOneWidget);
    });

    testWidgets('a week with nothing counted yet is not called a lapse', (
      tester,
    ) async {
      // How every week starts: the count of the weeks before it stands, and
      // `is_active` turns true with the first practice.
      await pump(
        tester,
        reportOf(streak: streakStatus(ours: 0, theirs: 13, active: false)),
      );

      expect(find.text('13 weeks'), findsOneWidget);
      expect(
        find.text(
          'At that moment StudyGo had counted no practice for the week yet.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('lapsed'), findsNothing);
    });
  });

  group('last synced', () {
    testWidgets('shows the age of the newest observation', (tester) async {
      await pump(
        tester,
        reportOf(),
        freshness: SyncFreshness.observed(
          newest: reference.subtract(const Duration(minutes: 12)),
          reference: reference,
        ),
      );

      expect(find.text('Synced 12 minutes ago.'), findsOneWidget);
    });

    testWidgets('a fresh store carries no warning', (tester) async {
      await pump(
        tester,
        reportOf(),
        freshness: SyncFreshness.observed(
          newest: reference.subtract(const Duration(hours: 2)),
          reference: reference,
        ),
      );

      expect(find.text('Synced 2 hours ago.'), findsOneWidget);
      expect(find.textContaining('is not on this screen'), findsNothing);
    });

    testWidgets('a stale store says its numbers may be behind', (tester) async {
      await pump(
        tester,
        reportOf(
          summary: summaryFor(
            today,
            attempts: 2,
            time: const Duration(minutes: 12),
            questions: 15,
          ),
        ),
        freshness: SyncFreshness.observed(
          newest: reference.subtract(const Duration(hours: 19)),
          reference: reference,
        ),
      );

      expect(find.text('Synced 19 hours ago.'), findsOneWidget);
      expect(
        find.text('Anything practised since then is not on this screen.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextButton, 'Sync now'), findsNothing,
          reason: 'no sync to offer without one wired');
    });

    testWidgets('a sign-in that runs out soon is a notice, not a fault', (
      tester,
    ) async {
      await pump(
        tester,
        reportOf(),
        freshness: SyncFreshness.observed(
          newest: reference.subtract(const Duration(minutes: 5)),
          reference: reference,
          signIn: const SignInRunsOut(3),
        ),
      );
      final scheme = ThemeData(useMaterial3: true).colorScheme;
      final notice = tester.widget<Text>(find.textContaining('runs out'));
      expect(notice.style?.color, scheme.onSecondaryContainer);
    });

    testWidgets('the headline stops growing at one and a half times', (
      tester,
    ) async {
      // At 2x a 36sp headline took three lines of a phone's first screen.
      await tester.pumpWidget(localisedApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: DashboardHeader(
                report: reportOf(),
                freshness: SyncFreshness.observed(
                  newest: reference.subtract(const Duration(minutes: 5)),
                  reference: reference,
                ),
                week: weekOf(practised: 0, elapsed: 2),
              ),
            ),
          ),
        ),
      ));
      final headline = tester.renderObject<RenderParagraph>(
          find.text('No finished exercise today'));
      expect(headline.textScaler.scale(10), 15);
    });

    testWidgets("today's letter is set apart in the week strip", (
      tester,
    ) async {
      await pump(tester, reportOf(), week: weekOf(practised: 0, elapsed: 2));
      // Tuesday: one of the two T's, and the only bold letter.
      final bold = tester
          .widgetList<Text>(find.byType(Text))
          .where((t) => t.style?.fontWeight == FontWeight.w700)
          .map((t) => t.data)
          .toList();
      expect(bold, ['T']);
    });

    testWidgets('a stale store offers the sync it says is missing', (
      tester,
    ) async {
      // After signing in again, this strip replaced the expired one with
      // nothing to press beside it.
      var synced = false;
      await pump(
        tester,
        reportOf(),
        freshness: SyncFreshness.observed(
          newest: reference.subtract(const Duration(hours: 19)),
          reference: reference,
        ),
        onSync: () async => synced = true,
      );

      await tester.tap(find.widgetWithText(TextButton, 'Sync now'));
      await tester.pumpAndSettle();
      expect(synced, isTrue);
    });

    testWidgets('never synced says so rather than showing an age', (
      tester,
    ) async {
      await pump(
        tester,
        reportOf(noRecord: true),
        freshness: const SyncFreshness.never(),
      );

      expect(find.text('Never synced.'), findsOneWidget);
      expect(find.textContaining('Synced '), findsNothing);
    });

    testWidgets('an expired session names the fix', (tester) async {
      await pump(
        tester,
        reportOf(),
        freshness: SyncFreshness.observed(
          newest: reference.subtract(const Duration(minutes: 30)),
          reference: reference,
          incomplete: true,
          signIn: const SignInExpired(),
        ),
      );

      expect(
        find.text('The StudyGo sign-in has expired. Sign in again to sync.'),
        findsOneWidget,
      );
      // SyncReport sets both flags on a 401; saying the run was incomplete
      // underneath the reason it was incomplete adds no information.
      expect(find.textContaining('did not get everything'), findsNothing);
    });

    testWidgets('an expired session on a first run still explains the empty '
        'store', (tester) async {
      await pump(
        tester,
        reportOf(noRecord: true),
        freshness: const SyncFreshness.never(
          incomplete: true,
          signIn: SignInExpired(),
        ),
      );

      expect(find.text('Nothing on record yet'), findsOneWidget);
      expect(find.text('Never synced.'), findsOneWidget);
      expect(
        find.text('The StudyGo sign-in has expired. Sign in again to sync.'),
        findsOneWidget,
      );
    });

    testWidgets('an incomplete run says the numbers may be low', (
      tester,
    ) async {
      await pump(
        tester,
        reportOf(),
        freshness: SyncFreshness.observed(
          newest: reference.subtract(const Duration(minutes: 30)),
          reference: reference,
          incomplete: true,
        ),
      );

      expect(
        find.text(
          'The last sync did not get everything, so these numbers may be low.',
        ),
        findsOneWidget,
      );
    });
  });

  group('tone', () {
    testWidgets('a good day is reported, not celebrated', (tester) async {
      await pump(
        tester,
        reportOf(
          summary: summaryFor(
            today,
            attempts: 5,
            time: const Duration(minutes: 42),
            questions: 60,
            correct: 57,
          ),
          streak: streakStatus(ours: 12, theirs: 12, lastPractised: today),
        ),
      );

      // This is the parent's view. It has no opinion about the news it is
      // carrying, and the absence of an exclamation mark is the cheapest
      // check that stays true as the copy changes. The emptiness guard keeps
      // the loop from passing by finding nothing to look at.
      expect(paintedStrings(tester), isNotEmpty);
      for (final line in paintedStrings(tester)) {
        expect(line, isNot(contains('!')), reason: 'header must not exclaim');
      }
      expect(find.text('Practised today'), findsOneWidget);
    });

    testWidgets('a bad day is reported in the same shape as a good one', (
      tester,
    ) async {
      await pump(tester, reportOf());

      expect(paintedStrings(tester), isNotEmpty);
      for (final line in paintedStrings(tester)) {
        expect(line, isNot(contains('!')));
      }
      expect(find.text('No finished exercise today'), findsOneWidget);
    });
  });

  group('SyncFreshness', () {
    test('ages an observation against the report reference, not the clock', () {
      final freshness = SyncFreshness.observed(
        newest: reference.subtract(const Duration(hours: 3)),
        reference: reference,
      );

      expect(freshness.age, const Duration(hours: 3));
      expect(freshness.neverSynced, isFalse);
      expect(freshness.isStale, isFalse);
    });

    test('compares instants rather than fields, so the utc flag cannot flip '
        'the answer', () {
      // observedAt arrives UTC from the parser and local from drift. The two
      // instants below are the same moment written two ways.
      final local = reference.toLocal().subtract(const Duration(hours: 1));
      final freshness = SyncFreshness.observed(
        newest: local,
        reference: reference,
      );

      expect(freshness.age, const Duration(hours: 1));
    });

    test('is stale at exactly the threshold', () {
      expect(
        SyncFreshness.observed(
          newest: reference.subtract(syncStaleAfter),
          reference: reference,
        ).isStale,
        isTrue,
      );
      expect(
        SyncFreshness.observed(
          newest: reference.subtract(
            syncStaleAfter - const Duration(seconds: 1),
          ),
          reference: reference,
        ).isStale,
        isFalse,
      );
    });

    test('has no age when nothing has been observed', () {
      const freshness = SyncFreshness.never();

      expect(freshness.age, isNull);
      expect(freshness.newestObservation, isNull);
      expect(freshness.neverSynced, isTrue);
      // An unknown age is not a stale one: "never synced" gets its own
      // sentence rather than borrowing the staleness warning.
      expect(freshness.isStale, isFalse);
    });
  });

  group('the weekly aim', () {
    GoalProgress progress({
      int target = 4,
      int practised = 2,
      int elapsed = 2,
    }) =>
        GoalProgress(
          goal: PracticeGoal(target),
          week: IsoWeek.containing(today),
          daysPractised: practised,
          daysElapsed: elapsed,
        );

    testWidgets('no aim still shows the week, and does not ask for one',
        (tester) async {
      // The strip is an observation and renders either way; only the target
      // is absent. What must not appear is an invitation to set one — a
      // standing "no aim set, tap here" is where an app of this kind starts
      // nagging, and the way in is the app-bar control. See PracticeGoal.
      await pump(tester, reportOf(), week: weekOf(practised: 2));
      final text = screenText(tester);
      expect(text, contains('THIS WEEK'));
      expect(text, contains('Practised on 2 days so far.'));
      expect(text.toLowerCase(), isNot(contains('aim')));
      expect(text.toLowerCase(), isNot(contains('set a goal')));
      // No fraction, because there is no denominator anybody chose.
      expect(text, isNot(contains(' of ')));
    });

    testWidgets('a week with nothing in it says so without scolding',
        (tester) async {
      await pump(tester, reportOf(), week: weekOf());
      final text = screenText(tester);
      expect(text, contains('No finished exercise yet this week.'));
      for (final scold in ['should', 'failed', 'behind', 'only']) {
        expect(text.toLowerCase(), isNot(contains(scold)));
      }
    });

    testWidgets('an aim gives both numbers and names the unit',
        (tester) async {
      await pump(tester, reportOf(), goal: progress());
      expect(find.text('2 of 4 days'), findsOneWidget);
      expect(
        screenText(tester),
        contains('Days this week with a finished exercise'),
      );
    });

    testWidgets('it says how many days are left to act in', (tester) async {
      // The point of the feature: a parent who learns on Tuesday can do
      // something, one who learns the following Monday cannot.
      await pump(tester, reportOf(), goal: progress());
      expect(screenText(tester), contains('5 days left'));
    });

    testWidgets('an aim already out of reach says so as arithmetic',
        (tester) async {
      await pump(tester, reportOf(),
          goal: progress(target: 7, practised: 0, elapsed: 3));
      expect(screenText(tester), contains('which cannot reach 7'));
    });

    testWidgets('a met aim is not congratulated', (tester) async {
      // The line reads the same either way. A goal is where a progress app
      // reaches for a colour that turns green, and this one does not.
      await pump(tester, reportOf(), goal: progress(target: 2, practised: 2));
      final text = screenText(tester).toLowerCase();
      expect(text, contains('2 of 2 days'));
      for (final praise in ['well done', 'great', 'nice', 'congrat', '🎉']) {
        expect(text, isNot(contains(praise)));
      }
    });

    group('the seven marks', () {
      /// The decoration of each mark in the strip, Monday first.
      ///
      /// Read off the rendered widgets rather than asserted as a golden: a
      /// golden records that the pixels did not change, where this records
      /// *why* they are what they are. The three states are the point of the
      /// widget and a screenshot cannot say which one it is looking at.
      List<BoxDecoration> marks(WidgetTester tester) => tester
          .widgetList<Container>(find.descendant(
            of: find.byType(Row),
            matching: find.byType(Container),
          ))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.shape == BoxShape.circle)
          .toList();

      testWidgets('there are seven of them, whatever day it is',
          (tester) async {
        await pump(tester, reportOf(), week: weekOf(practised: 1, elapsed: 1));
        expect(marks(tester), hasLength(7));
      });

      testWidgets('a practised day is filled and an empty one is not',
          (tester) async {
        // Two practised days from Monday, on a Wednesday.
        await pump(tester, reportOf(), week: weekOf(practised: 2, elapsed: 3));
        final row = marks(tester);

        expect(row[0].color, isNotNull, reason: 'Monday was practised');
        expect(row[0].border, isNull, reason: 'a filled disc has no ring');
        expect(row[1].color, isNotNull, reason: 'Tuesday was practised');

        expect(row[2].color, Colors.transparent,
            reason: 'Wednesday happened without practice');
        expect(row[2].border, isNotNull, reason: 'an empty day is a ring');
      });

      testWidgets('a day still to come is drawn fainter than one that passed',
          (tester) async {
        // The distinction the type carries `through` for. On a Wednesday the
        // last four marks are not four failures, and if they were drawn the
        // same as Wednesday's they would read as exactly that.
        await pump(tester, reportOf(), week: weekOf(practised: 0, elapsed: 3));
        final row = marks(tester);

        final passed = (row[2].border! as Border).top.color;
        final future = (row[3].border! as Border).top.color;
        expect(passed, isNot(future),
            reason: 'a skipped day and a day that has not arrived must not '
                'look identical');
      });

      testWidgets('no mark carries a colour that means good or bad',
          (tester) async {
        // The tone rule, as a test rather than a comment. Every colour on the
        // row has to come from the neutral end of the scheme — nothing here
        // may resolve to error, primary, or any of the subject hues.
        await pump(tester, reportOf(), week: weekOf(practised: 3, elapsed: 5));
        final scheme = ThemeData(useMaterial3: true).colorScheme;
        final neutral = {
          scheme.onSurface,
          scheme.outline,
          scheme.outlineVariant,
          Colors.transparent,
        };

        // A loop over zero marks passes every assertion in it, and a header
        // that drew nothing has zero marks.
        expect(marks(tester), hasLength(7));
        for (final mark in marks(tester)) {
          final used = [
            if (mark.color != null) mark.color!,
            if (mark.border != null) (mark.border! as Border).top.color,
          ];
          for (final colour in used) {
            expect(neutral, contains(colour),
                reason: '$colour is not one of the neutral roles');
          }
        }
      });

      testWidgets('the row is one label for a screen reader, not seven',
          (tester) async {
        final handle = tester.ensureSemantics();
        await pump(tester, reportOf(), week: weekOf(practised: 2, elapsed: 3));

        expect(
          find.bySemanticsLabel('Practised this week on Monday and Tuesday.'),
          findsOneWidget,
        );
        // The letters must not also be read out, or the label is delivered
        // twice in two different forms.
        expect(find.bySemanticsLabel('M'), findsNothing);
        handle.dispose();
      });

      testWidgets('a day not yet reached is not read out as unpractised',
          (tester) async {
        final handle = tester.ensureSemantics();
        await pump(tester, reportOf(), week: weekOf(practised: 1, elapsed: 2));
        expect(find.bySemanticsLabel('Practised this week on Monday.'),
            findsOneWidget);
        handle.dispose();
      });
    });

    testWidgets('a missed aim is not admonished either', (tester) async {
      await pump(tester, reportOf(),
          goal: progress(target: 7, practised: 0, elapsed: 7));
      final text = screenText(tester).toLowerCase();
      for (final scold in ['should', 'failed', 'missed', 'only', 'behind']) {
        expectDrawn(tester, 'THIS WEEK');
        expect(text, isNot(contains(scold)));
      }
    });
  });

  group('PC time', () {
    // The bar is 20 questions a day at no less than eight seconds each, and
    // until this line existed it was invisible: PC time appeared or it did
    // not, and nobody on either side of the screen could see how close the
    // day had come. These tests are mostly about what the line does *not*
    // claim.

    testWidgets('no Nestwatch, no line', (tester) async {
      await pump(tester, reportOf(summary: summaryFor(today, attempts: 2, time: const Duration(minutes: 9), questions: 12, correct: 6)));

      expectDrawn(tester, 'STREAK');

      expect(screenText(tester).toLowerCase(), isNot(contains('pc time')));
    });

    testWidgets('short of the bar, it says how short', (tester) async {
      await pump(
        tester,
        reportOf(summary: summaryFor(today, attempts: 2, time: const Duration(minutes: 9), questions: 12, correct: 6)),
        earned: const EarnedProgress(
            honestQuestions: 12, honestMinutes: 0, required: 20),
        questionsToday: 12,
      );

      expect(find.textContaining('12 of 20 questions towards PC time'),
          findsOneWidget);
      // Nothing was rejected, so nothing to explain.
      expect(screenText(tester), isNot(contains('too fast')));
    });

    testWidgets('questions the pace floor rejected are accounted for',
        (tester) async {
      // The case the goldens cannot reach and the one that makes the line
      // readable. Thirty questions on the day, twelve of them slow enough to
      // count: without the second sentence the header says "12" while the
      // panel below says "30", and a parent has no way to reconcile them.
      await pump(
        tester,
        reportOf(summary: summaryFor(today, attempts: 2, time: const Duration(minutes: 9), questions: 30, correct: 15)),
        earned: const EarnedProgress(
            honestQuestions: 12, honestMinutes: 0, required: 20),
        questionsToday: 30,
      );

      expect(find.textContaining('12 of 20 questions towards PC time'),
          findsOneWidget);
      expect(find.textContaining('18 went too fast to count'), findsOneWidget);
    });


    testWidgets('when the PC has said what it grants, the line says so',
        (tester) async {
      await pump(
        tester,
        reportOf(summary: summaryFor(today, attempts: 2,
            time: const Duration(minutes: 9), questions: 12, correct: 6)),
        earned: const EarnedProgress(
            honestQuestions: 12, honestMinutes: 0, required: 20),
        questionsToday: 12,
        rewardMinutes: 25,
      );

      expect(find.textContaining('12 of 20 questions towards 25 minutes'),
          findsOneWidget);
    });

    testWidgets('when it has not, the sentence loses the reward rather than '
        'guessing one', (tester) async {
      // The rule this app has broken once already: it read a local
      // `earnMinutes` that nothing ever set and announced thirty minutes
      // whatever was granted. The reward is the PC's number, and silence about
      // it is honest where a default is not.
      await pump(
        tester,
        reportOf(summary: summaryFor(today, attempts: 2,
            time: const Duration(minutes: 9), questions: 12, correct: 6)),
        earned: const EarnedProgress(
            honestQuestions: 12, honestMinutes: 0, required: 20),
        questionsToday: 12,
      );

      final text = screenText(tester);
      expect(text, contains('12 of 20 questions towards PC time'));
      expect(text, isNot(contains('minutes of PC time')));
    });

    testWidgets('cleared, it says enough practice — not time added',
        (tester) async {
      // The distinction the whole line rests on. This widget knows what was
      // practised and knows nothing about what the PC said; a grant can still
      // be refused, or never reach it. Promising minutes here would be a
      // claim made by the wrong layer.
      await pump(
        tester,
        reportOf(summary: summaryFor(today, attempts: 2, time: const Duration(minutes: 9), questions: 24, correct: 12)),
        earned: const EarnedProgress(
            honestQuestions: 24, honestMinutes: 0, required: 20),
        questionsToday: 24,
      );

      final text = screenText(tester);
      expect(text, contains('Enough practice for PC time today.'));
      expect(text, isNot(contains('minutes of PC time')));
      expect(text, isNot(contains('24 of 20')));
    });

    testWidgets('a PC that has not been told is named, once there is something '
        'to tell it', (tester) async {
      EarnedProgress after(int questions) => EarnedProgress(
          honestQuestions: questions, honestMinutes: 9, required: 20);

      await pump(tester, reportOf(), earned: after(20), pcUnreached: true);
      expect(
          find.text('Enough practice for PC time today. '
              'The PC has not been reached yet.'),
          findsOneWidget);

      await pump(tester, reportOf(), earned: after(19), pcUnreached: true);
      expect(find.textContaining('has not been reached'), findsNothing);
    });

    testWidgets('clearing the bar is not congratulated', (tester) async {
      // Same rule as the weekly aim above it: this reports, it does not
      // cheer, and a child who reads over a shoulder should not find the app
      // grading him.
      await pump(
        tester,
        reportOf(summary: summaryFor(today, attempts: 2, time: const Duration(minutes: 9), questions: 24, correct: 12)),
        earned: const EarnedProgress(
            honestQuestions: 24, honestMinutes: 0, required: 20),
        questionsToday: 24,
      );

      final text = screenText(tester).toLowerCase();
      for (final cheer in [
        'well done',
        'great',
        'nice',
        'congrat',
        'unlocked',
        'earned!',
      ]) {
        expectDrawn(tester, 'Enough practice for PC time today');
        expect(text, isNot(contains(cheer)));
      }
    });
  });

  group('a caveat that has to be read first', () {
    // **This file said one thing and did another.** Its own doc, at the top:
    // "Staleness is a headline, not a footnote." Its own layout: `_LastSynced`
    // placed "outside the panel and quieter than everything in it".
    //
    // Both sentences are right about different things — the *age* of the data
    // qualifies the screen and can stay quiet underneath — but a store nobody
    // has refreshed in twelve hours means the figures may be wrong, and a
    // caveat read after the number it invalidates has already failed. The
    // realistic session is a parent opening this after five days: they get
    // "No finished exercise today" in the largest type on the screen, and the line
    // saying it is five days old sits below the card.
    //
    // Asserting geometry rather than presence. The warning was always there;
    // where it sat was the whole defect, so `findsOneWidget` would have
    // passed against the version this replaces.

    SyncFreshness staleBy(Duration age) => SyncFreshness.observed(
          newest: reference.subtract(age),
          reference: reference,
        );

    double yOf(WidgetTester tester, Finder finder) =>
        tester.getTopLeft(finder.first).dy;

    testWidgets('a stale store is said above the numbers it invalidates',
        (tester) async {
      await pump(tester, reportOf(),
          freshness: staleBy(const Duration(days: 5)));

      final warning = find.textContaining('not on this screen');
      expect(warning, findsOneWidget);
      expect(
        yOf(tester, warning),
        lessThan(yOf(tester, find.byType(Card).first)),
        reason: 'the caveat must precede the panel it qualifies',
      );
    });

    testWidgets('an expired session outranks the numbers too', (tester) async {
      await pump(
        tester,
        reportOf(),
        freshness: SyncFreshness.observed(
          newest: reference.subtract(const Duration(hours: 1)),
          reference: reference,
          signIn: const SignInExpired(),
        ),
      );

      final warning = find.textContaining('sign-in has expired');
      expect(warning, findsOneWidget);
      expect(yOf(tester, warning),
          lessThan(yOf(tester, find.byType(Card).first)));
    });

    testWidgets('a fresh store interrupts with nothing at all', (tester) async {
      // The control. Without it the two above would be satisfied by a banner
      // that is permanently up — which says nothing when it is up, the same
      // failure the session-expiry tests guard against elsewhere.
      await pump(tester, reportOf(),
          freshness: staleBy(const Duration(minutes: 5)));

      expectDrawn(tester, 'STREAK');

      expect(find.textContaining('not on this screen'), findsNothing);
      expect(find.textContaining('sign-in has expired'), findsNothing);
    });

    testWidgets('the age itself stays a footnote', (tester) async {
      // The other half of the split: promoting staleness must not drag the
      // ordinary "synced 5 minutes ago" line up with it. That one qualifies
      // without alarming, and belongs where it was.
      await pump(tester, reportOf(),
          freshness: staleBy(const Duration(minutes: 5)));

      final age = find.textContaining('Synced');
      expect(age, findsOneWidget);
      expect(yOf(tester, age),
          greaterThan(yOf(tester, find.byType(Card).first)));
    });
  });


  group("today's drill-down", () {
    // In the header, where a phone shows it on opening. On the period card
    // alone it sat under the fold of the screen it describes.
    testWidgets('is offered when there was practice, and opens it',
        (tester) async {
      final opened = <CalendarDay>[];
      await pump(
        tester,
        reportOf(
            summary: summaryFor(today,
                attempts: 2, time: const Duration(minutes: 9), questions: 10,
                correct: 8)),
        onSeeDay: opened.add,
      );

      await tester.tap(find.textContaining('What he practised'));
      expect(opened, [today]);
    });

    testWidgets('is not offered on a day with nothing to open',
        (tester) async {
      await pump(tester, reportOf(summary: summaryFor(today)),
          onSeeDay: (_) {});
      expect(find.textContaining('What he practised'), findsNothing);
    });

    testWidgets('on an empty day, the last one with practice is a tap away',
        (tester) async {
      // Five presses on the arrow back, for a day the header had just named.
      final opened = <CalendarDay>[];
      final last = today.addDays(-3);
      await pump(
        tester,
        reportOf(streak: streakStatus(lastPractised: last)),
        onSeeDay: opened.add,
      );
      await tester.tap(find.textContaining('Last practised'));
      expect(opened, [last]);

      await pump(
        tester,
        reportOf(streak: streakStatus(lastPractised: last)),
        freshness: SyncFreshness.observed(
            newest: DateTime(2026, 8, 24, 21), reference: reference),
        onSeeDay: opened.add,
      );
      await tester.tap(find.textContaining('Last practice on record'));
      expect(opened, [last, last]);
    });
  });
}
