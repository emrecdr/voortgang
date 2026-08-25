import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/export/export_service.dart';

void main() {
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

      expect(august, 'studygo-week-2026-08-26.csv');
      expect([september, august]..sort(), [august, september]);
    });

    test('period and extension both reach the name', () {
      expect(
        ExportService.filenameFor(
            period: 'month', generatedAt: DateTime(2026, 1, 5), extension: 'pdf'),
        'studygo-month-2026-01-05.pdf',
      );
    });
  });
}
