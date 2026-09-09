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

  /// Every identifier a `catch` binds in [source].
  ///
  /// **Read out of the source rather than guessed at.** This was a fixed list
  /// — `e`, `err`, `error`, `exception` — chosen by looking at what the
  /// codebase happened to use, with a comment claiming the crude version had
  /// no false positives. True, and beside the point: the risk in a name list
  /// is not what it wrongly catches, it is what it silently misses. `catch
  /// (ex)`, `${ex}` and `ex.toString()` all sailed past it, and so did any
  /// name a future author picks that nobody thought to add here. The guard
  /// would have gone on passing, which is worse than not having it.
  ///
  /// `lib/` binds only `e`, `error` and the discard `_` today, so this
  /// changes no current verdict. It changes what happens the first time
  /// somebody writes a different name.
  ///
  /// `_` is dropped: it is the discard, it binds nothing anybody can
  /// interpolate, and scanning for `$_` would flag ordinary private
  /// identifiers.
  Set<String> caughtNames(String source) =>
      RegExp(r'catch\s*\(\s*([A-Za-z_][A-Za-z0-9_]*)')
          .allMatches(source)
          .map((m) => m.group(1)!)
          .where((name) => name != '_')
          .toSet();

  /// The lines of [source] that put a caught exception into a string.
  ///
  /// Returns zero-based indices, so a caller reporting them adds one.
  List<int> leakingLines(String source) {
    final names = caughtNames(source);
    if (names.isEmpty) return const [];
    final any = names.map(RegExp.escape).join('|');
    final leak = RegExp(r'\$(' '$any' r')\b'
        r'|\$\{(' '$any' r')\}'
        r'|\b(' '$any' r')\.toString\(\)');
    // The sanctioned form, built from the same names so that renaming the
    // caught variable cannot switch the exemption off while leaving the
    // detection on.
    final sanctioned = RegExp('(' '$any' r')\.runtimeType');

    final lines = source.split('\n');
    final offenders = <int>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      // Comments explain this rule at length and would otherwise trip it.
      if (line.trimLeft().startsWith('//')) continue;
      if (!leak.hasMatch(line)) continue;
      if (sanctioned.hasMatch(line)) continue;
      // A deliberate, argued exception, opted out in the lines above it.
      // Written as a marker rather than a path list so the reason lives
      // beside the code it excuses and moves with it.
      final preceding = lines.sublist((i - 12).clamp(0, i), i);
      if (preceding.any((l) => l.contains('redaction-ok:'))) continue;
      offenders.add(i);
    }
    return offenders;
  }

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
      final text = source.readAsStringSync();
      final lines = text.split('\n');
      for (final i in leakingLines(text)) {
        offenders.add('${source.path}:${i + 1}\n      ${lines[i].trim()}');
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
    // The negative control, and the reason this file is trustworthy. An empty
    // `offenders` list is only evidence of a clean tree if a dirty one would
    // have filled it — the same argument `pinned_client_test.dart` makes for
    // its own negative control.
    //
    // Written as whole sources rather than as single lines, because the
    // mechanism now needs a `catch` to read the name out of: testing the
    // regex alone would no longer test the guard.
    const leaks = [
      "void f() { try {} catch (e) { _dump = 'Failed: \$e'; } }",
      "void f() { try {} catch (e) { saveError = e.toString(); } }",
      "void f() { try {} catch (error) { Text(l.exportFailed('\$error')); } }",
      "void f() { try {} catch (e) { draft.fail(path, null, '\${e}'); } }",
    ];
    for (final source in leaks) {
      expect(leakingLines(source), isNotEmpty, reason: source);
    }
  });

  test('a renamed exception does not escape the guard', () {
    // The gap this guard was rewritten to close, stated as the thing that was
    // false. Against the old fixed name list — `e|err|error|exception` —
    // every line below passed, because `$ex` has no word boundary after the
    // `e` and `problem` was never on the list. The rule was one `catch (ex)`
    // away from being unenforced, silently.
    const renamed = [
      "void f() { try {} catch (ex) { _dump = 'Failed: \$ex'; } }",
      "void f() { try {} catch (ex) { _dump = 'Failed: \${ex}'; } }",
      "void f() { try {} catch (ex) { saveError = ex.toString(); } }",
      "void f() { try {} catch (problem) { _dump = 'Failed: \$problem'; } }",
      "void f() { try {} on X catch (thrown) { show('\$thrown'); } }",
    ];
    for (final source in renamed) {
      expect(leakingLines(source), isNotEmpty, reason: source);
    }
  });

  test('the sanctioned form is not flagged, whatever it is called', () {
    // So the guard cannot be satisfied by everyone simply avoiding the word
    // `error`, and so the exemption follows the rename as well as the
    // detection does.
    const allowed = [
      "void f() { try {} catch (e) { _dump = 'Failed: \${e.runtimeType}'; } }",
      "void f() { try {} catch (ex) { _dump = 'Failed: \${ex.runtimeType}'; } }",
      // The discard binds nothing that can be interpolated.
      "void f() { try {} catch (_) { final x = '\$_private'; } }",
      // No catch at all: nothing to leak.
      "void f() { final e = 3; print('\$e'); }",
    ];
    for (final source in allowed) {
      expect(leakingLines(source), isEmpty, reason: source);
    }
  });

  test('an opt-out still excuses the line it sits above', () {
    const optedOut = "void f() { try {} catch (e) {\n"
        "  // redaction-ok: nothing stored can reach this message.\n"
        "  show('\$e');\n"
        "} }";
    expect(leakingLines(optedOut), isEmpty);
  });
}
