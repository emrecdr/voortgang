import 'package:flutter/material.dart';

import '../format/html.dart';

/// StudyGo's question markup, rendered rather than flattened.
///
/// The questions and answers arrive as HTML. `plainText` in
/// `format/copy.dart` strips it, which is right for a semantics label or a
/// one-line summary and wrong for the screen a parent opens to read the
/// question: "Teken de afstand van punt *S* tot lijn *m*" loses the emphasis
/// that says which letters name the figure, and a list of steps loses the
/// steps.
///
/// The reading itself is `format/html.dart`, which is Flutter-free and shared
/// with `plainText` — the same tags, the same entities, the same whitespace
/// and figure rules. This file is only the last step: a run becomes a span.
/// They were two independent readers once and had already drifted three ways.
///
/// Images are named, not fetched. See [imageNotice].
class HtmlText extends StatelessWidget {
  const HtmlText(this.html, {super.key, this.style});

  final String html;

  /// The base style everything is rendered relative to. Emphasis and the rest
  /// are applied on top, so the caller keeps control of size and colour.
  final TextStyle? style;

  /// What a caller should say when [html] carried an image.
  ///
  /// The image is not fetched. Doing so would be a fresh request against
  /// StudyGo's servers for every question a parent opens, on a schedule this
  /// app does not control, for content StudyGo already shows in full — and
  /// this project fetches only what it has observed its own client fetch.
  static const String imageNotice =
      'This question included a drawing, which the app does not fetch. '
      'StudyGo shows it in full.';

  @override
  Widget build(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;
    return RichText(
      text: TextSpan(style: base, children: spansOf(html, base)),
    );
  }
}

/// [html]'s runs as spans, under [base].
///
/// The whole of the Flutter half: `format/html.dart` decided what the markup
/// says, and this decides what it looks like.
List<InlineSpan> spansOf(String html, TextStyle base) => [
      for (final run in readHtml(html))
        TextSpan(text: run.text, style: run.styleOn(base)),
    ];

extension on HtmlRun {
  /// [base] with this run's emphasis applied.
  ///
  /// A drawing marker is italic so it reads as a stand-in rather than as a
  /// word of the question.
  TextStyle styleOn(TextStyle base) {
    var style = base;
    if (italic || isDrawing) {
      style = style.copyWith(fontStyle: FontStyle.italic);
    }
    if (bold) style = style.copyWith(fontWeight: FontWeight.w600);
    if (underline) {
      style = style.copyWith(decoration: TextDecoration.underline);
    }
    // Flutter has no baseline shift on a TextSpan without a custom painter.
    // Smaller is the honest approximation, and enough that H2O cannot be read
    // as H2O.
    if (smaller) {
      style = style.copyWith(fontSize: (base.fontSize ?? 14) * 0.75);
    }
    return style;
  }
}

