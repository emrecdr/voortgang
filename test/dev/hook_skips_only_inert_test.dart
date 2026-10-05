import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The pre-commit hook decides when it is safe not to run this suite.
///
/// It got that wrong once. The first version ran only when a `.dart`,
/// `pubspec` or `analysis_options` file was staged — a denylist, which fails
/// open. Several tests read things that are none of those: the fixtures under
/// `test/fixtures/`, the goldens under `test/ui_preview/shots/`, and the
/// design spec, which `pubspec_matches_spec_test.dart` parses for its
/// dependency table. A commit touching only the spec would have skipped a
/// suite it can break, silently, and reported that it was doing so.
///
/// The hook is an allowlist now, so the failure mode is a suite that runs
/// when it need not. This asserts the allowlist stays honest: nothing on it
/// may be a path the suite reads.
void main() {
  /// The `INERT=` pattern out of the hook, as the shell hands it to `grep`.
  ///
  /// Read from the file rather than restated here, for the reason every
  /// source-reading guard in this project gives: a copy of the list would be
  /// a second representation of it, and this test exists precisely because
  /// two representations disagreed.
  String inertPattern() {
    final line = File('tool/hooks/pre-commit')
        .readAsLinesSync()
        .firstWhere((l) => l.startsWith('INERT='),
            orElse: () => throw StateError(
                'no INERT= line in tool/hooks/pre-commit — run from the '
                'package root, and check the hook still works this way'));
    return line.substring('INERT='.length).replaceAll("'", '');
  }

  /// Which of [paths] the hook would skip the suite for, matched by
  /// `grep -E` itself, as the hook matches them.
  ///
  /// Not imitated in Dart, because the imitation is how this guard could
  /// miss a skip: it read the pattern from the hook and then matched it by a
  /// simpler rule of its own — exact if it ended in `$`, a prefix otherwise —
  /// so a `\.md$` added to the hook made a spec-only commit skip the suite
  /// with every test here passing. One `grep` for the lot, not one per path.
  Set<String> inertAmong(Iterable<String> paths) {
    final dir = Directory.systemTemp.createTempSync('inert');
    try {
      final list = File('${dir.path}/paths')
        ..writeAsStringSync('${paths.join('\n')}\n');
      final grep =
          Process.runSync('grep', ['-E', '-e', inertPattern(), list.path]);
      // 0 is a match and 1 is none; anything else is grep refusing the
      // pattern, which must not read as "nothing is inert".
      if (grep.exitCode > 1) {
        throw StateError('grep -E rejected the INERT pattern: ${grep.stderr}');
      }
      return const LineSplitter().convert(grep.stdout as String).toSet();
    } finally {
      dir.deleteSync(recursive: true);
    }
  }

  bool isInert(String path) => inertAmong([path]).contains(path);

  test('the hook has an allowlist at all', () {
    // Guards the guard: if the hook goes back to a denylist this test would
    // otherwise pass by finding nothing to object to.
    expect(inertPattern(), startsWith('^README'));
    expect(isInert('README.md'), isTrue,
        reason: 'grep itself agrees the pattern matches what it lists');
  });

  test('nothing the suite reads is treated as inert', () {
    // The paths this project's tests open, gathered by hand because they are
    // few and because a grep over `File(` would miss the ones behind a
    // constant — which is exactly how the spec was missed the first time.
    const read = [
      'pubspec.yaml',
      'analysis_options.yaml',
      'docs/superpowers/specs/2026-08-24-studygo-progress-tracker-design.md',
      'test/fixtures/exercise_questions.json',
      'test/ui_preview/shots/phone.png',
      'lib/parser/events.dart',
      'lib/parser/parser_service.dart',
      'lib/export/pdf_export.dart',
      'lib/dev/endpoint_sweep.dart',
      'lib/metrics/metrics.dart',
      'tool/hooks/pre-commit',
      '.github/workflows/build.yml',
    ];

    expect(inertAmong(read), isEmpty,
        reason: 'a test reads these, so a commit that changes only them must '
            'not skip the suite');
  });

  test('no path a test spells out is treated as inert', () {
    // The hand list above is only as good as its upkeep, and it went stale:
    // `ci_pinning_test` began reading `.github/workflows` on 2026-09-28, the
    // hook still called `.github/` inert, and a workflow-only commit on
    // 2026-10-03 skipped the suite that checks those files. So, beside the
    // list: every string literal in a test that names a path existing in this
    // repository must not be on the allowlist. A constant still counts — it
    // is a literal somewhere. This file is left out, since its examples of
    // inert paths are literals too.
    final literal = RegExp(r'''['"]([A-Za-z0-9_.\-/]+)['"]''');
    final named = <String, String>{};
    for (final file in Directory('test').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (file.path.endsWith('hook_skips_only_inert_test.dart')) continue;
      for (final match in literal.allMatches(file.readAsStringSync())) {
        final path = match.group(1)!;
        if (FileSystemEntity.typeSync(path) == FileSystemEntityType.notFound) {
          continue;
        }
        named[path] = file.path;
      }
    }
    expect(named, isNotEmpty, reason: 'run from the package root');
    final offenders = [
      for (final path in inertAmong(named.keys)) '${named[path]}: $path',
    ];

    expect(offenders, isEmpty,
        reason: 'a test reads these, so a commit that changes only them must '
            'not skip the suite');
  });

  test('the files it does skip are genuinely read by nothing', () {
    // The other direction, so the allowlist cannot quietly grow to cover
    // everything and turn the hook into a no-op.
    for (final path in const [
      'README.md',
      'LICENSE',
      'docs/superpowers/plans/2026-08-31-phase8-hardening-and-intent.md',
    ]) {
      expect(isInert(path), isTrue, reason: '$path should not cost a suite');
    }
  });

  test('every path named above still exists', () {
    // A guard whose examples have rotted is a guard that proves nothing. The
    // spec path in particular is spelled out in two files and dated in its
    // name, so it is the one most likely to move.
    for (final path in const [
      'tool/hooks/pre-commit',
      'tool/check.sh',
      'docs/superpowers/specs/2026-08-24-studygo-progress-tracker-design.md',
      'test/fixtures/exercise_questions.json',
      'test/ui_preview/shots/phone.png',
    ]) {
      expect(File(path).existsSync(), isTrue, reason: '$path has moved');
    }
  });
}
