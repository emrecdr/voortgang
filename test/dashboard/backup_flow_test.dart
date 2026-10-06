import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/backup_flow.dart';

import '../support/localised.dart';

/// The passphrase dialogs, which are the whole of what a parent sees of the
/// backup feature.
///
/// `store_backup_test.dart` proves the file is a copy of the history that
/// this device can no longer open. This proves the parent cannot make one by
/// accident, or make one they will not be able to open either.
void main() {
  /// Opens the new-passphrase dialog and reports what it returned.
  Future<String?> askNew(WidgetTester tester) async {
    String? result;
    var opened = false;
    await tester.pumpWidget(localisedApp(
      home: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () async {
              opened = true;
              result = await BackupFlow.askForNewPassphrase(context);
            },
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    return result;
  }

  Future<void> type(WidgetTester tester, String first, String second) async {
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), first);
    await tester.enterText(fields.at(1), second);
    await tester.pumpAndSettle();
  }

  testWidgets('warns that the passphrase cannot be recovered', (tester) async {
    // The one irreversible thing about the feature, and the app has no
    // recovery path by design -- `database_key.dart` gives up the second copy
    // of the key on purpose. Saying so before the parent commits is the only
    // protection available.
    await askNew(tester);
    expect(find.textContaining('can recover this passphrase'), findsOneWidget);
  });

  testWidgets('refuses a passphrase too short to be worth having',
      (tester) async {
    await askNew(tester);
    await type(tester, 'short', 'short');
    await tester.tap(find.widgetWithText(FilledButton, 'Back up'));
    await tester.pumpAndSettle();

    expect(find.textContaining('at least eight'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget,
        reason: 'the dialog stays open rather than making a weak backup');
  });

  testWidgets('refuses two that do not match', (tester) async {
    // There is no way to check a passphrase later -- it is stored nowhere --
    // so a typo becomes a file nobody can open, found on the day it was
    // needed. Confirming is the only defence there is.
    await askNew(tester);
    await type(tester, 'grandma horse battery', 'grandma horse batteru');
    await tester.tap(find.widgetWithText(FilledButton, 'Back up'));
    await tester.pumpAndSettle();

    expect(find.textContaining('do not match'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('hands back a passphrase that is long enough and agrees',
      (tester) async {
    // The control: without it every assertion above is satisfied by a dialog
    // that never returns anything.
    late Future<String?> pending;
    await tester.pumpWidget(localisedApp(
      home: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => pending = BackupFlow.askForNewPassphrase(context),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await type(tester, 'grandma horse battery', 'grandma horse battery');
    await tester.tap(find.widgetWithText(FilledButton, 'Back up'));
    await tester.pumpAndSettle();

    expect(await pending, 'grandma horse battery');
  });

  testWidgets('says nothing about matching before the first attempt',
      (tester) async {
    // Validation on every keystroke would put "those two do not match" under
    // a field the parent is halfway through typing -- true at that moment,
    // and useless.
    await askNew(tester);
    await type(tester, 'grandma horse battery', 'grandma');
    expect(find.textContaining('do not match'), findsNothing);
  });

  testWidgets('Enter in the first field moves on to the second',
      (tester) async {
    await askNew(tester);
    await tester.tap(find.byType(TextField).at(0));
    tester.testTextInput.enterText('grandma horse battery');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    tester.testTextInput.enterText('typed second');
    await tester.pump();

    expect(
        tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
        'typed second');
  });

  testWidgets('the length rule sits under the field it is about',
      (tester) async {
    // It was the second field's error, so it appeared under "Type it
    // again" — about a field the parent had filled in correctly.
    await askNew(tester);
    final rule = tester.getTopLeft(find.text('Use at least eight characters.'));
    expect(rule.dy, greaterThan(tester.getTopLeft(find.byType(TextField).at(0)).dy));
    expect(rule.dy, lessThan(tester.getTopLeft(find.byType(TextField).at(1)).dy));
  });

  testWidgets('the passphrase can be shown, in both fields', (tester) async {
    await askNew(tester);
    bool obscured(int i) => tester
        .widget<TextField>(find.byType(TextField).at(i))
        .obscureText;
    expect([obscured(0), obscured(1)], [true, true]);

    await tester.tap(find.byTooltip('Show the passphrase'));
    await tester.pump();
    expect([obscured(0), obscured(1)], [false, false]);

    await tester.tap(find.byTooltip('Hide the passphrase'));
    await tester.pump();
    expect([obscured(0), obscured(1)], [true, true]);
  });

  group('restoring', () {
    Future<Future<String?>> ask(
      WidgetTester tester,
      Future<bool> Function(String) opens,
    ) async {
      late Future<String?> pending;
      await tester.pumpWidget(localisedApp(
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () =>
                  pending = BackupFlow.askForPassphrase(context, opens: opens),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return pending;
    }

    testWidgets('a refused passphrase is said in place, and can be retyped',
        (tester) async {
      // It was said in a snackbar after the dialog had closed, so a typo
      // meant picking the file again from the start.
      final pending = await ask(tester, (p) async => p == 'right');

      await tester.enterText(find.byType(TextField), 'wrong');
      await tester.tap(find.widgetWithText(FilledButton, 'Restore a backup'));
      await tester.pumpAndSettle();
      expect(find.text('That passphrase does not open this backup.'),
          findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'right');
      await tester.tap(find.widgetWithText(FilledButton, 'Restore a backup'));
      await tester.pumpAndSettle();
      expect(await pending, 'right');
    });

    testWidgets('says it is working while the check runs', (tester) async {
      // The check stretches the passphrase, a quarter of a second or more.
      final answer = Completer<bool>();
      await ask(tester, (_) => answer.future);
      await tester.enterText(find.byType(TextField), 'right');
      await tester.tap(find.widgetWithText(FilledButton, 'Restore a backup'));
      await tester.pump();

      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(
          tester
              .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Restore a backup'))
              .onPressed,
          isNull,
          reason: 'one check at a time');
      answer.complete(true);
      await tester.pumpAndSettle();
    });
  });

  test('the backup filename is dated, so a second does not replace it', () {
    // A parent with two phones, or one who backs up before each change, ends
    // up with two files rather than one they have to trust.
    expect(
      backupFilename(DateTime(2026, 9, 9)),
      'voortgang-2026-09-09.voortgang-backup',
    );
    expect(
      backupFilename(DateTime(2026, 12, 25)),
      'voortgang-2026-12-25.voortgang-backup',
    );
  });
}
