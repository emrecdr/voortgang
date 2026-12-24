import '../metrics/metrics.dart';
import '../metrics/time_buckets.dart';
import '../parser/events.dart';
import '../store/database.dart';
import 'earned.dart';
import 'nestwatch_client.dart';
import 'pinned_client.dart';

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
/// `earnGrantedOn` only to bound yesterday's catch-up: a late grant is not
/// asked for twice. Today's practice is pushed whenever it clears the bar,
/// with no local skip, so every such push is a round-trip — the server's
/// latch and cap answer a repeat cheaply and correctly.
final class PracticePush {
  final GrantSink client;
  final PreferencesStore preferences;
  final MetricsEngine engine;

  /// A new idempotency key per logical grant. Injected so a test can pin it;
  /// production passes a UUID generator.
  final String Function() newIdempotencyKey;

  /// How much history [pushIfEarned] needs loaded to see every attempt
  /// belonging to the local day of a given moment.
  ///
  /// **Deliberately far wider than the day it bounds.** `dayOf` is DST-correct
  /// local time and this is plain instant arithmetic, so the two do not have to
  /// agree — [attemptsOnDay] is what decides, and this only has to be a
  /// superset of it. Erring narrow would drop an attempt from its own day,
  /// which costs a child time they earned; erring wide costs a few rows.
  ///
  /// It lives here, beside the rule it protects, rather than at the call site:
  /// the margin is a property of how this class defines a day, and the caller
  /// has no way to know when that definition changes. `practice_push_test.dart`
  /// checks the superset property directly, because a comment claiming it is
  /// exactly the kind of promise this codebase has been bitten by.
  static const Duration lookback = Duration(days: 2);

  /// Forward margin. Not zero: an attempt carries StudyGo's `finishedAt`, not
  /// this phone's clock, so a device running slow would file today's last
  /// attempt in the future and cut it from its own day.
  static const Duration lookahead = Duration(days: 1);

  /// The range to load so the local day of [now] is fully covered.
  static ({DateTime from, DateTime to}) windowContaining(DateTime now) =>
      (from: now.subtract(lookback), to: now.add(lookahead));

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
  /// clears the bar, or — when today's does not yet — if yesterday's did and
  /// was never paid.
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
    final grantedOn = await preferences.earnGrantedOn();

    // **No skip for today's own practice any more** (2026-09-29). The local
    // record used to end the day at the first 200; under a gate the day is
    // not over after one grant — the push that meets the bar may come later,
    // and may be refused minutes and still lift it. Nestwatch's latch and cap
    // are what stop a second payment, and they answer cheaply. The record
    // still bounds yesterday's catch-up, below, where a repeat *would* pay.

    final required = await preferences.earnQuestions();
    // Through [EarnedProgress.on] rather than inline, because the dashboard
    // header now shows a parent how far off today is and the two must be the
    // same count. See that method.
    final progress = EarnedProgress.on(
      engine,
      events,
      today,
      required: required,
    );

    // **Yesterday, when today has nothing yet.** A child who practises at
    // 23:50 and a parent who opens the app the next morning was the whole
    // gap: `now` is a new day by then, yesterday's attempts bucket to
    // yesterday, and nothing ever asked whether that day had gone unpaid.
    // `notYetEarned` says nothing to anybody, so the work simply vanished —
    // the one failure in this app whose cost lands on the child.
    //
    // Yesterday only, and never further back. One unopened week should not
    // spend itself on the morning somebody finally looks; "you practised
    // last Tuesday" is not a reason for the PC to unlock now.
    //
    // **This does not move the day boundary onto the phone.** §5 of the
    // design puts that on Nestwatch deliberately — the *Change the time
    // zone* right is granted to Users, so a day supplied by another machine
    // is not a fact the PC can trust — and it still holds: the server's own
    // once-per-day latch bounds the outcome however this decides to ask. All
    // that is decided here is *whether to ask*, which is the phone's
    // question. The worst a wrong answer buys is one grant the server was
    // willing to give anyway.
    final late = !progress.earned;
    final yesterday = today.addDays(-1);
    if (late) {
      final yesterdayKey = _dayKey(yesterday);
      final missed = EarnedProgress.on(
        engine,
        events,
        yesterday,
        required: required,
      );
      // `grantedOn` rather than a second field: the record already means "the
      // last day this app got a 200 for", so a yesterday that equals it was
      // paid and a yesterday that does not was not.
      if (!missed.earned || grantedOn == yesterdayKey) {
        return const PushReport(PushResult.notYetEarned);
      }
      // Something already landed today — possibly this very catch-up. A bare
      // push is worth the provider's reward again under a daily cap, so the
      // record is what stops yesterday being paid twice.
      if (grantedOn == todayKey) {
        return const PushReport(PushResult.alreadyGrantedToday);
      }
    }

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
        // **The work, not a verdict** (nestwatch 1a4d9c8). Until 2026-09-29
        // this push carried no counts — it was believed to, including in a
        // message to nestwatch, because the count decided *whether* to push —
        // and a gate lifts only on counts. Today's honest questions and the
        // capped minutes of the same attempts, from the one rule the header
        // shows. None for yesterday's catch-up: those counts would be reported
        // as today's and could lift today's gate with last night's work.
        progress: late
            ? null
            : ReportedProgress(
                questions: progress.honestQuestions,
                minutes: progress.honestMinutes,
              ),
      );
    } on CertificateMismatch {
      // The one failure that trying again cannot repair.
      return const PushReport(PushResult.needsPairing);
    } catch (_) {
      // The type is not even inspected: any other transport failure here is a
      // "try again next sync", not a diagnosis. See the doc above.
      return const PushReport(PushResult.unreached);
    }
    // What happened, decided in one place the analyzer polices. Reading the
    // flags by hand produced the same bug twice — a refusal taken for an
    // unreachable server, then a non-grant `200` taken for the day latch — and
    // both times the repair left the next reader free to miscombine them
    // again. A sixth outcome is now a compile error here instead.
    //
    // Note what each of the two mistakes had in common: a *specific* claim
    // ("already earned today", "could not be reached") made from a signal that
    // only said "not the happy path".
    final PushResult result = switch (outcome.kind) {
      GrantOutcomeKind.refused => PushResult.notConfigured,
      GrantOutcomeKind.pairingRejected => PushResult.needsPairing,
      GrantOutcomeKind.unreached => PushResult.unreached,
      GrantOutcomeKind.granted =>
        late ? PushResult.grantedForYesterday : PushResult.granted,
      GrantOutcomeKind.alreadyGrantedToday => PushResult.alreadyGrantedToday,
      GrantOutcomeKind.belowThreshold => PushResult.belowThreshold,
      GrantOutcomeKind.dailyCapReached => PushResult.dailyCapReached,
      GrantOutcomeKind.notUnderstood => PushResult.notUnderstood,
    };

    // Which answers record the day, decided per result and exhaustively, so a
    // new one is a compile error here rather than a day recorded by default.
    //
    // A refusal is news; an unreachable server is not. Neither records the
    // day, so both retry — but only one of them has something to say, and
    // `result` already knows which. **Nor does every 200:** this read "every
    // 200 from `/api/extra-time` is terminal", which was nestwatch's guarantee
    // until the counts contract. `below_threshold` is a 200 that means *not
    // yet*, and the record would read the day as paid to yesterday's catch-up.
    final recordsTheDay = switch (result) {
      PushResult.granted ||
      PushResult.grantedForYesterday ||
      PushResult.alreadyGrantedToday ||
      PushResult.dailyCapReached ||
      PushResult.notUnderstood =>
        true,
      PushResult.belowThreshold ||
      PushResult.unreached ||
      PushResult.needsPairing ||
      PushResult.notConfigured ||
      // Never mapped from an answer; decided before or after one.
      PushResult.notYetEarned ||
      PushResult.notGrantedToday ||
      PushResult.gateOpened =>
        false,
    };
    // Whether a "not yet" opened the gate anyway — see [PushResult.gateOpened].
    // A read that fails says nothing about the gate, and the answer stands.
    if (result == PushResult.belowThreshold) {
      final usage = await _usageToday();
      return PushReport(usage?.gate?.lifted ?? false
          ? PushResult.gateOpened
          : PushResult.belowThreshold);
    }
    if (!recordsTheDay) return PushReport(result);

    // Today's key even for a late grant. The record bounds the retry — "this
    // app already got a 200 today" — and the server credited *its* today,
    // because a grant for a past day is not something the wire can express.
    await preferences.setEarnGrantedOn(todayKey);
    if (result != PushResult.granted &&
        result != PushResult.grantedForYesterday) {
      return PushReport(result);
    }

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
    //
    // **Where to read it depends on whether there is a gate.** A gated
    // provider's minutes raise its gate and never `extra_mins`, so reading
    // `extra_mins` after a gated grant saw 0 and called a paid grant a
    // failure. The gate's own ledger, `earned_mins`, is where it lands; its
    // absence means an ungated provider, confirmed exactly as before.
    final claimed = outcome.minutes;
    if (claimed != null) {
      final usage = await _usageToday();
      final actual = switch (usage) {
        null => null,
        UsageToday(gate: final gate?) => gate.earnedMinutes,
        UsageToday(:final extraMinutes) => extraMinutes,
      };
      if (actual != null && actual < claimed) {
        return const PushReport(PushResult.notGrantedToday);
      }
    }
    return PushReport(result, grantedMinutes: claimed);
  }

  /// Today's usage as the PC reads it back, or null when the read fails —
  /// thrown or unreadable alike, since neither says anything either way.
  Future<UsageToday?> _usageToday() async {
    try {
      return await client.usageToday();
    } catch (_) {
      return null;
    }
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
/// exactly one of the outcomes, and an enum that carried a number on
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

  /// The same grant, for practice that finished *yesterday* and had never
  /// been paid. Separate from [granted] because the sentence a parent reads
  /// must not claim the child practised today when they did not — and because
  /// making it a distinct case is what forces `push_copy.dart` to say so
  /// rather than silently reusing today's wording.
  grantedForYesterday,

  /// The bar was already cleared and today's grant already landed.
  alreadyGrantedToday,

  /// Nestwatch judged today's work short of every rung it pays on: *not yet*.
  /// Nothing is recorded, and the next sync pushes again.
  ///
  /// Reached only after this app's own bar was met, so it means the two bars
  /// disagree — the PC asks for more than the setting here. Worth a sentence
  /// for exactly that reason: the header has just said "enough practice".
  belowThreshold,

  /// The same "not yet" — no rung met, no minutes added — from a provider
  /// whose *gate* the work did open: the PC is unlocked for today.
  ///
  /// **Told apart only by reading the gate back.** Since nestwatch `ad21b41`
  /// work that meets a gate's bar and no rung opens the gate and is still
  /// answered `below_threshold`, byte for byte what work short of the bar
  /// gets. Saying [belowThreshold]'s "the PC asks for more" over an unlocked
  /// PC would send a parent to make the child practise for nothing. A PC on
  /// an older nestwatch keeps the gate shut there, reads back `lifted:
  /// false`, and gets [belowThreshold] — the read decides, not the version.
  gateOpened,

  /// This source has been paid all today allows. Under a gate that is not the
  /// end of the day: the bar is recorded on the work first, so a push refused
  /// minutes can still be the one that lifts the gate.
  dailyCapReached,

  /// Today's honest practice has not reached the threshold yet.
  notYetEarned,

  /// The paired Nestwatch could not be reached (off, or this device is not at
  /// home). The next sync will try again, and nothing interrupts — an
  /// unreachable PC is not something a parent can act on from here. The header
  /// says it beside a bar that has been cleared.
  unreached,

  /// Nestwatch reported a grant that today's budget does not show. The known
  /// cause is an idempotency replay crossing midnight — honest of the server,
  /// and not something to announce as earned today.
  notGrantedToday,

  /// Nestwatch answered `200` with a body this app cannot place — neither a
  /// grant nor the day latch. Nothing is said to the parent: there is no
  /// remedy to name, and the one failure they *can* fix has its own result.
  notUnderstood,

  /// Nestwatch rejected the pairing itself, or another machine answers at its
  /// address, so nothing this app does will work until the phone is linked
  /// again.
  ///
  /// Worth its own result rather than sharing [notConfigured]'s: both are a
  /// 4xx and a parent can fix either in under a minute, but only if they are
  /// told the right one. Nestwatch `8d5f5c3` made every pre-existing pairing
  /// fail closed, so this is the state an upgraded household lands in.
  needsPairing,

  /// Nestwatch answered and refused: the integration is not installed there,
  /// or is switched off. Worth saying, because it is the one failure a parent
  /// fixes in ten seconds — and it is the state a freshly paired phone is in
  /// until somebody adds the integration on the PC.
  notConfigured,
}
