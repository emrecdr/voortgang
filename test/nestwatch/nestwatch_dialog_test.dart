import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/nestwatch/earned.dart';
import 'package:voortgang/nestwatch/nestwatch_client.dart';
import 'package:voortgang/session/keystore_queue.dart';
import 'package:voortgang/nestwatch/nestwatch_dialog.dart';
import 'package:voortgang/nestwatch/nestwatch_session_store.dart';
import 'package:voortgang/nestwatch/pinned_client.dart';
import 'package:voortgang/store/database.dart';

import '../support/localised.dart';
import '../support/screen_text.dart';

import '../support/fake_secure_storage.dart';

/// The one line that reports what the *stored pairing* is worth.
///
/// **Every scope assertion below reads this and not [screenText], because a
/// screen-wide match here is not a guard.** `nestwatchExplain` is on the same
/// screen and ends with `nestwatch pair --integration studygo`, which is the
/// exact phrase the no-integration test asserted — so that test passed on the
/// explainer's copy regardless of what the remedy line said. Deleting the
/// remedy clause outright left it green.
String scopeSentence(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(NestwatchDialog.scopeSentenceKey)).data!;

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

  /// Pumps until the screen has caught up with the keystore.
  ///
  /// `pumpAndSettle` alone is not enough here and the reason is worth stating,
  /// because two tests were written against it and both failed while naming
  /// the screen instead of the cause. Linking crosses [KeystoreQueue], which
  /// chains its operations through microtasks that schedule no frame — so a
  /// settle can return with the save still in flight, and the assertion reads
  /// a screen that is telling the truth about a moment that has passed.
  /// `KeystoreQueue.idle` exists for exactly this, and its own doc says so:
  /// assert the queue drains rather than sampling and hoping.
  Future<void> settle(WidgetTester tester) async {
    // Pumped, not awaited. `await KeystoreQueue.idle` is the obvious reading of
    // that class's own advice and it hangs the test outright: `testWidgets`
    // runs under `FakeAsync`, so awaiting a future the fake clock has not been
    // advanced to complete parks forever. Pumping advances that clock *and*
    // drains the microtasks the queue chains through, which is the same
    // guarantee reached the way this harness can actually reach it.
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
  }

  Future<void> open(
    WidgetTester tester, {
    Locale? locale,
    _FakeNestwatch? server,
  }) async {
    // **Here, not in `setUp`, and the difference is a hang.** The dialog now
    // reads the keystore while loading, so a test that ends with that read in
    // flight leaves `KeystoreQueue`'s static tail unresolved for every later
    // test in this file — which is one isolate. Resetting fixes that; resetting
    // *in `setUp`* replaces it with something worse. `setUp` runs in the real
    // zone while a `testWidgets` body runs under `FakeAsync`, so a future
    // created there has its continuations queued on a microtask queue the
    // fake clock never drains, and the first keystore call of every test
    // parks forever. `open` runs inside the body, so the fresh tail belongs to
    // the same zone as the operations that will chain onto it.
    KeystoreQueue.resetForTest();
    await tester.pumpWidget(localisedApp(
      locale: locale ?? const Locale('en'),
      home: Scaffold(
        body: NestwatchDialog(
          database: db,
          sessions: NestwatchSessionStore(FakeSecureStorage(keychain)),
          // **Defaulted, not left null.** The dialog now asks the PC what the
          // stored pairing is worth, so any test with a cookie in the keychain
          // would otherwise open a real socket — which is how adding that call
          // broke the unlink test, in a way whose message named the screen
          // rather than the network. A fake that answers "could not check" is
          // the honest stand-in for "there is no Nestwatch here".
          clientBuilder: ({
            required authority,
            required fingerprint,
            sessionCookie,
          }) =>
              server ??
              _FakeNestwatch(
                cookie: null,
                scope: const PairingScope(PairingScopeKind.unknown),
              ),
        ),
      ),
    ));
    await settle(tester);
  }

  /// A link Nestwatch would actually print: token plus the fingerprint
  /// fragment that makes first contact verified rather than trusted.
  const validLink = 'https://192.168.31.105:8443/p/9MNTV0MWJ25C36J0'
      '#fp=D3:CA:F7:C7:0A:2D:50:F3:67:9C:94:A1:A6:67:DE:2E'
      ':F5:53:EE:25:56:BA:4D:BA:35:FA:56:2B:80:21:5D:65';

  Future<void> pasteAndLink(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), validLink);
    await tester.tap(find.text('Link'));
    await settle(tester);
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
      expectDrawn(tester, 'Nestwatch decides how many minutes');
      expect(screenText(tester), isNot(contains('Questions needed')));
    });

    testWidgets('it says where it stands first, then what linking does',
        (tester) async {
      await open(tester);
      double top(Finder f) => tester.getTopLeft(f).dy;
      final status = top(find.text('Not linked to a Nestwatch yet'));
      final explainer = top(find.textContaining('Nestwatch decides how many'));
      expect(status, lessThan(explainer));
      expect(explainer, lessThan(top(find.byType(TextField))),
          reason: 'the explainer is about the field it sits above');
    });

    testWidgets('the link can be pasted with one press', (tester) async {
      // On a phone, long-pressing a field to paste a hundred-character link
      // is the fiddliest step of pairing.
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async =>
            call.method == 'Clipboard.getData' ? {'text': ' $validLink\n'} : null,
      );
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      await open(tester);

      await tester.tap(find.byTooltip('Paste'));
      await tester.pump();

      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          validLink,
          reason: 'trimmed: a copied link often carries a newline');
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

    testWidgets('where it stands comes before how it works', (tester) async {
      // Four sentences on how to pair stood above "Linked to …" on every
      // visit after pairing, which is every visit but the first.
      await open(tester);
      double top(Finder f) => tester.getTopLeft(f).dy;
      final status = top(find.textContaining('Linked to'));
      final bar = top(find.text('${EarnedProgress.defaultQuestions}'));
      final explainer = top(find.textContaining('Nestwatch decides how many'));
      expect(status, lessThan(bar));
      expect(bar, lessThan(explainer));
    });

    testWidgets('the bar shows the default and steps by five', (tester) async {
      await open(tester);
      expect(find.text('${EarnedProgress.defaultQuestions}'), findsOneWidget);

      // By the tooltip, which now says what the button does rather than
      // repeating the number on it. "+5" named a quantity and no action,
      // which is all a screen reader had to go on.
      expect(find.byTooltip('5 fewer questions'), findsOneWidget);
      await tester.tap(find.byTooltip('5 more questions'));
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

  group('what the pasted link turns out to be', () {
    // **The link's kind is invisible until the server is asked.** Nestwatch
    // mints the parent dashboard link and this app's integration link in the
    // same form — the scope lives in `pairing.json` on the PC, never in the
    // link — so a parent who runs the shorter command pastes something that
    // looks identical and works perfectly, while handing this app every
    // capability they have on that machine.

    testWidgets('a dashboard link is refused, and nothing is kept',
        (tester) async {
      final server = _FakeNestwatch(
        cookie: 'hh_session=parent-authority',
        scope: const PairingScope(PairingScopeKind.foreign),
      );
      await open(tester, server: server);
      await pasteAndLink(tester);

      // The screen first, deliberately — same reason the unlink test gives.
      expect(screenText(tester), contains('was not made for this app'));
      // The refusal has to land before the credential is stored, or it is
      // decoration: the cookie in that response is a *working* parent session.
      expect(keychain, isEmpty, reason: 'the cookie must not be stored');
      expect(await PreferencesStore(db).nestwatchPairing(), isNull);
      expect(screenText(tester), contains('Not linked'));
      // And it must have been asked at all — a refusal that never made the
      // call would pass the assertions above by doing nothing.
      expect(server.scopeAsked, isTrue);
      expect(server.expected, 'studygo',
          reason: 'the source checked must be the one the push grants under');
    });

    testWidgets("another app's integration link is refused too",
        (tester) async {
      // `kind: integration` is true of this one as well. Checking only the
      // kind is the fix that looks complete and lets a grant land under
      // somebody else's name.
      await open(
        tester,
        server: _FakeNestwatch(
          cookie: 'hh_session=someone-elses',
          scope: const PairingScope(PairingScopeKind.foreign,
              source: 'otherapp'),
        ),
      );
      await pasteAndLink(tester);
      expect(keychain, isEmpty);
      expect(await PreferencesStore(db).nestwatchPairing(), isNull);
    });

    testWidgets('this app\'s own link is kept, and says it was checked',
        (tester) async {
      await open(
        tester,
        server: _FakeNestwatch(
          cookie: 'hh_session=scoped',
          scope: const PairingScope(PairingScopeKind.ours, source: 'studygo'),
        ),
      );
      await pasteAndLink(tester);

      expect(scopeSentence(tester), contains('may only add PC time'));
      expect(keychain['nestwatch_session_v1'], 'hh_session=scoped');
      expect(await PreferencesStore(db).nestwatchPairing(), isNotNull);
    });

    testWidgets('a switched-off integration is paired, and named', (tester) async {
      // **The state that used to read as working.** The link is right, the
      // session is valid, and every grant under it is refused — so this screen
      // said "may only add PC time" over a session that would never add any,
      // and the only way to find out was for a child to clear the bar and get
      // nothing.
      await open(
        tester,
        server: _FakeNestwatch(
          cookie: 'hh_session=off',
          scope: const PairingScope(
            PairingScopeKind.ours,
            source: 'studygo',
            provider: ProviderInstalled(enabled: false, minutes: 30),
          ),
        ),
      );
      await pasteAndLink(tester);

      final text = scopeSentence(tester);
      expect(text, contains('switched off on the PC'));
      // The remedy, which went unasserted while its sibling three tests down
      // was being repaired: deleting this clause outright left the test green.
      // The state is on the PC and the switch is the dashboard's — a parent
      // holding a phone can fix it without walking anywhere.
      expect(text, contains('under Integrations in Nestwatch'),
          reason: 'naming the state without the remedy is half a message');
      expect(text, isNot(contains('may only add PC time')),
          reason: 'the verified sentence would be the one that misled');
      // Kept, because the link is not the problem. Refusing it here would be
      // the mis-routing nestwatch picked 400 over 403 to avoid.
      expect(await PreferencesStore(db).nestwatchPairing(), isNotNull);
    });

    testWidgets('a PC with no integration at all says which remedy',
        (tester) async {
      // Distinct from switched-off on purpose: one is a switch to flip, the
      // other is an integration to add. A parent sent to the wrong one finds
      // nothing to change and no reason to doubt the message.
      await open(
        tester,
        server: _FakeNestwatch(
          cookie: 'hh_session=none',
          scope: const PairingScope(
            PairingScopeKind.ours,
            source: 'studygo',
            provider: ProviderAbsent(),
          ),
        ),
      );
      await pasteAndLink(tester);

      final text = scopeSentence(tester);
      expect(text, contains('no StudyGo integration installed'));
      // Installing is a dashboard action (`POST /api/providers/{name}`), so
      // the remedy names that card. It used to say `nestwatch pair
      // --integration studygo`, which mints a credential and installs
      // nothing — nestwatch's own `print_pairing` doc: a token for an
      // uninstalled name "grants nothing until the parent installs it from
      // the dashboard". The parent would have run it, seen a QR, scanned it,
      // and arrived back at this same sentence.
      expect(text, contains('Add StudyGo under Integrations'));
      expect(text, isNot(contains('nestwatch pair')),
          reason: 'pairing again cannot install what was never installed');
    });

    testWidgets('an older Nestwatch that cannot say is still verified',
        (tester) async {
      // The compatibility case. A build without the provider field must look
      // exactly as it did before — anything else nags every household on an
      // older PC about a thing they cannot see.
      await open(
        tester,
        server: _FakeNestwatch(
          cookie: 'hh_session=older',
          scope: const PairingScope(
            PairingScopeKind.ours,
            source: 'studygo',
            provider: ProviderUnstated(),
          ),
        ),
      );
      await pasteAndLink(tester);

      final text = scopeSentence(tester);
      expect(text, contains('may only add PC time'));
      expect(text, isNot(contains('switched off')));
    });

    testWidgets('a check that could not run still pairs, and says so',
        (tester) async {
      // The asymmetry this whole path depends on. An older Nestwatch has no
      // scope to report and an unreachable one has not declined — refusing
      // either would leave a household whose link is fine unable to pair
      // because a verification step could not run.
      await open(
        tester,
        server: _FakeNestwatch(
          cookie: 'hh_session=unknown-scope',
          scope: const PairingScope(PairingScopeKind.unknown),
        ),
      );
      await pasteAndLink(tester);

      expect(scopeSentence(tester), contains('Could not check'));
      expect(await PreferencesStore(db).nestwatchPairing(), isNotNull,
          reason: 'fail open on the check; fail closed only on an answer');
    });

    testWidgets('a scope call that throws is not a verdict either',
        (tester) async {
      await open(
        tester,
        server: _FakeNestwatch(
          cookie: 'hh_session=throwing',
          scope: const PairingScope(PairingScopeKind.foreign),
          scopeError: const SocketException('no route to host'),
        ),
      );
      await pasteAndLink(tester);
      // Even though the fake would have answered `foreign`: a socket that
      // failed says nothing about the link, and treating a transport error as
      // a refusal would make pairing depend on the network being up twice.
      expect(scopeSentence(tester), contains('its address may have changed'));
      expect(await PreferencesStore(db).nestwatchPairing(), isNotNull);
    });

  });

  group('a pairing that has stopped working', () {
    setUp(() => PreferencesStore(db).setNestwatchPairing(
          authority: '192.168.31.105:8443',
          fingerprint: 'D3:CA:F7:C7:0A:2D:50:F3:67:9C:94:A1:A6:67:DE:2E'
              ':F5:53:EE:25:56:BA:4D:BA:35:FA:56:2B:80:21:5D:65',
        ));

    testWidgets('another certificate at that address asks for a new link',
        (tester) async {
      keychain['nestwatch_session_v1'] = 'hh_session=old';
      await open(
        tester,
        server: _FakeNestwatch(
          cookie: null,
          scope: const PairingScope(PairingScopeKind.unknown),
          scopeError: const CertificateMismatch(),
        ),
      );
      await settle(tester);

      expect(scopeSentence(tester), contains('no longer accepts this link'));
    });

    testWidgets('says so here, instead of only on the day it is needed',
        (tester) async {
      // **The gap this closes.** The only code that ever contacted the PC ran
      // behind the earning bar in `PracticePush`, so a dead pairing announced
      // itself as a transient snackbar on the first day the child earned time
      // — and stayed invisible on every day they did not. Nestwatch's scoped
      // release made that real rather than theoretical: every session paired
      // before it now fails closed.
      keychain['nestwatch_session_v1'] = 'hh_session=predates-scopes';
      await open(
        tester,
        server: _FakeNestwatch(
          cookie: null,
          scope: const PairingScope(PairingScopeKind.needsPairing),
        ),
      );
      await settle(tester);

      final text = screenText(tester);
      // The address still shows — it is still what this app is pointed at.
      expect(text, contains('192.168.31.105:8443'));
      final sentence = scopeSentence(tester);
      expect(sentence, contains('no longer accepts this link'));
      // And what to do about it. Asserted because the sibling states proved
      // the state clause and the remedy clause fail independently: deleting a
      // remedy left two of these tests green.
      expect(sentence, contains('Unlink, then link again'),
          reason: 'a dead pairing that does not say to re-link is a dead end');
      // **And the remedy it names has to be pressable here.** It said "Link
      // again" while this dialog, still paired, offered only Unlink and
      // Close — the paste field and Link appear after unlinking. The sibling
      // wrong-kind sentence always said "Unlink, then link again"; this one
      // skipped the step whose button is the only one on screen.
      expect(find.widgetWithText(TextButton, 'Unlink'), findsOneWidget);
    });

    testWidgets('a pairing whose key this device no longer holds says so',
        (tester) async {
      // A backup restored on a new device brings the address and not the
      // keychain. "Linked to …" with nothing under it read as working — and
      // the PC had refused nothing, so the lapsed sentence would be a claim
      // about the wrong machine. The remedy is the same; the cause is not.
      await open(tester);

      final sentence = scopeSentence(tester);
      expect(sentence, contains('This device no longer holds the key'));
      expect(sentence, contains('Unlink, then link again'));
      expect(find.widgetWithText(TextButton, 'Unlink'), findsOneWidget);
    });

    testWidgets('and doing what it says makes it go', (tester) async {
      await open(
        tester,
        server: _FakeNestwatch(
          cookie: 'hh_session=scoped',
          scope: const PairingScope(PairingScopeKind.ours, source: 'studygo'),
        ),
      );
      expect(scopeSentence(tester), contains('no longer holds the key'));

      await tester.tap(find.widgetWithText(TextButton, 'Unlink'));
      await settle(tester);
      await pasteAndLink(tester);

      expect(scopeSentence(tester), contains('may only add PC time'),
          reason: 'linked again, the key is here; the old sentence was stale');
    });

    testWidgets('the questions needed step back to where they started',
        (tester) async {
      // In fives, and 1 at the bottom. It went 20, 15, 10, 5, 1 — and then
      // 6, 11, 16, 21: once at 1, the default of 20 could not be set again.
      keychain['nestwatch_session_v1'] = 'hh_session=scoped';
      await open(
        tester,
        server: _FakeNestwatch(
          cookie: null,
          scope: const PairingScope(PairingScopeKind.ours, source: 'studygo'),
        ),
      );
      Future<void> press(String tooltip, int times) async {
        for (var i = 0; i < times; i++) {
          await tester.tap(find.byTooltip(tooltip));
          await settle(tester);
        }
      }

      expect(find.text('20'), findsOneWidget);
      await press('5 fewer questions', 4);
      expect(find.text('1'), findsOneWidget);
      await press('5 more questions', 1);
      expect(find.text('5'), findsOneWidget);
      await press('5 more questions', 3);
      expect(find.text('20'), findsOneWidget);
    });

    testWidgets('a stored link that turns out to be the wrong kind says which',
        (tester) async {
      // **The branch nothing reached.** `_scopeSentence` has answered
      // `PairingScopeKind.foreign` since it was written, and every foreign
      // fixture in this file goes through the *paste* path, where the link is
      // refused and never stored. This is the other way in: a pairing that was
      // accepted, and a later check that says it is not this app's after all.
      // Reachable whenever the PC's answer changes under a stored credential.
      keychain['nestwatch_session_v1'] = 'hh_session=was-ours-once';
      await open(
        tester,
        server: _FakeNestwatch(
          cookie: 'hh_session=was-ours-once',
          scope: const PairingScope(PairingScopeKind.foreign),
        ),
      );
      await settle(tester);

      final sentence = scopeSentence(tester);
      expect(sentence, contains('wrong kind of link'));
      // The remedy is two taps in this app, not an errand on the PC — and
      // both halves are named, because unlinking alone stops the earning.
      expect(sentence, contains('Unlink'));
      expect(sentence, contains('link again'));
      // Kept, so there is something to unlink. Dropping it here would leave a
      // parent reading "unlink" beside a screen with nothing to unlink from.
      expect(await PreferencesStore(db).nestwatchPairing(), isNotNull);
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

/// A Nestwatch that answers without a socket.
///
/// Implements [PairingSink] rather than faking [NestwatchClient], which is
/// `final` and cannot be implemented outside its own library — the same reason
/// `GrantSink` exists for the push side.
class _FakeNestwatch implements PairingSink {
  _FakeNestwatch({
    required this.cookie,
    required this.scope,
    this.scopeError,
  });

  final String? cookie;
  final PairingScope scope;
  final Exception? scopeError;

  /// Recorded so a test can tell "refused after asking" from "never asked" —
  /// which look identical from the stores alone.
  bool scopeAsked = false;
  String? expected;

  @override
  Future<String?> redeemPairing(String token) async => cookie;

  @override
  Future<PairingScope> sessionScope({required String expecting}) async {
    scopeAsked = true;
    expected = expecting;
    if (scopeError case final error?) throw error;
    return scope;
  }
}
