import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/backup_flow.dart';
import 'package:voortgang/store/store_backup.dart';
import 'package:voortgang/export/export_service.dart';
import 'package:voortgang/metrics/time_buckets.dart';

void main() {
  _backupNameTests();

  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('studygo-export'));
  tearDown(() => temp.deleteSync(recursive: true));

  ExportService service({List<String>? shared}) => ExportService(
        directory: () async => Directory('${temp.path}/documents'),
        scratch: () async => temp,
        share: (path, subject) async => shared?.add('$subject|$path'),
      );

  test('knows the day of the newest file kept with an extension', () async {
    final svc = service();
    Future<CalendarDay?> newest() => svc.newestKept(StoreBackup.extension);

    expect(await newest(), isNull, reason: 'not even a folder yet');

    for (final name in [
      backupFilename(DateTime(2026, 12, 22)),
      backupFilename(DateTime(2026, 9, 30)),
      'voortgang-2027-01-01.csv',
      'copy of voortgang-2027-01-01.${StoreBackup.extension}',
      '${backupFilename(DateTime(2027, 1, 1))}.part',
    ]) {
      (await svc.fileFor(name)).writeAsBytesSync([1]);
    }
    expect(await newest(), CalendarDay(2026, 12, 22));
  });

  test('knows the last backup, and whether one was saved elsewhere', () async {
    final svc = service();
    expect(await lastBackup(svc), isNull);

    (await svc.fileFor(backupFilename(DateTime(2026, 12, 22))))
        .writeAsBytesSync([1]);
    final made = CalendarDay(2026, 12, 22);
    expect(await lastBackup(svc), (made: made, saved: null, canSave: false));

    await rememberSaved(svc, DateTime(2026, 12, 22));
    expect(await lastBackup(svc), (made: made, saved: made, canSave: false));

    // A newer one that never left does not take the older one's place.
    (await svc.fileFor(backupFilename(DateTime(2026, 12, 25))))
        .writeAsBytesSync([1]);
    expect(await lastBackup(svc),
        (made: CalendarDay(2026, 12, 25), saved: made, canSave: false));
  });

  test('a note that cannot be written is no failed backup', () async {
    final notAFolder = File('${temp.path}/documents')..writeAsStringSync('');
    await rememberSaved(service(), DateTime(2026, 12, 22));
    expect(notAFolder.existsSync(), isTrue);
  });

  group('save', () {
    test('offers the file under its own name, and copies it whole', () async {
      final made = File('${temp.path}/voortgang-2026-12-24.pdf')
        ..writeAsBytesSync([0x25, 0x50, 0x00, 0xFF]);
      final chosen = File('${temp.path}/for school.pdf')
        ..writeAsStringSync('an older report, and a longer one');
      String? offered;
      final svc = ExportService(chooseWhere: (name) async {
        offered = name;
        return chosen.path;
      });

      expect(await svc.save(made), isTrue);
      expect(offered, 'voortgang-2026-12-24.pdf');
      expect(chosen.readAsBytesSync(), [0x25, 0x50, 0x00, 0xFF],
          reason: 'the save window has already asked about replacing');
      expect(made.existsSync(), isTrue, reason: 'a copy, not a move');
    });

    test('says that nothing was saved when nobody picks a place', () async {
      final made = File('${temp.path}/a.pdf')..writeAsBytesSync([1]);
      final svc = ExportService(chooseWhere: (_) async => null);
      expect(await svc.save(made), isFalse);
    });

    test('is on offer on a Mac, and not on a phone', () {
      // A phone's own share sheet already has a way to a folder.
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      expect(ExportService().canSave, isTrue);
      for (final phone in [TargetPlatform.android, TargetPlatform.iOS]) {
        debugDefaultTargetPlatformOverride = phone;
        expect(ExportService().canSave, isFalse, reason: '$phone');
      }
    });
  });

  group('write', () {
    test('writes the bytes it was given, unchanged', () async {
      final file = await service().write('a.csv', [0xEF, 0xBB, 0xBF, 0x61]);
      expect(file.readAsBytesSync(), [0xEF, 0xBB, 0xBF, 0x61]);
    });

    test('reports the real path rather than a promise about Documents',
        () async {
      // The whole point of the class: under the Release sandbox the directory
      // is a container, so the caller must be told where the file actually
      // went instead of being handed a sentence about Documents.
      final file = await service().write('a.csv', [1]);
      expect(file.path, startsWith(temp.path));
      expect(file.existsSync(), isTrue);
    });

    test('overwrites an export of the same name rather than appending',
        () async {
      await service().write('a.csv', [1, 2, 3]);
      final second = await service().write('a.csv', [9]);
      expect(second.readAsBytesSync(), [9]);
    });

    test('creates the directory if it is not there yet', () async {
      final nested = Directory('${temp.path}/deep/deeper');
      final file = await ExportService(scratch: () async => nested)
          .write('a.csv', [1]);
      expect(file.existsSync(), isTrue);
    });

    test('puts an export beside nothing that is kept', () async {
      // A CSV or PDF is plaintext practice data outside the encrypted store,
      // and the documents directory is in the phone's backup — iCloud on
      // iOS, Time Machine for a macOS container. Nothing reads an export back
      // once it is shared, so it goes to scratch space, and a backup, which
      // is encrypted and meant to be kept, stays where it was.
      final svc = service();
      final export = await svc.write('a.csv', [1]);
      final backup = await svc.fileFor('b.voortgang-backup');

      expect(export.parent.path, temp.path);
      expect(backup.path, startsWith('${temp.path}/documents'));
    });

    test('clears exports more than a day old when it writes another',
        () async {
      final now = DateTime.now();
      final stale = File('${temp.path}/voortgang-week-2026-09-01.csv')
        ..writeAsBytesSync([1])
        ..setLastModifiedSync(now.subtract(const Duration(days: 2)));
      final fresh = File('${temp.path}/voortgang-day-2026-10-06.pdf')
        ..writeAsBytesSync([2])
        ..setLastModifiedSync(now.subtract(const Duration(hours: 3)));

      final written = await service().write('voortgang-week-x.csv', [3]);

      expect(stale.existsSync(), isFalse, reason: 'shared long ago, or never');
      expect(fresh.existsSync(), isTrue,
          reason: 'a share sheet may still be reading it');
      expect(written.existsSync(), isTrue);
    });

    test('never clears what is kept', () async {
      final svc = service();
      final backup = await svc.fileFor('voortgang-2026-09-01.voortgang-backup');
      backup
        ..writeAsBytesSync([1])
        ..setLastModifiedSync(DateTime.now().subtract(const Duration(days: 30)));

      await svc.write('voortgang-week-x.csv', [3]);

      expect(backup.existsSync(), isTrue);
    });
  });

  group('share', () {
    test('hands the written path to the share sheet', () async {
      final shared = <String>[];
      final svc = service(shared: shared);
      final file = await svc.write('a.pdf', [1]);
      await svc.share(file, subject: 'Practice report');

      expect(shared.single, 'Practice report|${file.path}');
    });
  });

  group('filenameFor', () {
    test('sorts chronologically, which a Dutch date format would not', () {
      final august = ExportService.filenameFor(
          period: 'week', generatedAt: DateTime(2026, 8, 26), extension: 'csv');
      final september = ExportService.filenameFor(
          period: 'week', generatedAt: DateTime(2026, 9, 2), extension: 'csv');

      expect(august, 'voortgang-week-2026-08-26.csv');
      expect([september, august]..sort(), [august, september]);
    });

    test('period and extension both reach the name', () {
      expect(
        ExportService.filenameFor(
            period: 'month', generatedAt: DateTime(2026, 1, 5), extension: 'pdf'),
        'voortgang-month-2026-01-05.pdf',
      );
    });
  });
}

/// That a backup is named the way every other handed-out file is.
///
/// `backupFilename` used to build its own dated name with a local zero-padder,
/// beside `filenameFor` and landing in the same directory — so one folder held
/// two naming conventions and the ISO-order argument applied to one of them.
void _backupNameTests() {
  test('a backup is named like an export, in the same folder', () {
    final at = DateTime.utc(2026, 3, 7);
    expect(
      backupFilename(at),
      'voortgang-2026-03-07.${StoreBackup.extension}',
      reason: 'the same builder, so the same prefix, stamp and ISO order — '
          'and no period, because a backup is not a report about one',
    );
  });

  test('and carries this app\'s name rather than the one it reads', () {
    // The 2026-09-07 rename updated this file's expectations and missed the
    // production string behind them, so exports kept going out named
    // `studygo-` for three days. A file this app hands a parent says what
    // made it, not what it read.
    for (final period in ['day', 'week', 'month']) {
      final name = ExportService.filenameFor(
        period: period,
        generatedAt: DateTime.utc(2026, 3, 7),
        extension: 'csv',
      );
      expect(name, startsWith('voortgang-'), reason: period);
      expect(name, isNot(contains('studygo')), reason: period);
    }
  });
}
