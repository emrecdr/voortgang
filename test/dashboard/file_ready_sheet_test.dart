import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/file_ready_sheet.dart';
import 'package:voortgang/export/export_service.dart';

import '../support/localised.dart';
import '../support/real_time.dart';

/// What the app says after writing a file the parent is meant to keep.
///
/// Both writers put their output where, on Android, nothing outside the app
/// can open it — a backup in the documents directory, an export in the
/// temporary one. Share is therefore not a convenience but the only way the
/// file leaves the phone — so the assertions here are about the offer still
/// being there when somebody reaches for it.
void main() {
  late List<(String path, String subject)> shared;

  /// How the sheet said it ended.
  FileOutcome? outcome;

  ExportService recordingService({
    Future<String?> Function(String name)? chooseWhere,
  }) {
    shared = [];
    return ExportService(
      directory: () async => Directory.systemTemp,
      share: (path, subject) async => shared.add((path, subject)),
      chooseWhere: chooseWhere,
    );
  }

  Future<void> show(
    WidgetTester tester, {
    required File file,
    bool temporary = false,
    Future<String?> Function(String name)? chooseWhere,
  }) async {
    outcome = null;
    final service = recordingService(chooseWhere: chooseWhere);
    await tester.pumpWidget(localisedApp(
      home: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () async => outcome = await showFileReady(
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
    expect(outcome, FileOutcome.shared);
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
    expect(outcome, FileOutcome.left);
    expect(find.textContaining('voortgang-2026-09-09'), findsNothing);
  });

  group('where the app can ask for a folder', () {
    // The Mac's share menu has no "save to a folder": it offers people and
    // other apps. A backup made there stayed in the sandbox container, where
    // the parent who made it could not find it.
    late Directory dir;
    late File made;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('voortgang_sheet');
      made = File('${dir.path}/voortgang-2026-12-24.voortgang-backup')
        ..writeAsStringSync('the history');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    final saveTo = find.widgetWithText(FilledButton, 'Save to…');

    /// Presses Save, and waits in real time: the copy is real file work.
    Future<void> pressSave(WidgetTester tester, bool Function() done) async {
      await tester.tap(saveTo);
      await pumpUntilReal(tester, done);
      await tester.pumpAndSettle();
    }

    testWidgets('saving comes first, and sharing stays', (tester) async {
      await show(tester, file: made, chooseWhere: (_) async => null);

      expect(saveTo, findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Share'), findsOneWidget);
      expect(find.textContaining('hard to find'), findsOneWidget);
      expect(find.textContaining('on a phone'), findsNothing);
    });

    testWidgets('an export is saved to be kept, not shared', (tester) async {
      await show(tester,
          file: made, temporary: true, chooseWhere: (_) async => null);

      expect(find.textContaining('Save it to keep it'), findsOneWidget);
      expect(find.textContaining('Share it to keep it'), findsNothing);
    });

    testWidgets('puts a copy there and closes', (tester) async {
      final chosen = File('${dir.path}/chosen.voortgang-backup');
      await show(tester, file: made, chooseWhere: (_) async => chosen.path);
      await pressSave(tester, () => saveTo.evaluate().isEmpty);

      expect(chosen.readAsStringSync(), 'the history');
      expect(saveTo, findsNothing);
      expect(outcome, FileOutcome.saved);
    });

    testWidgets('tapped away from, it was not saved', (tester) async {
      await show(tester, file: made, chooseWhere: (_) async => null);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      expect(saveTo, findsNothing);
      expect(outcome, FileOutcome.left);
    });

    testWidgets('stays when nobody picks a place', (tester) async {
      // Backing out of the save window is not a wish to lose the offer.
      var asked = false;
      await show(tester, file: made, chooseWhere: (_) async {
        asked = true;
        return null;
      });
      await pressSave(tester, () => asked);

      expect(saveTo, findsOneWidget);
    });

    testWidgets('says so when it could not be saved, and stays',
        (tester) async {
      await show(tester,
          file: made,
          chooseWhere: (_) async => '${dir.path}/no-such-folder/a.csv');
      final said = find.textContaining('could not be saved there');
      await pressSave(tester, () => said.evaluate().isNotEmpty);

      expect(said, findsOneWidget);
      expect(find.textContaining('no-such-folder'), findsNothing,
          reason: 'the type of the failure, never its message');
      expect(saveTo, findsOneWidget, reason: 'to try another place');
    });
  });

  testWidgets('a phone is offered Share alone', (tester) async {
    await show(tester, file: file);
    expect(find.text('Save to…'), findsNothing);
  });
}
