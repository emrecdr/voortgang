import 'dart:convert';

import '../api/endpoints.dart';
import 'events.dart';
import 'parse_result.dart';

// Every parser returns a [ParseResult], so nobody can call this file without
// the result's types. Re-exported so callers need one import, not two — the
// same trade `sync_service.dart` makes with `sync_report.dart`.
export 'parse_result.dart';

/// One parser per response shape, and nothing else.
///
/// **Nothing here computes anything and nothing here throws.** Those two
/// sentences are the whole contract. The first belongs to `events.dart`; the
/// second is this file's own, and is what lets Task 3 walk a thousand stored
/// snapshots knowing that a payload StudyGo changed last Tuesday costs one
/// recorded failure rather than an aborted batch.
///
/// ## Where the required/optional line is drawn
///
/// This is the most consequential judgement in the file, so it is drawn once,
/// mechanically, rather than sixty times by feel:
///
/// > **A field is required exactly when the event field it feeds is
/// > non-nullable in `events.dart`.**
///
/// That file already reasoned the question through — "identity is
/// non-nullable; context is nullable", with the asymmetry argued at length —
/// and re-deciding it here would give the two files two answers that could
/// drift. So the correspondence is one-to-one and checkable by reading the two
/// side by side: `ExerciseAttempt.finishedAt` is non-nullable, therefore
/// `exercise.finished_at` is required; `ExerciseAttempt.chapterId` is
/// nullable, therefore `exercise.chapter_id` is optional.
///
/// Three riders, each of which the payloads forced:
///
/// - **A container that says what the response *is* is required**, even though
///   no single event field corresponds to it: `exercise`, `questions`,
///   `to_practice`, `planned_lessons`, `recommended_lessons`, `topic`. If
///   `to_practice` were renamed and this file treated it as optional, the
///   suggestions list would empty itself and the app would report a clean
///   parse. That is precisely the failure this layer exists to prevent, so a
///   missing container is loud.
/// - **A present-but-empty array is not a missing one.** `[]` is StudyGo
///   affirmatively saying "none" — `onboarding_tasks` and this account's
///   `qna_questions` both do it — and yields zero events and zero failures. An
///   *absent* key is unexplained and yields a failure. The distinction is the
///   difference between a quiet week and a rename.
/// - **Optional means "may be absent or null". It never means "may be of any
///   type".** A `formatted_grade` that arrives as a number is a format change
///   whether or not the field was ever required, so it is always a recorded
///   failure. What optionality buys is only the right to be missing.
///
/// The tie-breaker behind all of it, in one line: a field wrongly marked
/// required costs a recorded failure and a lost event; a field wrongly marked
/// optional costs a `?.` in Phase 4. Only one of those loses data.
///
/// ## No coercion, ever
///
/// `"66"` where 66 was expected is a failure, not an `int.parse`; `66.0` is a
/// failure too. A parser that coerced would turn the single most detectable
/// kind of upstream change — a type change — into the single least detectable
/// one, and would do it silently across all history. The whole point of
/// storing raw snapshots (spec §5.1) is that a *fixed* parser can be replayed;
/// that only helps if the breakage was noticed.
///
/// ## Failures never quote a value
///
/// See [ParseFailure]. There is exactly one function in this file that turns a
/// value into text — [_typeName] — and it returns the kind of thing it was and
/// nothing else. That is what makes "no child's answer text ever reaches a log
/// line" a property of the code rather than a rule sixty call sites have to
/// remember.
///
/// ## `recent_items` has no parser, and that is a decision
///
/// It is listed in [deliberatelyUnparsed] rather than merely absent, so Task 3
/// can tell "no parser because we chose not to" from "no parser because we
/// forgot". The reasoning is in the doc on that field.
class Parsers {
  /// Private constructor: this is a namespace, not a thing to instantiate.
  /// Deliberately shaped like `Endpoints`, and with one member per member
  /// there, so "is every endpoint parsed?" is answerable by reading the two
  /// class bodies against each other.
  Parsers._();

  // ------------------------------------------------------------ get_user_data

  /// `GET /api/v3/get_user_data` → exactly one [ProfileSnapshot].
  ///
  /// Reads four fields out of the sixty-odd this response carries, and the
  /// restraint is the feature: the same payload holds the child's full name,
  /// username, email and a `feedback_url` with all three in its query string.
  /// None of them is named here, so nothing downstream of this line can leak
  /// an identity even by accident.
  static ParseResult userData(
    String raw,
    DateTime observedAt, {
    required String endpoint,
  }) {
    final draft = _Draft(endpoint);
    final body = _decode(raw, draft);
    if (body == null) return draft.build();

    final userId = _read<int>(body, 'id', 'id', draft, required: true);
    final formattedGrade = _read<String>(
        body, 'formatted_grade', 'formatted_grade', draft,
        required: false);

    final streak = _read<Map>(body, 'streak', 'streak', draft, required: true);
    // Children are read only when the container was there. Reading them
    // regardless would report three failures where one thing went wrong, and a
    // failure list that inflates is a failure list nobody reads.
    final streakCount = streak == null
        ? null
        : _read<int>(streak, 'count', 'streak.count', draft, required: true);
    final streakActive = streak == null
        ? null
        : _read<bool>(streak, 'is_active', 'streak.is_active', draft,
            required: true);

    if (userId == null || streakCount == null || streakActive == null) {
      return draft.build();
    }

    draft.add(ProfileSnapshot(
      userId: userId,
      streakCount: streakCount,
      streakActive: streakActive,
      formattedGrade: formattedGrade,
      observedAt: observedAt,
    ));
    return draft.build();
  }

  // ----------------------------------------------------------- items_overview

  /// `GET /api/v3/items_overview` → one [PracticeSuggestion] per topic and one
  /// [ChapterSuggestion] per chapter in `to_practice`.
  ///
  /// The rest of the response — `highlight_features`, `onboarding_tasks`,
  /// `empty_state` — is UI furniture, and one of those feature URLs embeds the
  /// username. Only `to_practice` is read.
  static ParseResult itemsOverview(
    String raw,
    DateTime observedAt, {
    required String endpoint,
  }) {
    final draft = _Draft(endpoint);
    final body = _decode(raw, draft);
    if (body == null) return draft.build();

    final entries =
        _read<List>(body, 'to_practice', 'to_practice', draft, required: true);
    if (entries == null) return draft.build();

    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      final path = 'to_practice[$i]';

      final kind = _read<String>(entry, 'type', '$path.type', draft,
          required: true);
      if (kind == null) {
        // Not "a kind we skip" but "an entry we could not read at all" — the
        // failure is already recorded above. Same line SyncService draws
        // between nonTopicItems and unreadableItems.
        continue;
      }
      if (kind != _learningPath && kind != _chapter) {
        // StudyGo offering a kind of work this app does not model. Recording a
        // failure for a perfectly ordinary payload would teach a reader to
        // ignore failures, which costs more than this entry is worth.
        continue;
      }

      final idKey = kind == _chapter ? 'id' : 'topic_id';
      final id = _read<int>(entry, idKey, '$path.$idKey', draft, required: true);
      final title =
          _read<String>(entry, 'title', '$path.title', draft, required: true);
      final subject =
          _read<Map>(entry, 'subject', '$path.subject', draft, required: true);
      final subjectId = subject == null
          ? null
          : _read<int>(subject, 'id', '$path.subject.id', draft, required: true);
      final subjectName = subject == null
          ? null
          : _read<String>(subject, 'name', '$path.subject.name', draft,
              required: true);
      if (id == null ||
          title == null ||
          subjectId == null ||
          subjectName == null) {
        // One unreadable entry costs that entry. Abandoning the page would
        // lose every suggestion beside it, which is more data than the broken
        // record was worth.
        continue;
      }

      if (kind == _chapter) {
        draft.add(ChapterSuggestion(
          chapterId: id,
          title: title,
          subjectId: subjectId,
          subjectName: subjectName,
          finishedTopics: _read<int>(entry, 'finished_topics_count',
              '$path.finished_topics_count', draft,
              required: false),
          totalTopics: _read<int>(entry, 'total_topics_count',
              '$path.total_topics_count', draft,
              required: false),
          observedAt: observedAt,
        ));
        continue;
      }

      final estimateMinutes = _read<int>(entry, 'time_estimate_in_minutes',
          '$path.time_estimate_in_minutes', draft,
          required: false);
      final remainingMinutes = _read<int>(
          entry,
          'remaining_time_estimate_in_minutes',
          '$path.remaining_time_estimate_in_minutes',
          draft,
          required: false);
      draft.add(PracticeSuggestion(
        topicId: id,
        title: title,
        subjectId: subjectId,
        subjectName: subjectName,
        estimateMinutes: estimateMinutes,
        remainingMinutes: remainingMinutes,
        observedAt: observedAt,
      ));
    }
    return draft.build();
  }

  // ---------------------------------------------- tutoring/public/lessons

  /// `GET /api/v3/tutoring/public/lessons?school_track_name=&grade_number=`
  /// → one [AvailableLesson] per entry in `results`.
  ///
  /// The catalogue, which is a different question from the diary
  /// [scheduledLessons] answers: these are the lessons a child *could* sign
  /// up for, whether or not StudyGo suggests them and whether or not anyone
  /// has booked them.
  ///
  /// **`id` arrives as a String here and as an int there**, for the same
  /// lesson-series identity — series 51 appears in both. Measured before this
  /// was written: pouring a String id through [scheduledLessons] yields zero
  /// events and one recorded failure, `"id" changed type: expected int, got
  /// String`. So the coercion below is not defensive tidying, it is the whole
  /// reason this cannot reuse the parser above.
  ///
  /// Coerced with `int.tryParse` rather than read as a String and kept as
  /// one: an id that stayed a String would be a second id space that looks
  /// like the first and never joins it, and the join is the point — it is how
  /// "already booked" is subtracted from "on offer".
  ///
  /// A row whose id does not parse is skipped with a recorded failure rather
  /// than dropped silently, which is what the rest of this file does with a
  /// field it cannot use.
  static ParseResult publicLessons(
    String raw,
    DateTime observedAt, {
    required String endpoint,
  }) {
    final draft = _Draft(endpoint);
    final body = _decode(raw, draft);
    if (body == null) return draft.build();

    final entries = _read<List>(body, 'results', 'results', draft,
        required: true);
    if (entries == null) return draft.build();

    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      final path = 'results[$i]';

      // Read as a String, because that is what it is, then coerced. Reading
      // it as an int would record "changed type" on every single row of a
      // perfectly healthy response.
      final rawId = _read<String>(entry, 'id', '$path.id', draft,
          required: true);
      final lessonId = rawId == null ? null : int.tryParse(rawId);
      if (rawId != null && lessonId == null) {
        draft.fail('$path.id', 'id "$rawId" is not a number');
      }

      final title =
          _read<String>(entry, 'title', '$path.title', draft, required: true);
      final subject = _read<Map>(entry, 'subject', '$path.subject', draft,
          required: true);
      final subjectId = subject == null
          ? null
          : _read<int>(subject, 'id', '$path.subject.id', draft,
              required: true);
      final subjectName = subject == null
          ? null
          : _read<String>(subject, 'name', '$path.subject.name', draft,
              required: true);
      final durationMinutes = _read<int>(
          entry, 'duration_in_minutes', '$path.duration_in_minutes', draft,
          required: true);
      final lessonType = _read<String>(
          entry, 'lesson_type', '$path.lesson_type', draft,
          required: true);
      final upcomingCount = _read<int>(
          entry,
          'upcoming_scheduled_lessons_count',
          '$path.upcoming_scheduled_lessons_count',
          draft,
          required: true);
      // Optional for the same reason it is on a recommendation: a series with
      // nothing upcoming has no time to give. Every catalogue row observed so
      // far carries one, spelled `+00:00` rather than `Z` — both parse to the
      // same instant, checked rather than assumed.
      final startTime = _readDateTime(
          entry,
          'upcoming_scheduled_lesson_start_time',
          '$path.upcoming_scheduled_lesson_start_time',
          draft,
          required: false);

      if (lessonId == null ||
          title == null ||
          subjectId == null ||
          subjectName == null ||
          durationMinutes == null ||
          lessonType == null ||
          upcomingCount == null) {
        continue;
      }

      draft.add(AvailableLesson(
        lessonId: lessonId,
        title: title,
        subjectId: subjectId,
        subjectName: subjectName,
        durationMinutes: durationMinutes,
        lessonType: lessonType,
        startTime: startTime,
        upcomingCount: upcomingCount,
        observedAt: observedAt,
      ));
    }
    return draft.build();
  }

  // ------------------------------------------------- tutoring/scheduled_lessons

  /// `GET /api/v3/tutoring/scheduled_lessons` → one [PlannedLesson] per entry
  /// in *both* arrays.
  ///
  /// `planned_lessons` are booked and `recommended_lessons` are suggestions;
  /// [PlannedLesson.isPlanned] is what keeps a suggestion off a calendar. Both
  /// arrays are required: a series appears in both, so a rename of either one
  /// would empty half the diary while the other half kept working — the most
  /// convincing kind of silent wrongness.
  ///
  /// Bookings are emitted before recommendations regardless of the order
  /// StudyGo listed the two keys in, because a caller rendering the result in
  /// order should show appointments above suggestions.
  static ParseResult scheduledLessons(
    String raw,
    DateTime observedAt, {
    required String endpoint,
  }) {
    final draft = _Draft(endpoint);
    final body = _decode(raw, draft);
    if (body == null) return draft.build();

    for (final (key, isPlanned) in const [
      ('planned_lessons', true),
      ('recommended_lessons', false),
    ]) {
      // One broken array does not cost the other: a diary that lost its
      // recommendations should still show the real appointments.
      _readLessonArray(body, key,
          isPlanned: isPlanned,
          observedAt: observedAt,
          draft: draft,
          required: true);
    }
    return draft.build();
  }

  /// `GET /api/v3/tutoring/users/{id}/recommended_lessons` → one
  /// [PlannedLesson] per entry, all of them recommendations.
  ///
  /// **A second recommender, not a second copy of the first.** This was
  /// catalogued as deliberately unused on the reasoning that it returns what
  /// `scheduled_lessons` already carries. The store says otherwise: across
  /// every sync it holds, `scheduled_lessons` recommended series 7 and 384
  /// and never 51 — while this endpoint recommends 51. The two responses also
  /// label themselves differently, `title: null` against
  /// `"Op basis van je boeken"`, which reads as a different basis rather than
  /// a different rendering of one.
  ///
  /// That is evidence, not proof: the two captures are nine days apart and
  /// nothing has yet fetched both in one run. What it does settle is that the
  /// equivalence claim was unearned, and an endpoint that might carry a
  /// recommendation the other misses is worth one request.
  ///
  /// Entry shape is identical to the arrays above — including `id` as an
  /// **int**, unlike the catalogue's String — so the same reader serves both.
  static ParseResult userRecommendedLessons(
    String raw,
    DateTime observedAt, {
    required String endpoint,
  }) {
    final draft = _Draft(endpoint);
    final body = _decode(raw, draft);
    if (body == null) return draft.build();

    _readLessonArray(body, 'recommended_lessons',
        isPlanned: false,
        observedAt: observedAt,
        draft: draft,
        required: true);
    return draft.build();
  }

  /// Reads one `recommended_lessons`/`planned_lessons` array into [draft].
  ///
  /// Shared because two endpoints return the same entry shape and a second
  /// copy of this loop is a second place for the two to drift apart.
  static void _readLessonArray(
    Map<Object?, Object?> body,
    String key, {
    required bool isPlanned,
    required DateTime observedAt,
    required _Draft draft,
    required bool required,
  }) {
    final entries = _read<List>(body, key, key, draft, required: required);
    if (entries == null) return;

    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      final path = '$key[$i]';

      final lessonId =
          _read<int>(entry, 'id', '$path.id', draft, required: true);
      // The series title, deliberately not `scheduled_lesson.title`, which
      // despite the name holds a status sentence.
      final title =
          _read<String>(entry, 'title', '$path.title', draft, required: true);
      final subject = _read<Map>(entry, 'subject', '$path.subject', draft,
          required: true);
      final subjectId = subject == null
          ? null
          : _read<int>(subject, 'id', '$path.subject.id', draft,
              required: true);
      final subjectName = subject == null
          ? null
          : _read<String>(subject, 'name', '$path.subject.name', draft,
              required: true);
      final upcomingCount = _read<int>(
          entry,
          'upcoming_scheduled_lessons_count',
          '$path.upcoming_scheduled_lessons_count',
          draft,
          required: true);
      final startTime = _readDateTime(
          entry,
          'upcoming_scheduled_lesson_start_time',
          '$path.upcoming_scheduled_lesson_start_time',
          draft,
          required: false);

      // Absent on every recommendation — there is no booking to point at —
      // so optional, and its own id optional within it.
      final booking = _read<Map>(
          entry, 'scheduled_lesson', '$path.scheduled_lesson', draft,
          required: false);
      final scheduledLessonId = booking == null
          ? null
          : _read<int>(booking, 'id', '$path.scheduled_lesson.id', draft,
              required: false);

      if (lessonId == null ||
          title == null ||
          subjectId == null ||
          subjectName == null ||
          upcomingCount == null) {
        continue;
      }

      draft.add(PlannedLesson(
        lessonId: lessonId,
        scheduledLessonId: scheduledLessonId,
        title: title,
        subjectId: subjectId,
        subjectName: subjectName,
        startTime: startTime,
        isPlanned: isPlanned,
        upcomingCount: upcomingCount,
        observedAt: observedAt,
      ));
    }
  }

  // ----------------------------------------------------------- topics/{id}

  /// `GET /api/v3/public/topics/{id}?source=topic_detail` → exactly one
  /// [TopicSnapshot].
  ///
  /// The topic's identity is in the body here, unlike the two exercise shapes,
  /// so [endpoint] is used only to label failures.
  ///
  /// Two fields in this response are read past rather than through, and both
  /// are deliberate. `streams[0].time_estimate_in_seconds` (159 in the
  /// capture) is *not* used to fill in a null `topic.time_estimate_in_seconds`:
  /// StudyGo declined to estimate this topic and borrowing a neighbouring
  /// number would be inventing the answer. And `topic.exercise_id` — the
  /// in-progress attempt — is not added to [TopicSnapshot.exerciseIds]: it has
  /// no `finished_at` and can never become an [ExerciseAttempt], so following
  /// it would spend two requests per topic per sync on a pair of 404s.
  static ParseResult topic(
    String raw,
    DateTime observedAt, {
    required String endpoint,
  }) {
    final draft = _Draft(endpoint);
    final body = _decode(raw, draft);
    if (body == null) return draft.build();

    final node = _read<Map>(body, 'topic', 'topic', draft, required: true);
    if (node == null) return draft.build();

    final topicId = _read<int>(node, 'id', 'topic.id', draft, required: true);
    final title =
        _read<String>(node, 'title', 'topic.title', draft, required: true);

    final subject =
        _read<Map>(node, 'subject', 'topic.subject', draft, required: true);
    final subjectId = subject == null
        ? null
        : _read<int>(subject, 'id', 'topic.subject.id', draft, required: true);
    final subjectName = subject == null
        ? null
        : _read<String>(subject, 'name', 'topic.subject.name', draft,
            required: true);

    // A label for a human, not a key: the same response lists three editions
    // of this book and names one of them here. The edition is dropped on
    // purpose — see TopicSnapshot.bookName.
    final book = _read<Map>(node, 'book', 'topic.book', draft, required: false);
    final bookName = book == null
        ? null
        : _read<String>(book, 'name', 'topic.book.name', draft, required: false);

    final chapter =
        _read<Map>(node, 'chapter', 'topic.chapter', draft, required: false);
    final chapterId = chapter == null
        ? null
        : _read<int>(chapter, 'id', 'topic.chapter.id', draft, required: false);
    final chapterTitle = chapter == null
        ? null
        : _read<String>(chapter, 'title', 'topic.chapter.title', draft,
            required: false);

    final lastPracticedAt = _readDateTime(
        node, 'last_practiced_at', 'topic.last_practiced_at', draft,
        required: false);
    final isDifficult =
        _read<bool>(node, 'difficult', 'topic.difficult', draft, required: true);
    final timeEstimateSeconds = _read<int>(
        node, 'time_estimate_in_seconds', 'topic.time_estimate_in_seconds',
        draft,
        required: false);

    // Optional as a whole — a topic the child has never started has none, and
    // it must still produce a snapshot, which is what makes
    // [TopicSnapshot.lastPracticedAt] nullable. Required *per entry*, because
    // an exercise id we cannot read is an attempt we will never fetch.
    final exercises =
        _read<List>(node, 'exercises', 'topic.exercises', draft, required: false);
    final exerciseIds = <int>[];
    if (exercises != null) {
      for (var i = 0; i < exercises.length; i++) {
        final id = _read<int>(
            exercises[i], 'id', 'topic.exercises[$i].id', draft,
            required: true);
        if (id != null) exerciseIds.add(id);
      }
    }

    if (topicId == null ||
        title == null ||
        subjectId == null ||
        subjectName == null ||
        isDifficult == null) {
      return draft.build();
    }

    draft.add(TopicSnapshot(
      topicId: topicId,
      title: title,
      subjectId: subjectId,
      subjectName: subjectName,
      bookName: bookName,
      chapterId: chapterId,
      chapterTitle: chapterTitle,
      lastPracticedAt: lastPracticedAt,
      isDifficult: isDifficult,
      timeEstimateSeconds: timeEstimateSeconds,
      exerciseIds: exerciseIds,
      observedAt: observedAt,
    ));
    return draft.build();
  }

  // ------------------------------------------------- exercises/{id}/results

  /// `GET /api/v3/public/exercises/{id}/results` → exactly one
  /// [ExerciseAttempt].
  ///
  /// **[endpoint] is load-bearing here, not decoration.** The payload carries
  /// `stream_id`, `chapter_id`, `topic_id` and `target_topic_id` and no `id`
  /// of its own at any nesting level: the attempt's identity exists only in
  /// the URL that was requested. Without it an attempt cannot be joined to its
  /// [QuestionOutcome]s, which is the join the whole weak-spot metric rests
  /// on, so a path this parser cannot read an id out of is a failure and not a
  /// degraded event.
  static ParseResult exerciseResults(
    String raw,
    DateTime observedAt, {
    required String endpoint,
  }) {
    final draft = _Draft(endpoint);
    final body = _decode(raw, draft);
    if (body == null) return draft.build();

    final exerciseId = _exerciseIdFrom(endpoint, draft);
    if (exerciseId == null) return draft.build();

    final node =
        _read<Map>(body, 'exercise', 'exercise', draft, required: true);
    if (node == null) return draft.build();

    // Flat here, nested under `chapter` in `topics/{id}`, and edition-
    // dependent in both: this attempt reports chapter 162 where the topic's
    // own snapshot reports 17881. Both are correct and neither identifies the
    // topic — see ExerciseAttempt.chapterId.
    final chapterId = _read<int>(
        node, 'chapter_id', 'exercise.chapter_id', draft,
        required: false);
    final chapterTitle = _read<String>(
        node, 'chapter_title', 'exercise.chapter_title', draft,
        required: false);

    // A chapter test: StudyGo says there is no topic and names the chapter.
    // Only an explicit null means that. A key that is gone is a rename, and
    // reading it as a test would file every attempt under no topic at all.
    final isChapterTest = node.containsKey('topic_id') &&
        node['topic_id'] == null &&
        chapterId != null;
    final topicId = isChapterTest
        ? null
        : _read<int>(node, 'topic_id', 'exercise.topic_id', draft,
            required: true);
    final topicTitle = isChapterTest
        ? null
        : _read<String>(node, 'topic_title', 'exercise.topic_title', draft,
            required: true);

    final subject =
        _read<Map>(node, 'subject', 'exercise.subject', draft, required: true);
    final subjectId = subject == null
        ? null
        : _read<int>(subject, 'id', 'exercise.subject.id', draft,
            required: true);
    final subjectName = subject == null
        ? null
        : _read<String>(subject, 'name', 'exercise.subject.name', draft,
            required: true);

    // The one place this layer prefers a lost event to a degraded one. An
    // attempt with no finish time cannot be placed in a day, a week or a
    // month, and every metric in spec §6 is bucketed — such a record would be
    // an attempt *in progress*, which is a different thing.
    final finishedAt = _readDateTime(
        node, 'finished_at', 'exercise.finished_at', draft,
        required: true);

    // Measured effort, not an estimate. Spec §6's "Minutes" caveat is obsolete
    // because of this field.
    final elapsedSeconds = _read<int>(
        node, 'elapsed_time_in_seconds', 'exercise.elapsed_time_in_seconds',
        draft,
        required: true);

    final questionsTotal = _read<int>(
        node, 'questions_total_count', 'exercise.questions_total_count', draft,
        required: true);
    final correctCount = _read<int>(
        node, 'correct_answers_count', 'exercise.correct_answers_count', draft,
        required: true);
    final incorrectCount = _read<int>(node, 'incorrect_answers_count',
        'exercise.incorrect_answers_count', draft,
        required: true);
    // StudyGo's own rounding, carried because it is what the child was shown.
    // Phase 4 derives accuracy from the counts instead; 2 of 3 is reported
    // here as 66, truncated rather than rounded.
    final percentage = _read<int>(node, 'correct_answers_percentage',
        'exercise.correct_answers_percentage', draft,
        required: true);

    // Localized text, never a number: nl-NL writes halves with a comma, so
    // parsing "7,5" to a double would be a locale bet placed in the wrong
    // layer.
    final localizedGrade = _read<String>(
        node, 'localized_grade', 'exercise.localized_grade', draft,
        required: false);
    final targetGrade = _readTargetGrade(node, draft);

    if (!isChapterTest && (topicId == null || topicTitle == null) ||
        subjectId == null ||
        subjectName == null ||
        finishedAt == null ||
        elapsedSeconds == null ||
        questionsTotal == null ||
        correctCount == null ||
        incorrectCount == null ||
        percentage == null) {
      return draft.build();
    }

    draft.add(ExerciseAttempt(
      exerciseId: exerciseId,
      topicId: topicId,
      topicTitle: topicTitle,
      chapterId: chapterId,
      chapterTitle: chapterTitle,
      subjectId: subjectId,
      subjectName: subjectName,
      finishedAt: finishedAt,
      elapsedSeconds: elapsedSeconds,
      questionsTotal: questionsTotal,
      correctCount: correctCount,
      incorrectCount: incorrectCount,
      percentage: percentage,
      localizedGrade: localizedGrade,
      targetGrade: targetGrade,
      observedAt: observedAt,
    ));
    return draft.build();
  }

  /// `localized_target_grade` as text, whether StudyGo sent text or a number.
  ///
  /// A number is written with a comma because the grade beside it is: this app
  /// asks for nl-NL (`StudyGoClient.clientHeaders`), and "9,2" next to "8.5"
  /// would be one pair in two notations.
  static String? _readTargetGrade(Map node, _Draft draft) {
    const key = 'localized_target_grade';
    if (node[key] case final num grade) {
      return (grade == grade.truncate() ? '${grade.truncate()}' : '$grade')
          .replaceAll('.', ',');
    }
    return _read<String>(node, key, 'exercise.$key', draft, required: false);
  }

  // ----------------------------------------------- exercises/{id}/questions

  /// `GET /api/v3/public/exercises/{id}/questions` → one [QuestionOutcome] per
  /// entry in `questions`.
  ///
  /// The deepest level of the traversal, and the only one that separates a
  /// units slip from a misunderstanding — "4mm" given where "40" was expected
  /// is a child who measured correctly and wrote the wrong unit. That is also
  /// why this is the parser whose failure messages matter most: the payload it
  /// reads is a child's own handwriting, and a reason string that quoted it
  /// would undo the redaction [QuestionOutcome.toString] performs. See
  /// [ParseFailure].
  ///
  /// Like `exercises/{id}/results`, the body is a bare `{"questions": [...]}`
  /// with no exercise identity anywhere inside it, so [endpoint] supplies it.
  static ParseResult exerciseQuestions(
    String raw,
    DateTime observedAt, {
    required String endpoint,
  }) {
    final draft = _Draft(endpoint);
    final body = _decode(raw, draft);
    if (body == null) return draft.build();

    final exerciseId = _exerciseIdFrom(endpoint, draft);
    if (exerciseId == null) return draft.build();

    final questions =
        _read<List>(body, 'questions', 'questions', draft, required: true);
    if (questions == null) return draft.build();

    for (var i = 0; i < questions.length; i++) {
      final question = questions[i];
      final path = 'questions[$i]';

      final questionId =
          _read<int>(question, 'id', '$path.id', draft, required: true);
      // Free text, not an enum. Only two values have ever been observed and an
      // unknown third is certain to exist; an enum would turn "StudyGo added a
      // question type" into a lost outcome.
      final questionType =
          _read<String>(question, 'type', '$path.type', draft, required: true);
      final title = _read<String>(question, 'title', '$path.title', draft,
          required: true);
      // Independent of correctness: a skipped question still reports an
      // `is_correct`. "Got it wrong" and "did not try" are different signals
      // about a child.
      final wasSkipped = _read<bool>(
          question, 'skipped', '$path.skipped', draft,
          required: true);

      final given = _read<List>(
          question, 'given_answers', '$path.given_answers', draft,
          required: true);

      bool? wasCorrect;
      var givenAnswers = const <String>[];
      if (given != null) {
        if (given.isEmpty) {
          // Not the benign empty array: `wasCorrect` is non-nullable and there
          // is nothing here to fill it with, so this question has no outcome
          // at all.
          draft.fail('$path.given_answers',
              'no given answer recorded, so there is no outcome to report');
        } else {
          // Several entries is normal, not a shape nobody has seen. The
          // seven captured fixtures happened to contain only single-answer
          // questions, so v1 recorded a failure here; a live corpus of 118
          // questions showed `Question::MultipleChoiceMultipleAnswers` —
          // tick-all-that-apply — returning one entry per box ticked.
          //
          // **Correct means every entry is correct.** Reading only the first
          // scored a real question of his as right when he had ticked one
          // right box and one wrong one: `[true, false]`. Partial credit
          // would be a kinder rule and a less true one, and this layer does
          // not get to invent scoring StudyGo did not apply.
          final flags = <bool>[];
          for (var g = 0; g < given.length; g++) {
            final flag = _read<bool>(given[g], 'is_correct',
                '$path.given_answers[$g].is_correct', draft,
                required: true);
            if (flag != null) flags.add(flag);
          }
          if (flags.length == given.length) {
            wasCorrect = flags.every((correct) => correct);
          }

          // Every entry's text, joined. Null for a drawing question, which
          // asks the child to draw rather than type and still reports an
          // `is_correct`. Joined rather than truncated to the first because
          // the whole point of keeping it is telling a units slip from a
          // misunderstanding, and half of a tick-all-that-apply answer tells
          // neither. It never reaches a screen or a file regardless.
          final texts = <String>[];
          for (var g = 0; g < given.length; g++) {
            final text = _read<String>(given[g], 'answer_text',
                '$path.given_answers[$g].answer_text', draft,
                required: false);
            if (text != null) texts.add(text);
          }
          givenAnswers = texts;
        }
      }

      final expectedAnswer =
          _expectedAnswer(question, path, draft);

      // Optional, both of them. A question whose body or answer list StudyGo
      // omitted is still a scored outcome, and failing the whole question over
      // presentation would lose the count as well as the prose.
      final questionBody = _read<String>(
          question, 'question', '$path.question', draft,
          required: false);
      final options = _options(question, path, draft);
      final topicTitle = _read<String>(
          question, 'topic_title', '$path.topic_title', draft,
          required: false);

      if (questionId == null ||
          questionType == null ||
          title == null ||
          wasSkipped == null ||
          wasCorrect == null) {
        continue;
      }

      draft.add(QuestionOutcome(
        exerciseId: exerciseId,
        questionId: questionId,
        questionType: questionType,
        title: title,
        wasCorrect: wasCorrect,
        wasSkipped: wasSkipped,
        givenAnswers: givenAnswers,
        expectedAnswer: expectedAnswer,
        questionBody: questionBody,
        options: options,
        topicTitle: topicTitle,
        observedAt: observedAt,
      ));
    }
    return draft.build();
  }

  /// Every answer StudyGo offered, in its order.
  ///
  /// Separate from [_expectedAnswer], which answers the cheaper question of
  /// which one was right. An option whose `answer_display` is missing is
  /// skipped rather than recorded as an empty choice: a blank line among the
  /// alternatives reads as an option the child could have picked.
  static List<QuestionOption> _options(
    Object? question,
    String path,
    _Draft draft,
  ) {
    final answers = _read<List>(
        question, 'answers', '$path.answers', draft,
        required: false);
    if (answers == null) return const [];

    final out = <QuestionOption>[];
    for (var i = 0; i < answers.length; i++) {
      final display = _read<String>(answers[i], 'answer_display',
          '$path.answers[$i].answer_display', draft,
          required: false);
      if (display == null) continue;
      final isCorrect = _read<bool>(answers[i], 'is_correct',
              '$path.answers[$i].is_correct', draft,
              required: false) ??
          false;
      out.add(QuestionOption(display: display, isCorrect: isCorrect));
    }
    return out;
  }

  /// The answer key StudyGo marked correct, or null when there is no textual
  /// one.
  ///
  /// `answers[]` can hold several and each carries its own `is_correct`; the
  /// correct one is the only useful half of the "given vs expected" pair, so
  /// it is preferred over position. Falling back to the first entry rather
  /// than to null when none is marked correct, because a key StudyGo forgot to
  /// flag is still closer to the truth than no key at all — and the field is
  /// optional either way, so nothing is lost if it turns out to be neither.
  ///
  /// May hold HTML: the drawing question's answer is an `<img>` in a
  /// `<figure>`, so Phase 6 must not assume plain text.
  static String? _expectedAnswer(Object? question, String path, _Draft draft) {
    final answers =
        _read<List>(question, 'answers', '$path.answers', draft, required: false);
    if (answers == null || answers.isEmpty) return null;

    var chosen = 0;
    for (var i = 0; i < answers.length; i++) {
      final answer = answers[i];
      if (answer is Map && answer['is_correct'] == true) {
        chosen = i;
        break;
      }
    }
    return _read<String>(answers[chosen], 'answer_display',
        '$path.answers[$chosen].answer_display', draft,
        required: false);
  }

  // ------------------------------------------------------------- dispatch

  /// Every parser in this file, for callers that need to do something to all
  /// of them — a totality test, or Task 3 walking a mixed batch.
  static const List<SnapshotParser> all = [
    userData,
    itemsOverview,
    scheduledLessons,
    topic,
    exerciseResults,
    exerciseQuestions,
  ];

  /// The parser for a request path or absolute URL, or null if there is none.
  ///
  /// Accepts either form because `Endpoints` deals in paths while
  /// `SnapshotStore` files everything under the absolute URL
  /// `RawResponse.endpoint` carried, and a lookup that handled only one of
  /// them would turn every stored snapshot into a miss. Neither form can carry
  /// a credential: StudyGo authenticates by header.
  ///
  /// A null answer means one of two very different things, and
  /// [isDeliberatelyUnparsed] is how to tell them apart.
  static SnapshotParser? parserFor(String endpoint) {
    for (final (pattern, parser) in _routes) {
      if (pattern.hasMatch(endpoint)) return parser;
    }
    return null;
  }

  /// Endpoints that are fetched and stored but deliberately not turned into
  /// events.
  ///
  /// **`recent_items` is the only member, and here is why.** It looked like a
  /// seventh event type: it carries a `last_touched` timestamp for every topic
  /// on the page, which reads like evidence of practice. The fixtures say
  /// otherwise. For topic 1620 — the one topic both captures cover —
  /// `recent_items.last_touched` is 2026-08-23T16:06:03Z while
  /// `topics/1620.last_practiced_at` is 2026-08-23T15:59:20Z, the same instant
  /// the attempt's `finished_at` reports. The two are 403 seconds apart, so
  /// `last_touched` is not `last_practiced_at`: it is *interaction*, and it
  /// keeps moving after the practice stops.
  ///
  /// That settles it three ways. Feeding an interaction timestamp to a Phase 4
  /// practice metric would count a day the child only looked, which is exactly
  /// the kind of quiet wrongness this layer exists to prevent. It would also
  /// create a second, disagreeing source of truth for the same day's practice,
  /// with no rule for reconciling the two. And `SyncService` already uses the
  /// field for the one thing it is honestly good at — a cheap "has anything
  /// happened here" change detector — which needs no event to work.
  ///
  /// `events.dart` is a sealed hierarchy whose whole point is that a seventh
  /// event breaks every exhaustive switch until it is handled. That cost is
  /// worth paying for a seventh *kind of thing*. `recent_items` is a
  /// lower-fidelity view of a thing already modelled, which spec §4 had
  /// already ruled on: it "collapses a topic practised five times into a
  /// single `last_touched`".
  ///
  /// Revisit if a capture ever shows `last_touched` agreeing with
  /// `last_practiced_at`, or if the pagination parameter is observed and the
  /// feed becomes the only way to see topics the traversal never reaches.
  ///
  /// A chapter ([Endpoints.chapter]) is left alone too, for a simpler reason:
  /// sync reads which exercise its last test was, and it says nothing else
  /// about practice. Its path carries an id, so only [isDeliberatelyUnparsed]
  /// can name it.
  static const Set<String> deliberatelyUnparsed = {Endpoints.recentItems};

  /// Whether [parserFor] returning null is a decision rather than a gap.
  ///
  /// Task 3 needs this to avoid recording "we chose not to parse this" as a
  /// parse failure — which would put a permanent, meaningless entry on the
  /// debug screen every single sync and teach its reader that failures are
  /// noise.
  static bool isDeliberatelyUnparsed(String endpoint) =>
      _recentItemsPath.hasMatch(endpoint) || _chapterPath.hasMatch(endpoint);

  /// The two kinds of `to_practice` entry this app reads. Only a
  /// `learning_path` carries a `topic_id`; a `chapter` has its own `id`.
  static const String _learningPath = 'learning_path';
  static const String _chapter = 'chapter';

  /// Matched in order, though the patterns are mutually exclusive. Each is
  /// anchored on a query string or end-of-input so that a longer path which
  /// merely starts the same cannot match.
  static final List<(RegExp, SnapshotParser)> _routes = [
    (RegExp(r'/api/v3/get_user_data(?:\?|$)'), userData),
    (RegExp(r'/api/v3/items_overview(?:\?|$)'), itemsOverview),
    (RegExp(r'/api/v3/tutoring/scheduled_lessons(?:\?|$)'), scheduledLessons),
    // Before the topics route and anchored on `?` because this path always
    // carries filters — an unfiltered call is not one this app makes.
    (RegExp(r'/api/v3/tutoring/public/lessons(?:\?|$)'), publicLessons),
    (
      RegExp(r'/api/v3/tutoring/users/\d+/recommended_lessons(?:\?|$)'),
      userRecommendedLessons
    ),
    (RegExp(r'/api/v3/public/topics/\d+(?:\?|$)'), topic),
    (RegExp(r'/api/v3/public/exercises/\d+/results(?:\?|$)'), exerciseResults),
    (
      RegExp(r'/api/v3/public/exercises/\d+/questions(?:\?|$)'),
      exerciseQuestions
    ),
  ];

  static final RegExp _recentItemsPath =
      RegExp(r'/api/v3/recent_items(?:\?|$)');

  static final RegExp _chapterPath =
      RegExp(r'/api/v3/public/chapters/\d+(?:\?|$)');
}

/// The shape every parser in [Parsers] shares.
///
/// The plan's Task 2 specifies `(String raw, DateTime observedAt)`, and that
/// signature cannot be implemented: the plan's own Task 1 table requires
/// `ExerciseAttempt.exerciseId` and `QuestionOutcome.exerciseId`, and neither
/// payload contains an exercise id at any nesting level — the attempt's
/// identity exists only in the URL that was requested. [endpoint] is the
/// smallest addition that closes that gap, and it is added to all six rather
/// than to the two that strictly need it for two further reasons: every
/// [ParseFailure] has to name the endpoint it came from, which the plan also
/// requires, and a uniform signature lets Task 3 hold a dispatch table instead
/// of a switch with per-case argument plumbing.
typedef SnapshotParser = ParseResult Function(
  String raw,
  DateTime observedAt, {
  required String endpoint,
});

/// Mutable accumulator behind the immutable [ParseResult], mirroring what
/// `_ReportDraft` does for `SyncReport`. Private and never returned, so a
/// result a caller holds cannot be edited after the fact.
class _Draft {
  final String endpoint;
  final List<StudyGoEvent> events = [];
  final List<ParseFailure> failures = [];

  _Draft(this.endpoint);

  void add(StudyGoEvent event) => events.add(event);

  void fail(String path, String reason) => failures.add(ParseFailure(
        endpoint: endpoint,
        path: path,
        reason: reason,
      ));

  ParseResult build() => ParseResult(events: events, failures: failures);
}

/// The sentinel [ParseFailure.path] for the payload as a whole.
const String _bodyPath = '(body)';

/// The sentinel [ParseFailure.path] for the request path — used only where an
/// identity that exists nowhere else could not be recovered from it.
const String _endpointPath = '(endpoint)';

/// Decodes a body to a top-level JSON object, or records why it could not.
///
/// **The `FormatException`'s message is discarded, deliberately.** `jsonDecode`
/// embeds an excerpt of its input in the exception it throws, so copying that
/// message into a failure would put whatever StudyGo returned into a debug
/// screen and a log line — a maintenance page, a login form, or, for a
/// truncated `questions` body, the answers it was truncated in the middle of.
/// The character offset it also carries would be worth having; it is not worth
/// having at that price, and the raw snapshot is still on disk for anyone who
/// needs to look.
///
/// A top-level value that is not an object is reported rather than tolerated:
/// all six shapes this file reads are objects, so an array, a bare number or a
/// literal `null` is a change worth hearing about and not a payload to grope
/// around inside.
Map<Object?, Object?>? _decode(String raw, _Draft draft) {
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    draft.fail(_bodyPath, 'the response body is not JSON');
    return null;
  }
  if (decoded is! Map<Object?, Object?>) {
    draft.fail(_bodyPath,
        'expected an object at the top level, got ${_typeName(decoded)}');
    return null;
  }
  return decoded;
}

/// Recovers the exercise id from the request path.
///
/// Works on a path or an absolute URL, since the store files snapshots under
/// the latter. A failure here is the right outcome rather than an event with a
/// guessed id: `exerciseId` is the join between an attempt and its questions,
/// and a wrong one would silently attach a child's answers to the wrong
/// attempt.
int? _exerciseIdFrom(String endpoint, _Draft draft) {
  final match = _exerciseInPath.firstMatch(endpoint);
  final id = match == null ? null : int.tryParse(match.group(1)!);
  if (id == null) {
    draft.fail(
        _endpointPath,
        'no exercise id in the request path, and the payload carries none '
            'at any nesting level');
  }
  return id;
}

final RegExp _exerciseInPath = RegExp(r'/exercises/(\d+)/');

/// Reads one field, recording a failure when it is not what it should be.
///
/// The single primitive every parser above is built from, so that "how does
/// this file treat a missing field?" has one answer rather than sixty. Three
/// outcomes are distinguished on purpose, because they need three different
/// fixes:
///
/// - **absent** — the key is gone. Almost always a rename upstream, and the
///   only case [required] silences, because that is what optional *means*.
/// - **present and null** — StudyGo sent the field and said it had no value.
///   For a required field that is a real change of contract, and telling it
///   apart from a rename is the difference between "find the new name" and
///   "ask why it is empty".
/// - **present and of the wrong type** — always a failure, [required] or not.
///   Optionality buys a field the right to be missing, never the right to be
///   anything.
///
/// [path] is passed rather than derived so that failures read as the JSON path
/// a person would type into the stored snapshot to see the problem —
/// `questions[1].given_answers` and not `given_answers`.
T? _read<T>(
  Object? source,
  String key,
  String path,
  _Draft draft, {
  required bool required,
}) {
  if (source is! Map) {
    if (required) {
      draft.fail(path,
          'cannot read "$key": expected an object, got ${_typeName(source)}');
    }
    return null;
  }

  final present = source.containsKey(key);
  final value = present ? source[key] : null;

  if (value == null) {
    if (required) {
      draft.fail(
          path,
          present
              ? 'required field "$key" is null; expected ${_nameOf<T>()}'
              : 'required field "$key" is missing');
    }
    return null;
  }

  if (value is T) return value;

  draft.fail(path,
      '"$key" changed type: expected ${_nameOf<T>()}, got ${_typeName(value)}');
  return null;
}

/// Reads an ISO-8601 timestamp, recording a failure when the text is not one.
///
/// Never applies `toLocal()`, on any path. `DateTime`'s `==` compares the
/// timezone flag as well as the instant, so a parser that normalised some
/// timestamps and not others would make Task 3's replay check — reparsing an
/// old snapshot must reproduce its original values — depend on where the
/// machine happened to be.
///
/// One known limitation, recorded rather than guarded: every timestamp
/// StudyGo has been observed sending ends in `Z`, and `DateTime.tryParse`
/// treats one that does not as *local*. If a capture ever shows a bare
/// `2026-08-23T15:59:20`, this function is where a timezone-less timestamp
/// should start being reported, because reading it as local would shift a
/// finish time by hours and possibly across a day boundary — and every metric
/// in spec §6 is bucketed by day.
DateTime? _readDateTime(
  Object? source,
  String key,
  String path,
  _Draft draft, {
  required bool required,
}) {
  final text = _read<String>(source, key, path, draft, required: required);
  if (text == null) return null;

  final parsed = DateTime.tryParse(text);
  if (parsed == null) {
    // The text is StudyGo's rather than the child's, but the rule that a
    // failure never echoes a value has exactly one formatter and no
    // exceptions — the moment it gains one, it stops being checkable.
    draft.fail(path, '"$key" is not an ISO-8601 timestamp');
    return null;
  }
  return parsed;
}

/// What kind of thing a value was, and **never what it said**.
///
/// The one function in this file that turns a payload value into text, which
/// is what makes "no failure message ever quotes a child's answer" a property
/// of the code rather than a rule every call site has to remember. If a second
/// such function is ever added, that guarantee is gone.
String _typeName(Object? value) => switch (value) {
      null => 'null',
      Map() => 'an object',
      List() => 'an array',
      String() => 'String',
      int() => 'int',
      double() => 'double',
      bool() => 'bool',
      _ => 'a value of an unexpected kind',
    };

/// The name of a type a parser asked for, for the other half of "expected X,
/// got Y". Spelled to match [_typeName] so the two halves read as a pair.
String _nameOf<T>() {
  if (T == int) return 'int';
  if (T == String) return 'String';
  if (T == bool) return 'bool';
  if (T == List) return 'an array';
  if (T == Map) return 'an object';
  return '$T';
}
