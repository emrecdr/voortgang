import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/dashboard/dashboard_loader.dart';
import 'package:voortgang/metrics/goal.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/parser/parser_service.dart';
import 'package:voortgang/store/database.dart';

import '../support/seed_snapshot.dart';
import '../support/seeded_database.dart';

/// The dashboard's one read of the store, asserted without a widget.
///
/// **That is the point of it existing.** These rules — that a failure becomes
/// a type before anything can render it, that the settings and the events
/// come from the same read — used to live inside a twelve-hundred-line
/// `State`, reachable only by pumping a screen with a database under it. A
/// test could confirm what appeared; it could not confirm what was *not*
/// allowed to appear.
void main() {
  test('reads the events and the settings together', () async {
    // One read answers both, which is what stops the header rendering a goal
    // against a stale event list.
    final database = await databaseWithOneAttempt(DateTime.utc(2026, 9, 1));
    addTearDown(database.close);
    await PreferencesStore(database).setPracticeGoal(PracticeGoal(4));

    final data = await DashboardLoader(database).load();

    expect(data.failed, isFalse);
    expect(data.events, hasLength(1));
    expect(data.goal?.daysPerWeek, 4);
  });

  test('reads the test dates, and drops one that is not a date', () async {
    final database = await databaseWithOneAttempt(DateTime.utc(2026, 9, 1));
    addTearDown(database.close);
    await PreferencesStore(database).setTestDate(1, CalendarDay(2026, 12, 30));
    await database.customStatement(
        "INSERT INTO test_dates (chapter_id, day) VALUES (2, 'Thursday')");

    final data = await DashboardLoader(database).load();

    expect(data.testDates, {1: CalendarDay(2026, 12, 30)});
  });

  group('practice that could not be read', () {
    final fetched = DateTime.utc(2026, 9, 1);

    Future<bool> unreadAfter(
        Future<void> Function(
                Future<void> Function(String, String, DateTime, {int status}))
            fetch) async {
      final database = await databaseWithOneAttempt(fetched);
      addTearDown(database.close);
      Future<void> store(String path, String body, DateTime at,
              {int status = 200}) =>
          seedSnapshot(database,
              endpoint: StudyGoClient.addressOf(path),
              body: body,
              statusCode: status,
              fetchedAt: at);
      await seedPracticeList(database, fetched);
      await fetch(store);
      await ParserService(database).parseNew();
      return (await DashboardLoader(database).load()).practiceUnread;
    }

    final topic = Endpoints.topic(1620);
    final good = File('test/fixtures/topic_detail.json').readAsStringSync();
    final changed = good.replaceAll('"title"', '"name"');

    test('is reported, for a topic and for an exercise', () async {
      expect(await unreadAfter((fetch) => fetch(topic, good, fetched)), isFalse);
      expect(
          await unreadAfter((fetch) => fetch(topic, changed, fetched)), isTrue);
      expect(
          await unreadAfter((fetch) => fetch(
              Endpoints.exerciseResults(1), '{"exercise":{}}', fetched)),
          isTrue);
    });

    test('is not an exercise that was counted all the same', () async {
      // An odd grade is written down for Diagnostics. The attempt is there.
      final results =
          File('test/fixtures/exercise_results.json').readAsStringSync();
      final odd = results.replaceFirst(
          RegExp('"localized_grade": *"[^"]*"'), '"localized_grade": 7');
      expect(odd, isNot(results));
      expect(
          await unreadAfter(
              (fetch) => fetch(Endpoints.exerciseResults(1), odd, fetched)),
          isFalse);
    });

    test('is over once the same page reads well again', () async {
      expect(await unreadAfter((fetch) async {
        await fetch(topic, changed, fetched);
        await fetch(topic, good, fetched.add(const Duration(hours: 1)));
      }), isFalse);
    });

    test('and once it reads as it did before, which stores nothing new',
        () async {
      expect(await unreadAfter((fetch) async {
        await fetch(topic, good, fetched);
        await fetch(topic, changed, fetched.add(const Duration(hours: 1)));
        await fetch(topic, good, fetched.add(const Duration(hours: 2)));
      }), isFalse);
    });

    test('is not over because the page has gone since', () async {
      expect(await unreadAfter((fetch) async {
        await fetch(topic, changed, fetched);
        await fetch(topic, '{"error":"404"}',
            fetched.add(const Duration(hours: 1)), status: 404);
      }), isTrue);
    });

    test('is not brought up for good over one old exercise', () async {
      expect(await unreadAfter((fetch) async {
        await fetch(topic, changed, fetched);
        await fetch(Endpoints.recentItems, '{"recent_items":[]}',
            fetched.add(const Duration(days: 15)));
      }), isFalse);
    });

    test('is not the lessons, which are no practice', () async {
      expect(
          await unreadAfter(
              (fetch) => fetch(Endpoints.scheduledLessons, '{}', fetched)),
          isFalse);
    });
  });

  test('an unset goal is null rather than zero', () async {
    // Zero days is not a goal anybody set, and storing the absence of one as
    // a number invites arithmetic on it.
    final database = await databaseWithOneAttempt(DateTime.utc(2026, 9, 1));
    addTearDown(database.close);

    final data = await DashboardLoader(database).load();

    expect(data.goal, isNull);
    expect(data.nestwatchLinked, isFalse);
  });

  test('a store that cannot be read yields a type, never the exception',
      () async {
    // **The rule this class exists to make unbreakable.** `EventCodec.decode`
    // calls `jsonDecode` on a payload; Dart's `FormatException` quotes the
    // source it choked on; and that source is the column holding free text a
    // child typed into an exercise. One corrupt byte once printed a child's
    // answer onto the parent's dashboard.
    //
    // A corrupt payload rather than a closed connection, because this is the
    // failure the rule was written for: the free text is *in* the payload, so
    // the exception that quotes it is the one a real store produces.
    final database = await databaseWithOneAttempt(DateTime.utc(2026, 9, 1));
    addTearDown(database.close);
    await database.customStatement(
      "update parsed_events set payload = 'de-afstand-van-een-punt'",
    );

    final data = await DashboardLoader(database).load();

    expect(data.failed, isTrue);
    expect(data.errorType, isNotNull);
    // A type name has no spaces in it. An exception's `toString()` does, and
    // that is exactly the thing that must never reach here.
    expect(data.errorType, isNot(contains(' ')));
    expect(data.events, isEmpty);
  });

  test('survives a payload that parses but is the wrong shape', () async {
    // A different failure from the one above, and the screen has no try/catch
    // any more: if this class can throw, a bad row takes the app down instead
    // of explaining itself. Valid JSON, so `jsonDecode` succeeds and the
    // codec is what objects.
    final database = await databaseWithOneAttempt(DateTime.utc(2026, 9, 1));
    addTearDown(database.close);
    await database.customStatement(
      "update parsed_events set payload = '[]'",
    );

    await expectLater(DashboardLoader(database).load(), completes);
    expect((await DashboardLoader(database).load()).failed, isTrue);
  });
}
