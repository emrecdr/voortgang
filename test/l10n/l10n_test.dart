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
    // This guards the two fields whose contents `DashboardScreen` renders.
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

    for (final field in ['_refreshError', '_databaseError']) {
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
}
