import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The test fixtures must build the dashboard's panels the way the app does.
///
/// **Why this exists.** `TrendsSection` takes an `onStep` callback, and it is
/// what puts the two period arrows on screen. `DashboardScreen` passes it;
/// neither the golden harness nor `accessibility_test.dart` did. So the one
/// harness that renders pixels was rendering a widget the app never shows, the
/// overflow check was checking a layout with two fewer children in it, and a
/// clipped forward arrow shipped and stayed shipped.
///
/// Nothing could have noticed. Both files were internally consistent, both
/// passed, and the omission is invisible unless you read the app and the
/// fixture side by side and diff them by eye.
///
/// **What this asserts.** Every named argument `DashboardScreen` passes to a
/// panel is passed by the fixtures too — or appears in [_exemptions] with a
/// reason. It cannot check that the *values* are representative; a fixture
/// passing `onStep: (_) {}` proves only that the arrows render. What it does
/// is make an omission a decision somebody wrote down, rather than a callback
/// nobody noticed was missing.
///
/// This reads source rather than running anything, so it belongs here and not
/// in `preview_test.dart` — that file is tagged `preview` and CI runs it on
/// macOS only, and a wiring mistake is not a question about rasterisers.
void main() {
  const app = 'lib/dashboard/dashboard_screen.dart';

  const fixtures = <String, String>{
    'the golden harness': 'test/ui_preview/preview_test.dart',
    'the accessibility harness': 'test/dashboard/accessibility_test.dart',
  };

  // `VolumeSection` joined the list on 2026-09-09, and the reason is worth
  // recording: adding a panel to the app changed no golden, because the
  // harnesses compose their own column and simply did not have it. This file
  // checks the *arguments* a panel is given, so a panel nobody passes at all
  // is exactly the gap it was written about, one level up.
  const panels = [
    'DashboardHeader',
    'TrendsSection',
    'FocusPanel',
    'VolumeSection',
  ];

  /// Arguments a fixture may leave out, and why.
  ///
  /// Keyed by fixture path, then widget, then argument. Adding an entry is the
  /// point: it costs a sentence, and the sentence is what a reader needs when
  /// they later wonder whether the gap was deliberate.
  const exemptions = <String, Map<String, Map<String, String>>>{
    'test/ui_preview/preview_test.dart': {
      'TrendsSection': {
        'onToday': 'Null is a real state and the one the shots are in — every '
            'fixture is anchored on the current period, where there is nowhere '
            'to go back to.',
        'canGoForward': 'Defaults to false, which is also the current-period '
            'state, so the shots show the disabled arrow. The enabled one is '
            'covered behaviourally in trends_test.dart.',
        'lead': 'The week card, which exists only in the week period; every '
            'shot is in the day period, where the app passes null too.',
      },
    },
    'test/dashboard/accessibility_test.dart': {
      'TrendsSection': {
        'onToday': 'As above: the fixtures sit on the current period.',
        'canGoForward': 'As above.',
        'lead': 'As above: the fixtures are in the day period.',
      },
      'DashboardHeader': {
        'goal': 'Deliberate, and stated at the call site: this harness measures '
            'the week strip in the state a parent who never set an aim sees, '
            'which is the majority state and the one whose contrast and tap '
            'targets were unchecked. The goldens shoot the other one.',
      },
    },
  };

  final appArguments = {
    for (final panel in panels)
      panel: _namedArgumentsTo(panel, File(app).readAsStringSync()),
  };

  test('the app really does pass what this test thinks it does', () {
    // A guard on the guard. If `_namedArgumentsTo` stops finding anything —
    // a rename, a formatter, a regex that rots — every assertion below
    // succeeds vacuously and says the fixtures are fine. This is what fails
    // instead.
    for (final panel in panels) {
      expect(appArguments[panel], isNotEmpty,
          reason: '$panel is built in $app, so it must take arguments');
    }
    expect(appArguments['TrendsSection'], contains('onStep'),
        reason: 'the argument whose absence from the fixtures started this');
  });

  for (final fixture in fixtures.entries) {
    final source = File(fixture.value).readAsStringSync();

    for (final panel in panels) {
      test('${fixture.key} builds $panel as the app builds it', () {
        final passed = _namedArgumentsTo(panel, source);
        // A fixture that does not use this panel at all has nothing to answer
        // for; the panels it does use are what this is about.
        if (passed.isEmpty) return;

        final exempt = exemptions[fixture.value]?[panel] ?? const {};
        final missing = appArguments[panel]!
            .difference(passed)
            .difference(exempt.keys.toSet())
            .toList()
          ..sort();

        expect(missing, isEmpty,
            reason: '$app passes these to $panel and ${fixture.value} does '
                'not. Either pass them, so the fixture renders what ships, or '
                'add each to `exemptions` with the reason it is safe to leave '
                'out.');
      });
    }
  }

  test('every exemption names an argument the app actually passes', () {
    // Otherwise an exemption outlives the argument it excused and quietly
    // widens the hole for the next one — the same way a stale `ignore:`
    // comment does.
    for (final fixture in exemptions.entries) {
      for (final panel in fixture.value.entries) {
        for (final argument in panel.value.entries) {
          expect(appArguments[panel.key], contains(argument.key),
              reason: '${fixture.key} excuses ${panel.key}.${argument.key}, '
                  'which $app no longer passes — delete the exemption');
          expect(argument.value, isNotEmpty,
              reason: 'an exemption without a reason is not one');
        }
      }
    }
  });
}

/// The named arguments passed to [widget] anywhere in [source].
///
/// The union across every call site, which is the right question for a file
/// holding several shots: different fixtures legitimately render different
/// states, and what matters is that the argument reaches the harness at all.
///
/// **Comments are stripped first.** They have to be — an argument introduced
/// by a `//` line reads as part of the previous token otherwise, and the first
/// version of this returned `{freshness, report}` for a `DashboardHeader` call
/// that plainly passes `week` three lines further down. Silently dropping
/// arguments is the one failure mode a guard like this must not have, because
/// it makes the guard agree with whatever it is checking.
Set<String> _namedArgumentsTo(String widget, String source) {
  final code = source
      .split('\n')
      .where((line) => !line.trimLeft().startsWith('//'))
      .join('\n');

  final found = <String>{};
  for (final match in RegExp('$widget\\(').allMatches(code)) {
    final body = _balanced(code, match.end);
    if (body == null) continue;

    // A named argument is `name:` at the top level of the argument list.
    // Nested calls, collection literals and closures are skipped by depth.
    var depth = 0;
    final token = StringBuffer();
    for (final rune in body.split('')) {
      if ('([{'.contains(rune)) depth++;
      if (')]}'.contains(rune)) depth--;
      if (depth == 0 && rune == ',') {
        token.clear();
        continue;
      }
      if (depth == 0 && rune == ':') {
        final name = token.toString().trim();
        if (RegExp(r'^[a-zA-Z_]\w*$').hasMatch(name)) found.add(name);
        token.clear();
        continue;
      }
      token.write(rune);
    }
  }
  return found;
}

/// The text between [start] and the `)` that closes the `(` before it.
///
/// Null when the parentheses never balance, which means the file did not parse
/// the way this expected and no answer is better than a truncated one.
String? _balanced(String source, int start) {
  var depth = 1;
  for (var i = start; i < source.length; i++) {
    if (source[i] == '(') depth++;
    if (source[i] == ')') depth--;
    if (depth == 0) return source.substring(start, i);
  }
  return null;
}
