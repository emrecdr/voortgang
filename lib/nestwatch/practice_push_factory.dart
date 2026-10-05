import 'dart:math';

import '../metrics/metrics.dart';
import '../store/database.dart';
import 'nestwatch_client.dart';
import 'nestwatch_session_store.dart';
import 'pair_invite.dart';
import 'practice_push.dart';

/// Assembles a [PracticePush] from the stores, or returns null when this app
/// has not been paired with a Nestwatch.
///
/// The composition lives here rather than in the composition root so the root
/// stays a widget and this stays testable: the assembly is three async reads
/// (pairing from preferences, cookie from the keystore) and a decision, none
/// of which needs a `BuildContext`.
///
/// Returns null — not an error — when unpaired, because "no Nestwatch" is the
/// ordinary state of an install that never opted in, and the caller simply
/// skips the push.
final class PracticePushFactory {
  final PreferencesStore preferences;
  final NestwatchSessionStore sessions;
  final MetricsEngine engine;

  const PracticePushFactory({
    required this.preferences,
    required this.sessions,
    required this.engine,
  });

  /// Builds the push, or null when this install was never paired.
  ///
  /// **A pairing row without its cookie is paired, not unpaired.** A backup
  /// carries the preferences row and not the keychain, so a restore on a new
  /// device lands here, and so does a keychain that lost the cookie. Built as
  /// nothing, that pushed nothing and said nothing on every earned day, while
  /// the header said the practice was enough. It is built against
  /// [_LinkWithoutKey] instead, which answers as Nestwatch answers an unknown
  /// session: an earned day then reports `needsPairing`, the sentence with a
  /// Link button, and any other day stays as quiet as it was.
  Future<PracticePush?> build() async {
    if (await preferences.nestwatchPairing() == null) return null;
    final GrantSink client = await clientFor<NestwatchClient>(
          preferences,
          sessions,
          build: NestwatchClient.new,
        ) ??
        const _LinkWithoutKey();
    return PracticePush(
      client: client,
      preferences: preferences,
      engine: engine,
      newIdempotencyKey: _randomKey,
    );
  }

  /// The pinned client for the stored pairing, or null when there is not a
  /// complete one.
  ///
  /// Static, and separate from [build], because the settings screen needs the
  /// client without needing a [MetricsEngine]: it asks what the pairing is
  /// allowed to do, which is a question about the credential rather than about
  /// the child's practice. Extracted rather than copied — a second assembly of
  /// "authority plus fingerprint plus cookie" is a second place for the
  /// pairing to be considered complete when it is not.
  /// Generic over what is built so both callers get the interface they need:
  /// the push wants a [GrantSink], the pairing screen a [PairingSink], and
  /// neither should have to accept the whole client to reuse the one place
  /// that decides a stored pairing is complete.
  static Future<T?> clientFor<T>(
    PreferencesStore preferences,
    NestwatchSessionStore sessions, {
    required T Function({
      required String authority,
      required List<int> fingerprint,
      String? sessionCookie,
    }) build,
  }) async {
    final pairing = await preferences.nestwatchPairing();
    if (pairing == null) return null;
    final cookie = await sessions.load();
    if (cookie == null) return null;

    final fingerprint = PairInvite.decodeFingerprintHex(pairing.fingerprint);
    if (fingerprint == null) return null;

    return build(
      authority: pairing.authority,
      fingerprint: fingerprint,
      sessionCookie: cookie,
    );
  }

  /// A random idempotency key per logical grant.
  ///
  /// `Random.secure()` is overkill for a dedup token and deliberately used
  /// anyway: it is the same source the database key uses, so there is one
  /// answer in this app to "where does randomness come from", and a
  /// dedup key that happened to collide would silently drop a real grant.
  static String _randomKey() {
    final r = Random.secure();
    return List<int>.generate(16, (_) => r.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }
}

/// A pairing this device cannot authenticate, answering as the PC would.
///
/// No request is made: there is no cookie to make one with. What it says is
/// what Nestwatch says to a session it does not know — `401`, which
/// [GrantOutcome] reads as the pairing rejected — because the remedy is the
/// same one, linking again.
final class _LinkWithoutKey implements GrantSink {
  const _LinkWithoutKey();

  @override
  Future<GrantOutcome> grant({
    required int minutes,
    required String source,
    required String idempotencyKey,
    ReportedProgress? progress,
  }) async =>
      GrantOutcome.fromResponse(401, '');

  @override
  Future<UsageToday?> usageToday() async => null;
}
