import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The design spec's dependency table has to describe the build.
///
/// It had stopped. The table named `flutter_local_notifications`, `printing`
/// and `csv` — none of which the app contains — and gave
/// `flutter_secure_storage` as 11.0.0 where `pubspec.yaml` pins 10.3.1, while
/// omitting four packages that are really there.
///
/// That is not a tidiness complaint. §8.1 and the Phase 1 handover both send
/// a reader to that table *before changing a dependency pin*, which is the
/// moment being wrong costs the most: it invites adding `printing`, which the
/// pubspec deliberately excludes, or assuming a version the build does not
/// have. Following the handover's pointer to an explanation that was not
/// there is what turned this up.
///
/// Prose cannot be compiled, but a table can be read. Both sides are parsed
/// here and required to agree.
void main() {
  const specPath =
      'docs/superpowers/specs/2026-08-24-studygo-progress-tracker-design.md';

  late final Map<String, String> declared;
  late final Map<String, String> tabled;
  late final Set<String> excluded;

  setUpAll(() {
    declared = _pubspecDependencies(File('pubspec.yaml').readAsStringSync());
    final spec = File(specPath).readAsStringSync();
    tabled = _tableVersions(spec, after: '| Need | Package | Version | Notes |');
    excluded = _tableVersions(spec, after: '| Package | Why not |').keys.toSet();
  });

  test('both sides parsed to something', () {
    // A regex that matches nothing would pass every assertion below.
    expect(declared, isNotEmpty, reason: 'run from the package root');
    expect(declared.keys, contains('flutter_secure_storage'));
    expect(tabled, hasLength(greaterThan(5)), reason: 'the spec table');
    expect(excluded, hasLength(greaterThan(2)), reason: 'the exclusions table');
  });

  test('every package the spec table names is really a dependency', () {
    final missing = tabled.keys.where((p) => !declared.containsKey(p)).toList();
    expect(missing, isEmpty,
        reason: 'the spec table names $missing, which pubspec.yaml does not '
            'declare — either add them or move them to the "deliberately not" '
            'table with the reason');
  });

  test('and at the version pubspec actually pins', () {
    for (final entry in tabled.entries) {
      final actual = declared[entry.key];
      if (actual == null) continue; // reported by the test above
      expect(_version(actual), _version(entry.value),
          reason: '${entry.key}: pubspec says "$actual", the spec table says '
              '"${entry.value}"');
    }
  });

  test('the packages listed as deliberately absent really are absent', () {
    // The other direction, and the one that bites: a package added later
    // while the spec still explains why it was rejected.
    for (final package in excluded) {
      expect(declared.containsKey(package), isFalse,
          reason: '$package is in pubspec.yaml but the spec still records why '
              'it was not adopted');
    }
  });

  test('every exactly-pinned package points at a spec section that '
      'discusses it', () {
    // The original defect, in its purest form: the Phase 1 handover said the
    // pins were "deliberate workarounds ... See design spec §8.1 and §8.2",
    // and §8.2 does not mention `flutter_secure_storage` anywhere. The
    // pointer was wrong and nothing could tell, so when the reason was needed
    // it had to be re-derived from scratch.
    //
    // A caret constraint is a decision to float and needs no essay. An exact
    // pin is a decision to *stop*, and the reason it stopped is the thing
    // that goes missing. So every exact pin must name a spec section, that
    // section must exist, and it must actually discuss the package — which is
    // the clause that would have caught the §8.2 pointer.
    final pinned = _exactPins(declared);
    expect(pinned, isNotEmpty, reason: 'the two exact pins are the subject');

    final spec = File(specPath).readAsStringSync();
    for (final package in pinned) {
      final comment = _commentAbove(File('pubspec.yaml').readAsStringSync(),
          '  $package:');
      final sections = RegExp(r'§(\d+\.\d+)')
          .allMatches(comment)
          .map((m) => m.group(1)!)
          .toSet();

      expect(sections, isNotEmpty,
          reason: '$package is pinned exactly but its comment names no spec '
              'section. An exact pin without a recorded reason is how the '
              'last one was lost');

      for (final number in sections) {
        final heading = RegExp('^### ${RegExp.escape(number)} .*\$',
            multiLine: true);
        expect(heading.hasMatch(spec), isTrue,
            reason: '$package points at §$number, which the spec has no '
                'heading for');

        final body = _sectionBody(spec, number);
        expect(body, contains(package),
            reason: '$package points at §$number, which exists but never '
                'mentions the package — exactly the dangling pointer that '
                'lost the reason for this pin the first time');
      }
    }
  });

  test('every exactly-pinned package records when it was last checked', () {
    // **The gap this project was bitten by, narrowed to what a test can
    // hold.** Phase 8 deferred encryption on a written reason — SQLCipher
    // "costs a CocoaPods pod" — that had already stopped being true. Nothing
    // noticed, because nothing in this repository can notice a fact about the
    // world outside it going stale.
    //
    // A test cannot check the world, and should not try: it has no network
    // and a guard that needed one would be a guard that fails on a train.
    // What it can hold is the *form* that makes staleness visible to a
    // person — every exact pin says when it was last verified, so
    // `tool/pins.sh` can put an age beside it and somebody can see which
    // claims are old.
    //
    // The date is required and its accuracy is not checkable. That is the
    // honest limit of this guard, and it is still worth having: an undated
    // claim cannot even be *suspected*.
    final pinned = _exactPins(declared);

    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final package in pinned) {
      final comment = _commentAbove(pubspec, '  $package:');
      // A date *next to checking language*, not any date. The first version
      // of this test asked for any `20xx-xx-xx` and passed both sabotages,
      // because these comments are full of dates that are not this one — a
      // release date, a beta's date, the day CocoaPods goes read-only. Those
      // are facts about the world; only "somebody looked, on this day"
      // decays, and it is the only one worth requiring.
      final checked = RegExp(
        r'(?:checked|re-?examined|verified|re-?checked|confirmed)'
        r'[^.\n]{0,60}?\b(20\d{2}-\d{2}-\d{2})\b',
        caseSensitive: false,
      ).allMatches(comment).map((m) => m.group(1)!).toList();

      expect(checked, isNotEmpty,
          reason: '$package is pinned exactly and its comment never says when '
              'anybody last checked. An exact pin is a claim that the newer '
              'version is unusable; a claim about the outside world with no '
              'checked-on date can never be known to have gone stale. Dates '
              'that are merely mentioned do not count — write "Checked '
              '<date>"');

      // Every date has to be a real one. `2026-02-31` reads as diligence and
      // is not a day, and a script computing an age from it would either
      // throw or silently invent one.
      // Round-tripped, not merely parsed. `DateTime.parse` does not validate
      // a day-of-month: it rolls over, turning `2026-02-31` into 3 March and
      // `2026-13-01` into January 2027 without complaint. A `returnsNormally`
      // check therefore accepts both, which is how the second sabotage of
      // this test passed.
      for (final date in checked) {
        expect(_isRealDay(date), isTrue,
            reason: '$package claims it was checked on $date, which is not a '
                'day. sqlite-style rollover makes that read as diligence and '
                'compute as a different date');
      }

      // A date says when somebody looked. A trigger says what would make
      // looking worthwhile again, which is the half that turns a dated note
      // into something actionable — and the half Phase 8's reasoning had.
      expect(
        RegExp(r'revisit|re-?check|re-?exam|until|when a|watch',
                caseSensitive: false)
            .hasMatch(comment),
        isTrue,
        reason: '$package records when it was checked but not what would '
            'make it worth checking again',
      );
    }
  });

  test('every real dependency appears in one table or the other', () {
    // Flutter itself and the icon font are noise, not decisions.
    const uninteresting = {'flutter', 'cupertino_icons'};
    final unlisted = declared.keys
        .where((p) => !uninteresting.contains(p))
        .where((p) => !tabled.containsKey(p))
        .toList();
    expect(unlisted, isEmpty,
        reason: 'pubspec declares $unlisted, which the spec table does not '
            'mention — a dependency is a decision and belongs in the record');
  });
}

/// The `dependencies:` block of [pubspec], name to constraint.
///
/// Only that block: `dev_dependencies` are test tooling, not decisions the
/// design spec is answerable for.
Map<String, String> _pubspecDependencies(String pubspec) {
  final out = <String, String>{};
  var inside = false;
  for (final line in pubspec.split('\n')) {
    if (line.startsWith('dependencies:')) {
      inside = true;
      continue;
    }
    // Any other top-level key ends the block.
    if (inside && line.isNotEmpty && !line.startsWith(' ')) break;
    if (!inside) continue;

    final match = RegExp(r'^  ([a-z0-9_]+):\s*(\S*)\s*$').firstMatch(line);
    if (match == null) continue;
    // `flutter:\n    sdk: flutter` has no version; record it as present.
    out[match.group(1)!] = match.group(2)!.isEmpty ? 'sdk' : match.group(2)!;
  }
  return out;
}

/// Package names and versions from the markdown table beginning at [after].
///
/// The name is the first backticked token in the row; the version is the
/// first version-like token after it, which tolerates the surrounding bold
/// and the "(pinned exactly)" the table adds for emphasis.
Map<String, String> _tableVersions(String spec, {required String after}) {
  final start = spec.indexOf(after);
  if (start < 0) return const {};
  final out = <String, String>{};
  for (final line in spec.substring(start).split('\n').skip(2)) {
    if (!line.startsWith('|')) break; // the table ended
    final cells = line.split('|').map((c) => c.trim()).toList();
    final name = RegExp(r'`([a-z0-9_]+)`').firstMatch(line)?.group(1);
    if (name == null) continue;
    // `sdk` and `any` are the two constraints pub allows that carry no
    // number. Neither had appeared before `flutter_localizations`, so this
    // extracted nothing for them and the comparison below failed against a
    // table that was in fact correct.
    final version = cells.length > 3
        ? RegExp(r'\^?\d+\.\d+\.\d+|\b(?:sdk|any)\b')
            .firstMatch(cells[3])
            ?.group(0)
        : null;
    out[name] = version ?? '';
  }
  return out;
}

/// A constraint with its decoration removed, for comparison.
String _version(String raw) =>
    RegExp(r'\^?\d+\.\d+\.\d+|\b(?:sdk|any)\b').firstMatch(raw)?.group(0) ??
    raw;

/// The contiguous `#` comment block directly above the line starting [key].
///
/// Blank lines end it, so an unrelated comment further up is not attributed
/// to this dependency.
String _commentAbove(String pubspec, String key) {
  final lines = pubspec.split('\n');
  final at = lines.indexWhere((line) => line.startsWith(key));
  if (at < 0) return '';
  final block = <String>[];
  for (var i = at - 1; i >= 0; i--) {
    if (!lines[i].trimLeft().startsWith('#')) break;
    block.insert(0, lines[i]);
  }
  return block.join('\n');
}

/// The text of `### <number> ...` up to the next `###` heading or the end.
String _sectionBody(String spec, String number) {
  final start = RegExp('^### ${RegExp.escape(number)} .*\$', multiLine: true)
      .firstMatch(spec);
  if (start == null) return '';
  final rest = spec.substring(start.end);
  final next = RegExp(r'^### ', multiLine: true).firstMatch(rest);
  return next == null ? rest : rest.substring(0, next.start);
}

/// Whether [text] is a real calendar day, not merely parseable as one.
///
/// `DateTime.parse('2026-02-31')` returns 3 March rather than throwing, so a
/// parse that succeeds proves nothing about the day. Re-formatting what came
/// back and comparing is what catches a rollover.
bool _isRealDay(String text) {
  final DateTime parsed;
  try {
    parsed = DateTime.parse(text);
  } on FormatException {
    return false;
  }
  String two(int n) => n.toString().padLeft(2, '0');
  return '${parsed.year}-${two(parsed.month)}-${two(parsed.day)}' == text;
}

/// The dependencies that name one version and refuse every other.
///
/// A caret constraint is a decision to float. `sdk` is not a version at all —
/// the SDK decides. And `any` is the *loosest* constraint pub has, which is
/// why it belongs here as an exclusion rather than as a pin: the first draft
/// of this predicate said "not sdk and does not start with ^", which swept
/// `any` in and then demanded that a package with no constraint justify the
/// newer version it was supposedly refusing.
Set<String> _exactPins(Map<String, String> declared) => {
      for (final entry in declared.entries)
        if (entry.value != 'sdk' &&
            entry.value != 'any' &&
            !entry.value.startsWith('^'))
          entry.key,
    };
