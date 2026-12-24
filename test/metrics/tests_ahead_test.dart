import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/metrics/trend_types.dart';
import 'package:voortgang/parser/events.dart';

import 'time_buckets_test.dart' show EuropeAmsterdam;

/// A test at school, by the day a parent entered.
void main() {
  const engine = MetricsEngine(TimeBuckets(EuropeAmsterdam()));
  final reference = DateTime.utc(2026, 12, 24, 17);
  final today = CalendarDay(2026, 12, 24);

  ChapterSuggestion chapter(int id, String title, {int? done, DateTime? at}) =>
      ChapterSuggestion(
        chapterId: id,
        title: title,
        subjectId: 28,
        subjectName: 'Wiskunde',
        finishedTopics: done,
        totalTopics: done == null ? null : 8,
        observedAt: at ?? DateTime.utc(2026, 12, 20),
      );

  ExerciseAttempt chapterTest(int chapterId, DateTime finishedAt,
          {int? topicId}) =>
      ExerciseAttempt(
        exerciseId: finishedAt.day,
        topicId: topicId,
        topicTitle: topicId == null ? null : 'Breuken',
        chapterId: chapterId,
        chapterTitle: 'Getallen',
        subjectId: 28,
        subjectName: 'Wiskunde',
        finishedAt: finishedAt,
        elapsedSeconds: 600,
        questionsTotal: 10,
        correctCount: 7,
        incorrectCount: 3,
        percentage: 70,
        localizedGrade: null,
        targetGrade: null,
        observedAt: finishedAt,
      );

  List<ChapterTestAhead> ahead(
    List<StudyGoEvent> events,
    Map<int, CalendarDay> dates, {
    Map<StudyGoEvent, DateTime>? current,
  }) =>
      engine.testsAhead(
          events, engine.standingAt(events, reference, current: current),
          dates: dates);

  test('says how long there is, and how far he is', () {
    final test = ahead(
      [chapter(1, 'Getallen', done: 3)],
      {1: today.addDays(6)},
    ).single;

    expect(test.title, 'Getallen');
    expect(test.subjectName, 'Wiskunde');
    expect(test.on, CalendarDay(2026, 12, 30));
    expect(test.daysUntil, 6);
    expect((test.finishedTopics, test.totalTopics), (3, 8));
    expect(test.testedOn, isNull);
  });

  test('stands through the day itself, and is gone the day after', () {
    final events = [chapter(1, 'Getallen'), chapter(2, 'Lijnen')];

    expect(ahead(events, {1: today, 2: today.addDays(-1)}).map((t) => t.title),
        ['Getallen']);
  });

  test('soonest first', () {
    final events = [chapter(1, 'Getallen'), chapter(2, 'Lijnen')];

    expect(
        ahead(events, {1: today.addDays(9), 2: today.addDays(2)})
            .map((t) => t.title),
        ['Lijnen', 'Getallen']);
  });

  test('names the last chapter test he did, and only of that chapter', () {
    final events = [
      chapter(1, 'Getallen'),
      chapter(2, 'Lijnen'),
      chapterTest(1, DateTime.utc(2026, 12, 11, 16)),
      chapterTest(1, DateTime.utc(2026, 11, 30, 16)),
    ];
    final tests =
        ahead(events, {1: today.addDays(1), 2: today.addDays(2)});

    expect(tests.first.testedOn, CalendarDay(2026, 12, 11));
    expect(tests.last.testedOn, isNull);
  });

  test('an exercise on one of its topics is not the chapter test', () {
    final events = [
      chapter(1, 'Getallen'),
      chapterTest(1, DateTime.utc(2026, 12, 11, 16), topicId: 5),
    ];

    expect(ahead(events, {1: today.addDays(1)}).single.testedOn, isNull);
  });

  test('a chapter StudyGo stopped suggesting keeps its date and loses its '
      'count', () {
    // Nobody counts for it any more, and the last count would read as today's.
    final old = chapter(1, 'Getallen', done: 3);
    final other = chapter(2, 'Lijnen', done: 1);

    final test = ahead([old, other], {1: today.addDays(6)},
        current: {other: reference}).single;

    expect(test.title, 'Getallen');
    expect(test.finishedTopics, isNull);
    expect(test.totalTopics, isNull);
  });

  test('a date for a chapter the record does not know is left out', () {
    expect(ahead([chapter(1, 'Getallen')], {9: today.addDays(6)}), isEmpty);
  });

  test('a test can be about any chapter on record, the suggested ones first',
      () {
    final gone = chapter(1, 'Getallen', at: DateTime.utc(2026, 12, 22));
    final suggested = chapter(2, 'Lijnen');
    final events = [
      gone,
      suggested,
      // The same chapter, practised: once is enough.
      chapterTest(1, DateTime.utc(2026, 12, 11, 16)),
      ExerciseAttempt(
        exerciseId: 77,
        topicId: 5,
        topicTitle: 'Het skelet',
        chapterId: 3,
        chapterTitle: 'Stevigheid',
        subjectId: 30,
        subjectName: 'Biologie',
        finishedAt: DateTime.utc(2026, 12, 23, 16),
        elapsedSeconds: 60,
        questionsTotal: 2,
        correctCount: 2,
        incorrectCount: 0,
        percentage: 100,
        localizedGrade: null,
        targetGrade: null,
        observedAt: DateTime.utc(2026, 12, 23, 16),
      ),
    ];
    final standing =
        engine.standingAt(events, reference, current: {suggested: reference});

    expect(
        engine.knownChapters(events, standing).map((c) => (c.id, c.title)),
        [(2, 'Lijnen'), (3, 'Stevigheid'), (1, 'Getallen')]);
  });
}
