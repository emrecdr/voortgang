import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/volume.dart';
import 'package:voortgang/metrics/metric_types.dart';
import 'package:voortgang/metrics/time_buckets.dart';

import '../support/localised.dart';

/// How much practice there was, week by week.
///
/// The assertions that matter here are about *shape*: that a quiet week
/// occupies a slot, that one week is not drawn as a trend, and that minutes
/// and questions never share a scale.
void main() {
  _windowTests();

  IsoWeek weekOf(int year, int month, int day) =>
      IsoWeek.containing(CalendarDay(year, month, day));

  WeeklySummary summary(IsoWeek week, {int minutes = 0, int questions = 0}) =>
      PeriodSummary(
        bucket: week,
        attemptCount: questions == 0 ? 0 : 1,
        timeSpent: Duration(minutes: minutes),
        questionsAttempted: questions,
        questionsCorrect: questions,
        questionsIncorrect: 0,
        topicsPractised: questions == 0 ? 0 : 1,
        chaptersTouched: questions == 0 ? 0 : 1,
      );

  Future<void> pump(
    WidgetTester tester,
    Map<IsoWeek, WeeklySummary> weeks,
  ) async {
    await tester.pumpWidget(localisedApp(
      home: Scaffold(body: SingleChildScrollView(
        child: VolumeSection(weeks: weeks),
      )),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('one week is a number, not a shape', (tester) async {
    // A single bar has nothing to compare itself with, and drawing it invites
    // a reader to see a direction that is not there.
    final week = weekOf(2026, 8, 24);
    await pump(tester, {week: summary(week, minutes: 40, questions: 12)});

    expect(find.text('Not enough weeks yet.'), findsOneWidget);
    expect(find.byType(Semantics), findsWidgets);
  });

  testWidgets('an empty store says so rather than drawing nothing',
      (tester) async {
    await pump(tester, {});
    expect(find.text('Not enough weeks yet.'), findsOneWidget);
  });

  testWidgets('draws both measures once there are two weeks', (tester) async {
    final first = weekOf(2026, 8, 17);
    final second = weekOf(2026, 8, 24);
    await pump(tester, {
      first: summary(first, minutes: 40, questions: 12),
      second: summary(second, minutes: 25, questions: 8),
    });

    expect(find.text('Minutes'), findsOneWidget);
    expect(find.text('Questions'), findsOneWidget);
    expect(find.text('Not enough weeks yet.'), findsNothing);
  });

  testWidgets('a quiet week keeps its slot instead of being skipped',
      (tester) async {
    // **The assertion this file exists for.** `weeklySummaries` is sparse — a
    // week with nothing in it is absent, not zero — so dropping the gap would
    // put a fortnight's silence next to a busy week and draw the two as
    // consecutive. The middle week here has no entry at all.
    final first = weekOf(2026, 8, 10);
    final third = weekOf(2026, 8, 24);
    await pump(tester, {
      first: summary(first, minutes: 40, questions: 12),
      third: summary(third, minutes: 25, questions: 8),
    });

    // The semantic label lists one value per slot, so it counts the bars.
    final labels = tester
        .widgetList<Semantics>(find.byType(Semantics))
        .map((s) => s.properties.label)
        .whereType<String>()
        .where((l) => l.startsWith('Minutes:'))
        .toList();

    expect(labels, hasLength(1));
    expect(labels.single, 'Minutes: 40, 0, 25',
        reason: 'the silent middle week is a zero in the series, not a gap '
            'closed up between its neighbours');
  });

  testWidgets('minutes and questions are read out separately', (tester) async {
    // Two plots, never two lines on one: a second y-axis makes the crossing
    // point an artefact of where the axes were pinned. The labels are the
    // evidence that the two series stayed apart.
    final first = weekOf(2026, 8, 17);
    final second = weekOf(2026, 8, 24);
    await pump(tester, {
      first: summary(first, minutes: 40, questions: 12),
      second: summary(second, minutes: 25, questions: 8),
    });

    final labels = tester
        .widgetList<Semantics>(find.byType(Semantics))
        .map((s) => s.properties.label)
        .whereType<String>()
        .toList();

    expect(labels, contains('Minutes: 40, 25'));
    expect(labels, contains('Questions: 12, 8'));
  });

  testWidgets('fits a 320dp phone', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final weeks = <IsoWeek, WeeklySummary>{};
    var week = weekOf(2026, 3, 2);
    for (var i = 0; i < 26; i++) {
      weeks[week] = summary(week, minutes: 10 + i, questions: i);
      week = week.addWeeks(1);
    }
    await pump(tester, weeks);

    expect(tester.takeException(), isNull);
  });
}

/// That the series cannot grow without bound.
///
/// `weeklySummaries` returns every ISO week the store has ever seen, and
/// `_dense` fills every gap between the first and the last — so one stray
/// attempt years before regular practice began would synthesise the whole
/// intervening span, one bar object and one semantic-label entry per week, on
/// every build.
void _windowTests() {
  IsoWeek weekOf(int year, int month, int day) =>
      IsoWeek.containing(CalendarDay(year, month, day));

  WeeklySummary summary(IsoWeek week, {int minutes = 0, int questions = 0}) =>
      PeriodSummary(
        bucket: week,
        attemptCount: questions == 0 ? 0 : 1,
        timeSpent: Duration(minutes: minutes),
        questionsAttempted: questions,
        questionsCorrect: questions,
        questionsIncorrect: 0,
        topicsPractised: questions == 0 ? 0 : 1,
        chaptersTouched: questions == 0 ? 0 : 1,
      );

  List<String> minuteLabels(WidgetTester tester) => tester
      .widgetList<Semantics>(find.byType(Semantics))
      .map((s) => s.properties.label)
      .whereType<String>()
      .where((l) => l.startsWith('Minutes:'))
      .toList();

  testWidgets('a long history is windowed to the recent end', (tester) async {
    // Three years of weekly practice. Without the window this draws about 156
    // bars into a 64-pixel box.
    final weeks = <IsoWeek, WeeklySummary>{};
    var week = weekOf(2023, 1, 2);
    for (var i = 0; i < 156; i++) {
      weeks[week] = summary(week, minutes: 10 + (i % 7), questions: i % 5);
      week = week.addWeeks(1);
    }
    final newest = week.addWeeks(-1);

    await tester.pumpWidget(localisedApp(
      home: Scaffold(
          body: SingleChildScrollView(child: VolumeSection(weeks: weeks))),
    ));
    await tester.pumpAndSettle();

    final values = minuteLabels(tester).single.split(': ')[1].split(', ');
    expect(values, hasLength(VolumeSection.maximumWeeks));

    // The *recent* end, not the old one: the weeks a parent compares against
    // are the ones just behind them.
    expect(
      values.last,
      '${weeks[newest]!.timeSpent.inMinutes}',
      reason: 'the newest week must be the last bar',
    );
  });

  testWidgets('a single ancient outlier does not synthesise the gap',
      (tester) async {
    // The shape that makes this unbounded in practice rather than in theory:
    // one attempt long before regular use, and two recent weeks.
    final ancient = weekOf(2019, 5, 6);
    final first = weekOf(2026, 8, 17);
    final second = weekOf(2026, 8, 24);

    await tester.pumpWidget(localisedApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: VolumeSection(weeks: {
            ancient: summary(ancient, minutes: 5, questions: 1),
            first: summary(first, minutes: 40, questions: 12),
            second: summary(second, minutes: 25, questions: 8),
          }),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final values = minuteLabels(tester).single.split(': ')[1].split(', ');
    expect(values, hasLength(VolumeSection.maximumWeeks),
        reason: 'clamped to the window rather than the 380-odd weeks between');
    expect(values.last, '25');
  });
}
