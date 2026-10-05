import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/file_ready_sheet.dart';
import 'package:voortgang/export/export_service.dart';

import '../support/localised.dart';

/// What the app says after writing a file the parent is meant to keep.
///
/// Both writers put their output where, on Android, nothing outside the app
/// can open it — a backup in the documents directory, an export in the
/// temporary one. Share is therefore not a convenience but the only way the
/// file leaves the phone — so the assertions here are about the offer still
/// being there when somebody reaches for it.
void main() {
  late List<(String path, String subject)> shared;

  ExportService recordingService() {
    shared = [];
    return ExportService(
      directory: () async => Directory.systemTemp,
      share: (path, subject) async => shared.add((path, subject)),
    );
  }

  Future<void> show(WidgetTester tester,
      {required File file, bool temporary = false}) async {
    final service = recordingService();
    await tester.pumpWidget(localisedApp(
      home: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => showFileReady(
              context,
              file: file,
              service: service,
              subject: 'StudyGo practice',
              temporary: temporary,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  final file = File('/tmp/voortgang-2026-09-09.voortgang-backup');

  testWidgets('names the file it wrote', (tester) async {
    await show(tester, file: file);
    expect(
      find.textContaining('voortgang-2026-09-09.voortgang-backup'),
      findsOneWidget,
    );
  });

  testWidgets('says why sharing is the point, not a nicety', (tester) async {
    // The fact that decides whether the file is any use, and the one nothing
    // on screen would otherwise tell them: it is inside the app.
    await show(tester, file: file);
    expect(find.textContaining('kept inside this app'), findsOneWidget);
  });

  testWidgets('says an export is not kept, and that another is easy',
      (tester) async {
    // An export lives in scratch space and is cleared a day later, so "it is
    // kept inside this app" would be untrue of it — and a parent who closes
    // the sheet on that promise has nowhere to find it. What is true is that
    // a new one is a tap away, unlike a backup.
    await show(tester,
        file: File('/tmp/voortgang-week-2026-10-06.csv'), temporary: true);
    expect(find.textContaining('voortgang-week-2026-10-06.csv is ready'),
        findsOneWidget);
    expect(find.textContaining('does not keep exports'), findsOneWidget);
    expect(find.textContaining('kept inside this app'), findsNothing);
  });

  testWidgets('is still there a minute later', (tester) async {
    // **The regression this exists to stop.** It was a snackbar with an
    // eight-second `SnackBarAction`. Miss the tap on an export and it had to
    // be run again; miss it on a backup and the parent keeps a file they
    // believe protects their history, in the one place a dead phone takes
    // with it. Eight seconds is not a deadline for that decision.
    await show(tester, file: file);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();

    expect(find.textContaining('voortgang-2026-09-09'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Share'), findsOneWidget);
  });

  testWidgets('hands the file and the subject to the share sheet',
      (tester) async {
    await show(tester, file: file);
    await tester.tap(find.widgetWithText(FilledButton, 'Share'));
    await tester.pumpAndSettle();

    expect(shared, [(file.path, 'StudyGo practice')]);
  });

  testWidgets('closes itself once the file has been handed over',
      (tester) async {
    // Leaving it up would read as the share not having happened, and invite a
    // second one.
    await show(tester, file: file);
    await tester.tap(find.widgetWithText(FilledButton, 'Share'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FilledButton, 'Share'), findsNothing);
  });

  testWidgets('can be dismissed without sharing', (tester) async {
    // Trapping somebody in a sheet to make them share a file would be worse
    // than the problem it solves.
    await show(tester, file: file);
    // 'Close', not 'Done'. This used to borrow `doneSigningIn` — the login
    // WebView's button — which tied the wording of a file-ready sheet to the
    // sign-in flow in both languages.
    await tester.tap(find.widgetWithText(TextButton, 'Close'));
    await tester.pumpAndSettle();

    expect(shared, isEmpty);
    expect(find.textContaining('voortgang-2026-09-09'), findsNothing);
  });
}
