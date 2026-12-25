import 'dart:math' as math;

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
/// judgement averaged. Twelve is written [inner] + [tight] where it is still
/// wanted, rather than being let back in as a fifth step.
///
/// The scale governs the rhythm *between* elements. Optical adjustments
/// inside one composite widget — the 2px between two lines of a tile, the 6px
/// inside a chip — stay literal on purpose: they are smaller than [tight] and
/// were never part of the scatter this replaced. Tokenising them would say
/// they belong to the same system, and a later change to the panel rhythm
/// would then silently reflow the insides of every tile.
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

/// The smallest a thing you can tap is allowed to be.
///
/// 48 is Android's floor and the stricter of the two platform minimums, so
/// meeting it meets iOS's 44 as well. It is a separate constant from [Gap]
/// because it is not a rhythm choice — it is the size of a fingertip, and it
/// does not move when the spacing scale does.
///
/// Added 2026-08-31, when `test/dashboard/accessibility_test.dart` measured
/// the app for the first time and found two controls under it: the counts
/// link in a practice-detail run row, at 20 logical pixels tall, and
/// [DrillDownRow] at 36. The second is the more interesting failure — it did
/// not fail the guideline, because its semantics merge into a larger parent
/// node and the guideline measures the merged node. Its own size was still
/// wrong, and the day the surrounding tree changed it would have become a
/// 36-pixel target with nothing to say so.
const double minimumTapTarget = 48;

/// The width at which the dashboard stops being a phone layout.
///
/// One definition, because there were two and they were the same number by
/// luck rather than by agreement. `DashboardScreen._content` used a literal
/// 840 to decide between one column and two, and the header did not know
/// about it at all — so the header stayed a single stacked column at every
/// width, including the one where everything below it had already split.
///
/// 840 is Material 3's medium/expanded boundary: below it a window is a
/// phone or a narrow split view, above it there is room for genuinely
/// parallel content rather than the same column with wider margins.
///
/// Not a [Gap] step for the same reason [minimumTapTarget] is not: it
/// describes the device, not the rhythm, and it must not move when the
/// spacing scale does.
const double wideLayoutWidth = 840;

/// Whether the app bar has room for words on its buttons.
///
/// The window's width and not the bar's own, because the bar is as wide as
/// the window, and measured in the reader's text size: larger words need more
/// of it. Without the room the buttons are icons, or the name of the app has
/// none left; `app_bar_test.dart` measures that.
bool barHasWords(BuildContext context) {
  final size = Theme.of(context).textTheme.labelLarge?.fontSize ?? 14;
  return MediaQuery.sizeOf(context).width / wideLayoutWidth >=
      MediaQuery.textScalerOf(context).scale(size) / size;
}

/// A button of the app bar with its word, where [barHasWords].
///
/// For the child of a [PopupMenuButton] too, which draws none of its own: the
/// three buttons are one row, and must not look like two kinds. Nor sound
/// like it: a tap on a plain child is no button to a screen reader.
class BarButtonLabel extends StatelessWidget {
  const BarButtonLabel({super.key, required this.icon, required this.label});

  final Widget icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: minimumTapTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.inner),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              const SizedBox(width: Gap.inner),
              Text(
                label,
                style: theme.textTheme.labelLarge
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A panel's heading row: a neutral icon, the title, and whatever the panel
/// puts on the right.
///
/// **The one part all three panel shells already agreed on.**
/// `trends.dart`'s `_Panel`, `focus.dart`'s `_SectionCard` and
/// `volume.dart`'s `_Card` each built this Row, and the three were identical
/// down to the 18-pixel icon and `Gap.inner`. What they do *not* agree on is
/// the spacing around the subtitle below it — trends uses `Gap.tight` and
/// `Gap.section` where the other two use `2` and `Gap.inner + Gap.tight` —
/// so that part is deliberately left where it is. Merging it would pick a
/// rhythm for a panel whose look nobody asked to change, which is a design
/// decision rather than a deduplication.
///
/// The icon is neutral by policy, as `_SectionCard.icon` says: nothing that
/// congratulates and nothing that alarms.
///
/// [trailing] is for a panel that puts controls beside its title —
/// `_SectionCard` shows a row count and an expand chevron when it is
/// collapsible. Empty for the panels that do not.
class PanelTitle extends StatelessWidget {
  const PanelTitle({
    super.key,
    required this.icon,
    required this.title,
    this.trailing = const [],
  });

  final IconData icon;
  final String title;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: Gap.inner),
        Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
        ...trailing,
      ],
    );
  }
}


/// The way into a screen with more detail on it.
///
/// One definition because the app now has three of these and had two
/// definitions of them — `trends.dart`'s way into the day's exercises and
/// `practice_detail_screen.dart`'s way into a topic's questions were the same
/// widget written twice, differing only in the sentence. Tap target, chevron
/// and radius are one decision, and a third drill-down should not be a third
/// copy.
///
/// The label says what is behind it rather than "See more": the count is what
/// decides whether it is worth a tap.
class DrillDownRow extends StatelessWidget {
  const DrillDownRow({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        // The padding below gives 36 against a one-line label, which is under
        // [minimumTapTarget]. Constrained rather than padded further so a
        // label that wraps to two lines keeps its own height instead of
        // gaining dead space it does not need.
        constraints: const BoxConstraints(minHeight: minimumTapTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Gap.inner),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.primary),
                ),
              ),
              Icon(Icons.chevron_right,
                  size: 20, color: theme.colorScheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

/// A sentence the screen interrupts itself to say.
///
/// One definition because there were two, and they had already drifted. The
/// header's staleness notice and the scaffold's failed-sync banner were the
/// same widget written twice — same `errorContainer`, same 18px icon, same
/// `Gap.section` / `Gap.inner + Gap.tight` padding, same `Expanded` text in
/// `onErrorContainer` — differing in one thing nobody chose: one set
/// `bodyMedium` and the other `bodySmall`. Both appear at once whenever a
/// sync fails over data that is already stale, which is the common case
/// rather than a corner: the failure is *why* it is stale. So the screen
/// stacked two identical-looking strips at two different type sizes.
///
/// [DrillDownRow] above makes the same argument for the same reason, and a
/// third alert should not be a third copy.
///
/// **[Interrupt.banner] and [Interrupt.panel] rather than a flag**, because the difference is not
/// a style knob: it is whether the strip belongs to the window or to a card,
/// and that decides the radius, the width and where the caller may put it.
///
/// Still a sentence rather than an alarm — no exclamation and no colour
/// beyond the scheme's own error container. The tone rule `header.dart`
/// states applies to bad news as much as to good: this reports, it does not
/// nag.
class Interrupt extends StatelessWidget {
  /// Full-bleed against the window's edges, above everything else.
  const Interrupt.banner({super.key, required this.icon, required this.text})
      : action = null,
        advisory = false,
        _inset = false;

  /// Inset and rounded, sitting inside a card with the content it qualifies.
  const Interrupt.panel({
    super.key,
    required this.icon,
    required this.text,
    this.action,
    this.advisory = false,
  }) : _inset = true;

  final IconData icon;
  final String text;

  /// A notice rather than a fault: a sign-in that runs out in a few days, or
  /// numbers a few hours behind. Drawn in the secondary container, not the
  /// error one — in the same red as a sign-in that has failed, a reminder
  /// read as an alarm, which is the nagging this app's copy refuses.
  final bool advisory;

  /// The remedy, where the sentence names one and the screen can perform it.
  /// An [Interrupt.panel]'s only: no banner names one yet.
  ///
  /// **Added because a strip said "Sign in again to sync" with nothing to
  /// press.** Reported from use on 2026-09-26: the only Sign in button was on
  /// the first-run screen, which a store with data never shows again. A
  /// sentence that tells somebody to do something is a door, and this is
  /// where the handle goes.
  ///
  /// Null is the common case and draws nothing: most of what this strip says
  /// has no action behind it, and inventing one would turn a report into a
  /// nag — the tone rule above.
  final ({String label, VoidCallback onPressed})? action;
  final bool _inset;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = advisory ? scheme.onSecondaryContainer : scheme.onErrorContainer;
    final glyph = Icon(icon, size: 18, color: ink);
    const gap = SizedBox(width: Gap.inner);
    // `bodyMedium`, which is the larger of the two sizes this replaced. A
    // strip that exists to say the numbers below it may be wrong should not
    // be set smaller than the numbers.
    final sentence = Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: ink),
    );
    final button = switch (action) {
      (:final label, :final onPressed) => TextButton(
          // Default density, not compact. Compact would keep the strip a few
          // pixels slimmer and drew a 40dp target — measured by
          // `accessibility_test`, which fails anything under Android's 48. On
          // the one control a parent is being asked to press, that trade goes
          // to the thumb.
          style: TextButton.styleFrom(foregroundColor: ink),
          onPressed: onPressed,
          child: Text(label),
        ),
      null => null,
    };
    // Below the sentence once text is large. Beside it, at 2x on a phone the
    // button kept its width and left the sentence about 160dp — eight lines,
    // a word or two each.
    final stacked =
        button != null && MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    return Container(
      width: _inset ? null : double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.section,
        vertical: Gap.inner + Gap.tight,
      ),
      decoration: BoxDecoration(
        color: advisory ? scheme.secondaryContainer : scheme.errorContainer,
        borderRadius: _inset ? BorderRadius.circular(12) : null,
      ),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [glyph, gap, Expanded(child: sentence)],
                ),
                Align(alignment: AlignmentDirectional.centerEnd, child: button),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                glyph,
                gap,
                Expanded(child: sentence),
                if (button != null)
                  Padding(
                    padding: const EdgeInsets.only(left: Gap.inner),
                    child: button,
                  ),
              ],
            ),
    );
  }
}

/// [content] padding with whatever the system has reserved added to it.
///
/// **Android 16 is why this exists.** The app targets SDK 36, where
/// edge-to-edge is not a choice — `windowOptOutEdgeToEdgeEnforcement` is gone,
/// so the window always extends under the status bar and the navigation bar.
/// Flutter reports that correctly: inside a `Scaffold` body,
/// `MediaQuery.padding` still carries the bottom inset.
///
/// What loses it is one line further down. `BoxScrollView` absorbs
/// `MediaQuery` padding **only when its own `padding` is null**; the moment a
/// caller writes `padding: EdgeInsets.all(16)` that absorption is switched
/// off, silently and with nothing to say so. Every scroll view in this app
/// sets its padding, so every one of them was blind to the inset.
///
/// Measured on a Pixel 8 geometry (412x915) rather than reasoned about: the
/// last panel's bottom edge landed at y=899 — **the same y whether the
/// system inset was 24 or 48**, which is the proof that nothing was
/// responding to it at all. That is 8 logical pixels under the gesture
/// handle, and 32 under a three-button bar.
///
/// Added rather than replaced, and to all four sides. Where the `Scaffold`
/// has already consumed a side the inset is zero and this is a no-op, so
/// there is no need for this function — or its caller — to know which sides
/// that is. Horizontal is included for a landscape phone with a cutout,
/// where left and right are the ones that matter.
///
/// This is deliberately not [SafeArea]. Material's own guidance is that
/// scrolling content should pass *under* the navigation bar rather than stop
/// short of it — the background bleeds, the content clears. `SafeArea` would
/// inset the viewport itself and cut the bleed off at a hard edge.
///
/// [maxWidth] is the widest the content runs before it is centred: the rest
/// of a wide window becomes side padding. Padding rather than a narrower
/// scroll view, so the scrollbar stays at the window's edge and the whole
/// window still scrolls. A reading width unless the screen says otherwise,
/// so a new screen is capped without having to remember to ask; see
/// [screenMaxWidth] for the one that asks for more.
EdgeInsets scrollPadding(
  BuildContext context,
  EdgeInsets content, {
  double maxWidth = readingMaxWidth,
}) {
  final system = MediaQuery.paddingOf(context);
  final side =
      math.max(0.0, (MediaQuery.sizeOf(context).width - maxWidth) / 2);
  return EdgeInsets.fromLTRB(
    content.left + system.left + side,
    content.top + system.top,
    content.right + system.right + side,
    content.bottom + system.bottom,
  );
}

/// The widest the dashboard runs, padding included.
///
/// Uncapped, a 2240-wide window ran lines of about 950 px and put the
/// period arrows about 900 px from the switcher they belong to. 1280 keeps
/// the two-column layout with columns a reader can follow across.
const double screenMaxWidth = 1280;

/// The widest a screen of prose or one list runs: the drill-downs, the
/// first-run and cannot-open screens. About the measure of a page.
const double readingMaxWidth = 760;
