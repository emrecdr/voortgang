import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:voortgang/dev/debug_shell.dart';
import 'package:voortgang/session/session_store.dart';
import 'package:voortgang/store/store_job.dart';

/// Which code the installed app is.
///
/// Every copy called itself 1.0.0, so "is that fix in the app he is looking
/// at?" had no answer on screen.
void main() {
  Future<void> pumpShell(WidgetTester tester, {String? builtFrom}) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: DebugShell(
        session: null,
        sessionStore: InMemorySessionStore(),
        httpClient: MockClient((_) async => http.Response('', 200)),
        database: null,
        databaseFile: null,
        busy: ValueNotifier<StoreJob?>(null),
        endpoints: const {},
        clock: DateTime.now,
        builtFrom: builtFrom ?? builtFromCommit,
        onBack: () {},
        onLogin: ({void Function(String)? note}) async {},
        onSessionCleared: () {},
        onReport: (_, _) {},
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('Diagnostics names the commit the app was built from',
      (tester) async {
    await pumpShell(tester, builtFrom: '1a2b3c4');
    expect(find.text('Built from: 1a2b3c4'), findsOneWidget);
  });

  testWidgets('and says so when nobody recorded it', (tester) async {
    await pumpShell(tester);
    expect(find.text('Built from: not recorded'), findsOneWidget);
  });

  test('the install script passes the commit under the name the app reads', () {
    // Two spellings of one name, in two languages. A mismatch shows only as
    // "not recorded" in an app somebody already installed.
    final name = RegExp(r"String\.fromEnvironment\('(\w+)'\)")
        .firstMatch(File('lib/dev/debug_shell.dart').readAsStringSync())!
        .group(1);
    expect(File('tool/install_macos.sh').readAsStringSync(),
        contains('--dart-define=$name='));
  });

  test('CI keeps the pictures of a failed golden from where they are written',
      () {
    // Flutter writes them beside the test, not beside the originals. The step
    // pointed at the originals' folder and would have uploaded nothing.
    final uploaded = RegExp(r'^\s+path: (\S+)$', multiLine: true)
        .firstMatch(File('.github/workflows/ci.yml').readAsStringSync())!
        .group(1);
    expect(uploaded, 'test/ui_preview/failures/');
  });
}
