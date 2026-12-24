import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/dashboard/focus.dart';
import 'package:voortgang/dashboard/theme.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/parser/events.dart';
import 'package:voortgang/parser/parser_service.dart';
import 'package:voortgang/store/database.dart';

import '../support/localised.dart';
import '../support/real_fonts.dart';
import '../support/screen_text.dart';

/// The catalogue, from the bytes StudyGo sent to the words on the screen.
///
/// **Every layer of this feature was tested alone and none of them together.**
/// The parser had its own suite, the codec was proved by a hash, the metric
/// had its own, and the widget had its own — and all four can pass while the
/// chain between them is broken. The join in the middle is exactly where this
/// feature is most fragile: the catalogue spells a lesson id `"51"` and the
/// diary spells it `51`, so a coercion lost anywhere between `Parsers` and
/// `MetricsEngine` would show every booked lesson as available again, with
/// four green suites underneath it.
///
/// So this one starts from the real captured response body, stores it as a
/// snapshot the way sync would, parses it the way the app does, reads the
/// events back out of sqlite, builds the report and renders the panel.
///
/// `fixture_wiring_test.dart` makes the same argument for a different seam —
/// it reads source to prove the fixtures pass what the app passes. This one
/// moves data rather than reading source, because a codec that silently
/// dropped a field is not something source-reading can see.
void main() {
  setUpAll(loadRealFonts);

  const engine =
      MetricsEngine(TimeBuckets(FixedOffsetZone(Duration(hours: 2))));

  /// A store holding the real catalogue response, parsed as the app parses it.
  Future<AppDatabase> storeWithTheCatalogue({
    List<StudyGoEvent> alsoHolding = const [],
  }) async {
    final database = AppDatabase(NativeDatabase.memory());

    // Recorded exactly as `SyncService` records it: the full URL, because
    // `RawResponse.endpoint` is what the parser routes on.
    await SnapshotStore(database).record(RawResponse(
      endpoint: 'https://api.studygo.com'
          '${Endpoints.publicLessons(schoolTrack: 'havo', gradeNumber: 1)}',
      statusCode: 200,
      body: File('test/fixtures/public_lessons.json').readAsStringSync(),
      fetchedAt: DateTime.utc(2026, 9, 8, 9),
    ));

    final run = await ParserService(database).parseNew();
    expect(run.eventsWritten, greaterThan(0),
        reason: 'the snapshot must actually have been routed and parsed');

    return database;
  }

  test('the response becomes events in sqlite, through the real router',
      () async {
    final database = await storeWithTheCatalogue();
    addTearDown(database.close);

    final stored = await ParsedEventStore(database).allEvents();
    final lessons = stored.whereType<AvailableLesson>().toList();

    expect(lessons, hasLength(7),
        reason: 'all seven survived the round trip through the store');

    // The fields that exist only on this type. A codec that dropped either
    // would leave the count right and the rows hollow.
    final maths = lessons.firstWhere((l) => l.lessonId == 454);
    expect(maths.durationMinutes, 50);
    expect(maths.lessonType, 'group');
    expect(maths.title, 'Vlakke figuren');
    // Written as `"454"` and read back as an int, across a JSON encode and a
    // sqlite row.
    expect(maths.lessonId, isA<int>());
    expect(maths.startTime, DateTime.utc(2026, 9, 10, 15));
  });

  test('a booked lesson does not also appear as available', () async {
    // The whole point of the id coercion, asserted across every layer at
    // once. Series 454 is in the catalogue; here it is also booked.
    final database = await storeWithTheCatalogue();
    addTearDown(database.close);

    final stored = await ParsedEventStore(database).allEvents();
    final booked = PlannedLesson(
      lessonId: 454,
      scheduledLessonId: 6374,
      title: 'Vlakke figuren',
      subjectId: 28,
      subjectName: 'Wiskunde',
      startTime: DateTime.utc(2026, 9, 10, 15),
      isPlanned: true,
      upcomingCount: 1,
      observedAt: DateTime.utc(2026, 9, 8, 9),
    );

    final reference = DateTime.utc(2026, 9, 8, 12);
    final offered =
        engine.offeredLessons([...stored, booked], reference);

    expect(offered.map((l) => l.lessonId), isNot(contains(454)),
        reason: 'a lesson already booked is not still on offer');
    expect(offered, hasLength(6), reason: 'and the other six are untouched');
  });

  testWidgets('and the lessons reach the screen', (tester) async {
    tester.view.physicalSize = const Size(390 * 2, 3000 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final database = await storeWithTheCatalogue();
    addTearDown(database.close);

    final stored = await ParsedEventStore(database).allEvents();
    final standing =
        engine.standingAt(stored, DateTime.utc(2026, 9, 8, 12));

    await tester.pumpWidget(localisedApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: FocusPanel(standing: standing),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Available to book'));
    await tester.pumpAndSettle();

    final text = screenText(tester);
    // A title from the real payload, and the field only this payload carries.
    expect(text, contains('Vlakke figuren'));
    expect(text, contains('50 min'));
    // The default limit truncates seven, and the panel says so rather than
    // silently showing fewer.
    expect(text, contains('Showing'));
    expect(text, isNot(contains('Nothing else on offer')));
  });
}
