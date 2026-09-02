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

  /// Builds the push, or null if there is no complete pairing to push to.
  ///
  /// "Complete" means an authority, a fingerprint, *and* a session cookie —
  /// a pairing row without a stored cookie (cleared, or never finished) can
  /// authenticate nothing, so there is nothing to build.
  Future<PracticePush?> build() async {
    final pairing = await preferences.nestwatchPairing();
    if (pairing == null) return null;
    final cookie = await sessions.load();
    if (cookie == null) return null;

    final fingerprint = PairInvite.decodeFingerprintHex(pairing.fingerprint);
    if (fingerprint == null) return null;

    final client = NestwatchClient(
      authority: pairing.authority,
      fingerprint: fingerprint,
      sessionCookie: cookie,
    );
    return PracticePush(
      client: client,
      preferences: preferences,
      engine: engine,
      newIdempotencyKey: _randomKey,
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
