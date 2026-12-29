/// Layer 4's entire output: the typed vocabulary layers 5 and 6 speak.
///
/// Four decisions shaped every type below, and each is easier to understand
/// once here than six times over.
///
/// **Nothing in this file computes anything.** No streaks, no accuracy, no
/// rollups, not even a `correctCount / questionsTotal` convenience getter.
/// Spec §5.1 makes every metric a *derived view* so that fixing one can be
/// replayed across all history; a metric that lived on an event would instead
/// be frozen into it at parse time, and replaying it would mean reparsing
/// rather than recomputing. The line is worth holding even where crossing it
/// would save two characters at the call site.
///
/// **Every event carries [StudyGoEvent.observedAt]**, and it is not the same
/// thing as when the event happened. See that field.
///
/// **Identity is non-nullable; context is nullable.** A topic always has an
/// id and a title — those are what it *is*. A chapter, a book, a grade, a
/// time estimate are all things StudyGo attaches depending on how the account
/// is set up, and the captured payloads already show three of them arriving
/// null. The asymmetry is deliberate: a field wrongly marked non-null costs a
/// recorded parse failure and a lost event, a field wrongly marked nullable
/// costs a `?.` in Phase 4. Only one of those loses data, so anything
/// contextual is nullable unless a fixture proves otherwise.
///
/// **Constructors are `const` where declaring it costs nothing**, but no
/// instance of any of these types can actually be constructed as a constant:
/// every event carries a [StudyGoEvent.observedAt] and Dart has no const
/// `DateTime`. The declaration still buys the analyzer's guarantee that every
/// field is final and no constructor has a body — an immutability assertion
/// the compiler checks — which is why it is kept everywhere it is free, and
/// dropped in the one place it is not (see [TopicSnapshot]).
///
/// **No identifying data.** `get_user_data` also returns the child's name,
/// username and email; `items_overview` embeds the username in URLs. None of
/// it crosses into this layer, so everything downstream of the parser —
/// metrics, charts, an exported report — is structurally incapable of
/// carrying it, even though the raw snapshot underneath still does. The same
/// reasoning applies within an event to the free text a child typed: see
/// [QuestionOutcome.givenAnswer].
library;

/// Common supertype of everything the parser produces.
///
/// Sealed rather than plain, for one concrete reason. Task 3 has to persist a
/// heterogeneous `List<StudyGoEvent>` and Phase 4 has to fan one out by kind,
/// and against a sealed supertype both become a `switch` the *compiler*
/// checks is exhaustive. Add a seventh event and every fan-out stops
/// compiling until it handles it — the same "fail loudly and specifically"
/// discipline spec §10 asks of the golden tests, applied to the code instead
/// of the data. A plain base class would let a forgotten case fall through to
/// a `default` and silently drop a whole event type from the reports.
///
/// It promises exactly one field, and the restraint is the point. The
/// tempting second one is "when this happened", and it would be a lie:
/// [ExerciseAttempt.finishedAt] is in the past, [PlannedLesson.startTime] is
/// in the future, and [PracticeSuggestion] and [ChapterSuggestion] describe no
/// moment at all. A supertype that flattened those into one `occurredAt` would
/// let a Phase 4 day-bucket put next Tuesday's tutoring slot into last week's
/// practice minutes. Those differences are exactly what makes them separate
/// types; only [observedAt] is genuinely shared.
sealed class StudyGoEvent {
  /// When the snapshot this event came out of was *fetched* — not when the
  /// thing it describes happened.
  ///
  /// The two come apart constantly and the gap is load-bearing. A topic
  /// practised on the 23rd may first be seen on the 25th. If only the 23rd
  /// were recorded, a report generated on the 24th and one generated on the
  /// 26th would disagree about the same day with nothing to say which was
  /// right; with both, "what did we know, and when" is a question the
  /// database can answer. That is also what makes a Task 3 replay checkable:
  /// reparsing an old snapshot must reproduce its original [observedAt], and
  /// an event that only knew about the 23rd could not prove it had.
  ///
  /// Not required to be UTC. It comes from the snapshot's fetch time, and
  /// drift hands `DateTimeColumn` values back in local time while StudyGo's
  /// own timestamps arrive with a `Z`. Beware that `DateTime`'s `==` compares
  /// the timezone *flag* as well as the instant, so a UTC and a local value
  /// for the same moment are not equal to each other or to this event — use
  /// [DateTime.isAtSameMomentAs] when the question is really about the
  /// instant, and do not let a parser apply `.toLocal()` on some paths and
  /// not others.
  final DateTime observedAt;

  const StudyGoEvent({required this.observedAt});
}

/// One completed practice attempt, from
/// `GET /api/v3/public/exercises/{id}/results`.
///
/// The richest thing StudyGo serves and the primary source for every §6
/// metric except the streak. Spec §4 promotes it above `recent_items` for
/// exactly one reason: it is per-attempt and dated, where `recent_items`
/// collapses a topic practised five times into a single `last_touched`.
///
/// [exerciseId] **is not in the response body.** The payload carries
/// `stream_id`, `chapter_id`, `topic_id` and `target_topic_id`, and no `id`
/// of its own at any nesting level — the attempt's identity exists only in
/// the URL that was requested. Task 2 must therefore recover it from the
/// stored endpoint path rather than the JSON. The event carries it because
/// without it an attempt cannot be joined to its [QuestionOutcome]s, which is
/// the join the whole weak-spot metric rests on.
final class ExerciseAttempt extends StudyGoEvent {
  /// From the request path, not the body. See the class doc.
  final int exerciseId;

  /// Null for a chapter test — see [isChapterTest].
  ///
  /// Nullable rather than a stand-in id, so that everything which groups by
  /// topic has to say what it does with a test.
  final int? topicId;

  /// Null whenever [topicId] is.
  final String? topicTitle;

  /// The chapter this attempt was practised under — nullable, and **not** a
  /// stable property of the topic.
  ///
  /// Topic 1620 is chapter 162 "Geodriehoek en passer" here and chapter 17881
  /// "Lijnen en cirkels" in its own [TopicSnapshot], because the two captured
  /// payloads resolve against different editions of the same book (1462, 12e
  /// editie vs 1691, 13e editie). Chapters belong to books, not to topics, so
  /// Phase 4 must never key a topic by chapter id, and a "chapters completed"
  /// metric (spec §6) has to say which edition it means or it will
  /// double-count.
  final int? chapterId;
  final String? chapterTitle;

  final int subjectId;
  final String subjectName;

  /// When the child finished the attempt. Non-nullable, which is the one
  /// place this file prefers a lost event to a degraded one.
  ///
  /// An attempt with no finish time cannot be placed in a day, a week or a
  /// month, and every metric in spec §6 is bucketed. Such a record would not
  /// be a slightly worse [ExerciseAttempt], it would be a different thing —
  /// an attempt in progress. Sync only ever asks for the ids in
  /// `topic.exercises[]`, all of which carry a `finished_at`; the
  /// *in-progress* id StudyGo also exposes (`topic.exercise_id`) is
  /// deliberately not fetched. If one is ever parsed anyway, a recorded
  /// failure naming this field is the right outcome.
  final DateTime finishedAt;

  /// Measured effort in seconds, from `elapsed_time_in_seconds` — 248 for the
  /// sampled 3-question attempt. Spec §6's "Minutes" row was written assuming
  /// this had to be estimated; it does not, and the caveat there is obsolete.
  final int elapsedSeconds;

  final int questionsTotal;
  final int correctCount;
  final int incorrectCount;

  /// StudyGo's own rounding of [correctCount] over [questionsTotal], carried
  /// because it is the number the child was shown — not because it is the
  /// number to compute with. The sampled attempt is 2 of 3 and StudyGo
  /// reports 66, truncated rather than rounded. Phase 4 should derive
  /// accuracy from the counts and use this only when echoing what the child
  /// saw, or the two will disagree by a point and the app will look wrong.
  final int percentage;

  /// The Dutch 1–10 school grade, as text.
  ///
  /// Text rather than a number because it is *localized*: nl-NL writes halves
  /// with a comma ("7,5"), so parsing it to a double would be a locale bet
  /// placed in the wrong layer. The sampled attempt returns "7".
  ///
  /// Nullable because all three grade fields StudyGo sends beside it —
  /// `target_grade`, `localized_target_grade`, `target_grade_reached` — are
  /// null in the captured payload, which is StudyGo saying grades are
  /// optional in this shape.
  final String? localizedGrade;

  /// The grade the child is aiming for, as text, or null when none is set.
  ///
  /// Not in the plan's field table; added because a target is the difference
  /// between "scored a 6" and "wanted a 7 and scored a 6", and the second is
  /// the one a parent would want to see. Sourced from
  /// `localized_target_grade`, which arrives as a number (8.5, observed on a
  /// chapter test 2026-12-22) although [localizedGrade] beside it is text. The
  /// parser writes it the way that sibling reads: "8,5".
  final String? targetGrade;

  /// Whether this was the test of a whole chapter.
  ///
  /// StudyGo sends it in the same shape as any attempt, with `topic_id` null
  /// and the chapter named. Its questions come from several topics.
  bool get isChapterTest => topicId == null;

  const ExerciseAttempt({
    required this.exerciseId,
    required this.topicId,
    required this.topicTitle,
    required this.chapterId,
    required this.chapterTitle,
    required this.subjectId,
    required this.subjectName,
    required this.finishedAt,
    required this.elapsedSeconds,
    required this.questionsTotal,
    required this.correctCount,
    required this.incorrectCount,
    required this.percentage,
    required this.localizedGrade,
    required this.targetGrade,
    required super.observedAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExerciseAttempt &&
          exerciseId == other.exerciseId &&
          topicId == other.topicId &&
          topicTitle == other.topicTitle &&
          chapterId == other.chapterId &&
          chapterTitle == other.chapterTitle &&
          subjectId == other.subjectId &&
          subjectName == other.subjectName &&
          finishedAt == other.finishedAt &&
          elapsedSeconds == other.elapsedSeconds &&
          questionsTotal == other.questionsTotal &&
          correctCount == other.correctCount &&
          incorrectCount == other.incorrectCount &&
          percentage == other.percentage &&
          localizedGrade == other.localizedGrade &&
          targetGrade == other.targetGrade &&
          observedAt == other.observedAt;

  @override
  int get hashCode => Object.hash(
        exerciseId,
        topicId,
        topicTitle,
        chapterId,
        chapterTitle,
        subjectId,
        subjectName,
        finishedAt,
        elapsedSeconds,
        questionsTotal,
        correctCount,
        incorrectCount,
        percentage,
        localizedGrade,
        targetGrade,
        observedAt,
      );

  @override
  String toString() => 'ExerciseAttempt(exercise $exerciseId, '
      '${isChapterTest ? 'test of chapter $chapterId "$chapterTitle"' : 'topic $topicId "$topicTitle"'}, '
      '$subjectName, '
      '$correctCount/$questionsTotal ($percentage%), '
      'grade ${localizedGrade ?? '-'}, ${elapsedSeconds}s, '
      'finished $finishedAt, observed $observedAt)';
}

/// One of the answers StudyGo offered for a question, and whether it was the
/// right one.
///
/// [display] is StudyGo's own rendering, which is HTML: usually a short string
/// like "40", sometimes a `<figure>` wrapping an image. Carried as it arrived
/// rather than flattened here, so a better renderer later needs no reparse —
/// the same reason the store keeps raw bodies.
final class QuestionOption {
  final String display;
  final bool isCorrect;

  const QuestionOption({required this.display, required this.isCorrect});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuestionOption &&
          other.display == display &&
          other.isCorrect == isCorrect;

  @override
  int get hashCode => Object.hash(display, isCorrect);

  /// Redacted, like the answers on [QuestionOutcome]. An option's text is
  /// StudyGo's, not the child's, but a `toString` that printed it would put
  /// exercise content into any log that ever prints an event.
  @override
  String toString() => 'QuestionOption(${isCorrect ? 'correct' : 'wrong'})';
}

/// What the child answered on one question, from
/// `GET /api/v3/public/exercises/{id}/questions`.
///
/// The deepest level of the traversal and the only one that distinguishes a
/// units slip from a misunderstanding: in the sampled attempt the wrong
/// answer was "4mm" where "40" was expected — the child measured correctly
/// and wrote the wrong unit. A weak-spot metric built only on counts would
/// file that beside a genuine gap in understanding, which is exactly the
/// mistake a parent acting on this report would then repeat.
///
/// Like [ExerciseAttempt], [exerciseId] comes from the request path: the
/// questions payload is a bare `{"questions": [...]}` with no exercise
/// identity anywhere inside it.
final class QuestionOutcome extends StudyGoEvent {
  /// From the request path, not the body. See the class doc.
  final int exerciseId;

  final int questionId;

  /// StudyGo's Ruby class name for the question, e.g.
  /// `Question::InYourMind` or `Question::OpenQuestionMultipleAnswers`.
  ///
  /// Kept as free text rather than promoted to an enum. Only two values have
  /// ever been observed, an unknown third is certain to exist, and an enum
  /// would turn "StudyGo added a question type" — a thing that should cost
  /// nothing — into a parse failure and a lost outcome. Phase 4 can match on
  /// the strings it recognises and still count the rest.
  final String questionType;

  /// StudyGo's short label for the question, e.g. "Bereken de afstand ". Not
  /// the question body, which is HTML prose and is not carried at all.
  final String title;

  /// From `given_answers[].is_correct`, which is an **array**. All three
  /// sampled questions hold exactly one entry, including the type whose name
  /// promises several (`OpenQuestionMultipleAnswers`), so the collapse to a
  /// single outcome is safe for everything observed and unproven beyond it.
  /// Task 2 owns the rule for a longer array and should make a >1 case
  /// visible rather than quietly keep the first element.
  final bool wasCorrect;

  /// From the question's own `skipped` flag, which is independent of
  /// [wasCorrect] — a skipped question still reports an `is_correct`. Kept
  /// separate because "got it wrong" and "did not try" are different signals
  /// about a child, and averaging them together is how a tired evening turns
  /// into an apparent weak spot.
  final bool wasSkipped;

  /// What the child actually typed, or null when the question type records no
  /// text — `Question::InYourMind` asks them to draw, and its
  /// `given_answers[0].answer_text` is null with `is_correct` still set.
  ///
  /// This is a child's own writing and the most personal thing the app holds.
  /// It is kept, because it is the only field that separates a units slip
  /// from a misunderstanding and dropping it would make the weak-spot report
  /// advice-shaped but useless. It is never rendered by [toString], for the
  /// same reason `SessionCookies` prints names and not values: `toString` is
  /// what ends up in a log line, a crash report or a pasted bug thread, and
  /// none of those is a place a twelve-year-old's homework should turn up.
  /// Anything that needs the text has to ask for the field by name, which
  /// makes every such use greppable.
  /// One per entry StudyGo recorded, in its order.
  ///
  /// A list rather than a joined string, and that is the whole point.
  /// `Question::MultipleChoiceMultipleAnswers` returns one entry per box
  /// ticked — the type parser v2 exists to score correctly — so joining them
  /// into "4mm, 40" made it impossible for anything downstream to say *which
  /// option* was ticked without unpicking a string it should never have been
  /// given. Layer 6 matched the joined form against a single option and
  /// silently never matched, on precisely the question type where the list of
  /// options is the entire content.
  final List<String> givenAnswers;

  /// The expected answer, from `answers[].answer_display`, or null when there
  /// is no textual answer key — the drawing question's is an `<img>` in a
  /// `<figure>`, so this field can hold HTML and Phase 6 must not assume
  /// plain text.
  ///
  /// Redacted from [toString] alongside [givenAnswer]. It is StudyGo's
  /// content rather than the child's, but a line reading
  /// `expected: 40, given: <redacted>` is an invitation to print the other
  /// half too, and the pair is only meaningful together anyway.
  final String? expectedAnswer;

  /// The question as StudyGo posed it, in the HTML it posed it in.
  ///
  /// v1 and v2 did not carry this at all — "the question body is HTML prose
  /// and is not carried" was the rule until a parent asked to see what was
  /// actually asked, which is a fair thing to want from a screen whose whole
  /// job is explaining a wrong answer.
  ///
  /// Raw rather than flattened to text. Stripping is a display decision and
  /// belongs where it can be improved without reparsing every snapshot on
  /// disk; `plainText` in `format/copy.dart` does it at render time.
  ///
  /// Null when StudyGo sent none, which the screens render as "the question
  /// text was not captured" rather than as an empty line.
  final String? questionBody;

  /// Every answer StudyGo offered, in its order, correct ones included.
  ///
  /// [expectedAnswer] is the first correct one and stays because it is the
  /// cheap question; this is here because "which options were there" is a
  /// different one, and a multiple-choice question with its distractors
  /// removed cannot be understood after the fact.
  final List<QuestionOption> options;

  /// The topic StudyGo names at the question, in its own words, or null where
  /// it names none.
  ///
  /// The only way to tell the topics of a chapter test apart. A title and no
  /// id, so it cannot be joined to [ExerciseAttempt.topicId], and nothing that
  /// counts by topic may count by this.
  final String? topicTitle;

  const QuestionOutcome({
    required this.exerciseId,
    required this.questionId,
    required this.questionType,
    required this.title,
    required this.wasCorrect,
    required this.wasSkipped,
    required this.givenAnswers,
    required this.expectedAnswer,
    required super.observedAt,
    this.questionBody,
    this.options = const [],
    this.topicTitle,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuestionOutcome &&
          exerciseId == other.exerciseId &&
          questionId == other.questionId &&
          questionType == other.questionType &&
          title == other.title &&
          wasCorrect == other.wasCorrect &&
          wasSkipped == other.wasSkipped &&
          _sameValues(givenAnswers, other.givenAnswers) &&
          expectedAnswer == other.expectedAnswer &&
          questionBody == other.questionBody &&
          _sameValues(options, other.options) &&
          topicTitle == other.topicTitle &&
          observedAt == other.observedAt;

  /// Every entry, as one line. What a screen prints when it is showing the
  /// answer rather than matching it; null when nothing textual was recorded,
  /// which a drawing question and a skip both produce.
  String? get givenAnswer =>
      givenAnswers.isEmpty ? null : givenAnswers.join(', ');

  @override
  int get hashCode => Object.hash(
        exerciseId,
        questionId,
        questionType,
        title,
        wasCorrect,
        wasSkipped,
        Object.hashAll(givenAnswers),
        expectedAnswer,
        questionBody,
        // The options' own hashes, so two questions differing only in their
        // distractors are not equal.
        Object.hashAll(options),
        topicTitle,
        observedAt,
      );

  /// Reports whether an answer exists, never what it said.
  ///
  /// The null case is distinguished because "the child typed nothing" and
  /// "the child typed something we are not printing" are different facts, and
  /// the first is a legitimate state for a drawing question rather than a
  /// sign that parsing went wrong.
  static String _redacted(String? answer) =>
      answer == null ? '<none>' : '<redacted>';

  @override
  String toString() => 'QuestionOutcome(exercise $exerciseId, '
      'question $questionId "$title", $questionType, '
      'correct: $wasCorrect, skipped: $wasSkipped, '
      'given: ${_redacted(givenAnswer)}, '
      'expected: ${_redacted(expectedAnswer)}, observed $observedAt)';
}

/// The state of one topic at a moment in time, from
/// `GET /api/v3/public/topics/{id}?source=topic_detail`.
///
/// A snapshot, not an event: it says what was true when fetched, and two of
/// them taken a day apart are what recover a practice session that
/// `recent_items` would have collapsed. That is why [observedAt] matters more
/// here than anywhere else — a [TopicSnapshot] with no fetch time is barely a
/// fact at all.
///
/// This is also the link that closed the data chain (spec §4): nothing else
/// maps a topic id to the [exerciseIds] the results endpoint needs.
final class TopicSnapshot extends StudyGoEvent {
  final int topicId;
  final String title;
  final int subjectId;
  final String subjectName;

  /// The book this topic was resolved against, e.g. "Moderne wiskunde".
  ///
  /// Nullable, and worth treating as a *view* rather than a property: the
  /// captured payload lists three editions of the same book in `books[]` and
  /// names one of them in `book`, while `subject.multiple_methods` elsewhere
  /// confirms an account can have several. The name is carried without its
  /// edition, so it is a label for a human and not a key — see [chapterId]
  /// for what goes wrong when the two are confused.
  final String? bookName;

  /// The chapter this topic sits in *for the currently selected book*.
  ///
  /// Nullable and edition-dependent. The same topic 1620 reports chapter
  /// 17881 "Lijnen en cirkels" here and chapter 162 "Geodriehoek en passer"
  /// in [ExerciseAttempt], because the two captures resolved against the 13e
  /// and 12e editions respectively. Both are correct; neither identifies the
  /// topic.
  final int? chapterId;
  final String? chapterTitle;

  /// When StudyGo last saw this topic practised, or null for one never
  /// practised.
  ///
  /// Nullable on the strength of `items_overview.to_practice`, which returns
  /// topics the child has not started — fetching one of those by id must
  /// produce something, and there is no honest value for this field then.
  final DateTime? lastPracticedAt;

  /// StudyGo's own weak-spot flag (`difficult`), and therefore a second
  /// opinion rather than an input: Phase 4 computes weak spots from
  /// [QuestionOutcome]s, and the interesting case is where the two disagree.
  final bool isDifficult;

  /// StudyGo's estimate of how long the topic takes, in **seconds** — null in
  /// the captured payload even though the same response carries
  /// `streams[0].time_estimate_in_seconds: 159`.
  ///
  /// Not in the plan's field table; added because "not started" (spec §6)
  /// reads very differently for a two-minute topic than a twenty-minute one.
  /// Note the unit: [PracticeSuggestion] gives its estimates in *minutes*,
  /// and the two must never be added together.
  final int? timeEstimateSeconds;

  /// Completed attempts on this topic, in the order StudyGo listed them.
  ///
  /// Order is part of equality because it is StudyGo's own ordering and a
  /// change in it is a change in the answer. Copied defensively by the
  /// constructor, which is why this is the one event type here without a
  /// `const` constructor — see the note there.
  ///
  /// Excludes the *in-progress* attempt StudyGo reports separately as
  /// `topic.exercise_id` (409016547 in the capture, against a completed
  /// 409016402). Only finished attempts belong here, because only they have a
  /// `finished_at` and can become an [ExerciseAttempt].
  final List<int> exerciseIds;

  /// Not `const`, deliberately, and the only one in this file that is not.
  ///
  /// The trade is a defensive copy of [exerciseIds] against a `const`
  /// keyword that no caller could use anyway: every event carries a
  /// [StudyGoEvent.observedAt] and Dart has no const `DateTime`, so no
  /// instance of any of these types can actually be constructed as a
  /// constant. Given that, an unmodifiable list is worth more than the
  /// declaration, and it matches what `SyncReport` already does with its
  /// failures.
  TopicSnapshot({
    required this.topicId,
    required this.title,
    required this.subjectId,
    required this.subjectName,
    required this.bookName,
    required this.chapterId,
    required this.chapterTitle,
    required this.lastPracticedAt,
    required this.isDifficult,
    required this.timeEstimateSeconds,
    required List<int> exerciseIds,
    required super.observedAt,
  }) : exerciseIds = List.unmodifiable(exerciseIds);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TopicSnapshot &&
          topicId == other.topicId &&
          title == other.title &&
          subjectId == other.subjectId &&
          subjectName == other.subjectName &&
          bookName == other.bookName &&
          chapterId == other.chapterId &&
          chapterTitle == other.chapterTitle &&
          lastPracticedAt == other.lastPracticedAt &&
          isDifficult == other.isDifficult &&
          timeEstimateSeconds == other.timeEstimateSeconds &&
          _sameValues(exerciseIds, other.exerciseIds) &&
          observedAt == other.observedAt;

  @override
  int get hashCode => Object.hash(
        topicId,
        title,
        subjectId,
        subjectName,
        bookName,
        chapterId,
        chapterTitle,
        lastPracticedAt,
        isDifficult,
        timeEstimateSeconds,
        Object.hashAll(exerciseIds),
        observedAt,
      );

  @override
  String toString() => 'TopicSnapshot(topic $topicId "$title", '
      '$subjectName${bookName == null ? '' : ' / $bookName'}, '
      'chapter ${chapterId ?? '-'}, '
      'lastPractised ${lastPracticedAt ?? 'never'}, '
      'difficult: $isDifficult, exercises: $exerciseIds, '
      'observed $observedAt)';
}

/// Identity and the streak counter, from `GET /api/v3/get_user_data`.
///
/// The thinnest event here by a wide margin, and deliberately so. That
/// response is also where the child's full name, username, email and a
/// `feedback_url` with all three in its query string live — the exact fields
/// `tool/scrub_fixture.py` exists to strip before a payload may be committed.
/// Four fields cross into this layer and none of them is one of those, so no
/// report, chart or export built on events can leak an identity even by
/// accident.
///
/// [userId] is the exception, and it earns its place: this app tracks one
/// child by design (spec §2), so the id is not needed to tell children apart
/// but *is* the only way to notice that a database has been fed snapshots
/// from two different accounts — a mix-up that would otherwise show up as an
/// inexplicable streak.
final class ProfileSnapshot extends StudyGoEvent {
  final int userId;

  /// Consecutive **weeks** with practice, from `streak.count` — 13 at capture.
  /// Taken from StudyGo rather than computed, because it counts practice this
  /// app cannot see. See `ReportedStreak.weeks` for how the unit was settled.
  final int streakCount;

  /// From `streak.is_active`: whether StudyGo has counted practice in the
  /// current week. False is how a week starts, not a lapse.
  final bool streakActive;

  /// School year and track as StudyGo renders it, e.g. "1 havo". Nullable
  /// because the same response carries `needs_to_fill_education_details`,
  /// which only makes sense if an account can exist without them.
  final String? formattedGrade;

  const ProfileSnapshot({
    required this.userId,
    required this.streakCount,
    required this.streakActive,
    required this.formattedGrade,
    required super.observedAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProfileSnapshot &&
          userId == other.userId &&
          streakCount == other.streakCount &&
          streakActive == other.streakActive &&
          formattedGrade == other.formattedGrade &&
          observedAt == other.observedAt;

  @override
  int get hashCode => Object.hash(
        userId,
        streakCount,
        streakActive,
        formattedGrade,
        observedAt,
      );

  @override
  String toString() => 'ProfileSnapshot(user $userId, '
      'streak $streakCount (active: $streakActive), '
      'grade ${formattedGrade ?? '-'}, observed $observedAt)';
}

/// A tutoring lesson, from `GET /api/v3/tutoring/scheduled_lessons`.
///
/// The only real diary dates the app has: everything else is inferred from
/// activity, and this is StudyGo saying an appointment exists. [isPlanned]
/// carries the distinction the response draws by returning two arrays —
/// `planned_lessons` are booked, `recommended_lessons` are suggestions — and
/// conflating them would put a suggestion on a calendar.
///
/// **This type cannot represent everything the endpoint reports, and says so
/// via [upcomingCount].** StudyGo returns one entry per lesson *series* with
/// a count of upcoming occurrences and only the next start time: the captured
/// series 384 has `upcoming_scheduled_lessons_count: 2` and a single
/// `2026-08-27T16:00:00Z`. The second lesson's time is simply not in the
/// payload. Carrying the count is what keeps that a gap the app knows about
/// rather than one it does not — the Phase 3 constraint the whole parser is
/// built around.
final class PlannedLesson extends StudyGoEvent {
  /// The lesson *series* id (`id` at entry level, 7 for "Planten en dieren"),
  /// shared by every occurrence and by the same series' recommended entry.
  /// Not unique per calendar date — see [scheduledLessonId].
  final int lessonId;

  /// The individual booking's id, from `scheduled_lesson.id` (6362 in the
  /// capture), or null for a recommendation, which has no booking to point
  /// at.
  ///
  /// Not in the plan's field table; added because it is the only
  /// per-occurrence identity StudyGo exposes, and without it two bookings in
  /// the same series are indistinguishable — which would let Task 3's
  /// deduplication silently merge two lessons into one.
  final int? scheduledLessonId;

  /// The series title, e.g. "Planten en dieren".
  ///
  /// Deliberately not `scheduled_lesson.title`, which despite the name holds
  /// a status sentence — "De les Planten en dieren is nog niet begonnen." —
  /// and would put a progress message where a subject belongs.
  final String title;

  /// Not in the plan's field table, which named only the subject's name.
  /// Added because §6 groups by subject and every other event here keys
  /// subjects by id; keying one of them by name instead would make that
  /// grouping lossy for no reason, and "Wiskunde" is a label, not a key.
  final int subjectId;
  final String subjectName;

  /// The *next* occurrence, from `upcoming_scheduled_lesson_start_time`.
  /// Nullable because a series with nothing upcoming has no start time to
  /// give, and because a recommendation need not have been scheduled at all.
  /// In the future, unlike every other timestamp in this file.
  final DateTime? startTime;

  /// True for an entry from `planned_lessons`, false for one from
  /// `recommended_lessons`.
  final bool isPlanned;

  /// How many occurrences StudyGo says are upcoming for this series.
  ///
  /// Greater than 1 means [startTime] describes the first of several and the
  /// rest are not recoverable from this response. See the class doc.
  final int upcomingCount;

  const PlannedLesson({
    required this.lessonId,
    required this.scheduledLessonId,
    required this.title,
    required this.subjectId,
    required this.subjectName,
    required this.startTime,
    required this.isPlanned,
    required this.upcomingCount,
    required super.observedAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlannedLesson &&
          lessonId == other.lessonId &&
          scheduledLessonId == other.scheduledLessonId &&
          title == other.title &&
          subjectId == other.subjectId &&
          subjectName == other.subjectName &&
          startTime == other.startTime &&
          isPlanned == other.isPlanned &&
          upcomingCount == other.upcomingCount &&
          observedAt == other.observedAt;

  @override
  int get hashCode => Object.hash(
        lessonId,
        scheduledLessonId,
        title,
        subjectId,
        subjectName,
        startTime,
        isPlanned,
        upcomingCount,
        observedAt,
      );

  @override
  String toString() => 'PlannedLesson(series $lessonId'
      '${scheduledLessonId == null ? '' : '/booking $scheduledLessonId'}, '
      '"$title", $subjectName, '
      'starts ${startTime ?? 'unscheduled'}, '
      'planned: $isPlanned, upcoming: $upcomingCount, observed $observedAt)';
}

/// A tutoring lesson on offer, from
/// `GET /api/v3/tutoring/public/lessons?school_track_name={track}`.
///
/// **Deliberately not a [PlannedLesson], and the distinction is the point.**
/// That type is this child's diary: `planned_lessons` are his bookings and
/// `recommended_lessons` are what StudyGo pushes at him, and [
/// PlannedLesson.isPlanned] keeps a suggestion off a calendar. This is
/// neither. It is the catalogue — every lesson offered to anyone on his
/// school track, whether or not StudyGo suggests it and whether or not he has
/// booked it. Folding it into [PlannedLesson] would put all seven havo
/// lessons on his calendar, which is the same mistake `isPlanned` exists to
/// prevent, one level larger.
///
/// **[lessonId] is an int here and a String in the payload.** The catalogue
/// returns `"id": "21"` where `scheduled_lessons` returns `"id": 7`, for what
/// is the same lesson-series identity — series 51 appears in both. That was
/// measured, not assumed: pouring a String id through the existing lesson
/// parser yields zero events and one recorded failure, `"id" changed type:
/// expected int, got String`. Coercing here is what lets the two talk about
/// the same lesson; the alternative is two id spaces that look alike and
/// never join.
///
/// The two timestamp spellings do *not* need such care. The catalogue sends
/// `2026-09-08T16:00:00.000+00:00` and `scheduled_lessons` sends
/// `...Z`; both parse to the same UTC instant, checked rather than trusted.
final class AvailableLesson extends StudyGoEvent {
  /// The lesson series id, shared with [PlannedLesson.lessonId].
  final int lessonId;

  final String title;
  final int subjectId;
  final String subjectName;

  /// How long one session runs, from `duration_in_minutes` (50 for every
  /// lesson observed).
  ///
  /// Has no counterpart on [PlannedLesson]: `scheduled_lessons` does not
  /// report it, so a booked lesson's length is knowable only through here.
  final int durationMinutes;

  /// `lesson_type`, `"group"` for every lesson observed.
  ///
  /// Kept as StudyGo's own string rather than an enum: one observed value is
  /// not a closed set, and inventing one would make the first unfamiliar
  /// value a parse failure instead of a fact.
  final String lessonType;

  /// The next occurrence, from `upcoming_scheduled_lesson_start_time`.
  ///
  /// Nullable for the same reason [PlannedLesson.startTime] is: a series with
  /// nothing upcoming has no time to give. Every catalogue entry observed so
  /// far carries one.
  final DateTime? startTime;

  /// How many occurrences StudyGo says are upcoming for this series. Above
  /// one means [startTime] is the first of several and the rest are not in
  /// the payload — the same gap [PlannedLesson.upcomingCount] names.
  final int upcomingCount;

  const AvailableLesson({
    required this.lessonId,
    required this.title,
    required this.subjectId,
    required this.subjectName,
    required this.durationMinutes,
    required this.lessonType,
    required this.startTime,
    required this.upcomingCount,
    required super.observedAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AvailableLesson &&
          lessonId == other.lessonId &&
          title == other.title &&
          subjectId == other.subjectId &&
          subjectName == other.subjectName &&
          durationMinutes == other.durationMinutes &&
          lessonType == other.lessonType &&
          startTime == other.startTime &&
          upcomingCount == other.upcomingCount &&
          observedAt == other.observedAt;

  @override
  int get hashCode => Object.hash(
        lessonId,
        title,
        subjectId,
        subjectName,
        durationMinutes,
        lessonType,
        startTime,
        upcomingCount,
        observedAt,
      );

  @override
  String toString() => 'AvailableLesson(series $lessonId, "$title", '
      '$subjectName, ${durationMinutes}min $lessonType, '
      'starts ${startTime ?? 'unscheduled'}, '
      'upcoming: $upcomingCount, observed $observedAt)';
}

/// Something StudyGo says is still to practise, from
/// `GET /api/v3/items_overview`.
///
/// The source for spec §6's "Not started". Unlike every other type here it
/// describes no moment at all — it is a standing recommendation, true until
/// the child acts on it — which is precisely why [StudyGoEvent] refuses to
/// promise a common "when this happened".
///
/// Only entries StudyGo tags `type: "learning_path"`, because only those carry
/// a `topic_id`. Its other kind names a chapter and is a [ChapterSuggestion].
final class PracticeSuggestion extends StudyGoEvent {
  final int topicId;
  final String title;

  /// Added for the same reason as [PlannedLesson.subjectId]: §6 groups by
  /// subject, and every other event keys subjects by id.
  final int subjectId;
  final String subjectName;

  /// StudyGo's estimate for the whole topic, in **minutes** — note the unit
  /// differs from [TopicSnapshot.timeEstimateSeconds], which is the same kind
  /// of number in seconds.
  ///
  /// Nullable despite being present (10) in the capture, because the
  /// seconds-denominated twin in `topics/{id}` comes back null: StudyGo
  /// evidently has topics it will not estimate, and there is no reason the
  /// overview would be luckier than the detail.
  final int? estimateMinutes;

  /// What is left of [estimateMinutes] given progress already made. Equal to
  /// the estimate (10) for an untouched topic in the capture; a smaller value
  /// is the only signal here that a topic is part-done.
  final int? remainingMinutes;

  const PracticeSuggestion({
    required this.topicId,
    required this.title,
    required this.subjectId,
    required this.subjectName,
    required this.estimateMinutes,
    required this.remainingMinutes,
    required super.observedAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PracticeSuggestion &&
          topicId == other.topicId &&
          title == other.title &&
          subjectId == other.subjectId &&
          subjectName == other.subjectName &&
          estimateMinutes == other.estimateMinutes &&
          remainingMinutes == other.remainingMinutes &&
          observedAt == other.observedAt;

  @override
  int get hashCode => Object.hash(
        topicId,
        title,
        subjectId,
        subjectName,
        estimateMinutes,
        remainingMinutes,
        observedAt,
      );

  @override
  String toString() => 'PracticeSuggestion(topic $topicId "$title", '
      '$subjectName, ${remainingMinutes ?? '?'} of '
      '${estimateMinutes ?? '?'} min remaining, observed $observedAt)';
}

/// One chapter StudyGo suggests practising, from the same `to_practice` list as
/// [PracticeSuggestion].
///
/// `items_overview` began naming chapters on 2026-09-26 and by mid-December
/// named nothing else. A chapter entry has no `topic_id` and no time estimate;
/// what it has instead is how many of the chapter's topics are finished. So it
/// is a type of its own rather than a [PracticeSuggestion] with holes in it.
final class ChapterSuggestion extends StudyGoEvent {
  final int chapterId;
  final String title;
  final int subjectId;
  final String subjectName;

  /// How many of [totalTopics] StudyGo counts as finished. Its own count: a
  /// topic it calls finished need not have an attempt on record here.
  final int? finishedTopics;
  final int? totalTopics;

  const ChapterSuggestion({
    required this.chapterId,
    required this.title,
    required this.subjectId,
    required this.subjectName,
    required this.finishedTopics,
    required this.totalTopics,
    required super.observedAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChapterSuggestion &&
          chapterId == other.chapterId &&
          title == other.title &&
          subjectId == other.subjectId &&
          subjectName == other.subjectName &&
          finishedTopics == other.finishedTopics &&
          totalTopics == other.totalTopics &&
          observedAt == other.observedAt;

  @override
  int get hashCode => Object.hash(
        chapterId,
        title,
        subjectId,
        subjectName,
        finishedTopics,
        totalTopics,
        observedAt,
      );

  @override
  String toString() => 'ChapterSuggestion(chapter $chapterId "$title", '
      '$subjectName, ${finishedTopics ?? '?'} of ${totalTopics ?? '?'} '
      'topics finished, observed $observedAt)';
}

/// Element-wise comparison, so a list field takes part in value equality like
/// every other field instead of comparing by reference.
///
/// Written out rather than imported from `package:flutter/foundation.dart`:
/// layer 4 is the highest layer that can still be pure Dart, and the pure
/// MetricsEngine above it (spec §5) inherits whatever this file depends on.
/// Six lines is a cheap price for keeping that boundary honest.
///
/// Generic because it was written three times before it was written once —
/// for `TopicSnapshot.exerciseIds`, then for a question's given answers, then
/// for its options. Nothing about it was ever int-specific, and the third copy
/// was an instance method, so the fourth list field could not have reused it.
bool _sameValues<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
