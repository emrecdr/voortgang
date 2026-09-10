import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/backup_flow.dart';
import 'package:voortgang/store/store_backup.dart';
import 'package:voortgang/export/export_service.dart';

void main() {
  _backupNameTests();

  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('studygo-export'));
  tearDown(() => temp.deleteSync(recursive: true));

  ExportService service({List<String>? shared}) => ExportService(
        directory: () async => temp,
        share: (path, subject) async => shared?.add('$subject|$path'),
      );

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
      final file = await ExportService(directory: () async => nested)
          .write('a.csv', [1]);
      expect(file.existsSync(), isTrue);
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
