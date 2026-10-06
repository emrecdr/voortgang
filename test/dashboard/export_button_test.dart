import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/export_button.dart';
import 'package:voortgang/export/export_service.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/reports.dart';
import 'package:voortgang/metrics/time_buckets.dart';

import '../support/localised.dart';
import '../support/real_time.dart';

/// What the export menu hands the parent once a file is written.
void main() {
  const engine = MetricsEngine(TimeBuckets(FixedOffsetZone.utc));
  final now = DateTime.utc(2026, 10, 6, 12);

  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('export-button'));
  tearDown(() => temp.deleteSync(recursive: true));

  /// Steps until [until] appears: the export writes a real file.
  Future<void> settleIo(WidgetTester tester, Finder until) async {
    await pumpUntilReal(tester, () => until.evaluate().isNotEmpty);
    // A fixed step, not `pumpAndSettle`: the button's spinner turns until
    // the sheet is closed, so the tree never settles while it is up.
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('an export is offered as not kept, unlike a backup',
      (tester) async {
    // Exports go to scratch space and are cleared a day later, so the sheet
    // must not tell the parent the file is kept inside the app.
    await tester.pumpWidget(localisedApp(
      home: Scaffold(
        body: ExportButton(
          report: engine.dailyReport(const [], now) as PeriodReport<Object>,
          events: const [],
          now: now,
          buckets: engine.buckets,
          service: ExportService(
            directory: () async => Directory('${temp.path}/documents'),
            scratch: () async => temp,
            share: (_, _) async {},
          ),
        ),
      ),
    ));

    await tester.tap(find.byType(ExportButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Every attempt as a spreadsheet'));
    await settleIo(tester, find.textContaining('is ready'));

    expect(find.textContaining('voortgang-attempts-2026-10-06.csv is ready'),
        findsOneWidget);
    expect(find.textContaining('kept inside this app'), findsNothing);
    expect(File('${temp.path}/voortgang-attempts-2026-10-06.csv').existsSync(),
        isTrue,
        reason: 'written to scratch space, not beside the backups');
  });
}
