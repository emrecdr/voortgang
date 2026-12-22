import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/dashboard/dashboard_loader.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/reports.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/parser/parser_service.dart';
import 'package:voortgang/store/database.dart';

/// What stands *now* is what StudyGo's latest answer says, not every answer
/// it ever gave.
///
/// Snapshots are content-addressed, and an event carries the time its body
/// was *first* seen. So when StudyGo serves a body it has served before, no
/// new event appears, and "newest wins" picked the last body that happened to
/// be new. And the lists of what stands now — bookings, offers, suggestions —
/// were built from every response ever stored, so nothing ever left them.
///
/// Driven through the real store, parser and loader, because the defect lived
/// in how the three meet: each was right on its own.
void main() {
  const engine = MetricsEngine(TimeBuckets(FixedOffsetZone.utc));
  const base = StudyGoClient.defaultBaseUrl;

  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> answer(String path, String body, DateTime at) =>
      SnapshotStore(db).record(RawResponse(
          endpoint: '$base$path', statusCode: 200, body: body, fetchedAt: at));

  Map<String, dynamic> fixture(String name) =>
      jsonDecode(File('test/fixtures/$name.json').readAsStringSync())
          as Map<String, dynamic>;

  Future<StandingMetrics> standingAt(DateTime reference) async {
    await ParserService(db).parseNew();
    final data = await DashboardLoader(db).load();
    return engine.standingAt(data.events, reference, current: data.current);
  }

  test("StudyGo's streak is what it said last, as of when it said it",
      () async {
    // A count of 0, then a streak, then back to 0 — the same
    // bytes as the first answer, so no new event: "newest" was the 1.
    String profile(int count, bool active) =>
        jsonEncode(fixture('get_user_data')
          ..['streak'] = {'count': count, 'is_active': active});
    final t0 = DateTime.utc(2026, 9, 1, 18);
    final t1 = DateTime.utc(2026, 9, 2, 18);
    final t2 = DateTime.utc(2026, 9, 5, 18);
    await answer('/api/v3/get_user_data', profile(0, false), t0);
    await answer('/api/v3/get_user_data', profile(1, true), t1);
    await answer('/api/v3/get_user_data', profile(0, false), t2);

    final reported =
        (await standingAt(t2.add(const Duration(minutes: 1)))).streak.reported!;

    expect(reported.weeks, 0);
    expect(reported.observedAt, t2,
        reason: 'as of the answer that said it, not the first time it was '
            'said, three days earlier');
  });

  test('an earlier answer this week still counts as StudyGo having counted',
      () async {
    // Active on Tuesday with nothing on record, then an exercise on Sunday
    // (the captured one, 2026-08-23T15:59Z). Sunday's answer alone would look
    // explained by Sunday's exercise.
    String profile(String grade) => jsonEncode(fixture('get_user_data')
      ..['streak'] = {'count': 13, 'is_active': true}
      ..['formatted_grade'] = grade);
    await answer('/api/v3/get_user_data', profile('1 havo'),
        DateTime.utc(2026, 8, 18, 18));
    await answer('/api/v3/get_user_data', profile('2 havo'),
        DateTime.utc(2026, 8, 23, 18));
    await answer(Endpoints.exerciseResults(409016402),
        jsonEncode(fixture('exercise_results')), DateTime.utc(2026, 8, 23, 18));

    final standing = await standingAt(DateTime.utc(2026, 8, 23, 20));

    expect(standing.streak.computed.lastPractisedDay, CalendarDay(2026, 8, 23),
        reason: 'the exercise is on record');
    expect(standing.practiceUnseenThisWeek, isTrue);
  });

  test('a booking StudyGo no longer lists is not shown as booked', () async {
    final booked = jsonEncode(fixture('scheduled_lessons'));
    final cancelled = jsonEncode(fixture('scheduled_lessons')
      ..['planned_lessons'] = <Object>[]
      ..['recommended_lessons'] = <Object>[]);
    // Booked lesson 7 starts 2026-08-26T15:00Z.
    await answer('/api/v3/tutoring/scheduled_lessons', booked,
        DateTime.utc(2026, 8, 25, 14));
    await answer('/api/v3/tutoring/scheduled_lessons', cancelled,
        DateTime.utc(2026, 8, 25, 19));

    final standing = await standingAt(DateTime.utc(2026, 8, 25, 20));

    expect(standing.upcoming, isEmpty);
    expect(standing.tutoringSeen, isTrue,
        reason: 'a household that has had tutoring still gets the lessons '
            'panel, saying nothing is booked');
  });

  test('a booking StudyGo still lists stays', () async {
    // The control: without it, a filter that dropped everything would pass
    // the test above.
    final booked = jsonEncode(fixture('scheduled_lessons'));
    await answer('/api/v3/tutoring/scheduled_lessons', booked,
        DateTime.utc(2026, 8, 25, 14));
    await answer('/api/v3/tutoring/scheduled_lessons', booked,
        DateTime.utc(2026, 8, 25, 19));

    final standing = await standingAt(DateTime.utc(2026, 8, 25, 20));

    expect(standing.upcoming, isNotEmpty);
  });

  test('a failed answer does not take back what stands', () async {
    // A 500 is StudyGo not answering, not StudyGo saying nothing is booked.
    final booked = jsonEncode(fixture('scheduled_lessons'));
    await answer('/api/v3/tutoring/scheduled_lessons', booked,
        DateTime.utc(2026, 8, 25, 14));
    await SnapshotStore(db).record(RawResponse(
        endpoint: '$base/api/v3/tutoring/scheduled_lessons',
        statusCode: 500,
        body: '{"error":"server"}',
        fetchedAt: DateTime.utc(2026, 8, 25, 19)));

    final standing = await standingAt(DateTime.utc(2026, 8, 25, 20));

    expect(standing.upcoming, isNotEmpty);
  });

  test('the chapters suggested are the ones in the latest answer', () async {
    Map<String, Object?> chapter(int id, String title) => {
          'type': 'chapter',
          'id': id,
          'title': title,
          'subject': {'id': 28, 'name': 'Wiskunde'},
          'total_topics_count': 4,
          'finished_topics_count': 1,
        };
    String overview(List<Object?> entries) =>
        jsonEncode(fixture('items_overview')..['to_practice'] = entries);
    // Not in order of id: StudyGo's own order is the one to keep.
    await answer(
        '/api/v3/items_overview',
        overview([chapter(20811, 'Rekenen'), chapter(20814, 'Getallen')]),
        DateTime.utc(2026, 8, 25, 14));
    await answer(
        '/api/v3/items_overview',
        overview([chapter(20814, 'Getallen'), chapter(20812, 'Meten')]),
        DateTime.utc(2026, 8, 25, 19));

    final standing = await standingAt(DateTime.utc(2026, 8, 25, 20));

    expect(standing.suggestedChapters.map((c) => c.title),
        ['Getallen', 'Meten']);
  });

  test('a suggestion StudyGo has withdrawn is no longer suggested', () async {
    final suggested = fixture('items_overview');
    final withdrawn = fixture('items_overview')..['to_practice'] = <Object>[];
    await answer('/api/v3/items_overview', jsonEncode(suggested),
        DateTime.utc(2026, 8, 25, 14));
    await answer('/api/v3/items_overview', jsonEncode(withdrawn),
        DateTime.utc(2026, 8, 25, 19));

    final standing = await standingAt(DateTime.utc(2026, 8, 25, 20));

    expect(standing.notStarted, isEmpty);
  });
}
