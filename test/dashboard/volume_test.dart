import 'package:fl_chart/fl_chart.dart';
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
    }, current: weekOf(2026, 8, 31));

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
    final labels = minuteLabels(tester);

    expect(labels, hasLength(1));
    expect(labels.single, 'Minutes: 40, 0, 25 so far',
        reason: 'the silent middle week is a zero in the series, not a gap '
            'closed up between its neighbours');
  });

  testWidgets('the quiet weeks since the last practice are drawn too',
      (tester) async {
    // The weeks a parent most needs to see. Ending at the last week with
    // practice made five silent weeks look like steady practice, the last bar
    // reading as this week — and the panel's own subtitle promises gaps.
    final first = weekOf(2026, 8, 17);
    final second = weekOf(2026, 8, 24);
    await pump(
      tester,
      {
        first: summary(first, minutes: 10, questions: 4),
        second: summary(second, minutes: 10, questions: 4),
      },
      current: weekOf(2026, 9, 28),
    );

    expect(minuteLabels(tester).single, 'Minutes: 10, 10, 0, 0, 0, 0, 0 so far');
  });

  testWidgets('one week of practice long ago is a shape, not a number',
      (tester) async {
    // A bar and the silence after it is exactly the picture worth drawing.
    final only = weekOf(2026, 8, 24);
    await pump(tester, {only: summary(only, minutes: 10, questions: 4)},
        current: weekOf(2026, 9, 14));

    expect(find.text('Not enough weeks yet.'), findsNothing);
    expect(minuteLabels(tester).single, 'Minutes: 10, 0, 0, 0 so far');
  });

  testWidgets('the week in progress is drawn as an outline, the rest filled',
      (tester) async {
    // Filled like the others it read as a whole week, and every Monday as a
    // drop. Outlined in the same hue, so it keeps the contrast they have.
    final first = weekOf(2026, 8, 17);
    final second = weekOf(2026, 8, 24);
    await pump(tester, {
      first: summary(first, minutes: 40, questions: 12),
      second: summary(second, minutes: 25, questions: 8),
    }, current: weekOf(2026, 8, 31));

    final rods = tester
        .widget<BarChart>(find.byType(BarChart).first)
        .data
        .barGroups
        .map((g) => g.barRods.single)
        .toList();
    expect(rods.last.color, Colors.transparent);
    expect(rods.last.borderSide.width, greaterThan(0));
    expect(rods.first.color, isNot(Colors.transparent));
  });

  testWidgets('a first week of practice is not charted against a week '
      'that has barely started', (tester) async {
    // Half a week beside a whole one is not a change: the week in progress is
    // drawn once there is a shape, but it does not make one.
    final first = weekOf(2026, 8, 17);
    await pump(tester, {first: summary(first, minutes: 40, questions: 12)},
        current: weekOf(2026, 8, 24));

    expect(find.text('Not enough weeks yet.'), findsOneWidget);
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
    }, current: weekOf(2026, 8, 31));

    final labels = tester
        .widgetList<Semantics>(find.byType(Semantics))
        .map((s) => s.properties.label)
        .whereType<String>()
        .toList();

    expect(labels, contains('Minutes: 40, 25, 0 so far'));
    expect(labels, contains('Questions: 12, 8, 0 so far'));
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

    await pump(tester, weeks);

    final values = minuteLabels(tester).single.split(': ')[1].split(', ');
    expect(values, hasLength(VolumeSection.maximumWeeks));

    // The *recent* end, not the old one: the weeks a parent compares against
    // are the ones just behind them.
    expect(
      values.last,
      '${weeks[newest]!.timeSpent.inMinutes} so far',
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

    await pump(tester, {
      ancient: summary(ancient, minutes: 5, questions: 1),
      first: summary(first, minutes: 40, questions: 12),
      second: summary(second, minutes: 25, questions: 8),
    });

    final values = minuteLabels(tester).single.split(': ')[1].split(', ');
    expect(values, hasLength(VolumeSection.maximumWeeks),
        reason: 'clamped to the window rather than the 380-odd weeks between');
    expect(values.last, '25 so far');
  });
}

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

/// [current] is the week containing now; the newest week in [weeks] unless
/// a test is about the weeks after it.
Future<void> pump(
  WidgetTester tester,
  Map<IsoWeek, WeeklySummary> weeks, {
  IsoWeek? current,
}) async {
  final newest = weeks.keys.fold<IsoWeek?>(
      null, (a, w) => a == null || w.compareTo(a) > 0 ? w : a);
  await tester.pumpWidget(localisedApp(
    home: Scaffold(body: SingleChildScrollView(
      child: VolumeSection(
        weeks: weeks,
        current: current ?? newest ?? weekOf(2026, 8, 24),
      ),
    )),
  ));
  await tester.pumpAndSettle();
}

/// The minutes series as its semantic label reads it — one value per slot,
/// so it counts the bars.
List<String> minuteLabels(WidgetTester tester) => tester
    .widgetList<Semantics>(find.byType(Semantics))
    .map((s) => s.properties.label)
    .whereType<String>()
    .where((l) => l.startsWith('Minutes:'))
    .toList();
