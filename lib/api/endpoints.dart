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
/// Observation is necessary but not sufficient. `topics/{id}/qna_questions`
/// was seen in the same capture and is deliberately unused by sync: it
/// returns an empty array for this account.
///
/// **`/api/v3/send_event` was observed and must never be called.** It is
/// telemetry — a write, not a read. Every other entry here asks StudyGo a
/// question; that one would tell it something, on the account holder's
/// behalf, about activity that did not happen. Observation makes an endpoint
/// *callable* only when calling it is a read. This is the one place that
/// distinction is recorded, so it is not rediscovered by someone noticing an
/// unused observation and helpfully wiring it up.
/// `StudyGoClient` refuses it through [isTelemetry], because a comment did not
/// stop the debug shell: StudyGo's own page requests it, so the observer lists
/// it as one more address to tap, and a tap sent the request.
///
/// These are paths, not URLs. `StudyGoClient.fetch` joins them to the base
/// URL and records the full URL on the resulting `RawResponse`.
class Endpoints {
  /// Private constructor: this is a namespace, not a thing to instantiate.
  Endpoints._();

  /// Whether [uri] is StudyGo's telemetry, which must never be called.
  ///
  /// Asked of the parsed address and not of the typed text, so an encoded
  /// letter or a trailing slash is still the same address.
  static bool isTelemetry(Uri uri) => uri.pathSegments
      .any((segment) => segment.toLowerCase() == 'send_event');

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

  /// Every tutoring lesson on offer for a school year, whether or not
  /// StudyGo recommends it and whether or not anyone has booked it.
  ///
  /// **Observed by the account holder on 2026-09-08**, in StudyGo's own
  /// client, while browsing the lessons a child can sign up for — the same
  /// way every other path in this file was found, and the reason none of them
  /// was guessed. [scheduledLessons] answers "what does StudyGo suggest, and
  /// what is booked"; it has no third list, so the catalogue was simply not
  /// reachable before this.
  ///
  /// **Both filters are required to describe a child, and one field supplies
  /// both.** `get_user_data` reports `formatted_grade` — "1 havo" — which
  /// [ProfileSnapshot.formattedGrade] already keeps, and which splits into
  /// exactly the two values this path takes. Neither is ours to choose.
  ///
  /// Sending only `school_track_name` was the first thing observed and it is
  /// not enough: that call came back with an `available_filters.grade_number`
  /// of `["2", "3"]`, i.e. seven lessons for years this child is not in.
  /// A catalogue filtered to the wrong year is worse than none, because it
  /// looks like an answer.
  ///
  /// `subject_name` was offered in the same `available_filters` and is
  /// deliberately not sent: one call already returns every subject, and
  /// narrowing it would ask for less than what is already in hand.
  static String publicLessons({
    required String schoolTrack,
    required int gradeNumber,
  }) =>
      '/api/v3/tutoring/public/lessons'
      '?school_track_name=$schoolTrack&grade_number=$gradeNumber';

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

  /// One chapter of a school book. Observed 2026-12-22, when the account
  /// holder opened a suggested chapter and then the result of its test.
  ///
  /// Read for one field, `finished_diagnostic_exercise_id`: the chapter's last
  /// finished test. That test is an ordinary exercise which no topic lists, so
  /// this is the only response that leads to [exerciseResults] for it.
  static String chapter(int id) => '/api/v3/public/chapters/$id';

  // ---------------------------------------------------------------------
  // Observed 2026-08-26, not yet used by sync.
  //
  // These came out of a browse session with the endpoint observer running.
  // They are listed because several of them plausibly hold the practice that
  // StudyGo's streak counts and the exercise endpoints never show: word lists,
  // quizzes, live battles. If that practice is reachable, it is reachable
  // through paths like these.
  //
  // Their response shapes are unknown, so nothing parses them yet. They are
  // here to be *probed from the debug shell*, which is how every other
  // endpoint in this file graduated from observed to understood.
  // ---------------------------------------------------------------------

  /// The questions attached to a topic outside an exercise.
  ///
  /// Observed in the 2026-08-25 capture and deliberately not used by sync: it
  /// returns an empty array for this account, which is why the note at the
  /// top of this file names it as the example of "observation is necessary
  /// but not sufficient".
  ///
  /// It is a constant anyway, because the debug shell offers it as a
  /// shortcut and was spelling the path out as a literal — the one way this
  /// catalogue's guarantee can be quietly bypassed. A path the shell can call
  /// belongs here whether sync calls it or not.
  static String topicQnaQuestions(int id) =>
      '/api/v3/public/topics/$id/qna_questions';

  /// Word-list folders. A likely home for the practice exercises never show.
  static const folders = '/api/v3/folders';

  /// Items the account added itself, rather than from a school book.
  ///
  /// Observed as `added_items?item_type`, so the parameter name is known and
  /// its values are not. Sent without it: the unfiltered call should return
  /// at least as much as any filtered one.
  static const addedItems = '/api/v3/get_user_data/added_items';

  /// Items StudyGo considers practiceable, most recently created first.
  static const practiceableItemsCreated = '/api/v3/practiceable_items/created';

  /// The subjects StudyGo suggests. Not progress data, but it names subject
  /// ids, which [subject] needs.
  static const suggestedSubjects = '/api/v3/subjects/suggested_subjects';

  /// One subject in full. Observed for ids 22 and 28.
  static String subject(int id) => '/api/v3/public/subjects/$id';

  /// A user's own recommendations, observed 2026-09-08 alongside
  /// [publicLessons].
  ///
  /// **This was catalogued as deliberately unused, and that was wrong.** The
  /// note claimed it "returns the same `recommended_lessons` array
  /// [scheduledLessons] already carries, minus the bookings". Nothing had
  /// checked, and the store contradicts it: across every sync on record,
  /// `scheduled_lessons` recommended series 7 and 384 and never 51 — while
  /// this endpoint recommends 51. The two also label themselves differently,
  /// `title: null` against `"Op basis van je boeken"`, which reads as a
  /// second basis for recommending rather than a second rendering of one.
  ///
  /// Honest about its limits: the two captures are nine days apart, so this
  /// is evidence that the equivalence was unearned rather than proof the sets
  /// differ. One request to find out is cheap, and the cost of being wrong
  /// the other way is a recommendation the parent never sees.
  ///
  /// The id in the path is the account's own, from `get_user_data`. It is
  /// passed rather than stored so that no URL in this file carries an
  /// identity of its own.
  static String recommendedLessonsFor(int userId) =>
      '/api/v3/tutoring/users/$userId/recommended_lessons';

  /// One quiz the account took. Observed for id 683160.
  ///
  /// The most promising of these: a quiz is practice, it is not an exercise,
  /// and it is exactly the kind of thing the streak counts and this app does
  /// not.
  static String userQuiz(int id) => '/api/v3/user_quizzes/$id';
}
