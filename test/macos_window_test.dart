import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/theme.dart';

/// That the Mac window opens wide enough for the layout made for it, and
/// comes back the size it was left.
///
/// The window opened at the width Flutter's template gives it, which is
/// under [wideLayoutWidth], so the two-column screen was never what anybody
/// saw first — and a window made wider was narrow again at the next launch.
/// It is Swift, so what is checked here is the source.
void main() {
  final code = File('macos/Runner/MainFlutterWindow.swift')
      .readAsLinesSync()
      .where((line) => !line.trimLeft().startsWith('//'))
      .join('\n');

  test('the first launch is wide enough for two columns', () {
    final size = RegExp(r'setContentSize\(NSSize\(width: (\d+), height: \d+\)\)')
        .firstMatch(code);
    expect(size, isNotNull);
    // The header decides from the width inside the page's margins and its
    // own, so the window has to be wider than the breakpoint by both.
    expect(int.parse(size![1]!), greaterThan(wideLayoutWidth + 4 * Gap.section));
  });

  test('a later launch takes the size it was left at', () {
    final restore = code.indexOf('setFrameUsingName(');
    final remember = code.indexOf('setFrameAutosaveName(');
    expect(restore, isNonNegative);
    expect(remember, greaterThan(restore),
        reason: 'naming the window first would save the template size over '
            'the one it was left at');
  });
}
