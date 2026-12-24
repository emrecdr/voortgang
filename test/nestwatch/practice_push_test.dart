import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/nestwatch/nestwatch_client.dart';
import 'package:voortgang/nestwatch/pinned_client.dart';
import 'package:voortgang/nestwatch/practice_push.dart';
import 'package:voortgang/parser/events.dart';
import 'package:voortgang/store/database.dart';

import '../support/captured.dart';

/// A [GrantSink] that records what it was asked and answers as told.
class _FakeSink implements GrantSink {
  _FakeSink(this._answer, {this.todayMinutes = 9999, this.gate});
  final GrantOutcome Function() _answer;

  /// What the budget read-back reports. Defaults high enough that any honest
  /// grant clears it, so tests that are not about the read-back ignore it.
  /// Null makes the whole read-back fail, as an unreachable second request.
  final int? todayMinutes;

  /// The provider's gate as read back, or null for an ungated provider.
  final GateReadBack? gate;

  final calls = <({
    int minutes,
    String source,
    String key,
    ReportedProgress? progress,
  })>[];

  @override
  Future<UsageToday?> usageToday() async => todayMinutes == null
      ? null
      : UsageToday(extraMinutes: todayMinutes, gate: gate);

  @override
  Future<GrantOutcome> grant({
    required int minutes,
    required String source,
    required String idempotencyKey,
    ReportedProgress? progress,
  }) async {
    calls.add((
      minutes: minutes,
      source: source,
      key: idempotencyKey,
      progress: progress,
    ));
    return _answer();
  }
}

/// A sink answering with a refusal, as Nestwatch does when the integration is
/// absent or switched off.
class _RefusingSink implements GrantSink {
  @override
  Future<UsageToday?> usageToday() async =>
      const UsageToday(extraMinutes: 0, gate: null);

  @override
  Future<GrantOutcome> grant({
    required int minutes,
    required String source,
    required String idempotencyKey,
    ReportedProgress? progress,
  }) async =>
      const GrantOutcome.refused();
}

/// A sink that throws, standing in for a network or pin failure.
class _ThrowingSink implements GrantSink {
  _ThrowingSink([this.error = const SocketException('no route')]);

  final Exception error;
  var called = false;

  @override
  Future<UsageToday?> usageToday() async =>
      const UsageToday(extraMinutes: 0, gate: null);

  @override
  Future<GrantOutcome> grant({
    required int minutes,
    required String source,
    required String idempotencyKey,
    ReportedProgress? progress,
  }) async {
    called = true;
    throw error;
  }
}

void main() {
  // A fixed zone so "today" is deterministic regardless of the test machine.
  const engine = MetricsEngine(TimeBuckets(FixedOffsetZone(Duration(hours: 2))));
  final now = DateTime.utc(2026, 8, 24, 18); // 20:00 local, on the 24th

  late AppDatabase db;
  late PreferencesStore prefs;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    prefs = PreferencesStore(db);
  });
  tearDown(() => db.close());

  List<StudyGoEvent> attempts({
    required int questions,
    required int seconds,
    DateTime? finishedAt,
  }) =>
      [
        ExerciseAttempt(
          exerciseId: capturedExerciseId,
          topicId: capturedTopicId,
          topicTitle: capturedTopicTitle,
          chapterId: capturedChapterId,
          chapterTitle: capturedChapterTitle,
          subjectId: capturedSubjectId,
          subjectName: capturedSubjectName,
          finishedAt: finishedAt ?? DateTime.utc(2026, 8, 24, 10),
          elapsedSeconds: seconds,
          questionsTotal: questions,
          correctCount: 0,
          incorrectCount: questions,
          percentage: 0,
          localizedGrade: null,
          targetGrade: null,
          observedAt: now,
        ),
      ];

  PracticePush push(GrantSink sink) => PracticePush(
        client: sink,
        preferences: prefs,
        engine: engine,
        newIdempotencyKey: () => 'fixed-key',
      );

  test('REGRESSION: the report carries the minutes the server actually granted',
      () async {
    // The PC owns the reward, so the phone must not report its own guess. The
    // server here grants 25; anything that says 30 is reading a local default.
    final sink = _FakeSink(() => const GrantOutcome.granted_(minutes: 25));
    final report = await push(sink)
        .pushIfEarned(attempts(questions: 20, seconds: 600), now);
    expect(report.result, PushResult.granted);
    expect(report.grantedMinutes, 25);
  });

  test('honest practice over the bar grants, and records the day', () async {
    final sink = _FakeSink(() => const GrantOutcome.granted_());
    final report =
        await push(sink).pushIfEarned(attempts(questions: 20, seconds: 600), now);

    expect(report.result, PushResult.granted);
    expect(sink.calls.single.source, 'studygo');
    // Zero, not a guess: the PC owns the reward, and a plausible number here
    // would imply the phone chooses it.
    expect(sink.calls.single.minutes, 0);
    // **The work, not a verdict.** Until 2026-09-29 nothing was here, and a
    // gate lifts only on counts — so for as long as a household had one,
    // practice could never open it. 20 honest questions in ten minutes.
    expect(sink.calls.single.progress?.questions, 20);
    expect(sink.calls.single.progress?.minutes, 10);
    expect(await prefs.earnGrantedOn(), '2026-08-24');
  });

  test('a mash under the bar does not push at all', () async {
    final sink = _FakeSink(() => const GrantOutcome.granted_());
    final report =
        await push(sink).pushIfEarned(attempts(questions: 20, seconds: 60), now);

    expect(report.result, PushResult.notYetEarned);
    expect(sink.calls, isEmpty, reason: 'nothing earned, nothing sent');
    expect(await prefs.earnGrantedOn(), isNull);
  });

  test('a second sync asks again — nestwatch, not this record, ends the day',
      () async {
    // **Changed 2026-09-29.** The local record used to skip every push after
    // the first 200 of the day. Under a gate the day is not over after one
    // grant: the push that meets the bar may come later, and may even be
    // refused minutes and still lift it. Nestwatch's own latch and cap are
    // what stop a second payment, and they answer cheaply.
    await prefs.setEarnGrantedOn('2026-08-24');
    final sink = _FakeSink(() => const GrantOutcome.alreadyToday());
    final report =
        await push(sink).pushIfEarned(attempts(questions: 20, seconds: 600), now);

    expect(sink.calls, hasLength(1), reason: "today's counts go every time");
    expect(report.result, PushResult.alreadyGrantedToday);
  });

  test('a server that already granted today is recorded locally too', () async {
    // The server latch fired (a different device pushed first). We learn it
    // and record the day — which still bounds yesterday's catch-up, below.
    final sink = _FakeSink(() => const GrantOutcome.alreadyToday());
    final report =
        await push(sink).pushIfEarned(attempts(questions: 20, seconds: 600), now);

    expect(report.result, PushResult.alreadyGrantedToday);
    expect(await prefs.earnGrantedOn(), '2026-08-24');
  });

  test('a 200 that is neither a grant nor the latch is never called earned',
      () async {
    // REGRESSION. The decision ran on `ok` alone, so *any* non-grant 200 was
    // reported to the parent as a day already earned and recorded as settled —
    // a specific claim the body never made. `reason` is the field that names
    // the latch; the generic "not a grant" flag may not stand in for it.
    //
    // Driven through the real parser rather than a hand-built outcome, so this
    // pins the wire shape and not just the branch.
    final sink = _FakeSink(
      () => GrantOutcome.fromResponse(200, '{"ok":false,"reason":"paused"}'),
    );
    final report =
        await push(sink).pushIfEarned(attempts(questions: 20, seconds: 600), now);

    // Specifically *not* `unreached`: the server answered, so naming the
    // network would be a false cause. Said here rather than asserted, because
    // on an enum `isNot(unreached)` cannot fail once the line above passes —
    // an assertion with no power to fail is documentation wearing a test's
    // clothes.
    expect(report.result, PushResult.notUnderstood);
    // Settled, because every 200 from that endpoint is terminal — there is
    // nothing to come back for, so the retry is bounded rather than endless.
    expect(await prefs.earnGrantedOn(), '2026-08-24');
  });

  test('a grant today\'s budget does not show is not announced as earned',
      () async {
    // The cross-midnight replay: the server honestly returns yesterday's
    // success under yesterday's key, and today's budget has not moved. Saying
    // "earned 35 minutes" here would put a number on screen that nothing on
    // the PC agrees with.
    final sink = _FakeSink(
      () => const GrantOutcome.granted_(minutes: 35),
      todayMinutes: 0,
    );
    final report = await push(sink)
        .pushIfEarned(attempts(questions: 20, seconds: 600), now);
    expect(report.result, PushResult.notGrantedToday);
    expect(report.grantedMinutes, isNull);
  });

  test('a budget larger than the grant is fine — the parent grants too',
      () async {
    // Today's figure includes the parent's own bonus minutes, so it can exceed
    // what this push earned. Only a shortfall is evidence of anything.
    final sink = _FakeSink(
      () => const GrantOutcome.granted_(minutes: 25),
      todayMinutes: 85,
    );
    final report = await push(sink)
        .pushIfEarned(attempts(questions: 20, seconds: 600), now);
    expect(report.result, PushResult.granted);
    expect(report.grantedMinutes, 25);
  });

  test('a read-back that fails leaves the grant standing', () async {
    // A failed second request answers nothing either way. Calling a good grant
    // bad because the network dropped afterwards would be its own falsehood.
    final sink = _FakeSink(
      () => const GrantOutcome.granted_(minutes: 25),
      todayMinutes: null,
    );
    final report = await push(sink)
        .pushIfEarned(attempts(questions: 20, seconds: 600), now);
    expect(report.result, PushResult.granted);
    expect(report.grantedMinutes, 25);
  });

  group('the counts contract (nestwatch 1a4d9c8)', () {
    test('"not yet" is not recorded, so the next sync pushes again', () async {
      // Nestwatch judged the work short of every rung. Nothing is recorded
      // there, and nothing may be recorded here — otherwise yesterday's
      // catch-up would read the day as paid.
      final sink = _FakeSink(() => GrantOutcome.fromResponse(
          200, '{"ok":false,"reason":"below_threshold"}'));
      final report = await push(sink)
          .pushIfEarned(attempts(questions: 20, seconds: 600), now);

      expect(report.result, PushResult.belowThreshold);
      expect(await prefs.earnGrantedOn(), isNull);
    });

    group('a "not yet" that opened the gate (nestwatch ad21b41)', () {
      // Nestwatch answers work that meets a gate's bar and no rung exactly as
      // it answers work short of the bar — `below_threshold` — and opens the
      // gate for one of them. Only the gate, read back, says which.
      GrantOutcome notYet() => GrantOutcome.fromResponse(
          200, '{"ok":false,"reason":"below_threshold"}');

      test('says the PC is open when the gate opened', () async {
        final sink = _FakeSink(notYet,
            todayMinutes: 0,
            gate: const GateReadBack(lifted: true, earnedMinutes: 0));
        final report = await push(sink)
            .pushIfEarned(attempts(questions: 20, seconds: 600), now);

        expect(report.result, PushResult.gateOpened);
        expect(report.grantedMinutes, isNull, reason: 'no minutes were added');
        expect(await prefs.earnGrantedOn(), isNull,
            reason: 'still "not yet" to the rungs, so the next sync pushes');
      });

      test('keeps "the PC asks for more" while the gate is shut', () async {
        final sink = _FakeSink(notYet,
            todayMinutes: 0,
            gate: const GateReadBack(lifted: false, earnedMinutes: 0));
        final report = await push(sink)
            .pushIfEarned(attempts(questions: 20, seconds: 600), now);

        expect(report.result, PushResult.belowThreshold);
      });

      test('and when the read fails, claims nothing about the gate', () async {
        final sink = _FakeSink(notYet, todayMinutes: null);
        final report = await push(sink)
            .pushIfEarned(attempts(questions: 20, seconds: 600), now);

        expect(report.result, PushResult.belowThreshold);
      });
    });

    test('a gated grant is confirmed by the gate, not by extra_mins', () async {
      // **The misreport this fixes.** A gated provider's minutes raise its
      // gate and never `extra_mins`, so the old read-back saw 0 after being
      // paid 16 and told the parent the grant had not happened.
      final sink = _FakeSink(
        () => const GrantOutcome.granted_(minutes: 16),
        todayMinutes: 0,
        gate: const GateReadBack(lifted: false, earnedMinutes: 16),
      );
      final report = await push(sink)
          .pushIfEarned(attempts(questions: 20, seconds: 600), now);

      expect(report.result, PushResult.granted);
      expect(report.grantedMinutes, 16);
    });

    test('a gated grant the gate does not show is not announced', () async {
      // The same shortfall rule as ever, read from where a gated grant lands.
      final sink = _FakeSink(
        () => const GrantOutcome.granted_(minutes: 16),
        todayMinutes: 9999,
        gate: const GateReadBack(lifted: false, earnedMinutes: 0),
      );
      final report = await push(sink)
          .pushIfEarned(attempts(questions: 20, seconds: 600), now);

      expect(report.result, PushResult.notGrantedToday,
          reason: 'a large extra_mins must not vouch for a gated grant');
    });

    test('a refusal of minutes under a gate is its own answer', () async {
      // Captured: under nestwatch's tiered gate, the push that met the bar was
      // answered `daily_cap_reached` — and the gate lifted anyway. So this is
      // not "today is over"; the next push goes regardless (above).
      final sink = _FakeSink(() => GrantOutcome.fromResponse(
          200, '{"ok":false,"reason":"daily_cap_reached"}'));
      final report = await push(sink)
          .pushIfEarned(attempts(questions: 20, seconds: 600), now);

      expect(report.result, PushResult.dailyCapReached);
    });
  });

  test('a refusal is told apart from silence, and says what to fix', () async {
    // Both leave the day unset so a later sync retries. Only one of them is
    // something a parent can act on, and collapsing the two is what left a
    // freshly paired household with silence instead of one sentence.
    await prefs.setEarnGrantedOn(null);
    final report = await push(_RefusingSink())
        .pushIfEarned(attempts(questions: 20, seconds: 600), now);

    expect(report.result, PushResult.notConfigured);
    expect(await prefs.earnGrantedOn(), isNull, reason: 'retried once fixed');
  });

  test('a rejected pairing says so, and leaves today still winnable', () async {
    final sink = _FakeSink(() => GrantOutcome.fromResponse(401, '{"error":"no"}'));
    final report =
        await push(sink).pushIfEarned(attempts(questions: 20, seconds: 600), now);

    expect(report.result, PushResult.needsPairing);
    // The important half. A rejected pairing is not today's business finished:
    // the parent re-links, the next sync runs, and the practice already done
    // still earns. Settling the day here would quietly cost the child the work
    // they had already put in before anyone noticed the pairing had lapsed.
    expect(await prefs.earnGrantedOn(), isNull);
  });

  test('another certificate asks for a new link, not for patience', () async {
    // Swallowed with every other failed connection, it was "tried again next
    // sync" for ever: the certificate does not come back.
    final sink = _ThrowingSink(const CertificateMismatch());
    final report =
        await push(sink).pushIfEarned(attempts(questions: 20, seconds: 600), now);

    expect(report.result, PushResult.needsPairing);
    expect(await prefs.earnGrantedOn(), isNull);
  });

  test('an unreachable server leaves the day unset so the next sync retries',
      () async {
    final sink = _ThrowingSink();
    final report =
        await push(sink).pushIfEarned(attempts(questions: 20, seconds: 600), now);

    expect(report.result, PushResult.unreached);
    expect(sink.called, isTrue);
    expect(await prefs.earnGrantedOn(), isNull, reason: 'retry tomorrow, or next sync');
  });

  test('a household bar is honoured; the reward is not the phone\'s to set',
      () async {
    await prefs.setEarnQuestions(5);
    final sink = _FakeSink(() => const GrantOutcome.granted_());
    // 8 honest questions clears a bar of 5.
    final report =
        await push(sink).pushIfEarned(attempts(questions: 8, seconds: 8 * 20), now);

    expect(report.result, PushResult.granted);
  });

  test('the load window is a superset of the day the rule actually counts', () {
    // `windowContaining` claims in prose to be wider than the day it bounds.
    // This is that claim, made checkable. The two are different calculations —
    // the window is plain instant arithmetic, `dayOf` is local calendar time —
    // so the only relationship that has to hold is containment: nothing
    // `attemptsOnDay` would count may fall outside what the window loads.
    //
    // Narrowing either margin fails here. That matters more than it looks: the
    // failure it prevents is silent, and it costs a child time they earned.
    for (final anchor in [
      now, // mid-evening, the ordinary case
      DateTime.utc(2026, 8, 24, 22), // 00:00 local — a day boundary exactly
      DateTime.utc(2026, 8, 24, 21, 59), // 23:59 local, the far edge
      DateTime.utc(2026, 12, 31, 23), // 01:00 local on New Year's Day
    ]) {
      final window = PracticePush.windowContaining(anchor);
      final day = engine.buckets.dayOf(anchor);
      // Walk well past both ends of the local day in fine steps. Every instant
      // that belongs to `day` must be inside the window; instants that belong
      // to another day are free to fall outside it.
      for (var minutes = -36 * 60; minutes <= 36 * 60; minutes += 5) {
        final instant = anchor.add(Duration(minutes: minutes));
        if (engine.buckets.dayOf(instant) != day) continue;
        expect(
          instant.isBefore(window.from) || instant.isAfter(window.to),
          isFalse,
          reason: '$instant is part of $day but the window would not load it',
        );
      }
    }
  });

  group('practice that finished before midnight', () {
    // **The gap this group exists for.** A child practises from 23:47 to
    // 23:58; the parent opens the app at 07:30 the next morning. `now` is a
    // new day by then, so yesterday's attempts bucket to yesterday, today has
    // nothing, and the old code answered `notYetEarned` — which
    // `push_copy.dart` maps to *no sentence at all*. The work simply vanished:
    // no error, no banner, and no way to notice without comparing timestamps
    // by hand. It is the one failure in this app whose cost lands on the
    // child rather than the parent.
    //
    // The zone is +2, so a local time is UTC + 2.
    final lateLastNight = DateTime.utc(2026, 8, 24, 21, 50); // 23:50 local
    final nextMorning = DateTime.utc(2026, 8, 25, 5, 30); // 07:30 local

    test('is granted the next morning rather than lost', () async {
      final sink = _FakeSink(() => const GrantOutcome.granted_(minutes: 25));
      final report = await push(sink).pushIfEarned(
        attempts(questions: 20, seconds: 600, finishedAt: lateLastNight),
        nextMorning,
      );

      expect(report.result, PushResult.grantedForYesterday);
      expect(report.grantedMinutes, 25);
      expect(sink.calls, hasLength(1), reason: 'the grant was actually sent');
      // **No counts, on purpose.** They would be yesterday's, reported as
      // today's — enough to lift today's gate with last night's work. A bare
      // push is worth the provider's single reward and lifts nothing.
      expect(sink.calls.single.progress, isNull);
    });

    test('records the day it was sent, not the day it was earned', () async {
      // The record bounds the retry — "this app already got a 200 today" —
      // and the server credited *its* today, because a grant for a past day
      // is not something the wire can express.
      final sink = _FakeSink(() => const GrantOutcome.granted_());
      await push(sink).pushIfEarned(
        attempts(questions: 20, seconds: 600, finishedAt: lateLastNight),
        nextMorning,
      );

      expect(await prefs.earnGrantedOn(), '2026-08-25');
    });

    test('is not paid twice when yesterday already got its grant', () async {
      await prefs.setEarnGrantedOn('2026-08-24');
      final sink = _FakeSink(() => const GrantOutcome.granted_());
      final report = await push(sink).pushIfEarned(
        attempts(questions: 20, seconds: 600, finishedAt: lateLastNight),
        nextMorning,
      );

      expect(report.result, PushResult.notYetEarned);
      expect(sink.calls, isEmpty, reason: 'yesterday was already paid');
    });

    test('reaches back one day and no further', () async {
      // One unopened week must not spend itself on the morning somebody
      // finally looks. "You practised last Tuesday" is not a reason for the
      // PC to unlock now.
      final twoNightsAgo = DateTime.utc(2026, 8, 23, 21, 50);
      final sink = _FakeSink(() => const GrantOutcome.granted_());
      final report = await push(sink).pushIfEarned(
        attempts(questions: 20, seconds: 600, finishedAt: twoNightsAgo),
        nextMorning,
      );

      expect(report.result, PushResult.notYetEarned);
      expect(sink.calls, isEmpty);
    });

    test("today's own practice is still reported as today's", () async {
      // The control that stops the case above from swallowing the ordinary
      // one: when today has cleared the bar, nothing about yesterday is
      // consulted and the sentence says today.
      final thisMorning = DateTime.utc(2026, 8, 25, 5); // 07:00 local
      final sink = _FakeSink(() => const GrantOutcome.granted_());
      final report = await push(sink).pushIfEarned(
        attempts(questions: 20, seconds: 600, finishedAt: thisMorning),
        nextMorning,
      );

      expect(report.result, PushResult.granted);
    });

    test('a day already granted still skips the network entirely', () async {
      // The server owns "once per day" (design §5: a day boundary supplied by
      // another machine is not a fact Nestwatch can trust). This asserts the
      // local record has not quietly started deciding more than it did — it
      // still only ever *skips*.
      await prefs.setEarnGrantedOn('2026-08-25');
      final sink = _FakeSink(() => const GrantOutcome.granted_());
      final report = await push(sink).pushIfEarned(
        attempts(questions: 20, seconds: 600, finishedAt: lateLastNight),
        nextMorning,
      );

      expect(report.result, PushResult.alreadyGrantedToday);
      expect(sink.calls, isEmpty);
    });
  });

}
