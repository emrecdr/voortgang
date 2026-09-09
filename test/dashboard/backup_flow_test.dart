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
