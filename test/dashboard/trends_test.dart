import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/trends.dart';
import 'package:voortgang/metrics/metric_types.dart';
import 'package:voortgang/metrics/reports.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/metrics/trend_types.dart';
import '../support/localised.dart';
import '../support/screen_text.dart';

/// The trends panel, driven from hand-built reports.
///
/// Every report here is constructed rather than computed, which is deliberate:
/// `MetricsEngine` already has 448 tests establishing that it produces the
/// right numbers, and repeating that through a widget would test the engine
/// twice and the rendering once. What is under test in this file is the other
/// half — that a report the engine could genuinely produce reaches the screen
/// as a sentence a parent can act on.
///
/// The tests that matter most are the ones about absence. A trend with too
/// little data behind it, and a period with nothing before it, are both states
/// where the tempting rendering — a zero, a flat line, "down 100%" — is a claim
/// about a child that the data does not support. Several tests below assert
/// that those renderings do *not* appear, which is a shape of test worth
/// keeping even though it is weaker than asserting what does.
void main() {
  // 25 August 2026: the day the plan takes as "a parent opens the app", and
  // the day `trend_types.dart` argues the 28-day window from.
  final reference = _day(2026, 8, 25);

  // 28 days back from it: 29 Jul – 25 Aug, against 1–28 Jul.
  final window = TrendWindow.endingOn(reference, 28);

  group('PeriodSwitcher', () {
    testWidgets('reports the period the user tapped', (tester) async {
      final tapped = <ReportPeriod>[];
      await _pump(
        tester,
        PeriodSwitcher(
          period: ReportPeriod.day,
          onChanged: tapped.add,
        ),
      );

      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();

      expect(tapped, [ReportPeriod.month]);
    });

    testWidgets('shows the period it was given as the selected one', (
      tester,
    ) async {
      await _pump(
        tester,
        PeriodSwitcher(period: ReportPeriod.week, onChanged: (_) {}),
      );

      final button = tester.widget<SegmentedButton<ReportPeriod>>(
        find.byType(SegmentedButton<ReportPeriod>),
      );
      expect(button.selected, {ReportPeriod.week});
    });
  });

  group('the way into the exercise detail', () {
    PeriodTotals totals({
      VoidCallback? onSeeDetail,
      int attempts = 4,
      int topics = 2,
    }) =>
        PeriodTotals(
          onSeeDetail: onSeeDetail,
          report: _report(
            period: ReportPeriod.day,
            firstDay: _day(2026, 8, 25),
            lastDay: _day(2026, 8, 25),
            referenceDay: reference,
            recordStartsOn: _day(2026, 7, 1),
            summary: _summary(
              _day(2026, 8, 25),
              attempts: attempts,
              time: const Duration(minutes: 18),
              questions: attempts == 0 ? 0 : 42,
              correct: attempts == 0 ? 0 : 30,
              incorrect: attempts == 0 ? 0 : 12,
              topics: attempts == 0 ? 0 : topics,
            ),
            comparison: NoBaseline(
              previousBucket: _day(2026, 8, 24),
              previousFirstDay: _day(2026, 8, 24),
              previousLastDay: _day(2026, 8, 24),
              gap: BaselineGap.recordBeginsLater,
            ),
          ),
        );

    testWidgets('says what is behind it, not "see more"', (tester) async {
      // The count is what decides whether it is worth a tap.
      await _pump(tester, totals(onSeeDetail: () {}));
      expect(
        find.textContaining('What he practised — 4 exercises across 2 topics'),
        findsOneWidget,
      );
    });

    testWidgets('names no topics when only a chapter test was done',
        (tester) async {
      // A test belongs to no topic. "Across 0 topics" reads as a fault.
      await _pump(tester, totals(onSeeDetail: () {}, attempts: 1, topics: 0));
      expect(find.text('What he practised — 1 exercise'), findsOneWidget);
    });

    testWidgets('opens the detail when tapped', (tester) async {
      var opened = false;
      await _pump(tester, totals(onSeeDetail: () => opened = true));

      await tester.tap(find.textContaining('What he practised'));
      await tester.pump();
      expect(opened, isTrue);
    });

    testWidgets('is absent when nothing was practised', (tester) async {
      // A row promising detail that opens an empty screen reads as the app
      // having lost the data rather than as there being none.
      await _pump(tester, totals(onSeeDetail: () {}, attempts: 0));
      expectDrawn(tester, 'So far — this day is not over');
      expect(find.textContaining('What he practised'), findsNothing);
    });

    testWidgets('is absent when nobody is listening', (tester) async {
      await _pump(tester, totals());
      expectDrawn(tester, 'So far — this day is not over');
      expect(find.textContaining('What he practised'), findsNothing);
    });
  });

  group('PeriodTotals', () {
    testWidgets('a week that is not over is not called down on a whole one',
        (tester) async {
      PeriodReport<Object> running(ReportPeriod period) => _report(
            period: period,
            firstDay: _day(2026, 8, 24),
            lastDay: _day(2026, 8, 30),
            referenceDay: reference,
            recordStartsOn: _day(2026, 7, 1),
            summary: _summary(_day(2026, 8, 24),
                attempts: 1, time: const Duration(minutes: 12), questions: 9),
            comparison: PeriodChange(
              previousBucket: _day(2026, 8, 17),
              previousFirstDay: _day(2026, 8, 17),
              previousLastDay: _day(2026, 8, 23),
              current: _summary(_day(2026, 8, 24),
                  attempts: 1, time: const Duration(minutes: 12), questions: 9),
              previous: _summary(_day(2026, 8, 17),
                  attempts: 6, time: const Duration(minutes: 36), questions: 4),
            ),
          );

      await _pump(
          tester, PeriodTotals(report: running(ReportPeriod.week)));
      expect(find.text('against 36 minutes in all of last week'),
          findsOneWidget);
      expect(find.text('against 4 questions in all of last week'),
          findsOneWidget);
      expect(find.textContaining('down from'), findsNothing);
      expect(find.textContaining('up from'), findsNothing);

      await _pump(
          tester, PeriodTotals(report: running(ReportPeriod.month)));
      expect(find.text('against 36 minutes in all of last month'),
          findsOneWidget);
      await _pump(tester, PeriodTotals(report: running(ReportPeriod.day)));
      expect(find.text('against 36 minutes yesterday'), findsOneWidget);
    });

    testWidgets('renders both totals against the period before them', (
      tester,
    ) async {
      await _pump(
        tester,
        PeriodTotals(
          report: _report(
            period: ReportPeriod.week,
            firstDay: _day(2026, 8, 17),
            lastDay: _day(2026, 8, 23),
            referenceDay: reference,
            recordStartsOn: _day(2026, 7, 1),
            summary: _summary(
              _day(2026, 8, 17),
              attempts: 4,
              time: const Duration(minutes: 18),
              questions: 42,
              correct: 30,
              incorrect: 12,
            ),
            comparison: PeriodChange(
              previousBucket: _day(2026, 8, 10),
              previousFirstDay: _day(2026, 8, 10),
              previousLastDay: _day(2026, 8, 16),
              current: _summary(
                _day(2026, 8, 17),
                attempts: 4,
                time: const Duration(minutes: 18),
                questions: 42,
                correct: 30,
                incorrect: 12,
              ),
              previous: _summary(
                _day(2026, 8, 10),
                attempts: 6,
                time: const Duration(minutes: 34),
                questions: 30,
                correct: 21,
                incorrect: 9,
              ),
            ),
          ),
        ),
      );

      expect(find.text('17–23 Aug'), findsOneWidget);
      expect(find.text('18'), findsOneWidget);
      expect(find.text('minutes'), findsOneWidget);
      expect(find.text('down from 34 minutes'), findsOneWidget);
      expect(find.text('42'), findsOneWidget);
      expect(find.text('questions'), findsOneWidget);
      expect(find.text('up from 30 questions'), findsOneWidget);
      expect(find.text('Compared with 10–16 Aug.'), findsOneWidget);
      // "How accurate was he this week?" had no answer on the dashboard. The
      // header's own line, with no comparison — a rate against the week
      // before would be the thin-data comparison the trends refuse to make.
      expect(find.text('30 right · 12 wrong · 71%'), findsOneWidget);
    });

    testWidgets('a period with no predecessor shows no comparison at all', (
      tester,
    ) async {
      await _pump(
        tester,
        PeriodTotals(
          report: _report(
            period: ReportPeriod.week,
            firstDay: _day(2026, 8, 17),
            lastDay: _day(2026, 8, 23),
            referenceDay: reference,
            // The record starts inside the previous week, so that week was
            // only half watched and its totals would be a lower bound.
            recordStartsOn: _day(2026, 8, 14),
            summary: _summary(
              _day(2026, 8, 17),
              attempts: 4,
              time: const Duration(minutes: 18),
              questions: 42,
              correct: 30,
              incorrect: 12,
            ),
            comparison: NoBaseline(
              previousBucket: _day(2026, 8, 10),
              previousFirstDay: _day(2026, 8, 10),
              previousLastDay: _day(2026, 8, 16),
              gap: BaselineGap.recordBeginsLater,
            ),
          ),
        ),
      );

      // The totals themselves are still facts and are still shown.
      expect(find.text('18'), findsOneWidget);
      expect(find.text('42'), findsOneWidget);

      // Nothing that would read as a comparison. "down 100%" is the specific
      // sentence this test exists to prevent: a fall to zero that is really
      // "we only started looking on the 14th".
      expect(find.textContaining('from'), findsNothing);
      expect(find.textContaining('down'), findsNothing);
      expect(find.textContaining('up'), findsNothing);
      // A rate appears only as the accuracy line, never as a change.
      final rates = tester
          .widgetList<Text>(find.textContaining('%'))
          .map((t) => t.data ?? '')
          .toList();
      expect(rates, everyElement(contains(' right · ')),
          reason: 'a percentage here must be an accuracy, not a change');

      expect(
        find.text(
          'This app has no record reaching back to 10–16 Aug, so there is '
          'nothing to compare with.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('an empty event set reports nothing rather than zeros', (
      tester,
    ) async {
      await _pump(
        tester,
        PeriodTotals(
          report: _report(
            period: ReportPeriod.day,
            firstDay: reference,
            lastDay: reference,
            referenceDay: reference,
            recordStartsOn: null,
            summary: _summary(reference),
            comparison: NoBaseline(
              previousBucket: _day(2026, 8, 24),
              previousFirstDay: _day(2026, 8, 24),
              previousLastDay: _day(2026, 8, 24),
              gap: BaselineGap.noRecord,
            ),
          ),
        ),
      );

      expect(
        find.text('Nothing has been synced yet, so there is nothing to report.'),
        findsOneWidget,
      );
      // A zero here would be a statement about the child rather than about the
      // app's reach.
      expect(find.text('0'), findsNothing);
      expect(find.text('minutes'), findsNothing);
    });

    testWidgets('a period that has not started says so instead of zeros', (
      tester,
    ) async {
      await _pump(
        tester,
        PeriodTotals(
          report: _report(
            period: ReportPeriod.month,
            firstDay: _day(2026, 9, 1),
            lastDay: _day(2026, 9, 30),
            referenceDay: reference,
            recordStartsOn: _day(2026, 7, 1),
            summary: _summary(_day(2026, 9, 1)),
            comparison: NoBaseline(
              previousBucket: _day(2026, 8, 1),
              previousFirstDay: _day(2026, 8, 1),
              previousLastDay: _day(2026, 8, 31),
              gap: BaselineGap.stillRunning,
            ),
          ),
        ),
      );

      expect(find.text('This month has not started yet.'), findsOneWidget);
      expect(find.text('0'), findsNothing);
    });

    testWidgets('an unfinished period is marked as still running', (
      tester,
    ) async {
      await _pump(
        tester,
        PeriodTotals(
          report: _report(
            period: ReportPeriod.week,
            firstDay: _day(2026, 8, 24),
            lastDay: _day(2026, 8, 30),
            referenceDay: reference,
            recordStartsOn: _day(2026, 7, 1),
            summary: _summary(
              _day(2026, 8, 24),
              attempts: 2,
              time: const Duration(minutes: 9),
              questions: 7,
              correct: 5,
              incorrect: 2,
            ),
            comparison: NoBaseline(
              previousBucket: _day(2026, 8, 17),
              previousFirstDay: _day(2026, 8, 17),
              previousLastDay: _day(2026, 8, 23),
              gap: BaselineGap.recordBeginsLater,
            ),
          ),
        ),
      );

      expect(
        find.text('So far — this week is not over.'),
        findsOneWidget,
      );
    });

    testWidgets('a session shorter than a minute is not rendered as zero', (
      tester,
    ) async {
      await _pump(
        tester,
        PeriodTotals(
          report: _report(
            period: ReportPeriod.day,
            firstDay: reference,
            lastDay: reference,
            referenceDay: reference,
            recordStartsOn: _day(2026, 7, 1),
            summary: _summary(
              reference,
              attempts: 1,
              time: const Duration(seconds: 40),
              questions: 3,
              correct: 2,
              incorrect: 1,
            ),
            comparison: NoBaseline(
              previousBucket: _day(2026, 8, 24),
              previousFirstDay: _day(2026, 8, 24),
              previousLastDay: _day(2026, 8, 24),
              gap: BaselineGap.recordBeginsLater,
            ),
          ),
        ),
      );

      expect(find.text('<1'), findsOneWidget);
      expect(find.text('0'), findsNothing);
    });
  });

  group('SubjectAccuracyTrends', () {
    testWidgets(
      'a subject with one attempt says "not enough practice to say" and is '
      'not charted',
      (tester) async {
        await _pump(
          tester,
          SubjectAccuracyTrends(
            trends: [
              TrendNotEnoughData(
                subjectId: 7,
                subjectName: 'Natuurkunde',
                window: window,
                // One three-question attempt, all wrong. Arithmetically 0%
                // accuracy and a hundred-point collapse — the exact number
                // `trend_types.dart` built a type to stop being printed.
                recent: const TrendSample(
                  attemptCount: 1,
                  questionsAttempted: 3,
                  questionsCorrect: 0,
                ),
                previous: const TrendSample.empty(),
              ),
            ],
          ),
        );

        expect(find.text('Natuurkunde'), findsOneWidget);
        expect(find.text('Not enough practice to say.'), findsOneWidget);
        expect(
          find.text('1 attempt over 3 questions in the 28 days to 25 Aug.'),
          findsOneWidget,
        );

        // No chart, therefore no flat line at zero.
        expect(find.byType(LineChart), findsNothing);
        // And no percentage anywhere: this subject has no accuracy to state.
        expect(find.textContaining('%'), findsNothing);
      },
    );

    testWidgets(
      'a subject with no trend is listed beside one that has, and contributes '
      'no line',
      (tester) async {
        await _pump(
          tester,
          SubjectAccuracyTrends(
            trends: [
              TrendComparison(
                subjectId: 1,
                subjectName: 'Wiskunde',
                window: window,
                recent: const TrendSample(
                  attemptCount: 5,
                  questionsAttempted: 25,
                  questionsCorrect: 17,
                ),
                previous: const TrendSample(
                  attemptCount: 4,
                  questionsAttempted: 25,
                  questionsCorrect: 13,
                ),
              ),
              TrendNotEnoughData(
                subjectId: 7,
                subjectName: 'Natuurkunde',
                window: window,
                recent: const TrendSample(
                  attemptCount: 1,
                  questionsAttempted: 3,
                  questionsCorrect: 0,
                ),
                previous: const TrendSample.empty(),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();

        // The subject with no trend is still on the screen, in words.
        expect(find.text('Natuurkunde'), findsOneWidget);
        expect(find.text('Not enough practice to say.'), findsOneWidget);

        final bars = _chart(tester).lineBarsData;
        expect(bars, hasLength(1), reason: 'only Wiskunde can be plotted');
        expect(bars.single.spots, [const FlSpot(0, 0.52), const FlSpot(1, 0.68)]);

        // The trap: nothing on the chart sits at zero, even though
        // Natuurkunde's one attempt was scored 0/3.
        expect(
          bars.expand((bar) => bar.spots).where((spot) => spot.y == 0),
          isEmpty,
        );
      },
    );

    testWidgets('a subject whose accuracy fell reads as down, with both '
        'numbers', (tester) async {
      await _pump(
        tester,
        SubjectAccuracyTrends(
          trends: [
            TrendComparison(
              subjectId: 1,
              subjectName: 'Wiskunde',
              window: window,
              recent: const TrendSample(
                attemptCount: 5,
                questionsAttempted: 25,
                questionsCorrect: 11,
              ),
              previous: const TrendSample(
                attemptCount: 4,
                questionsAttempted: 25,
                questionsCorrect: 22,
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('44% of 25 questions, down from 88% of 25 questions'),
        findsOneWidget,
      );
      expect(
        _chart(tester).lineBarsData.single.spots,
        [const FlSpot(0, 0.88), const FlSpot(1, 0.44)],
      );

      // The two x positions are named on the chart itself, which is also the
      // proof that it laid out rather than collapsing to nothing.
      expect(find.text('1–28 Jul'), findsOneWidget);
      expect(find.text('29 Jul – 25 Aug'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
    });

    testWidgets('the scale keeps each label on one line in large type',
        (tester) async {
      // Room for the text at one size: "100%" broke into "100" and "%", and
      // with the Mac's own font it did so at the normal size.
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(
        tester,
        SubjectAccuracyTrends(trends: [
          _comparison(
              subjectId: 1,
              subjectName: 'Wiskunde',
              window: window,
              recentCorrect: 11,
              previousCorrect: 22),
        ]),
      );
      await tester.pumpAndSettle();

      for (final label in ['0%', '50%', '100%']) {
        final wanted = (tester.renderObject(find.text(label)) as RenderBox)
            .getMaxIntrinsicWidth(double.infinity);
        expect(tester.getSize(find.text(label)).width,
            greaterThanOrEqualTo(wanted - 0.5),
            reason: label);
      }
    });

    testWidgets('a subject whose accuracy rose reads as up, without praise', (
      tester,
    ) async {
      await _pump(
        tester,
        SubjectAccuracyTrends(
          trends: [
            TrendComparison(
              subjectId: 1,
              subjectName: 'Wiskunde',
              window: window,
              recent: const TrendSample(
                attemptCount: 5,
                questionsAttempted: 25,
                questionsCorrect: 22,
              ),
              previous: const TrendSample(
                attemptCount: 4,
                questionsAttempted: 25,
                questionsCorrect: 11,
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('88% of 25 questions, up from 44% of 25 questions'),
        findsOneWidget,
      );
      expect(
        _chart(tester).lineBarsData.single.spots,
        [const FlSpot(0, 0.44), const FlSpot(1, 0.88)],
      );
      // It reports; it does not congratulate.
      expect(find.textContaining('!'), findsNothing);
      expect(find.textContaining('Well done'), findsNothing);
    });

    testWidgets('colour marks the subject, not the direction', (tester) async {
      // The same two subjects in the same order, with their directions
      // swapped. If a rise were coloured differently from a fall, the two
      // renderings would disagree.
      Future<List<Color?>> render({required bool wiskundeRising}) async {
        await _pump(
          tester,
          SubjectAccuracyTrends(
            trends: [
              _comparison(
                subjectId: 1,
                subjectName: 'Wiskunde',
                window: window,
                recentCorrect: wiskundeRising ? 22 : 11,
                previousCorrect: wiskundeRising ? 11 : 22,
              ),
              _comparison(
                subjectId: 2,
                subjectName: 'Aardrijkskunde',
                window: window,
                recentCorrect: wiskundeRising ? 11 : 22,
                previousCorrect: wiskundeRising ? 22 : 11,
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();
        return _chart(tester).lineBarsData.map((bar) => bar.color).toList();
      }

      final rising = await render(wiskundeRising: true);
      final falling = await render(wiskundeRising: false);

      expect(rising, falling);
      expect(rising.first, isNot(rising.last));
    });

    testWidgets('a subject with nothing to compare against is a single point', (
      tester,
    ) async {
      await _pump(
        tester,
        SubjectAccuracyTrends(
          trends: [
            TrendBaseline(
              subjectId: 1,
              subjectName: 'Wiskunde',
              window: window,
              recent: const TrendSample(
                attemptCount: 3,
                questionsAttempted: 25,
                questionsCorrect: 20,
              ),
              previous: const TrendSample.empty(),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('80% of 25 questions'), findsOneWidget);
      expect(
        find.text('No practice at all in 1–28 Jul to compare with.'),
        findsOneWidget,
      );

      // One point on the recent side and no line reaching back to a zero
      // that was never observed. This is the gap reading as a gap.
      expect(_chart(tester).lineBarsData.single.spots, [const FlSpot(1, 0.8)]);
    });

    testWidgets(
      'a thin earlier stretch is not plotted just because it has a percentage',
      (tester) async {
        await _pump(
          tester,
          SubjectAccuracyTrends(
            trends: [
              TrendBaseline(
                subjectId: 1,
                subjectName: 'Wiskunde',
                window: window,
                recent: const TrendSample(
                  attemptCount: 3,
                  questionsAttempted: 25,
                  questionsCorrect: 20,
                ),
                // One attempt of three questions, all wrong. It has an
                // accuracy — 0% — and layer 5 refused to compare against it.
                previous: const TrendSample(
                  attemptCount: 1,
                  questionsAttempted: 3,
                  questionsCorrect: 0,
                ),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(_chart(tester).lineBarsData.single.spots, [
          const FlSpot(1, 0.8),
        ]);
        expect(
          find.text('Too little practice in 1–28 Jul to compare with.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('a change inside the noise band claims no direction', (
      tester,
    ) async {
      await _pump(
        tester,
        SubjectAccuracyTrends(
          trends: [
            TrendComparison(
              subjectId: 1,
              subjectName: 'Wiskunde',
              window: window,
              recent: const TrendSample(
                attemptCount: 5,
                questionsAttempted: 25,
                questionsCorrect: 14,
              ),
              previous: const TrendSample(
                attemptCount: 4,
                questionsAttempted: 25,
                questionsCorrect: 13,
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('56% of 25 questions, against 52% of 25 questions'),
        findsOneWidget,
      );
      expect(
        find.text('No clear direction at this much practice.'),
        findsOneWidget,
      );
      expect(find.textContaining('down'), findsNothing);
      expect(find.textContaining('up from'), findsNothing);
    });

    testWidgets('practice that is all older than the panel looks is not '
        'called no practice', (tester) async {
      await _pump(
          tester, const SubjectAccuracyTrends(trends: [], anyPractice: true));

      expect(find.text('No practice in the last 56 days.'), findsOneWidget);
      expect(find.textContaining('on record yet'), findsNothing);
    });

    testWidgets('no subjects at all says so rather than drawing empty axes', (
      tester,
    ) async {
      await _pump(tester, const SubjectAccuracyTrends(trends: []));

      expect(
        find.text('No subject has any practice on record yet.'),
        findsOneWidget,
      );
      expect(find.byType(LineChart), findsNothing);
    });

    testWidgets('a screen reader gets the rows and not the chart furniture',
        (tester) async {
      // **The finding this came from was wrong, and the correction is the
      // interesting part.** The suspicion was that the chart is invisible to a
      // screen reader and needs a `semanticLabel`. Walking the tree showed the
      // opposite: every number is already announced, because the rows are the
      // primary rendering and the chart is a summary of them. A label would
      // have duplicated what a reader already hears.
      //
      // What was actually wrong is smaller. `fl_chart` draws its axis titles
      // as real `Text`, so five fragments — two date ranges and three
      // percentages — were read between the subtitle and the first subject, as
      // if they were content. The window is already in the subtitle; the
      // percentages are scale.
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        SubjectAccuracyTrends(trends: [
          _comparison(
            subjectId: 1,
            subjectName: 'Wiskunde',
            window: window,
            recentCorrect: 17,
            previousCorrect: 13,
          ),
        ]),
      );

      // The chart is on screen — otherwise the rest of this proves nothing.
      expect(find.byType(LineChart), findsOneWidget);

      final spoken = _spokenText(tester, find.byType(SubjectAccuracyTrends));

      expect(spoken, contains('Wiskunde'));
      expect(spoken, contains('68% of 25 questions'),
          reason: 'the numbers a reader needs come from the row, not the line');
      expect(spoken, isNot(contains('50%')),
          reason: 'the y-axis scale is furniture, and was being announced');
      expect(spoken, isNot(contains('29 Jul')),
          reason: 'the window is already in the subtitle above');

      handle.dispose();
    });
  });

  group('TrendsSection', () {
    testWidgets('renders the switcher, the totals and the trends together, '
        'and reports a tap', (tester) async {
      final tapped = <ReportPeriod>[];
      await _pump(
        tester,
        TrendsSection(
          onPeriodChanged: tapped.add,
          report: _report(
            period: ReportPeriod.week,
            firstDay: _day(2026, 8, 17),
            lastDay: _day(2026, 8, 23),
            referenceDay: reference,
            recordStartsOn: _day(2026, 7, 1),
            summary: _summary(
              _day(2026, 8, 17),
              attempts: 4,
              time: const Duration(minutes: 18),
              questions: 42,
              correct: 30,
              incorrect: 12,
            ),
            comparison: PeriodChange(
              previousBucket: _day(2026, 8, 10),
              previousFirstDay: _day(2026, 8, 10),
              previousLastDay: _day(2026, 8, 16),
              current: _summary(
                _day(2026, 8, 17),
                attempts: 4,
                time: const Duration(minutes: 18),
                questions: 42,
                correct: 30,
                incorrect: 12,
              ),
              previous: _summary(
                _day(2026, 8, 10),
                attempts: 6,
                time: const Duration(minutes: 34),
                questions: 30,
                correct: 21,
                incorrect: 9,
              ),
            ),
            trends: [
              _comparison(
                subjectId: 1,
                subjectName: 'Wiskunde',
                window: window,
                recentCorrect: 17,
                previousCorrect: 13,
              ),
              TrendNotEnoughData(
                subjectId: 7,
                subjectName: 'Natuurkunde',
                window: window,
                recent: const TrendSample(
                  attemptCount: 1,
                  questionsAttempted: 3,
                  questionsCorrect: 0,
                ),
                previous: const TrendSample.empty(),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('down from 34 minutes'), findsOneWidget);
      expect(
        find.text('28 days to 25 Aug, against the 28 before'),
        findsOneWidget,
      );
      expect(find.text('Wiskunde'), findsOneWidget);
      expect(find.text('Not enough practice to say.'), findsOneWidget);

      await tester.tap(find.text('Day'));
      await tester.pumpAndSettle();
      expect(tapped, [ReportPeriod.day]);
    });
  });

  group('navigation', () {
    // The navigation controls do not read the report's contents, only its
    // period label, so the thinnest valid report is the clearest fixture.
    PeriodReport<CalendarDay> bare() => _report(
          period: ReportPeriod.day,
          firstDay: _day(2026, 8, 23),
          lastDay: _day(2026, 8, 23),
          // Explicit rather than the file-level `reference`: an enclosing
          // group shadows it with a DateTime.
          referenceDay: _day(2026, 8, 25),
          recordStartsOn: _day(2026, 7, 1),
          summary: _summary(_day(2026, 8, 23)),
          comparison: NoBaseline<CalendarDay>(
            previousBucket: _day(2026, 8, 22),
            previousFirstDay: _day(2026, 8, 22),
            previousLastDay: _day(2026, 8, 22),
            gap: BaselineGap.noRecord,
          ),
        );

    testWidgets('no arrows at all when stepping is not offered', (tester) async {
      await _pump(tester, TrendsSection(report: bare(), onPeriodChanged: (_) {}));
      expectDrawn(tester, '23 Aug');
      expect(find.byIcon(Icons.chevron_left), findsNothing);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
    });

    testWidgets('previous reports -1', (tester) async {
      final steps = <int>[];
      await _pump(tester, TrendsSection(
        report: bare(),
        onPeriodChanged: (_) {},
        onStep: steps.add,
      ));
      await tester.tap(find.byIcon(Icons.chevron_left));
      expect(steps, [-1]);
    });

    testWidgets('next is disabled at the forward edge, not hidden',
        (tester) async {
      // A control that vanishes at the edge makes the edge feel like a
      // failure; a greyed one says "you are at the end".
      await _pump(tester, TrendsSection(
        report: bare(),
        onPeriodChanged: (_) {},
        onStep: (_) {},
        canGoForward: false,
      ));
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      final button = tester.widget<IconButton>(
        find.ancestor(
          of: find.byIcon(Icons.chevron_right),
          matching: find.byType(IconButton),
        ),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('next reports +1 when there is somewhere to go', (tester) async {
      final steps = <int>[];
      await _pump(tester, TrendsSection(
        report: bare(),
        onPeriodChanged: (_) {},
        onStep: steps.add,
        canGoForward: true,
      ));
      await tester.tap(find.byIcon(Icons.chevron_right));
      expect(steps, [1]);
    });

    testWidgets('the way back appears only once you have left today',
        (tester) async {
      await _pump(tester, TrendsSection(
        report: bare(),
        onPeriodChanged: (_) {},
        onStep: (_) {},
      ));
      expect(find.byIcon(Icons.today), findsNothing);

      var went = false;
      await _pump(tester, TrendsSection(
        report: bare(),
        onPeriodChanged: (_) {},
        onStep: (_) {},
        onToday: () => went = true,
      ));
      await tester.tap(find.byIcon(Icons.today));
      expect(went, isTrue);
    });
  });

}

/// The chart's data, read from the widget rather than from its painting.
///
/// Asserting on `LineChartBarData.spots` is the only way to say "this subject
/// contributed no line" without rendering to a golden, and a golden would fail
/// on every theme change for reasons that have nothing to do with the claim.
LineChartData _chart(WidgetTester tester) =>
    tester.widget<LineChart>(find.byType(LineChart)).data;

CalendarDay _day(int year, int month, int day) => CalendarDay(year, month, day);

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  localisedApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    ),
  ),
);

/// A trend built from two 25-question stretches, so tests can vary only the
/// thing they are about.
TrendComparison _comparison({
  required int subjectId,
  required String subjectName,
  required TrendWindow window,
  required int recentCorrect,
  required int previousCorrect,
}) => TrendComparison(
  subjectId: subjectId,
  subjectName: subjectName,
  window: window,
  recent: TrendSample(
    attemptCount: 5,
    questionsAttempted: 25,
    questionsCorrect: recentCorrect,
  ),
  previous: TrendSample(
    attemptCount: 4,
    questionsAttempted: 25,
    questionsCorrect: previousCorrect,
  ),
);

PeriodSummary<CalendarDay> _summary(
  CalendarDay bucket, {
  int attempts = 0,
  Duration time = Duration.zero,
  int questions = 0,
  int correct = 0,
  int incorrect = 0,
  int topics = 0,
  int chapters = 0,
}) => PeriodSummary(
  bucket: bucket,
  attemptCount: attempts,
  timeSpent: time,
  questionsAttempted: questions,
  questionsCorrect: correct,
  questionsIncorrect: incorrect,
  topicsPractised: topics,
  chaptersTouched: chapters,
);

/// A report of the shape `MetricsEngine._assemble` produces.
///
/// The bucket is a [CalendarDay] whatever [period] says, because no widget in
/// `trends.dart` reads it — a report states its range through [firstDay] and
/// [lastDay], which is exactly why those two exist on every period.
PeriodReport<CalendarDay> _report({
  required ReportPeriod period,
  required CalendarDay firstDay,
  required CalendarDay lastDay,
  required CalendarDay referenceDay,
  required PeriodSummary<CalendarDay> summary,
  required PeriodComparison<CalendarDay> comparison,
  required CalendarDay? recordStartsOn,
  List<SubjectTrend> trends = const [],
}) {
  final reference = DateTime.utc(
    referenceDay.year,
    referenceDay.month,
    referenceDay.day,
    12,
  );
  return PeriodReport<CalendarDay>(
    period: period,
    bucket: firstDay,
    firstDay: firstDay,
    lastDay: lastDay,
    reference: reference,
    referenceDay: referenceDay,
    summary: summary,
    comparison: comparison,
    subjects: const [],
    topics: const [],
    standing: StandingMetrics(
      reference: reference,
      referenceDay: referenceDay,
      streak: StreakStatus(
        computed: ComputedStreak(
          days: 0,
          referenceDay: referenceDay,
          lastPractisedDay: null,
        ),
      ),
      practiceUnseenThisWeek: false,
      accuracyTrends: trends,
      weakSpots: const [],
      fading: const [],
      notStarted: const [],
      suggestedChapters: const [],
      upcoming: const [],
      offered: const [],
      tutoringSeen: true,
    ),
    recordStartsOn: recordStartsOn,
  );
}

/// Everything a screen reader would announce under [of], joined in order.
///
/// Walked rather than sampled. `find.bySemanticsLabel` answers "is this
/// present", and the question here is the opposite one — what *else* is read
/// out, and where in the order it lands. An assertion that something is
/// absent needs the whole utterance, not a lookup.
String _spokenText(WidgetTester tester, Finder of) {
  final spoken = <String>[];
  void walk(SemanticsNode node) {
    final data = node.getSemanticsData();
    final text = data.label.isNotEmpty ? data.label : data.value;
    if (text.isNotEmpty) spoken.add(text);
    node.visitChildren((child) {
      walk(child);
      return true;
    });
  }

  walk(tester.getSemantics(of));
  return spoken.join(' / ');
}
