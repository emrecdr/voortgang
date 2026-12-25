import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/backup_flow.dart';
import 'package:voortgang/dashboard/dashboard_screen.dart';
import 'package:voortgang/dashboard/theme.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/store/database.dart';

import '../support/localised.dart';
import '../support/seeded_database.dart';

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

  group('the buttons', () {
    // A parent looked at an arrow out of a box and asked where Export was.
    Future<void> pumpAt(WidgetTester tester, double width,
        {bool syncing = false, Future<void> Function()? onSync}) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final db = await databaseWithOneAttempt(DateTime.utc(2026, 9, 9));
      addTearDown(db.close);
      await tester.pumpWidget(localisedApp(
        home: DashboardScreen(
          database: db,
          clock: () => DateTime.utc(2026, 9, 10),
          onSync: onSync ?? () async {},
          syncing: syncing,
        ),
      ));
      // Not `pumpAndSettle`: a sync in flight has a spinner that never does.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Finder inBar(String text) =>
        find.descendant(of: find.byType(AppBar), matching: find.text(text));

    testWidgets('have words where there is room', (tester) async {
      var synced = 0;
      await pumpAt(tester, wideLayoutWidth, onSync: () async => synced++);

      await tester.tap(inBar('Sync now'));
      await tester.pumpAndSettle();
      expect(synced, 1);

      await tester.tap(inBar('Export'));
      await tester.pumpAndSettle();
      expect(find.textContaining('PDF'), findsOneWidget);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await tester.tap(inBar('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Weekly aim'), findsOneWidget);
    });

    testWidgets('are buttons to a screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAt(tester, wideLayoutWidth);
      for (final word in ['Export', 'Sync now', 'Settings']) {
        expect(tester.getSemantics(inBar(word)),
            isSemantics(isButton: true, hasTapAction: true),
            reason: word);
      }
      handle.dispose();
    });

    testWidgets('say that a sync is running', (tester) async {
      await pumpAt(tester, wideLayoutWidth, syncing: true);
      expect(inBar('Syncing…'), findsOneWidget);
      expect(inBar('Sync now'), findsNothing);
    });

    testWidgets('are icons where there is not', (tester) async {
      await pumpAt(tester, wideLayoutWidth - 1);
      for (final word in ['Export', 'Sync now', 'Settings']) {
        expect(inBar(word), findsNothing);
        expect(find.byTooltip(word), findsOneWidget);
      }
    });

    testWidgets('leave the name its room with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpAt(tester, wideLayoutWidth);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(inBar('Progress')).width,
          greaterThanOrEqualTo(titleFloor));
      expect(find.byTooltip('Export'), findsOneWidget);

      await pumpAt(tester, wideLayoutWidth * 2);
      expect(inBar('Export'), findsOneWidget,
          reason: 'a window that has the room has the words');
      expect(tester.getSize(inBar('Progress')).width,
          greaterThanOrEqualTo(titleFloor));
    });
  });

  testWidgets('the menu says when the last backup was, and takes one back',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    var restored = 0;
    Future<void> openMenu(KeptBackup? lastBackup) async {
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

    final made = CalendarDay(2026, 8, 3);
    Future<void> says(KeptBackup backup, String line) async {
      await openMenu(backup);
      expect(find.text(line), findsOneWidget);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
    }

    // The app's own copy goes with the app, so the menu does not let it pass
    // for one that is safe.
    await says((made: made, saved: null, canSave: true),
        'Last made 3 Aug. Not saved with “Save to…” yet.');
    await says((made: made, saved: CalendarDay(2026, 8, 2), canSave: true),
        'Saved outside the app on 2 Aug');

    // A phone hands it to another app and hears nothing back.
    await openMenu((made: made, saved: null, canSave: false));
    expect(find.text('Last made 3 Aug'), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byWidgetPredicate((w) => w is PopupMenuItem),
        matching: find.text('Restore a backup')));
    await tester.pumpAndSettle();
    expect(restored, 1);
  });
}
