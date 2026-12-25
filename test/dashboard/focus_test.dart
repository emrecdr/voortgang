import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/focus.dart';
import 'package:voortgang/metrics/metric_types.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/reports.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/metrics/trend_types.dart';
import 'package:voortgang/parser/events.dart';

import '../support/screen_text.dart';
import '../support/localised.dart';

/// The focus panel: weak spots, upcoming lessons and suggested practice.
///
/// Most of these tests hand the widget a list built by hand, because the point
/// under test is a sentence rather than a number — layer 5 already has four
/// suites proving the arithmetic, and repeating them through a widget would
/// only make them slower to run and harder to read.
///
/// Three carry more weight than the rest. One drives the whole pipeline —
/// real events through the real `MetricsEngine` into the widget — and asserts
/// that a child's typed answer cannot reach the tree even though the events
/// feeding it hold one. One asserts that the weak-spot order rendered is the
/// order layer 5 handed over, deliberately using a list whose alphabetical and
/// numerical orders both differ from it, so a stray `sort` in a `build()`
/// cannot pass. One asserts that every empty state says what was looked at,
/// because a blank panel and a broken sync look identical to a parent.
///
/// Nothing here touches the network, the clock or the database.
void main() {
  /// A fixed instant, as everywhere in this project. The captured history has
  /// its most recent burst on 23–24 Aug 2026.
  final reference = DateTime.utc(2026, 8, 25, 12);
  final referenceDay = CalendarDay(2026, 8, 25);

  StandingMetrics standing({
    List<TopicWeakSpot> weakSpots = const [],
    List<FadingTopic> fading = const [],
    List<NotStartedTopic> notStarted = const [],
    List<SuggestedChapter> chapters = const [],
    List<UpcomingLesson> upcoming = const [],
    List<OfferedLesson> offered = const [],
    /// Defaults true: most tests here are about what the lesson sections say,
    /// not about whether they exist. The one that is about existence says so.
    bool tutoringSeen = true,
  }) => StandingMetrics(
    reference: reference,
    referenceDay: referenceDay,
    streak: StreakStatus(
      computed: ComputedStreak(
        days: 2,
        referenceDay: referenceDay,
        lastPractisedDay: CalendarDay(2026, 8, 24),
      ),
    ),
    practiceUnseenThisWeek: false,
    accuracyTrends: const [],
    weakSpots: weakSpots,
    fading: fading,
    notStarted: notStarted,
    suggestedChapters: chapters,
    upcoming: upcoming,
    offered: offered,
    tutoringSeen: tutoringSeen,
  );

  /// A weak spot with the fields a row actually renders, and defaults for the
  /// rest.
  ///
  /// [score] is passed explicitly wherever order matters, because the widget
  /// must not consult it and a test that let it default would not be able to
  /// tell a preserved order from a coincidence.
  TopicWeakSpot weakSpot({
    required int topicId,
    required String title,
    String subject = 'Wiskunde',
    int seen = 7,
    int wrong = 3,
    int skipped = 0,
    CalendarDay? struggledOn,
    CalendarDay? practisedOn,
    bool difficult = false,
    double score = 0.3,
  }) {
    final struggled = struggledOn ?? CalendarDay(2026, 8, 24);
    return TopicWeakSpot(
      topicId: topicId,
      topicTitle: title,
      subjectId: 3,
      subjectName: subject,
      questionsSeen: seen,
      questionsWrong: wrong,
      questionsSkipped: skipped,
      lastStruggledOn: struggled,
      lastPractisedOn: practisedOn ?? struggled,
      flaggedDifficult: difficult,
      weightedWrong: wrong.toDouble(),
      weightedSeen: seen.toDouble(),
      score: score,
    );
  }

  OfferedLesson offer({
    int lessonId = 454,
    String title = 'Vlakke figuren',
    String subject = 'Wiskunde',
    int durationMinutes = 50,
    required DateTime startsAt,
    required int daysUntil,
    int upcomingCount = 1,
  }) =>
      OfferedLesson(
        lessonId: lessonId,
        title: title,
        subjectId: 28,
        subjectName: subject,
        durationMinutes: durationMinutes,
        lessonType: 'group',
        startsAt: startsAt,
        startsOn: CalendarDay(startsAt.year, startsAt.month, startsAt.day),
        startsAtClock: (hour: startsAt.hour, minute: startsAt.minute),
        daysUntil: daysUntil,
        upcomingCount: upcomingCount,
      );

  UpcomingLesson lesson({
    required int lessonId,
    required String title,
    String subject = 'Biologie',
    required DateTime startsAt,
    required int daysUntil,
    /// Negative means under way. Defaults to a comfortably future lesson so
    /// the tests that are not about timing do not have to say so.
    int minutesUntilStart = 600,
    bool isPlanned = true,
    int upcomingCount = 1,
    int? scheduledLessonId,
    /// Defaults to the UTC fields, which is what a UTC-zoned engine would
    /// produce. Passed explicitly by the test that is about the difference.
    ({int hour, int minute})? startsAtClock,
  }) => UpcomingLesson(
    lessonId: lessonId,
    scheduledLessonId: scheduledLessonId,
    title: title,
    subjectId: 7,
    subjectName: subject,
    startsAt: startsAt,
    startsOn: CalendarDay(startsAt.year, startsAt.month, startsAt.day),
    daysUntil: daysUntil,
    minutesUntilStart: minutesUntilStart,
    startsAtClock:
        startsAtClock ?? (hour: startsAt.hour, minute: startsAt.minute),
    isPlanned: isPlanned,
    upcomingCount: upcomingCount,
  );

  NotStartedTopic suggestion({
    required int topicId,
    required String title,
    String subject = 'Nederlands',
    int? estimate = 12,
    int? remaining = 12,
    bool difficult = false,
  }) => NotStartedTopic(
    topicId: topicId,
    title: title,
    subjectId: 9,
    subjectName: subject,
    estimateMinutes: estimate,
    remainingMinutes: remaining,
    flaggedDifficult: difficult,
    suggestedAt: reference,
  );

  /// With the two lesson lists that start folded opened, since what is in them
  /// is what most of these tests read. One about the folding says so.
  Future<void> pump(WidgetTester tester, Widget child,
      {bool unfold = true}) async {
    await tester.pumpWidget(
      localisedApp(
        home: Scaffold(
          // Scrolled, because the panel is deliberately taller than a phone and
          // an overflow banner would be a test failure about layout dressed up
          // as one about copy. Task 5 owns the real layout.
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: child,
          ),
        ),
      ),
    );
    if (!unfold || child is! FocusPanel || child.collapsible) return;
    for (final title in ['Recommended, not booked', 'Available to book']) {
      final folded = find.descendant(
        of: find.ancestor(of: find.text(title), matching: find.byType(InkWell)),
        matching: find.byIcon(Icons.expand_more),
      );
      if (folded.evaluate().isEmpty) continue;
      await tester.ensureVisible(find.text(title));
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
    }
  }

  /// The topic ids of the weak-spot rows, top to bottom.
  List<int> renderedWeakSpotIds(WidgetTester tester) => tester
      .widgetList<WeakSpotTile>(find.byType(WeakSpotTile))
      .map((tile) => tile.spot.topicId)
      .toList();

  group('weak spots', () {
    testWidgets('a weak spot leads to its questions', (tester) async {
      final asked = <(int, String)>[];
      final spots = standing(weakSpots: [
        weakSpot(topicId: 7, title: 'Breuken'),
        weakSpot(topicId: 9, title: 'Procenten'),
      ]);
      await pump(
          tester,
          FocusPanel(
              standing: spots,
              onSeeQuestions: (id, title) => asked.add((id, title))));

      await tester.tap(find.text('See the questions').last);
      expect(asked, [(9, 'Procenten')]);

      await pump(tester, FocusPanel(standing: spots));
      expect(find.text('See the questions'), findsNothing,
          reason: 'no way in where there is nothing to open');
    });

    testWidgets('with none, says nothing is flagged and what was looked at', (
      tester,
    ) async {
      await pump(tester, FocusPanel(standing: standing()));

      expect(find.text('Nothing flagged.'), findsOneWidget);
      // The second line is the whole point of the empty state: a parent has
      // to be able to tell "the app has nothing to report" from "the app is
      // broken", and a headline alone cannot make that distinction.
      expect(
        screenText(tester),
        contains('No topic has a wrong or skipped answer on record'),
      );
      expect(find.byType(WeakSpotTile), findsNothing);
    });

    testWidgets(
      'renders topic, subject, counts and the date of the last miss',
      (tester) async {
        await pump(
          tester,
          FocusPanel(
            standing: standing(
              weakSpots: [
                weakSpot(
                  topicId: 1620,
                  title: 'Aanzichten',
                  seen: 7,
                  wrong: 3,
                  struggledOn: CalendarDay(2026, 8, 24),
                ),
              ],
            ),
          ),
        );

        expect(find.text('Aanzichten'), findsOneWidget);
        expect(find.text('Wiskunde · 3 of 7 questions wrong'), findsOneWidget);
        expect(
          find.text('Last missed a question on 24 Aug.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('counts skips separately from wrong answers', (tester) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            weakSpots: [
              weakSpot(
                topicId: 1620,
                title: 'Aanzichten',
                seen: 7,
                wrong: 3,
                skipped: 2,
              ),
            ],
          ),
        ),
      );

      // Kept apart because they are different facts about a child — see
      // TopicWeakSpot.skippedWeight. Adding them would lose that at the last
      // possible moment.
      expect(
        find.text('Wiskunde · 3 of 7 questions wrong, 2 skipped'),
        findsOneWidget,
      );
    });

    testWidgets('a topic with only skips reads as skipped, not as wrong', (
      tester,
    ) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            weakSpots: [
              weakSpot(
                topicId: 1620,
                title: 'Aanzichten',
                seen: 4,
                wrong: 0,
                skipped: 2,
              ),
            ],
          ),
        ),
      );

      expect(find.text('Wiskunde · 2 of 4 questions skipped'), findsOneWidget);
      // Scoped to the row rather than the screen: the section's own subtitle
      // names both outcomes, and an assertion over the whole tree would be
      // testing the heading instead of the evidence line.
      expect(
        find.descendant(
          of: find.byType(WeakSpotTile),
          matching: find.textContaining('wrong'),
        ),
        findsNothing,
      );
    });

    testWidgets('a single question is not pluralised', (tester) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            weakSpots: [
              weakSpot(topicId: 1620, title: 'Aanzichten', seen: 1, wrong: 1),
            ],
          ),
        ),
      );

      expect(find.text('Wiskunde · 1 of 1 question wrong'), findsOneWidget);
    });

    testWidgets('says when he has practised since without clearing it', (
      tester,
    ) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            weakSpots: [
              weakSpot(
                topicId: 1620,
                title: 'Aanzichten',
                struggledOn: CalendarDay(2026, 8, 23),
                practisedOn: CalendarDay(2026, 8, 24),
              ),
            ],
          ),
        ),
      );

      // lastPractisedOn later than lastStruggledOn means he was asked again
      // and the topic still did not clear. Showing only the first date would
      // let a parent think he had not looked at it since.
      expect(
        find.text(
          'Last missed a question on 23 Aug, practised again on '
          '24 Aug.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a date outside the report year keeps its year', (
      tester,
    ) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            weakSpots: [
              weakSpot(
                topicId: 1620,
                title: 'Aanzichten',
                struggledOn: CalendarDay(2025, 7, 6),
              ),
            ],
          ),
        ),
      );

      expect(
        find.text('Last missed a question on 6 Jul 2025.'),
        findsOneWidget,
      );
    });

    testWidgets('a topic StudyGo also marks difficult says so, and says it is '
        'StudyGo saying it', (tester) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            weakSpots: [
              weakSpot(topicId: 1620, title: 'Aanzichten', difficult: true),
            ],
          ),
        ),
      );

      // "also", not "because": MetricsEngine.weakSpots will not list a topic
      // on this flag alone — the flag only adjusts the order of topics this
      // app already has errors for. Wording it as the reason would describe a
      // ranking that does not exist.
      expect(
        find.text('StudyGo also marks this topic as difficult.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.flag_outlined), findsOneWidget);
    });

    testWidgets('an unflagged topic says nothing about difficulty', (
      tester,
    ) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            weakSpots: [weakSpot(topicId: 1620, title: 'Aanzichten')],
          ),
        ),
      );

      expectDrawn(tester, 'Weak spots');

      expect(
        find.descendant(
          of: find.byType(WeakSpotTile),
          matching: find.textContaining('difficult'),
        ),
        findsNothing,
      );
      expect(find.byIcon(Icons.flag_outlined), findsNothing);
    });

    testWidgets('renders several in layer 5 order, not re-sorted', (
      tester,
    ) async {
      // Built so that every order a widget might reach for by accident is
      // wrong: the ranked order is neither alphabetical by title, nor by
      // topic id, nor by raw wrong-answer count, nor by date.
      final ranked = [
        weakSpot(
          topicId: 900,
          title: 'Zinsontleding',
          seen: 3,
          wrong: 2,
          score: 0.250,
          struggledOn: CalendarDay(2026, 8, 20),
        ),
        weakSpot(
          topicId: 100,
          title: 'Aanzichten',
          seen: 13,
          wrong: 3,
          score: 0.167,
          struggledOn: CalendarDay(2026, 8, 24),
        ),
        weakSpot(
          topicId: 500,
          title: 'Machten',
          seen: 1,
          wrong: 1,
          score: 0.100,
          struggledOn: CalendarDay(2026, 8, 22),
        ),
      ];

      await pump(tester, FocusPanel(standing: standing(weakSpots: ranked)));

      expect(renderedWeakSpotIds(tester), [900, 100, 500]);
    });

    testWidgets('order survives a list already sorted the other way', (
      tester,
    ) async {
      // The same three, handed over ascending. A `sort` in a `build()` would
      // produce the same output for both lists; nothing else would.
      final ascending = [
        weakSpot(topicId: 500, title: 'Machten', score: 0.100),
        weakSpot(topicId: 100, title: 'Aanzichten', score: 0.167),
        weakSpot(topicId: 900, title: 'Zinsontleding', score: 0.250),
      ];

      await pump(tester, FocusPanel(standing: standing(weakSpots: ascending)));

      expect(renderedWeakSpotIds(tester), [500, 100, 900]);
    });

    testWidgets('truncates to the limit and says how many it is hiding', (
      tester,
    ) async {
      final many = [
        for (var i = 1; i <= 7; i++)
          weakSpot(topicId: i, title: 'Topic $i', score: 1 / i),
      ];

      await pump(
        tester,
        FocusPanel(standing: standing(weakSpots: many), weakSpotLimit: 3),
      );

      expect(renderedWeakSpotIds(tester), [1, 2, 3]);
      // Truncation is the only thing display may do to a list, and it has to
      // be visible: a parent who cannot see that four rows were dropped will
      // read the panel as the whole answer.
      expect(find.text('Showing the 3 highest-ranked of 7.'), findsOneWidget);
    });

    testWidgets('says nothing about hiding when nothing is hidden', (
      tester,
    ) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            weakSpots: [weakSpot(topicId: 1620, title: 'Aanzichten')],
          ),
        ),
      );

      expectDrawn(tester, 'Weak spots');

      expect(screenText(tester), isNot(contains('Showing')));
    });
  });

  group('upcoming lessons', () {
    testWidgets('with none, says nothing is scheduled and how far that claim '
        'reaches', (tester) async {
      await pump(tester, FocusPanel(standing: standing()));

      expect(find.text('Nothing booked.'), findsOneWidget);
      expect(
        find.text('The last sync found no lesson signed up for after now.'),
        findsOneWidget,
      );
      expect(find.byType(UpcomingLessonTile), findsNothing);

      // **Reversed on 2026-09-08, on use rather than on argument.** This
      // asserted the recommendations panel was absent, on the reasoning that
      // "nothing recommended" answers no question a parent has. In practice
      // it answers the question a parent actually asked: they could see
      // booked lessons, could not see suggested ones, and had no way to tell
      // "StudyGo is suggesting nothing" from "this screen does not show
      // suggestions".
      //
      // The store settled it. This account did hold suggestions — two series
      // on 2026-08-30, one of them folded into a booking — and the survivor
      // aged out when its date passed, taking the whole panel with it.
      expect(find.text('Recommended, not booked'), findsOneWidget);
      expect(find.text('Nothing suggested.'), findsOneWidget);
      expect(
        find.textContaining('Suggestions disappear once their date passes'),
        findsOneWidget,
      );
    });

    testWidgets('a lesson under way says so, and is marked Now', (
      tester,
    ) async {
      // The case a live capture caught: StudyGo reported
      // `minutes_until_start: -9` for a lesson in progress, and the old
      // filter dropped anything past its start — so the most useful line the
      // dashboard could show was the one guaranteed to be missing.
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            upcoming: [
              lesson(
                lessonId: 7,
                title: 'Planten en dieren',
                startsAt: DateTime.utc(2026, 8, 25, 11, 51),
                daysUntil: 0,
                minutesUntilStart: -9,
                scheduledLessonId: 6362,
              ),
            ],
          ),
        ),
      );

      expect(screenText(tester), contains('Started 9 minutes ago'));
      // Never colour alone: the word carries it for anyone who cannot see the
      // chip, and for anyone reading it aloud.
      expect(find.text('Now'), findsOneWidget);
    });

    testWidgets('one minute in reads in the singular', (tester) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            upcoming: [
              lesson(
                lessonId: 7,
                title: 'Planten en dieren',
                startsAt: DateTime.utc(2026, 8, 25, 11, 59),
                daysUntil: 0,
                minutesUntilStart: -1,
              ),
            ],
          ),
        ),
      );

      expect(screenText(tester), contains('Started 1 minute ago'));
    });

    testWidgets('a lesson starting this instant says so rather than counting',
        (tester) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            upcoming: [
              lesson(
                lessonId: 7,
                title: 'Planten en dieren',
                startsAt: DateTime.utc(2026, 8, 25, 12),
                daysUntil: 0,
                minutesUntilStart: 0,
              ),
            ],
          ),
        ),
      );

      expect(screenText(tester), contains('Starting now'));
    });

    testWidgets('a lesson soon counts minutes, not "later today"', (
      tester,
    ) async {
      // "Later today" is no use to someone deciding whether to interrupt.
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            upcoming: [
              lesson(
                lessonId: 7,
                title: 'Planten en dieren',
                startsAt: DateTime.utc(2026, 8, 25, 12, 25),
                daysUntil: 0,
                minutesUntilStart: 25,
              ),
            ],
          ),
        ),
      );

      expect(screenText(tester), contains('In 25 minutes'));
      expect(find.text('Now'), findsNothing);
    });

    testWidgets('a lesson later today, but not soon, is not counted in minutes',
        (tester) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            upcoming: [
              lesson(
                lessonId: 7,
                title: 'Planten en dieren',
                startsAt: DateTime.utc(2026, 8, 25, 20),
                daysUntil: 0,
                minutesUntilStart: 480,
              ),
            ],
          ),
        ),
      );

      expect(screenText(tester), contains('Later today'));
    });

    testWidgets('booked and recommended are separate panels, booked first', (
      tester,
    ) async {
      // The two are different facts. A parent scanning for "where does he
      // have to be on Thursday" should not be reading past lessons nobody
      // has signed up for.
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            upcoming: [
              lesson(
                lessonId: 7,
                title: 'Planten en dieren',
                startsAt: DateTime.utc(2026, 8, 26, 15),
                daysUntil: 1,
                scheduledLessonId: 6362,
              ),
              lesson(
                lessonId: 384,
                title: 'Leren leren',
                subject: 'Slim leren',
                startsAt: DateTime.utc(2026, 8, 27, 16),
                daysUntil: 2,
                isPlanned: false,
              ),
            ],
          ),
        ),
      );

      expect(find.text('Booked lessons'), findsOneWidget);
      expect(find.text('Recommended, not booked'), findsOneWidget);
      expect(find.text('Planten en dieren'), findsOneWidget);
      expect(find.text('Leren leren'), findsOneWidget);

      // Booked sits above recommended, whatever order the engine handed them
      // over in — the obligation comes first.
      final booked = tester.getTopLeft(find.text('Booked lessons')).dy;
      final suggested =
          tester.getTopLeft(find.text('Recommended, not booked')).dy;
      expect(booked, lessThan(suggested));
    });

    testWidgets('a booked lesson is not filed under recommendations', (
      tester,
    ) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            upcoming: [
              lesson(
                lessonId: 7,
                title: 'Planten en dieren',
                startsAt: DateTime.utc(2026, 8, 26, 15),
                daysUntil: 1,
              ),
            ],
          ),
        ),
      );

      expect(find.text('Booked lessons'), findsOneWidget);
      // The panel is present but empty — a booking is not a suggestion, and
      // the separation is the point. See the reversal note above.
      expect(find.text('Recommended, not booked'), findsOneWidget);
      expect(find.text('Nothing suggested.'), findsOneWidget);
      expect(find.byType(UpcomingLessonTile), findsOneWidget);
    });

    testWidgets('renders several, soonest first, each with its days-until', (
      tester,
    ) async {
      // Shaped like the real capture: a Biology lesson and a "Leren leren"
      // lesson, both scheduled, plus one further out.
      final lessons = [
        lesson(
          lessonId: 11,
          title: 'Cellen en weefsels',
          subject: 'Biologie',
          startsAt: DateTime.utc(2026, 8, 26, 15),
          daysUntil: 1,
        ),
        lesson(
          lessonId: 12,
          title: 'Samenvatten',
          subject: 'Leren leren',
          startsAt: DateTime.utc(2026, 8, 28, 9),
          daysUntil: 3,
        ),
        lesson(
          lessonId: 13,
          title: 'Fotosynthese',
          subject: 'Biologie',
          startsAt: DateTime.utc(2026, 9, 2, 9),
          daysUntil: 8,
        ),
      ];

      await pump(tester, FocusPanel(standing: standing(upcoming: lessons)));

      final rendered = tester
          .widgetList<UpcomingLessonTile>(find.byType(UpcomingLessonTile))
          .map((tile) => tile.lesson.lessonId)
          .toList();
      expect(rendered, [11, 12, 13]);

      // Both the relative phrase and the date — "In 8 days" alone is a number
      // nobody can act on without counting, and a bare date buries "tomorrow"
      // — and, since 2026-09-08, the clock time. A parent cannot put a child
      // in front of a screen for "Tomorrow, 26 Aug".
      expect(find.text('Biologie · Tomorrow, 26 Aug · 15:00'), findsOneWidget);
      expect(
          find.text('Leren leren · In 3 days, 28 Aug · 09:00'), findsOneWidget);
      expect(find.text('Biologie · In 8 days, 2 Sep · 09:00'), findsOneWidget);
    });

    testWidgets('a lesson later today says so rather than "in 0 days"', (
      tester,
    ) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            upcoming: [
              lesson(
                lessonId: 11,
                title: 'Cellen en weefsels',
                startsAt: DateTime.utc(2026, 8, 25, 16),
                daysUntil: 0,
              ),
            ],
          ),
        ),
      );

      expect(
          find.text('Biologie · Later today, 25 Aug · 16:00'), findsOneWidget);
    });

    testWidgets('the clock time is the household\'s, not the server\'s',
        (tester) async {
      // The reason `startsAtClock` is computed in layer 5 and not on the
      // screen. StudyGo sends 16:00Z; a household on Amsterdam time is due at
      // 18:00, and a widget reaching for `toLocal()` would render whatever
      // zone the *host* happens to be in — which in a test is UTC, and would
      // have made this assertion pass while being wrong on every real phone.
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            upcoming: [
              lesson(
                lessonId: 51,
                title: 'Ruimtefiguren',
                subject: 'Wiskunde',
                startsAt: DateTime.utc(2026, 8, 26, 16),
                daysUntil: 1,
                // What `MetricsEngine` would have computed for Amsterdam.
                startsAtClock: (hour: 18, minute: 0),
              ),
            ],
          ),
        ),
      );

      expect(find.textContaining('18:00'), findsOneWidget);
      expect(find.textContaining('16:00'), findsNothing,
          reason: 'the UTC instant must not reach the screen');
    });

    testWidgets('a recommendation is marked as not booked', (tester) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            upcoming: [
              lesson(
                lessonId: 11,
                title: 'Cellen en weefsels',
                startsAt: DateTime.utc(2026, 8, 26, 15),
                daysUntil: 1,
                isPlanned: false,
              ),
            ],
          ),
        ),
      );

      // A recommendation with a time on it is not a commitment the child has
      // made, and a parent planning around it should know which it is.
      expect(find.text('Recommended by StudyGo, not booked.'), findsOneWidget);
    });

    testWidgets('a series with unlisted occurrences names the gap', (
      tester,
    ) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            upcoming: [
              lesson(
                lessonId: 11,
                title: 'Cellen en weefsels',
                startsAt: DateTime.utc(2026, 8, 26, 15),
                daysUntil: 1,
                upcomingCount: 3,
              ),
            ],
          ),
        ),
      );

      // StudyGo says the series has more and does not say when. A report
      // showing one lesson where StudyGo said three would be quietly wrong.
      expect(
        find.text(
          'StudyGo counts 3 upcoming in this series; only this one '
          'has a time.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a single-occurrence lesson says nothing about a series', (
      tester,
    ) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            upcoming: [
              lesson(
                lessonId: 11,
                title: 'Cellen en weefsels',
                startsAt: DateTime.utc(2026, 8, 26, 15),
                daysUntil: 1,
              ),
            ],
          ),
        ),
      );

      expectDrawn(tester, 'Cellen en weefsels');

      expect(screenText(tester), isNot(contains('upcoming in this series')));
      // The tile's own marker, not the substring. This read
      // `isNot(contains('not booked'))` over the whole screen, which was a
      // proxy for "this tile is not marked as a recommendation" and stopped
      // being one the moment the recommendations panel started rendering its
      // title unconditionally. Naming the label asserts what was meant.
      expect(find.text('Recommended by StudyGo, not booked.'), findsNothing);
    });

    testWidgets('truncates to the limit and says so', (tester) async {
      final many = [
        for (var i = 1; i <= 6; i++)
          lesson(
            lessonId: i,
            title: 'Lesson $i',
            startsAt: DateTime.utc(2026, 8, 25 + i, 9),
            daysUntil: i,
          ),
      ];

      await pump(
        tester,
        FocusPanel(standing: standing(upcoming: many), lessonLimit: 2),
      );

      expect(find.byType(UpcomingLessonTile), findsNWidgets(2));
      expect(find.text('Showing the 2 soonest of 6.'), findsOneWidget);
    });
  });

  group('suggested practice', () {
    testWidgets(
      'with none, says nothing is waiting and why that is the answer',
      (tester) async {
        await pump(tester, FocusPanel(standing: standing()));

        expect(find.text('Nothing waiting.'), findsOneWidget);
        expect(
          find.text(
            'StudyGo suggests no chapter, and no topic without an attempt '
            'on record.',
          ),
          findsOneWidget,
        );
        expect(find.byType(NotStartedTile), findsNothing);
      },
    );

    testWidgets('renders title, subject and StudyGo\'s estimate', (
      tester,
    ) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            notStarted: [
              suggestion(
                topicId: 4001,
                title: 'Samenvatten',
                subject: 'Leren leren',
                estimate: 12,
                remaining: 12,
              ),
            ],
          ),
        ),
      );

      expect(find.text('Samenvatten'), findsOneWidget);
      expect(find.text('Leren leren · about 12 min'), findsOneWidget);
    });

    testWidgets('a part-done topic shows what is left of it', (tester) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            notStarted: [
              suggestion(
                topicId: 4001,
                title: 'Samenvatten',
                subject: 'Leren leren',
                estimate: 12,
                remaining: 5,
              ),
            ],
          ),
        ),
      );

      // "Half done" and "never opened" are different asks. The app has no
      // attempt for either; only StudyGo's shrinking estimate tells them
      // apart.
      expect(find.text('Leren leren · 5 of 12 min left'), findsOneWidget);
    });

    testWidgets('a topic with no estimate says so rather than showing a zero', (
      tester,
    ) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            notStarted: [
              suggestion(
                topicId: 4001,
                title: 'Samenvatten',
                subject: 'Leren leren',
                estimate: null,
                remaining: null,
              ),
            ],
          ),
        ),
      );

      expect(find.text('Leren leren · no time estimate'), findsOneWidget);
      expect(screenText(tester), isNot(contains('0 min')));
    });

    testWidgets('a flagged suggestion says so without an "also"', (
      tester,
    ) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            notStarted: [
              suggestion(topicId: 4001, title: 'Samenvatten', difficult: true),
            ],
          ),
        ),
      );

      // Unlike a weak spot, here the flag is the whole of what is known: no
      // attempt is on record, so there is nothing of this app's own for the
      // flag to be "also" beside.
      expect(
        find.text('StudyGo marks this topic as difficult.'),
        findsOneWidget,
      );
    });

    testWidgets('renders in layer 5 order, not re-sorted', (tester) async {
      // notStartedTopics sorts flagged-difficult first, then by remaining
      // minutes ascending. Handed over in that order, with titles and ids
      // that would produce a different order under any other rule.
      final ranked = [
        suggestion(
          topicId: 900,
          title: 'Zinsontleding',
          remaining: 30,
          estimate: 30,
          difficult: true,
        ),
        suggestion(
          topicId: 100,
          title: 'Aanzichten',
          remaining: 4,
          estimate: 4,
        ),
        suggestion(topicId: 500, title: 'Machten', remaining: 20, estimate: 20),
      ];

      await pump(tester, FocusPanel(standing: standing(notStarted: ranked)));

      final rendered = tester
          .widgetList<NotStartedTile>(find.byType(NotStartedTile))
          .map((tile) => tile.topic.topicId)
          .toList();
      expect(rendered, [900, 100, 500]);
    });

    testWidgets('truncates a long backfill and says so', (tester) async {
      // The real reason there is a limit: the backfill is ~105 topics.
      final many = [
        for (var i = 1; i <= 40; i++) suggestion(topicId: i, title: 'Topic $i'),
      ];

      await pump(
        tester,
        FocusPanel(standing: standing(notStarted: many), suggestionLimit: 4),
      );

      expect(find.byType(NotStartedTile), findsNWidgets(4));
      expect(find.text('Showing 4 of 40.'), findsOneWidget);
    });
  });

  group('suggested chapters', () {
    SuggestedChapter chapter(int id, String title, {int? done = 2, int? of = 4}) =>
        SuggestedChapter(
          chapterId: id,
          title: title,
          subjectName: 'Wiskunde',
          finishedTopics: done,
          totalTopics: of,
        );

    testWidgets('are waiting, even when no topic is', (tester) async {
      await pump(tester,
          FocusPanel(standing: standing(chapters: [chapter(20812, 'Meten')])));

      expect(find.text('Meten'), findsOneWidget);
      expect(find.text('Wiskunde · Topics done: 2 of 4'), findsOneWidget);
      expect(find.text('Nothing waiting.'), findsNothing);
    });

    testWidgets('say nothing of progress StudyGo did not give', (tester) async {
      await pump(
          tester,
          FocusPanel(
              standing: standing(chapters: [
            chapter(20812, 'Meten', done: null),
            chapter(20814, 'Getallen', of: null),
          ])));

      expect(find.text('Wiskunde'), findsNWidgets(2));
      expect(find.textContaining('Topics done'), findsNothing);
    });

    testWidgets('come after the topics and share their limit', (tester) async {
      await pump(
        tester,
        FocusPanel(
          suggestionLimit: 2,
          standing: standing(
            notStarted: [suggestion(topicId: 1, title: 'Breuken')],
            chapters: [chapter(20812, 'Meten'), chapter(20814, 'Getallen')],
          ),
        ),
      );

      expect(tester.getTopLeft(find.text('Breuken')).dy,
          lessThan(tester.getTopLeft(find.text('Meten')).dy));
      expect(find.text('Getallen'), findsNothing);
      expect(find.text('Showing 2 of 3.'), findsOneWidget);
    });

    testWidgets('open the section on a phone when nothing else has rows',
        (tester) async {
      await pump(
          tester,
          FocusPanel(
              collapsible: true,
              standing: standing(chapters: [chapter(20812, 'Meten')])));

      expect(find.text('Meten'), findsOneWidget);
    });
  });

  group('a child\'s answer text', () {
    /// Events for one attempt on one topic, with two questions the child got
    /// wrong, and a snapshot flagging the topic difficult.
    ///
    /// Built rather than taken from the fixture because the assertion needs
    /// strings it can prove are absent, and the real capture's answer — "4mm"
    /// — is short enough to appear on a screen by coincidence.
    List<StudyGoEvent> eventsAnswering(String given, String expected) {
      final observedAt = DateTime.utc(2026, 8, 25, 12);
      return [
        ExerciseAttempt(
          exerciseId: 409016402,
          topicId: 1620,
          topicTitle: 'Aanzichten',
          chapterId: 162,
          chapterTitle: 'Geodriehoek en passer',
          subjectId: 3,
          subjectName: 'Wiskunde',
          finishedAt: DateTime.utc(2026, 8, 23, 15, 59, 20),
          elapsedSeconds: 248,
          questionsTotal: 3,
          correctCount: 1,
          incorrectCount: 2,
          percentage: 33,
          localizedGrade: '3',
          targetGrade: null,
          observedAt: observedAt,
        ),
        for (var i = 0; i < 2; i++)
          QuestionOutcome(
            exerciseId: 409016402,
            questionId: 446784 + i,
            questionType: 'Question::OpenQuestionMultipleAnswers',
            title: 'Bereken de afstand',
            wasCorrect: false,
            wasSkipped: false,
            givenAnswers: [given],
            expectedAnswer: expected,
            observedAt: observedAt,
          ),
        QuestionOutcome(
          exerciseId: 409016402,
          questionId: 446786,
          questionType: 'Question::InYourMind',
          title: 'Teken het vooraanzicht',
          wasCorrect: true,
          wasSkipped: false,
          givenAnswers: const [],
          expectedAnswer: null,
          observedAt: observedAt,
        ),
        TopicSnapshot(
          topicId: 1620,
          title: 'Aanzichten',
          subjectId: 3,
          subjectName: 'Wiskunde',
          bookName: 'Moderne wiskunde',
          chapterId: 17881,
          chapterTitle: 'Lijnen en cirkels',
          lastPracticedAt: DateTime.utc(2026, 8, 23, 15, 59, 20),
          isDifficult: true,
          timeEstimateSeconds: 159,
          exerciseIds: const [409016402],
          observedAt: observedAt,
        ),
      ];
    }

    testWidgets('cannot reach the widget tree, through the real engine', (
      tester,
    ) async {
      const given = 'twelve-point-five centimetres exactly';
      const expected = 'forty-one millimetres precisely';

      // A fixed +02:00 rather than the device zone, so this asserts the same
      // thing on a laptop in Amsterdam and in UTC CI. time_buckets_test.dart
      // owns the DST cases.
      const engine = MetricsEngine(
        TimeBuckets(FixedOffsetZone(Duration(hours: 2))),
      );
      final metrics = engine.standingAt(
        eventsAnswering(given, expected),
        reference,
      );

      await pump(tester, FocusPanel(standing: metrics));
      final text = screenText(tester);

      expect(
        text,
        isNot(contains(given)),
        reason:
            'the panel renders the output of a pipeline that stores a '
            'child\'s handwriting, and must never render the handwriting',
      );
      expect(
        text,
        isNot(contains(expected)),
        reason:
            'the answer key is redacted alongside the answer — a line '
            'showing one is an invitation to show the other',
      );
      // Not a vacuous pass: those outcomes are exactly what put the topic on
      // the list, so the widget under test really did render a row derived
      // from the events carrying them.
      expect(metrics.weakSpots, hasLength(1));
      expect(text, contains('Aanzichten'));
      expect(text, contains('2 of 3 questions wrong'));
    });

    testWidgets('is absent even when it would match a rendered topic title', (
      tester,
    ) async {
      // The adversarial case: a child who typed the topic's own name. The
      // title has to survive and the answer still has to be unreachable, which
      // is only true because no type in scope carries the answer at all.
      const engine = MetricsEngine(
        TimeBuckets(FixedOffsetZone(Duration(hours: 2))),
      );
      final metrics = engine.standingAt(
        eventsAnswering('Aanzichten', 'Aanzichten'),
        reference,
      );

      await pump(tester, FocusPanel(standing: metrics));

      expect(find.text('Aanzichten'), findsOneWidget);
      // One occurrence: the topic title. If an answer had leaked there would
      // be more than one, which is the only way this case can be checked.
      expect(find.byType(WeakSpotTile), findsOneWidget);
    });
  });

  group('worth going back to', () {
    /// A faded topic with the fields a row renders, and defaults for the rest.
    ///
    /// [score] defaults to a value no row consults. The widget must not read
    /// it — the model is layer 5's and the panel's whole claim is that it
    /// shows observations — so a test that let the order depend on it would
    /// not be able to tell a preserved order from a coincidence.
    FadingTopic faded({
      required int topicId,
      required String title,
      String subject = 'Wiskunde',
      int daysSince = 29,
      CalendarDay? lastOn,
      int sessionDays = 1,
      int attempted = 10,
      int correct = 9,
      double score = 0.7,
    }) =>
        FadingTopic(
          topicId: topicId,
          topicTitle: title,
          subjectId: 3,
          subjectName: subject,
          lastPractisedOn: lastOn ?? CalendarDay(2026, 7, 27),
          daysSince: daysSince,
          sessionDays: sessionDays,
          questionsAttempted: attempted,
          questionsCorrect: correct,
          score: score,
        );

    /// A finished attempt, for the one test here that drives the real engine.
    ///
    /// Local to this group rather than shared: every other test in it hands
    /// the widget a list built by hand, which is the right trade for a
    /// sentence, and a builder at file scope would invite the rest to start
    /// going through layer 5 for no gain.
    ExerciseAttempt attemptOn({
      required int topicId,
      required String title,
      required DateTime at,
      required int total,
      required int correct,
    }) =>
        ExerciseAttempt(
          exerciseId: topicId,
          topicId: topicId,
          topicTitle: title,
          chapterId: null,
          chapterTitle: null,
          subjectId: 3,
          subjectName: 'Wiskunde',
          finishedAt: at,
          elapsedSeconds: 120,
          questionsTotal: total,
          correctCount: correct,
          incorrectCount: total - correct,
          percentage: total == 0 ? 0 : (correct * 100) ~/ total,
          localizedGrade: null,
          targetGrade: null,
          observedAt: DateTime.utc(2026, 8, 25, 12),
        );

    testWidgets('an empty section says what was looked at', (tester) async {
      await pump(tester, FocusPanel(standing: standing()));
      expect(find.text('Nothing due a revisit.'), findsOneWidget);
      expect(
        screenText(tester),
        contains('has either been practised recently enough'),
      );
      expect(find.byType(FadedTopicTile), findsNothing);
    });

    testWidgets('a row gives the gap, the date and the evidence',
        (tester) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(fading: [
            faded(
              topicId: 1780,
              title: 'Aanzichten en de bijbehorende bouwwerken',
              daysSince: 29,
              lastOn: CalendarDay(2026, 7, 27),
              sessionDays: 2,
              attempted: 10,
              correct: 9,
            ),
          ]),
        ),
      );

      expect(find.text('Aanzichten en de bijbehorende bouwwerken'),
          findsOneWidget);
      // Elapsed and absolute together: one decides whether to act, the other
      // is what a parent checks against their memory of the term.
      expect(find.text('29 days ago · 27 Jul'), findsOneWidget);
      expect(find.text('9 of 10 questions right · 2 sessions'), findsOneWidget);
    });

    testWidgets('no percentage, no prediction, no score reaches the screen',
        (tester) async {
      // The load-bearing test of this panel. The ranking is a model with two
      // chosen parameters and the panel's claim is that none of its output is
      // shown -- only when he last practised, and what he got right.
      await pump(
        tester,
        FocusPanel(
          standing: standing(fading: [
            faded(topicId: 1780, title: 'Aanzichten', score: 0.8079),
          ]),
        ),
      );

      final text = screenText(tester);
      expectDrawn(tester, 'Worth going back to');
      expect(text, isNot(contains('%')));
      expect(text, isNot(contains('0.8')));
      expect(text, isNot(contains('81')));
      expect(text.toLowerCase(), isNot(contains('retention')));
      expect(text.toLowerCase(), isNot(contains('forgot')));
    });

    testWidgets('the order is layer 5\'s and is not re-sorted', (tester) async {
      // Handed in an order the widget could plausibly want to change --
      // ascending by days, which is the opposite of the ranking -- so a sort
      // anywhere in the panel would show.
      await pump(
        tester,
        FocusPanel(
          standing: standing(fading: [
            faded(topicId: 1, title: 'First', daysSince: 22, score: 0.9),
            faded(topicId: 2, title: 'Second', daysSince: 60, score: 0.5),
          ]),
        ),
      );

      final titles = tester
          .widgetList<FadedTopicTile>(find.byType(FadedTopicTile))
          .map((tile) => tile.topic.topicTitle);
      expect(titles, ['First', 'Second']);
    });

    testWidgets('a truncated section says how many it is hiding',
        (tester) async {
      await pump(
        tester,
        FocusPanel(
          fadedLimit: 2,
          standing: standing(fading: [
            for (var i = 0; i < 5; i++)
              faded(topicId: i, title: 'Topic $i'),
          ]),
        ),
      );

      expect(find.byType(FadedTopicTile), findsNWidgets(2));
      expect(
        find.text('Showing the 2 longest untouched of 5.'),
        findsOneWidget,
      );
    });

    testWidgets('the two lists a parent reads are disjoint', (tester) async {
      // Driven through the real engine rather than hand-built lists, because
      // the partition is a property of `standingAt` wiring `fadingTopics` to
      // the weak spots it already computed.
      const engine = MetricsEngine(TimeBuckets(FixedOffsetZone(Duration())));
      final reference = DateTime.utc(2026, 8, 25, 12);
      final events = <StudyGoEvent>[
        attemptOn(topicId: 100, title: 'Struggled',
            at: DateTime.utc(2026, 7, 6, 12), total: 4, correct: 1),
        attemptOn(topicId: 200, title: 'Left alone',
            at: DateTime.utc(2026, 7, 6, 12), total: 4, correct: 4),
      ];
      final metrics = engine.standingAt(events, reference);

      await pump(tester, FocusPanel(standing: metrics));

      expect(find.text('Struggled'), findsOneWidget);
      expect(find.text('Left alone'), findsOneWidget);
      expect(
        tester
            .widgetList<WeakSpotTile>(find.byType(WeakSpotTile))
            .map((t) => t.spot.topicId)
            .toSet()
            .intersection(tester
                .widgetList<FadedTopicTile>(find.byType(FadedTopicTile))
                .map((t) => t.topic.topicId)
                .toSet()),
        isEmpty,
      );
    });
  });

  group('lessons on offer', () {
    // The third list, and the one that answers "what could he sign up for".
    // The other two are about this child — committed to, and suggested — and
    // this is about what exists for his school year once both are removed.

    testWidgets('with none, it still says so', (tester) async {
      // The lesson the recommendations panel taught on 2026-09-08: a section
      // that deletes itself when empty is indistinguishable from a section
      // the app does not have. This one was written with an empty state
      // rather than acquiring one later.
      await pump(tester, FocusPanel(standing: standing()));

      expect(find.text('Available to book'), findsOneWidget);
      expect(find.text('Nothing else on offer.'), findsOneWidget);
      expect(find.byType(OfferedLessonTile), findsNothing);
    });

    testWidgets('a test with a date comes first, with how far he is',
        (tester) async {
      final asked = <(int, String)>[];
      await pump(
        tester,
        FocusPanel(
          standing: standing(),
          tests: [
            ChapterTestAhead(
                chapterId: 1,
                title: 'Getallen',
                subjectName: 'Wiskunde',
                on: referenceDay.addDays(6),
                daysUntil: 6,
                finishedTopics: 3,
                totalTopics: 8,
                testedOn: null),
            ChapterTestAhead(
                chapterId: 3,
                title: 'Het skelet',
                subjectName: 'Biologie',
                on: referenceDay,
                daysUntil: 0,
                finishedTopics: null,
                totalTopics: null,
                testedOn: CalendarDay(2026, 8, 20)),
          ],
          onTestDate: (id, title) => asked.add((id, title)),
        ),
      );

      expect(tester.getTopLeft(find.text('Tests coming up')).dy,
          lessThan(tester.getTopLeft(find.text('Booked lessons')).dy));
      expect(find.text('Wiskunde · In 6 days, 31 Aug'), findsOneWidget);
      expect(find.text('Topics done: 3 of 8. No chapter test on record.'),
          findsOneWidget);
      expect(find.text('Biologie · Today, 25 Aug'), findsOneWidget);
      expect(find.text('Chapter test done on 20 Aug.'), findsOneWidget);

      await tester.ensureVisible(find.byTooltip('Change the test date').last);
      await tester.tap(find.byTooltip('Change the test date').last);
      expect(asked, [(3, 'Het skelet')]);
    });

    testWidgets('without a date there is no card about tests', (tester) async {
      await pump(tester, FocusPanel(standing: standing()));

      expect(find.text('Tests coming up'), findsNothing);
    });

    testWidgets('a section stays open when a test appears above it',
        (tester) async {
      final panel = standing(
          weakSpots: [weakSpot(topicId: 1620, title: 'Aanzichten', seen: 7)],
          tutoringSeen: false);
      await pump(tester, FocusPanel(standing: panel, collapsible: true));
      await tester.tap(find.text('Suggested practice'));
      await tester.pumpAndSettle();

      await pump(
        tester,
        FocusPanel(
          standing: panel,
          collapsible: true,
          tests: [
            ChapterTestAhead(
                chapterId: 1,
                title: 'Getallen',
                subjectName: 'Wiskunde',
                on: referenceDay.addDays(6),
                daysUntil: 6,
                finishedTopics: 3,
                totalTopics: 8,
                testedOn: null),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Topics StudyGo suggests'), findsOneWidget);
      expect(find.text('Aanzichten'), findsNothing);
    });

    testWidgets('a topic he gets wrong can say what it is about',
        (tester) async {
      final asked = <(int, String)>[];
      final panel = standing(
          weakSpots: [weakSpot(topicId: 1620, title: 'Aanzichten', seen: 7)]);
      await pump(
          tester,
          FocusPanel(
              standing: panel,
              onAboutTopic: (id, title) => asked.add((id, title))));

      await tester.ensureVisible(find.byTooltip('What is this topic about?'));
      await tester.tap(find.byTooltip('What is this topic about?'));
      expect(asked, [(1620, 'Aanzichten')]);

      await pump(tester, FocusPanel(standing: panel));
      expect(find.byTooltip('What is this topic about?'), findsNothing);
    });

    testWidgets('on a laptop, a lesson nobody signed up for is in sight',
        (tester) async {
      // A parent wants to see it before registering, not a number beside a
      // folded title.
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            upcoming: [
              lesson(
                lessonId: 7,
                title: 'Planten en dieren',
                startsAt: DateTime.utc(2026, 8, 26, 15),
                daysUntil: 1,
              ),
              lesson(
                lessonId: 384,
                title: 'Leren leren',
                startsAt: DateTime.utc(2026, 8, 27, 16),
                daysUntil: 2,
                isPlanned: false,
              ),
            ],
            offered: [
              for (var i = 0; i < 3; i++)
                offer(
                  lessonId: 100 + i,
                  title: 'Lesson $i',
                  startsAt: DateTime.utc(2026, 8, 26 + i, 15),
                  daysUntil: 1 + i,
                ),
            ],
          ),
        ),
        unfold: false,
      );

      expect(find.text('Planten en dieren'), findsOneWidget,
          reason: 'he has to be there');
      expect(find.text('Leren leren'), findsOneWidget);
      expect(find.byType(OfferedLessonTile), findsNWidgets(3));

      await tester.tap(find.text('Available to book'));
      await tester.pumpAndSettle();
      expect(find.byType(OfferedLessonTile), findsNothing);
      expect(find.text('3'), findsOneWidget, reason: 'how many there are');
      expect(find.text('Leren leren'), findsOneWidget, reason: 'each its own');
      await tester.tap(find.text('Recommended, not booked'));
      await tester.pumpAndSettle();
      expect(find.text('Leren leren'), findsNothing);
    });

    testWidgets('on a laptop, a list with no lesson in it waits folded',
        (tester) async {
      await pump(tester, FocusPanel(standing: standing()), unfold: false);

      expect(find.text('Available to book'), findsOneWidget);
      expect(find.text('Nothing else on offer.'), findsNothing);
      expect(find.text('Nothing suggested.'), findsNothing);
      expect(find.text('0'), findsNWidgets(2),
          reason: 'no number at all does not say there is nothing');
    });

    testWidgets('renders a lesson with its length', (tester) async {
      // `duration_in_minutes` reaches the screen only here. `scheduled_lessons`
      // does not report it, so a booked lesson's length is genuinely unknown
      // — which is why this line is the tile's whole reason to differ.
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            offered: [
              offer(startsAt: DateTime.utc(2026, 8, 26, 15), daysUntil: 1),
            ],
          ),
        ),
      );

      expect(find.text('Vlakke figuren'), findsOneWidget);
      expect(find.textContaining('50 min'), findsOneWidget);
      expect(find.textContaining('Wiskunde'), findsOneWidget);
      expect(find.text('Nothing else on offer.'), findsNothing);
    });

    testWidgets('the three lesson lists are disjoint on screen',
        (tester) async {
      // The property `MetricsEngine.offeredLessons` guarantees, asserted
      // where a parent meets it. A lesson under two headings is one they have
      // to reconcile by hand.
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            upcoming: [
              lesson(
                lessonId: 7,
                title: 'Planten en dieren',
                startsAt: DateTime.utc(2026, 8, 26, 15),
                daysUntil: 1,
              ),
            ],
            offered: [
              offer(startsAt: DateTime.utc(2026, 8, 27, 15), daysUntil: 2),
            ],
          ),
        ),
      );

      expect(find.text('Booked lessons'), findsOneWidget);
      expect(find.text('Recommended, not booked'), findsOneWidget);
      expect(find.text('Available to book'), findsOneWidget);
      expect(find.text('Planten en dieren'), findsOneWidget);
      expect(find.text('Vlakke figuren'), findsOneWidget);
    });

    testWidgets('it names the occurrences StudyGo did not date',
        (tester) async {
      // The same gap the booked list names: `upcoming_scheduled_lessons_count`
      // above one means there are more sessions and the payload does not say
      // when. Carried here too, because a parent choosing between lessons
      // cares more about "there are two of these" than one who already booked.
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            offered: [
              offer(
                startsAt: DateTime.utc(2026, 8, 26, 15),
                daysUntil: 1,
                upcomingCount: 2,
              ),
            ],
          ),
        ),
      );

      expect(find.textContaining('2 upcoming in this series'), findsOneWidget);
    });

    testWidgets('every lesson on offer is shown', (tester) async {
      // There was no way to the rest of a list that was cut off.
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            offered: [
              for (var i = 0; i < 6; i++)
                offer(
                  lessonId: 100 + i,
                  title: 'Lesson $i',
                  startsAt: DateTime.utc(2026, 8, 26 + i, 15),
                  daysUntil: 1 + i,
                ),
            ],
          ),
        ),
      );

      expect(find.byType(OfferedLessonTile), findsNWidgets(6));
      expect(find.textContaining('Showing'), findsNothing);
    });
  });

  group('a household with no tutoring', () {
    // Three cards saying "nothing" is the same failure as hiding a card that
    // has something — an empty state answers a question somebody is asking,
    // and this household is not asking it.
    testWidgets('gets no lesson sections at all', (tester) async {
      await pump(tester, FocusPanel(standing: standing(tutoringSeen: false)));

      expectDrawn(tester, 'Weak spots');

      expect(find.text('Booked lessons'), findsNothing);
      expect(find.text('Recommended, not booked'), findsNothing);
      expect(find.text('Available to book'), findsNothing);
    });

    testWidgets('but keeps every other section', (tester) async {
      // The control. Hiding the lesson area must not take the panel with it.
      await pump(tester, FocusPanel(standing: standing(tutoringSeen: false)));

      expect(find.text('Weak spots'), findsOneWidget);
      expect(find.text('Worth going back to'), findsOneWidget);
    });

    testWidgets('a household that uses tutoring still gets the empty states',
        (tester) async {
      // The other side, and the reason this is gated on `tutoringSeen` rather
      // than on the lists being empty: nothing is booked *this week*, which
      // is an answer worth giving.
      await pump(tester, FocusPanel(standing: standing(tutoringSeen: true)));

      expect(find.text('Booked lessons'), findsOneWidget);
      expect(find.text('Nothing booked.'), findsOneWidget);
      expect(find.text('Available to book'), findsOneWidget);
    });
  });

  group('folded on a phone', () {
    // **Five sections of up to five rows is a long scroll.** The panel
    // measured 992dp against an 811dp viewport before the empty case was
    // gated out, and 528dp after — still most of a screen before the analysis
    // starts. On a laptop there is a second column and nothing to fix, which
    // is why this is a parameter rather than a `LayoutBuilder`: the panel
    // occupies half of a wide screen and would read its own constraints as
    // narrow.

    testWidgets('shows the first section and folds the rest', (tester) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            weakSpots: [weakSpot(topicId: 1620, title: 'Aanzichten', seen: 7)],
            // No tutoring, so weak spots is the first section this household
            // has — "open the first" means the first it actually renders.
            tutoringSeen: false,
          ),
          collapsible: true,
        ),
      );

      // Every header is present; only the first section's body is.
      expect(find.text('Weak spots'), findsOneWidget);
      expect(find.text('Worth going back to'), findsOneWidget);
      expect(find.text('Aanzichten'), findsOneWidget);
      expect(find.text('Nothing due a revisit.'), findsNothing);
    });

    testWidgets('opens the first section that has rows, not an empty one',
        (tester) async {
      // Lessons come first because they are perishable — but a household
      // that has had tutoring and has nothing booked this week opened on
      // "Nothing booked." with its weak spots folded underneath.
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            weakSpots: [weakSpot(topicId: 1620, title: 'Aanzichten', seen: 7)],
            upcoming: const [],
            tutoringSeen: true,
          ),
          collapsible: true,
        ),
      );

      expect(find.text('Aanzichten'), findsOneWidget);
      expect(find.text('Nothing booked.'), findsNothing);
      expect(find.text('Booked lessons'), findsOneWidget,
          reason: 'still there to open, folded');
    });

    testWidgets('opening one closes the other', (tester) async {
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            weakSpots: [weakSpot(topicId: 1620, title: 'Aanzichten', seen: 7)],
            // No tutoring, so weak spots is the first section this household
            // has — "open the first" means the first it actually renders.
            tutoringSeen: false,
          ),
          collapsible: true,
        ),
      );

      await tester.tap(find.text('Worth going back to'));
      await tester.pumpAndSettle();

      expect(find.text('Aanzichten'), findsNothing,
          reason: 'the section that was open is now folded');
    });

    testWidgets('a long title in large type keeps its second line',
        (tester) async {
      tester.view.physicalSize = const Size(360, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(
          tester, FocusPanel(standing: standing(), collapsible: true));

      final title = find.text('Recommended, not booked');
      final wanted = (tester.renderObject(title) as RenderBox)
          .getMaxIntrinsicHeight(tester.getSize(title).width);
      final card = find.ancestor(of: title, matching: find.byType(InkWell));
      expect(tester.getSize(card.first).height, greaterThanOrEqualTo(wanted));
    });

    testWidgets('a folded section says how many rows are behind it',
        (tester) async {
      // A closed header that says nothing gives no reason to open it. The
      // number is the rows behind *this* header, not the list total — the
      // total is stated inside by "showing the 5 highest-ranked of 12", and
      // two different numbers out here would read as a disagreement.
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            weakSpots: [
              weakSpot(topicId: 1, title: 'Breuken', seen: 7),
              weakSpot(topicId: 2, title: 'Procenten', seen: 7),
            ],
            tutoringSeen: false,
          ),
          collapsible: true,
        ),
      );

      // Weak spots is first and therefore open; fold it by opening another,
      // and its header should then account for the two rows behind it.
      await tester.tap(find.text('Worth going back to'));
      await tester.pumpAndSettle();

      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('still shows something when the sections get fewer',
        (tester) async {
      // **The store can be replaced underneath this widget.** Restoring a
      // backup, or starting again, can take a household from five sections to
      // three while this State survives — and an index left pointing at the
      // fifth would then match nothing, leaving a screen of headers with
      // no content under it. That is the state the toggle refuses to let
      // anybody reach by tapping, so it must not be reachable by arithmetic
      // either.
      Widget panel({required bool tutoring}) => FocusPanel(
            standing: standing(
              weakSpots: [
                weakSpot(topicId: 1620, title: 'Aanzichten', seen: 7),
              ],
              upcoming: const [],
              tutoringSeen: tutoring,
            ),
            collapsible: true,
          );

      await pump(tester, panel(tutoring: true));
      // Open the last section, which only exists while there is tutoring.
      // `ensureVisible` first: with five headers the last one sits below an
      // 800x600 test viewport, and `tap` only *warns* when it misses — so
      // the first version of this test silently did nothing and passed
      // against the bug it was written for.
      final last = find.text('Suggested practice');
      await tester.ensureVisible(last);
      await tester.pumpAndSettle();
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(find.text('Nothing waiting.'), findsOneWidget,
          reason: 'the tap has to have landed for the rest to mean anything');

      // The same widget position, now with two fewer sections.
      await pump(tester, panel(tutoring: false));

      expect(find.text('Aanzichten'), findsOneWidget,
          reason: 'it falls back to the first section rather than none');
    });

    testWidgets('and the wide layout is untouched', (tester) async {
      // The control. Everything renders at once, as it always did.
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            weakSpots: [weakSpot(topicId: 1620, title: 'Aanzichten', seen: 7)],
            tutoringSeen: false,
          ),
        ),
      );

      expect(find.text('Aanzichten'), findsOneWidget);
      expect(find.text('Nothing due a revisit.'), findsOneWidget);
    });
  });

  group('what a parent reads first', () {
    testWidgets('lessons come before the analysis', (tester) async {
      // Operational before analytical. A lesson happens on Thursday whether
      // or not anybody looked; a weak spot was true last week and will be
      // true tomorrow. Asserted by position, because the ordering is the
      // whole claim and a list of the right widgets in the wrong order would
      // satisfy any `findsOneWidget`.
      await pump(
        tester,
        FocusPanel(
          standing: standing(
            offered: [
              offer(startsAt: DateTime.utc(2026, 8, 27, 15), daysUntil: 2),
            ],
            weakSpots: [weakSpot(topicId: 1620, title: 'Aanzichten')],
          ),
        ),
      );

      final lessons = tester.getTopLeft(find.text('Booked lessons')).dy;
      final available = tester.getTopLeft(find.text('Available to book')).dy;
      final weak = tester.getTopLeft(find.text('Weak spots')).dy;
      final faded = tester.getTopLeft(find.text('Worth going back to')).dy;

      expect(lessons, lessThan(available));
      expect(available, lessThan(weak),
          reason: 'the catalogue used to sit below both analysis panels');
      expect(weak, lessThan(faded));
    });

    testWidgets('and the analysis still leads when there is no tutoring',
        (tester) async {
      await pump(tester, FocusPanel(standing: standing(tutoringSeen: false)));

      final weak = tester.getTopLeft(find.text('Weak spots')).dy;
      final faded = tester.getTopLeft(find.text('Worth going back to')).dy;
      expect(weak, lessThan(faded));
    });
  });
}
