import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/html_text.dart';

import 'screen_text.dart';

/// The scrape every privacy assertion is built on, tested on its own.
///
/// A helper that answers "can an answer reach the screen?" is worth exactly
/// what it can see, and its blind spots do not announce themselves — they
/// pass. Five hand-written copies of this scrape existed and each was blind
/// to something; none of them could fail because of it.
///
/// So the coverage is asserted here, per widget, rather than assumed. If
/// Flutter ever stops building a `RichText` inside a `Text`, or an
/// `EditableText` inside a `SelectableText`, this fails — and it fails here,
/// loudly, instead of turning five privacy assertions into no-ops.
void main() {
  Future<void> pumpAll(WidgetTester tester) => tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Column(children: [
            const Text('PLAIN'),
            Text.rich(const TextSpan(text: 'TEXTRICH')),
            const HtmlText('<p>HTML_<em>SPAN</em></p>'),
            RichText(text: const TextSpan(text: 'BARE_RICH')),
            const SelectableText('SELECTABLE'),
            TextField(controller: TextEditingController(text: 'FIELD')),
            const Tooltip(message: 'TOOLTIP', child: Icon(Icons.abc)),
            Semantics(label: 'SEMANTIC_LABEL', child: const SizedBox()),
          ]),
        ),
      ));

  testWidgets('sees every way this app puts a string on screen',
      (tester) async {
    await pumpAll(tester);
    final text = screenText(tester);

    // One expect per widget, so a regression names the widget it lost rather
    // than reporting that a long string no longer matches.
    expect(text, contains('PLAIN'), reason: 'a plain Text');
    expect(text, contains('TEXTRICH'), reason: 'Text.rich');
    expect(text, contains('HTML_SPAN'), reason: 'HtmlText');
    expect(text, contains('BARE_RICH'), reason: 'a bare RichText');
    expect(text, contains('SELECTABLE'), reason: 'SelectableText');
    expect(text, contains('FIELD'), reason: 'a TextField\'s contents');
    expect(text, contains('TOOLTIP'), reason: 'a Tooltip message');
    expect(text, contains('SEMANTIC_LABEL'), reason: 'a Semantics label');
  });

  testWidgets('sees strictly more than the two scrapes it replaces',
      (tester) async {
    await pumpAll(tester);

    // The old "Text family": what parse_panel, sync_panel and focus read.
    // It could not see a bare RichText, which is what HtmlText once rendered
    // and what a new widget can again.
    final textFamily = <String>[
      for (final w in tester.allWidgets)
        if (w is Text) ...[
          if (w.data != null) w.data!,
          if (w.textSpan != null) w.textSpan!.toPlainText(),
        ] else if (w is SelectableText && w.data != null)
          w.data!,
    ].join('\n');
    expect(textFamily, isNot(contains('BARE_RICH')),
        reason: 'the blind spot this helper exists to close');

    // The old "RichText family": what questions_screen and
    // practice_detail_screen read. It could not see a SelectableText, which
    // is how main.dart prints every debug dump.
    final richFamily = <String>[
      for (final w in tester.allWidgets)
        if (w is Text) w.data ?? '' else if (w is RichText) w.text.toPlainText(),
    ].join('\n');
    expect(richFamily, isNot(contains('SELECTABLE')),
        reason: 'the other blind spot');

    // And the union has neither.
    final union = screenText(tester);
    expect(union, contains('BARE_RICH'));
    expect(union, contains('SELECTABLE'));
  });

  testWidgets('the paths it covers only incidentally are covered on purpose',
      (tester) async {
    // Four ways text reaches a screen that no branch of the union names
    // directly. All four were probed and all four are seen — but each is seen
    // through a branch added for a different reason, so without this test one
    // of them could be removed as redundant and take these with it.
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Column(children: [
          // A Tooltip's *rich* message. The Tooltip branch reads `message`,
          // which is null here; this arrives through Semantics.
          Tooltip(
            richMessage: TextSpan(text: 'RICH_TOOLTIP'),
            child: Icon(Icons.abc),
          ),
          // A Text whose spoken label differs from its printed words. Both
          // must be visible: a leak into either is a leak.
          Text('PRINTED', semanticsLabel: 'SPOKEN'),
          // SelectableText.rich takes a span rather than a string, so
          // `SelectableText.data` is null and only EditableText has it.
          SelectableText.rich(TextSpan(text: 'SELECTABLE_RICH')),
        ]),
      ),
    ));
    await tester.pump();

    final text = screenText(tester);
    expect(text, contains('RICH_TOOLTIP'), reason: 'Tooltip.richMessage');
    expect(text, contains('PRINTED'), reason: 'the printed words');
    expect(text, contains('SPOKEN'), reason: 'the spoken label');
    expect(text, contains('SELECTABLE_RICH'), reason: 'SelectableText.rich');
  });

  testWidgets('an empty screen scrapes to nothing that looks like content',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    expect(screenText(tester).trim(), isEmpty);
  });
}
