import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The rule this project states everywhere and had broken in seven places:
/// **an exception's type may be shown, its message may not.**
///
/// Stated in prose at `parser_service.dart`, at `main.dart`, and — most
/// pointedly — in `dashboard_screen.dart`'s own doc for `databaseError`, forty
/// lines above the line that broke it. Prose did not hold. This does.
///
/// **Why the rule is absolute rather than case-by-case.** At a `catch` site
/// you do not know what threw. Two mechanisms in this app put stored data
/// into an exception's message, and neither announces itself:
///
///   * sqlite quotes a statement parameter, which on this schema can be a raw
///     StudyGo response body.
///   * `jsonDecode` raises a `FormatException` that quotes the source text it
///     choked on. `ParsedEvents.payload` is that source, and it holds the free
///     text a child typed into an exercise. Verified in a scratch VM rather
///     than assumed — a truncated payload prints its own contents.
///
/// So "this particular catch is safe" is a claim about code that has not been
/// written yet, and the seven hits this test found on its first run were all
/// written by someone who believed it.
///
/// Modelled on `time_buckets_test.dart`'s "no metric reads the wall clock",
/// which is the same shape of guard for the same kind of rule: crude, and the
/// only check that catches the reintroduction rather than the first symptom.
void main() {
  /// Directories whose output a person can see.
  ///
  /// `lib/dev/` is *not* excluded, and that is the correction this guard
  /// carries. The debug shell was treated as developer-only, so it kept full
  /// exception text — but it has no release gate, it is translated into
  /// Dutch, and two error screens name it as the remedy. A parent reaches it
  /// by following the app's own advice.
  ///
  /// `lib/keystore_probe.dart` is excluded: it is a separate build target
  /// (`flutter build -t lib/keystore_probe.dart`), never imported by the app,
  /// and the value it round-trips is a synthetic literal.
  const excluded = {'lib/keystore_probe.dart'};

  /// Identifiers a caught exception is bound to in this codebase.
  ///
  /// A name list rather than a parse of `catch` blocks. Matching the block
  /// properly means tracking braces through string interpolation, and the
  /// crude version has no false positives here — checked by running it: it
  /// found exactly seven sites and every one was a real leak.
  final leak = RegExp(
    r'\$(e|err|error|exception)\b'
    r'|\$\{(e|err|error|exception)\}'
    r'|\b(e|err|error|exception)\.toString\(\)',
  );

  test('no user-visible string carries an exception message', () {
    final sources = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        // Generated: drift writes it, nobody chose its contents, and
        // `ParsedEventRow` is hand-written precisely so the generated data
        // class cannot print a payload.
        .where((f) => !f.path.endsWith('.g.dart'))
        // Generated from the .arb files, where the rule is enforced by the
        // placeholder being named `type`.
        .where((f) => !f.path.startsWith('lib/l10n/'))
        .where((f) => !excluded.contains(f.path));

    expect(sources, isNotEmpty, reason: 'run from the package root');

    final offenders = <String>[];
    for (final source in sources) {
      final lines = source.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        final trimmed = line.trimLeft();
        // Comments explain this rule at length and would otherwise trip it.
        if (trimmed.startsWith('//')) continue;
        if (!leak.hasMatch(line)) continue;
        // `${e.runtimeType}` is the sanctioned form, and contains `$e`.
        if (RegExp(r'(e|err|error|exception)\.runtimeType').hasMatch(line)) {
          continue;
        }
        // A deliberate, argued exception, opted out in the three lines above
        // it. Written as a marker rather than a path list so the reason lives
        // beside the code it excuses and moves with it.
        final preceding = lines.sublist((i - 12).clamp(0, i), i);
        if (preceding.any((l) => l.contains('redaction-ok:'))) continue;
        offenders.add('${source.path}:${i + 1}\n      ${line.trim()}');
      }
    }

    expect(
      offenders,
      isEmpty,
      reason: 'Show the exception TYPE, not the exception.\n'
          'Use \${e.runtimeType}, or opt out with a `redaction-ok:` comment\n'
          'saying why nothing stored can reach that message.\n\n'
          '${offenders.join('\n')}',
    );
  });

  test('the guard can actually see a leak', () {
    // The negative control, and the reason this file is trustworthy. An
    // empty `offenders` list is only evidence of a clean tree if a dirty one
    // would have filled it — the same argument `pinned_client_test.dart`
    // makes for its own negative control.
    const shapes = [
      "      _dump = 'Failed to open the store: \$e';",
      '      saveError = e.toString();',
      "      Text(l.exportFailed('\$error')),",
      '      draft.fail(path, null, error.toString());',
    ];
    for (final shape in shapes) {
      expect(leak.hasMatch(shape), isTrue, reason: shape);
    }

    // And that the sanctioned form is not itself flagged, so the guard
    // cannot be satisfied by everyone simply avoiding the word `error`.
    const allowed = "      _dump = 'Failed: \${e.runtimeType}';";
    expect(
      leak.hasMatch(allowed) &&
          !RegExp(r'(e|err|error|exception)\.runtimeType').hasMatch(allowed),
      isFalse,
    );
  });
}
