import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/parser/events.dart';
import '../support/captured.dart';

/// Values are the real ones from `test/fixtures/`, so these tests double as a
/// readable statement of what StudyGo actually returned on 2026-08-25. When a
/// number here stops matching a fixture, one of the two is wrong and it
/// matters which.
final _finishedAt = capturedFinishedAt();
final _observedAt = DateTime.utc(2026, 8, 25, 9, 0, 0);
final _otherObservedAt = DateTime.utc(2026, 8, 26, 9, 0, 0);

/// Distinguishes "argument not passed" from "argument passed as null", which
/// Dart's default values cannot express on their own. Needed because several
/// fields are nullable *and* non-null in the fixtures, so proving they take
/// part in equality means overriding one of them to null.
const Object _unset = Object();

int? _optInt(Object? given, int? fallback) =>
    identical(given, _unset) ? fallback : given as int?;

String? _optString(Object? given, String? fallback) =>
    identical(given, _unset) ? fallback : given as String?;

DateTime? _optDate(Object? given, DateTime? fallback) =>
    identical(given, _unset) ? fallback : given as DateTime?;

ExerciseAttempt attempt({
  int exerciseId = capturedExerciseId,
  Object? topicId = _unset,
  Object? topicTitle = _unset,
  Object? chapterId = _unset,
  Object? chapterTitle = _unset,
  int subjectId = capturedSubjectId,
  String subjectName = capturedSubjectName,
  DateTime? finishedAt,
  int elapsedSeconds = capturedElapsedSeconds,
  int questionsTotal = capturedQuestionsTotal,
  int correctCount = capturedCorrectCount,
  int incorrectCount = capturedIncorrectCount,
  int percentage = capturedPercentage,
  Object? localizedGrade = _unset,
  Object? targetGrade = _unset,
  DateTime? observedAt,
}) =>
    ExerciseAttempt(
      exerciseId: exerciseId,
      topicId: _optInt(topicId, capturedTopicId),
      topicTitle: _optString(topicTitle, capturedTopicTitle),
      chapterId: _optInt(chapterId, capturedChapterId),
      chapterTitle: _optString(chapterTitle, capturedChapterTitle),
      subjectId: subjectId,
      subjectName: subjectName,
      finishedAt: finishedAt ?? _finishedAt,
      elapsedSeconds: elapsedSeconds,
      questionsTotal: questionsTotal,
      correctCount: correctCount,
      incorrectCount: incorrectCount,
      percentage: percentage,
      localizedGrade: _optString(localizedGrade, capturedLocalizedGrade),
      targetGrade: _optString(targetGrade, null),
      observedAt: observedAt ?? _observedAt,
    );

QuestionOutcome outcome({
  int exerciseId = capturedExerciseId,
  int questionId = 446784,
  String questionType = 'Question::OpenQuestionMultipleAnswers',
  String title = 'Bereken de afstand ',
  bool wasCorrect = false,
  bool wasSkipped = false,
  Object? givenAnswer = _unset,
  Object? expectedAnswer = _unset,
  Object? topicTitle = _unset,
  DateTime? observedAt,
}) =>
    QuestionOutcome(
      exerciseId: exerciseId,
      questionId: questionId,
      questionType: questionType,
      title: title,
      wasCorrect: wasCorrect,
      wasSkipped: wasSkipped,
      givenAnswers: switch (_optString(givenAnswer, '4mm')) {
        final String text => [text],
        _ => const <String>[],
      },
      expectedAnswer: _optString(expectedAnswer, '40'),
      topicTitle: _optString(topicTitle, capturedTopicTitle),
      observedAt: observedAt ?? _observedAt,
    );

TopicSnapshot topic({
  int topicId = capturedTopicId,
  String title = capturedTopicTitle,
  int subjectId = capturedSubjectId,
  String subjectName = capturedSubjectName,
  Object? bookName = _unset,
  Object? chapterId = _unset,
  Object? chapterTitle = _unset,
  Object? lastPracticedAt = _unset,
  bool isDifficult = false,
  Object? timeEstimateSeconds = _unset,
  List<int>? exerciseIds,
  DateTime? observedAt,
}) =>
    TopicSnapshot(
      topicId: topicId,
      title: title,
      subjectId: subjectId,
      subjectName: subjectName,
      bookName: _optString(bookName, 'Moderne wiskunde'),
      chapterId: _optInt(chapterId, 17881),
      chapterTitle: _optString(chapterTitle, 'Lijnen en cirkels'),
      lastPracticedAt: _optDate(lastPracticedAt, _finishedAt),
      isDifficult: isDifficult,
      timeEstimateSeconds: _optInt(timeEstimateSeconds, null),
      exerciseIds: exerciseIds ?? [409016402],
      observedAt: observedAt ?? _observedAt,
    );

ProfileSnapshot profile({
  int userId = 100000000,
  int streakCount = 13,
  bool streakActive = true,
  Object? formattedGrade = _unset,
  DateTime? observedAt,
}) =>
    ProfileSnapshot(
      userId: userId,
      streakCount: streakCount,
      streakActive: streakActive,
      formattedGrade: _optString(formattedGrade, '1 havo'),
      observedAt: observedAt ?? _observedAt,
    );

PlannedLesson lesson({
  int lessonId = 7,
  Object? scheduledLessonId = _unset,
  String title = 'Planten en dieren',
  int subjectId = 29,
  String subjectName = 'Biologie',
  Object? startTime = _unset,
  bool isPlanned = true,
  int upcomingCount = 1,
  DateTime? observedAt,
}) =>
    PlannedLesson(
      lessonId: lessonId,
      scheduledLessonId: _optInt(scheduledLessonId, 6362),
      title: title,
      subjectId: subjectId,
      subjectName: subjectName,
      startTime: _optDate(startTime, DateTime.utc(2026, 8, 26, 15, 0, 0)),
      isPlanned: isPlanned,
      upcomingCount: upcomingCount,
      observedAt: observedAt ?? _observedAt,
    );

AvailableLesson available({
  int lessonId = 454,
  String title = 'Vlakke figuren',
  int subjectId = 28,
  String subjectName = 'Wiskunde',
  int durationMinutes = 50,
  String lessonType = 'group',
  DateTime? startTime,
  int upcomingCount = 1,
}) =>
    AvailableLesson(
      lessonId: lessonId,
      title: title,
      subjectId: subjectId,
      subjectName: subjectName,
      durationMinutes: durationMinutes,
      lessonType: lessonType,
      startTime: startTime ?? DateTime.utc(2026, 9, 10, 15),
      upcomingCount: upcomingCount,
      observedAt: _observedAt,
    );

ChapterSuggestion chapter({
  int chapterId = 20812,
  String title = 'Meten',
  int subjectId = 28,
  String subjectName = 'Wiskunde',
  int? finishedTopics = 2,
  int? totalTopics = 4,
  DateTime? observedAt,
}) =>
    ChapterSuggestion(
      chapterId: chapterId,
      title: title,
      subjectId: subjectId,
      subjectName: subjectName,
      finishedTopics: finishedTopics,
      totalTopics: totalTopics,
      observedAt: observedAt ?? _observedAt,
    );

PracticeSuggestion suggestion({
  int topicId = 1737,
  String title = 'Product, quotiënt, som en verschil',
  int subjectId = capturedSubjectId,
  String subjectName = capturedSubjectName,
  Object? estimateMinutes = _unset,
  Object? remainingMinutes = _unset,
  DateTime? observedAt,
}) =>
    PracticeSuggestion(
      topicId: topicId,
      title: title,
      subjectId: subjectId,
      subjectName: subjectName,
      estimateMinutes: _optInt(estimateMinutes, 10),
      remainingMinutes: _optInt(remainingMinutes, 10),
      observedAt: observedAt ?? _observedAt,
    );

/// Asserts that changing one field alone is enough to tell two events apart.
///
/// The `hashCode` half is a *heuristic*, not the contract — hashes are
/// allowed to collide — but a field that `==` reads and `hashCode` forgets is
/// the single most common way a value type goes quietly wrong, and none of
/// the values used here collide. The `Set` assertion is the consequence that
/// actually bites: Task 3 deduplicates events, and a field missing from
/// either method means two different facts silently become one row.
void expectFieldDistinguishes(String field, Object base, Object mutated) {
  expect(mutated, isNot(equals(base)), reason: '$field is ignored by ==');
  expect(mutated.hashCode, isNot(equals(base.hashCode)),
      reason: '$field is ignored by hashCode');
  expect({base, mutated}, hasLength(2), reason: '$field collapses in a Set');
}

/// Asserts the whole value-type contract that does not depend on which fields
/// a type has: equal values are equal, equal values hash alike, and the two
/// agree well enough to be usable as map keys.
void expectValueSemantics(Object a, Object b) {
  expect(a, equals(b));
  expect(b, equals(a));
  expect(a.hashCode, equals(b.hashCode));
  expect(a.hashCode, equals(a.hashCode));
  expect({a, b}, hasLength(1));
  expect({a: 'first', b: 'second'}, {a: 'second'});
}

void main() {
  group('ExerciseAttempt', () {
    test('two attempts built from the same values are one value', () {
      expectValueSemantics(attempt(), attempt());
      expect(identical(attempt(), attempt()), isFalse);
    });

    test('every field takes part in equality and hashing', () {
      final base = attempt();
      <String, ExerciseAttempt>{
        'exerciseId': attempt(exerciseId: 409016547),
        'topicId': attempt(topicId: 1618),
        'topicId -> null': attempt(topicId: null),
        'topicTitle -> null': attempt(topicTitle: null),
        'topicTitle': attempt(topicTitle: 'Lijnen loodrecht tekenen'),
        'chapterId': attempt(chapterId: 162000),
        'chapterId -> null': attempt(chapterId: null),
        'chapterTitle': attempt(chapterTitle: 'Lijnen en cirkels'),
        'chapterTitle -> null': attempt(chapterTitle: null),
        'subjectId': attempt(subjectId: 29),
        'subjectName': attempt(subjectName: 'Biologie'),
        'finishedAt': attempt(finishedAt: DateTime.utc(2026, 8, 23, 15, 57)),
        'elapsedSeconds': attempt(elapsedSeconds: 249),
        'questionsTotal': attempt(questionsTotal: 4),
        'correctCount': attempt(correctCount: 3),
        'incorrectCount': attempt(incorrectCount: 2),
        'percentage': attempt(percentage: 67),
        'localizedGrade': attempt(localizedGrade: '7,5'),
        'localizedGrade -> null': attempt(localizedGrade: null),
        'targetGrade -> set': attempt(targetGrade: '8'),
        'observedAt': attempt(observedAt: _otherObservedAt),
      }.forEach((field, mutated) =>
          expectFieldDistinguishes(field, base, mutated));
    });

    test('observedAt and finishedAt are independent facts', () {
      // The whole reason both exist. The same attempt seen on two days is two
      // observations of one event; two different attempts seen in one sync
      // are one observation of two events. Neither field can stand in for the
      // other, and a type that let them collapse would make a report
      // generated on the 24th and one generated on the 26th disagree about
      // the 23rd with nothing to say which was right.
      expect(attempt(observedAt: _otherObservedAt),
          isNot(equals(attempt(observedAt: _observedAt))));
      expect(attempt(finishedAt: DateTime.utc(2026, 8, 22)),
          isNot(equals(attempt(finishedAt: _finishedAt))));
      expect(attempt().finishedAt, isNot(equals(attempt().observedAt)));
    });

    test('carries the fixture attempt exactly as StudyGo reported it', () {
      final a = attempt();
      expect(a.correctCount, 2);
      expect(a.questionsTotal, 3);
      expect(a.percentage, 66); // truncated by StudyGo, not rounded
      expect(a.localizedGrade, '7');
      expect(a.elapsedSeconds, 248);
      expect(a.finishedAt, DateTime.utc(2026, 8, 23, 15, 59, 20));
      expect(a.targetGrade, isNull);
    });

    test('toString names a chapter test by its chapter', () {
      final test = attempt(topicId: null, topicTitle: null);
      expect(test.isChapterTest, isTrue);
      expect(test.toString(), contains('test of chapter 162'));
      expect(attempt().isChapterTest, isFalse);
    });

    test('toString identifies the attempt', () {
      final text = attempt().toString();
      expect(text, contains('409016402'));
      expect(text, contains('1620'));
      expect(text, contains('2/3'));
      expect(text, contains('66%'));
    });
  });

  group('QuestionOutcome', () {
    test('two outcomes built from the same values are one value', () {
      expectValueSemantics(outcome(), outcome());
    });

    test('every field takes part in equality and hashing', () {
      final base = outcome();
      <String, QuestionOutcome>{
        'exerciseId': outcome(exerciseId: 409016547),
        'questionId': outcome(questionId: 446797),
        'questionType': outcome(questionType: 'Question::InYourMind'),
        'title': outcome(title: 'Teken de afstand '),
        'wasCorrect': outcome(wasCorrect: true),
        'wasSkipped': outcome(wasSkipped: true),
        'givenAnswer': outcome(givenAnswer: '40'),
        'givenAnswer -> null': outcome(givenAnswer: null),
        'expectedAnswer': outcome(expectedAnswer: '55'),
        'expectedAnswer -> null': outcome(expectedAnswer: null),
        'topicTitle': outcome(topicTitle: 'Breuken'),
        'topicTitle -> null': outcome(topicTitle: null),
        'observedAt': outcome(observedAt: _otherObservedAt),
      }.forEach((field, mutated) =>
          expectFieldDistinguishes(field, base, mutated));
    });

    test('keeps the answers, because the units slip is the whole point', () {
      // Spec section 4: "4mm" where "40" was expected is a units error, not a
      // misunderstanding. Drop these two fields and the weak-spot report can
      // still say *that* he got it wrong, but never *how* — which is the only
      // part a parent could act on.
      final q = outcome();
      expect(q.givenAnswer, '4mm');
      expect(q.expectedAnswer, '40');
      expect(q.wasCorrect, isFalse);
    });

    test('toString leaks neither the given nor the expected answer', () {
      final q = outcome(
        givenAnswer: 'ik denk dat het ongeveer 4mm is',
        expectedAnswer: 'precies 40 millimeter',
      );
      final text = q.toString();

      expect(text, isNot(contains('ik denk dat het ongeveer 4mm is')));
      expect(text, isNot(contains('precies 40 millimeter')));
      expect(text, isNot(contains('ongeveer')));
      expect(text, isNot(contains('millimeter')));
      expect(text, contains('<redacted>'));
    });

    test('toString still says enough to debug with', () {
      final text = outcome().toString();
      expect(text, contains('446784'));
      expect(text, contains('409016402'));
      expect(text, contains('Question::OpenQuestionMultipleAnswers'));
      expect(text, contains('correct: false'));
      expect(text, contains('skipped: false'));
    });

    test('toString separates "typed nothing" from "not printing it"', () {
      // Question::InYourMind asks the child to draw, so answer_text is null
      // with is_correct still set. That is a legitimate state, not a parse
      // failure, and a reader of a log line needs to be able to tell.
      final drawn = outcome(
        questionType: 'Question::InYourMind',
        givenAnswer: null,
        wasCorrect: true,
      );
      expect(drawn.toString(), contains('given: <none>'));
      expect(drawn.toString(), contains('expected: <redacted>'));
      expect(outcome().toString(), contains('given: <redacted>'));
    });

    test('an answer that happens to look like a field name is still hidden',
        () {
      final q = outcome(givenAnswer: 'correct: true', expectedAnswer: '446784');
      expect(q.toString(), isNot(contains('correct: true')));
      // The question id legitimately appears; the answer text that mimics it
      // must not add a second occurrence.
      expect('446784'.allMatches(q.toString()).length, 1);
    });
  });

  group('TopicSnapshot', () {
    test('two snapshots built from the same values are one value', () {
      expectValueSemantics(topic(), topic());
    });

    test('every field takes part in equality and hashing', () {
      final base = topic();
      <String, TopicSnapshot>{
        'topicId': topic(topicId: 1618),
        'title': topic(title: 'Lijnen loodrecht tekenen'),
        'subjectId': topic(subjectId: 29),
        'subjectName': topic(subjectName: 'Biologie'),
        'bookName': topic(bookName: 'Getal en Ruimte'),
        'bookName -> null': topic(bookName: null),
        'chapterId': topic(chapterId: 162),
        'chapterId -> null': topic(chapterId: null),
        'chapterTitle': topic(chapterTitle: capturedChapterTitle),
        'chapterTitle -> null': topic(chapterTitle: null),
        'lastPracticedAt': topic(lastPracticedAt: DateTime.utc(2026, 8, 23)),
        'lastPracticedAt -> null': topic(lastPracticedAt: null),
        'isDifficult': topic(isDifficult: true),
        'timeEstimateSeconds -> set': topic(timeEstimateSeconds: 159),
        'exerciseIds': topic(exerciseIds: [409016402, 409016547]),
        'exerciseIds -> empty': topic(exerciseIds: []),
        'observedAt': topic(observedAt: _otherObservedAt),
      }.forEach((field, mutated) =>
          expectFieldDistinguishes(field, base, mutated));
    });

    test('exerciseIds compare by content, not by reference', () {
      expectValueSemantics(
        topic(exerciseIds: [1, 2, 3]),
        topic(exerciseIds: [1, 2, 3]),
      );
    });

    test('exerciseIds order is part of the value', () {
      // StudyGo's ordering is StudyGo's answer. A snapshot that reordered
      // them would compare equal to one that did not, and a reparse that
      // changed the order would look like nothing had happened.
      expect(topic(exerciseIds: [1, 2]),
          isNot(equals(topic(exerciseIds: [2, 1]))));
    });

    test('exerciseIds is copied, so a caller cannot mutate a stored event',
        () {
      final source = [409016402];
      final t = topic(exerciseIds: source);

      source.add(409016547);

      expect(t.exerciseIds, [409016402]);
      expect(() => t.exerciseIds.add(1), throwsUnsupportedError);
      expect(() => t.exerciseIds.clear(), throwsUnsupportedError);
    });

    test('a never-practised topic is representable', () {
      // items_overview.to_practice returns topics the child has not started,
      // so fetching one by id must produce something. There is no honest
      // value for lastPracticedAt then, which is why it is nullable.
      final t = topic(lastPracticedAt: null, exerciseIds: []);
      expect(t.lastPracticedAt, isNull);
      expect(t.exerciseIds, isEmpty);
      expect(t.toString(), contains('never'));
    });

    test('chapter identity is edition-dependent, not topic-dependent', () {
      // The same topic 1620 is chapter 17881 in the 13e editie (topic_detail)
      // and chapter 162 in the 12e editie (exercise_results). Both events
      // must be able to say so without either being wrong.
      expect(topic().chapterId, 17881);
      expect(attempt().chapterId, 162);
      expect(topic().topicId, attempt().topicId);
    });
  });

  group('ProfileSnapshot', () {
    test('two profiles built from the same values are one value', () {
      expectValueSemantics(profile(), profile());
    });

    test('every field takes part in equality and hashing', () {
      final base = profile();
      <String, ProfileSnapshot>{
        'userId': profile(userId: 100000001),
        'streakCount': profile(streakCount: 14),
        'streakActive': profile(streakActive: false),
        'formattedGrade': profile(formattedGrade: '2 havo'),
        'formattedGrade -> null': profile(formattedGrade: null),
        'observedAt': profile(observedAt: _otherObservedAt),
      }.forEach((field, mutated) =>
          expectFieldDistinguishes(field, base, mutated));
    });

    test('a week with no practice yet is distinguishable from no streak', () {
      // is_active false with a non-zero count is StudyGo saying the streak
      // stands but today has not counted yet. Collapsing that into the count
      // alone would tell a parent the streak was intact when it was one
      // evening from ending.
      expect(profile(streakCount: 13, streakActive: false),
          isNot(equals(profile(streakCount: 13, streakActive: true))));
      expect(profile(streakCount: 0, streakActive: false).streakCount, 0);
    });

    test('toString carries the streak and no identity', () {
      final text = profile().toString();
      expect(text, contains('13'));
      expect(text, contains('1 havo'));
      // Nothing identifying ever reaches this layer, so there is nothing for
      // toString to redact — see the ProfileSnapshot doc.
      expect(text, isNot(contains('@')));
    });
  });

  group('PlannedLesson', () {
    test('two lessons built from the same values are one value', () {
      expectValueSemantics(lesson(), lesson());
    });

    test('every field takes part in equality and hashing', () {
      final base = lesson();
      <String, PlannedLesson>{
        'lessonId': lesson(lessonId: 384),
        'scheduledLessonId': lesson(scheduledLessonId: 6363),
        'scheduledLessonId -> null': lesson(scheduledLessonId: null),
        'title': lesson(title: 'Leren leren'),
        'subjectId': lesson(subjectId: 45),
        'subjectName': lesson(subjectName: 'Slim leren'),
        'startTime': lesson(startTime: DateTime.utc(2026, 8, 27, 16)),
        'startTime -> null': lesson(startTime: null),
        'isPlanned': lesson(isPlanned: false),
        'upcomingCount': lesson(upcomingCount: 2),
        'observedAt': lesson(observedAt: _otherObservedAt),
      }.forEach((field, mutated) =>
          expectFieldDistinguishes(field, base, mutated));
    });

    test('a booked lesson and a recommendation of the same series differ', () {
      // Series 7 appears in both planned_lessons and recommended_lessons with
      // the same id and title. Only isPlanned and the booking id separate
      // them, and treating a suggestion as an appointment would put it on a
      // calendar.
      final booked = lesson(isPlanned: true, scheduledLessonId: 6362);
      final suggested = lesson(isPlanned: false, scheduledLessonId: null);
      expect(booked, isNot(equals(suggested)));
      expect(booked.lessonId, suggested.lessonId);
    });

    test('a series with more upcoming lessons than start times says so', () {
      // Series 384 reports upcoming_scheduled_lessons_count: 2 and exactly
      // one start time. The count is what turns that into a gap the app knows
      // about rather than a silent under-report.
      final series = lesson(
        lessonId: 384,
        upcomingCount: 2,
        startTime: DateTime.utc(2026, 8, 27, 16),
      );
      expect(series.upcomingCount, 2);
      expect(series.startTime, isNotNull);
      expect(series.toString(), contains('upcoming: 2'));
    });

    test('an unscheduled lesson is representable', () {
      expect(lesson(startTime: null, upcomingCount: 0).toString(),
          contains('unscheduled'));
    });
  });

  group('PracticeSuggestion', () {
    test('two suggestions built from the same values are one value', () {
      expectValueSemantics(suggestion(), suggestion());
    });

    test('every field takes part in equality and hashing', () {
      final base = suggestion();
      <String, PracticeSuggestion>{
        'topicId': suggestion(topicId: 1620),
        'title': suggestion(title: 'Aanzichten en de bijbehorende bouwwerken'),
        'subjectId': suggestion(subjectId: 29),
        'subjectName': suggestion(subjectName: 'Biologie'),
        'estimateMinutes': suggestion(estimateMinutes: 20),
        'estimateMinutes -> null': suggestion(estimateMinutes: null),
        'remainingMinutes': suggestion(remainingMinutes: 4),
        'remainingMinutes -> null': suggestion(remainingMinutes: null),
        'observedAt': suggestion(observedAt: _otherObservedAt),
      }.forEach((field, mutated) =>
          expectFieldDistinguishes(field, base, mutated));
    });

    test('estimates are in minutes here and seconds on a topic', () {
      // The same quantity, two units, two endpoints. Adding them together is
      // a mistake the type system cannot catch, so the test states it.
      expect(suggestion().estimateMinutes, 10);
      expect(topic(timeEstimateSeconds: 159).timeEstimateSeconds, 159);
    });

    test('a partly-done topic shows fewer minutes remaining', () {
      final started = suggestion(estimateMinutes: 10, remainingMinutes: 4);
      expect(started.remainingMinutes, lessThan(started.estimateMinutes!));
      expect(started.toString(), contains('4 of 10 min'));
    });
  });

  group('ChapterSuggestion', () {
    test('has value semantics', () {
      expectValueSemantics(chapter(), chapter());
    });

    test('distinguishes a change to each field', () {
      final base = chapter();
      <String, ChapterSuggestion>{
        'chapterId': chapter(chapterId: 20814),
        'title': chapter(title: 'Getallen'),
        'subjectId': chapter(subjectId: 29),
        'subjectName': chapter(subjectName: 'Rekenen'),
        'finishedTopics': chapter(finishedTopics: 3),
        'totalTopics': chapter(totalTopics: 5),
        'observedAt': chapter(observedAt: _otherObservedAt),
      }.forEach((field, mutated) =>
          expectFieldDistinguishes(field, base, mutated));
    });
  });

  group('the sealed event hierarchy', () {
    /// Compiles only because [StudyGoEvent] is sealed and every subtype is
    /// handled: there is no `default`, so adding an eighth event breaks this
    /// switch — and every other fan-out in Phases 3 and 4 — rather than
    /// letting a whole event type vanish from the reports unnoticed. That
    /// compile-time failure is the reason the supertype is sealed at all, and
    /// this function is what proves it is still true.
    String kindOf(StudyGoEvent event) => switch (event) {
          ExerciseAttempt() => 'attempt',
          QuestionOutcome() => 'question',
          TopicSnapshot() => 'topic',
          ProfileSnapshot() => 'profile',
          PlannedLesson() => 'lesson',
          PracticeSuggestion() => 'suggestion',
          ChapterSuggestion() => 'chapter',
          AvailableLesson() => 'available',
        };

    test('every event is a StudyGoEvent and can be switched on', () {
      final events = <StudyGoEvent>[
        attempt(),
        outcome(),
        topic(),
        profile(),
        lesson(),
        suggestion(),
        chapter(),
        available(),
      ];
      expect(events.map(kindOf).toList(), [
        'attempt',
        'question',
        'topic',
        'profile',
        'lesson',
        'suggestion',
        'chapter',
        'available',
      ]);
    });

    test('every event carries observedAt and only observedAt in common', () {
      final events = <StudyGoEvent>[
        attempt(),
        outcome(),
        topic(),
        profile(),
        lesson(),
        suggestion(),
        chapter(),
        available(),
      ];
      for (final e in events) {
        expect(e.observedAt, _observedAt, reason: '${e.runtimeType}');
        expect(e.toString(), contains('observed'));
      }
    });

    test('events of different types are never equal to one another', () {
      final events = <StudyGoEvent>[
        attempt(),
        outcome(),
        topic(),
        profile(),
        lesson(),
        suggestion(),
      ];
      expect(events.toSet(), hasLength(events.length));
    });

    // A `const` *instance* cannot be constructed and so cannot be tested:
    // every event requires an observedAt and Dart has no const DateTime. What
    // the const declarations actually buy is the analyzer's guarantee that
    // every field is final and no constructor has a body, which `flutter
    // analyze` checks on every run. The immutability that is observable at
    // runtime is TopicSnapshot's defensive list copy, tested above.
    test('an event can be used as a map key', () {
      final byEvent = {attempt(): 'seen once'};
      expect(byEvent[attempt()], 'seen once');
      expect(byEvent[attempt(percentage: 67)], isNull);
    });
  });
}
