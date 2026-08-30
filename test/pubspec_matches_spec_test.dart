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
    final version = cells.length > 3
        ? RegExp(r'\^?\d+\.\d+\.\d+').firstMatch(cells[3])?.group(0)
        : null;
    out[name] = version ?? '';
  }
  return out;
}

/// A constraint with its decoration removed, for comparison.
String _version(String raw) =>
    RegExp(r'\^?\d+\.\d+\.\d+').firstMatch(raw)?.group(0) ?? raw;
