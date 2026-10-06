import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/dashboard_screen.dart';
import 'package:voortgang/dashboard/header.dart';
import 'package:voortgang/dashboard/theme.dart';

import '../support/localised.dart';
import '../support/seeded_database.dart';

/// How wide the content runs on a wide window.
///
/// Uncapped, a 2240-wide window ran lines of about 950 px and put the period
/// arrows about 900 px from the switcher they belong to. The cap is padding,
/// not a narrower scroll view, so the scrollbar stays at the window's edge and
/// the whole window still scrolls.
void main() {
  Future<void> pumpAt(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final database = await databaseWithOneAttempt(now);
    addTearDown(database.close);
    await tester.pumpWidget(localisedApp(
      home: DashboardScreen(database: database, clock: () => now),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('the dashboard is centred at its cap on a wide window',
      (tester) async {
    await pumpAt(tester, 2240);
    final header = tester.getRect(find.byType(DashboardHeader));

    expect(header.width, lessThanOrEqualTo(screenMaxWidth - 2 * Gap.section));
    expect(header.left, (2240 - screenMaxWidth) / 2 + Gap.section);
    expect(tester.getRect(find.byType(Scrollable).first).width, 2240,
        reason: 'the scroll view still spans the window');
  });

  testWidgets('and a phone is untouched', (tester) async {
    await pumpAt(tester, 390);
    expect(tester.getRect(find.byType(DashboardHeader)).left, Gap.section);
  });

  testWidgets("a drill-down is capped at a reading width", (tester) async {
    await pumpAt(tester, 2240);
    await tester.tap(find.textContaining('What he practised').first);
    await tester.pumpAndSettle();

    final list = find.byType(ListView).last;
    final content = tester.getRect(
        find.descendant(of: list, matching: find.byType(Text)).first);
    expect(content.left,
        greaterThanOrEqualTo((2240 - readingMaxWidth) / 2 + Gap.section));
  });
}
