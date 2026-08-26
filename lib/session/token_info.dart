import 'dart:convert';

/// What can be known about the session token without asking StudyGo.
///
/// The captured `__Host-token-master` cookie is a JWT, so it carries its own
/// expiry. Reading it locally turns session death from something the app
/// discovers as a failed sync into something it can warn about days ahead.
///
/// **This deliberately stops short of refreshing.** The token's payload holds
/// a `refresh_token` claim, so an exchange endpoint certainly exists — but no
/// capture has ever shown StudyGo's own client calling it, and this project
/// does not go looking for endpoints it has not observed (spec §3.2).
/// Guessing at `/api/v3/oauth/token` and its neighbours would be exactly the
/// probing that constraint forbids. Until the call is observed, the honest
/// design is to see expiry coming and ask the user to sign in again.
///
/// Nothing here returns, logs or renders a claim *value*. The expiry is a
/// timestamp rather than a secret, and it is the only field that escapes.
/// [shapeNotes] carries claim *names* for the debug shell, which is a
/// different thing: `exp` being present is not `exp`'s value.
class TokenInfo {
  /// When the token stops being accepted, or null if it carries no `exp`.
  final DateTime? expiresAt;

  /// Whether the value parsed as a JWT at all. False for an opaque token,
  /// which would mean the shape assumption has changed upstream.
  final bool isJwt;

  /// What the token's *shape* turned out to be, in the order it was worked
  /// out: its length, any encoding that had to be peeled off, its algorithm,
  /// and the names of its claims.
  ///
  /// For the debug shell, which exists to explain a failed sync. Only
  /// [describeShapeAt] reads it, and nothing it holds is a claim value.
  final List<String> shapeNotes;

  const TokenInfo({
    required this.expiresAt,
    required this.isJwt,
    this.shapeNotes = const [],
  });

  /// Nothing usable: absent, empty, or not a JWT.
  static const TokenInfo unknown = TokenInfo(expiresAt: null, isJwt: false);

  /// Reads [token] without verifying its signature.
  ///
  /// Verification would need StudyGo's key and is not the point: the app is
  /// not authorising anything, only asking how long the credential it already
  /// holds will keep working. A forged `exp` would cost a surprise re-login,
  /// which is what happens anyway without this class.
  factory TokenInfo.parse(String? token) {
    if (token == null || token.isEmpty) return unknown;

    var value = token;
    final notes = <String>['${value.length} chars'];

    // Percent-encoding and quoting both showed up as live hypotheses while
    // the auth scheme was being worked out; tolerating them costs nothing.
    if (value.contains('%')) {
      notes.add('percent-encoded');
      try {
        value = Uri.decodeComponent(value);
        notes.add('decoded to ${value.length}');
      } on ArgumentError {
        return TokenInfo._opaque(notes..add('percent-decode failed'));
      }
    }
    if (value.length > 1 && value.startsWith('"') && value.endsWith('"')) {
      notes.add('quoted');
      value = value.substring(1, value.length - 1);
    }

    final parts = value.split('.');
    if (parts.length != 3) {
      notes.add('${parts.length} dot-segment(s), not a JWT');
      if (value.startsWith('{')) notes.add('looks like JSON');
      return TokenInfo._opaque(notes);
    }

    // The header is read for its `alg` alone. A token that stopped being
    // HS256 would be StudyGo changing something, and the shell saying so
    // beats a sync that fails for no stated reason.
    final header = _segment(parts[0]);
    final payload = _segment(parts[1]);
    if (header == null || payload == null) {
      return TokenInfo._opaque(notes..add('3 segments but not decodable'));
    }

    notes.add('JWT alg=${header['alg']}');
    // Names, sorted. Which claims are present is how a changed token shape
    // announces itself; what is in them is none of this app's business.
    notes.add('claims=[${(payload.keys.toList()..sort()).join(', ')}]');

    final exp = payload['exp'];
    return TokenInfo(
      isJwt: true,
      shapeNotes: notes,
      expiresAt: exp is int
          ? DateTime.fromMillisecondsSinceEpoch(exp * 1000, isUtc: true)
          : null,
    );
  }

  /// A token that did not parse, carrying how far it got.
  factory TokenInfo._opaque(List<String> notes) =>
      TokenInfo(expiresAt: null, isJwt: false, shapeNotes: notes);

  /// One base64url-encoded JSON object, or null when the segment is not that.
  static Map<String, dynamic>? _segment(String segment) {
    try {
      return jsonDecode(utf8.decode(base64Url.decode(
        base64Url.normalize(segment),
      ))) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// How long is left at [now], or null when the expiry is unknown.
  ///
  /// Negative once expired, rather than clamped to zero: "expired two days
  /// ago" and "expires in a moment" call for different words on screen, and
  /// clamping would erase the difference.
  Duration? remainingAt(DateTime now) => expiresAt?.difference(now.toUtc());

  /// Whether the token is past its expiry at [now].
  bool isExpiredAt(DateTime now) => remainingAt(now)?.isNegative ?? false;

  /// Whether expiry is close enough to be worth saying so.
  ///
  /// Three days. Sessions last about ten, so this fires with enough warning
  /// to sign in at a convenient moment rather than mid-sync, without nagging
  /// for most of the token's life.
  bool needsAttentionAt(DateTime now, {Duration within = const Duration(days: 3)}) {
    final remaining = remainingAt(now);
    return remaining != null && remaining <= within;
  }

  /// A short phrase for the UI. Never includes any part of the token.
  String describeAt(DateTime now) {
    if (!isJwt) return 'session state unknown';
    final remaining = remainingAt(now);
    if (remaining == null) return 'session has no stated expiry';
    if (remaining.isNegative) {
      final days = (-remaining.inHours / 24).floor();
      return days >= 1
          ? 'session expired $days day(s) ago — sign in again'
          : 'session expired — sign in again';
    }
    if (remaining.inHours < 24) {
      return 'session expires in ${remaining.inHours} hour(s)';
    }
    return 'session expires in ${remaining.inDays} day(s)';
  }

  /// The token's shape in one line, for the debug shell. Never a claim value.
  ///
  /// A HAR of six live calls showed StudyGo's own client sending a 244-char
  /// HS256 JWT whose claims are user, exp, refresh_token and
  /// can_access_admin_frontend. Claim names and `exp` are printed because
  /// they identify the token's kind and its liveness — most usefully whether
  /// a 401 is really just an expiry.
  ///
  /// This lives here rather than in the shell so that the line the shell
  /// prints and the verdict the app acts on come from one parse. They did
  /// not: the shell had its own copy which, on a percent-decode failure, kept
  /// going with the undecoded string, and could report a live JWT for a token
  /// [TokenInfo.parse] had already given up on.
  String describeShapeAt(DateTime now) {
    final notes = [...shapeNotes];
    if (isJwt) {
      final when = expiresAt;
      notes.add(
        when == null
            ? 'no exp claim'
            : 'exp=${when.toIso8601String()} '
                '${isExpiredAt(now) ? 'EXPIRED' : 'valid'}',
      );
    }
    return notes.join(', ');
  }

  @override
  String toString() => 'TokenInfo(jwt: $isJwt, expiresAt: $expiresAt)';
}
