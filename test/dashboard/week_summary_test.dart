import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/week_summary.dart';
import 'package:voortgang/export/export_service.dart';
import 'package:voortgang/format/copy.dart';
import 'package:voortgang/l10n/app_localizations.dart';
import 'package:voortgang/metrics/metric_types.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/metrics/trend_types.dart';

import '../support/localised.dart';

/// The one paragraph a parent can send, and the rule that it says the same
/// thing on screen as in the message.
void main() {
  final monday = CalendarDay(2026, 8, 24);
  final week = IsoWeek.containing(monday);

  PracticeWeek weekOf({int practised = 0, int elapsed = 2, bool over = false}) =>
      PracticeWeek(
        week: week,
        through: week.start.addDays(elapsed - 1),
        practised: {
          for (var i = 0; i < practised; i++) week.start.addDays(i),
        },
        over: over,
      );

  TopicWeakSpot spot({
    String title = 'Breuken',
    CalendarDay? missed,
    CalendarDay? practised,
  }) {
    final on = missed ?? CalendarDay(2026, 8, 25);
    return TopicWeakSpot(
      topicId: 7,
      topicTitle: title,
      subjectId: 3,
      subjectName: 'Wiskunde',
      questionsSeen: 60,
      questionsWrong: 24,
      questionsSkipped: 0,
      lastStruggledOn: on,
      lastPractisedOn: practised ?? on,
      flaggedDifficult: false,
      weightedWrong: 24,
      weightedSeen: 60,
      score: 0.4,
    );
  }

  late AppLocalizations en;
  setUpAll(() async => en = await AppLocalizations.delegate.load(
        const Locale('en'),
      ));

  group('the paragraph', () {
    test('counts the days, the minutes and names one topic', () {
      final lines = weekParagraph(
        en,
        week: weekOf(practised: 3, elapsed: 5),
        timeSpent: const Duration(minutes: 42),
        weakest: spot(title: 'De afstand van een punt tot een lijn'),
      );

      expect(lines, [
        'StudyGo practice, 24–30 August 2026',
        'Practised on 3 days so far.',
        '42 minutes in all.',
        'Worth sitting down with: Wiskunde › De afstand van een punt tot een '
            'lijn.',
        '24 of 60 questions wrong. Last missed a question on 25 August.',
      ]);
    });

    test('says how old the evidence is', () {
      // It named a topic last missed five weeks earlier, and nothing in the
      // message said so.
      List<String> about(TopicWeakSpot spot) => weekParagraph(en,
          week: weekOf(practised: 3, elapsed: 5),
          timeSpent: const Duration(minutes: 42),
          weakest: spot);

      expect(
          about(spot(
              missed: CalendarDay(2026, 7, 17),
              practised: CalendarDay(2026, 8, 3))).last,
          '24 of 60 questions wrong. Last missed a question on 17 July, '
          'practised again on 3 August.');
      expect(about(spot(missed: CalendarDay(2025, 11, 17))).last,
          contains('on 17 November 2025'),
          reason: 'the year where it is another one');
    });

    test('drops the topic line rather than leaving it empty', () {
      // An app that says "worth sitting down with:" and stops has invented a
      // recommendation it does not have.
      final lines = weekParagraph(
        en,
        week: weekOf(practised: 3, elapsed: 5),
        timeSpent: const Duration(minutes: 42),
      );

      expect(lines, hasLength(3));
      expect(lines.join(' '), isNot(contains('sitting down')));
    });

    test('stops saying "so far" once the week is over', () {
      // Once the week has ended "three days so far" implies a fourth that is
      // no longer possible. `practiceWeekSummary` already draws the
      // distinction; this is the assertion that the paragraph inherits it
      // rather than rebuilding the sentence.
      final lines = weekParagraph(
        en,
        week: weekOf(practised: 3, elapsed: 7, over: true),
        timeSpent: const Duration(minutes: 42),
      );

      expect(lines[1], 'Practised on 3 days.');
    });

    test('still says "so far" on Sunday, which is not over yet', () {
      final lines = weekParagraph(
        en,
        week: weekOf(practised: 3, elapsed: 7),
        timeSpent: const Duration(minutes: 42),
      );

      expect(lines[1], contains('so far'));
    });

    test('never rounds a real session down to no minutes', () {
      // `minutesPhrase` keeps this promise and the paragraph has to go
      // through it: a forty-second session arriving as "0 minutes" answers
      // the app's first question wrongly.
      final lines = weekParagraph(
        en,
        week: weekOf(practised: 1, elapsed: 3),
        timeSpent: const Duration(seconds: 40),
      );

      expect(lines[2], isNot(contains('0 minutes')));
    });

    test('does not report days nobody has checked as days without practice',
        () {
      expect(
        weekParagraph(en,
            week: weekOf(practised: 1, elapsed: 5),
            timeSpent: const Duration(minutes: 12),
            lastChecked: CalendarDay(2026, 8, 25)),
        [
          'StudyGo practice, 24–30 August 2026',
          'Practised on 1 day so far. Counted up to Tuesday.',
          '12 minutes in all.',
        ],
      );
      expect(
        weekParagraph(en,
            week: weekOf(elapsed: 5),
            timeSpent: Duration.zero,
            lastChecked: CalendarDay(2026, 8, 20)),
        ['StudyGo practice, 24–30 August 2026', 'Not checked yet this week.'],
      );
    });

    test('gives the date in a week that is over', () {
      // "Yesterday" was the day before that Sunday, and is read as the day
      // before today.
      expect(
        weekParagraph(en,
            week: weekOf(practised: 3, elapsed: 7, over: true),
            timeSpent: const Duration(minutes: 12),
            lastChecked: CalendarDay(2026, 8, 29))[1],
        'Practised on 3 days. Counted up to 29 Aug.',
      );
    });
  });

  group('the card', () {
    late List<(String, String)> shared;

    Future<void> pump(WidgetTester tester, {String? topic}) async {
      shared = [];
      await tester.pumpWidget(localisedApp(
        home: Scaffold(
          body: WeekSummaryCard(
            week: weekOf(practised: 3, elapsed: 5),
            timeSpent: const Duration(minutes: 42),
            weakest: topic == null ? null : spot(title: topic),
            service: ExportService(
              directory: () async => Directory.systemTemp,
              share: (text, subject) async => shared.add((text, subject)),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the sentences it would send', (tester) async {
      await pump(tester, topic: 'Breuken');

      expect(find.text('Practised on 3 days so far.'), findsOneWidget);
      expect(find.text('42 minutes in all.'), findsOneWidget);
      expect(find.text('Worth sitting down with: Wiskunde › Breuken.'),
          findsOneWidget);
    });

    testWidgets('shares exactly what is on screen', (tester) async {
      // **The assertion this file exists for.** The block and the message are
      // built from one call to `weekParagraph`, so a parent cannot send a
      // teacher something the screen did not say.
      await pump(tester, topic: 'Breuken');

      await tester.tap(find.widgetWithText(TextButton, 'Share'));
      await tester.pumpAndSettle();

      expect(shared, hasLength(1));
      expect(shared.single.$1, 'StudyGo practice, 24–30 August 2026\n'
          'Practised on 3 days so far.\n'
          '42 minutes in all.\n'
          'Worth sitting down with: Wiskunde › Breuken.\n'
          '24 of 60 questions wrong. Last missed a question on 25 August.');
    });

    testWidgets('fits a 320dp phone with a long topic name', (tester) async {
      // The narrowest width `accessibility_test.dart` measures, and this card
      // is not in the goldens — the preview shots are the Day view, so
      // nothing else would notice it overflowing. A real topic title is long:
      // the captured one runs to thirty-six characters.
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pump(tester, topic: 'De afstand van een punt tot een lijn (MW)');

      // An overflow paints yellow stripes and records an exception rather
      // than failing the pump, so it has to be asked for.
      expect(tester.takeException(), isNull);
    });

    testWidgets('says "that week" once the week is finished', (tester) async {
      await tester.pumpWidget(localisedApp(
        home: Scaffold(
          body: WeekSummaryCard(
            week: weekOf(practised: 3, elapsed: 7, over: true),
            timeSpent: const Duration(minutes: 42),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('That week'), findsOneWidget);
      expect(find.text('This week so far'), findsNothing);
    });
  });
}
