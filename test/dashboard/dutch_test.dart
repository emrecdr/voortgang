import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/header.dart';
import 'package:voortgang/format/copy.dart';
import 'package:voortgang/metrics/goal.dart';
import 'package:voortgang/metrics/metric_types.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/reports.dart';
import 'package:voortgang/metrics/time_buckets.dart';

import '../support/localised.dart';
import '../support/screen_text.dart';

/// The app in Dutch.
///
/// Every other test in this suite runs in English, because English is the
/// template and the assertions are written in it. This file is the one that
/// would notice if Dutch stopped resolving — a bundle that fell back silently
/// would leave every one of those tests green.
///
/// **The point of the conversion is that the data and the interface finally
/// speak the same language.** StudyGo's own titles and subject names are
/// Dutch and always were, so the screen used to read "Last missed a question
/// on 23 Aug" above "De afstand van een punt tot een lijn".
void main() {
  final nl = stringsFor(const Locale('nl'));
  final en = stringsFor();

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

  group('the words come from the bundle, not from the code', () {
    test('the same week reads differently in each language', () {
      final observed = weekOf(practised: 2, elapsed: 3);
      expect(practiceWeekSummary(nl, observed), 'Tot nu toe op 2 dagen geoefend.');
      expect(practiceWeekSummary(en, observed), 'Practised on 2 days so far.');
    });

    test('Dutch plurals are Dutch, not English rules applied to Dutch words',
        () {
      // `plural()` in `copy.dart` appends an 's'. That is an English rule, and
      // the reason the counted forms are in the bundle rather than built here.
      expect(practiceWeekSummary(nl, weekOf(practised: 1, elapsed: 2)),
          contains('1 dag '));
      expect(practiceWeekSummary(nl, weekOf(practised: 3, elapsed: 4)),
          contains('3 dagen'));
    });

    test('a finished week drops "so far" in both languages', () {
      // Separate messages rather than one with a suffix, because Dutch does
      // not attach that idea where English does.
      final over = weekOf(practised: 2, elapsed: 7, over: true);
      expect(practiceWeekSummary(nl, over), 'Op 2 dagen geoefend.');
      expect(practiceWeekSummary(en, over), 'Practised on 2 days.');
    });

    test('weekday names come from the bundle', () {
      expect(weekdayName(nl, monday), 'maandag');
      expect(weekdayName(en, monday), 'Monday');
      // Lower case in Dutch, which is the convention and not a typo.
      expect(weekdayName(nl, monday)[0], isNot('M'));
    });

    test('month names too, and the abbreviations differ', () {
      expect(monthName(nl, 3), 'mrt');
      expect(monthName(en, 3), 'Mar');
      expect(monthName(nl, 3, MonthStyle.full), 'maart');
    });

    test('a date is assembled by the bundle, not by concatenation', () {
      // `dayMonth` is a message so a locale that puts the month first can say
      // so. Dutch happens to agree with English here; the point is that it is
      // able to disagree.
      expect(dayLabel(nl, monday, relativeTo: monday), '24 aug');
      expect(dayLabel(en, monday, relativeTo: monday), '24 Aug');
    });

    test('the preposition follows the day count, not a string comparison', () {
      // The bug this replaced: `relativeDayPhrase` compared its own output to
      // the literal 'today'. In Dutch that comparison never matches, so every
      // day — including today — would have taken the preposition.
      expect(relativeDayPhrase(nl, monday, relativeTo: monday), 'vandaag');
      expect(relativeDayPhrase(en, monday, relativeTo: monday), 'today');

      final wednesday = monday.addDays(2);
      expect(relativeDayPhrase(nl, monday, relativeTo: wednesday),
          'op maandag');
      expect(relativeDayPhrase(en, monday, relativeTo: wednesday),
          'on Monday');
    });

    test('the aim is stated in Dutch, without becoming a scoreboard', () {
      const goal = PracticeGoal(4);
      final progress = GoalProgress(
        goal: goal,
        week: week,
        daysPractised: 2,
        daysElapsed: 3,
      );
      expect(goalHeadline(nl, progress), '2 van 4 dagen');
      final detail = goalDetail(nl, progress).toLowerCase();
      expect(detail, contains('afgeronde oefening'));
      // The same tone rule the English copy holds to.
      for (final scold in ['moet', 'gefaald', 'slechts', 'achter']) {
        expect(detail, isNot(contains(scold)));
      }
    });
  });

  group('on screen', () {
    testWidgets('the header renders in Dutch when the locale is Dutch',
        (tester) async {
      await tester.pumpWidget(localisedApp(
        locale: const Locale('nl'),
        home: Scaffold(
          body: SingleChildScrollView(
            child: DashboardHeader(
              report: _report(monday),
              freshness: SyncFreshness.observed(
                newest: DateTime(2026, 8, 26, 9),
                reference: DateTime(2026, 8, 26, 12),
              ),
              week: weekOf(practised: 2, elapsed: 3),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      final text = screenText(tester);
      expect(text, contains('DEZE WEEK'));
      expect(text, contains('geoefend'));
      expect(text, isNot(contains('THIS WEEK')));
    });

    testWidgets('and in English when it is English', (tester) async {
      // The other half. A test that only checked Dutch would pass against a
      // bundle that had lost English entirely.
      await tester.pumpWidget(localisedApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DashboardHeader(
              report: _report(monday),
              freshness: SyncFreshness.observed(
                newest: DateTime(2026, 8, 26, 9),
                reference: DateTime(2026, 8, 26, 12),
              ),
              week: weekOf(practised: 2, elapsed: 3),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      final text = screenText(tester);
      expect(text, contains('THIS WEEK'));
      expect(text, isNot(contains('DEZE WEEK')));
    });
  });
}

/// The smallest report the header will render.
///
/// Produced by the engine from an empty stream rather than hand-built. A
/// literal would be a second construction of a type `metrics.dart` already
/// knows how to make, and the first attempt at one here named three fields
/// that do not exist.
DailyReport _report(CalendarDay day) => const MetricsEngine(
      TimeBuckets(FixedOffsetZone(Duration(hours: 2))),
    ).dailyReport(const [], DateTime.utc(2026, 8, 24, 10), day: day);
