import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// That the two translations describe the same app.
///
/// `gen-l10n` writes the missing ones to `untranslated.json` and carries on:
/// a message absent from `app_nl.arb` silently renders the English one. That
/// fallback is deliberate and is what keeps a partial translation readable —
/// but it also means forgetting a Dutch sentence costs nothing at build time
/// and shows up as an English line in a Dutch screen, which is the kind of
/// defect nobody reports and everybody notices.
///
/// This is the same shape as every other guard here: two representations of
/// one thing, and a test that they agree.
void main() {
  Map<String, dynamic> arb(String name) =>
      jsonDecode(File('lib/l10n/$name').readAsStringSync())
          as Map<String, dynamic>;

  /// Message keys only. `@`-prefixed entries are metadata for the template
  /// and are deliberately not repeated in the translations.
  Set<String> messages(Map<String, dynamic> file) =>
      file.keys.where((k) => !k.startsWith('@')).toSet();

  late Set<String> en;
  late Set<String> nl;

  setUpAll(() {
    en = messages(arb('app_en.arb'));
    nl = messages(arb('app_nl.arb'));
  });

  test('both files parsed to something', () {
    // Guards the guard: two empty sets are equal.
    expect(en, hasLength(greaterThan(100)));
    expect(en, contains('thisWeek'));
  });

  test('every English message has a Dutch one', () {
    expect(en.difference(nl), isEmpty,
        reason: 'these would render in English on a Dutch screen, which is '
            'the failure gen-l10n reports and does not fail on');
  });

  test('and nothing is translated that no longer exists', () {
    expect(nl.difference(en), isEmpty,
        reason: 'a Dutch message with no English template is dead weight '
            'that no build will ever mention again');
  });

  test('no message is left as its English text in the Dutch file', () {
    // The other way a translation goes missing: a key is present, so the set
    // comparison passes, and the value was pasted across untranslated.
    //
    // Exceptions are named rather than pattern-matched. Each is a word Dutch
    // genuinely shares, and naming them means a future accidental copy has to
    // be added here on purpose.
    const sharedWords = {
      'periodWeek', // "week" is the Dutch word too
      'tabWeek',
      'goalMet', // a bare placeholder, no words of its own
      'dayMonth',
      'dayMonthYear',
      'hoursAndMinutes',
      'rangeSameMonth',
      'rangeAcrossMonths',
      'trendPair',
      'monthShort5', // "mei" differs, but Sep/Nov do not
      'monthShort9',
      'monthShort11',
      'monthFull9',
      'monthFull11',
      // "min" is the abbreviation in both languages, and the rest of the
      // string is the placeholder. Dutch spells the whole word "minuut" /
      // "minuten", but StudyGo's own lesson list abbreviates and so does
      // this — a lesson length sits inline after a subject and a date.
      'lessonLength',
    };

    final enFile = arb('app_en.arb');
    final nlFile = arb('app_nl.arb');
    final identical = <String>[
      for (final key in en)
        if (!sharedWords.contains(key) && enFile[key] == nlFile[key]) key,
    ];
    expect(identical, isEmpty,
        reason: 'these carry the English text verbatim in app_nl.arb. If a '
            'word is genuinely the same in both, name it in sharedWords');
  });


  group('what never reached the bundle at all', () {
    // **The parity tests above cannot see this.** They compare the two ARB
    // files against each other, so a sentence that was never a key in either
    // is invisible to them — it is not missing a translation, it is missing
    // from the mechanism. Two were: the dashboard's sync-failure banner and
    // the cannot-open screen's delete failure, both written as English
    // literals in `main.dart`, both rendered to a household that reads Dutch.
    //
    // The second was the telling one. `_databaseError` is set from the bundle
    // when the *open* fails and was set from a literal when the *delete*
    // failed — one field, two languages, depending on which way it broke.
    //
    // This guards the three fields whose contents `DashboardScreen` renders.
    // It guarded two until 2026-09-09, and the rule it stated was already
    // "the fields the dashboard renders" — `_sessionError` was simply missed,
    // and the miss was not free: the save side of it was being set from an
    // English literal into `_dump` alone, which is the exact defect described
    // above, in the same file, one field over.
    // It is deliberately not a general "no string literals in main.dart"
    // rule: the debug shell is full of them and should be, because it is a
    // diagnostic surface for whoever is holding the machine.

    /// `main.dart` with its comments removed.
    ///
    /// Necessary, and the reason is this file's own subject: the comments
    /// beside these assignments quote the literals they replaced, so a guard
    /// matching the raw source finds the quotation and fails on correct code.
    String codeOfMain() => File('lib/main.dart')
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');

    for (final field in ['_refreshError', '_databaseError', '_sessionError']) {
      test('$field is only ever assigned from the bundle', () {
        // `=(?!=)` and not a bare `=`: without the lookahead this matches the
        // first character of `_databaseError == null`, captures `= null)
        // return`, and fails on correct code. It did, on the first run.
        final assignments = RegExp('$field\\s*=(?!=)\\s*([^;]*);')
            .allMatches(codeOfMain())
            .map((m) => m.group(1)!.trim())
            .where((value) => value != 'null')
            .toList();

        expect(assignments, isNotEmpty,
            reason: 'if this finds nothing the test below is vacuous');

        for (final value in assignments) {
          expect(value, contains('deviceStrings()'),
              reason: '$field reaches the dashboard, so its text has to come '
                  'from the bundle. Add a key to both .arb files rather than '
                  'writing the sentence here.');
        }
      });
    }
  });

  test('no message names the device it happens to be running on', () {
    // **This app ships on macOS and Android from one bundle.** Two strings
    // said "this Mac's keychain" and were rendered on Android, where there is
    // no keychain at all: `flutter_secure_storage` is Keystore-backed there —
    // an AES key wrapped by an RSA key — so the sentence was not merely
    // parochial, it named a component that does not exist on the device
    // showing it. One of the two was added on 2026-09-09, the same day the
    // other was found, which is the reason this guard exists rather than a
    // note in a review.
    //
    // `PC` is deliberately absent from the list. Every one of its eighteen
    // uses is a Nestwatch string naming the *other* machine — the Windows
    // computer that grants the time — which is a real and necessary
    // reference, not a claim about the device in the parent's hand.
    const hostPlatformWords = [
      'Mac', 'macOS', 'iPhone', 'iPad', 'iOS', 'Android', 'Windows',
      'keychain', 'Keychain', 'sleutelhanger', 'keystore', 'Keystore',
    ];

    final offenders = <String>[];
    for (final name in ['app_en.arb', 'app_nl.arb']) {
      final file = arb(name);
      for (final entry in file.entries) {
        if (entry.key.startsWith('@')) continue;
        final value = entry.value;
        if (value is! String) continue;
        for (final word in hostPlatformWords) {
          if (RegExp('\\b$word\\b').hasMatch(value)) {
            offenders.add('$name / ${entry.key}: [$word] $value');
            break;
          }
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason: 'one bundle is rendered on every platform, so a message that '
          'names one of them is wrong on the others. Describe what happened '
          "in the parent's terms instead.\n\n${offenders.join('\n')}",
    );
  });

  test('the platform guard can actually see a device name', () {
    // The negative control, for the reason the English guard below gives: an
    // empty offender list is evidence of clean copy only if a dirty one would
    // have filled it.
    const wasShipped =
        "The saved sign-in could not be read from this Mac's keychain.";
    expect(RegExp(r'\bMac\b').hasMatch(wasShipped), isTrue);
    expect(RegExp(r'\bkeychain\b').hasMatch(wasShipped), isTrue);
    // And that the word actually in the file now is not matched.
    expect(
      RegExp(r'\b(Mac|keychain)\b')
          .hasMatch("read from this device's secure storage"),
      isFalse,
    );
  });

  test('no parent-facing screen writes its own English', () {
    // **The rule the two guards above cannot reach.** They compare the .arb
    // files to each other, so a sentence that never became a key is invisible
    // to both: `app_nl.arb` is complete and the screen still speaks English.
    //
    // Ten literals were found this way, across three screens a parent reaches
    // in ordinary use — the sign-in page's three controls, and prose on the
    // practice-detail and questions screens including a hand-rolled plural
    // the app already had ICU support for. The worst sat on the show/hide
    // toggle a parent taps on every question opened while reading it *with*
    // their child: Dutch around it, English on the control.
    //
    // Deliberately narrow. It looks for prose — a capitalised word followed
    // by lowercase words — inside single quotes, and only in the directories
    // whose output a parent reads. `lib/dev/` is excluded because the debug
    // shell is full of English on purpose, which is the same distinction
    // `_refreshError` above draws.
    final prose = RegExp(r"'([A-Z][a-z]+(?: [a-z']+){1,})");

    /// Lines that may hold an English sentence, with a reason each.
    const allowed = {
      // The Phase 1 diagnostic: it names which cookies were seen, which is
      // the one fact that screen exists to discover. A diagnostic surface,
      // like the debug shell, and held to the same rule as one.
      'lib/session/login_page.dart',
      // `_exportSubject` is the generic label standing in for a child's name
      // in an exported report — deliberately not his name, and deliberately
      // the same word as the file it names. Localising it would also have to
      // put the locale into `_buildView`'s memo key, which is currently
      // (events, cursor, minute, goal, bar, reward, linked): without that a
      // language switch would leave the old subject cached.
      'lib/dashboard/dashboard_screen.dart',
    };

    final offenders = <String>[];
    for (final dir in ['lib/dashboard', 'lib/session', 'lib/nestwatch']) {
      final sources = Directory(dir)
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) => !allowed.contains(f.path));
      for (final source in sources) {
        final lines = source.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final trimmed = lines[i].trimLeft();
          if (trimmed.startsWith('//')) continue;
          if (!prose.hasMatch(lines[i])) continue;
          offenders.add('${source.path}:${i + 1}\n      ${lines[i].trim()}');
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason: 'A parent reads these screens in Dutch. Add a key to both .arb '
          'files rather than writing the sentence here.\n\n'
          '${offenders.join('\n')}',
    );
  });

  test('the English guard can actually see a sentence', () {
    // The negative control, for the reason `pinned_client_test.dart` gives:
    // an empty offender list is only evidence of a clean tree if a dirty one
    // would have filled it.
    final prose = RegExp(r"'([A-Z][a-z]+(?: [a-z']+){1,})");
    for (final shape in [
      "        title: const Text('Sign in to StudyGo'),",
      "            'No exercises finished in this period.',",
      "                    (false, false) => 'Show his answer',",
    ]) {
      expect(prose.hasMatch(shape), isTrue, reason: shape);
    }
    // And that a key reference is not itself flagged, so the guard cannot be
    // satisfied by avoiding capital letters.
    expect(prose.hasMatch('            l.noExercisesInPeriod,'), isFalse);
  });

}
