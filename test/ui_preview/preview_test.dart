@Tags(['preview'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/api/endpoints.dart';
import 'package:studygo_tracker/dashboard/focus.dart';
import 'package:studygo_tracker/dashboard/theme.dart';
import 'package:studygo_tracker/dashboard/header.dart';
import 'package:studygo_tracker/dashboard/practice_detail_screen.dart';
import 'package:studygo_tracker/dashboard/questions_screen.dart';
import 'package:studygo_tracker/dashboard/trends.dart';
import 'package:studygo_tracker/metrics/metrics.dart';
import 'package:studygo_tracker/metrics/time_buckets.dart';
import 'package:studygo_tracker/parser/events.dart';
import 'package:studygo_tracker/metrics/practice_detail.dart';
import 'package:studygo_tracker/parser/parsers.dart';

/// Renders the dashboard to PNGs so its layout can actually be looked at.
///
/// Not part of the suite. Screen-scraping the developer's desktop would
/// capture whatever else is on it and would not be reproducible; this builds
/// the same widgets from the scrubbed fixtures at fixed sizes, so what comes
/// out is deterministic and contains nobody's real data.
///
///   flutter test test/ui_preview/preview_test.dart --update-goldens
/// Loads the SDK's own Roboto and the Material icon font.
///
/// Without this a widget test draws every glyph as a filled box, which is
/// enough to judge layout and useless for judging typography — the thing this
/// harness exists to look at.
Future<void> loadRealFonts() async {
  final root = File(Platform.resolvedExecutable).parent.parent.parent.path;
  const dirs = [
    '/Users/emrec/development/flutter/bin/cache/artifacts/material_fonts',
  ];
  for (final dir in dirs) {
    if (!Directory(dir).existsSync()) continue;
    for (final entry in {
      'Roboto': ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf'],
      'MaterialIcons': ['MaterialIcons-Regular.otf'],
    }.entries) {
      final loader = FontLoader(entry.key);
      var any = false;
      for (final name in entry.value) {
        final file = File('$dir/$name');
        if (!file.existsSync()) continue;
        any = true;
        loader.addFont(Future.value(
            ByteData.view(file.readAsBytesSync().buffer)));
      }
      if (any) await loader.load();
    }
    return;
  }
  // ignore: avoid_print
  print('PREVIEW|no font directory found, text will render as boxes ($root)');
}

void main() {
  setUpAll(loadRealFonts);

  final observedAt = DateTime.utc(2026, 8, 25, 12);
  const engine = MetricsEngine(TimeBuckets(FixedOffsetZone(Duration(hours: 2))));

  List<StudyGoEvent> events() {
    final out = <StudyGoEvent>[];
    for (final entry in {
      Endpoints.userData: 'get_user_data.json',
      Endpoints.itemsOverview: 'items_overview.json',
      Endpoints.scheduledLessons: 'scheduled_lessons.json',
      Endpoints.topic(1620): 'topic_detail.json',
      Endpoints.exerciseResults(409016402): 'exercise_results.json',
      Endpoints.exerciseQuestions(409016402): 'exercise_questions.json',
    }.entries) {
      final parser = Parsers.parserFor(entry.key)!;
      out.addAll(parser(
        File('test/fixtures/${entry.value}').readAsStringSync(),
        observedAt,
        endpoint: entry.key,
      ).events);
    }
    return out;
  }

  Future<void> shoot(
    WidgetTester tester,
    String name,
    Size size,
    Widget child, {
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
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
      MaterialApp(theme: theme ?? AppTheme.light(), home: screen),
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
    final all = events();
    final day = CalendarDay(2026, 8, 23);
    return PracticeDetailScreen(
      title: '23 Aug',
      sessions: engine.practiceBreakdown(all, from: day, to: day),
      buckets: const TimeBuckets(FixedOffsetZone(Duration(hours: 2))),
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
    final all = events();
    final day = CalendarDay(2026, 8, 23);
    final session = engine.practiceBreakdown(all, from: day, to: day).single;
    await shootScreen(
      tester,
      'questions',
      const Size(780, 1200),
      QuestionsScreen(
        title: session.topicTitle,
        runs: session.runs,
        buckets: const TimeBuckets(FixedOffsetZone(Duration(hours: 2))),
      ),
    );
  });

  testWidgets('questions, opened', (tester) async {
    // The collapsed shot proves the list; this proves what is behind it. A
    // golden of a shut disclosure says nothing about the content inside.
    final all = events();
    final day = CalendarDay(2026, 8, 23);
    final session = engine.practiceBreakdown(all, from: day, to: day).single;

    tester.view.physicalSize = const Size(780, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: QuestionsScreen(
        title: session.topicTitle,
        runs: session.runs,
        buckets: const TimeBuckets(FixedOffsetZone(Duration(hours: 2))),
      ),
    ));
    await tester.pumpAndSettle();
    for (final tap in find.text('Show the question').evaluate().toList()) {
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

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: QuestionsScreen(
        title: 'Rechthoek en uitslag balk',
        runs: [multipleChoiceRun()],
        buckets: const TimeBuckets(FixedOffsetZone(Duration(hours: 2))),
      ),
    ));
    await tester.pumpAndSettle();
    // Opened, because a shut disclosure shows none of what this shot is for.
    for (final label in ['Show the question', 'Show his answer']) {
      for (final e in find.text(label).evaluate().toList()) {
        await tester.tap(find.byWidget(e.widget));
        await tester.pumpAndSettle();
      }
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/questions_multiple_choice.png'),
    );
  });

  testWidgets('phone width', (tester) async {
    final all = events();
    final daily = engine.dailyReport(all, observedAt,
        day: CalendarDay(2026, 8, 23));
    await shoot(tester, 'phone', const Size(780, 2400), Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DashboardHeader(
          report: daily,
          freshness: SyncFreshness.observed(
              newest: observedAt.subtract(const Duration(hours: 3)),
              reference: observedAt),
        ),
        const SizedBox(height: 8),
        TrendsSection(
            report: daily,
            onPeriodChanged: (_) {},
            onSeeDetail: () {},
          ),
        const SizedBox(height: 8),
        FocusPanel(standing: daily.standing),
      ],
    ));
  });

  testWidgets('phone width, dark', (tester) async {
    // Dark mode was defined and never looked at. A theme that is only ever
    // rendered light is a theme with an untested half.
    final all = events();
    final daily = engine.dailyReport(all, observedAt,
        day: CalendarDay(2026, 8, 23));
    await shoot(tester, 'phone_dark', const Size(780, 2400), Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DashboardHeader(
          report: daily,
          freshness: SyncFreshness.observed(
              newest: observedAt.subtract(const Duration(hours: 3)),
              reference: observedAt),
        ),
        const SizedBox(height: 8),
        TrendsSection(
            report: daily,
            onPeriodChanged: (_) {},
            onSeeDetail: () {},
          ),
        const SizedBox(height: 8),
        FocusPanel(standing: daily.standing),
      ],
    ), theme: AppTheme.dark());
  });

  testWidgets('laptop width', (tester) async {
    final all = events();
    final daily = engine.dailyReport(all, observedAt,
        day: CalendarDay(2026, 8, 23));
    await shoot(tester, 'laptop', const Size(2400, 1900), Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DashboardHeader(
          report: daily,
          freshness: SyncFreshness.observed(
              newest: observedAt.subtract(const Duration(hours: 3)),
              reference: observedAt),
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
          )),
              const SizedBox(width: 16),
              Expanded(child: FocusPanel(standing: daily.standing)),
            ],
          ),
        ),
      ],
    ));
  });
}
