import 'events.dart';

/// What one parse produced, and what it could not.
///
/// **A parse either yields events or explains itself. It never throws.** That
/// is the Phase 3 constraint the whole layer is built around, and this type is
/// how it is kept: a malformed or changed payload comes back as a
/// [ParseFailure] rather than an exception that aborts a batch, so Task 3 can
/// parse a hundred snapshots and lose only the ones that were actually broken.
///
/// The two lists are independent, and deliberately so. A result may carry both
/// — a `questions` array where one entry lost its `id` yields two outcomes and
/// one failure — because losing every question in an exercise over one broken
/// record would be exactly the silent data loss this layer exists to prevent.
/// **A failure does not invalidate the events beside it.** Everything in
/// [events] was read from fields that were present and of the right type;
/// [failures] says what else was in the payload and could not be. Task 3 may
/// therefore store the events and surface the failures, and must not treat a
/// non-empty [failures] as a reason to discard [events].
class ParseResult {
  /// Typed events, in the order the payload listed them. StudyGo's ordering is
  /// their answer to "what is most recent", so preserving it is preserving
  /// information.
  final List<StudyGoEvent> events;

  /// Everything the parser met and could not turn into an event. Empty is the
  /// normal case; a non-empty list is the loud-failure surface spec §10 asks
  /// for.
  final List<ParseFailure> failures;

  /// Both lists are copied and frozen, for the same reason `SyncReport` freezes
  /// its failures: a result that could be edited after the fact would stop
  /// describing the parse that produced it.
  ParseResult({
    required List<StudyGoEvent> events,
    List<ParseFailure> failures = const [],
  })  : events = List.unmodifiable(events),
        failures = List.unmodifiable(failures);

  /// Nothing in the payload defeated the parser.
  ///
  /// Note that this is not "produced events": an empty array of suggestions is
  /// both clean and empty, and telling those apart is the whole point of the
  /// distinction. A chart that is empty because the child practised nothing
  /// and one that is empty because a field was renamed look identical from the
  /// outside, and only this flag separates them.
  bool get isClean => failures.isEmpty;

  @override
  String toString() =>
      'ParseResult(${events.length} events, ${failures.length} failures)';
}

/// One thing in a payload that could not be turned into an event.
///
/// Three fields, and each answers a different question a person staring at a
/// broken sync actually asks: *which call* ([endpoint]), *which field*
/// ([path]), and *what was wrong with it* ([reason]).
///
/// **No field ever holds a value from the payload.** Reasons are built from
/// field names and *type names* only — "expected int, got String", never
/// "expected int, got \"7,5\"". Three separate things depend on that rule:
///
/// - A `questions` payload is a child's own handwriting. `QuestionOutcome`
///   redacts [QuestionOutcome.givenAnswer] from its `toString` precisely
///   because a `toString` ends up in a log line, a crash report or a pasted
///   bug thread; a failure message that quoted the answer instead would
///   reintroduce it through the back door, and would do it *only* on the paths
///   where something already went wrong — the least examined ones.
/// - `jsonDecode`'s own `FormatException` embeds an excerpt of its input. That
///   message is therefore never copied into a [reason]: a truncated questions
///   body would carry the answers it was truncated in the middle of.
/// - It is the same rule `SessionCookies` follows for cookie values and
///   `SyncFailure` follows by holding a path rather than a header.
///
/// The rule is kept by construction rather than by discipline: `parsers.dart`
/// has exactly one formatter that turns a value into text, and it returns the
/// kind of thing it was and nothing else.
class ParseFailure {
  /// The request this body came from — a path from `Endpoints`, or the
  /// absolute URL the snapshot store filed it under. Either is safe to print:
  /// StudyGo authenticates by header, so no credential has ever been in a URL
  /// this app builds.
  final String endpoint;

  /// Where in the JSON the parser was looking, as a dotted path with indices —
  /// `exercise.finished_at`, `questions[1].given_answers`. Two sentinels stand
  /// for places that are not fields: `(body)` for the whole payload, when it
  /// was not JSON at all, and `(endpoint)` for the request path, when an
  /// identity that only exists there could not be recovered from it.
  ///
  /// Indices are included rather than elided because "one of the questions is
  /// broken" and "the second question is broken" cost the same to record and
  /// only the second one can be looked up in the stored snapshot.
  final String path;

  /// Human-readable, for the debug screen. Names the field and the types
  /// involved, never a value. Not parsed by anything — [path] is the machine's
  /// half of this pair.
  final String reason;

  const ParseFailure({
    required this.endpoint,
    required this.path,
    required this.reason,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ParseFailure &&
          endpoint == other.endpoint &&
          path == other.path &&
          reason == other.reason;

  @override
  int get hashCode => Object.hash(endpoint, path, reason);

  @override
  String toString() => '$endpoint at $path: $reason';
}
