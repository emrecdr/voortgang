import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:voortgang/store/database.dart';
import 'package:voortgang/store/store_backup.dart';

/// That a backup is a copy of the history somebody else's device can open,
/// and that nothing on the way there writes it down in the clear.
///
/// **The assertions that matter grep the file**, for the reason
/// `encryption_test.dart` states at length: a pragma that reports a cipher
/// and a connection that accepts a key establish nothing about whether a
/// child's answer is sitting in the bytes. Only reading them back and failing
/// to find it does.
void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('voortgang_backup'));
  tearDown(() => dir.deleteSync(recursive: true));

  const deviceKey =
      '00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff';
  const otherDeviceKey =
      'ffeeddccbbaa99887766554433221100ffeeddccbbaa99887766554433221100';

  /// A stand-in for the thing a backup exists to carry, and to protect.
  const answer = 'de-afstand-van-een-punt';

  bool leaks(File file, String needle) =>
      String.fromCharCodes(file.readAsBytesSync()).contains(needle);

  /// A store with one row in it, encrypted under [key].
  File storeWith(String text, {String key = deviceKey, String name = 'store'}) {
    final file = File('${dir.path}/$name.sqlite');
    final db = sqlite3.open(file.path);
    db.execute("pragma hexkey = '$key';");
    db.execute('create table events (body text);');
    db.execute("insert into events values ('$text');");
    // WAL, as the app runs it — so the backup path is exercised against the
    // shape the store is really in rather than a tidier one.
    db.execute('pragma journal_mode = WAL;');
    db.execute("insert into events values ('$text-second');");
    db.close();
    return file;
  }

  /// How a backup written now is opened: at [StoreBackup.kdfIterations].
  String backupKey(String passphrase) =>
      "pragma kdf_iter = ${StoreBackup.kdfIterations}; pragma key = '$passphrase';";

  String readBack(File file, String keyPragma) {
    final db = sqlite3.open(file.path);
    try {
      db.execute(keyPragma);
      return db.select('select body from events;').first['body'] as String;
    } finally {
      db.close();
    }
  }

  group('writing one', () {
    test('carries the history and never writes it in the clear', () {
      final store = storeWith(answer);
      final backup = File('${dir.path}/out.${StoreBackup.extension}');

      StoreBackup.write(
        store: store,
        deviceKey: deviceKey,
        passphrase: 'grandma horse battery',
        destination: backup,
      );

      expect(backup.existsSync(), isTrue);
      expect(leaks(backup, answer), isFalse,
          reason: 'the snapshot is encrypted at every instant, because '
              '`vacuum into` inherits the source key rather than emitting '
              'plaintext to be encrypted afterwards');
      expect(
        readBack(backup, backupKey('grandma horse battery')),
        answer,
      );
    });

    test('the device key no longer opens it', () {
      // The point of the whole exercise: a backup that only this device could
      // read would not survive this device, which is the event it exists for.
      final store = storeWith(answer);
      final backup = File('${dir.path}/out.${StoreBackup.extension}');

      StoreBackup.write(
        store: store,
        deviceKey: deviceKey,
        passphrase: 'grandma horse battery',
        destination: backup,
      );

      expect(
        () => readBack(backup, "pragma hexkey = '$deviceKey';"),
        throwsA(isA<SqliteException>()),
      );
    });

    test('leaves the live store alone', () {
      // `vacuum into` reads through an ordinary connection, so a backup taken
      // while the app is running must not checkpoint the log or change the
      // journal mode underneath it.
      final store = storeWith(answer);
      final before = store.lengthSync();

      StoreBackup.write(
        store: store,
        deviceKey: deviceKey,
        passphrase: 'grandma horse battery',
        destination: File('${dir.path}/out.${StoreBackup.extension}'),
      );

      expect(readBack(store, "pragma hexkey = '$deviceKey';"), answer);
      expect(store.lengthSync(), before);
    });

    test('an empty passphrase is refused rather than accepted silently', () {
      // `pragma rekey = ''` is how sqlite3mc is told to *remove* encryption.
      // Passed through, an empty box in the UI would hand the parent a
      // plaintext copy of their child's answers and call it a backup.
      final store = storeWith(answer);

      expect(
        () => StoreBackup.write(
          store: store,
          deviceKey: deviceKey,
          passphrase: '',
          destination: File('${dir.path}/out.${StoreBackup.extension}'),
        ),
        throwsArgumentError,
      );
    });

    test('is stretched to the current recommendation, not the library default',
        () {
      // **The backup is the one file meant to leave the device**, so it can
      // be attacked offline, behind a passphrase as short as eight characters.
      // Measured on 2026-09-28: sqlite3mc 2.5.0 derives a passphrase key with
      // PBKDF2-HMAC-SHA256 at 64,007 rounds by default; OWASP's figure for
      // that function is 600,000. A backup written now opens only at the
      // stronger setting — which is the proof it was written with it.
      final store = storeWith(answer);
      final backup = File('${dir.path}/out.${StoreBackup.extension}');
      StoreBackup.write(
        store: store,
        deviceKey: deviceKey,
        passphrase: 'grandma horse battery',
        destination: backup,
      );

      expect(
          readBack(backup, backupKey('grandma horse battery')),
          answer);
      expect(() => readBack(backup, "pragma key = 'grandma horse battery';"),
          throwsA(isA<SqliteException>()),
          reason: 'the library default no longer opens it');
    });

    test('a passphrase with a quote in it is ordinary, not a syntax error', () {
      // Pragmas cannot be parameterised, so these statements are built by
      // concatenation. An apostrophe is what a person types, not what an
      // attacker types.
      final store = storeWith(answer);
      final backup = File('${dir.path}/out.${StoreBackup.extension}');
      const passphrase = "mum's the word";

      StoreBackup.write(
        store: store,
        deviceKey: deviceKey,
        passphrase: passphrase,
        destination: backup,
      );

      expect(readBack(backup, backupKey("mum''s the word")), answer);
    });

    test('one that fails leaves the one made earlier that day', () {
      // Same day, same name. The earlier file went first and the new one was
      // made in its place, so a disk that filled up cost both.
      final store = storeWith(answer);
      final backup = File('${dir.path}/out.${StoreBackup.extension}');
      void make(String key) => StoreBackup.write(
            store: store,
            deviceKey: key,
            passphrase: 'grandma horse battery',
            destination: backup,
          );
      make(deviceKey);

      expect(() => make(otherDeviceKey), throwsA(anything));

      expect(readBack(backup, backupKey('grandma horse battery')), answer);
      expect(
          dir.listSync().where((f) => f.path.startsWith(backup.path)).length, 1,
          reason: 'and nothing half-made beside it');
    });

    test('leaves no file behind when it fails', () {
      // A half-written backup is worse than none: it is a file a parent keeps,
      // believing their history is in it.
      final store = storeWith(answer);
      final backup = File('${dir.path}/out.${StoreBackup.extension}');

      expect(
        () => StoreBackup.write(
          store: store,
          deviceKey: otherDeviceKey,
          passphrase: 'grandma horse battery',
          destination: backup,
        ),
        throwsA(anything),
      );
      expect(backup.existsSync(), isFalse);
    });
  });

  group('putting one back', () {
    /// A backup made on some other device, under [passphrase].
    File backupOf(String text, String passphrase) {
      final origin = storeWith(text, name: 'origin');
      final backup = File('${dir.path}/in.${StoreBackup.extension}');
      StoreBackup.write(
        store: origin,
        deviceKey: deviceKey,
        passphrase: passphrase,
        destination: backup,
      );
      return backup;
    }

    test('becomes the store, readable under this device key', () {
      // The round trip, and with a *different* device key on the way back —
      // which is the real case. A new phone has its own keystore entry.
      final backup = backupOf(answer, 'grandma horse battery');
      final store = storeWith('something-else', key: otherDeviceKey);

      StoreBackup.restoreInto(
        backup: backup,
        store: store,
        passphrase: 'grandma horse battery',
        deviceKey: otherDeviceKey,
      );

      expect(readBack(store, "pragma hexkey = '$otherDeviceKey';"), answer);
    });

    test('one from a newer version of the app is refused, and changes nothing',
        () {
      // Put in place, it would be a store this build cannot open — on the
      // device whose own history it had just replaced.
      final origin = storeWith(answer, name: 'origin');
      final raw = sqlite3.open(origin.path)
        ..execute("pragma hexkey = '$deviceKey';")
        ..userVersion = AppDatabase.currentSchema + 1;
      raw.close();
      final backup = File('${dir.path}/newer.${StoreBackup.extension}');
      StoreBackup.write(
        store: origin,
        deviceKey: deviceKey,
        passphrase: 'grandma horse battery',
        destination: backup,
      );
      final store = storeWith('what was here', key: otherDeviceKey);

      expect(
        () => StoreBackup.restoreInto(
          backup: backup,
          store: store,
          passphrase: 'grandma horse battery',
          deviceKey: otherDeviceKey,
        ),
        throwsA(isA<StoreFromNewerVersion>()),
      );
      expect(readBack(store, "pragma hexkey = '$otherDeviceKey';"),
          'what was here');
    });

    test('a backup written before the stretching still comes back', () {
      // Every backup made before 2026-09-29 was keyed at the library default.
      // Those files exist, on parents' drives, and must keep restoring.
      final origin = storeWith(answer, name: 'origin');
      final backup = File('${dir.path}/old.${StoreBackup.extension}');
      final live = sqlite3.open(origin.path)
        ..execute("pragma hexkey = '$deviceKey';")
        ..execute("vacuum into '${backup.path}';");
      live.close();
      sqlite3.open(backup.path)
        ..execute("pragma hexkey = '$deviceKey';")
        ..execute("pragma rekey = 'old passphrase';")
        ..close();
      final store = storeWith('something-else', key: otherDeviceKey);

      StoreBackup.restoreInto(
        backup: backup,
        store: store,
        passphrase: 'old passphrase',
        deviceKey: otherDeviceKey,
      );

      expect(readBack(store, "pragma hexkey = '$otherDeviceKey';"), answer);
    });

    test('leaves the parent their backup', () {
      // Restoring must not consume the file. A parent who restores onto the
      // wrong device, or restores and then changes their mind, still has it.
      final backup = backupOf(answer, 'grandma horse battery');
      final before = backup.lengthSync();
      final store = storeWith('something-else', key: otherDeviceKey);

      StoreBackup.restoreInto(
        backup: backup,
        store: store,
        passphrase: 'grandma horse battery',
        deviceKey: otherDeviceKey,
      );

      expect(backup.existsSync(), isTrue);
      expect(backup.lengthSync(), before);
      expect(readBack(backup, backupKey('grandma horse battery')), answer);
    });

    test('a wrong passphrase is its own answer, and changes nothing', () {
      // The likeliest failure by far, and the only one with a remedy the
      // parent controls. It must be distinguishable from a corrupt file, and
      // it must not have eaten the store on the way to finding out.
      final backup = backupOf(answer, 'grandma horse battery');
      final store = storeWith('something-else', key: otherDeviceKey);

      expect(
        () => StoreBackup.restoreInto(
          backup: backup,
          store: store,
          passphrase: 'not the passphrase',
          deviceKey: otherDeviceKey,
        ),
        throwsA(isA<BackupPassphraseRejected>()),
      );
      expect(readBack(store, "pragma hexkey = '$otherDeviceKey';"),
          'something-else',
          reason: 'the existing store is untouched until the replacement '
              'has been verified');
    });

    test('a damaged backup is not blamed on the passphrase', () {
      // The right passphrase, refused for ever: nothing told a parent to stop
      // retyping it and look for another copy.
      final origin = storeWith(answer, name: 'origin');
      sqlite3.open(origin.path)
        ..execute("pragma hexkey = '$deviceKey';")
        ..execute('with recursive n(i) as (select 1 union all '
            'select i + 1 from n where i < 400) '
            'insert into events select hex(randomblob(200)) from n;')
        ..close();
      final whole = File('${dir.path}/in.${StoreBackup.extension}');
      StoreBackup.write(
        store: origin,
        deviceKey: deviceKey,
        passphrase: 'grandma horse battery',
        destination: whole,
      );
      final bytes = whole.readAsBytesSync();
      final cut = bytes.sublist(0, bytes.length ~/ 2);
      final changed = [...bytes];
      changed[bytes.length ~/ 2] ^= 0xff;
      final store = storeWith('something-else', key: otherDeviceKey);

      for (final damaged in [cut, changed]) {
        whole.writeAsBytesSync(damaged);
        expect(StoreBackup.opens(whole, 'grandma horse battery'), isTrue,
            reason: 'so the dialog lets the restore say what is wrong');
        expect(StoreBackup.opens(whole, 'another'), isFalse);
        expect(
          () => StoreBackup.restoreInto(
            backup: whole,
            store: store,
            passphrase: 'grandma horse battery',
            deviceKey: otherDeviceKey,
          ),
          throwsA(isA<BackupDamaged>()),
        );
        expect(readBack(store, "pragma hexkey = '$otherDeviceKey';"),
            'something-else');
      }
    });

    test('the rejection carries no message that could quote the passphrase',
        () {
      // The same rule the rest of the app follows for exception text: the
      // statement that failed has the passphrase in it.
      const rejection = BackupPassphraseRejected();
      expect(rejection.toString(), 'BackupPassphraseRejected');
    });

    test('a file that is not a backup at all is refused', () {
      final notABackup = File('${dir.path}/notes.${StoreBackup.extension}')
        ..writeAsStringSync('this is a text file, not a database');
      final store = storeWith('something-else', key: otherDeviceKey);

      expect(
        () => StoreBackup.restoreInto(
          backup: notABackup,
          store: store,
          passphrase: 'grandma horse battery',
          deviceKey: otherDeviceKey,
        ),
        throwsA(anything),
      );
      expect(readBack(store, "pragma hexkey = '$otherDeviceKey';"),
          'something-else');
    });

    test('clears sidecars belonging to the store it replaced', () {
      // A `-wal` left behind describes pages in a file that no longer exists,
      // and the next open reads it as this database's log.
      final backup = backupOf(answer, 'grandma horse battery');
      final store = storeWith('something-else', key: otherDeviceKey);
      File('${store.path}-wal').writeAsBytesSync([0, 1, 2, 3]);
      File('${store.path}-shm').writeAsBytesSync([0, 1, 2, 3]);

      StoreBackup.restoreInto(
        backup: backup,
        store: store,
        passphrase: 'grandma horse battery',
        deviceKey: otherDeviceKey,
      );

      expect(File('${store.path}-wal').existsSync(), isFalse);
      expect(File('${store.path}-shm').existsSync(), isFalse);
      expect(readBack(store, "pragma hexkey = '$otherDeviceKey';"), answer);
    });
  });

  group('in the background', () {
    // The point of the two variants is the isolate they leave. A synchronous
    // write blocks the caller's event loop for its whole length — the
    // stretched passphrase alone is a quarter of a second — so a timer on the
    // calling isolate cannot fire until it is over. Off the isolate, it keeps
    // turning. Counted rather than timed, so a slow machine cannot fail it.
    Future<int> ticksDuring(Future<void> Function() work) async {
      var ticks = 0;
      final timer =
          Timer.periodic(const Duration(milliseconds: 5), (_) => ticks++);
      try {
        await work();
      } finally {
        timer.cancel();
      }
      return ticks;
    }

    test('a backup leaves the calling isolate free, and opens as one', () async {
      final store = storeWith(answer);
      final backup = File('${dir.path}/made.${StoreBackup.extension}');

      final ticks = await ticksDuring(() => StoreBackup.writeInBackground(
            store: store,
            deviceKey: deviceKey,
            passphrase: 'pass',
            destination: backup,
          ));

      expect(ticks, greaterThan(5));
      expect(readBack(backup, backupKey('pass')), answer);
    });

    test('a restore leaves it free too, and a refusal keeps its type',
        () async {
      final backup = File('${dir.path}/made.${StoreBackup.extension}');
      StoreBackup.write(
        store: storeWith(answer),
        deviceKey: deviceKey,
        passphrase: 'pass',
        destination: backup,
      );
      final target = storeWith('before', key: otherDeviceKey, name: 'target');

      final ticks = await ticksDuring(() => StoreBackup.restoreIntoInBackground(
            backup: backup,
            store: target,
            passphrase: 'pass',
            deviceKey: otherDeviceKey,
          ));
      expect(ticks, greaterThan(5));
      expect(readBack(target, "pragma hexkey = '$otherDeviceKey';"), answer);

      // Copied back across the isolate, not wrapped in a RemoteError: the
      // restore screen tells this one apart from every other failure.
      await expectLater(
        StoreBackup.restoreIntoInBackground(
          backup: backup,
          store: target,
          passphrase: 'wrong',
          deviceKey: otherDeviceKey,
        ),
        throwsA(isA<BackupPassphraseRejected>()),
      );
    });
  });

  group('opens', () {
    // The check the restore dialog runs before anything is touched, so a
    // wrong passphrase is said in the dialog and does not send the parent
    // back to pick the file again.
    File made(String passphrase) {
      final backup = File('${dir.path}/made.${StoreBackup.extension}');
      StoreBackup.write(
        store: storeWith(answer),
        deviceKey: deviceKey,
        passphrase: passphrase,
        destination: backup,
      );
      return backup;
    }

    test('says yes to the passphrase it was written with', () {
      expect(StoreBackup.opens(made('pass'), 'pass'), isTrue);
    });

    test('and no to any other, leaving the file as it was', () {
      final backup = made('pass');
      final before = backup.readAsBytesSync();
      expect(StoreBackup.opens(backup, 'wrong'), isFalse);
      expect(StoreBackup.opens(backup, 'pass'), isTrue);
      expect(backup.readAsBytesSync(), before,
          reason: 'a check, not a step of the restore: nothing is rewritten');
    });

    test('opens a backup from before the stretching was raised', () {
      final legacy = File('${dir.path}/legacy.${StoreBackup.extension}');
      final db = sqlite3.open(legacy.path);
      db.execute('pragma kdf_iter = ${StoreBackup.legacyKdfIterations};');
      db.execute("pragma key = 'pass';");
      db.execute('create table events (body text);');
      db.close();

      expect(StoreBackup.opens(legacy, 'pass'), isTrue);
      expect(StoreBackup.opens(legacy, 'wrong'), isFalse);
    });

    test('says no to a file that is not a database at all', () {
      final junk = File('${dir.path}/notes.${StoreBackup.extension}')
        ..writeAsStringSync('this is not a database');
      expect(StoreBackup.opens(junk, 'pass'), isFalse);
    });

    test('in the background, with the same answer', () async {
      final backup = made('pass');
      expect(await StoreBackup.opensInBackground(backup, 'pass'), isTrue);
      expect(await StoreBackup.opensInBackground(backup, 'wrong'), isFalse);
    });
  });
}
