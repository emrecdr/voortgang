import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:voortgang/export/export_service.dart';
import 'package:voortgang/main.dart';
import 'package:voortgang/session/keystore_queue.dart';
import 'package:voortgang/session/session_store.dart';
import 'package:voortgang/store/store_backup.dart';

import '../support/localised.dart';
import '../support/real_time.dart';
import '../support/screen_text.dart';
import '../support/seeded_database.dart';

/// Making a backup, from the menu to a file in a folder the parent chose.
///
/// `store_backup_test.dart` covers the file. What nothing covered was the
/// path to it: a parent made a backup on the Mac and could not find it, and
/// no test had ever pressed the button. The store is a real encrypted file,
/// as in `restore_test.dart`, and only the database handle is in memory.
void main() {
  late Directory dir;
  late File store;

  const deviceKey =
      '00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff';
  const passphrase = 'een-lange-zin-om-te-onthouden';
  const name = 'voortgang-2026-09-10.${StoreBackup.extension}';

  setUp(() {
    dir = Directory.systemTemp.createTempSync('voortgang_backup');
    FlutterSecureStorage.setMockInitialValues(
        {'voortgang_db_key_v1': deviceKey});
    store = File('${dir.path}/store.sqlite');
    final db = sqlite3.open(store.path);
    db.execute("pragma hexkey = '$deviceKey';");
    db.execute('create table events (body text);');
    db.execute("insert into events values ('the history');");
    db.close();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// Opens the app on a history, with [chosen] behind the save window, and
  /// answers the backup dialog.
  Future<void> backUp(WidgetTester tester, {required File chosen}) async {
    // In the test body, as `restore_test.dart` explains.
    KeystoreQueue.resetForTest();
    final database = await databaseWithOneAttempt(DateTime.utc(2026, 9, 9));
    await tester.pumpWidget(localisedApp(
      home: HomePage(
        sessionStore: InMemorySessionStore(),
        openStore: () async => (database, store),
        clock: () => DateTime.utc(2026, 9, 10),
        export: ExportService(
          directory: () async => Directory('${dir.path}/inside the app'),
          chooseWhere: (_) async => chosen.path,
          share: (_, _) async {},
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Not made yet'), findsOneWidget);
    await tester.tap(find.text('Back up'));
    await tester.pumpAndSettle();
    for (final field in [0, 1]) {
      await tester.enterText(find.byType(TextField).at(field), passphrase);
    }
    await tester.tap(find.widgetWithText(FilledButton, 'Back up'));
    // Another isolate writes the file, which fake time cannot wait for.
    await pumpUntilReal(
        tester, () => find.text('Saved $name').evaluate().isNotEmpty);
    await tester.pumpAndSettle();
  }

  testWidgets('ends as a file the parent chose, that opens again',
      (tester) async {
    final chosen = File('${dir.path}/chosen.${StoreBackup.extension}');
    await backUp(tester, chosen: chosen);

    final saveTo = find.widgetWithText(FilledButton, 'Save to…');
    await tester.tap(saveTo);
    await pumpUntilReal(tester, () => saveTo.evaluate().isEmpty);
    await tester.pumpAndSettle();

    expect(screenText(tester), contains('Backup saved.'));
    expect(StoreBackup.opens(chosen, passphrase), isTrue);
    expect(File('${dir.path}/inside the app/$name').existsSync(), isTrue,
        reason: 'the app keeps its own');

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Saved outside the app on 10 Sep'), findsOneWidget);
  });

  testWidgets('says so when the only copy is inside the app', (tester) async {
    // It said "Backup made" whether or not one had been saved anywhere.
    await backUp(tester, chosen: File('${dir.path}/unused'));
    await tester.tap(find.widgetWithText(TextButton, 'Close'));
    await tester.pumpAndSettle();

    expect(screenText(tester), isNot(contains('Backup saved')));
    expect(screenText(tester), contains('only inside the app'));

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Not made yet'), findsNothing);
    expect(find.text('Last made 10 Sep. Not saved with “Save to…” yet.'),
        findsOneWidget);
  });

  testWidgets('claims nothing about one that was shared', (tester) async {
    await backUp(tester, chosen: File('${dir.path}/unused'));
    await tester.tap(find.widgetWithText(TextButton, 'Share'));
    await tester.pumpAndSettle();

    expect(screenText(tester), contains('Backup made. Keep it somewhere'));
    expect(screenText(tester), isNot(contains('Backup saved')));
  });
}
