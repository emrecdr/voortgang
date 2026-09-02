import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/nestwatch/earned.dart';
import 'package:voortgang/nestwatch/nestwatch_dialog.dart';
import 'package:voortgang/nestwatch/nestwatch_session_store.dart';
import 'package:voortgang/store/database.dart';

import '../support/localised.dart';
import '../support/screen_text.dart';

/// The linking dialog, which is the only surface a parent uses to opt in.
///
/// **The keystore is faked, and the first draft of this file wrongly said it
/// need not be.** Unlinking clears the stored cookie, so it reaches
/// `flutter_secure_storage`, which has no platform implementation under
/// `flutter test` — the call threw, `_unlink` abandoned its own second half,
/// and the dialog was left mid-flight. Two tests failed for one reason and
/// neither failure named it. Redeeming a link needs a live server, which the
/// end-to-end probe covers against a real Nestwatch.
void main() {
  late AppDatabase db;
  late Map<String, String> keychain;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    keychain = {};
  });
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester, {Locale? locale}) async {
    await tester.pumpWidget(localisedApp(
      locale: locale ?? const Locale('en'),
      home: Scaffold(
        body: NestwatchDialog(
          database: db,
          sessions: NestwatchSessionStore(_FakeSecureStorage(keychain)),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  group('before anything is linked', () {
    testWidgets('it says so, and offers the paste field', (tester) async {
      await open(tester);
      final text = screenText(tester);
      expect(text, contains('Not linked'));
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Link'), findsOneWidget);
      // Nothing to unlink from yet.
      expect(find.text('Unlink'), findsNothing);
    });

    testWidgets('the practice bar is hidden until there is a Nestwatch',
        (tester) async {
      // A bar with nothing to send to is a setting that does nothing, and a
      // control that does nothing is worse than an absent one.
      await open(tester);
      expect(screenText(tester), isNot(contains('Questions needed')));
    });

    testWidgets('junk in the field is refused with an explanation naming the #',
        (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'https://192.168.1.5:8443');
      await tester.tap(find.text('Link'));
      await tester.pumpAndSettle();

      final text = screenText(tester);
      expect(text, contains('does not look like a Nestwatch link'));
      // The fragment is the part a careless copy drops, so the message names it.
      expect(text, contains('#'));
    });

    testWidgets('a link without the fingerprint fragment is refused too',
        (tester) async {
      // Verified first contact is the point; there is no trust-on-first-use
      // fallback to degrade to.
      await open(tester);
      await tester.enterText(
        find.byType(TextField),
        'https://192.168.31.105:8443/p/9MNTV0MWJ25C36J0',
      );
      await tester.tap(find.text('Link'));
      await tester.pumpAndSettle();
      expect(screenText(tester), contains('does not look like a Nestwatch link'));
    });
  });

  group('once linked', () {
    setUp(() => PreferencesStore(db).setNestwatchPairing(
          authority: '192.168.31.105:8443',
          fingerprint: 'D3:CA:F7:C7:0A:2D:50:F3:67:9C:94:A1:A6:67:DE:2E'
              ':F5:53:EE:25:56:BA:4D:BA:35:FA:56:2B:80:21:5D:65',
        ));

    testWidgets('it names the machine and offers to unlink', (tester) async {
      await open(tester);
      expect(screenText(tester), contains('192.168.31.105:8443'));
      expect(find.text('Unlink'), findsOneWidget);
      expect(find.text('Link'), findsNothing);
    });

    testWidgets('the bar shows the default and steps by five', (tester) async {
      await open(tester);
      expect(find.text('${EarnedProgress.defaultQuestions}'), findsOneWidget);

      await tester.tap(find.byTooltip('+5'));
      await tester.pumpAndSettle();
      expect(find.text('${EarnedProgress.defaultQuestions + 5}'), findsOneWidget);
      expect(await PreferencesStore(db).earnQuestions(),
          EarnedProgress.defaultQuestions + 5);
    });

    testWidgets('unlinking forgets the machine, the cookie, and today',
        (tester) async {
      keychain['nestwatch_session_v1'] = 'hh_session=secret';
      await PreferencesStore(db).setEarnGrantedOn('2026-09-02');
      await open(tester);
      await tester.tap(find.text('Unlink'));
      await tester.pumpAndSettle();

      // The screen first, deliberately: `_unlink` writes on microtasks that
      // schedule no frame, so asserting the store directly can read the old
      // value while the writes are still in flight. Waiting for the unlinked
      // *text* waits for `_load()`, which cannot run until they have landed —
      // an earlier draft split this into a second test that raced exactly
      // there and passed only in isolation.
      expect(screenText(tester), contains('Not linked'));
      expect(await PreferencesStore(db).nestwatchPairing(), isNull);
      // Both halves, or the leftover is a credential with nowhere to go.
      expect(keychain, isEmpty);
      // And today's record, or a later link to a *different* PC inherits it
      // and silently skips its first grant.
      expect(await PreferencesStore(db).earnGrantedOn(), isNull);
    });

  });

  testWidgets('it speaks Dutch when the app does', (tester) async {
    await open(tester, locale: const Locale('nl'));
    final text = screenText(tester);
    expect(text, contains('Pc-tijd'));
    expect(text, contains('Nog niet aan een Nestwatch gekoppeld'));
    expect(text, isNot(contains('Not linked')));
  });
}

/// The keychain, as a map. Only the three calls [NestwatchSessionStore] makes
/// are implemented; the rest throw, so a new call site cannot pass this test
/// by silently doing nothing.
class _FakeSecureStorage implements FlutterSecureStorage {
  _FakeSecureStorage(this._backing);

  final Map<String, String> _backing;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      _backing[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      _backing.remove(key);
    } else {
      _backing[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _backing.remove(key);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}
