import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/html_text.dart';
import 'package:voortgang/format/copy.dart';

/// StudyGo's question markup, rendered rather than flattened.
///
/// Asserted on the spans rather than on a screenshot, because the property
/// that matters is which words carry which style — "punt *S* tot lijn *m*"
/// loses its meaning when the emphasis goes, and an image of it would not say
/// whether the emphasis was there or the font simply looked like that.
void main() {
  const base = TextStyle(fontSize: 14);

  /// The rendered text, with the styles thrown away.
  String plain(String html) => spansOf(html, base)
      .whereType<TextSpan>()
      .map((span) => span.text ?? '')
      .join();

  /// The spans whose style satisfies [test], as text.
  List<String> styled(String html, bool Function(TextStyle) test) => [
        for (final span in spansOf(html, base).whereType<TextSpan>())
          if (span.style != null && test(span.style!)) span.text ?? '',
      ];

  group('prose', () {
    test('keeps the words and drops the tags', () {
      expect(
        plain('<p>Teken de afstand van punt <em>S</em> tot lijn <em>m</em>.</p>'),
        'Teken de afstand van punt S tot lijn m.',
      );
    });

    test('emphasis lands on the letters that name the figure', () {
      // The whole reason this file exists rather than `plainText`.
      expect(
        styled('punt <em>S</em> tot lijn <em>m</em>',
            (s) => s.fontStyle == FontStyle.italic),
        ['S', 'm'],
      );
    });

    test('strong and underline carry too', () {
      expect(styled('<strong>40</strong> mm', (s) => s.fontWeight == FontWeight.w600),
          ['40']);
      expect(
          styled('<u>let op</u>', (s) => s.decoration == TextDecoration.underline),
          ['let op']);
    });

    test('sub and superscript are smaller, so H2O cannot read as H2O', () {
      expect(
        styled('H<sub>2</sub>O', (s) => (s.fontSize ?? 14) < 14),
        ['2'],
      );
      expect(styled('5 cm<sup>2</sup>', (s) => (s.fontSize ?? 14) < 14), ['2']);
    });

    test('nesting closes in the right order', () {
      final bothOn = styled(
        '<strong>heel <em>erg</em> belangrijk</strong>',
        (s) => s.fontWeight == FontWeight.w600 && s.fontStyle == FontStyle.italic,
      );
      expect(bothOn, ['erg']);
      // And the outer style survives the inner one closing.
      expect(
        styled('<strong>heel <em>erg</em> belangrijk</strong>',
            (s) => s.fontWeight == FontWeight.w600),
        containsAll(['heel ', 'erg', ' belangrijk']),
      );
    });
  });

  group('structure', () {
    test('paragraphs become lines, not one run-on sentence', () {
      expect(plain('<p>Zie de figuur.</p><p>Teken de afstand.</p>'),
          'Zie de figuur.\nTeken de afstand.');
    });

    test('a break is a break', () {
      expect(plain('een<br>twee'), 'een\ntwee');
      expect(plain('een<br/>twee'), 'een\ntwee');
    });

    test('never two blank lines, and never one to open with', () {
      // Real markup is generous: `</p><p>` is a close and an open, and each
      // would earn its own newline without the guard.
      expect(plain('<p>een</p><p>twee</p>'), 'een\ntwee');
      expect(plain('<p>een</p>'), 'een');
      expect(plain('<div><p>een</p></div>'), 'een');
    });

    test('list items get a bullet and a line of their own', () {
      expect(
        plain('<ul><li>eerst</li><li>dan</li></ul>'),
        '• eerst\n• dan',
      );
    });
  });

  group('what it will not do', () {
    test('names a drawing instead of pretending the words are the question',
        () {
      expect(plain('<p>Zie hieronder.</p><figure><img src="x"></figure>'),
          contains('[drawing]'));
    });

    test('says it once per drawing, not once per tag', () {
      // `<figure><img></figure>` is the shape StudyGo sends, and marking both
      // elements printed "[drawing][drawing]" on the page.
      expect('[drawing]'.allMatches(plain('<figure><img src="x"></figure>')),
          hasLength(1));
      // A bare image outside a figure still gets its one mark.
      expect('[drawing]'.allMatches(plain('<img src="x">')), hasLength(1));
      // And two drawings are two.
      expect(
        '[drawing]'
            .allMatches(plain('<figure><img src="a"></figure>'
                '<figure><img src="b"></figure>')),
        hasLength(2),
      );
    });

    test('keeps the text of a tag it has never heard of', () {
      // A table, or whatever StudyGo adds next term. The worst an unknown
      // element may do is lose its formatting.
      expect(plain('<table><tr><td>40</td></tr></table>'), contains('40'));
      expect(plain('<mark>let op</mark>'), 'let op');
    });

    test('treats a stray angle bracket as prose, because it is', () {
      // "5 < 7" is a thing a maths question says, and losing the rest of the
      // question to it would be a poor trade for strictness.
      expect(plain('5 < 7 is waar'), '5 < 7 is waar');
    });

    test('survives markup that never closes', () {
      expect(plain('<em>onaf'), 'onaf');
      expect(plain('</em>los'), 'los');
    });

    test('an empty body renders nothing at all', () {
      expect(spansOf('', base), isEmpty);
      expect(spansOf('<p></p>', base), isEmpty);
    });
  });

  group('entities', () {
    test('decodes the ones Dutch school prose actually uses', () {
      expect(plain('40&nbsp;mm'), '40 mm');
      expect(plain('90&deg;'), '90°');
      expect(plain('3&times;4'), '3×4');
      expect(plain('&frac12;'), '½');
    });

    test('leaves one it does not know rather than mangling it', () {
      expect(plain('&pound;5'), '&pound;5');
    });
  });

  group('the two readings agree', () {
    // The test that could not exist while there were two readers. They had
    // drifted three ways — entities, figures, whitespace — and each was
    // pinned by its own expectations, so no assertion anywhere could fail
    // when they disagreed. One pass, two folds, one conformance table.
    const cases = [
      '<p>Teken de afstand van punt <em>S</em> tot lijn <em>m</em>.</p>',
      '<p>een</p><p>twee</p>',
      'een<br>twee',
      '<ul><li>eerst</li><li>dan</li></ul>',
      '<figure><img src="x"></figure>',
      '<p>Zie hieronder.</p><figure><img src="x"></figure>',
      '<table><tr><td>40</td></tr></table>',
      '5 < 7 is waar',
      '<em>onaf',
      '<p>  a   b  </p>',
      '<h2>Kop</h2><p>tekst</p>',
      // The maths set, which one reader used to lack entirely — and it was
      // the reader behind the "Correct answer" line.
      '3&times;4', '8&divide;2', '&frac12;', '5 cm&sup2;', '90&deg;',
      '&pound;5',
      '',
    ];

    test('plainText is the spans, read as text', () {
      for (final html in cases) {
        final asSpans = spansOf(html, base)
            .whereType<TextSpan>()
            .map((s) => s.text ?? '')
            .join();
        expect(plainText(html), asSpans, reason: 'disagreed on: $html');
      }
    });

    test('and the drawing query agrees with the drawing marker', () {
      // A regex and a tokeniser could not be kept in step; a query over the
      // same pass cannot come apart from it. Before, a screen could show the
      // "includes a drawing" notice with nothing marked, or the reverse.
      for (final html in cases) {
        expect(hasDrawing(html), plainText(html).contains('[drawing]'),
            reason: 'disagreed on: $html');
      }
    });
  });

  testWidgets('grows with the text size the parent chose', (tester) async {
    Future<double> heightAt(double scale) async {
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: const Scaffold(body: HtmlText('Bereken de afstand')),
        ),
      ));
      return tester.getSize(find.byType(HtmlText)).height;
    }

    expect(await heightAt(2), greaterThan(await heightAt(1)));
  });

  testWidgets('renders as a widget with the caller\'s own style',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: HtmlText(
          '<p>Teken de afstand van punt <em>S</em>.</p>',
          style: TextStyle(fontSize: 20),
        ),
      ),
    ));

    expect(
      find.text('Teken de afstand van punt S.', findRichText: true),
      findsOneWidget,
    );
  });
}
