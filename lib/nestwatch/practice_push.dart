import '../metrics/metrics.dart';
import '../metrics/time_buckets.dart';
import '../parser/events.dart';
import '../store/database.dart';
import 'earned.dart';
import 'nestwatch_client.dart';

/// Decides whether today's practice has earned PC time, and if so pushes one
/// grant to the paired Nestwatch.
///
/// Runs after a sync completes, in the *foreground* isolate — so it inherits
/// the [KeystoreQueue] the whole app shares and needs no lock of its own.
/// This is A1 of the plan: no background work, no new permission. The grant
/// lands when a parent next opens the app, which for an evening-homework
/// household is when they are looking anyway.
///
/// The source of truth for "granted today" is the *server's* per-day latch,
/// judged against the PC's tamper-anchored clock. This class keeps a local
/// `earnGrantedOn` only as a courtesy: it lets a doomed push be skipped and
/// the parent told "already earned today" without a round-trip. The two can
/// disagree harmlessly — a local record that is stale simply costs one
/// declined push, which the server answers correctly.
final class PracticePush {
  final GrantSink client;
  final PreferencesStore preferences;
  final MetricsEngine engine;

  /// A new idempotency key per logical grant. Injected so a test can pin it;
  /// production passes a UUID generator.
  final String Function() newIdempotencyKey;

  /// The source name this app grants under. The server records it verbatim in
  /// its audit log, so it must be a stable, honest identifier.
  static const String source = 'studygo';

  const PracticePush({
    required this.client,
    required this.preferences,
    required this.engine,
    required this.newIdempotencyKey,
  });

  /// Evaluates [events] as of [now] and pushes a grant if today's practice
  /// clears the bar and nothing has been granted here today.
  ///
  /// Returns what happened, for the caller to surface. Never throws for a
  /// network or pin failure — a push that cannot reach the server leaves the
  /// local granted-on day unset so the next sync retries, and reports
  /// [PushResult.unreached] rather than turning a screen-time convenience
  /// into a crash on the one screen a parent is watching.
  Future<PushReport> pushIfEarned(
    List<StudyGoEvent> events,
    DateTime now,
  ) async {
    final today = engine.buckets.dayOf(now);
    final todayKey = _dayKey(today);

    // Already granted here today? Believe the local record only to *skip*,
    // never to grant — skipping wrongly costs nothing, the parent sees the
    // same budget.
    if (await preferences.earnGrantedOn() == todayKey) {
      return const PushReport(PushResult.alreadyGrantedToday);
    }

    final required = await preferences.earnQuestions();
    final attemptsToday = engine
        .attemptsOf(events)
        .where((a) => engine.buckets.dayOf(a.finishedAt) == today);
    final progress = EarnedProgress.of(attemptsToday, required: required);
    if (!progress.earned) return const PushReport(PushResult.notYetEarned);

    final GrantOutcome outcome;
    try {
      outcome = await client.grant(
        // **Vestigial, and deliberately so.** Nestwatch reads the reward from
        // the provider's own configuration, so this number is ignored for
        // every source but `parent`.
        //
        // It is no longer *required*: nestwatch `de7083a` made `minutes`
        // optional, mandatory only for `source=parent`, and omitting it here
        // would behave identically. It is still sent, as zero, because zero is
        // the value that makes the security property legible — the captured
        // grant in `nestwatch_contract_test.dart` shows this app sending `0`
        // and being told `25`, which is the registry's whole guarantee written
        // as two numbers. A plausible-looking figure would invite a later
        // reader to believe the phone chooses the reward; no figure at all
        // would leave nothing on the wire to disprove it.
        minutes: 0,
        source: source,
        idempotencyKey: newIdempotencyKey(),
      );
    } catch (_) {
      // The type is not even inspected: a transport failure here is a
      // "try again next sync", not a diagnosis. See the doc above.
      return const PushReport(PushResult.unreached);
    }
    // A refusal is news; an unreachable server is not. Neither records the
    // day, so both retry — but only one of them has something to say.
    if (outcome.refused) return const PushReport(PushResult.notConfigured);
    if (!outcome.reached) return const PushReport(PushResult.unreached);

    if (!outcome.granted) {
      // A 200 that is not a grant. The shape Nestwatch sends here is the day
      // latch, and it *names itself* in `reason`; `ok: false` alone says only
      // "not a grant". Deciding on the generic field announced every other
      // non-grant 200 to a parent as a day already earned — a specific claim
      // made out of a signal that never carried it.
      //
      // Either way the day is settled, because **every 200 from
      // `/api/extra-time` is terminal**: nestwatch traced every exit and
      // reports exactly three — a grant, this latch, and an idempotency replay
      // — with every transient and every refusal a 4xx. So there is nothing to
      // come back for, and recording the day bounds the retry. That is their
      // guarantee, not this app's inference: if that handler ever grows a
      // non-terminal 200, this is the line that has to change.
      await preferences.setEarnGrantedOn(todayKey);
      if (!outcome.alreadyGrantedToday) {
        // Deliberately not `unreached`. The server *did* answer — `reached` is
        // true, and the contract test asserts it — so reporting a network
        // failure would name a cause known to be false. Staying quiet is a UI
        // decision; `unreached` is an assertion about the world.
        return const PushReport(PushResult.notUnderstood);
      }
      return const PushReport(PushResult.alreadyGrantedToday);
    }

    // A grant settles the day too.
    await preferences.setEarnGrantedOn(todayKey);

    // **Read the grant back before announcing it.** A `200 {ok: true}` is what
    // the server *said*; today's budget is what actually happened, and the two
    // can differ. The known shape is a replayed idempotency key: the cache
    // outlives midnight, so a retry sent at 00:01 under yesterday's key is
    // answered with yesterday's success — correct as idempotency, and a lie if
    // repeated to a parent as "earned today".
    //
    // Only a *shortfall* is treated as failure. Today's figure includes the
    // parent's own grants, so it can legitimately exceed what this push earned;
    // it cannot legitimately fall below it.
    //
    // A read that fails answers nothing either way, so it is not evidence of a
    // problem and the grant stands — the alternative is calling a good grant
    // bad because the second request lost the network.
    final claimed = outcome.minutes;
    if (claimed != null) {
      final int? actual;
      try {
        actual = await client.extraMinutesToday();
      } catch (_) {
        return PushReport(PushResult.granted, grantedMinutes: claimed);
      }
      if (actual != null && actual < claimed) {
        return const PushReport(PushResult.notGrantedToday);
      }
    }
    return PushReport(PushResult.granted, grantedMinutes: claimed);
  }

  /// `yyyy-mm-dd` in the same local calendar the metrics use, so the local
  /// record and the report's day agree.
  static String _dayKey(CalendarDay day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';
}

/// What a push attempt did, and — when it granted — how much.
///
/// A pair rather than a richer enum because the minutes are meaningful for
/// exactly one of the four outcomes, and an enum that carried a number on
/// every case would invite a caller to print the one that means nothing.
final class PushReport {
  const PushReport(this.result, {this.grantedMinutes});

  final PushResult result;

  /// Minutes Nestwatch added, as *it* reported them. Null unless [result] is
  /// [PushResult.granted] — and null even then if the server sent no figure,
  /// because "it did not say" is not zero.
  final int? grantedMinutes;
}

/// What a push attempt did, in the parent's terms.
enum PushResult {
  /// Minutes were added to the PC's budget just now.
  granted,

  /// The bar was already cleared and today's grant already landed.
  alreadyGrantedToday,

  /// Today's honest practice has not reached the threshold yet.
  notYetEarned,

  /// The paired Nestwatch could not be reached (off, off-LAN, pin changed).
  /// The next sync will try again, and nothing is said — an unreachable PC is
  /// not something a parent can act on from here.
  unreached,

  /// Nestwatch reported a grant that today's budget does not show. The known
  /// cause is an idempotency replay crossing midnight — honest of the server,
  /// and not something to announce as earned today.
  notGrantedToday,

  /// Nestwatch answered `200` with a body this app cannot place — neither a
  /// grant nor the day latch. Nothing is said to the parent: there is no
  /// remedy to name, and the one failure they *can* fix has its own result.
  notUnderstood,

  /// Nestwatch answered and refused: the integration is not installed there,
  /// or is switched off. Worth saying, because it is the one failure a parent
  /// fixes in ten seconds — and it is the state a freshly paired phone is in
  /// until somebody adds the integration on the PC.
  notConfigured,
}
