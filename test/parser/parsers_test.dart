import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/parser/events.dart';
import 'package:voortgang/parser/parsers.dart';

import '../support/captured.dart' show capturedTopicTitle;

/// Parser tests, driven by the seven real captures in `test/fixtures/`.
///
/// The happy paths assert exact values a human can check against spec §4 — if
/// a number here stops matching a fixture, one of the two is wrong and it
/// matters which. The unhappy paths matter more, and outnumber them
/// deliberately: this layer's job is to make an upstream format change fail
/// *loudly and specifically*, and a parser that quietly returned zero events
/// would empty a chart with no way to tell that from a quiet week.
///
/// Every fixture is mutated in memory and never on disk. Nothing here touches
/// the network.
void main() {
  // ---------------------------------------------------------------- helpers

  String fixture(String name) =>
      File('test/fixtures/$name').readAsStringSync();

  /// A fetch time distinct from every timestamp inside the fixtures, so a
  /// test that confused `observedAt` with a payload date could not pass.
  final observedAt = DateTime.utc(2026, 8, 25, 12);

  const sampledExercise = 409016402;
  final resultsEndpoint = Endpoints.exerciseResults(sampledExercise);
  final questionsEndpoint = Endpoints.exerciseQuestions(sampledExercise);
  final topicEndpoint = Endpoints.topic(1620);

  /// Re-encodes a fixture with [change] applied, so an "upstream renamed a
  /// field" test starts from the real payload rather than from a hand-written
  /// approximation of one. A synthetic body could only ever assert what we
  /// already believed.
  String edited(String raw, void Function(Map<String, Object?> body) change) {
    final body = jsonDecode(raw) as Map<String, Object?>;
    change(body);
    return jsonEncode(body);
  }

  Map<String, Object?> obj(Object? node) => node! as Map<String, Object?>;
  List<Object?> arr(Object? node) => node! as List<Object?>;

  /// Every string a failure could possibly have leaked, in one place, so the
  /// privacy assertions read as one claim rather than six.
  List<String> textOf(ParseResult result) => [
        for (final failure in result.failures) ...[
          failure.reason,
          failure.path,
          failure.endpoint,
          failure.toString(),
        ],
        result.toString(),
      ];

  // ------------------------------------------------------- happy: results

  group('Parsers.exerciseResults', () {
    test('reads the sampled attempt exactly as StudyGo reported it', () {
      final result = Parsers.exerciseResults(
        fixture('exercise_results.json'),
        observedAt,
        endpoint: resultsEndpoint,
      );

      expect(result.failures, isEmpty);
      expect(result.events, hasLength(1));

      final attempt = result.events.single as ExerciseAttempt;
      expect(attempt.exerciseId, 409016402);
      expect(attempt.topicId, 1620);
      expect(attempt.topicTitle, 'De afstand van een punt tot een lijn (MW)');
      expect(attempt.chapterId, 162);
      expect(attempt.chapterTitle, 'Geodriehoek en passer');
      expect(attempt.subjectId, 28);
      expect(attempt.subjectName, 'Wiskunde');
      expect(attempt.questionsTotal, 3);
      expect(attempt.correctCount, 2);
      expect(attempt.incorrectCount, 1);
      expect(attempt.percentage, 66);
      expect(attempt.localizedGrade, '7');
      expect(attempt.targetGrade, isNull);
      expect(attempt.elapsedSeconds, 248);
      expect(attempt.finishedAt, DateTime.utc(2026, 8, 23, 15, 59, 20));
      expect(attempt.observedAt, observedAt);
    });

    /// The captured attempt as a chapter test sends it, observed 2026-12-22:
    /// `topic_id` null, no `topic_title`, and the target as a number.
    String chapterTestBody([void Function(Map<String, Object?>)? change]) =>
        edited(fixture('exercise_results.json'), (body) {
          final exercise = obj(body['exercise']);
          exercise['topic_id'] = null;
          exercise.remove('topic_title');
          exercise['localized_target_grade'] = 8.5;
          change?.call(exercise);
        });

    test('reads a chapter test, which names a chapter and no topic', () {
      final result = Parsers.exerciseResults(chapterTestBody(), observedAt,
          endpoint: resultsEndpoint);

      expect(result.failures, isEmpty);
      final attempt = result.events.single as ExerciseAttempt;
      expect(attempt.topicId, isNull);
      expect(attempt.topicTitle, isNull);
      expect(attempt.chapterId, 162);
      expect(attempt.chapterTitle, 'Geodriehoek en passer');
      expect(attempt.questionsTotal, 3);
      expect(attempt.elapsedSeconds, 248);
    });

    test('writes a target sent as a number the way the grade beside it reads',
        () {
      String? target(Object? sent) => (Parsers.exerciseResults(
            chapterTestBody((e) => e['localized_target_grade'] = sent),
            observedAt,
            endpoint: resultsEndpoint,
          ).events.single as ExerciseAttempt)
              .targetGrade;

      expect(target(8.5), '8,5');
      expect(target(8.0), '8');
      expect(target(8), '8');
      expect(target('8,5'), '8,5');
      expect(target(null), isNull);
    });

    test('a target of any other type is still reported', () {
      final result = Parsers.exerciseResults(
        chapterTestBody((e) => e['localized_target_grade'] = true),
        observedAt,
        endpoint: resultsEndpoint,
      );

      expect(result.failures.single.path, 'exercise.localized_target_grade');
      expect(result.events, hasLength(1));
    });

    test('an attempt that names neither a topic nor a chapter is refused', () {
      final result = Parsers.exerciseResults(
        chapterTestBody((e) => e['chapter_id'] = null),
        observedAt,
        endpoint: resultsEndpoint,
      );

      expect(result.events, isEmpty);
      expect(result.failures.map((f) => f.path), contains('exercise.topic_id'));
    });

    test('a missing topic_id is a rename and not a chapter test', () {
      final result = Parsers.exerciseResults(
        chapterTestBody((e) => e.remove('topic_id')),
        observedAt,
        endpoint: resultsEndpoint,
      );

      expect(result.events, isEmpty);
      expect(result.failures.map((f) => f.path), contains('exercise.topic_id'));
    });

    test('keeps finishedAt in UTC, as StudyGo sent it', () {
      final result = Parsers.exerciseResults(
        fixture('exercise_results.json'),
        observedAt,
        endpoint: resultsEndpoint,
      );

      final attempt = result.events.single as ExerciseAttempt;
      // `DateTime`'s `==` compares the timezone flag as well as the instant,
      // so a stray `.toLocal()` on this path would make every equality check
      // downstream depend on where the machine is.
      expect(attempt.finishedAt.isUtc, isTrue);
    });

    test('takes the exercise id from the request path, which the body never '
        'carries', () {
      final raw = fixture('exercise_results.json');
      // Proven, not assumed: no key anywhere in the payload holds this id.
      expect(raw.contains('409016402'), isFalse);

      final result = Parsers.exerciseResults(
        raw,
        observedAt,
        endpoint: Endpoints.exerciseResults(409016402),
      );

      expect((result.events.single as ExerciseAttempt).exerciseId, 409016402);
    });

    test('reports a path with no exercise id rather than inventing one', () {
      final result = Parsers.exerciseResults(
        fixture('exercise_results.json'),
        observedAt,
        endpoint: '/api/v3/public/exercises/results',
      );

      expect(result.events, isEmpty);
      expect(result.failures, hasLength(1));
      expect(result.failures.single.path, '(endpoint)');
    });
  });

  // ----------------------------------------------------- happy: questions

  group('Parsers.exerciseQuestions', () {
    test('reads all three sampled questions, including the drawing question '
        'that records no answer text', () {
      final result = Parsers.exerciseQuestions(
        fixture('exercise_questions.json'),
        observedAt,
        endpoint: questionsEndpoint,
      );

      expect(result.failures, isEmpty);
      expect(result.events, hasLength(3));

      final outcomes = result.events.cast<QuestionOutcome>();
      expect(outcomes.map((o) => o.questionId), [446797, 446784, 446803]);
      expect(outcomes.every((o) => o.exerciseId == sampledExercise), isTrue);
      expect(outcomes.every((o) => o.wasSkipped == false), isTrue);
      expect(outcomes.every((o) => o.observedAt == observedAt), isTrue);
    });

    test('the units slip is kept as text: "4mm" given against "40" expected',
        () {
      final result = Parsers.exerciseQuestions(
        fixture('exercise_questions.json'),
        observedAt,
        endpoint: questionsEndpoint,
      );

      final wrong = result.events
          .cast<QuestionOutcome>()
          .firstWhere((o) => o.questionId == 446784);
      expect(wrong.wasCorrect, isFalse);
      expect(wrong.givenAnswer, '4mm');
      expect(wrong.expectedAnswer, '40');
      expect(wrong.questionType, 'Question::OpenQuestionMultipleAnswers');
      expect(wrong.title, 'Bereken de afstand ');
    });

    test('each question keeps the topic StudyGo names at it', () {
      final outcomes = Parsers.exerciseQuestions(
        fixture('exercise_questions.json'),
        observedAt,
        endpoint: questionsEndpoint,
      ).events.cast<QuestionOutcome>();

      expect(outcomes.map((o) => o.topicTitle).toSet(), {capturedTopicTitle});
    });

    test('a question without a topic is still an answer', () {
      final raw = edited(fixture('exercise_questions.json'), (body) {
        obj(arr(body['questions'])[1]).remove('topic_title');
      });
      final result = Parsers.exerciseQuestions(raw, observedAt,
          endpoint: questionsEndpoint);

      expect(result.failures, isEmpty);
      expect(result.events.cast<QuestionOutcome>().map((o) => o.topicTitle),
          [capturedTopicTitle, null, capturedTopicTitle]);
    });

    test('a right answer keeps both halves: "55" given against "55" expected',
        () {
      final result = Parsers.exerciseQuestions(
        fixture('exercise_questions.json'),
        observedAt,
        endpoint: questionsEndpoint,
      );

      final right = result.events
          .cast<QuestionOutcome>()
          .firstWhere((o) => o.questionId == 446803);
      expect(right.wasCorrect, isTrue);
      expect(right.givenAnswer, '55');
      expect(right.expectedAnswer, '55');
    });

    test('a null answer_text is an outcome, not a failure — the drawing '
        'question was correct without typing anything', () {
      final result = Parsers.exerciseQuestions(
        fixture('exercise_questions.json'),
        observedAt,
        endpoint: questionsEndpoint,
      );

      final drawn = result.events
          .cast<QuestionOutcome>()
          .firstWhere((o) => o.questionId == 446797);
      expect(drawn.givenAnswer, isNull);
      expect(drawn.wasCorrect, isTrue);
      expect(drawn.questionType, 'Question::InYourMind');
      expect(drawn.title, 'Teken de afstand ');
      // The answer key for a drawing is an `<img>` in a `<figure>`, so this
      // field can hold HTML — Phase 6 must not assume plain text.
      expect(drawn.expectedAnswer, contains('<figure'));
    });

    test('takes the exercise id from the request path, which the body never '
        'carries', () {
      final raw = fixture('exercise_questions.json');
      expect(raw.contains('409016402'), isFalse);

      final result = Parsers.exerciseQuestions(
        raw,
        observedAt,
        endpoint: Endpoints.exerciseQuestions(409016402),
      );

      expect(
        result.events.cast<QuestionOutcome>().every(
              (o) => o.exerciseId == 409016402,
            ),
        isTrue,
      );
    });

    test('several given answers are read, not collapsed to the first', () {
      // Corrected at parser v2 against a live corpus. v1 treated a longer
      // array as an unseen shape, read the first entry and recorded a
      // failure — because the seven captured fixtures happened to contain
      // only single-answer questions. In 118 live questions,
      // `Question::MultipleChoiceMultipleAnswers` returns one entry per box
      // ticked, and it is the commonest type he meets.
      final raw = edited(fixture('exercise_questions.json'), (body) {
        final given = arr(obj(arr(body['questions'])[1])['given_answers']);
        given.add({'is_correct': true, 'answer_text': 'second'});
      });

      final result = Parsers.exerciseQuestions(
        raw,
        observedAt,
        endpoint: questionsEndpoint,
      );

      expect(result.events, hasLength(3));
      expect(result.failures, isEmpty, reason: 'this shape is now understood');
    });

    test('one wrong box among right ones makes the question wrong', () {
      // The case that made v1 wrong rather than merely noisy. Snapshot 36 of
      // the live store holds [true, false]: he ticked a correct box and an
      // incorrect one, and reading only the first scored it right. Partial
      // credit would be a kinder rule and a less true one — this layer does
      // not invent scoring StudyGo did not apply.
      final raw = edited(fixture('exercise_questions.json'), (body) {
        final question = obj(arr(body['questions'])[2]);
        question['given_answers'] = [
          {'is_correct': true, 'answer_text': 'right'},
          {'is_correct': false, 'answer_text': 'wrong'},
        ];
      });

      final result = Parsers.exerciseQuestions(
        raw,
        observedAt,
        endpoint: questionsEndpoint,
      );

      expect(result.failures, isEmpty);
      final outcome = result.events.whereType<QuestionOutcome>().last;
      expect(outcome.wasCorrect, isFalse);
    });

    test('all boxes right makes the question right', () {
      final raw = edited(fixture('exercise_questions.json'), (body) {
        final question = obj(arr(body['questions'])[2]);
        question['given_answers'] = [
          {'is_correct': true, 'answer_text': 'a'},
          {'is_correct': true, 'answer_text': 'b'},
        ];
      });

      final result = Parsers.exerciseQuestions(
        raw,
        observedAt,
        endpoint: questionsEndpoint,
      );

      expect(result.failures, isEmpty);
      expect(
          result.events.whereType<QuestionOutcome>().last.wasCorrect, isTrue);
    });
  });

  // ------------------------------------------------------- happy: profile

  group('Parsers.userData', () {
    test('reads the streak and the grade', () {
      final result = Parsers.userData(
        fixture('get_user_data.json'),
        observedAt,
        endpoint: Endpoints.userData,
      );

      expect(result.failures, isEmpty);
      expect(result.events, hasLength(1));

      final profile = result.events.single as ProfileSnapshot;
      expect(profile.userId, 100000000);
      expect(profile.streakCount, 13);
      expect(profile.streakActive, isTrue);
      expect(profile.formattedGrade, '1 havo');
      expect(profile.observedAt, observedAt);
    });

    test('carries nothing that identifies the child, though the payload '
        'underneath is full of it', () {
      final raw = fixture('get_user_data.json');
      // Positive control: the identifying fields really are in the input, so
      // this test would notice if the fixture ever stopped exercising them.
      expect(raw, contains('student@example.invalid'));
      expect(raw, contains('Student Example'));

      final profile = Parsers.userData(
        raw,
        observedAt,
        endpoint: Endpoints.userData,
      ).events.single as ProfileSnapshot;

      final rendered = profile.toString();
      expect(rendered, isNot(contains('student@example.invalid')));
      expect(rendered, isNot(contains('Student Example')));
      expect(rendered, isNot(contains('student-Xxxx0X')));
      expect(rendered, isNot(contains('typeform')));
    });
  });

  // --------------------------------------------------------- happy: topic

  group('Parsers.topic', () {
    TopicSnapshot parsed([String? raw]) => Parsers.topic(
          raw ?? fixture('topic_detail.json'),
          observedAt,
          endpoint: topicEndpoint,
        ).events.single as TopicSnapshot;

    test('reads topic 1620 with the exercise ids the results endpoint needs',
        () {
      final result = Parsers.topic(
        fixture('topic_detail.json'),
        observedAt,
        endpoint: topicEndpoint,
      );

      expect(result.failures, isEmpty);
      expect(result.events, hasLength(1));

      final topic = result.events.single as TopicSnapshot;
      expect(topic.topicId, 1620);
      expect(topic.title, 'De afstand van een punt tot een lijn (MW)');
      expect(topic.subjectId, 28);
      expect(topic.subjectName, 'Wiskunde');
      expect(topic.bookName, 'Moderne wiskunde');
      expect(topic.exerciseIds, [409016402]);
      expect(topic.lastPracticedAt, DateTime.utc(2026, 8, 23, 15, 59, 20));
      expect(topic.isDifficult, isFalse);
      expect(topic.observedAt, observedAt);
    });

    test('reports the chapter of the edition this response resolved against, '
        'not the one the attempt did', () {
      // Topic 1620 is chapter 17881 here (13e editie) and chapter 162 in
      // `exercise_results` (12e editie). Both are correct; neither identifies
      // the topic. See ExerciseAttempt.chapterId.
      final topic = parsed();
      expect(topic.chapterId, 17881);
      expect(topic.chapterTitle, 'Lijnen en cirkels');
    });

    test('carries a null time estimate rather than borrowing the stream\'s',
        () {
      // `topic.time_estimate_in_seconds` is null even though
      // `streams[0].time_estimate_in_seconds` is 159 in the same response.
      // Taking the second would be inventing an answer to a question StudyGo
      // declined to answer.
      expect(parsed().timeEstimateSeconds, isNull);
    });

    test('does not follow the in-progress attempt StudyGo reports separately',
        () {
      // `topic.exercise_id` (409016547) has no `finished_at` and so can never
      // become an ExerciseAttempt. Only `topic.exercises[]` is read.
      final raw = fixture('topic_detail.json');
      expect(raw, contains('409016547'));
      expect(parsed(raw).exerciseIds, isNot(contains(409016547)));
    });

    test('an unreadable exercise entry costs that entry, not the whole topic',
        () {
      final raw = edited(fixture('topic_detail.json'), (body) {
        arr(obj(body['topic'])['exercises'])
            .add({'finished_at': '2026-08-24T10:00:00.000Z'});
      });

      final result =
          Parsers.topic(raw, observedAt, endpoint: topicEndpoint);

      expect(result.events, hasLength(1));
      expect((result.events.single as TopicSnapshot).exerciseIds,
          [409016402]);
      expect(result.failures, hasLength(1));
      expect(result.failures.single.path, 'topic.exercises[1].id');
    });
  });

  // ---------------------------------------------------- happy: suggestions

  group('Parsers.itemsOverview', () {
    test('reads the one suggested topic with both time estimates', () {
      final result = Parsers.itemsOverview(
        fixture('items_overview.json'),
        observedAt,
        endpoint: Endpoints.itemsOverview,
      );

      expect(result.failures, isEmpty);
      expect(result.events, hasLength(1));

      final suggestion = result.events.single as PracticeSuggestion;
      expect(suggestion.topicId, 1737);
      expect(suggestion.title, 'Product, quotiënt, som en verschil');
      expect(suggestion.subjectId, 28);
      expect(suggestion.subjectName, 'Wiskunde');
      // Minutes here; TopicSnapshot's twin is in seconds. Never add them.
      expect(suggestion.estimateMinutes, 10);
      expect(suggestion.remainingMinutes, 10);
      expect(suggestion.observedAt, observedAt);
    });

    /// A chapter entry with the fields StudyGo sends for one, in place of the
    /// captured topic.
    String chapterOverview([void Function(Map entry)? change]) =>
        edited(fixture('items_overview.json'), (body) {
          final topic = obj(arr(body['to_practice']).single);
          final chapter = <String, dynamic>{
            'type': 'chapter',
            'id': 20812,
            'title': 'Meten',
            'title_number': null,
            'book': topic['book'],
            'subject': topic['subject'],
            'total_topics_count': 4,
            'finished_topics_count': 2,
          };
          change?.call(chapter);
          body['to_practice'] = [chapter];
        });

    test('reads a suggested chapter with how far StudyGo says it is', () {
      final result = Parsers.itemsOverview(chapterOverview(), observedAt,
          endpoint: Endpoints.itemsOverview);

      expect(result.failures, isEmpty);
      expect(
        result.events.single,
        ChapterSuggestion(
          chapterId: 20812,
          title: 'Meten',
          subjectId: 28,
          subjectName: 'Wiskunde',
          finishedTopics: 2,
          totalTopics: 4,
          observedAt: observedAt,
        ),
      );
    });

    test('a chapter without its counts is still suggested', () {
      final raw = chapterOverview((entry) => entry
        ..remove('total_topics_count')
        ..remove('finished_topics_count'));

      final result = Parsers.itemsOverview(raw, observedAt,
          endpoint: Endpoints.itemsOverview);

      expect(result.failures, isEmpty);
      final chapter = result.events.single as ChapterSuggestion;
      expect(chapter.finishedTopics, isNull);
      expect(chapter.totalTopics, isNull);
    });

    test('a chapter with no id is unreadable, and is reported', () {
      final result = Parsers.itemsOverview(
          chapterOverview((entry) => entry.remove('id')), observedAt,
          endpoint: Endpoints.itemsOverview);

      expect(result.events, isEmpty);
      expect(result.failures.single.path, 'to_practice[0].id');
    });

    test('an entry of a kind this app does not model is skipped without a '
        'failure', () {
      // Recording a failure for a perfectly normal payload would train a
      // reader to ignore failures.
      final raw = edited(fixture('items_overview.json'), (body) {
        obj(arr(body['to_practice']).single)['type'] = 'flashcards';
      });

      final result = Parsers.itemsOverview(
        raw,
        observedAt,
        endpoint: Endpoints.itemsOverview,
      );

      expect(result.events, isEmpty);
      expect(result.failures, isEmpty);
    });

    test('an entry with no kind at all is unreadable, and is reported', () {
      // Different from the case above: "a kind we skip" is normal, "an entry
      // we could not read" means something real is being missed — the same
      // line SyncService draws between nonTopicItems and unreadableItems.
      final raw = edited(fixture('items_overview.json'), (body) {
        obj(arr(body['to_practice']).single).remove('type');
      });

      final result = Parsers.itemsOverview(
        raw,
        observedAt,
        endpoint: Endpoints.itemsOverview,
      );

      expect(result.events, isEmpty);
      expect(result.failures, hasLength(1));
      expect(result.failures.single.path, 'to_practice[0].type');
    });
  });

  // -------------------------------------------------------- happy: lessons

  group('Parsers.scheduledLessons', () {
    ParseResult run([String? raw]) => Parsers.scheduledLessons(
          raw ?? fixture('scheduled_lessons.json'),
          observedAt,
          endpoint: Endpoints.scheduledLessons,
        );

    test('reads the booked lesson and both recommendations', () {
      final result = run();

      expect(result.failures, isEmpty);
      expect(result.events, hasLength(3));
    });

    test('a booking and a recommendation for the same series stay apart', () {
      // Series 7 appears in both arrays. Conflating them would put a
      // suggestion on a calendar.
      final lessons = run().events.cast<PlannedLesson>();
      final booked = lessons.where((l) => l.isPlanned).toList();
      final suggested = lessons.where((l) => !l.isPlanned).toList();

      expect(booked, hasLength(1));
      expect(suggested, hasLength(2));

      expect(booked.single.lessonId, 7);
      expect(booked.single.scheduledLessonId, 6362);
      expect(booked.single.title, 'Planten en dieren');
      expect(booked.single.subjectId, 29);
      expect(booked.single.subjectName, 'Biologie');
      expect(booked.single.startTime, DateTime.utc(2026, 8, 26, 15));
      expect(booked.single.upcomingCount, 1);

      final sameSeries = suggested.firstWhere((l) => l.lessonId == 7);
      expect(sameSeries.scheduledLessonId, isNull,
          reason: 'a recommendation has no booking to point at');
    });

    test('the title comes from the series, not from the status sentence beside '
        'it', () {
      // `scheduled_lesson.title` holds "De les Planten en dieren is nog niet
      // begonnen." — a progress message where a subject belongs.
      final booked =
          run().events.cast<PlannedLesson>().firstWhere((l) => l.isPlanned);
      expect(booked.title, 'Planten en dieren');
      expect(booked.title, isNot(contains('nog niet begonnen')));
    });

    test('carries the count that admits a series has occurrences this response '
        'cannot name', () {
      // Series 384 says two are upcoming and gives one start time. The second
      // lesson's time is simply not in the payload; the count is what keeps
      // that a gap the app knows about.
      final series = run()
          .events
          .cast<PlannedLesson>()
          .firstWhere((l) => l.lessonId == 384);
      expect(series.upcomingCount, 2);
      expect(series.startTime, DateTime.utc(2026, 8, 27, 16));
      expect(series.subjectId, 45);
      expect(series.subjectName, 'Slim leren');
    });

    test('a missing lessons array is a failure, not an empty diary', () {
      // The two arrays are what the response is *for*. A rename here would
      // otherwise clear the calendar with nothing to say it had.
      final raw = edited(fixture('scheduled_lessons.json'), (body) {
        body.remove('planned_lessons');
      });

      final result = run(raw);
      expect(result.failures, hasLength(1));
      expect(result.failures.single.path, 'planned_lessons');
      // The recommendations still parse: one broken array does not cost the
      // other.
      expect(result.events, hasLength(2));
    });
  });

  // -------------------------------------------------- unhappy: renamed away

  group('a required field renamed upstream', () {
    test('is reported by name instead of thrown', () {
      final raw = edited(fixture('exercise_results.json'), (body) {
        final exercise = obj(body['exercise']);
        exercise['completed_at'] = exercise.remove('finished_at');
      });

      late final ParseResult result;
      expect(
        () => result = Parsers.exerciseResults(raw, observedAt,
            endpoint: resultsEndpoint),
        returnsNormally,
      );

      expect(result.events, isEmpty);
      expect(result.failures, hasLength(1));
      expect(result.failures.single.path, 'exercise.finished_at');
      expect(result.failures.single.reason, contains('finished_at'));
      expect(result.failures.single.reason, contains('missing'));
      expect(result.failures.single.endpoint, resultsEndpoint);
    });

    test('is reported once per field, so one rename does not hide the next',
        () {
      final raw = edited(fixture('exercise_results.json'), (body) {
        final exercise = obj(body['exercise']);
        exercise.remove('correct_answers_count');
        exercise.remove('incorrect_answers_count');
      });

      final result =
          Parsers.exerciseResults(raw, observedAt, endpoint: resultsEndpoint);

      expect(result.events, isEmpty);
      expect(
        result.failures.map((f) => f.path),
        containsAll([
          'exercise.correct_answers_count',
          'exercise.incorrect_answers_count',
        ]),
      );
    });

    test('empties no chart silently when it is the container that was renamed',
        () {
      final raw = edited(fixture('items_overview.json'), (body) {
        body['to_do'] = body.remove('to_practice');
      });

      final result = Parsers.itemsOverview(raw, observedAt,
          endpoint: Endpoints.itemsOverview);

      expect(result.events, isEmpty);
      expect(result.failures, hasLength(1));
      expect(result.failures.single.path, 'to_practice');
    });

    test('costs one record and no more when it is inside a list', () {
      final raw = edited(fixture('exercise_questions.json'), (body) {
        final question = obj(arr(body['questions'])[1]);
        question['question_id'] = question.remove('id');
      });

      final result = Parsers.exerciseQuestions(raw, observedAt,
          endpoint: questionsEndpoint);

      expect(result.events, hasLength(2));
      expect(result.failures, hasLength(1));
      expect(result.failures.single.path, 'questions[1].id');
    });
  });

  // ------------------------------------------------------ unhappy: retyped

  group('a field whose type changed', () {
    test('is a recorded failure, never a coerced number', () {
      final raw = edited(fixture('exercise_results.json'), (body) {
        obj(body['exercise'])['correct_answers_count'] = '2';
      });

      final result =
          Parsers.exerciseResults(raw, observedAt, endpoint: resultsEndpoint);

      expect(result.events, isEmpty);
      expect(result.failures, hasLength(1));
      expect(result.failures.single.path, 'exercise.correct_answers_count');
      expect(result.failures.single.reason, contains('int'));
      expect(result.failures.single.reason, contains('String'));
    });

    test('is a failure even when the field is optional — optional means it may '
        'be absent, never that it may be anything', () {
      final raw = edited(fixture('get_user_data.json'), (body) {
        body['formatted_grade'] = 7;
      });

      final result =
          Parsers.userData(raw, observedAt, endpoint: Endpoints.userData);

      expect(result.failures, hasLength(1));
      expect(result.failures.single.path, 'formatted_grade');
    });

    test('is a failure when an integer arrives as a decimal', () {
      final raw = edited(fixture('exercise_results.json'), (body) {
        obj(body['exercise'])['elapsed_time_in_seconds'] = 248.5;
      });

      final result =
          Parsers.exerciseResults(raw, observedAt, endpoint: resultsEndpoint);

      expect(result.events, isEmpty);
      expect(result.failures.single.path, 'exercise.elapsed_time_in_seconds');
    });

    test('is a failure when a timestamp stops being one', () {
      final raw = edited(fixture('topic_detail.json'), (body) {
        obj(body['topic'])['last_practiced_at'] = 'yesterday';
      });

      final result = Parsers.topic(raw, observedAt, endpoint: topicEndpoint);

      expect(result.failures, hasLength(1));
      expect(result.failures.single.path, 'topic.last_practiced_at');
    });
  });

  // --------------------------------------------------------- unhappy: null

  group('null', () {
    test('where an object was expected is a recorded failure', () {
      final raw = edited(fixture('get_user_data.json'), (body) {
        body['streak'] = null;
      });

      late final ParseResult result;
      expect(
        () => result = Parsers.userData(raw, observedAt,
            endpoint: Endpoints.userData),
        returnsNormally,
      );

      expect(result.events, isEmpty);
      expect(result.failures, hasLength(1));
      expect(result.failures.single.path, 'streak');
      expect(result.failures.single.reason, contains('null'));
    });

    test('is told apart from a rename, because the two need different fixes',
        () {
      final nulled = edited(fixture('get_user_data.json'), (body) {
        body['streak'] = null;
      });
      final renamed = edited(fixture('get_user_data.json'), (body) {
        body['streaks'] = body.remove('streak');
      });

      final nullReason = Parsers.userData(nulled, observedAt,
              endpoint: Endpoints.userData)
          .failures
          .single
          .reason;
      final missingReason = Parsers.userData(renamed, observedAt,
              endpoint: Endpoints.userData)
          .failures
          .single
          .reason;

      expect(nullReason, isNot(missingReason));
      expect(missingReason, contains('missing'));
    });

    test('in an optional field is simply an absent field', () {
      final raw = edited(fixture('topic_detail.json'), (body) {
        obj(body['topic'])['chapter'] = null;
      });

      final result = Parsers.topic(raw, observedAt, endpoint: topicEndpoint);

      expect(result.failures, isEmpty);
      expect(result.events, hasLength(1));
      final topic = result.events.single as TopicSnapshot;
      expect(topic.chapterId, isNull);
      expect(topic.chapterTitle, isNull);
      // Everything else survived, which is the point of the asymmetry.
      expect(topic.topicId, 1620);
    });

    test('in a never-practised topic leaves lastPracticedAt null and the '
        'snapshot intact', () {
      final raw = edited(fixture('topic_detail.json'), (body) {
        obj(body['topic'])['last_practiced_at'] = null;
      });

      final result = Parsers.topic(raw, observedAt, endpoint: topicEndpoint);

      expect(result.failures, isEmpty);
      expect((result.events.single as TopicSnapshot).lastPracticedAt, isNull);
    });
  });

  // -------------------------------------------------- unhappy: empty arrays

  group('an empty array', () {
    test('of questions is zero events and zero failures', () {
      // The shape `topics/{id}/qna_questions` returns for this account, and a
      // legitimately empty exercise is the same thing: nothing to report is
      // not the same as something going wrong.
      final raw = edited(fixture('exercise_questions.json'), (body) {
        body['questions'] = <Object?>[];
      });

      final result = Parsers.exerciseQuestions(raw, observedAt,
          endpoint: questionsEndpoint);

      expect(result.events, isEmpty);
      expect(result.failures, isEmpty);
    });

    test('of suggestions is zero events and zero failures', () {
      final raw = edited(fixture('items_overview.json'), (body) {
        body['to_practice'] = <Object?>[];
      });

      final result = Parsers.itemsOverview(raw, observedAt,
          endpoint: Endpoints.itemsOverview);

      expect(result.events, isEmpty);
      expect(result.failures, isEmpty);
    });

    test('of lessons is zero events and zero failures', () {
      final raw = edited(fixture('scheduled_lessons.json'), (body) {
        body['planned_lessons'] = <Object?>[];
        body['recommended_lessons'] = <Object?>[];
      });

      final result = Parsers.scheduledLessons(raw, observedAt,
          endpoint: Endpoints.scheduledLessons);

      expect(result.events, isEmpty);
      expect(result.failures, isEmpty);
    });

    test('of exercises still yields the topic it hangs off', () {
      // A topic the child has never started has none, and it must still
      // produce a snapshot — that is what makes lastPracticedAt nullable.
      final raw = edited(fixture('topic_detail.json'), (body) {
        obj(body['topic'])['exercises'] = <Object?>[];
      });

      final result = Parsers.topic(raw, observedAt, endpoint: topicEndpoint);

      expect(result.failures, isEmpty);
      expect(result.events, hasLength(1));
      expect((result.events.single as TopicSnapshot).exerciseIds, isEmpty);
    });

    test('is told apart from a missing one, which is a rename', () {
      final raw = edited(fixture('exercise_questions.json'), (body) {
        body.remove('questions');
      });

      final result = Parsers.exerciseQuestions(raw, observedAt,
          endpoint: questionsEndpoint);

      expect(result.events, isEmpty);
      expect(result.failures, hasLength(1));
      expect(result.failures.single.path, 'questions');
    });
  });

  // ------------------------------------------------------ unhappy: not JSON

  group('a body that is not JSON', () {
    const html = '<!DOCTYPE html><html><head><title>401 Unauthorized</title>'
        '</head><body><h1>Not authorized</h1>'
        '<p>Your session has expired.</p></body></html>';

    test('is exactly one failure, no events, and no exception', () {
      late final ParseResult result;
      expect(
        () => result = Parsers.userData(html, observedAt,
            endpoint: Endpoints.userData),
        returnsNormally,
      );

      expect(result.events, isEmpty);
      expect(result.failures, hasLength(1));
      expect(result.failures.single.path, '(body)');
      expect(result.failures.single.endpoint, Endpoints.userData);
    });

    test('is one failure for every parser, not just the one that was asked',
        () {
      for (final parse in Parsers.all) {
        final result = parse(html, observedAt, endpoint: '/api/v3/whatever');
        expect(result.events, isEmpty);
        expect(result.failures, hasLength(1));
      }
    });

    test('never quotes the body it could not read', () {
      // `jsonDecode`'s own FormatException embeds an excerpt of its input.
      // Copying that message into a failure would put whatever StudyGo
      // returned — a maintenance page, a login form, or half a payload of
      // homework — into a debug screen and a log line.
      final result =
          Parsers.userData(html, observedAt, endpoint: Endpoints.userData);

      for (final text in textOf(result)) {
        expect(text, isNot(contains('DOCTYPE')));
        expect(text, isNot(contains('Unauthorized')));
        expect(text, isNot(contains('session has expired')));
      }
    });

    test('covers a truncated payload as well as a wrong one', () {
      final raw = fixture('topic_detail.json');
      final truncated = raw.substring(0, raw.length ~/ 2);

      late final ParseResult result;
      expect(
        () => result =
            Parsers.topic(truncated, observedAt, endpoint: topicEndpoint),
        returnsNormally,
      );

      expect(result.events, isEmpty);
      expect(result.failures, hasLength(1));
      expect(result.failures.single.path, '(body)');
    });

    test('covers a top-level value that is not an object', () {
      for (final body in const ['[]', 'null', '42', '"a string"', '']) {
        final result = Parsers.userData(body, observedAt,
            endpoint: Endpoints.userData);
        expect(result.events, isEmpty, reason: 'for body: $body');
        expect(result.failures, hasLength(1), reason: 'for body: $body');
      }
    });
  });

  // ---------------------------------------------------------- unhappy: PII

  group('no parse failure ever quotes a value from the payload', () {
    test('not when the questions payload is truncated mid-answer', () {
      final raw = fixture('exercise_questions.json');
      final cut = raw.indexOf('4mm') + 3;
      final truncated = raw.substring(0, cut);
      // Positive control: the child's answer really is inside the input.
      expect(truncated, contains('4mm'));

      final result = Parsers.exerciseQuestions(truncated, observedAt,
          endpoint: questionsEndpoint);

      expect(result.failures, hasLength(1));
      for (final text in textOf(result)) {
        expect(text, isNot(contains('4mm')));
      }
    });

    test('not when a field beside the answer changed type', () {
      final raw = edited(fixture('exercise_questions.json'), (body) {
        final given = arr(obj(arr(body['questions'])[1])['given_answers']);
        obj(given.single)['is_correct'] = 'nope';
      });

      final result = Parsers.exerciseQuestions(raw, observedAt,
          endpoint: questionsEndpoint);

      expect(result.failures, isNotEmpty);
      for (final text in textOf(result)) {
        expect(text, isNot(contains('4mm')));
        expect(text, isNot(contains('Bereken de afstand')));
      }
    });

    test('not when the answer key itself is the broken field', () {
      final raw = edited(fixture('exercise_questions.json'), (body) {
        final answers = arr(obj(arr(body['questions'])[1])['answers']);
        obj(answers.single)['answer_display'] = 40;
      });

      final result = Parsers.exerciseQuestions(raw, observedAt,
          endpoint: questionsEndpoint);

      expect(result.failures, isNotEmpty);
      for (final text in textOf(result)) {
        expect(text, isNot(contains('4mm')));
      }
    });
  });

  // --------------------------------------------- forward compatibility

  group('forward compatibility', () {
    test('an unexpected extra field changes nothing', () {
      // StudyGo adding a field must cost this app nothing. Asserted as event
      // equality rather than "did not throw", which is the stronger claim.
      final untouched = Parsers.exerciseResults(
        fixture('exercise_results.json'),
        observedAt,
        endpoint: resultsEndpoint,
      );
      final extended = Parsers.exerciseResults(
        edited(fixture('exercise_results.json'), (body) {
          body['brand_new_top_level'] = {'a': 1};
          obj(body['exercise'])['brand_new_nested'] = ['x', 'y'];
          obj(obj(body['exercise'])['subject'])['brand_new_leaf'] = true;
        }),
        observedAt,
        endpoint: resultsEndpoint,
      );

      expect(extended.failures, isEmpty);
      expect(extended.events, untouched.events);
    });

    test('an extra entry in a list is parsed, not rejected', () {
      final raw = edited(fixture('items_overview.json'), (body) {
        final entries = arr(body['to_practice']);
        final copy =
            Map<String, Object?>.from(obj(entries.single))..['topic_id'] = 9999;
        entries.add(copy);
      });

      final result = Parsers.itemsOverview(raw, observedAt,
          endpoint: Endpoints.itemsOverview);

      expect(result.failures, isEmpty);
      expect(result.events, hasLength(2));
      expect(
        result.events.cast<PracticeSuggestion>().map((s) => s.topicId),
        [1737, 9999],
      );
    });

    test('an unknown question type is carried as text, not rejected', () {
      // events.dart keeps questionType free text for exactly this: a new
      // question type should cost nothing, and an enum would turn it into a
      // lost outcome.
      final raw = edited(fixture('exercise_questions.json'), (body) {
        obj(arr(body['questions'])[1])['type'] = 'Question::SomethingNew';
      });

      final result = Parsers.exerciseQuestions(raw, observedAt,
          endpoint: questionsEndpoint);

      expect(result.failures, isEmpty);
      expect(result.events, hasLength(3));
      expect(
        result.events.cast<QuestionOutcome>().map((o) => o.questionType),
        contains('Question::SomethingNew'),
      );
    });
  });

  // ------------------------------------------------------------- totality

  group('parsing is total', () {
    // The Phase 3 constraint the whole layer is built around: a malformed or
    // changed payload yields a recorded failure, never an exception that
    // aborts a batch and never a silently-dropped record.
    final hostile = <String, String>{
      'empty': '',
      'blank': '   ',
      'empty object': '{}',
      'empty array': '[]',
      'json null': 'null',
      'a number': '0',
      'html': '<html><body>nope</body></html>',
      'nulled containers': '{"exercise":null,"questions":null,"topic":null,'
          '"to_practice":null,"planned_lessons":null,'
          '"recommended_lessons":null,"streak":null}',
      'containers of the wrong type': '{"exercise":[],"questions":{},'
          '"topic":7,"to_practice":"none","planned_lessons":0,'
          '"recommended_lessons":false,"streak":[]}',
      'deeply null': '{"exercise":{"subject":null},"questions":[null,{}],'
          '"topic":{"subject":null,"exercises":[null]},'
          '"to_practice":[null],"planned_lessons":[null],'
          '"recommended_lessons":[],"streak":{}}',
    };

    for (final entry in hostile.entries) {
      test('no parser throws on ${entry.key}', () {
        for (final parse in Parsers.all) {
          late final ParseResult result;
          expect(
            () => result = parse(entry.value, observedAt,
                endpoint: Endpoints.exerciseResults(1)),
            returnsNormally,
          );
          expect(result.events, isEmpty);
          expect(result.failures, isNotEmpty,
              reason: 'a gap the app knows about is recoverable; '
                  'one it does not is not');
        }
      });
    }

    test('a payload from the wrong endpoint is a failure, not a half-built '
        'event', () {
      final wrongPairs = <String, ParseResult Function(String)>{
        'topic_detail.json': (raw) =>
            Parsers.userData(raw, observedAt, endpoint: Endpoints.userData),
        'get_user_data.json': (raw) =>
            Parsers.topic(raw, observedAt, endpoint: topicEndpoint),
        'exercise_results.json': (raw) => Parsers.exerciseQuestions(
            raw, observedAt,
            endpoint: questionsEndpoint),
        'recent_items.json': (raw) => Parsers.itemsOverview(raw, observedAt,
            endpoint: Endpoints.itemsOverview),
        'items_overview.json': (raw) => Parsers.scheduledLessons(
            raw, observedAt,
            endpoint: Endpoints.scheduledLessons),
        'scheduled_lessons.json': (raw) => Parsers.exerciseResults(
            raw, observedAt,
            endpoint: resultsEndpoint),
      };

      wrongPairs.forEach((name, parse) {
        final result = parse(fixture(name));
        expect(result.events, isEmpty, reason: name);
        expect(result.failures, isNotEmpty, reason: name);
      });
    });

    test('observedAt is carried through exactly, in the flag it arrived with',
        () {
      // Drift hands DateTimeColumn values back in local time while StudyGo's
      // own timestamps arrive with a Z. A parser that normalised one path and
      // not another would make Task 3's replay check unprovable.
      final local = DateTime(2026, 8, 25, 12);
      expect(local.isUtc, isFalse);

      final result = Parsers.topic(
        fixture('topic_detail.json'),
        local,
        endpoint: topicEndpoint,
      );

      final topic = result.events.single as TopicSnapshot;
      expect(topic.observedAt, local);
      expect(topic.observedAt.isUtc, isFalse);
      expect(topic.lastPracticedAt!.isUtc, isTrue);
    });
  });

  // ---------------------------------------------------------- ParseResult

  group('ParseResult', () {
    test('is clean only when nothing failed', () {
      const failure = ParseFailure(
        endpoint: '/api/v3/get_user_data',
        path: 'streak.count',
        reason: 'required field "count" is missing',
      );

      expect(ParseResult(events: const []).isClean, isTrue);
      expect(
        ParseResult(events: const [], failures: const [failure]).isClean,
        isFalse,
      );
    });

    test('hands back lists nobody can edit after the fact', () {
      final result = Parsers.userData(
        fixture('get_user_data.json'),
        observedAt,
        endpoint: Endpoints.userData,
      );

      expect(() => result.events.clear(), throwsUnsupportedError);
      expect(() => result.failures.clear(), throwsUnsupportedError);
    });

    test('a failure names its endpoint, its path and a reason', () {
      const failure = ParseFailure(
        endpoint: '/api/v3/get_user_data',
        path: 'streak.count',
        reason: 'required field "count" is missing',
      );

      final rendered = failure.toString();
      expect(rendered, contains('/api/v3/get_user_data'));
      expect(rendered, contains('streak.count'));
      expect(rendered, contains('missing'));
    });
  });

  // ------------------------------------------------------- recent_items

  test('a chapter is read by sync and deliberately not parsed', () {
    // It says which exercise its last test was, and nothing about practice.
    const chapter = '/api/v3/public/chapters/501';
    expect(Parsers.parserFor(chapter), isNull);
    expect(Parsers.isDeliberatelyUnparsed(chapter), isTrue);
    expect(
        Parsers.isDeliberatelyUnparsed('$chapter/paragraphs'), isFalse);
  });

  group('recent_items is deliberately unparsed', () {
    test('and says so, rather than looking forgotten', () {
      // A judgement call recorded as a test so it cannot be mistaken for an
      // oversight: Task 3 must be able to tell "no parser because we chose
      // not to" from "no parser because we forgot".
      expect(Parsers.parserFor(Endpoints.recentItems), isNull);
      expect(Parsers.deliberatelyUnparsed, contains(Endpoints.recentItems));
    });

    test('because last_touched is not last_practiced_at — the two differ by '
        'seven minutes on the one topic both fixtures cover', () {
      // The evidence for the decision, asserted rather than asserted-in-prose.
      // `recent_items.last_touched` for topic 1620 is 2026-08-23T16:06:03Z;
      // `topic_detail.last_practiced_at` for the same topic on the same day
      // is 2026-08-23T15:59:20Z. `last_touched` is an interaction timestamp,
      // not a practice one, so feeding it to a Phase 4 practice metric would
      // count a day the child only looked.
      final recent = jsonDecode(fixture('recent_items.json')) as Map;
      final entry = (recent['recent_items'] as List).firstWhere(
        (item) => (item as Map)['link']['id'] == 1620,
      ) as Map;
      final touched = DateTime.fromMillisecondsSinceEpoch(
        (entry['last_touched']['timestamp'] as int) * 1000,
        isUtc: true,
      );

      final practised = (Parsers.topic(
        fixture('topic_detail.json'),
        observedAt,
        endpoint: topicEndpoint,
      ).events.single as TopicSnapshot)
          .lastPracticedAt!;

      expect(touched, DateTime.utc(2026, 8, 23, 16, 6, 3));
      expect(practised, DateTime.utc(2026, 8, 23, 15, 59, 20));
      expect(touched.isAfter(practised), isTrue);
    });
  });

  // ------------------------------------------------------------- dispatch

  group('Parsers.parserFor', () {
    test('matches every endpoint the catalogue serves, fixed or parameterised',
        () {
      expect(Parsers.parserFor(Endpoints.userData), isNotNull);
      expect(Parsers.parserFor(Endpoints.itemsOverview), isNotNull);
      expect(Parsers.parserFor(Endpoints.scheduledLessons), isNotNull);
      expect(Parsers.parserFor(Endpoints.topic(1620)), isNotNull);
      expect(Parsers.parserFor(Endpoints.exerciseResults(409016402)), isNotNull);
      expect(
          Parsers.parserFor(Endpoints.exerciseQuestions(409016402)), isNotNull);
    });

    test('matches an absolute URL as readily as a path, because that is what '
        'the store files snapshots under', () {
      const base = 'https://api.studygo.com';
      final parse = Parsers.parserFor('$base${Endpoints.topic(1620)}');

      expect(parse, isNotNull);
      final result = parse!(
        File('test/fixtures/topic_detail.json').readAsStringSync(),
        observedAt,
        endpoint: '$base${Endpoints.topic(1620)}',
      );
      expect(result.failures, isEmpty);
      expect((result.events.single as TopicSnapshot).topicId, 1620);
    });

    test('returns null for a path nobody has a parser for', () {
      expect(Parsers.parserFor('/api/v3/subjects/suggested_subjects'), isNull);
    });

    test('picks the right parser for the two exercise shapes, which differ '
        'only in their last segment', () {
      final results = Parsers.parserFor(Endpoints.exerciseResults(1))!;
      final questions = Parsers.parserFor(Endpoints.exerciseQuestions(1))!;

      expect(
        results(
          File('test/fixtures/exercise_results.json').readAsStringSync(),
          observedAt,
          endpoint: resultsEndpoint,
        ).failures,
        isEmpty,
      );
      expect(
        questions(
          File('test/fixtures/exercise_questions.json').readAsStringSync(),
          observedAt,
          endpoint: questionsEndpoint,
        ).failures,
        isEmpty,
      );
    });
  });
}
