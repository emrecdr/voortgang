import '../metrics/metric_types.dart';

/// How a single day's practice is characterised to the parent reading it.
///
/// Deliberately its own file, and deliberately not inside `lib/metrics/`.
/// Everything in the metrics layer is arithmetic with a right answer — 248
/// seconds is 248 seconds — and its value comes from holding no opinions.
/// This holds an opinion. Keeping it outside means the opinion stays visible
/// and adjustable rather than buried in a pure function nobody re-reads.
///
/// **In `lib/dashboard/` since 2026-09-09, and it was in `lib/dev/`.** The
/// paragraph above argued where it should *not* live and never said why it
/// was there, which is how a rule the parent reads — whether the headline
/// says "Practised" or "A short session" — ended up in the directory
/// `README` describes as "the debug shell". That description became exactly
/// true when the shell moved into `debug_shell.dart`, leaving this the only
/// thing in `lib/dev/` a parent can see the output of. It renders on the
/// dashboard, so it lives with the dashboard; `metrics_panel.dart` still
/// reads it, which is fine, because the debug shell is allowed to reach
/// across layers and that is the whole point of it.
///
/// [DailySummary.practised] already answers the arithmetic question,
/// `attemptCount > 0`. What it cannot answer is whether one 40-second tap at
/// a single question is a day of practice.
enum PracticeDay {
  /// No attempt finished on this day.
  none,

  /// Something happened, but little enough to be worth saying so.
  token,

  /// A real session.
  real,
}

/// Below this much measured effort, a day is only [PracticeDay.token] unless
/// it cleared [realQuestions].
///
/// **Provisional, and calibrated on a single sample.** The one captured
/// attempt was 248 seconds for 3 questions — a complete exercise, finished,
/// on a topic he then stopped needing. Three minutes sits below that
/// deliberately: a finished exercise is real practice even when it is short,
/// and a threshold that called it "token" would be lying to be strict.
///
/// Revisit once a backfill has run. A hundred-odd topics of history contains
/// a distribution of session lengths, and that distribution is worth far more
/// than this one data point. See `docs/superpowers/plans/2026-08-25-phase4-metrics.md`.
const Duration realEffort = Duration(minutes: 3);

/// The other way to clear [PracticeDay.real]: volume rather than duration.
///
/// A child who answers ten questions quickly has practised, however fast he
/// was. Requiring *both* thresholds would punish fluency, which is the
/// opposite of what a progress tracker should do.
const int realQuestions = 5;

/// Classifies one day's summary for display.
///
/// The two routes to [PracticeDay.real] are deliberately an OR. Time and
/// volume each capture something the other misses: a long session on two hard
/// questions is real, and so is a fast run through fifteen easy ones.
PracticeDay classifyDay(DailySummary summary) {
  if (summary.attemptCount == 0) return PracticeDay.none;
  if (summary.timeSpent >= realEffort ||
      summary.questionsAttempted >= realQuestions) {
    return PracticeDay.real;
  }
  return PracticeDay.token;
}
