import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/theme.dart';

/// Whether the palette is legible, decided by arithmetic rather than by
/// looking at pixels.
///
/// **This exists because the rendered check could not be trusted everywhere.**
/// `accessibility_test.dart` runs `textContrastGuideline`, which rasterises
/// the widget tree and samples the darkest and lightest pixels inside each
/// text node. That is the stronger check in principle — it sees the colours a
/// widget actually resolved, including ones nobody wrote down — and it is
/// platform-dependent in practice. The first CI run failed it on Linux at
/// 2.35 against a required 4.5, for text whose real colours are 8.7:1: with no
/// fully-covered pixel in a short 14px line, the darkest sample was an
/// antialiased edge.
///
/// So the two checks split the job. That one runs on macOS, on the rendering
/// this project actually looks at, and catches a widget using a pair nobody
/// declared. This one runs everywhere and checks the decision — the palette
/// `AppTheme` generates from its seed, pair by pair, in both brightnesses.
///
/// The seed is chosen rather than defaulted (see `AppTheme`), and
/// `ColorScheme.fromSeed` is well-behaved but not infallible: it is a tonal
/// algorithm, and a future Flutter could re-tune it. Nothing in this project
/// would have noticed.
void main() {
  /// WCAG 2.x contrast ratio between two opaque colours.
  ///
  /// `Color.computeLuminance` is Flutter's own implementation of the
  /// standard's relative-luminance formula, so the only arithmetic here is the
  /// ratio itself. Writing out the luminance by hand would be a second
  /// implementation of a specification that already has one in the SDK.
  double ratio(Color a, Color b) {
    final x = a.computeLuminance();
    final y = b.computeLuminance();
    return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
  }

  /// Every foreground/background pair the app actually puts together.
  ///
  /// Named pairs rather than every combination the scheme allows: a
  /// `ColorScheme` offers dozens of colours and only some of them ever meet.
  /// A test over the cross product would fail on pairs no screen renders and
  /// teach its reader to add exceptions.
  Map<String, (Color, Color)> pairsOf(ColorScheme s) => {
        'body text on the page': (s.onSurface, s.surface),
        'muted text on the page': (s.onSurfaceVariant, s.surface),
        'body text on a card': (s.onSurface, s.surfaceContainerLow),
        'muted text on a card': (s.onSurfaceVariant, s.surfaceContainerLow),
        // The drill-down affordance, and the one coloured text in the app.
        'a link on the page': (s.primary, s.surface),
        'a link on a card': (s.primary, s.surfaceContainerLow),
        // The sync-failure strip.
        'the error strip': (s.onErrorContainer, s.errorContainer),
        // The notices: a sign-in that runs out soon, numbers a few hours old.
        'the advisory strip': (s.onSecondaryContainer, s.secondaryContainer),
      };

  for (final theme in [('light', AppTheme.light()), ('dark', AppTheme.dark())]) {
    group('in ${theme.$1}', () {
      pairsOf(theme.$2.colorScheme).forEach((what, pair) {
        test('$what clears 4.5:1', () {
          // 4.5 is WCAG AA for normal-size text, which is what all of these
          // are. The large-text allowance of 3.0 is deliberately not used:
          // every pair above is applied at body sizes somewhere.
          expect(ratio(pair.$1, pair.$2), greaterThanOrEqualTo(4.5),
              reason: '$what is ${ratio(pair.$1, pair.$2).toStringAsFixed(2)}'
                  ':1 in ${theme.$1}');
        });
      });
    });
  }

  test('the two brightnesses are not the same palette', () {
    // Guards the guard. If `AppTheme.dark()` ever returned the light scheme
    // the loop above would pass twice and prove half as much, and dark mode
    // was defined for a phase before anything rendered it.
    expect(AppTheme.light().colorScheme.surface,
        isNot(AppTheme.dark().colorScheme.surface));
  });
}
