import 'package:flutter/material.dart';

/// StudyGo's question markup, rendered rather than flattened.
///
/// The questions and answers arrive as HTML. `plainText` in
/// `format/copy.dart` strips it, which is right for a semantics label or a
/// one-line summary and wrong for the screen a parent opens to read the
/// question: "Teken de afstand van punt *S* tot lijn *m*" loses the emphasis
/// that says which letters name the figure, and a list of steps loses the
/// steps.
///
/// **A deliberately small subset, and safe beyond it.** Emphasis, strong,
/// underline, paragraphs, breaks, lists, sub- and superscript. Anything else —
/// a table, a tag StudyGo adds next term, malformed markup — renders its text
/// content and drops the tag, so the worst an unknown element can do is lose
/// its formatting. Nothing is executed, nothing is fetched, and no package is
/// added for what amounts to eight tags.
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
    return RichText(text: TextSpan(style: base, children: parseHtml(html, base)));
  }
}

/// The subset renderer, exposed for testing.
///
/// Returns the spans for [html] under [base]. A block element ends its line;
/// the caller gets one flat span list with newlines in it rather than a tree,
/// because a question is prose and not a layout.
List<InlineSpan> parseHtml(String html, TextStyle base) {
  final spans = <InlineSpan>[];
  final styles = <TextStyle>[base];
  final buffer = StringBuffer();

  void flush() {
    if (buffer.isEmpty) return;
    spans.add(TextSpan(text: buffer.toString(), style: styles.last));
    buffer.clear();
  }

  /// A newline, but never two in a row and never one to open with. Block tags
  /// are generous in real markup — `</p><p>` is two closes and an open — and
  /// without this the page grows a blank line between every sentence.
  void breakLine() {
    flush();
    final last = spans.isEmpty ? null : spans.last;
    if (last == null) return;
    if (last is TextSpan && (last.text ?? '').endsWith('\n')) return;
    spans.add(TextSpan(text: '\n', style: styles.last));
  }

  /// How many `<figure>` elements are open. An `<img>` inside one has already
  /// been announced by the figure.
  var figureDepth = 0;

  void mark() {
    flush();
    spans.add(TextSpan(
      text: '[drawing]',
      style: styles.last.copyWith(fontStyle: FontStyle.italic),
    ));
  }

  for (final token in _tokenise(html)) {
    switch (token) {
      case _Text(:final value):
        buffer.write(_decode(value));
      case _Tag(:final name, :final closing):
        switch (name) {
          case 'br':
            breakLine();
          case 'p' || 'div' || 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
            breakLine();
          case 'li':
            if (!closing) {
              breakLine();
              flush();
              buffer.write('• ');
            } else {
              breakLine();
            }
          case 'ul' || 'ol':
            breakLine();
          // Named where it stands, so a question that is a diagram does not
          // read as a question with a sentence missing.
          //
          // Once per drawing, not once per tag. `<figure><img></figure>` is
          // the shape StudyGo actually sends, and marking both elements
          // printed "[drawing][drawing]" — which is how this was found.
          case 'figure':
            if (closing) {
              if (figureDepth > 0) figureDepth--;
            } else {
              figureDepth++;
              mark();
            }
          case 'img' || 'svg':
            if (!closing && figureDepth == 0) mark();
          case 'em' || 'i' || 'strong' || 'b' || 'u' || 'sub' || 'sup':
            flush();
            if (closing) {
              if (styles.length > 1) styles.removeLast();
            } else {
              styles.add(_apply(styles.last, name));
            }
          // Everything else keeps its text and loses its tag.
          default:
            break;
        }
    }
  }
  flush();

  // A trailing break earns nothing.
  while (spans.isNotEmpty &&
      spans.last is TextSpan &&
      ((spans.last as TextSpan).text ?? '').trim().isEmpty) {
    spans.removeLast();
  }
  return spans;
}

TextStyle _apply(TextStyle base, String tag) => switch (tag) {
      'em' || 'i' => base.copyWith(fontStyle: FontStyle.italic),
      'strong' || 'b' => base.copyWith(fontWeight: FontWeight.w600),
      'u' => base.copyWith(decoration: TextDecoration.underline),
      // Flutter has no baseline shift on a TextSpan without a custom painter.
      // A smaller size is the honest approximation: it reads as a subscript
      // and cannot be mistaken for body text, which is what H2O needs.
      'sub' || 'sup' => base.copyWith(
          fontSize: (base.fontSize ?? 14) * 0.75,
        ),
      _ => base,
    };

sealed class _Token {
  const _Token();
}

final class _Text extends _Token {
  const _Text(this.value);
  final String value;
}

final class _Tag extends _Token {
  const _Tag(this.name, {required this.closing});
  final String name;
  final bool closing;
}

/// Splits [html] into tags and the text between them.
///
/// A `<` that does not open a well-formed tag is text, not a parse error.
/// School prose contains "5 < 7", and losing the rest of a question to it
/// would be a poor trade for strictness.
Iterable<_Token> _tokenise(String html) sync* {
  final pattern = RegExp(r'<\s*(/?)\s*([a-zA-Z][a-zA-Z0-9]*)\b[^>]*?/?\s*>');
  var index = 0;
  for (final match in pattern.allMatches(html)) {
    if (match.start > index) yield _Text(html.substring(index, match.start));
    // Whether a tag closed itself is not information this renderer uses:
    // `<br>` and `<br/>` mean the same thing, and a figure is counted rather
    // than shape-matched.
    yield _Tag(
      match.group(2)!.toLowerCase(),
      closing: match.group(1) == '/',
    );
    index = match.end;
  }
  if (index < html.length) yield _Text(html.substring(index));
}

const _entities = {
  '&nbsp;': ' ',
  '&amp;': '&',
  '&lt;': '<',
  '&gt;': '>',
  '&quot;': '"',
  '&#39;': "'",
  '&apos;': "'",
  '&hellip;': '…',
  '&mdash;': '—',
  '&ndash;': '–',
  '&deg;': '°',
  '&times;': '×',
  '&divide;': '÷',
  '&frac12;': '½',
  '&sup2;': '²',
  '&sup3;': '³',
};

/// The entities that turn up in Dutch school prose, and no others.
///
/// An unrecognised entity is left as it stands rather than guessed at:
/// "&pound;5" reading oddly beats "5" quietly losing a unit.
String _decode(String text) {
  var out = text;
  for (final entry in _entities.entries) {
    out = out.replaceAll(entry.key, entry.value);
  }
  return out;
}
