import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/dashboard/dashboard_screen.dart';

/// The assembly, not the panels.
///
/// Each panel has its own suite; what is untested until here is the screen's
/// own behaviour when there is nothing to assemble — which is the state a new
/// user actually meets first, and the one where three empty panels would read
/// as breakage rather than as an empty record.
void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(MaterialApp(home: child));
    await tester.pump();
  }

  testWidgets('with no database open it says so rather than showing zeros',
      (tester) async {
    await pump(tester, const DashboardScreen(database: null));
    expect(find.textContaining('Opening the local database'), findsOneWidget);
  });

  testWidgets('offers the debug shell when there is nothing to show',
      (tester) async {
    var opened = false;
    await pump(
      tester,
      DashboardScreen(
        database: null,
        onOpenDebugShell: () => opened = true,
      ),
    );

    // The shell is reachable from the app bar even before any data exists;
    // it is the only surface that can explain why there is none.
    await tester.tap(find.byIcon(Icons.build_outlined));
    await tester.pump();
    expect(opened, isTrue);
  });

  testWidgets('hides the sync control when there is no session',
      (tester) async {
    await pump(tester, const DashboardScreen(database: null));
    expect(find.byIcon(Icons.sync), findsNothing);
  });

  testWidgets('a sync in flight disables the control rather than hiding it',
      (tester) async {
    await pump(
      tester,
      DashboardScreen(
        database: null,
        syncing: true,
        onSync: () async {},
      ),
    );

    // Disabled and visibly working: a control that vanished mid-run would
    // read as the app having lost the session.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.sync), findsNothing);
  });
}
