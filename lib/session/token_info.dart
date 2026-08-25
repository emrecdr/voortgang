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
class TokenInfo {
  /// When the token stops being accepted, or null if it carries no `exp`.
  final DateTime? expiresAt;

  /// Whether the value parsed as a JWT at all. False for an opaque token,
  /// which would mean the shape assumption has changed upstream.
  final bool isJwt;

  const TokenInfo({required this.expiresAt, required this.isJwt});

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
    // Percent-encoding and quoting both showed up as live hypotheses while
    // the auth scheme was being worked out; tolerating them costs nothing.
    if (value.contains('%')) {
      try {
        value = Uri.decodeComponent(value);
      } on ArgumentError {
        return unknown;
      }
    }
    if (value.length > 1 && value.startsWith('"') && value.endsWith('"')) {
      value = value.substring(1, value.length - 1);
    }

    final parts = value.split('.');
    if (parts.length != 3) return unknown;

    final Map<String, dynamic> payload;
    try {
      payload = jsonDecode(utf8.decode(base64Url.decode(
        base64Url.normalize(parts[1]),
      ))) as Map<String, dynamic>;
    } catch (_) {
      return unknown;
    }

    final exp = payload['exp'];
    return TokenInfo(
      isJwt: true,
      expiresAt: exp is int
          ? DateTime.fromMillisecondsSinceEpoch(exp * 1000, isUtc: true)
          : null,
    );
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

  @override
  String toString() => 'TokenInfo(jwt: $isJwt, expiresAt: $expiresAt)';
}
