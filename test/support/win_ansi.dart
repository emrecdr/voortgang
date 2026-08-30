import 'package:studygo_tracker/export/pdf_export.dart' show winAnsiHighBlock;

/// The inverse of the encoder in `pdf_export.dart`, for reading a document
/// back.
///
/// A rendered PDF's content streams are WinAnsi bytes. Decoding them as
/// Latin-1 — which is what the reader used to do — is right for every byte
/// except the 0x80-0x9F block, and that block is precisely where the
/// typographic characters live: the curly quotes, the ellipsis, the euro
/// sign, the oe ligature, and the en and em dashes.
///
/// Latin-1 calls those bytes control characters, so they came back invisible.
/// A real document read this way loses every dash it draws, and — worse — the
/// test asserting that dashes "survive at their WinAnsi code points" was
/// written against the mangled result, so it passed whether the encoder had
/// mapped them or dropped them. It could not fail.
///
/// Built from the encoder's own table rather than a second copy of it, so the
/// two directions cannot drift.
final Map<int, int> _fromWinAnsi = {
  for (final entry in winAnsiHighBlock.entries) entry.value: entry.key,
};

/// [latin1Text] with the WinAnsi high block mapped back to Unicode.
///
/// Every other code unit is already correct: WinAnsi and Latin-1 agree
/// everywhere outside 0x80-0x9F.
String fromWinAnsi(String latin1Text) {
  final out = StringBuffer();
  for (final unit in latin1Text.codeUnits) {
    out.writeCharCode(
        unit >= 0x80 && unit <= 0x9F ? (_fromWinAnsi[unit] ?? unit) : unit);
  }
  return out.toString();
}
