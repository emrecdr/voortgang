/// The pairing link `nestwatch install` and `nestwatch pair` print, parsed.
///
/// The link is `https://host:port/p/TOKEN#fp=AA:BB:…` — address, a one-use
/// token that signs the redeemer in, and the server certificate's SHA-256 in
/// the URL fragment. The fragment is the part that matters most here: it
/// arrives over a channel the network never saw (a QR on the PC's own screen,
/// or a console line read aloud), so pinning to it makes first contact
/// *verified* rather than trust-on-first-use.
///
/// **A link without a fingerprint is refused, not degraded.** Nestwatch's
/// mobile client accepts one and falls back to asking the human to compare
/// hex by eye, because old links exist in that install base. This client has
/// no install base: every link it will ever see was minted by a Nestwatch
/// that already emits the fragment, so accepting less would be a downgrade
/// nothing needs.
library;

final class PairInvite {
  /// Host name or address, exactly as the link spelt it.
  final String host;

  final int port;

  /// The one-use pairing token. Consumed by the first `GET /p/{token}`.
  final String token;

  /// The certificate's SHA-256 digest — 32 raw bytes, decoded from the
  /// `#fp=` fragment.
  final List<int> fingerprint;

  const PairInvite._(this.host, this.port, this.token, this.fingerprint);

  /// `host:port`, the spelling the preferences row stores.
  String get authority => '$host:$port';

  /// The fingerprint as Nestwatch prints it: uppercase hex, colon-separated.
  String get fingerprintHex => [
        for (final b in fingerprint)
          b.toRadixString(16).padLeft(2, '0').toUpperCase(),
      ].join(':');

  /// Parses [input], or returns null for anything that is not a complete
  /// pairing link — wrong scheme, no token, no fragment, malformed digest.
  ///
  /// Null rather than a reasons enum, deliberately: the one caller is a paste
  /// field, and every failure has the same remedy — paste the whole link the
  /// server printed.
  static PairInvite? parse(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;

    final segments = uri.pathSegments;
    if (segments.length != 2 || segments[0] != 'p') return null;
    final token = segments[1];
    if (token.isEmpty || token.length > 64) return null;

    final fragment = uri.fragment;
    if (!fragment.startsWith('fp=')) return null;
    final digest = _decodeFingerprint(fragment.substring(3));
    if (digest == null) return null;

    return PairInvite._(
      uri.host,
      uri.hasPort ? uri.port : 443,
      token,
      digest,
    );
  }

  /// `AA:BB:…` (32 pairs) to bytes, or null when it is anything else.
  ///
  /// Public because the stored pairing keeps the fingerprint in this exact
  /// spelling, and rebuilding a client from it needs the bytes back — the
  /// inverse of [fingerprintHex], with the same 32-byte contract.
  static List<int>? decodeFingerprintHex(String hex) => _decodeFingerprint(hex);

  /// `AA:BB:…` (32 pairs) to bytes, or null when it is anything else.
  static List<int>? _decodeFingerprint(String hex) {
    final parts = hex.split(':');
    if (parts.length != 32) return null;
    final bytes = <int>[];
    for (final part in parts) {
      if (part.length != 2) return null;
      final value = int.tryParse(part, radix: 16);
      if (value == null) return null;
      bytes.add(value);
    }
    return bytes;
  }
}
