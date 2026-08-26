/// Every endpoint this app is permitted to call.
///
/// All were observed being requested by StudyGo's own web client — four of
/// them in the 2026-08-25 HAR capture of six live authenticated calls, the
/// rest by watching the web app during normal use. **None was found by
/// probing.** Adding an entry here without that provenance breaks the
/// constraint recorded in spec §3.2, which commits this project to reading
/// one family's own data through the paths the real client already uses,
/// and to never spider or enumerate for new ones.
///
/// The catalogue exists so that constraint stays *auditable*. If sync built
/// its paths from string literals scattered across the traversal, "have we
/// only ever called what we observed?" would be a code-review question
/// answerable only by reading every call site. Here it is answerable by
/// reading one file — and the per-entry notes below are the evidence.
///
/// Every path is confirmed live on 2026-08-25 against the real account. The
/// two ids baked into that verification (topic 1620, exercise 409016402)
/// belong to work the account actually did; a later 404 on those means the
/// item expired, not that the shape is wrong.
///
/// Observation is necessary but not sufficient. `subjects/suggested_subjects`
/// and `topics/{id}/qna_questions` were both seen in the same capture and are
/// deliberately absent: the first is unrelated to progress, and the second
/// returns an empty array for this account. Nothing sync needs is missing.
///
/// These are paths, not URLs. `StudyGoClient.fetch` joins them to the base
/// URL and records the full URL on the resulting `RawResponse`.
class Endpoints {
  /// Private constructor: this is a namespace, not a thing to instantiate.
  Endpoints._();

  /// Identity and the streak counter. HAR-observed; the first endpoint
  /// proven to return 200 under `x-auth-token`.
  static const userData = '/api/v3/get_user_data';

  /// Topic ids with `last_touched` epoch seconds — what makes incremental
  /// sync possible at all. Observed being called by the web client; the
  /// response resolved spec §4 (105 items, 53 days on page one).
  static const recentItems = '/api/v3/recent_items';

  /// A later page of [recentItems].
  ///
  /// `offset` is **observed, not guessed**. StudyGo's own client was seen
  /// requesting `recent_items?offset&subject_id` while the practice history
  /// was browsed, recorded by the endpoint observer — which keeps parameter
  /// names and never their values. Until that observer stopped stripping the
  /// whole query string this parameter was unlearnable, and the sync stopped
  /// at the 20 items page one returns of a `total_count` of 105.
  ///
  /// The name is the discovery; the values are arithmetic. The response says
  /// how many items exist and how many it returned, so the offsets follow
  /// from what StudyGo reports rather than from a guess about their API.
  ///
  /// `subject_id` was observed alongside it and is deliberately not sent:
  /// this app wants every subject, and narrowing to one would ask for less
  /// than the unfiltered call already gives.
  static String recentItemsFrom(int offset) =>
      offset <= 0 ? recentItems : '$recentItems?offset=$offset';

  /// What StudyGo says is still to practise. Observed being called by the
  /// web client.
  static const itemsOverview = '/api/v3/items_overview';

  /// Real tutoring appointments, i.e. diary dates rather than inferred
  /// activity. Observed being called by the web client.
  static const scheduledLessons = '/api/v3/tutoring/scheduled_lessons';

  /// Topic detail: exercise ids, `last_practiced_at`, `difficult`.
  ///
  /// HAR-observed. This is the link that closed the data chain — nothing
  /// else maps a topic id to the exercise ids the results endpoint needs.
  ///
  /// `source=topic_detail` is carried verbatim from the capture. What the
  /// server does with it is unknown and deliberately untested: dropping it
  /// would be probing a variant that was never observed.
  static String topic(int id) =>
      '/api/v3/public/topics/$id?source=topic_detail';

  /// One completed attempt: grade, accuracy, counts, and
  /// `elapsed_time_in_seconds` — measured effort, not an estimate.
  /// HAR-observed.
  static String exerciseResults(int id) =>
      '/api/v3/public/exercises/$id/results';

  /// Per-question answers given, with `is_correct`. The deepest level, and
  /// the only one that distinguishes a units slip from a misunderstanding.
  /// HAR-observed.
  static String exerciseQuestions(int id) =>
      '/api/v3/public/exercises/$id/questions';
}
