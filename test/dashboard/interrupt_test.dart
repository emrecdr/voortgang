import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/dashboard_screen.dart';
import 'package:voortgang/dashboard/theme.dart';

import '../support/localised.dart';
import '../support/seeded_database.dart';

/// The two alert strips, and the one thing that had already drifted between
/// them.
///
/// They were separate widgets — `_Interrupt` in `header.dart` and `_SyncError`
/// in `dashboard_screen.dart` — identical in colour, icon size, padding and
/// layout, and different in exactly one property nobody chose: one set
/// `bodyMedium`, the other `bodySmall`. Nothing compared them, so nothing
/// could report it.
///
/// That mattered because they are not alternatives. A sync that fails is
/// *why* the data is stale, so the banner and the panel appear together in
/// the ordinary case, stacked, one visibly smaller than the other.
///
/// One widget now serves both, which makes the drift unsayable rather than
/// merely absent. These tests pin the properties that were shared by accident
/// before, so a future split has to break something.
void main() {
  /// Both constructors, rendered side by side under one theme.
  Future<void> pumpBoth(WidgetTester tester) async {
    await tester.pumpWidget(localisedApp(
      home: const Scaffold(
        body: Column(
          children: [
            Interrupt.banner(icon: Icons.sync_problem, text: 'banner'),
            Interrupt.panel(icon: Icons.schedule, text: 'panel'),
          ],
        ),
      ),
    ));
  }

  TextStyle styleOf(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text)).style!;

  testWidgets('on the real screen both strips are set at one size',
      (tester) async {
    // The regression this file exists for, asserted where it happened rather
    // than on two widgets this test built itself. Constructing both
    // constructors and comparing them would pass by construction now that one
    // class serves both — a tautology, not a guard.
    //
    // This finds the strips by how they look, not by their type, so splitting
    // `Interrupt` back into two private widgets fails here instead of
    // quietly restoring 14-against-12.
    final now = DateTime.utc(2026, 8, 25, 12);
    final database =
        await databaseWithOneAttempt(now.subtract(const Duration(days: 5)));
    addTearDown(database.close);

    final theme = AppTheme.light();
    await tester.pumpWidget(localisedApp(
      theme: theme,
      home: DashboardScreen(
        database: database,
        clock: () => now,
        // A failed sync is *why* the store is five days old, so this is the
        // ordinary pairing rather than a contrived one.
        syncError: 'The last sync did not finish (TimeoutException).',
      ),
    ));
    await tester.pumpAndSettle();

    // Either strip colour: the staleness panel is a notice, drawn in the
    // secondary container, and the failed-sync banner a fault.
    final inks = {
      theme.colorScheme.onErrorContainer,
      theme.colorScheme.onSecondaryContainer,
    };
    final strips = tester
        .widgetList<Text>(find.byType(Text))
        .where((t) => inks.contains(t.style?.color))
        .toList();

    // The positive control, and the reason the assertion below means
    // anything: one strip on screen would satisfy "all the same size"
    // perfectly. Both must actually be there — the failed sync and the
    // staleness it caused.
    expect(strips.map((t) => t.data), hasLength(2),
        reason: 'both the banner and the panel must be on screen');

    final sizes = strips.map((t) => t.style?.fontSize).toSet();
    expect(sizes, hasLength(1),
        reason: 'a banner and a panel are the same voice at the same volume; '
            'found sizes $sizes');
  });

  testWidgets('both strips take the theme\'s error colours', (tester) async {
    await pumpBoth(tester);

    final scheme = ThemeData().colorScheme;
    for (final text in ['banner', 'panel']) {
      expect(styleOf(tester, text).color, scheme.onErrorContainer,
          reason: '$text must read against the error container it sits on');
    }
    for (final icon in [Icons.sync_problem, Icons.schedule]) {
      expect(tester.widget<Icon>(find.byIcon(icon)).color,
          scheme.onErrorContainer);
      expect(tester.widget<Icon>(find.byIcon(icon)).size, 18);
    }
  });

  testWidgets('both strips keep the same padding', (tester) async {
    // The other property that was shared by accident rather than by
    // agreement. Two strips stacked with different insets read as two
    // unrelated things, which is the impression the differing type size
    // already gave.
    await pumpBoth(tester);

    EdgeInsets paddingOf(String text) =>
        tester.widget<Container>(find.ancestor(
                of: find.text(text), matching: find.byType(Container)))
            .padding! as EdgeInsets;

    expect(paddingOf('banner'), paddingOf('panel'));
    // Named from the scale rather than as literals, so a change to the
    // rhythm moves both or fails here.
    expect(paddingOf('banner'),
        const EdgeInsets.symmetric(
            horizontal: Gap.section, vertical: Gap.inner + Gap.tight));
  });

  testWidgets('a panel is rounded and a banner is not', (tester) async {
    await pumpBoth(tester);

    BoxDecoration decorationOf(String text) =>
        tester.widget<Container>(find.ancestor(
                of: find.text(text), matching: find.byType(Container)))
            .decoration! as BoxDecoration;

    expect(decorationOf('panel').borderRadius, isNotNull);
    expect(decorationOf('banner').borderRadius, isNull,
        reason: 'a rounded corner against the window edge is a gap, not a '
            'radius');
  });

  testWidgets('a notice is not dressed as a fault', (tester) async {
    // A sign-in that runs out in three days, or numbers a few hours behind,
    // in the same red as a sign-in that has failed read as an alarm.
    await tester.pumpWidget(localisedApp(
      home: const Scaffold(
        body: Interrupt.panel(
            icon: Icons.schedule, text: 'notice', advisory: true),
      ),
    ));

    final scheme = ThemeData().colorScheme;
    expect(styleOf(tester, 'notice').color, scheme.onSecondaryContainer);
    expect(styleOf(tester, 'notice').color, isNot(scheme.onErrorContainer));
    final grounds = tester
        .widgetList<Container>(find.byType(Container))
        .map((c) => (c.decoration as BoxDecoration?)?.color)
        .toList();
    expect(grounds, contains(scheme.secondaryContainer));
    expect(grounds, isNot(contains(scheme.errorContainer)));
  });

  testWidgets('at large text the button goes under the sentence',
      (tester) async {
    // Beside it, at 2x on a 360dp phone, the button kept its width and left
    // the sentence about 160dp: eight lines of a word or two.
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    Future<void> pumpAt(double scale) => tester.pumpWidget(localisedApp(
          home: MediaQuery(
            data: MediaQueryData(
                size: const Size(360, 800),
                textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: Interrupt.panel(
                icon: Icons.error_outline,
                text: 'The StudyGo sign-in has expired. Sign in again to sync.',
                action: (label: 'Sign in', onPressed: () {}),
              ),
            ),
          ),
        ));

    await pumpAt(2.0);
    final sentence = tester.getRect(find.textContaining('has expired'));
    final button = tester.getRect(find.widgetWithText(TextButton, 'Sign in'));
    expect(button.top, greaterThanOrEqualTo(sentence.bottom - 1),
        reason: 'under the sentence, not beside it');

    await pumpAt(1.0);
    final sentence1 = tester.getRect(find.textContaining('has expired'));
    final button1 = tester.getRect(find.widgetWithText(TextButton, 'Sign in'));
    expect(button1.left, greaterThan(sentence1.right - 1),
        reason: 'at ordinary sizes it still sits beside it');
  });
}
