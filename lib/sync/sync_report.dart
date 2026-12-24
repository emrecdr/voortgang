/// One request that did not end in a stored success.
///
/// [endpoint] is a *path* from `Endpoints`, never the absolute URL and never
/// a header. Credentials travel in `x-auth-token` and nowhere else, so a
/// report built out of these can be printed, shown on screen or pasted into a
/// bug thread without leaking session material — which is the whole reason
/// the field is a path rather than whatever the http layer happened to hold.
class SyncFailure {
  /// The path requested, e.g. `/api/v3/public/topics/1620?source=topic_detail`.
  final String endpoint;

  /// The HTTP status, or null when the request never produced a response at
  /// all. The distinction matters to a reader: a 500 is StudyGo saying no, a
  /// null is the network never getting there, and only the second is worth
  /// retrying immediately.
  final int? statusCode;

  /// Human-readable, for a debug screen. Not parsed by anything.
  final String reason;

  const SyncFailure({
    required this.endpoint,
    required this.statusCode,
    required this.reason,
  });

  @override
  String toString() => '$endpoint -> ${statusCode ?? 'no response'} ($reason)';
}

/// The outcome of one `SyncService.sync()` run.
///
/// Immutable, and the only thing sync returns. It exists because the two
/// questions anyone will actually ask of this app — "did it get everything?"
/// and "how hard did it hit their server?" — are not answerable from the
/// database: a store that gained no rows looks identical whether nothing
/// changed, everything failed, or the session expired on the first call.
///
/// The counters are deliberately about *requests*, not about rows. Spec §4
/// makes request volume a design constraint rather than an implementation
/// detail, so [requested] is the number the design is judged on and
/// [skipped] is the evidence that incremental sync is doing its job.
class SyncReport {
  /// HTTP requests actually issued. Steady state after backfill is 4.
  final int requested;

  /// Requests that returned 2xx and were stored.
  final int fetched;

  /// Requests deliberately *not* issued: one per topic whose `last_touched`
  /// had not moved, one per exercise endpoint already stored successfully.
  /// This is the incremental saving, made countable.
  final int skipped;

  /// Requests that failed — non-2xx, or no response at all. Every one of them
  /// is in [failures].
  final int failed;

  /// True when this run is known not to have seen everything: the
  /// `recent_items` page held fewer entries than [recentItemsTotal] claims,
  /// some entry could not be read, or the run aborted early.
  ///
  /// Under-reporting completeness is safe; over-reporting it is not, so
  /// anything ambiguous sets this.
  final bool incomplete;

  /// True when a request came back 401. The traversal stops immediately on
  /// this rather than working through the remaining topics collecting 401s —
  /// see `SyncService`.
  final bool sessionExpired;

  /// True when the run stopped because it had spent its request budget.
  ///
  /// Distinct from [sessionExpired], and worth separating from a plain
  /// [incomplete]: nothing failed and nothing was dropped here, the run simply
  /// reached its ceiling. The honest reading is "there is more to do", not
  /// "something went wrong" — the next run resumes from the bookmarks this one
  /// wrote. Always accompanied by [incomplete].
  final bool budgetExhausted;

  /// True when the run stopped because the parent asked it to.
  ///
  /// Its own flag rather than folding into [incomplete], and the reason is
  /// what the screen has to say. A run that stopped on a dead network and a
  /// run that stopped because somebody pressed Stop are both incomplete, and
  /// only one of them is news: reporting "the sync did not finish" to
  /// somebody who just asked it not to finish describes their own action back
  /// to them as a fault. Always accompanied by [incomplete] — the store does
  /// have a gap — which is why [isClean] needs no change to account for it.
  final bool cancelled;

  /// True when the run stopped because StudyGo gave no answer several times in
  /// a row: see `SyncService.maxConsecutiveUnanswered`. Always accompanied by
  /// [incomplete].
  ///
  /// Its own flag because it has its own remedy: "did not get everything" says
  /// nothing to somebody whose Wi-Fi is off.
  final bool unreachable;

  /// Entries on the one page of `recent_items` this run received.
  final int recentItemsReceived;

  /// What `total_count` said existed. The gap between this and
  /// [recentItemsReceived] is the documented pagination limitation: StudyGo
  /// returns 20 of 105 and the page parameter has never been observed, so it
  /// is recorded here rather than guessed at against their server.
  final int recentItemsTotal;

  /// Topics whose detail was fetched because `last_touched` had advanced (or
  /// because nothing was known about them yet).
  final int topicsFetched;

  /// Of [topicsFetched], how many were reached by following an id a response
  /// named rather than from the recent list.
  final int topicsDiscovered;

  /// Topics left alone because `last_touched` matched the stored bookmark.
  final int topicsSkipped;

  /// Exercise ids for which at least one endpoint was fetched this run.
  /// Each one costs up to two requests: results and questions.
  final int exercisesFetched;

  /// Exercise ids already stored in full, costing nothing.
  final int exercisesSkipped;

  /// `recent_items` entries whose `link.type` was not `topic`, counted by that
  /// type. Not an error — the feed carries other kinds — but worth surfacing,
  /// because a rise here means the account is doing work this traversal
  /// cannot follow.
  ///
  /// **By kind since 2026-10-03.** A count could not say *what* was being
  /// skipped. The question then was whether chapter tests reach this feed; they
  /// do not, and sync finds them through their chapter. A kind is StudyGo's own
  /// enum value — never an id or a title — and one that does not look like an
  /// enum value is counted as `other` rather than repeated.
  final Map<String, int> nonTopicKinds;

  /// How many entries [nonTopicKinds] counts, of every kind.
  int get nonTopicItems => nonTopicKinds.values.fold(0, (a, b) => a + b);

  /// Entries that could not be read at all: no id, no timestamp, or not an
  /// object. Always accompanied by [incomplete].
  final int unreadableItems;

  final List<SyncFailure> failures;

  final DateTime startedAt;
  final DateTime finishedAt;

  SyncReport({
    required this.requested,
    required this.fetched,
    required this.skipped,
    required this.failed,
    required this.incomplete,
    required this.sessionExpired,
    required this.budgetExhausted,
    this.cancelled = false,
    this.unreachable = false,
    required this.recentItemsReceived,
    required this.recentItemsTotal,
    required this.topicsFetched,
    this.topicsDiscovered = 0,
    required this.topicsSkipped,
    required this.exercisesFetched,
    required this.exercisesSkipped,
    required Map<String, int> nonTopicKinds,
    required this.unreadableItems,
    required List<SyncFailure> failures,
    required this.startedAt,
    required this.finishedAt,
  })  : nonTopicKinds = Map.unmodifiable(nonTopicKinds),
        failures = List.unmodifiable(failures);

  /// Wall-clock duration of the run. Includes time spent writing to sqlite,
  /// which is the honest number for "how long did pressing Sync take".
  Duration get elapsed => finishedAt.difference(startedAt);

  /// Nothing failed, nothing was dropped, the session held. The only state in
  /// which the store can be trusted to hold everything StudyGo would serve.
  bool get isClean => failed == 0 && !incomplete && !sessionExpired;

  @override
  String toString() => 'SyncReport('
      'requested: $requested, fetched: $fetched, skipped: $skipped, '
      'failed: $failed, topics: $topicsFetched/+$topicsSkipped, '
      'exercises: $exercisesFetched/+$exercisesSkipped, '
      'recentItems: $recentItemsReceived of $recentItemsTotal, '
      'incomplete: $incomplete, sessionExpired: $sessionExpired, '
      'budgetExhausted: $budgetExhausted, cancelled: $cancelled, '
      'unreachable: $unreachable, '
      'elapsed: ${elapsed.inMilliseconds}ms)';
}
