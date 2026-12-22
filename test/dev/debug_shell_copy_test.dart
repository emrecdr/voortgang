import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/dev/debug_shell.dart';
import 'package:voortgang/store/store_job.dart';
import 'package:voortgang/session/session_cookies.dart';
import 'package:voortgang/session/session_store.dart';

import '../support/tokens.dart';

/// What leaves the debug shell when somebody presses Copy.
///
/// **Added 2026-09-27, when the shell became the way a parent reports back.**
/// Finding where StudyGo keeps reading time means signing in here, browsing to
/// the page that shows it, and sending the result on. The raw response is his
/// data — chapter titles, answers, names — so Copy takes what the shell
/// concluded (the address, the status, the digest) and never the body beneath
/// it, and the address list is copyable at all, which as a row of chips it
/// was not.
void main() {
  const folders = 'https://api.studygo.com/api/v3/folders';
  late List<String> copied;

  setUp(() => copied = []);

  Future<void> pumpShell(
    WidgetTester tester, {
    required String body,
    String observed = folders,
    void Function()? onRequest,
  }) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(MaterialApp(
      home: DebugShell(
        session: SessionCookies({
          StudyGoClient.authCookieName:
              realShapedToken(DateTime.now().add(const Duration(days: 9))),
        }),
        sessionStore: InMemorySessionStore(),
        httpClient: MockClient((_) async {
          onRequest?.call();
          return http.Response(body, 200);
        }),
        database: null,
        databaseFile: null,
        busy: ValueNotifier<StoreJob?>(null),
        endpoints: {observed},
        clock: DateTime.now,
        onBack: () {},
        onLogin: ({void Function(String)? note}) async {},
        onSessionCleared: () {},
        onReport: (_, _) {},
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('copies what a probe found, and never the response itself',
      (tester) async {
    await pumpShell(tester,
        body: '{"chapters":[{"title":"Hoofdstuk Geheim",'
            '"study_time_in_seconds":2430}]}');

    await tester.tap(find.widgetWithText(ActionChip, folders));
    await tester.pumpAndSettle();
    // The body is on screen — reading it here is what the shell is for.
    expect(find.textContaining('Hoofdstuk Geheim'), findsOneWidget);

    await tester.tap(find.byTooltip('Copy, without the raw response'));
    await tester.pump();

    expect(copied, hasLength(1));
    expect(copied.single, contains('chapters[].study_time_in_seconds = 2430'));
    expect(copied.single, isNot(contains('Hoofdstuk Geheim')));
  });

  testWidgets('copies the observed addresses, which chips could not',
      (tester) async {
    await pumpShell(tester, body: '{}');

    await tester.tap(find.byTooltip('Copy the addresses'));
    await tester.pump();

    expect(copied, [folders]);
  });

  testWidgets('a tap on the observed telemetry address sends nothing',
      (tester) async {
    // StudyGo's own page requests it, so the observer lists it beside the
    // addresses a parent is asked to tap.
    const telemetry = 'https://api.studygo.com/api/v3/send_event';
    var requests = 0;
    await pumpShell(tester,
        body: '{}', observed: telemetry, onRequest: () => requests++);

    await tester.tap(find.widgetWithText(ActionChip, telemetry));
    await tester.pumpAndSettle();

    expect(requests, 0);
    expect(find.textContaining('The app never calls it'), findsOneWidget);
  });

  testWidgets('a tap on an observed tracking address sends no token',
      (tester) async {
    // The page loads its tag server from a StudyGo subdomain, so the host
    // check alone lets it through — and a probe carries the live token.
    const tracking = 'https://fwiz.studygo.com/ns.html?id';
    var requests = 0;
    await pumpShell(tester,
        body: '{}', observed: tracking, onRequest: () => requests++);

    await tester.tap(find.widgetWithText(ActionChip, tracking));
    await tester.pumpAndSettle();

    expect(requests, 0);
    expect(find.textContaining('refused'), findsOneWidget);
  });
}
