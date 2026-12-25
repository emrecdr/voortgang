@Tags(['preview'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/focus.dart';
import 'package:voortgang/dashboard/theme.dart';
import 'package:voortgang/dashboard/header.dart';
import 'package:voortgang/dashboard/practice_detail_screen.dart';
import 'package:voortgang/dashboard/questions_screen.dart';
import 'package:voortgang/dashboard/trends.dart';
import 'package:voortgang/dashboard/volume.dart';
import 'package:voortgang/metrics/goal.dart';
import 'package:voortgang/nestwatch/earned.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/metrics/practice_detail.dart';

import '../support/fixture_events.dart';
import '../support/real_fonts.dart';
import '../support/localised.dart';

/// Renders the dashboard to PNGs so its layout can actually be looked at.
///
/// Not part of the suite. Screen-scraping the developer's desktop would
/// capture whatever else is on it and would not be reproducible; this builds
/// the same widgets from the scrubbed fixtures at fixed sizes, so what comes
/// out is deterministic and contains nobody's real data.
///
///   flutter test test/ui_preview/preview_test.dart --update-goldens

void main() {
  setUpAll(loadRealFonts);

  final observedAt = DateTime.utc(2026, 8, 25, 12);
  const engine = MetricsEngine(TimeBuckets(FixedOffsetZone(Duration(hours: 2))));


  Future<void> shoot(
    WidgetTester tester,
    String name,
    Size size,
    Widget child, {
    ThemeData? theme,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(localisedApp(
      locale: locale,
      theme: theme ?? AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/$name.png'),
    );
  }

  /// A shot of a whole screen rather than of a column of panels.
  ///
  /// [shoot] wraps its child in a Scaffold inside a scroll view, which is
  /// right for the dashboard's panels and wrong for anything that brings its
  /// own Scaffold and its own ListView — nesting those gives the inner list
  /// unbounded height.
  Future<void> shootScreen(
    WidgetTester tester,
    String name,
    Size size,
    Widget screen, {
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      localisedApp(theme: theme ?? AppTheme.light(), home: screen),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/$name.png'),
    );
  }

  /// The drill-down, built from the same fixtures as everything else.
  ///
  /// Worth a shot of its own because it is the screen with the most text per
  /// row, and because the defect it shipped with — a time column too narrow
  /// for the string in it, wrapping "09:14" onto two lines — raised no
  /// exception and passed a widget test that only asked whether the text was
  /// present. An image would have shown it at a glance.
  Widget detailScreen() {
    final all = fixtureEvents(observedAt);
    final day = CalendarDay(2026, 8, 23);
    return PracticeDetailScreen(
      title: '23 Aug',
      sessions: engine.practiceBreakdown(all, from: day, to: day),
      buckets: const TimeBuckets(FixedOffsetZone(Duration(hours: 2))),
      referenceDay: day,
      oneDay: true,
      onAboutTopic: (_, _) {},
    );
  }

  testWidgets('practice detail', (tester) async {
    await shootScreen(
        tester, 'practice_detail', const Size(780, 1600), detailScreen());
  });

  testWidgets('practice detail, dark', (tester) async {
    await shootScreen(tester, 'practice_detail_dark', const Size(780, 1600),
        detailScreen(),
        theme: AppTheme.dark());
  });

  testWidgets('questions', (tester) async {
    // The third level down, and the one screen whose entire content is a
    // three-way distinction — right, wrong, skipped. Worth an image because
    // that distinction is carried by icon, colour and word together, and only
    // a rendering shows whether the three agree.
    final all = fixtureEvents(observedAt);
    final day = CalendarDay(2026, 8, 23);
    final session = engine.practiceBreakdown(all, from: day, to: day).single;
    await shootScreen(
      tester,
      'questions',
      const Size(780, 1200),
      QuestionsScreen(
        title: session.topicTitle!,
        runs: session.runs,
        buckets: const TimeBuckets(FixedOffsetZone(Duration(hours: 2))),
        referenceDay: day,
      ),
    );
  });

  testWidgets('questions, opened', (tester) async {
    // The collapsed shot proves the list; this proves what is behind it. A
    // golden of a shut disclosure says nothing about the content inside.
    final all = fixtureEvents(observedAt);
    final day = CalendarDay(2026, 8, 23);
    final session = engine.practiceBreakdown(all, from: day, to: day).single;

    tester.view.physicalSize = const Size(780, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(localisedApp(
      theme: AppTheme.light(),
      home: QuestionsScreen(
        title: session.topicTitle!,
        runs: session.runs,
        buckets: const TimeBuckets(FixedOffsetZone(Duration(hours: 2))),
        referenceDay: day,
      ),
    ));
    await tester.pumpAndSettle();
    for (final tap in find.text('Show his answer').evaluate().toList()) {
      await tester.tap(find.byWidget(tap.widget));
      await tester.pumpAndSettle();
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/questions_open.png'),
    );
  });

  /// A multiple-choice question, built here rather than captured.
  ///
  /// The one shot in this file that is not a real payload, and it says so.
  /// `test/fixtures/README.md` keeps the captures real on purpose — their job
  /// is to fail when StudyGo changes a response format, which a hand-written
  /// approximation cannot do — and every question in them happens to be
  /// open-ended with a single answer. So the four states an option row can be
  /// in (right or wrong, crossed with given or not) had never been rendered
  /// at all: they were asserted by widget tests and never looked at.
  ///
  /// This is a layer-6 rendering question rather than a payload question, so
  /// building the input is the right trade. Nothing here claims to be what
  /// StudyGo sends.
  ExerciseRun multipleChoiceRun() => ExerciseRun(
        exerciseId: 1,
        finishedAt: DateTime.utc(2026, 8, 23, 15, 59),
        questionsTotal: 2,
        questionsCorrect: 0,
        questionsIncorrect: 2,
        timeSpent: const Duration(minutes: 4),
        measuredTime: const Duration(minutes: 4),
        grade: null,
        targetGrade: null,
        questions: const [
          QuestionResult(
            questionId: 1,
            title: 'Kies de juiste antwoorden',
            wasCorrect: false,
            wasSkipped: false,
            body: '<p>Welke van deze figuren zijn <em>ruimtefiguren</em>?</p>',
            // Two ticked, one of them right: the case the parser used to join
            // into one string and the screen could never match.
            givenAnswers: ['balk', 'vierkant'],
            expectedAnswer: 'balk',
            options: [
              QuestionChoice(display: 'balk', isCorrect: true),
              QuestionChoice(display: 'kubus', isCorrect: true),
              QuestionChoice(display: 'vierkant', isCorrect: false),
              QuestionChoice(display: 'driehoek', isCorrect: false),
            ],
          ),
          QuestionResult(
            questionId: 2,
            title: 'Kies het juiste antwoord',
            wasCorrect: false,
            wasSkipped: true,
            body: '<p>Hoeveel ribben heeft een balk?</p>',
            givenAnswers: [],
            expectedAnswer: '12',
            options: [
              QuestionChoice(display: '8', isCorrect: false),
              QuestionChoice(display: '12', isCorrect: true),
            ],
          ),
        ],
      );

  testWidgets('questions, multiple choice', (tester) async {
    tester.view.physicalSize = const Size(780, 1400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(localisedApp(
      theme: AppTheme.light(),
      home: QuestionsScreen(
        title: 'Rechthoek en uitslag balk',
        runs: [multipleChoiceRun()],
        buckets: const TimeBuckets(FixedOffsetZone(Duration(hours: 2))),
        referenceDay: CalendarDay(2026, 8, 23),
      ),
    ));
    await tester.pumpAndSettle();
    // Opened, because a shut disclosure shows none of what this shot is for.
    for (final e in find.text('Show his answer').evaluate().toList()) {
      await tester.tap(find.byWidget(e.widget));
      await tester.pumpAndSettle();
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/questions_multiple_choice.png'),
    );
  });

  testWidgets('phone width, in Dutch', (tester) async {
    // The reason the app has a second language at all: StudyGo's own topic
    // and subject names are Dutch, and until now they sat under English
    // headings. This is the shot to look at when judging whether the Dutch
    // reads like something a person wrote.
    //
    // Only the strings that have been converted are Dutch; the rest fall back
    // to the template, which is what a partial translation is supposed to do.
    final all = fixtureEvents(observedAt);
    final daily = engine.dailyReport(all, observedAt,
        day: CalendarDay(2026, 8, 23));
    await shoot(tester, 'phone_dutch', const Size(780, 2400), Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DashboardHeader(
          onSignIn: () async {},
          onSync: () async {},
          onSeeDay: (_) {},
          report: daily,
          freshness: SyncFreshness.observed(
              newest: observedAt.subtract(const Duration(hours: 3)),
              reference: observedAt),
          week: engine.practiceWeek(all, observedAt),
          goal: engine.goalProgress(all, observedAt,
              goal: const PracticeGoal(4),
              week: engine.practiceWeek(all, observedAt)),
          // Shot with a Nestwatch linked, because the state worth looking at
          // is the one with the line in it. Derived from the same events as
          // everything else in the shot rather than hand-set, so the count
          // here and the "3 questions" above it cannot contradict each other
          // — an incoherent fixture is a picture of a screen the app cannot
          // produce. The too-fast sentence has no day in the captures that
          // triggers it and is covered in `header_test.dart`.
          earned: EarnedProgress.on(engine, all, CalendarDay(2026, 8, 23)),
          questionsToday: daily.summary.questionsAttempted,
          // Nestwatch's figure, as the pairing screen cached it. Shot with
          // one because the sentence that carries a reward is the richer of
          // the two and the one worth looking at.
          rewardMinutes: 30,
          pcUnreached: false,
        ),
        const SizedBox(height: 8),
        TrendsSection(
          report: daily,
          onPeriodChanged: (_) {},
          onSeeDetail: () {},
          onStep: (_) {},
        ),
        const SizedBox(height: 8),
        VolumeSection(
            weeks: engine.weeklySummaries(all),
            current: engine.buckets.weekOf(observedAt)),
        const SizedBox(height: 8),
        FocusPanel(
            standing: daily.standing,
            collapsible: true,
            onAboutTopic: (_, _) {},
            onSeeQuestions: (_, _) {},
            tests: fixtureTests(daily.standing.referenceDay),
            onTestDate: (_, _) {}),
      ],
    ), locale: const Locale('nl'));
  }, tags: 'preview');

  testWidgets('phone width', (tester) async {
    final all = fixtureEvents(observedAt);
    final daily = engine.dailyReport(all, observedAt,
        day: CalendarDay(2026, 8, 23));
    await shoot(tester, 'phone', const Size(780, 2400), Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DashboardHeader(
          onSignIn: () async {},
          onSync: () async {},
          onSeeDay: (_) {},
          report: daily,
          freshness: SyncFreshness.observed(
              newest: observedAt.subtract(const Duration(hours: 3)),
              reference: observedAt),
          // Shot with an aim set, because the state worth looking at is the
          // one with the row in it. Widget tests own the empty case; a
          // golden of a header that renders nothing proves nothing.
          //
          // The week is passed to both, as the dashboard does, so the goldens
          // show the strip and its count derived from one walk of the stream
          // rather than two that happen to agree.
          week: engine.practiceWeek(all, observedAt),
          goal: engine.goalProgress(all, observedAt,
              goal: const PracticeGoal(4),
              week: engine.practiceWeek(all, observedAt)),
          // Shot with a Nestwatch linked, because the state worth looking at
          // is the one with the line in it. Derived from the same events as
          // everything else in the shot rather than hand-set, so the count
          // here and the "3 questions" above it cannot contradict each other
          // — an incoherent fixture is a picture of a screen the app cannot
          // produce. The too-fast sentence has no day in the captures that
          // triggers it and is covered in `header_test.dart`.
          earned: EarnedProgress.on(engine, all, CalendarDay(2026, 8, 23)),
          questionsToday: daily.summary.questionsAttempted,
          // Nestwatch's figure, as the pairing screen cached it. Shot with
          // one because the sentence that carries a reward is the richer of
          // the two and the one worth looking at.
          rewardMinutes: 30,
          pcUnreached: false,
        ),
        const SizedBox(height: 8),
        TrendsSection(
            report: daily,
            onPeriodChanged: (_) {},
            onSeeDetail: () {},
            onStep: (_) {},
          ),
        const SizedBox(height: 8),
        VolumeSection(
            weeks: engine.weeklySummaries(all),
            current: engine.buckets.weekOf(observedAt)),
        const SizedBox(height: 8),
        FocusPanel(
            standing: daily.standing,
            collapsible: true,
            onAboutTopic: (_, _) {},
            onSeeQuestions: (_, _) {},
            tests: fixtureTests(daily.standing.referenceDay),
            onTestDate: (_, _) {}),
      ],
    ));
  });

  testWidgets('phone width, dark', (tester) async {
    // Dark mode was defined and never looked at. A theme that is only ever
    // rendered light is a theme with an untested half.
    final all = fixtureEvents(observedAt);
    final daily = engine.dailyReport(all, observedAt,
        day: CalendarDay(2026, 8, 23));
    await shoot(tester, 'phone_dark', const Size(780, 2400), Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DashboardHeader(
          onSignIn: () async {},
          onSync: () async {},
          onSeeDay: (_) {},
          report: daily,
          freshness: SyncFreshness.observed(
              newest: observedAt.subtract(const Duration(hours: 3)),
              reference: observedAt),
          // Shot with an aim set, because the state worth looking at is the
          // one with the row in it. Widget tests own the empty case; a
          // golden of a header that renders nothing proves nothing.
          //
          // The week is passed to both, as the dashboard does, so the goldens
          // show the strip and its count derived from one walk of the stream
          // rather than two that happen to agree.
          week: engine.practiceWeek(all, observedAt),
          goal: engine.goalProgress(all, observedAt,
              goal: const PracticeGoal(4),
              week: engine.practiceWeek(all, observedAt)),
          // Shot with a Nestwatch linked, because the state worth looking at
          // is the one with the line in it. Derived from the same events as
          // everything else in the shot rather than hand-set, so the count
          // here and the "3 questions" above it cannot contradict each other
          // — an incoherent fixture is a picture of a screen the app cannot
          // produce. The too-fast sentence has no day in the captures that
          // triggers it and is covered in `header_test.dart`.
          earned: EarnedProgress.on(engine, all, CalendarDay(2026, 8, 23)),
          questionsToday: daily.summary.questionsAttempted,
          // Nestwatch's figure, as the pairing screen cached it. Shot with
          // one because the sentence that carries a reward is the richer of
          // the two and the one worth looking at.
          rewardMinutes: 30,
          pcUnreached: false,
        ),
        const SizedBox(height: 8),
        TrendsSection(
            report: daily,
            onPeriodChanged: (_) {},
            onSeeDetail: () {},
            onStep: (_) {},
          ),
        const SizedBox(height: 8),
        VolumeSection(
            weeks: engine.weeklySummaries(all),
            current: engine.buckets.weekOf(observedAt)),
        const SizedBox(height: 8),
        FocusPanel(
            standing: daily.standing,
            collapsible: true,
            onAboutTopic: (_, _) {},
            onSeeQuestions: (_, _) {},
            tests: fixtureTests(daily.standing.referenceDay),
            onTestDate: (_, _) {}),
      ],
    ), theme: AppTheme.dark());
  });

  testWidgets('laptop width', (tester) async {
    final all = fixtureEvents(observedAt);
    final daily = engine.dailyReport(all, observedAt,
        day: CalendarDay(2026, 8, 23));
    await shoot(tester, 'laptop', const Size(2400, 1900), Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DashboardHeader(
          onSignIn: () async {},
          onSync: () async {},
          onSeeDay: (_) {},
          report: daily,
          freshness: SyncFreshness.observed(
              newest: observedAt.subtract(const Duration(hours: 3)),
              reference: observedAt),
          // Shot with an aim set, because the state worth looking at is the
          // one with the row in it. Widget tests own the empty case; a
          // golden of a header that renders nothing proves nothing.
          //
          // The week is passed to both, as the dashboard does, so the goldens
          // show the strip and its count derived from one walk of the stream
          // rather than two that happen to agree.
          week: engine.practiceWeek(all, observedAt),
          goal: engine.goalProgress(all, observedAt,
              goal: const PracticeGoal(4),
              week: engine.practiceWeek(all, observedAt)),
          // Shot with a Nestwatch linked, because the state worth looking at
          // is the one with the line in it. Derived from the same events as
          // everything else in the shot rather than hand-set, so the count
          // here and the "3 questions" above it cannot contradict each other
          // — an incoherent fixture is a picture of a screen the app cannot
          // produce. The too-fast sentence has no day in the captures that
          // triggers it and is covered in `header_test.dart`.
          earned: EarnedProgress.on(engine, all, CalendarDay(2026, 8, 23)),
          questionsToday: daily.summary.questionsAttempted,
          // Nestwatch's figure, as the pairing screen cached it. Shot with
          // one because the sentence that carries a reward is the richer of
          // the two and the one worth looking at.
          rewardMinutes: 30,
          pcUnreached: false,
        ),
        const SizedBox(height: 8),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: TrendsSection(
            report: daily,
            onPeriodChanged: (_) {},
            onSeeDetail: () {},
            onStep: (_) {},
          )),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    VolumeSection(
            weeks: engine.weeklySummaries(all),
            current: engine.buckets.weekOf(observedAt)),
                  ],
                ),
              ),
              Expanded(
                child: FocusPanel(
                    standing: daily.standing,
                    collapsible: false,
                    onAboutTopic: (_, _) {},
                    onSeeQuestions: (_, _) {},
                    tests: fixtureTests(daily.standing.referenceDay),
                    onTestDate: (_, _) {}),
              ),
            ],
          ),
        ),
      ],
    ));
  });
}
