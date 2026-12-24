import 'dart:io';

import 'package:drift/native.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:voortgang/main.dart';
import 'package:voortgang/session/keystore_queue.dart';
import 'package:voortgang/session/session_store.dart';
import 'package:voortgang/store/database.dart';
import 'package:voortgang/store/store_backup.dart';

import '../support/localised.dart';
import '../support/real_time.dart';
import '../support/screen_text.dart';
import '../support/seeded_database.dart';

/// Restoring a backup, driven through the screen a parent actually presses.
///
/// **This path had no test at all, and it is the most destructive one in the
/// app**: it closes the database, renames a file over the store, and resets
/// the state describing what used to be there. `store_backup_test.dart`
/// covers the file mechanics thoroughly — that a backup carries the history,
/// that nothing is written in the clear, that a wrong passphrase is refused.
/// What nothing covered was `main.dart`'s half: which state survives the
/// swap and which does not.
///
/// That gap is not incidental. A restore was unreachable by any test because
/// `_restore` called the native file dialog directly, and no widget test can
/// answer one. The `pickBackup` seam on [HomePage] exists for this file, for
/// the same reason the other five seams on it exist — the composition root's
/// decisions were unreachable, so they went unasserted, and the bug that
/// prompted this was a state reset the path simply forgot to do.
///
/// The store here is a real encrypted SQLite file and the backup is a real
/// one made by [StoreBackup.write]. Only the *database handle* is in memory:
/// `openStore` is injected, so the file on disk is the thing being replaced
/// while the handle the app holds is a fresh empty one. That keeps the file
/// mechanics honest without needing drift to reopen what was restored.
void main() {
  late Directory dir;
  late File store;
  late File backup;

  /// 32 bytes of hex, as `pragma hexkey` takes it.
  const deviceKey =
      '00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff';
  const passphrase = 'een-lange-zin-om-te-onthouden';

  /// What the parent's own device believes its key is.
  ///
  /// `_restore` reads this through `DatabaseKeyStore()`, which it builds
  /// itself rather than taking injected — so the keychain is mocked at the
  /// plugin instead of seamed at the call site. One less parameter on
  /// [HomePage] for a value no test needs to vary.
  const keychainKey = 'voortgang_db_key_v1';

  setUp(() {
    dir = Directory.systemTemp.createTempSync('voortgang_restore');
    FlutterSecureStorage.setMockInitialValues({keychainKey: deviceKey});

    store = File('${dir.path}/store.sqlite');
    final db = sqlite3.open(store.path);
    db.execute("pragma hexkey = '$deviceKey';");
    db.execute('create table events (body text);');
    db.execute("insert into events values ('what was here before');");
    db.close();

    backup = File('${dir.path}/made.${StoreBackup.extension}');
    StoreBackup.write(
      store: store,
      deviceKey: deviceKey,
      passphrase: passphrase,
      destination: backup,
    );
  });

  tearDown(() => dir.deleteSync(recursive: true));

  /// The app, on the first-run screen, with [picked] behind the file dialog.
  ///
  /// The handle is empty every time it is asked for, which is what keeps the
  /// screen on `_firstRun` — and `_firstRun` is the only screen that offers
  /// restoring at all. Restoring over an existing history is deliberately not
  /// on offer, so this is not a shortcut around the UI but the only way in.
  Future<void> launch(
    WidgetTester tester, {
    File? picked,
    AppDatabase Function()? database,
  }) async {
    // In the test body rather than `setUp`, exactly as [KeystoreQueue] says.
    // `_restore` reads the device key through the queue, and a test that ends
    // with one in flight leaves the static tail unresolved — every later
    // keystore call in this file then chains behind a future whose fake clock
    // has stopped and never completes. There is no error to read: the second
    // restore simply never reaches the code that reports what happened, and
    // the failure lands on whatever the screen last said.
    KeystoreQueue.resetForTest();

    await tester.pumpWidget(localisedApp(
      home: HomePage(
        sessionStore: InMemorySessionStore(),
        openStore: () async =>
            ((database ?? () => AppDatabase(NativeDatabase.memory()))(), store),
        clock: () => DateTime.utc(2026, 9, 10),
        pickBackup: () async => picked == null ? null : XFile(picked.path),
      ),
    ));
    await tester.pumpAndSettle();
  }

  /// Types [answer] in the passphrase dialog, and waits for what comes of it.
  Future<void> answerWith(WidgetTester tester, String answer) async {
    await tester.enterText(find.byType(TextField), answer);
    await tester.tap(find.widgetWithText(FilledButton, 'Restore a backup'));
    // Real time, not only frames: the passphrase check and the restore both
    // run on another isolate, which fake time cannot wait for. Every outcome
    // ends in a snackbar, or — for a refused passphrase — in the dialog.
    bool done() =>
        find.byType(SnackBar).evaluate().isNotEmpty ||
        find
            .text('That passphrase does not open this backup.')
            .evaluate()
            .isNotEmpty;
    await pumpUntilReal(tester, done);
    await tester.pumpAndSettle();
  }

  /// Press Restore and answer the passphrase dialog with [answer].
  ///
  /// The two buttons both read "Restore a backup" — the affordance and the
  /// dialog's confirm — so the finder names the widget type as well. A bare
  /// text finder here matches two widgets and fails for a reason that has
  /// nothing to do with restoring.
  Future<void> restoreWith(WidgetTester tester, String answer) async {
    await tester.tap(find.text('Restore a backup'));
    await tester.pumpAndSettle();
    await answerWith(tester, answer);
  }

  testWidgets('is offered on the first-run screen', (tester) async {
    // The premise the rest of the file rests on. If this affordance moves,
    // every test below starts passing or failing for the wrong reason.
    await launch(tester);
    expect(screenText(tester), contains('Nothing to show yet'));
    expect(find.text('Restore a backup'), findsOneWidget);
  });

  testWidgets('replaces the store when the passphrase is right',
      (tester) async {
    await launch(tester, picked: backup);
    await restoreWith(tester, passphrase);

    expect(screenText(tester), contains('Backup restored.'));

    // The file, not the message. A snackbar saying it worked is exactly what
    // a silently-failing restore would also show.
    final restored = sqlite3.open(store.path);
    addTearDown(restored.close);
    restored.execute("pragma hexkey = '$deviceKey';");
    expect(
      restored.select('select body from events;').first['body'],
      'what was here before',
      reason: 'the restored store must open under this device key, not the '
          'passphrase the backup travelled under',
    );
  });

  testWidgets('a store that will not close does not keep the lock', (
      tester) async {
    // `_restore` took the store lock and then closed the store outside any
    // `try`, so a close that threw left every store job — sync, backup, this
    // restore — refused until the app was restarted, with nothing on screen
    // saying why.
    var opened = 0;
    await launch(
      tester,
      picked: backup,
      database: () => opened++ == 0
          ? _RefusesToClose()
          : AppDatabase(NativeDatabase.memory()),
    );
    await restoreWith(tester, passphrase);

    expect(screenText(tester), contains('StateError'),
        reason: 'said, by type, rather than thrown into nowhere');
    expect(find.text('Restore a backup'), findsOneWidget,
        reason: 'offered again, so the lock was released');
  });

  testWidgets('works over a history too, and says what that costs first',
      (tester) async {
    // It was offered on the first-run screen only. A parent who synced before
    // they thought of the backup had no way to it but deleting the store.
    var opened = 0;
    final seeded = await databaseWithOneAttempt(DateTime.utc(2026, 9, 9));
    await launch(
      tester,
      picked: backup,
      database: () =>
          opened++ == 0 ? seeded : AppDatabase(NativeDatabase.memory()),
    );
    expect(screenText(tester), isNot(contains('Nothing to show yet')));

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore a backup'));
    await tester.pumpAndSettle();
    expect(find.textContaining('There is no undo'), findsOneWidget);

    await answerWith(tester, passphrase);
    expect(screenText(tester), contains('Backup restored.'));
    expect(opened, 2);
  });

  testWidgets('says a damaged backup is damaged', (tester) async {
    final bytes = backup.readAsBytesSync();
    backup.writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));

    await launch(tester, picked: backup);
    await restoreWith(tester, passphrase);

    expect(screenText(tester), contains('This backup is damaged'));
  });

  testWidgets('says which failure it was when the passphrase is wrong',
      (tester) async {
    // Far and away the likeliest failure, and the only one a parent can do
    // anything about — so it is told apart from a damaged file rather than
    // folded into the generic message.
    await launch(tester, picked: backup);
    await restoreWith(tester, 'not-the-passphrase');

    final text = screenText(tester);
    expect(text, contains('That passphrase does not open this backup.'));
    expect(text, isNot(contains('Backup restored.')));
    expect(find.byType(AlertDialog), findsOneWidget,
        reason: 'said where it was typed, so it can be typed again');
  });

  testWidgets('says so when the backup is from a newer version',
      (tester) async {
    final newer = File('${dir.path}/newer.sqlite');
    store.copySync(newer.path);
    final raw = sqlite3.open(newer.path)
      ..execute("pragma hexkey = '$deviceKey';")
      ..userVersion = AppDatabase.currentSchema + 1;
    raw.close();
    final picked = File('${dir.path}/newer.${StoreBackup.extension}');
    StoreBackup.write(
      store: newer,
      deviceKey: deviceKey,
      passphrase: passphrase,
      destination: picked,
    );

    await launch(tester, picked: picked);
    await restoreWith(tester, passphrase);

    expect(screenText(tester), contains('a newer version of this app'));
  });

  testWidgets('leaves the store untouched when the file is not a backup',
      (tester) async {
    // **The assertion this file exists for.** `restoreInto` verifies a
    // scratch copy before it renames anything, so a failure has to leave the
    // parent exactly where they were. A restore that half-succeeded would
    // destroy the history it was invoked to protect.
    final junk = File('${dir.path}/notes.${StoreBackup.extension}')
      ..writeAsStringSync('this is not a database');
    final before = store.readAsBytesSync();

    await launch(tester, picked: junk);
    await restoreWith(tester, passphrase);

    // Reported as a refused passphrase, not as a damaged file — and that is
    // honest rather than approximate. At the cipher level the two are the
    // same observation: an encrypted database opened under the wrong key and
    // a file that was never a database both arrive as bytes with no readable
    // SQLite header. `sqlite3mc` cannot tell them apart, so the message names
    // the cause a parent can actually act on instead of inventing a
    // distinction the library did not make.
    expect(screenText(tester),
        contains('That passphrase does not open this backup.'));
    expect(store.readAsBytesSync(), before,
        reason: 'a failed restore must not have touched the store');
    expect(File('${store.path}.restoring').existsSync(), isFalse,
        reason: 'the scratch copy is cleaned up on the failure path');
  });

  testWidgets('does nothing at all when no file is picked', (tester) async {
    // Backing out of the dialog is the common case, and the one where doing
    // anything would be worst: the store is still the parent's only copy.
    final before = store.readAsBytesSync();

    await launch(tester, picked: null);
    await tester.tap(find.text('Restore a backup'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing,
        reason: 'no passphrase is asked for when there is nothing to open');
    expect(store.readAsBytesSync(), before);
  });
}

/// An open store whose close throws, as drift's can when its isolate has gone.
class _RefusesToClose extends AppDatabase {
  _RefusesToClose() : super(NativeDatabase.memory());

  @override
  Future<void> close() async => throw StateError('the isolate has gone');
}
