import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Everything a person could read off a pumped screen.
///
/// Five test files grew their own version of this, and no two of them saw the
/// same set of widgets. They fell into two families that were each blind to
/// what the other caught:
///
/// - `parse_panel`, `sync_panel` and `focus` read `Text`, `SelectableText`
///   and `EditableText` — and **never `RichText`**, so an `HtmlText` was
///   invisible to them.
/// - `questions_screen` and `practice_detail_screen` read `Text` and
///   `RichText` — and **never `SelectableText`**, which is how `main.dart`
///   prints every debug dump, token description and failure list.
///
/// Every one of those helpers exists to answer one question: *can something
/// the child typed reach the screen?* A blind spot in that scrape does not
/// fail — it passes, quietly, about content it could not see. The same shape
/// of defect as the two HTML readers in `lib/format/html.dart`, and it had
/// already bitten once: four assertions in `questions_screen_test` passed
/// against spans their scrape could not read.
///
/// So this is one collector, and it is the union. The set below was not
/// reasoned out — it was measured, by pumping one of each widget and printing
/// which collector caught it:
///
/// | rendered by      | Text.data | Text.textSpan | RichText | SelectableText | EditableText | Tooltip |
/// |------------------|:---------:|:-------------:|:--------:|:--------------:|:------------:|:-------:|
/// | `Text`           |     ✓     |               |  **✓**   |                |              |         |
/// | `Text.rich`      |           |       ✓       |  **✓**   |                |              |         |
/// | `HtmlText`       |           |       ✓       |  **✓**   |                |              |         |
/// | `RichText`       |           |               |  **✓**   |                |              |         |
/// | `SelectableText` |           |               |          |       ✓        |    **✓**     |         |
/// | `TextField`      |           |               |          |                |    **✓**     |         |
/// | `Tooltip`        |           |               |          |                |              |  **✓**  |
///
/// Which is why there are four collectors here and not six: a `Text` builds a
/// `RichText` internally, so scraping `RichText` subsumes both `Text`
/// branches, and a `SelectableText` builds an `EditableText`, so scraping
/// `EditableText` subsumes it. Reading `Text.data` as well would only add
/// duplicates.
List<String> paintedStrings(WidgetTester tester) {
  final found = <String>[];
  for (final widget in tester.allWidgets) {
    // Covers Text, Text.rich and HtmlText in one branch — see the table above.
    if (widget is RichText) found.add(widget.text.toPlainText());
    // Covers SelectableText and TextField.
    if (widget is EditableText) found.add(widget.controller.text);
    // Not painted until hovered, and counted anyway: a tooltip is still a
    // place an answer could be read from.
    if (widget is Tooltip) {
      final message = widget.message;
      if (message != null) found.add(message);
    }
    // A screen reader speaks these, so a leak into one is still a leak.
    if (widget is Semantics) {
      final properties = widget.properties;
      for (final value in [
        properties.label,
        properties.value,
        properties.hint,
        properties.tooltip,
      ]) {
        if (value != null) found.add(value);
      }
    }
  }
  return found;
}

/// [paintedStrings] as one string, newline-separated.
///
/// Newlines rather than a visible separator so that a `contains` cannot match
/// across the seam between two unrelated widgets and report a phrase that
/// nothing on screen actually says.
String screenText(WidgetTester tester) => paintedStrings(tester).join('\n');

/// Asserts [landmark] is on screen: the half every absence check needs.
///
/// **An absence proves nothing about a screen that never drew.** Measured on
/// 2026-09-28 by making each widget's `build` return an empty box and running
/// its tests: 38 stayed green, every one of them a "and in the other case
/// this is *not* shown" check with nothing establishing that the screen had
/// rendered at all. [landmark] is something that screen really says in that
/// test's state — not `find.byType`, which finds a widget that drew nothing.
void expectDrawn(WidgetTester tester, String landmark) {
  expect(screenText(tester), contains(landmark),
      reason: 'the screen under test must have drawn before an absence '
          'on it can mean anything');
}

