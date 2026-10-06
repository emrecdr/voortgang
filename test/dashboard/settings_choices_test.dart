import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/dashboard_screen.dart';
import 'package:voortgang/metrics/goal.dart';
import 'package:voortgang/store/database.dart';

import '../support/localised.dart';

/// The two settings pickers say what is set, not only what could be.
///
/// Both listed every choice and marked none, so a parent opening Weekly aim
/// to check what it was had to pick something to find out.
void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester, String setting) async {
    await tester.pumpWidget(localisedApp(home: DashboardScreen(database: db)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(setting));
    await tester.pumpAndSettle();
  }

  /// The labels of the options that are ticked, in the open dialog.
  List<String> ticked(WidgetTester tester) => [
        for (final option in tester.widgetList<SimpleDialogOption>(
            find.byType(SimpleDialogOption)))
          if (find
              .descendant(
                  of: find.byWidget(option), matching: find.byIcon(Icons.check))
              .evaluate()
              .isNotEmpty)
            find
                .descendant(of: find.byWidget(option), matching: find.byType(Text))
                .evaluate()
                .map((e) => (e.widget as Text).data)
                .join(),
      ];

  testWidgets('the weekly aim ticks the aim already set', (tester) async {
    await PreferencesStore(db).setPracticeGoal(PracticeGoal(3));
    await open(tester, 'Weekly aim');
    expect(ticked(tester), ['3 days']);
  });

  testWidgets('and "No aim" when there is none', (tester) async {
    await open(tester, 'Weekly aim');
    expect(ticked(tester), ['No aim']);
  });

  testWidgets('the language ticks a language chosen outright', (tester) async {
    await PreferencesStore(db).setLanguageTag('en');
    await open(tester, 'Language');
    expect(ticked(tester), ['English']);
  });

  testWidgets('and "Follow the device" when none was', (tester) async {
    // The two look the same on an English device, which is why the stored
    // tag is read rather than the locale in force.
    await open(tester, 'Language');
    expect(ticked(tester), ['Follow the device']);
  });

  testWidgets('a ticked option says so to a screen reader', (tester) async {
    await PreferencesStore(db).setPracticeGoal(PracticeGoal(3));
    await open(tester, 'Weekly aim');
    expect(
      tester.getSemantics(find.widgetWithText(SimpleDialogOption, '3 days')),
      isSemantics(
          label: '3 days', isSelected: true, isInMutuallyExclusiveGroup: true),
    );
    expect(
      tester.getSemantics(find.widgetWithText(SimpleDialogOption, '4 days')),
      isSemantics(label: '4 days', isSelected: false),
    );
  });
}
