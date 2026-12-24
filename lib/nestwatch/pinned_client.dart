import 'dart:io';

import 'package:crypto/crypto.dart';

/// The far end answered with another certificate than the pinned one.
///
/// Its own type because it has its own remedy. A PC that is off answers nothing
/// and is back tomorrow; this is a PC that was set up again, or an address the
/// router has given to something else, and only a new link repairs either. As
/// one more failed connection it was retried for ever and said nothing.
class CertificateMismatch implements Exception {
  const CertificateMismatch();
}

/// An `HttpClient` that trusts exactly one certificate: the one whose DER
/// SHA-256 equals [pinnedSha256].
///
/// **Why this is written the careful way, not the documented way.** The
/// pinning example in several packages' own docs pairs
/// `badCertificateCallback => true` with a *separate* check run afterwards —
/// and by the time that check runs the TLS handshake has completed and the
/// request body has been sent. On this connection the body is a session
/// cookie, so "check the pin after connecting" leaks the credential to
/// whatever answered. The comparison therefore happens *inside*
/// `badCertificateCallback`, which runs *during* the handshake, before a
/// single byte of the request is written.
///
/// **`withTrustedRoots: false` is load-bearing, and subtly so.**
/// `badCertificateCallback` fires only for a certificate that *failed* to
/// authenticate. Leave the platform trust store in place and anyone holding a
/// publicly-trusted certificate for this address completes the handshake
/// without the callback ever running — the pin is never consulted. An empty
/// trust store makes *every* certificate fail authentication, so the callback
/// runs for every connection and the pin is the only thing that can admit
/// one.
///
/// Nestwatch's certificate is self-signed and its SANs are LAN addresses, so
/// it would fail authentication under any trust store anyway; the empty store
/// is what guarantees that stays true if the server is ever fronted by
/// something with a real certificate.
/// [connectTimeout] bounds only the *connect* phase, and is deliberately not
/// the whole story. It says nothing about a socket that completes its
/// handshake and then goes quiet — which is precisely how a sleeping PC on
/// the LAN presents — so [NestwatchClient] also bounds the exchange itself.
/// Both are needed; neither is sufficient.
///
/// [onMismatch] is told when a certificate is refused, during the handshake.
/// The exception that follows cannot say: any fault in a handshake throws the
/// same type.
HttpClient pinnedHttpClient(
  List<int> pinnedSha256, {
  Duration? connectTimeout,
  void Function()? onMismatch,
}) {
  final client = HttpClient(context: SecurityContext(withTrustedRoots: false));
  client.connectionTimeout = connectTimeout;
  client.badCertificateCallback = (cert, host, port) {
    final pinned = _constantTimeEquals(_sha256OfDer(cert.der), pinnedSha256);
    if (!pinned) onMismatch?.call();
    return pinned;
  };
  return client;
}

/// SHA-256 of the certificate's DER bytes.
///
/// Dart's `X509Certificate.der` is the same byte string Nestwatch's `cert.rs`
/// hashes, so the two fingerprints are comparable with no normalisation.
List<int> _sha256OfDer(List<int> der) => sha256.convert(der).bytes;

/// Length-independent, value-independent equality.
///
/// A pin comparison is not a place to leak timing: an early return on the
/// first differing byte tells a probing server how much of a guessed
/// fingerprint was right. Both operands are fixed-length digests, so the
/// length check reveals nothing an attacker does not already know.
bool _constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}
