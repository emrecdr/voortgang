import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/dashboard_screen.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/store/database.dart';

import '../support/localised.dart';

/// The app bar has room for its own name on the narrowest phone.
///
/// **Why this is pinned.** Actions accumulate one at a time and each one looks
/// free. They are not: an `IconButton` is 48 logical pixels, so five of them
/// take 240 of a 320dp screen and the title is handed whatever is left. That
/// happened — the third settings icon squeezed "Progress" into a 48px box,
/// where it rendered as a stub, and the longer Dutch "Voortgang" was worse.
/// Nothing threw; `AppBar` shrinks the title rather than overflowing, so the
/// regression was invisible to every other test in this suite.
///
/// The floor below is deliberately not the measurement: 96px is about what the
/// longer of the two titles needs, and pinning the *actual* number would fail
/// on a font change that harmed nothing. What is being defended is that the
/// name of the app is readable, not that the layout is frozen.
void main() {
  /// The narrowest phone worth supporting — an iPhone SE or a small Android.
  const narrowest = 320.0;

  /// Room enough for "Voortgang" at the app-bar type scale.
  const titleFloor = 96.0;

  testWidgets('the title still fits on a 320dp phone', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    tester.view.physicalSize = const Size(narrowest * 2, 800 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(localisedApp(
      home: DashboardScreen(
        database: db,
        onSync: () async {},
        // Present, because the debug shell's icon is the extra one a
        // development build carries and the tightest case is the real one.
        onOpenDebugShell: () {},
      ),
    ));
    await tester.pump();

    final title = find.descendant(
      of: find.byType(AppBar),
      matching: find.byType(Text),
    );
    final width = tester.getSize(title.first).width;
    expect(
      width,
      greaterThanOrEqualTo(titleFloor),
      reason: 'the app bar gave its title only ${width.toStringAsFixed(0)}px. '
          'An action was probably added as a bare IconButton — put it in the '
          'settings menu instead, which is what that menu is for.',
    );
  });

  testWidgets('the three settings live behind one menu, not three icons',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(localisedApp(
      home: DashboardScreen(database: db, onSync: () async {}),
    ));
    await tester.pump();

    // Opening the menu is how a parent reaches any of them.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Weekly aim'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('PC time'), findsOneWidget);
  });

  testWidgets('the menu says when the last backup was, and takes one back',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    var restored = 0;
    Future<void> openMenu(CalendarDay? lastBackup) async {
      await tester.pumpWidget(localisedApp(
        home: DashboardScreen(
          database: db,
          clock: () => DateTime.utc(2026, 9, 10),
          onBackUp: () async {},
          lastBackup: lastBackup,
          onRestore: () async => restored++,
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
    }

    await openMenu(null);
    expect(find.text('Not made yet'), findsOneWidget);
    await tester.tap(find.text('Back up'));
    await tester.pumpAndSettle();

    await openMenu(CalendarDay(2026, 8, 3));
    expect(find.text('Last made 3 Aug'), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byWidgetPredicate((w) => w is PopupMenuItem),
        matching: find.text('Restore a backup')));
    await tester.pumpAndSettle();
    expect(restored, 1);
  });
}
