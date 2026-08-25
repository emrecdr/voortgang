import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:studygo_tracker/api/endpoints.dart';
import 'package:studygo_tracker/api/studygo_client.dart';
import 'package:studygo_tracker/main.dart';
import 'package:studygo_tracker/parser/parser_service.dart';
import 'package:studygo_tracker/session/session_cookies.dart';
import 'package:studygo_tracker/store/database.dart';

/// The debug shell's parse panel, driven end to end.
///
/// Everything this panel needs is a database, so unlike the sync panel there
/// is nothing here to fake: an in-memory `AppDatabase` seeded through
/// `SnapshotStore` is exactly what the real one reads. That is not a testing
/// convenience, it is the property the panel exists to demonstrate — parsing
/// is a pure function of stored bodies, so it needs no session, no network and
/// no platform.
///
/// Two tests here carry more weight than the rest. One asserts that a child's
/// typed answer cannot reach the screen even though the panel is rendering the
/// output of the parser that stores it. The other asserts that a parse and a
/// sync cannot both hold the store, in both directions, because a lock that
/// only works one way is a lock that does not work.
///
/// Nothing here touches the network.
void main() {
  late AppDatabase database;
  late SnapshotStore store;

  setUp(() {
    database = AppDatabase.memory();
    store = SnapshotStore(database);
  });
  tearDown(() => database.close());

  const exerciseId = 409016402;
  const topicId = 1620;
  final fetchedAt = DateTime.utc(2026, 8, 25, 12);

  String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

  Future<int> record(String endpoint, String body, {int status = 200}) =>
      store.record(RawResponse(
        endpoint: endpoint,
        statusCode: status,
        body: body,
        fetchedAt: fetchedAt,
      ));

  /// A questions body whose one answer is [answer].
  ///
  /// Built rather than taken from the fixture because the redaction test needs
  /// a string it can prove is absent from the screen, and "4mm" — what the
  /// real capture contains — is short enough to appear by coincidence.
  String questionsBodyAnswering(String answer) => jsonEncode({
        'questions': [
          {
            'id': 446784,
            'type': 'Question::OpenQuestionMultipleAnswers',
            'title': 'Bereken de afstand',
            'skipped': false,
            'given_answers': [
              {'is_correct': false, 'answer_text': answer},
            ],
            'answers': [
              {'id': 6619502, 'is_correct': true, 'answer_display': '40'},
            ],
          },
        ],
      });

  /// One snapshot of each of four endpoints, which between them yield one
  /// event of four of the six types.
  Future<void> seedFourEventTypes({String answer = 'four millimetres'}) async {
    await record(Endpoints.userData, fixture('get_user_data.json'));
    await record(
        Endpoints.exerciseResults(exerciseId), fixture('exercise_results.json'));
    await record(
        Endpoints.exerciseQuestions(exerciseId), questionsBodyAnswering(answer));
    await record(Endpoints.topic(topicId), fixture('topic_detail.json'));
  }

  Future<void> pumpPanel(
    WidgetTester tester, {
    bool useDatabase = true,
    ValueNotifier<StoreJob?>? busy,
  }) {
    return tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ParsePanel(
            database: useDatabase ? database : null,
            busy: busy,
          ),
        ),
      ),
    ));
  }

  /// Every string currently on screen, joined.
  ///
  /// Reads the rendered tree rather than the state object, for the same reason
  /// `sync_panel_test.dart` does: "can an answer reach the screen" is only
  /// answerable about what is actually painted.
  String screenText(WidgetTester tester) {
    final found = <String>[];
    for (final widget in tester.allWidgets) {
      if (widget is Text) {
        final data = widget.data;
        if (data != null) found.add(data);
        final span = widget.textSpan;
        if (span != null) found.add(span.toPlainText());
      } else if (widget is SelectableText) {
        final data = widget.data;
        if (data != null) found.add(data);
      } else if (widget is EditableText) {
        found.add(widget.controller.text);
      }
    }
    return found.join('\n');
  }

  ElevatedButton parseButton(WidgetTester tester) =>
      tester.widget<ElevatedButton>(find.byType(ElevatedButton));

  FilledButton replayButton(WidgetTester tester) => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Replay all'));

  group('when parsing cannot run', () {
    testWidgets('an unopened store disables both buttons and says why',
        (tester) async {
      await pumpPanel(tester, useDatabase: false);

      expect(parseButton(tester).onPressed, isNull);
      expect(replayButton(tester).onPressed, isNull);
      expect(screenText(tester), contains('not open'));
    });

    testWidgets('a running sync disables both buttons and names the holder',
        (tester) async {
      final busy = ValueNotifier<StoreJob?>(StoreJob.sync);
      addTearDown(busy.dispose);
      await pumpPanel(tester, busy: busy);

      expect(parseButton(tester).onPressed, isNull,
          reason: 'a parse racing a sync would read snapshots the sync is '
              'still appending to');
      expect(replayButton(tester).onPressed, isNull);
      // "The button is grey" and "a sync is running" are different amounts of
      // information, and only the second tells you to wait rather than to file
      // a bug.
      expect(screenText(tester), contains('A sync is running'));

      // Releasing the lock re-enables them with no other change.
      busy.value = null;
      await tester.pump();
      expect(parseButton(tester).onPressed, isNotNull);
      expect(replayButton(tester).onPressed, isNotNull);
    });

    testWidgets('a running parse disables the sync panel too', (tester) async {
      // The other direction of the same lock. Asserted through the sync panel
      // because that is where it has to hold: a lock that only stops the
      // second job from starting stops nothing.
      final busy = ValueNotifier<StoreJob?>(StoreJob.parse);
      addTearDown(busy.dispose);

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SyncPanel(
              session: const SessionCookies({StudyGoClient.authCookieName: 'x'}),
              database: database,
              httpClient: _NeverCalledClient(),
              busy: busy,
            ),
          ),
        ),
      ));

      expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
          isNull);
      // Store stats too: a select issued during replayAll's single write
      // transaction queues rather than fails, and a button that does nothing
      // for two minutes looks broken.
      expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
          isNull);
      expect(screenText(tester), contains('A parse is running'));
    });
  });

  group('a completed parse', () {
    testWidgets('runs with no session at all and reports what it produced',
        (tester) async {
      // There is no session in this test, and no way to supply one: ParsePanel
      // takes no session parameter. That is the assertion — a parser fix has
      // to be applicable to history captured under a login that expired long
      // ago, which is only true if parsing never needs one.
      await seedFourEventTypes();
      await pumpPanel(tester);

      await tester.tap(find.text('Parse now'));
      await tester.pumpAndSettle();

      final text = screenText(tester);
      expect(text, contains('snapshots parsed 4'));
      expect(text, contains('events written 4'));
      expect(text, contains('failures recorded 0'));
      expect(text, contains('parser v${ParserVersion.current}'));
      expect(text, contains('incremental'));
      expect(text, contains('Parse finished in'));
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('a second press is idempotent and says so', (tester) async {
      await seedFourEventTypes();
      await pumpPanel(tester);

      await tester.tap(find.text('Parse now'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Parse now'));
      await tester.pumpAndSettle();

      // Nothing left unparsed at this version, so the run costs nothing and
      // writes nothing — visible on screen rather than merely true.
      expect(screenText(tester), contains('snapshots parsed 0'));
      expect(screenText(tester), contains('events written 0'));
    });

    testWidgets('takes the shared lock and gives it back', (tester) async {
      final busy = ValueNotifier<StoreJob?>(null);
      addTearDown(busy.dispose);
      final seen = <StoreJob?>[];
      busy.addListener(() => seen.add(busy.value));

      await seedFourEventTypes();
      await pumpPanel(tester, busy: busy);

      await tester.tap(find.text('Parse now'));
      await tester.pumpAndSettle();

      // Recorded through a listener rather than sampled mid-run: an in-memory
      // parse of four snapshots can finish inside a single pump, and a test
      // that raced it would pass or fail on timing rather than on behaviour.
      expect(seen, [StoreJob.parse, null]);
      expect(parseButton(tester).onPressed, isNotNull);
    });

    testWidgets('no child answer text can reach the screen', (tester) async {
      const answer = 'twelve-point-five centimetres exactly';
      await seedFourEventTypes(answer: answer);
      await pumpPanel(tester);

      await tester.tap(find.text('Parse now'));
      await tester.pumpAndSettle();

      final text = screenText(tester);
      expect(text, isNot(contains(answer)),
          reason: 'the panel renders the output of the parser that stores a '
              'child\'s handwriting, and must never render the handwriting');
      // Not a vacuous pass: the outcome carrying that answer was parsed and
      // counted.
      expect(text, contains('events written 4'));
    });
  });

  group('parse failures', () {
    testWidgets('name the endpoint, the path and the reason', (tester) async {
      // An endpoint nobody routes: a gap rather than a decision, and the one
      // thing `_parseOne` records as a failure without a malformed body.
      await record('/api/v3/something_new', '{"a": 1}');
      await pumpPanel(tester);

      await tester.tap(find.text('Parse now'));
      await tester.pumpAndSettle();

      final text = screenText(tester);
      expect(text, contains('failures recorded 1'));
      expect(text, contains('1 parse failure on record'));
      expect(text, contains('/api/v3/something_new'));
      expect(text, contains('(endpoint)'));
      expect(text, contains('no parser is registered'));
    });

    testWidgets('a renamed field is loud and names the field', (tester) async {
      // The scenario spec §10 is written for: StudyGo renames a field and the
      // user must SEE it rather than watch a chart quietly empty.
      final renamed = jsonDecode(fixture('exercise_results.json')) as Map;
      (renamed['exercise'] as Map).remove('finished_at');
      await record(
          Endpoints.exerciseResults(exerciseId), jsonEncode(renamed));
      await pumpPanel(tester);

      await tester.tap(find.text('Parse now'));
      await tester.pumpAndSettle();

      final text = screenText(tester);
      expect(text, contains('StudyGo may have changed a field'));
      expect(text, contains('finished_at'));
    });

    testWidgets('one broken field across many exercises is one grouped line',
        (tester) async {
      // Thirty exercises, all missing the same field. Rendered one row per
      // failure this is a wall of text whose length depends on how much
      // history you have rather than on how much is wrong.
      final broken = jsonDecode(fixture('exercise_results.json')) as Map;
      (broken['exercise'] as Map).remove('finished_at');
      for (var i = 0; i < 30; i++) {
        await record(Endpoints.exerciseResults(500000000 + i),
            jsonEncode(broken..['nonce'] = i));
      }
      await pumpPanel(tester);

      await tester.tap(find.text('Parse now'));
      await tester.pumpAndSettle();

      final text = screenText(tester);
      expect(text, contains('30 parse failures on record'));
      expect(text, contains('30 rows, 1 shape'));
      // The ids are normalised out of the endpoint so the thirty collapse to
      // one shape, and the count becomes the headline.
      expect(text, contains('30 ×'));
      expect(text, contains('/api/v3/public/exercises/{id}/results'));
      // `v3` is a name, not an identity, and must survive normalisation.
      expect(text, isNot(contains('/api/v{id}/')));
      // One exact snapshot id is kept, because only an exact one can be looked
      // up in the stored body.
      expect(text, contains('e.g. snapshot'));
    });

    testWidgets('more shapes than fit are counted rather than listed',
        (tester) async {
      // Twenty distinct unrouted endpoints — twenty distinct shapes, since
      // nothing normalises a differing path segment away.
      for (var i = 0; i < 20; i++) {
        await record('/api/v3/unrouted_$i', '{}');
      }
      await pumpPanel(tester);

      await tester.tap(find.text('Parse now'));
      await tester.pumpAndSettle();

      final text = screenText(tester);
      expect(text, contains('20 rows, 20 distinct shapes, showing 12'));
      expect(text, contains('8 further shapes, 8 rows, not shown'));
    });
  });

  group('replay', () {
    testWidgets('asks before rebuilding, and cancelling changes nothing',
        (tester) async {
      await seedFourEventTypes();
      await pumpPanel(tester);

      await tester.tap(find.text('Replay all'));
      await tester.pumpAndSettle();

      expect(find.text('Rebuild every derived event?'), findsOneWidget);
      // The dialog is the only place with room to say that the captured
      // bodies are not at risk, which is the fact that turns an alarming
      // button into a safe one.
      expect(screenText(tester), contains('append-only'));
      expect(screenText(tester), contains('4 stored response bodies'));

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Rebuild every derived event?'), findsNothing);
      expect(screenText(tester), isNot(contains('Parse finished in')),
          reason: 'cancel must not have run anything');
      expect(await database.select(database.parsedEvents).get(), isEmpty);
    });

    testWidgets('Parse now says when it had to rebuild instead of add',
        (tester) async {
      // The one case where the button does something other than what it says.
      // `parseNew()` finding rows from another parser version has no honest
      // choice but to replay, and that is exactly what a parser fix looks like
      // taking effect — so the screen must say it happened rather than report
      // a suspiciously expensive incremental run.
      await seedFourEventTypes();
      await ParserService(database, version: 99).parseNew();
      await pumpPanel(tester);

      await tester.tap(find.text('Parse now'));
      await tester.pumpAndSettle();

      final text = screenText(tester);
      expect(text, contains('rebuilt rather than added to'));
      expect(text, contains('full replay'));
      expect(text, contains('parser v${ParserVersion.current}'));
      expect(text, contains('events written 4'));
    });

    testWidgets('confirming rebuilds everything from the stored bodies',
        (tester) async {
      await seedFourEventTypes();
      await pumpPanel(tester);

      await tester.tap(find.text('Parse now'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Replay all'));
      await tester.pumpAndSettle();
      // The dialog's confirm button carries the same label as the panel's, so
      // the tap is aimed at the one inside the dialog.
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Replay all'),
      ));
      await tester.pumpAndSettle();

      final text = screenText(tester);
      expect(text, contains('full replay'));
      // Four snapshots reparsed and four events rebuilt from bodies nobody
      // touched — a run that had nothing new to do still produced everything.
      expect(text, contains('snapshots parsed 4'));
      expect(text, contains('events written 4'));
      expect(await database.select(database.snapshots).get(), hasLength(4));
    });
  });

  testWidgets('store stats count the events a parse produced', (tester) async {
    // The counts live in the sync panel's stats block, which is where "what is
    // in the store" is answered. Both panels are pumped over one database so
    // the number the second reports is the one the first produced.
    await seedFourEventTypes();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(children: [
            ParsePanel(database: database),
            SyncPanel(
              session: null,
              database: database,
              httpClient: _NeverCalledClient(),
            ),
          ]),
        ),
      ),
    ));

    await tester.tap(find.text('Parse now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Store stats'));
    await tester.pumpAndSettle();

    final text = screenText(tester);
    expect(text, contains('events: 4 total'));
    expect(text, contains('ExerciseAttempt 1'));
    expect(text, contains('QuestionOutcome 1'));
    expect(text, contains('TopicSnapshot 1'));
    expect(text, contains('ProfileSnapshot 1'));
    // Printed as zero rather than omitted: a type that is simply missing from
    // the line reads as "not measured", and only "measured, and there are
    // none" is the loud signal an upstream rename needs to produce.
    expect(text, contains('PlannedLesson 0'));
    expect(text, contains('PracticeSuggestion 0'));
    expect(text, contains('parse failures recorded: 0'));
  });
}

/// An `http.Client` that fails the test if anything asks it for a request.
///
/// The sync panel needs one to be constructed; the tests here never press its
/// sync button, and a client that quietly answered would let a future edit
/// start issuing requests from a parse test without anyone noticing.
class _NeverCalledClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      throw StateError('no parse test may issue an HTTP request');
}
