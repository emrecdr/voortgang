import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/dashboard_screen.dart';
import 'package:voortgang/dashboard/focus.dart';

import '../support/seeded_database.dart';
import '../support/localised.dart';
import '../support/real_fonts.dart';

/// Whether the screens clear the system's own furniture.
///
/// **This is an Android 16 problem and the app targets Android 16.**
/// `flutter.targetSdkVersion` is 36, where edge-to-edge is enforced and
/// `windowOptOutEdgeToEdgeEnforcement` no longer exists — so the window
/// always extends under the navigation bar, and the app has to say where its
/// content stops.
///
/// It was not saying. Flutter reported the inset correctly (`MediaQuery`
/// inside the `Scaffold` body carried `bottom: 24`), but `BoxScrollView`
/// absorbs that padding **only when its own `padding` is null**, and every
/// scroll view here sets one. The absorption was switched off at six call
/// sites by six people writing an ordinary-looking `padding:` argument.
///
/// The measurement that proved it, before the fix: the last panel's bottom
/// edge sat at y=899 on a 915-tall screen — **the same y whether the inset
/// was 24 or 48**. Nothing was responding to it at all. That is what the
/// first test below pins: not a magic number, but that the number *moves*.
///
/// Written against the rendered geometry rather than against `scrollPadding`
/// directly, because the defect was never in the arithmetic. It was in
/// whether anybody called it.
void main() {
  // Each measurement opens its own in-memory store, and a test that compares
  // two insets therefore opens two. Drift's warning is about two databases
  // sharing one executor, which is not what happens here — the same reason
  // `parser_service_test.dart` sets it.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUpAll(loadRealFonts);

  /// A Pixel 8, with [inset] logical pixels reserved at the bottom.
  ///
  /// 24 is a gesture handle and 48 a three-button bar; both are real, and the
  /// second is the one that used to swallow two thirds of a tap target.
  Future<Rect> lastPanelWith(WidgetTester tester, double inset) async {
    tester.view.physicalSize = const Size(412 * 2, 915 * 2);
    tester.view.devicePixelRatio = 2.0;
    tester.view.padding = FakeViewPadding(top: 48, bottom: inset * 2);
    tester.view.viewPadding = FakeViewPadding(top: 48, bottom: inset * 2);
    addTearDown(tester.view.reset);

    final now = DateTime.utc(2026, 8, 25, 12);
    final database = await databaseWithOneAttempt(now);
    addTearDown(database.close);

    await tester.pumpWidget(localisedApp(
      home: DashboardScreen(database: database, clock: () => now),
    ));
    await tester.pumpAndSettle();

    // To the very end, which is the only place the question can be asked.
    await tester.drag(find.byType(ListView), const Offset(0, -4000));
    await tester.pumpAndSettle();

    return tester.getRect(find.byType(FocusPanel));
  }

  testWidgets('the dashboard stops higher when the system reserves more',
      (tester) async {
    final gesture = await lastPanelWith(tester, 24);
    final buttons = await lastPanelWith(tester, 48);

    // The guard, stated as the thing that was false. Before the fix both were
    // 899.0 and this line read `899.0, closeTo(899.0)`.
    expect(buttons.bottom, lessThan(gesture.bottom),
        reason: 'a taller navigation bar has to push the content up');
    expect(gesture.bottom - buttons.bottom, closeTo(24, 1),
        reason: 'by exactly the extra it reserved');
  });

  testWidgets('the last panel clears the navigation bar', (tester) async {
    // The positive half. "It moves" is satisfied by moving the wrong amount
    // or from the wrong place; this says where it has to end up.
    const screenBottom = 915.0;
    for (final inset in [24.0, 48.0]) {
      final rect = await lastPanelWith(tester, inset);
      expect(rect.bottom, lessThanOrEqualTo(screenBottom - inset),
          reason: 'with a ${inset.toInt()}px bar the content must end above '
              'it, not under it');
    }
  });
}
