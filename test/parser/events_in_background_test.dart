import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/parser/events.dart';
import 'package:voortgang/parser/parser_service.dart';
import 'package:voortgang/store/database.dart';
import 'package:voortgang/store/database_file.dart';

/// Reading the history off the UI isolate, for the store that already has
/// one of its own.
///
/// Through the real opener, because what decides it is how that opener
/// connects: the in-memory stores the rest of the suite uses must stay
/// inline, since fake time cannot wait for an isolate.
void main() {
  const base = StudyGoClient.defaultBaseUrl;
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('events_bg'));
  tearDown(() => dir.deleteSync(recursive: true));

  Map<String, dynamic> fixture(String name) =>
      jsonDecode(File('test/fixtures/$name.json').readAsStringSync())
          as Map<String, dynamic>;

  test('only the store the app opens has an isolate of its own', () async {
    final onDisk = openAppDatabaseAt(File('${dir.path}/store.sqlite'));
    final inMemory = AppDatabase(NativeDatabase.memory());
    addTearDown(onDisk.close);
    addTearDown(inMemory.close);

    expect(await onDisk.hasOwnIsolate, isTrue);
    expect(await inMemory.hasOwnIsolate, isFalse);
  });

  test('reads the same history elsewhere, current facts told apart by identity',
      () async {
    final db = openAppDatabaseAt(File('${dir.path}/store.sqlite'));
    addTearDown(db.close);

    // The same bookings in two answers that differ elsewhere, recorded in the
    // same instant: an event carries its snapshot's time, so these are two
    // sets of *equal* events from two snapshots, and only the second answer
    // is current. An equality map on the way back would call both current.
    final booked = fixture('scheduled_lessons');
    final earlier = Map<String, dynamic>.of(booked)..['seen'] = 'first';
    for (final body in [earlier, booked]) {
      await SnapshotStore(db).record(RawResponse(
          endpoint: '$base/api/v3/tutoring/scheduled_lessons',
          statusCode: 200,
          body: jsonEncode(body),
          fetchedAt: DateTime.utc(2026, 8, 25, 19)));
    }
    await ParserService(db).parseNew();

    final (:events, :current) = await ParsedEventStore(db)
        .allEventsWithCurrent(MetricsEngine.standsNow);

    expect(events, await ParsedEventStore(db).allEvents());
    final planned = events.whereType<PlannedLesson>().toList();
    expect(planned, hasLength(greaterThanOrEqualTo(2)));
    expect(planned.toSet(), hasLength(planned.length ~/ 2),
        reason: 'each booking twice, once per answer, equal');
    expect(current.keys.whereType<PlannedLesson>(),
        hasLength(planned.length ~/ 2),
        reason: 'only the later answer is current');
    expect(
        current.keys.every((key) => events.any((e) => identical(e, key))),
        isTrue,
        reason: 'the keys are the very events in the list, not copies');
    expect(planned.take(planned.length ~/ 2).where(current.containsKey),
        isEmpty,
        reason: "the earlier answer's equal copies are not current");
  });
}
