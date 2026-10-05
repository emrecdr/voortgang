import '../metrics/metrics.dart';
import '../metrics/time_buckets.dart';
import '../parser/events.dart';

/// How many of today's questions were *honestly* practised, and whether that
/// clears the bar to earn PC time.
///
/// This is the whole reason the feature gates on questions rather than
/// minutes, made concrete. Two exploits bound the design, and both were
/// measured against the live store rather than reasoned about:
///
/// - **Minutes are gameable downward-in-effort.** `elapsed_time_in_seconds`
///   is wall-clock with the exercise open, and `MetricsEngine`'s clamp only
///   bounds it — three questions in an exercise left open for four hours
///   count as exactly fifteen minutes, with nothing answered. So a minutes
///   bar rewards walking away.
///
/// - **Raw question count is gameable upward-in-speed.** Twenty questions
///   clicked through in a minute is twenty questions as far as the count is
///   concerned; the clamp is one-directional and never objects to *fast*.
///   So a raw-count bar rewards mashing.
///
/// The floor closes the second the way the clamp closes the first: an
/// attempt's questions count only if the attempt spent at least
/// [minSecondsPerQuestion] per question. Eight seconds is well under the
/// observed median of twenty-four, so honest work at or below its normal pace
/// passes, and click-speed does not. Like the clamp it *bounds* the exploit
/// rather than removing it — a child willing to sit answering wrong at a
/// deliberate eight seconds a question can still earn, but that costs
/// homework-shaped minutes and produces the low accuracy the dashboard
/// already shows.
///
/// Pure over the parsed events, no clock and no store, so it can be exercised
/// against a single hand-built attempt — which is how both exploits above
/// were confirmed.
final class EarnedProgress {
  /// Questions from attempts whose pace clears the floor.
  final int honestQuestions;

  /// Whole minutes practised in those same attempts, each capped at
  /// `MetricsEngine.plausibleSecondsFor` — rounded down.
  ///
  /// **Added 2026-09-29, when the push started reporting the work.** Nestwatch
  /// judges its rungs and gate from questions *and* minutes, so both have to
  /// travel. Taken from the honest attempts only, so an attempt too fast to
  /// count adds neither number; capped per attempt as the dashboard caps it,
  /// so an exercise left open reports five minutes a question, not the wall
  /// clock; rounded down, because the PC pays on this and a report should not
  /// round in its own favour.
  final int honestMinutes;

  /// The bar in force — the household's setting, or [defaultQuestions].
  final int required;

  const EarnedProgress({
    required this.honestQuestions,
    required this.honestMinutes,
    required this.required,
  });

  /// Whether enough has been practised to push a grant.
  bool get earned => honestQuestions >= required;

  /// Seconds per question below which an attempt is treated as not-practice.
  ///
  /// Shared with nothing: it is a property of this decision, not of the
  /// metrics engine, whose own `maxPlausibleSecondsPerQuestion` bounds the
  /// *other* end of the same distribution.
  static const int minSecondsPerQuestion = 8;

  /// The default bar when the household has set none.
  static const int defaultQuestions = 20;

  /// Counts [attemptsToday] — the day's attempts, picked out in local terms
  /// by the caller — and returns the progress against [required].
  ///
  /// [required] is the household's setting or null for [defaultQuestions].
  static EarnedProgress of(
    Iterable<ExerciseAttempt> attemptsToday, {
    int? required,
  }) {
    var honest = 0;
    var seconds = 0;
    for (final attempt in attemptsToday) {
      final questions = attempt.questionsTotal;
      if (questions <= 0) continue;
      // Integer seconds-per-question compared as a ratio, so a fast 3-question
      // attempt is judged as a whole rather than question by question.
      if (attempt.elapsedSeconds >= questions * minSecondsPerQuestion) {
        honest += questions;
        final ceiling = MetricsEngine.plausibleSecondsFor(questions);
        seconds += attempt.elapsedSeconds > ceiling
            ? ceiling
            : attempt.elapsedSeconds;
      }
    }
    return EarnedProgress(
      honestQuestions: honest,
      honestMinutes: seconds ~/ 60,
      required: required ?? defaultQuestions,
    );
  }

  /// Today's progress toward the bar, from the whole event stream.
  ///
  /// **The one place that decides which attempts count**, so that what the
  /// dashboard shows a parent and what `PracticePush` sends the PC cannot
  /// disagree. Both call this.
  ///
  /// The screen is the reason it exists. `pushIfEarned` had these two lines
  /// inline and nothing else needed them, until the header started answering
  /// "how far off is he?" — at which point the same rule would have existed
  /// twice, with nothing failing when they drifted. A parent told he is at 14
  /// of 20 while the push is counting a different 14 is worse than not being
  /// told, because it is a number they would act on.
  ///
  /// [day] must be the *local* day, as `TimeBuckets` decides it. Passing the
  /// caller's own idea of today is what lets this stay free of a clock.
  static EarnedProgress on(
    MetricsEngine engine,
    Iterable<StudyGoEvent> events,
    CalendarDay day, {
    int? required,
  }) =>
      EarnedProgress.of(engine.attemptsOnDay(events, day), required: required);
}
