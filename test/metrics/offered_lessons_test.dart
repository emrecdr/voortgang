import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/parser/events.dart';

/// The catalogue, minus everything the household has already acted on.
///
/// Two payloads meet here and they spell the same lesson two ways:
/// `tutoring/public/lessons` returns series 51 as `"51"` and
/// `tutoring/scheduled_lessons` returns it as `51`. `Parsers.publicLessons`
/// coerces the first, and **this is the metric that spends the coercion** —
/// without it the two id spaces never join and every booked lesson also shows
/// as available, which is the most convincing kind of wrong: a longer list
/// that looks right.
void main() {
  const amsterdam =
      MetricsEngine(TimeBuckets(FixedOffsetZone(Duration(hours: 2))));
  final reference = DateTime.utc(2026, 9, 8, 12);

  /// [dated] rather than a nullable [startTime], because `?? aDefault` cannot
  /// express "no date" — a null argument silently becomes the default, and
  /// the test that was *about* the undated case quietly tested the ordinary
  /// one and passed.
  AvailableLesson offered({
    int lessonId = 454,
    String title = 'Vlakke figuren',
    DateTime? startTime,
    bool dated = true,
    int upcomingCount = 1,
    DateTime? observedAt,
  }) =>
      AvailableLesson(
        lessonId: lessonId,
        title: title,
        subjectId: 28,
        subjectName: 'Wiskunde',
        durationMinutes: 50,
        lessonType: 'group',
        startTime:
            dated ? (startTime ?? DateTime.utc(2026, 9, 10, 15)) : null,
        upcomingCount: upcomingCount,
        observedAt: observedAt ?? reference,
      );

  PlannedLesson diary({
    required int lessonId,
    required bool isPlanned,
    DateTime? startTime,
    bool dated = true,
  }) =>
      PlannedLesson(
        lessonId: lessonId,
        scheduledLessonId: isPlanned ? 6374 : null,
        title: 'Ruimtefiguren',
        subjectId: 28,
        subjectName: 'Wiskunde',
        startTime:
            dated ? (startTime ?? DateTime.utc(2026, 9, 10, 13)) : null,
        isPlanned: isPlanned,
        upcomingCount: 1,
        observedAt: reference,
      );

  test('a lesson nobody has touched is on offer', () {
    final rows = amsterdam.offeredLessons([offered()], reference);
    expect(rows, hasLength(1));
    expect(rows.single.lessonId, 454);
    expect(rows.single.durationMinutes, 50);
    expect(rows.single.lessonType, 'group');
  });

  group('what is subtracted', () {
    test('a booked lesson is not also available', () {
      // The join the id coercion exists for.
      final rows = amsterdam.offeredLessons([
        offered(lessonId: 51),
        diary(lessonId: 51, isPlanned: true),
      ], reference);
      expect(rows, isEmpty);
    });

    test('a recommended lesson is not also available', () {
      // It already has its own panel. Two headings for one lesson is a
      // reconciliation a parent has to do by hand.
      final rows = amsterdam.offeredLessons([
        offered(lessonId: 7),
        diary(lessonId: 7, isPlanned: false),
      ], reference);
      expect(rows, isEmpty);
    });

    test('a different lesson in the same subject is untouched', () {
      // The subtraction is by series id, not by subject — otherwise booking
      // one maths lesson would hide every other maths lesson on offer.
      final rows = amsterdam.offeredLessons([
        offered(lessonId: 454),
        diary(lessonId: 51, isPlanned: true),
      ], reference);
      expect(rows.single.lessonId, 454);
    });

    // StudyGo repeats a lesson, and its answer can still hold the time that
    // has passed. No list shows that one, so subtracting it took the next
    // date off the screen altogether.
    for (final isPlanned in [true, false]) {
      test(
          'a ${isPlanned ? 'booking' : 'recommendation'} that has passed '
          'does not hide the next date', () {
        final rows = amsterdam.offeredLessons([
          offered(lessonId: 51),
          diary(
            lessonId: 51,
            isPlanned: isPlanned,
            startTime: reference.subtract(const Duration(days: 7)),
          ),
        ], reference);
        expect(rows.single.lessonId, 51);
      });
    }

    test('a recommendation without a date does not hide one with a date', () {
      final rows = amsterdam.offeredLessons([
        offered(lessonId: 51),
        diary(lessonId: 51, isPlanned: false, dated: false),
      ], reference);
      expect(rows.single.lessonId, 51);
    });

    test('a booking without a date still does', () {
      // The card says nobody has signed up.
      final rows = amsterdam.offeredLessons([
        offered(lessonId: 51),
        diary(lessonId: 51, isPlanned: true, dated: false),
      ], reference);
      expect(rows, isEmpty);
    });
  });

  group('time', () {
    test('a lesson in the past is gone', () {
      final rows = amsterdam.offeredLessons(
        [offered(startTime: reference.subtract(const Duration(days: 1)))],
        reference,
      );
      expect(rows, isEmpty);
    });

    test('a lesson under way is kept, like a booked one', () {
      // `inProgressGrace`, for the same reason the diary applies it: a lesson
      // that started nine minutes ago is the most relevant row on the screen.
      final rows = amsterdam.offeredLessons(
        [offered(startTime: reference.subtract(const Duration(minutes: 9)))],
        reference,
      );
      expect(rows, hasLength(1));
    });

    test('a lesson with no date cannot be placed and is dropped', () {
      // The same rule `upcomingLessons` follows, and for the same reason: a
      // list ordered by time cannot hold an entry with no time. Every
      // catalogue row observed so far has one, so this is a guard rather than
      // a case seen in the wild.
      final undated = offered(dated: false);
      // The control on the control: prove the fixture is actually undated
      // before asserting the metric drops it. `startTime: null` through a
      // `??` default is not.
      expect(undated.startTime, isNull);

      expect(amsterdam.offeredLessons([undated], reference), isEmpty);
    });
  });

  test('the newest observation of a series wins', () {
    // A re-sync moves a series' next occurrence forward. The later reading
    // replaces the earlier one rather than joining it, or the list would grow
    // a duplicate every sync.
    final rows = amsterdam.offeredLessons([
      offered(
        startTime: DateTime.utc(2026, 9, 10, 15),
        observedAt: reference.subtract(const Duration(days: 2)),
      ),
      offered(
        startTime: DateTime.utc(2026, 9, 17, 15),
        observedAt: reference,
      ),
    ], reference);

    expect(rows, hasLength(1));
    expect(rows.single.startsAt, DateTime.utc(2026, 9, 17, 15));
  });

  test('soonest first, and ties broken so the order is total', () {
    // The capture has two lessons at 15:00 on 10 September — "The world
    // around you" and "Vlakke figuren". Without a tiebreak their order is
    // whatever the map iteration gives, and a rebuild could swap them.
    final rows = amsterdam.offeredLessons([
      offered(lessonId: 454, startTime: DateTime.utc(2026, 9, 10, 15)),
      offered(lessonId: 19, startTime: DateTime.utc(2026, 9, 10, 15)),
      offered(lessonId: 2, startTime: DateTime.utc(2026, 9, 9, 16)),
    ], reference);

    expect(rows.map((r) => r.lessonId), [2, 19, 454]);
  });

  test('the clock time is the household\'s zone, not UTC', () {
    // The capture that started this: StudyGo sends
    // `2026-09-10T16:00:00.000Z` and StudyGo's own card renders 18:00,
    // because the household is on Amsterdam time. The engine here is +2, so
    // the metric must say 18:00 and the raw instant must stay 16:00Z.
    //
    // Asserted at this layer rather than on the widget because this is where
    // the zone lives — a screen has none, which is why `clockTime` takes two
    // ints and `TimeBuckets.clockAt` produces them.
    final rows = amsterdam.offeredLessons(
      [offered(startTime: DateTime.utc(2026, 9, 10, 16))],
      reference,
    );

    expect(rows.single.startsAtClock, (hour: 18, minute: 0));
    expect(rows.single.startsAt, DateTime.utc(2026, 9, 10, 16),
        reason: 'the instant itself is untouched');
  });

  test('a lesson that crosses midnight locally lands on the local day', () {
    // 23:30Z on the 9th is 01:30 on the 10th in Amsterdam. The day and the
    // clock have to agree with each other, or a parent reads "Tomorrow" next
    // to a time that belongs to the day after.
    final rows = amsterdam.offeredLessons(
      [offered(startTime: DateTime.utc(2026, 9, 9, 23, 30))],
      reference,
    );

    expect(rows.single.startsAtClock, (hour: 1, minute: 30));
    expect(rows.single.startsOn, CalendarDay(2026, 9, 10));
  });

  test('an empty stream is an empty list', () {
    expect(amsterdam.offeredLessons(const [], reference), isEmpty);
  });

  group('whether the account has any tutoring at all', () {
    test('no lesson of any kind means none', () {
      expect(amsterdam.standingAt(const [], reference).tutoringSeen, isFalse);
    });

    test('a lesson merely on offer counts', () {
      // The child has booked nothing and StudyGo has suggested nothing, but
      // tutoring plainly exists for his year — so "nothing booked" is an
      // answer worth showing him.
      expect(amsterdam.standingAt([offered()], reference).tutoringSeen, isTrue);
    });

    test('a booking counts', () {
      expect(
          amsterdam
              .standingAt([diary(lessonId: 51, isPlanned: true)], reference)
              .tutoringSeen,
          isTrue);
    });

    test('a lesson long past still counts', () {
      // The case that rules out deriving this from the lists being empty:
      // both are filtered to the future, so a household mid-term-break would
      // lose the sections and get them back, which reads as breakage.
      final standing = amsterdam.standingAt(
        [offered(startTime: reference.subtract(const Duration(days: 60)))],
        reference,
      );
      expect(standing.offered, isEmpty, reason: 'nothing upcoming');
      expect(standing.tutoringSeen, isTrue, reason: 'but tutoring is a thing');
    });

    test('practice alone does not count', () {
      // The negative control: a store full of exercises and no lessons is
      // exactly the household this hides the sections from.
      final standing = amsterdam.standingAt([
        ExerciseAttempt(
          exerciseId: 1,
          topicId: 2,
          topicTitle: 't',
          chapterId: null,
          chapterTitle: null,
          subjectId: 28,
          subjectName: 'Wiskunde',
          finishedAt: reference,
          elapsedSeconds: 60,
          questionsTotal: 10,
          correctCount: 9,
          incorrectCount: 1,
          percentage: 90,
          localizedGrade: null,
          targetGrade: null,
          observedAt: reference,
        ),
      ], reference);
      expect(standing.tutoringSeen, isFalse);
    });
  });

  test('it reaches the standing report', () {
    // The wiring, not the rule. A metric nothing assembles is a metric no
    // screen can render.
    final standing = amsterdam.standingAt([offered()], reference);
    expect(standing.offered, hasLength(1));
    expect(standing.upcoming, isEmpty,
        reason: 'a catalogue entry is not a diary entry');
  });
}
