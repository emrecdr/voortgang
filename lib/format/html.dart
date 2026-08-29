/// Reading StudyGo's markup, once.
///
/// Question bodies and answer displays arrive as HTML. Two consumers want two
/// different things out of it — a screen wants styled spans, a comparison and
/// a one-line label want plain text — and for a while they each had their own
/// reader. They diverged in three measurable ways before anyone noticed:
///
/// 1. **Entities.** One decoded eleven, the other sixteen. The five extras
///    were `&times; &divide; &frac12; &sup2; &sup3;` — precisely the set a
///    maths answer needs — and they were missing from the reader used for the
///    answer lines. `12&sup2;` read "12²" as an option and "12&sup2;" on the
///    "Correct answer" line directly beneath it.
/// 2. **Figures.** One emitted a marker, the other dropped them, so a drawing
///    answer rendered "[drawing]" as an option and an empty string as the
///    answer.
/// 3. **Whitespace.** One collapsed it, the other did not, so pretty-printed
///    markup would have rendered with its source indentation.
///
/// A shared constant would have fixed the first and left the other two, which
/// is worse than honest duplication: it looks unified. The tags, the entities,
/// the whitespace rule and the figure rule are one decision each, and this is
/// where all four are made.
///
/// Flutter-free on purpose. Only the last step — turning a run into a span —
/// needs a widget library, and that lives in `dashboard/html_text.dart`.
library;

/// One stretch of text and what it carries.
///
/// A flat list rather than a tree. `HtmlText`'s own doc argued this and it is
/// right: a question is prose, not a layout, and neither consumer wants to
/// walk a DOM to render a sentence.
final class HtmlRun {
  /// Already whitespace-collapsed and entity-decoded. A `\n` here is a break
  /// a block element earned.
  final String text;

  final bool italic;
  final bool bold;
  final bool underline;

  /// `sub` and `sup`. Rendered smaller rather than offset, which is the honest
  /// approximation without a custom painter, and enough that H₂O cannot be
  /// read as H2O.
  final bool smaller;

  /// The placeholder standing in for an image the app does not fetch.
  ///
  /// Named as a flag rather than left to the caller to spot by its text, so
  /// [hasDrawing] is a query over the same pass that produced it instead of a
  /// second regex that has to agree with it.
  final bool isDrawing;

  const HtmlRun(
    this.text, {
    this.italic = false,
    this.bold = false,
    this.underline = false,
    this.smaller = false,
    this.isDrawing = false,
  });

  @override
  String toString() => 'HtmlRun(${text.length} chars'
      '${isDrawing ? ', drawing' : ''})';
}

/// What StudyGo's markup says, as runs.
///
/// A deliberately small subset: emphasis, strong, underline, paragraphs,
/// breaks, lists, sub- and superscript, and images named rather than fetched.
/// Everything else keeps its text and loses its tag, so the worst an unknown
/// element can do — a table, a tag StudyGo adds next term, markup that never
/// closes — is lose its formatting.
List<HtmlRun> readHtml(String html) {
  final runs = <HtmlRun>[];
  final styles = <_Style>[const _Style()];
  final buffer = StringBuffer();
  var figureDepth = 0;

  void flush() {
    if (buffer.isEmpty) return;
    runs.add(styles.last.run(buffer.toString()));
    buffer.clear();
  }

  /// The text so far, for deciding whether a space or a break would be the
  /// second in a row.
  String tail() {
    if (buffer.isNotEmpty) return buffer.toString();
    return runs.isEmpty ? '' : runs.last.text;
  }

  void breakLine() {
    // Never two in a row and never one to open with. Real markup is generous —
    // `</p><p>` is a close and an open — and each would otherwise earn a line.
    final soFar = tail();
    if (soFar.isEmpty) return;
    if (soFar.endsWith('\n')) return;
    flush();
    runs.add(const HtmlRun('\n'));
  }

  void drawing() {
    flush();
    runs.add(styles.last.run('[drawing]', drawing: true));
  }

  for (final token in _tokenise(html)) {
    switch (token) {
      case _Text(:final value):
        // HTML collapses whitespace, so this does. Without it a body laid out
        // over several source lines renders with its indentation.
        var text = _decode(value).replaceAll(RegExp(r'\s+'), ' ');
        final soFar = tail();
        if (text.startsWith(' ') && (soFar.isEmpty || soFar.endsWith('\n'))) {
          text = text.trimLeft();
        }
        buffer.write(text);
      case _Tag(:final name, :final closing):
        switch (name) {
          case 'br' ||
                'p' ||
                'div' ||
                'ul' ||
                'ol' ||
                'h1' ||
                'h2' ||
                'h3' ||
                'h4' ||
                'h5' ||
                'h6':
            breakLine();
          case 'li':
            breakLine();
            if (!closing) buffer.write('• ');
          // Once per drawing, not once per tag. `<figure><img></figure>` is
          // the shape StudyGo sends, and marking both printed it twice.
          case 'figure':
            if (closing) {
              if (figureDepth > 0) figureDepth--;
            } else {
              figureDepth++;
              drawing();
            }
          case 'img' || 'svg':
            if (!closing && figureDepth == 0) drawing();
          case 'em' || 'i' || 'strong' || 'b' || 'u' || 'sub' || 'sup':
            flush();
            if (closing) {
              if (styles.length > 1) styles.removeLast();
            } else {
              styles.add(styles.last.with_(name));
            }
          // Everything else keeps its text and loses its tag.
          default:
            break;
        }
    }
  }
  flush();

  // A trailing break, or the space before it, earns nothing.
  while (runs.isNotEmpty && runs.last.text.trim().isEmpty) {
    runs.removeLast();
  }
  if (runs.isNotEmpty) {
    final last = runs.last;
    final trimmed = last.text.trimRight();
    if (trimmed != last.text) {
      runs[runs.length - 1] = HtmlRun(
        trimmed,
        italic: last.italic,
        bold: last.bold,
        underline: last.underline,
        smaller: last.smaller,
        isDrawing: last.isDrawing,
      );
    }
  }
  return runs;
}

/// [html] with every tag dropped and every entity decoded.
///
/// The same pass [readHtml] makes, read as text. Right for a semantics label,
/// a one-line row heading, and the string comparison that decides which option
/// was given — all of which want words rather than styling.
String plainText(String html) => readHtml(html).map((r) => r.text).join();

/// Whether [html] carried an image, and therefore whether [plainText] of it is
/// the whole question.
///
/// A query over the pass that decides it, not a regex that has to agree with
/// one. The two forms disagreed before: a screen could show the "includes a
/// drawing" notice with nothing marked, or a marker with no explanation.
bool hasDrawing(String html) => readHtml(html).any((r) => r.isDrawing);

/// The emphasis in force, as a set of flags rather than a `TextStyle` — this
/// layer has no widget library and does not want one.
final class _Style {
  final bool italic;
  final bool bold;
  final bool underline;
  final bool smaller;

  const _Style({
    this.italic = false,
    this.bold = false,
    this.underline = false,
    this.smaller = false,
  });

  _Style with_(String tag) => switch (tag) {
        'em' || 'i' => _copy(italic: true),
        'strong' || 'b' => _copy(bold: true),
        'u' => _copy(underline: true),
        'sub' || 'sup' => _copy(smaller: true),
        _ => this,
      };

  _Style _copy({
    bool? italic,
    bool? bold,
    bool? underline,
    bool? smaller,
  }) =>
      _Style(
        italic: italic ?? this.italic,
        bold: bold ?? this.bold,
        underline: underline ?? this.underline,
        smaller: smaller ?? this.smaller,
      );

  HtmlRun run(String text, {bool drawing = false}) => HtmlRun(
        text,
        italic: italic,
        bold: bold,
        underline: underline,
        smaller: smaller,
        isDrawing: drawing,
      );
}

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
///
/// Whether a tag closed itself is not information anything here uses: `<br>`
/// and `<br/>` mean the same, and a figure is counted rather than shape-matched.
Iterable<_Token> _tokenise(String html) sync* {
  final pattern = RegExp(r'<\s*(/?)\s*([a-zA-Z][a-zA-Z0-9]*)\b[^>]*?/?\s*>');
  var index = 0;
  for (final match in pattern.allMatches(html)) {
    if (match.start > index) yield _Text(html.substring(index, match.start));
    yield _Tag(match.group(2)!.toLowerCase(), closing: match.group(1) == '/');
    index = match.end;
  }
  if (index < html.length) yield _Text(html.substring(index));
}

/// The entities that turn up in Dutch school prose, and no others.
///
/// One table. It was two, and the copy used for the answer lines was the one
/// missing every mathematical symbol.
///
/// An unrecognised entity is left as it stands rather than guessed at:
/// "&pound;5" reading oddly beats "5" quietly losing a unit.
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

String _decode(String text) {
  if (!text.contains('&')) return text;
  var out = text;
  for (final entry in _entities.entries) {
    out = out.replaceAll(entry.key, entry.value);
  }
  return out;
}
