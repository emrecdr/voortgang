import 'package:flutter/material.dart';

/// The app's visual system.
///
/// Until now the app ran `ThemeData(useMaterial3: true)` and nothing else,
/// which switches on Material 3's tonal machinery without telling it
/// anything. Every surface resolved to near-white and every label to
/// near-black, so a dashboard with a dozen distinct kinds of information
/// rendered as one undifferentiated column of text.
///
/// A seed fixes that, and the seed is chosen rather than defaulted. Indigo
/// is quiet, reads as reference material rather than as a product, and
/// carries none of the celebratory charge of the greens and oranges a
/// progress app reaches for by reflex. This is a parent's report; the
/// chrome should recede.
///
/// Nothing here touches the subject palette in `trends.dart`. Those hues are
/// data, validated against colour-vision-deficiency separation, and must not
/// drift when the theme does.
abstract final class AppTheme {
  static const Color _seed = Color(0xFF3F5B8B);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: brightness,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,

      // Cards carry the grouping this screen was doing with horizontal rules.
      // Filled rather than outlined: six outlined boxes down a page read as a
      // form to complete, where a tonal fill reads as panels of one document.
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),

      // A divider that separates without ruling a line across the reading.
      dividerTheme: DividerThemeData(
        space: 1,
        thickness: 1,
        color: scheme.outlineVariant.withValues(alpha: 0.5),
      ),

      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 1,
      ),

      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          side: WidgetStatePropertyAll(
            BorderSide(color: scheme.outlineVariant),
          ),
        ),
      ),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}

/// Spacing steps, so padding is chosen from a scale rather than per widget.
///
/// Four values, deliberately few. The screen had 4, 8, 12, 16, 20 and 24
/// scattered through it, which is not a rhythm — it is six people's
/// judgement averaged.
abstract final class Gap {
  /// Between a label and the thing it labels.
  static const double tight = 4;

  /// Between rows inside one panel.
  static const double inner = 8;

  /// Between a panel's heading and its body.
  static const double section = 16;

  /// Between panels.
  static const double panel = 20;
}
