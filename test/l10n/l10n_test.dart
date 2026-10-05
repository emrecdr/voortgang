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

  /// Whether line [i] of [lines] sits just under an `l10n-ok:` marker.
  ///
  /// A marker beside the line it excuses, rather than a file on a list,
  /// because a file on a list excuses every line anyone adds to it later:
  /// `login_page.dart` was exempt whole for one diagnostic snackbar, and it
  /// also draws the sign-in page's own controls, which a parent reads. The
  /// redaction guard's `redaction-ok:` is the same idea.
  ///
  /// Three lines down, not the redaction guard's twelve: the longest literal
  /// excused here ends three lines under its marker, and every line more is
  /// a line new English could hide in.
  bool excused(List<String> lines, int i) => lines
      .sublist((i - 3).clamp(0, i), i)
      .any((line) => line.contains('l10n-ok:'));

  test('an l10n-ok: marker excuses only the lines just under it', () {
    const lines = [
      '// l10n-ok: diagnostics only.',
      "_say((_) => names.isEmpty",
      "    ? 'No cookies found yet.'",
      "    : 'Cookies found: \$names');",
      "Text('Sign in again'),",
    ];
    expect([for (var i = 0; i < lines.length; i++) excused(lines, i)],
        [false, true, true, true, false]);
  });

  /// Every line of code in the directories whose output a parent reads —
  /// comments, directives and [excused] lines aside — except in [exempt]
  /// files, which each guard below lists with its reasons.
  Iterable<({String path, int line, String text})> parentFacingLines(
      Set<String> exempt) sync* {
    // `lib/export` because the PDF is the one thing that leaves the device,
    // possibly for a school, and it was half English for a Dutch household
    // while this list did not look there; `lib/format` because the PDF and
    // the screens share their wording through it.
    for (final dir in [
      'lib/dashboard',
      'lib/session',
      'lib/nestwatch',
      'lib/export',
      'lib/format',
    ]) {
      for (final entity in Directory(dir).listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        if (exempt.contains(entity.path)) continue;
        final lines = entity.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final trimmed = lines[i].trim();
          if (trimmed.startsWith('//') ||
              trimmed.startsWith('import ') ||
              trimmed.startsWith('export ') ||
              excused(lines, i)) {
            continue;
          }
          yield (path: entity.path, line: i + 1, text: lines[i]);
        }
      }
    }
  }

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

    // No file is exempt: a line that may be English carries an `l10n-ok:`
    // marker saying why. See [excused].
    final offenders = [
      for (final (:path, :line, :text) in parentFacingLines(const {}))
        if (prose.hasMatch(text)) '$path:$line\n      ${text.trim()}',
    ];

    expect(
      offenders,
      isEmpty,
      reason: 'A parent reads these screens in Dutch. Add a key to both .arb '
          'files rather than writing the sentence here.\n\n'
          '${offenders.join('\n')}',
    );
  });

  /// Single-quoted literals on [line], with whether each held an
  /// interpolation, stepping over balanced `${...}` so a quote inside one
  /// does not end the literal early.
  ///
  /// Written out rather than done with a regular expression, because that is
  /// precisely what the guard below could not do and why it missed a whole
  /// class of English: `'${run.questionsIncorrect} wrong'` is one literal, and
  /// a naive matcher reads it as two.
  List<(String, bool)> literalsIn(String line) {
    final out = <(String, bool)>[];
    var i = 0;
    while (i < line.length) {
      // Either quote, closed by the one that opened it. Double quotes were
      // read past, and the PDF's streak block — four sentences, all of them
      // double-quoted because each holds an apostrophe — printed English on
      // a Dutch household's page under a guard that had never seen them.
      final quote = line[i];
      if (quote != "'" && quote != '"') {
        i++;
        continue;
      }
      final buffer = StringBuffer();
      var interpolated = false;
      var j = i + 1;
      while (j < line.length) {
        final c = line[j];
        if (c == r'\') {
          j += 2;
          continue;
        }
        if (c == r'$') {
          interpolated = true;
          if (j + 1 < line.length && line[j + 1] == '{') {
            var depth = 1;
            j += 2;
            while (j < line.length && depth > 0) {
              if (line[j] == '{') depth++;
              if (line[j] == '}') depth--;
              j++;
            }
            continue;
          }
        }
        if (c == quote) break;
        buffer.write(c);
        j++;
      }
      if (j < line.length) out.add((buffer.toString(), interpolated));
      i = j + 1;
    }
    return out;
  }

  /// Whether a literal is prose a parent would read.
  ///
  /// Two shapes, and the second is the one that was missing. **A phrase** —
  /// anything with a space left once the interpolations are removed — is
  /// prose whether or not it is capitalised, which catches "sign in again"
  /// that the guard below cannot see. **A bare word beside an
  /// interpolation** is prose too: `' wrong'` in
  /// `'${run.questionsIncorrect} wrong'` is a word a screen renders.
  ///
  /// A lone word with *no* interpolation is not prose, and that distinction
  /// is what keeps the rule usable: `'csv'`, `'minutes'`, `'scope'` and
  /// twenty others are JSON keys and format names on the wire. Requiring the
  /// interpolation separates a fragment somebody wrote for a screen from a
  /// key somebody wrote for a server, without an allowlist that would need an
  /// entry for every new field.
  bool readsAsProse(String literal, bool interpolated) {
    final bare =
        literal.replaceAll(RegExp(r'\$[A-Za-z_][A-Za-z0-9_]*'), '').trim();
    if (!RegExp(r'[A-Za-z]{2,}').hasMatch(bare)) return false;
    if (bare.contains(' ')) return true;
    return interpolated && RegExp(r'^[A-Za-z]+$').hasMatch(bare);
  }

  test('no parent-facing screen writes English *after* an interpolation', () {
    // **The half the guard below cannot see.** Its rule is a capitalised word
    // followed by lowercase ones, so it catches a sentence and misses a
    // fragment: `'${run.questionsCorrect} right, '` starts with a `$`, and
    // `' wrong'` never had a capital to begin with.
    //
    // Three parent-facing screens were shipping English that way — the
    // practice detail, the per-question review and the focus panel — all of
    // it the same vocabulary: right, wrong, skipped, unanswered, "3 of 12".
    // A Dutch household read `2 goed · 1 fout` in the header and `2 right,
    // 1 wrong` one tap below it.

    /// Literals that read as phrases and are not: debug `toString`s.
    const allowed = {'PeriodCursor(, )', 'HtmlRun( chars'};

    /// Files whose English is deliberate, all of it. A file with some
    /// English in it marks those lines instead — see [excused].
    const allowedFiles = {
      // `TokenInfo`'s sentences describe the *shape* of a token for whoever
      // is diagnosing one. Checked rather than assumed: `describeShapeAt` has
      // exactly one caller in `lib/` — `dev/debug_shell.dart`, which is
      // English on purpose. If one ever reaches the dashboard it belongs in
      // the .arb files like everything else.
      'lib/session/token_info.dart',
    };

    final offenders = <String>[];
    for (final (:path, :line, :text) in parentFacingLines(allowedFiles)) {
      for (final (literal, interpolated) in literalsIn(text)) {
        final bare = literal
            .replaceAll(RegExp(r'\$[A-Za-z_][A-Za-z0-9_]*'), '')
            .trim();
        if (allowed.contains(bare)) continue;
        if (readsAsProse(literal, interpolated)) {
          offenders.add('$path:$line  $literal');
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason: 'A parent reads these screens in Dutch, and a fragment after an '
          'interpolation is still English. Add a key to both .arb files.\n\n'
          '${offenders.join('\n')}',
    );
  });

  test('the fragment guard can actually see a fragment', () {
    // The negative control, and it earned its place immediately: the first
    // version of `readsAsProse` excluded anything matching `[-\w]+` as an
    // identifier, which silently swallowed `' wrong'` — so the guard would
    // have passed the very tree it was written to catch. Every shape below
    // was taken from that tree before the fix.
    for (final shape in [
      r"                  '${run.questionsIncorrect} wrong'",
      r"                  '$wrong wrong'",
      r"      return '${spot.questionsSkipped} of ${c(n)} skipped';",
      r"          '${counted(l, exercises, CountedNoun.exercise)} across '",
      // A lowercase sentence with no interpolation at all, which the
      // capitalised-word guard below also misses.
      r"      'session expired — sign in again'",
    ]) {
      final found = literalsIn(shape)
          .any((l) => readsAsProse(l.$1, l.$2));
      expect(found, isTrue, reason: shape);
    }

    // And the forms it was replaced with, plus the identifiers and wire keys
    // that must stay unflagged — so the guard cannot be satisfied by deleting
    // the words, and cannot be defeated by adding a JSON field.
    for (final clean in [
      r"                  '${l.answersWrong(run.questionsIncorrect)}'",
      r"      return strings.skippedOfQuestions(n, counted(strings, seen, q));",
      r"            'weak-spot-${spot.topicId}'",
      r"      '/api/extra-time'",
      r"      'Idempotency-Key'",
      r"        body['minutes'],",
      r"      'csv'",
    ]) {
      final found = literalsIn(clean)
          .any((l) => readsAsProse(l.$1, l.$2));
      expect(found, isFalse, reason: clean);
    }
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
