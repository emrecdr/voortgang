import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/parser/events.dart';
import 'package:voortgang/parser/parser_service.dart';
import 'package:voortgang/parser/parsers.dart';
import 'package:voortgang/store/database.dart';
import '../support/captured.dart';
import '../support/seed_snapshot.dart';

/// Tests for the layer that turns stored snapshots into stored events, and can
/// throw all of it away and rebuild it from `raw`.
///
/// The replay tests are the ones that matter. Everything else in this app is a
/// convenience; replay is the promise spec §5.1 makes — *"a bug in an existing
/// metric can be applied retroactively across all history"* — and a promise
/// nothing tests is a hope. So the fixed-parser test below does the whole
/// thing end to end: store a body, parse it with a parser that gets it wrong,
/// fix the parser, replay, and assert the corrected events came out of a
/// snapshot nobody touched.
///
/// The migration group lives here rather than in `test/store/database_test.dart`
/// because Task 3 was told to add tables without editing existing tests, and a
/// schema change with no migration test is how the first on-disk database gets
/// destroyed. It builds a real v2 database with v2 DDL and opens v3 over it.
///
/// Nothing here touches the network.
void main() {
  // The migration group opens a second AppDatabase over its own executor, on
  // purpose. Drift's warning is about two databases sharing one executor,
  // which is not what happens here.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late SnapshotStore store;
  late ParsedEventStore events;

  setUp(() {
    db = AppDatabase.memory();
    store = SnapshotStore(db);
    events = ParsedEventStore(db);
  });

  tearDown(() => db.close());

  // ---------------------------------------------------------------- helpers

  /// Distinct from every timestamp inside the fixtures, so a test that
  /// confused `observedAt` with a payload date could not pass.
  final fetchedAt = DateTime.utc(2026, 8, 25, 12);

  String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

  Future<int> record(
    String endpoint,
    String body, {
    int status = 200,
    DateTime? at,
  }) =>
      store.record(RawResponse(
        endpoint: endpoint,
        statusCode: status,
        body: body,
        fetchedAt: at ?? fetchedAt,
      ));

  const sampledExercise = 409016402;
  final resultsEndpoint = Endpoints.exerciseResults(sampledExercise);
  final questionsEndpoint = Endpoints.exerciseQuestions(sampledExercise);
  final topicEndpoint = Endpoints.topic(1620);

  /// A parser whose behaviour a test dictates, in the shape [SnapshotParser]
  /// requires. This is how the "fix the parser and replay" test fixes a parser
  /// without editing `parsers.dart` — which is the one file a replay test must
  /// leave alone, because the whole claim is that the *stored bodies* are
  /// enough.
  SnapshotParser fake(ParseResult Function(String raw, DateTime at) body) =>
      (raw, at, {required endpoint}) => body(raw, at);

  ProfileSnapshot profile(int streak, DateTime at) => ProfileSnapshot(
        userId: 1,
        streakCount: streak,
        streakActive: true,
        formattedGrade: null,
        observedAt: at,
      );

  // ------------------------------------------------------- schema migration

  // Named for where it starts, not where it ends: `schemaVersion` has moved
  // on since, so opening this v2 database now runs every step up to the
  // current version in one go. That is the case worth keeping — an upgrade
  // that skips versions is exactly what a database left unopened for a few
  // releases does — and the schema comparison at the end of the group is what
  // keeps it honest whatever the latest version happens to be. The v3 -> v4
  // step has its own group in `test/store/database_test.dart`, because by
  // then a real database at v3 existed on a real disk.
  group('schema v2 -> current', () {
    /// Exactly the DDL drift emitted for schema 2, kept verbatim rather than
    /// derived, so this test keeps describing v2 even after v3's definitions
    /// move on. A migration test that built its "old" database from today's
    /// table definitions would be asserting that today equals today.
    const v2Ddl = [
      'CREATE TABLE "snapshots" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          '"endpoint" TEXT NOT NULL, "sha256" TEXT NOT NULL, "raw" TEXT NOT NULL, '
          '"first_fetched_at" INTEGER NOT NULL, '
          '"topic_last_practiced_at" TEXT NULL GENERATED ALWAYS AS '
          '(CASE WHEN json_valid("raw") THEN json_extract("raw", '
          '\'\$.topic.last_practiced_at\') END) VIRTUAL, '
          '"exercise_finished_at" TEXT NULL GENERATED ALWAYS AS '
          '(CASE WHEN json_valid("raw") THEN json_extract("raw", '
          '\'\$.exercise.finished_at\') END) VIRTUAL, '
          'UNIQUE ("endpoint", "sha256"))',
      'CREATE TABLE "observations" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          '"snapshot_id" INTEGER NOT NULL REFERENCES snapshots (id), '
          '"status_code" INTEGER NOT NULL, "fetched_at" INTEGER NOT NULL)',
      'CREATE TABLE "topic_states" ("topic_id" INTEGER NOT NULL, '
          '"last_touched" INTEGER NOT NULL, "last_synced_at" INTEGER NOT NULL, '
          'PRIMARY KEY ("topic_id"))',
    ];

    /// A database that really is at schema 2, with a row in it, opened as v3.
    /// The v1 -> v2 migration was written against nothing (no v1 database had
    /// ever reached a disk); this one is written against a database that
    /// exists, because by Task 7 there will be one.
    AppDatabase upgraded() => AppDatabase(NativeDatabase.memory(setup: (raw) {
          for (final statement in v2Ddl) {
            raw.execute(statement);
          }
          raw.execute(
            "INSERT INTO snapshots (endpoint, sha256, raw, first_fetched_at) "
            "VALUES ('/api/v3/get_user_data', 'abc', '{\"a\":1}', 1000)",
          );
          raw.execute(
            'INSERT INTO observations (snapshot_id, status_code, fetched_at) '
            'VALUES (1, 200, 1000)',
          );
          raw.userVersion = 2;
        }));

    test('creates the three new tables without touching the old data',
        () async {
      final migrated = upgraded();
      addTearDown(migrated.close);

      // Forces the migration: drift runs it lazily on first use.
      expect(await migrated.select(migrated.parsedEvents).get(), isEmpty);
      expect(await migrated.select(migrated.parseFailures).get(), isEmpty);
      expect(await migrated.select(migrated.snapshotParses).get(), isEmpty);

      final kept = await migrated.select(migrated.snapshots).getSingle();
      expect(kept.raw, '{"a":1}',
          reason: 'a migration that rewrote raw would break replay forever');
      expect(await migrated.select(migrated.observations).get(), hasLength(1));
    });

    test('creates the indexes the new tables declare', () async {
      final migrated = upgraded();
      addTearDown(migrated.close);
      await migrated.select(migrated.parsedEvents).get();

      final rows = await migrated
          .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'index' "
              "AND name LIKE 'parsed_events%'")
          .get();
      final names = rows.map((r) => r.read<String>('name')).toSet();

      // Without these, every Phase 4 date-range query is a full scan of the
      // largest table in the database. `createTable` does not create them —
      // they are separate schema entities and a migration that forgot them
      // would leave a fresh install faster than an upgraded one.
      expect(names, contains('parsed_events_occurred_at'));
      expect(names, contains('parsed_events_subject'));
      expect(names, contains('parsed_events_snapshot'));
    });

    test('a fresh database and a migrated one have the same schema',
        () async {
      final migrated = upgraded();
      addTearDown(migrated.close);
      await migrated.select(migrated.parsedEvents).get();

      Future<List<String>> schemaOf(AppDatabase target) async {
        final rows = await target
            .customSelect(
                "SELECT name, sql FROM sqlite_master WHERE sql IS NOT NULL "
                'ORDER BY name')
            .get();
        return [
          for (final row in rows)
            '${row.read<String>('name')}: ${row.read<String>('sql')}'
        ];
      }

      expect(await schemaOf(migrated), await schemaOf(db),
          reason: 'an upgraded database that differs from a fresh one is a '
              'bug that only ever reproduces on the machine you cannot debug');
    });
  });

  group('recovering the questions a v2 parse discarded', () {
    // The upgrade a live account actually has to go through. v2 read
    // `given_answers` for two booleans and kept neither the question nor the
    // choices; v3 keeps both. The claim is that this costs a sync and no
    // request to StudyGo, because the bodies were stored the first time they
    // were fetched — and this is the test of that claim rather than an
    // argument for it.
    /// v2's question parser, in the one respect v3 changed it: the outcome is
    /// derived and the question is thrown away.
    ///
    /// Injected rather than achieved by passing `version: 2`, which only
    /// stamps the rows — the parsing itself would still be today's. This is
    /// the seam `parserFor` exists for, and the reason it exists: a replay
    /// test must not edit `parsers.dart`, because the whole claim is that the
    /// stored bodies were enough.
    SnapshotParser asV2() => fake((raw, at) {
          final real = Parsers.exerciseQuestions(raw, at,
              endpoint: questionsEndpoint);
          return ParseResult(
            events: [
              for (final event in real.events)
                if (event is QuestionOutcome)
                  QuestionOutcome(
                    exerciseId: event.exerciseId,
                    questionId: event.questionId,
                    questionType: event.questionType,
                    title: event.title,
                    wasCorrect: event.wasCorrect,
                    wasSkipped: event.wasSkipped,
                    givenAnswers: event.givenAnswers,
                    expectedAnswer: event.expectedAnswer,
                    observedAt: event.observedAt,
                  )
                else
                  event,
            ],
            failures: real.failures,
          );
        });

    test('a version bump replays and fills in what was thrown away', () async {
      await record(questionsEndpoint, fixture('exercise_questions.json'));

      // Derive as a store synced before the bump would have been.
      final v2 = await ParserService(
        db,
        version: 2,
        parserFor: (endpoint) => asV2(),
      ).parseNew();
      expect(v2.wasReplay, isFalse);
      expect(v2.eventsWritten, greaterThan(0));

      final before = await ParsedEventStore(db).allEvents();
      final outcomesBefore = before.whereType<QuestionOutcome>().toList();
      expect(outcomesBefore, isNotEmpty);
      expect(
        outcomesBefore.every((o) => o.questionBody == null),
        isTrue,
        reason: 'v2 is meant to have discarded the question',
      );

      // Now the app the user has just installed, doing nothing but its
      // ordinary parse.
      final v3 = await ParserService(db).parseNew();
      expect(v3.wasReplay, isTrue,
          reason: 'a version change has no honest choice but to replay');

      final after = await ParsedEventStore(db).allEvents();
      final outcomesAfter = after.whereType<QuestionOutcome>().toList();
      expect(outcomesAfter, hasLength(outcomesBefore.length));
      expect(
        outcomesAfter.every((o) => o.questionBody != null),
        isTrue,
        reason: 'the question should have come back from the stored body',
      );
      expect(outcomesAfter.every((o) => o.options.isNotEmpty), isTrue);

      // And nothing was fetched to do it: one snapshot in, one snapshot out.
      final snapshots = await db.select(db.snapshots).get();
      expect(snapshots, hasLength(1));
    });

    test('and so does the topic v6 dropped, for a test done long ago',
        () async {
      await record(questionsEndpoint, fixture('exercise_questions.json'));
      Future<Set<String?>> topics() async => {
            for (final o in (await ParsedEventStore(db).allEvents())
                .whereType<QuestionOutcome>())
              o.topicTitle,
          };

      // v2 dropped the topic too, so its parser stands in for v6 here.
      await ParserService(db, version: 6, parserFor: (_) => asV2()).parseNew();
      expect(await topics(), {null});

      await ParserService(db).parseNew();
      expect(await topics(), {capturedTopicTitle});
    });

    test('a v3 row decodes even though it stored the joined form', () async {
      // The other half of the upgrade a live store has to make. v3 wrote
      // `givenAnswer` as one joined string; v4 writes `givenAnswers` as the
      // entries. A row written by v3 must still decode — the codec keeps a
      // branch for it — and the replay then rewrites it in the new shape.
      await record(questionsEndpoint, fixture('exercise_questions.json'));

      // Derive at v3: today's parser, stamped with the old version, so the
      // store looks like one synced before the bump.
      await ParserService(db, version: 3).parseNew();

      final upgrade = await ParserService(db).parseNew();
      expect(upgrade.wasReplay, isTrue);

      final outcomes = (await ParsedEventStore(db).allEvents())
          .whereType<QuestionOutcome>()
          .toList();
      expect(outcomes, isNotEmpty);
      // The captured exercise has one answer per question, so each comes back
      // as a single entry rather than as one joined string.
      expect(
        outcomes.where((o) => o.givenAnswers.isNotEmpty).every(
              (o) => o.givenAnswers.length == 1,
            ),
        isTrue,
      );
      expect(
        outcomes.map((o) => o.givenAnswer),
        contains('4mm'),
        reason: 'the captured wrong answer should have survived the replay',
      );
    });

    test('a joined answer is read whole, not split back apart', () async {
      // A v3 row that has not been replayed yet. "30, 50" stays one entry:
      // the join is lossy, an answer may legitimately contain a comma, and
      // splitting to rescue the multi-select case would corrupt the ordinary
      // one. Readable, not repaired — the replay is what repairs it.
      await db.into(db.parsedEvents).insert(ParsedEventsCompanion.insert(
            snapshotId: await seedSnapshot(db),
            parserVersion: ParserVersion.current,
            type: 'questionOutcome',
            payload: '{"exerciseId":1,"questionId":2,'
                '"questionType":"Question::MultipleChoiceMultipleAnswers",'
                '"title":"Kies","wasCorrect":false,"wasSkipped":false,'
                '"givenAnswer":"30, 50","expectedAnswer":"40",'
                '"observedAt":"2026-08-25T18:00:00.000Z"}',
          ));

      final outcome = (await ParsedEventStore(db).allEvents())
          .whereType<QuestionOutcome>()
          .single;
      expect(outcome.givenAnswers, ['30, 50']);
      expect(outcome.givenAnswer, '30, 50');
    });

    test('and a second parse afterwards is a no-op', () async {
      await record(questionsEndpoint, fixture('exercise_questions.json'));
      await ParserService(db, version: 2, parserFor: (_) => asV2())
          .parseNew();
      await ParserService(db).parseNew();

      final again = await ParserService(db).parseNew();
      expect(again.wasReplay, isFalse,
          reason: 'the store is at the current version now');
      expect(again.eventsWritten, isZero);
    });
  });

  // ------------------------------------------------------- version discipline

  group('ParserVersion', () {
    // Not a style check. `parseNew()` decides what to parse by asking which
    // snapshots have no row at the *current* version, so a parser fix that
    // does not come with a bump is a fix that never runs against the history
    // it was written for: the events on disk stay wrong, silently and
    // permanently.
    //
    // This test cannot tell a behavioural change from a reformat, and does not
    // try to. It forces the question to be *asked*. If the change alters what
    // a parser produces, bump `ParserVersion.current`; either way, paste the
    // hash the failure prints into `expected` below to record that you looked.
    //
    // Whole-line comments are stripped first, as the codec test below strips
    // them. Nothing a comment says changes what a parser produces, and
    // `events.dart` is mostly doc: a guard that fires on every doc fix
    // teaches the reader to paste the new hash without reading the diff,
    // which is the one failure this kind of test has.
    test('is reconsidered whenever the parsing logic changes', () {
      // 2026-09-08: `AvailableLesson` and `Parsers.publicLessons` added — the
      // tutoring catalogue. **Asked and answered: no bump.** Every previous
      // version exists because an existing payload's *derivation* changed, so
      // rows already on disk were wrong and had to be replayed. This adds a
      // seventh type and touches none of the six encoders, so no stored row
      // means anything different than it did yesterday. And there is nothing
      // to replay in any case: no snapshot of `/tutoring/public/lessons` has
      // ever been fetched, so its first rows will be parsed as new work
      // rather than as a re-parse.
      // 2026-09-08, second change: `Parsers.userRecommendedLessons` added, and
      // `scheduledLessons`'s entry loop extracted into `_readLessonArray` so
      // both can share it. **Asked and answered again: no bump.** The
      // extraction is a move, not a rewrite — `scheduledLessons` still
      // requires both of its arrays and still reports a failure when one is
      // missing, which `user_recommended_lessons_test.dart` pins from the
      // outside so the refactor cannot have quietly relaxed it. No existing
      // payload is derived differently, so no row on disk means anything new.
      // 2026-10-06: comments stripped before hashing, so the hash moved with
      // no source line changed. No bump.
      // 2026-12-22: `ChapterSuggestion` added, read from entries of
      // `items_overview` that were skipped before. **Bumped, to version 5:**
      // answers already on disk now produce events they did not.
      // 2026-12-22, second change: an attempt may name a chapter and no topic,
      // and a target grade may be a number. **Bumped, to version 6:** an
      // attempt on disk with such a target was stored without it.
      // 2026-12-29: a question carries the topic StudyGo names at it.
      // **Bumped, to version 7:** the answers on disk hold it already, and a
      // chapter test done before today is split only by reading them again.
      const expected =
          '1e42420a8d56bc01161518132f8ad1329bf30e101b2f4f8224c5084f9875999a';

      const sources = ['lib/parser/parsers.dart', 'lib/parser/events.dart'];
      final code = [
        for (final path in sources)
          ...File(path)
              .readAsLinesSync()
              .where((line) => !line.trimLeft().startsWith('//')),
      ].join('\n');
      expect(code, contains('class Parsers {'),
          reason: 'the stripping removed code, so this hash would be of the '
              'wrong text');
      final actual = crypto.sha256.convert(utf8.encode(code)).toString();

      expect(actual, expected,
          reason: '\n\n${sources.join(' and ')} changed.\n'
              'If the change alters what a parser produces, bump '
              'ParserVersion.current (currently ${ParserVersion.current}) so '
              'the next parseNew() replays the history the fix was for.\n'
              'Then set `expected` in this test to:\n  $actual\n');
    });

    // The sibling of the test above, for the other half of the contract.
    //
    // That one watches `parsers.dart` and `events.dart` — what a parser
    // *produces*. This one watches what gets *stored*, which is a separate
    // decision living in a separate file, and it was not watched at all.
    //
    // It matters because `parseNew()` skips a snapshot that already has a row
    // at the current version. A codec that changes the payload shape without
    // a bump leaves every existing row in the old shape, readable only for as
    // long as `decode` keeps a branch for it — which is how the v3 `givenAnswer`
    // string still needs special handling today.
    //
    // The concrete case is already written down: `allEvents`' doc proposes
    // moving `questionBody` and `options` out of the payload when the store
    // gets large. That is a change to this file and to no other, and without
    // this test nothing would ask whether it needs a version.
    test('is reconsidered whenever the stored shape changes', () {
      // 2026-09-08: `_EventType.availableLesson` and its encoder/decoder
      // pair. Additive — see the note on the sibling test above for why this
      // did not need a version bump.
      // 2026-12-22: `_EventType.chapterSuggestion` and its pair, also
      // additive. The bump to version 5 is for the parser's sake.
      // 2026-12-22, second change: an attempt's topic may be null. Every row
      // already stored has one and reads as before, so version 6 is for the
      // parser's sake too.
      // 2026-12-29: `topicTitle` on a question. A row without it reads as a
      // question that names no topic, until version 7 replays it.
      const expected = 'd9a0968ac613c336785623994c0f72017219434f3062d39f349bf6d0c368dc07';

      // Only the codec, not the whole file. `parser_service.dart` also holds
      // `ParsedEventStore` and a good deal of prose; firing on a doc edit
      // there would teach the reader to paste the new hash without reading
      // it, which is the one failure mode this kind of test has.
      //
      // Narrowing the window was half the answer — the codec has its own
      // doc comments inside it, so an edit to those still fired. Whole-line
      // comments are therefore stripped before hashing, the same way
      // `time_buckets_test.dart` strips them before sweeping for the clock.
      // Nothing a comment says can change a stored payload, so this loses no
      // coverage; it only stops the guard crying wolf at the reader it needs
      // to keep honest.
      final text = File('lib/parser/parser_service.dart').readAsStringSync();
      final start = text.indexOf('abstract final class EventCodec');
      final end = text.indexOf('class _Totals');
      expect(start, greaterThanOrEqualTo(0), reason: 'EventCodec was renamed');
      expect(end, greaterThan(start), reason: '_Totals moved above the codec');

      // `_EventType` sits between them and is included deliberately: its
      // names are the `type` column's values, so renaming one makes every
      // stored row of that type unreadable.
      final source = text
          .substring(start, end)
          .split('\n')
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      expect(source, contains('questionBody'),
          reason: 'the extraction missed the codec body, so this hash would '
              'be of the wrong text');

      final actual = crypto.sha256.convert(utf8.encode(source)).toString();
      expect(actual, expected,
          reason: '\n\nEventCodec or _EventType changed.\n'
              'If the change alters what a stored payload looks like, bump '
              'ParserVersion.current (currently ${ParserVersion.current}) so '
              'the next parseNew() rewrites the rows in the new shape.\n'
              'Then set `expected` in this test to:\n  $actual\n');
    });

    test('is a positive integer, because zero reads as "unset"', () {
      expect(ParserVersion.current, greaterThan(0));
    });
  });

  // ------------------------------------------------------------------ codec

  group('event storage', () {
    /// One of every subtype, with every optional field null and every list
    /// empty.
    ///
    /// `StudyGoEvent` is sealed, so the codec's encode side is exhaustive by
    /// compiler; this list is the decode side's equivalent, and the count
    /// assertion below is what makes adding a seventh event type fail here
    /// rather than silently skip it.
    ///
    /// Genuinely sparse, which it was not before. Ten nullable fields carried
    /// values here and in [oneOfEachPopulated] both — `localizedGrade`,
    /// `lastPracticedAt`, `timeEstimateSeconds`, `scheduledLessonId`,
    /// `startTime`, `estimateMinutes`, `remainingMinutes` among them — so
    /// nothing ever round-tripped a null through them. The encoder is
    /// null-safe today (`_iso` is `value?.toIso8601String()`), but a later
    /// `?? 0` in decode, or a `!` in encode, would have passed every test.
    ///
    /// The pair is the point: this shape proves a null survives as a null,
    /// [oneOfEachPopulated] proves a value survives as a value, and neither
    /// can do the other's job.
    List<StudyGoEvent> oneOfEach(DateTime at) => [
          ExerciseAttempt(
            exerciseId: 1,
            topicId: 2,
            topicTitle: 'Breuken',
            chapterId: null,
            chapterTitle: null,
            subjectId: 3,
            subjectName: 'Wiskunde',
            finishedAt: DateTime.utc(2026, 8, 23, 15, 59, 20),
            elapsedSeconds: 248,
            questionsTotal: 3,
            correctCount: 2,
            incorrectCount: 1,
            percentage: 66,
            localizedGrade: null,
            targetGrade: null,
            observedAt: at,
          ),
          QuestionOutcome(
            exerciseId: 1,
            questionId: 9,
            questionType: 'open',
            title: 'Wat is 2/4 vereenvoudigd?',
            wasCorrect: false,
            wasSkipped: true,
            givenAnswers: const [],
            expectedAnswer: null,
            questionBody: null,
            options: const [],
            observedAt: at,
          ),
          TopicSnapshot(
            topicId: 1620,
            title: 'Breuken',
            subjectId: 3,
            subjectName: 'Wiskunde',
            bookName: null,
            chapterId: null,
            chapterTitle: null,
            lastPracticedAt: null,
            isDifficult: true,
            timeEstimateSeconds: null,
            exerciseIds: const [],
            observedAt: at,
          ),
          profile(12, at),
          PlannedLesson(
            lessonId: 5,
            scheduledLessonId: null,
            title: 'Bijles',
            subjectId: 3,
            subjectName: 'Wiskunde',
            startTime: null,
            isPlanned: true,
            upcomingCount: 2,
            observedAt: at,
          ),
          PracticeSuggestion(
            topicId: 1620,
            title: 'Breuken',
            subjectId: 3,
            subjectName: 'Wiskunde',
            estimateMinutes: null,
            remainingMinutes: null,
            observedAt: at,
          ),
          ChapterSuggestion(
            chapterId: 20812,
            title: 'Meten',
            subjectId: 3,
            subjectName: 'Wiskunde',
            finishedTopics: null,
            totalTopics: null,
            observedAt: at,
          ),
        ];

    /// One of each type again, with every optional field carrying a value.
    ///
    /// [oneOfEach] leaves seven of them null or empty — `chapterId`,
    /// `chapterTitle` and `targetGrade` on the attempt, `questionBody` and
    /// `options` on the outcome, `bookName` on the topic, `formattedGrade` on
    /// the profile. A codec that dropped any one of those round-tripped
    /// null to null and passed, which was measured rather than assumed:
    /// deleting `questionBody` from the encoder left the round trip green.
    ///
    /// Both shapes are round-tripped, because both can break and they break
    /// differently. A field can be dropped on the way out, and a null can
    /// come back as a zero or an empty string.
    List<StudyGoEvent> oneOfEachPopulated(DateTime at) => [
          ExerciseAttempt(
            exerciseId: 11,
            topicId: 12,
            topicTitle: 'Breuken vereenvoudigen',
            chapterId: 13,
            chapterTitle: 'H2 Breuken',
            subjectId: 3,
            subjectName: 'Wiskunde',
            finishedAt: DateTime.utc(2026, 8, 24, 9, 15, 5),
            elapsedSeconds: 301,
            questionsTotal: 5,
            correctCount: 4,
            incorrectCount: 1,
            percentage: 80,
            localizedGrade: '8,5',
            targetGrade: '7',
            observedAt: at,
          ),
          QuestionOutcome(
            exerciseId: 11,
            questionId: 19,
            questionType: 'Question::MultipleChoiceMultipleAnswers',
            title: 'Welke breuken zijn gelijk aan 1/2?',
            wasCorrect: true,
            wasSkipped: false,
            givenAnswers: const ['2/4', '3/6'],
            expectedAnswer: '2/4, 3/6',
            questionBody: '<p>Kies <em>alle</em> juiste antwoorden.</p>',
            options: const [
              QuestionOption(display: '2/4', isCorrect: true),
              QuestionOption(display: '3/6', isCorrect: true),
              QuestionOption(display: '2/5', isCorrect: false),
            ],
            topicTitle: 'Breuken',
            observedAt: at,
          ),
          TopicSnapshot(
            topicId: 1621,
            title: 'Breuken optellen',
            subjectId: 3,
            subjectName: 'Wiskunde',
            bookName: 'Moderne wiskunde',
            chapterId: 14,
            chapterTitle: 'H2',
            lastPracticedAt: DateTime.utc(2026, 8, 24, 9, 15, 5),
            isDifficult: false,
            timeEstimateSeconds: 420,
            exerciseIds: const [11, 12],
            observedAt: at,
          ),
          ProfileSnapshot(
            userId: 1,
            streakCount: 13,
            streakActive: false,
            formattedGrade: '7,8',
            observedAt: at,
          ),
          PlannedLesson(
            lessonId: 15,
            scheduledLessonId: 16,
            title: 'Wiskunde toets',
            subjectId: 3,
            subjectName: 'Wiskunde',
            startTime: DateTime.utc(2026, 9, 2, 10, 30),
            isPlanned: false,
            upcomingCount: 5,
            observedAt: at,
          ),
          PracticeSuggestion(
            topicId: 1621,
            title: 'Breuken optellen',
            subjectId: 3,
            subjectName: 'Wiskunde',
            estimateMinutes: 7,
            remainingMinutes: 7,
            observedAt: at,
          ),
          ChapterSuggestion(
            chapterId: 20814,
            title: 'Meten',
            subjectId: 3,
            subjectName: 'Wiskunde',
            finishedTopics: 2,
            totalTopics: 4,
            observedAt: at,
          ),
        ];

    /// Both shapes together, and a chapter test, whose topic is null: what a
    /// round trip has to reproduce exactly.
    List<StudyGoEvent> everyShape(DateTime at) => [
          ...oneOfEach(at),
          ...oneOfEachPopulated(at),
          chapterTest(
              finishedAt: DateTime.utc(2026, 8, 24, 10), observedAt: at),
        ];

    test('every event type survives a round trip through the database',
        () async {
      final sample = DateTime.utc(2026, 8, 25, 12);
      expect(
          {for (final event in oneOfEachPopulated(sample)) event.runtimeType},
          {for (final event in oneOfEach(sample)) event.runtimeType},
          reason: 'both shapes cover the same types');

      // And the sparse list is worth nothing if it stops being sparse. These
      // are the ten fields that used to carry a value in both shapes, so
      // that no null ever reached the codec through them.
      final bare = oneOfEach(sample);
      final bareAttempt = bare.whereType<ExerciseAttempt>().single;
      expect(bareAttempt.localizedGrade, isNull);
      expect(bareAttempt.chapterId, isNull);
      final bareOutcome = bare.whereType<QuestionOutcome>().single;
      expect(bareOutcome.expectedAnswer, isNull);
      expect(bareOutcome.givenAnswers, isEmpty);
      expect(bareOutcome.options, isEmpty);
      final bareTopic = bare.whereType<TopicSnapshot>().single;
      expect(bareTopic.lastPracticedAt, isNull);
      expect(bareTopic.timeEstimateSeconds, isNull);
      expect(bareTopic.exerciseIds, isEmpty);
      final bareLesson = bare.whereType<PlannedLesson>().single;
      expect(bareLesson.scheduledLessonId, isNull);
      expect(bareLesson.startTime, isNull);
      final bareSuggestion = bare.whereType<PracticeSuggestion>().single;
      expect(bareSuggestion.estimateMinutes, isNull);
      expect(bareSuggestion.remainingMinutes, isNull);

      // The populated list is worth nothing if it stops being populated.
      // Named one by one, because these are exactly the fields the sparse
      // list leaves null and therefore the ones this test exists to reach.
      final attempt = oneOfEachPopulated(sample).whereType<ExerciseAttempt>().single;
      expect(attempt.chapterId, isNotNull);
      expect(attempt.chapterTitle, isNotNull);
      expect(attempt.targetGrade, isNotNull);
      final answered = oneOfEachPopulated(sample).whereType<QuestionOutcome>().single;
      expect(answered.questionBody, isNotNull);
      expect(answered.options, isNotEmpty);
      expect(oneOfEachPopulated(sample).whereType<TopicSnapshot>().single.bookName,
          isNotNull);
      expect(
          oneOfEachPopulated(sample).whereType<ProfileSnapshot>().single.formattedGrade,
          isNotNull);

      final id = await record(Endpoints.userData, '{}');
      // The expectation is built from the value the parser was handed, not
      // from the UTC one this test stored. Those differ, and pinning the
      // difference is the point: an event's `observedAt` is the snapshot's
      // `firstFetchedAt`, which is a drift DateTimeColumn and therefore comes
      // back in local time with the sub-second part gone. The codec is
      // lossless; its *input* already was not, and every replay reproduces
      // the same lossy value because the snapshot row never changes.
      late DateTime handed;
      final service = ParserService(
        db,
        parserFor: (_) => fake((_, at) {
          handed = at;
          return ParseResult(events: everyShape(at));
        }),
      );
      await service.parseNew();

      expect(await events.allEvents(), everyShape(handed),
          reason: 'value equality over both shapes, so this compares every '
              'field of every type with something in it');
      expect(handed.toUtc(), fetchedAt);
      expect(handed.isUtc, isFalse);
      final rows = await db.select(db.parsedEvents).get();
      expect(rows.map((r) => r.snapshotId), everyElement(id));
    });

    test('preserves a timestamp exactly, zone flag and microseconds included',
        () async {
      // The payload is JSON text, not a DateTimeColumn, and that is the
      // point: drift stores a DateTimeColumn as unix *seconds* in local time,
      // which would quietly turn StudyGo's `2026-08-23T15:59:20.123Z` into a
      // local 15:59:20 and make a replay produce events unequal to the ones it
      // replaced. `observedAt`'s own doc requires a replay to reproduce the
      // original value; only the payload can.
      final precise = DateTime.utc(2026, 8, 23, 15, 59, 20, 123, 456);
      await record(Endpoints.userData, '{}');
      final service = ParserService(
        db,
        parserFor: (_) =>
            fake((_, _) => ParseResult(events: [profile(1, precise)])),
      );
      await service.parseNew();

      final stored = (await events.allEvents()).single;
      expect(stored.observedAt, precise);
      expect(stored.observedAt.isUtc, isTrue);
      expect(stored.observedAt.microsecond, 456);
    });

    test('promotes the time and subject a Phase 4 query filters on', () async {
      await record(resultsEndpoint, fixture('exercise_results.json'));
      await ParserService(db).parseNew();

      final row = (await db.select(db.parsedEvents).get())
          .firstWhere((r) => r.type == 'exerciseAttempt');
      expect(row.occurredAt, isNotNull,
          reason: "an attempt's own time is its finished_at");
      expect(row.subjectId, isNotNull);
    });

    test('leaves occurredAt null for events that describe no moment', () async {
      await record(Endpoints.userData, fixture('get_user_data.json'));
      await ParserService(db).parseNew();

      final row = (await db.select(db.parsedEvents).get()).single;
      expect(row.type, 'profileSnapshot');
      expect(row.occurredAt, isNull,
          reason: 'a streak count happened at no particular time; a promoted '
              'observedAt here would let a day bucket count it as practice');
    });

    test('eventsInRange returns a superset of the events in the range',
        () async {
      final at = DateTime.utc(2026, 8, 25, 12);
      await record(Endpoints.userData, '{}');
      await ParserService(
        db,
        parserFor: (_) => fake((_, _) => ParseResult(events: [
              ExerciseAttempt(
                exerciseId: 1,
                topicId: 2,
                topicTitle: 't',
                chapterId: null,
                chapterTitle: null,
                subjectId: 3,
                subjectName: 's',
                finishedAt: DateTime.utc(2026, 8, 23, 15, 59, 20, 750),
                elapsedSeconds: 1,
                questionsTotal: 1,
                correctCount: 1,
                incorrectCount: 0,
                percentage: 100,
                localizedGrade: null,
                targetGrade: null,
                observedAt: at,
              ),
            ])),
      ).parseNew();

      // The promoted column truncates to whole seconds, so a range that ended
      // exactly at the event's real time would miss it if the query were
      // naive. The contract is "never drops a match", which is what makes it
      // safe as a prefilter in front of Phase 4's exact bucketing.
      final hit = await events.eventsInRange(
        DateTime.utc(2026, 8, 23, 15, 59, 20, 750),
        DateTime.utc(2026, 8, 23, 16),
      );
      expect(hit, hasLength(1));

      final miss = await events.eventsInRange(
        DateTime.utc(2026, 8, 24),
        DateTime.utc(2026, 8, 25),
      );
      expect(miss, isEmpty);
    });

    test('no range returns a question outcome, however wide', () async {
      // `allEvents`' own doc used to name `eventsInRange` as the narrowing to
      // reach for when the whole-table read got slow. Following that would
      // have emptied the weak spots and the practice breakdown without
      // erroring: both read every outcome for `wasCorrect`/`wasSkipped`, and
      // an outcome has no time of its own to be in a range with. All 684 in
      // the real store have a null `occurredAt`.
      //
      // The doc is corrected. This is what keeps it corrected.
      await record(questionsEndpoint, fixture('exercise_questions.json'));
      await ParserService(db).parseNew();

      expect(await events.allEvents(), isNotEmpty,
          reason: 'the fixture really does produce outcomes');
      expect((await events.allEvents()).whereType<QuestionOutcome>(),
          isNotEmpty);

      final everything = await events.eventsInRange(
        DateTime.utc(1970),
        DateTime.utc(2100),
      );
      expect(everything.whereType<QuestionOutcome>(), isEmpty,
          reason: 'a range must never be used to narrow a read that needs '
              'outcomes — it silently returns none of them');
    });

    test('never prints a child\'s answer, even as a whole row', () async {
      await record(questionsEndpoint, fixture('exercise_questions.json'));
      await ParserService(db).parseNew();

      // Same rule `QuestionOutcome.toString()` follows and for the same
      // reason: a toString ends up in a log line, a crash report or a pasted
      // bug thread. The answers are *stored* — they are the difference
      // between a units slip and a misunderstanding — but a row that printed
      // them would smuggle them back out through the one path nobody reads.
      final rows = await db.select(db.parsedEvents).get();
      expect(rows, isNotEmpty);
      for (final row in rows) {
        expect(row.toString(), isNot(contains(row.payload)));
        expect(row.toString(), contains('payload redacted'));
      }
    });
  });

  // --------------------------------------------------------------- parseNew

  group('parseNew', () {
    test('parses a stored snapshot into events tagged with their origin',
        () async {
      final id = await record(resultsEndpoint, fixture('exercise_results.json'));

      final summary = await ParserService(db).parseNew();

      expect(summary.snapshotsParsed, 1);
      expect(summary.eventsWritten, 1);
      expect(summary.failuresRecorded, 0);
      expect(summary.wasReplay, isFalse);

      final rows = await db.select(db.parsedEvents).get();
      expect(rows.single.snapshotId, id);
      expect(rows.single.parserVersion, ParserVersion.current);
    });

    test('takes observedAt from the snapshot, not from the clock', () async {
      // The one property that makes a replay checkable: reparsing an old
      // snapshot must reproduce its original observedAt. If the service
      // stamped DateTime.now() instead, every replay would silently rewrite
      // when the app learned things, and "what did we know, and when" would
      // become unanswerable.
      final fetched = DateTime.utc(2026, 7, 1, 8, 30);
      await record(Endpoints.userData, fixture('get_user_data.json'),
          at: fetched);
      await ParserService(db).parseNew();

      final event = (await events.allEvents()).single;
      expect(event.observedAt.toUtc(), fetched,
          reason: 'drift returns a stored DateTime in local time; the instant '
              'is what must match');
    });

    test('is idempotent: a second run does nothing', () async {
      await record(resultsEndpoint, fixture('exercise_results.json'));
      await record(topicEndpoint, fixture('topic_detail.json'));
      final service = ParserService(db);

      final first = await service.parseNew();
      final second = await service.parseNew();

      expect(first.snapshotsParsed, 2);
      expect(second.snapshotsParsed, 0);
      expect(second.eventsWritten, 0);
      expect(await db.select(db.parsedEvents).get(),
          hasLength(first.eventsWritten));
    });

    test('parses only what is new on a later run', () async {
      await record(resultsEndpoint, fixture('exercise_results.json'));
      final service = ParserService(db);
      await service.parseNew();

      await record(topicEndpoint, fixture('topic_detail.json'));
      final second = await service.parseNew();

      expect(second.snapshotsParsed, 1);
      expect(second.eventsWritten, greaterThan(0));
    });

    test('records a failure without losing the rest of the batch', () async {
      await record(resultsEndpoint, '{"exercise": null}');
      await record(topicEndpoint, fixture('topic_detail.json'));

      final summary = await ParserService(db).parseNew();

      expect(summary.snapshotsParsed, 2, reason: 'the batch did not abort');
      expect(summary.failuresRecorded, greaterThan(0));
      expect(summary.eventsWritten, greaterThan(0),
          reason: 'the healthy snapshot still produced its events');
    });

    test('keeps the events beside a failure rather than discarding them',
        () async {
      // ParseResult's own doc: a failure does not invalidate the events next
      // to it. A questions payload with one broken entry must still yield the
      // outcomes it could read, or one bad record would erase an exercise.
      await record(Endpoints.userData, '{}');
      await ParserService(
        db,
        parserFor: (_) => fake((_, at) => ParseResult(
              events: [profile(3, at)],
              failures: const [
                ParseFailure(
                    endpoint: 'e', path: 'p', reason: 'expected int, got Null')
              ],
            )),
      ).parseNew();

      expect(await events.allEvents(), hasLength(1));
      expect(await events.failures(), hasLength(1));
    });

    test('records the failure against the snapshot and version that produced it',
        () async {
      final id = await record(resultsEndpoint, '{"exercise": null}');
      await ParserService(db).parseNew();

      final failure = (await db.select(db.parseFailures).get()).first;
      expect(failure.snapshotId, id);
      expect(failure.parserVersion, ParserVersion.current);
      expect(failure.path, isNotEmpty);
      expect(failure.reason, isNotEmpty);
    });

    test('contains a parser that throws instead of letting it abort the batch',
        () async {
      await record(Endpoints.userData, '{}');
      await record(topicEndpoint, fixture('topic_detail.json'));

      final summary = await ParserService(
        db,
        parserFor: (endpoint) => endpoint == Endpoints.userData
            ? fake((_, _) => throw StateError('boom'))
            : Parsers.parserFor(endpoint),
      ).parseNew();

      expect(summary.snapshotsParsed, 2);
      expect(summary.eventsWritten, greaterThan(0));
      final failure =
          (await events.failures()).firstWhere((f) => f.reason.contains('threw'));
      expect(failure.reason, contains('StateError'));
      expect(failure.reason, isNot(contains('boom')),
          reason: "an exception's message can quote its input; jsonDecode's "
              'FormatException does exactly that, and a truncated questions '
              'body would carry the answers it was truncated inside');
    });

    test('records a body that is not JSON as a failure, never a crash',
        () async {
      // What a 401 actually returns. It reaches this layer only if it was
      // stored under a 2xx, which is rare but not impossible; either way it
      // must not throw.
      await record(topicEndpoint, '<html><body>Unauthorized</body></html>');

      final summary = await ParserService(db).parseNew();

      expect(summary.failuresRecorded, greaterThan(0));
      expect(summary.eventsWritten, 0);
    });

    test('never lets a payload value into a failure message', () async {
      await record(questionsEndpoint,
          jsonEncode({'questions': 'twee vierde, met een rest'}));

      await ParserService(db).parseNew();

      for (final failure in await events.failures()) {
        expect(failure.reason, isNot(contains('twee vierde')));
        expect(failure.reason, isNot(contains('rest')));
        expect(failure.path, isNot(contains('twee vierde')));
      }
    });

    test('records recent_items as parsed-with-nothing, not as a failure',
        () async {
      final id = await record(Endpoints.recentItems, fixture('recent_items.json'));

      final summary = await ParserService(db).parseNew();

      expect(summary.snapshotsParsed, 1);
      expect(summary.eventsWritten, 0);
      expect(summary.failuresRecorded, 0,
          reason: 'a deliberate decision is not a defect, and recording it as '
              'one would put a permanent entry on the debug screen every sync '
              'and teach its reader that failures are noise');
      final run = (await db.select(db.snapshotParses).get()).single;
      expect(run.snapshotId, id);
    });

    test('records a failure for an endpoint nobody parses', () async {
      // The other half of the same distinction: recent_items is a decision,
      // an unrouted endpoint is a gap. A gap the app knows about is
      // recoverable; one it does not is not.
      await record('/api/v3/something_new', '{"a": 1}');

      final summary = await ParserService(db).parseNew();

      expect(summary.failuresRecorded, 1);
      expect((await events.failures()).single.reason, contains('no parser'));
    });

    test('does not treat a body that never came back 2xx as a parse failure',
        () async {
      // The session expiring is not the parser being surprised. Observations
      // already records the 401 with a status code and a time, which is a
      // better answer to "why is there no data for that week" than a parse
      // failure with a JSON path in it.
      await record(topicEndpoint, '<html>Unauthorized</html>', status: 401);

      final summary = await ParserService(db).parseNew();

      expect(summary.snapshotsParsed, 1);
      expect(summary.failuresRecorded, 0);
      expect(summary.eventsWritten, 0);
      expect(await db.select(db.snapshotParses).get(), hasLength(1),
          reason: 'looked at and deliberately skipped, which is not the same '
              'as never looked at');
    });

    test('re-parses everything after a version bump', () async {
      await record(Endpoints.userData, '{}');
      final parser = fake((_, at) => ParseResult(events: [profile(1, at)]));

      await ParserService(db, version: 1, parserFor: (_) => parser).parseNew();
      final bumped =
          await ParserService(db, version: 2, parserFor: (_) => parser)
              .parseNew();

      expect(bumped.snapshotsParsed, 1);
      expect(bumped.wasReplay, isTrue,
          reason: 'a bump invalidates prior output, so the only correct '
              'response is to rebuild it');
      final rows = await db.select(db.parsedEvents).get();
      expect(rows.map((r) => r.parserVersion).toSet(), {2},
          reason: 'two versions of the same event in one table is how a '
              'Phase 4 query that forgot a filter silently double-counts');
    });

    test('re-attempts a snapshot that failed, after a version bump', () async {
      // The whole reason failures are versioned. The bump may be precisely the
      // fix for them, and a service that remembered "this one is broken"
      // would make the fix unreachable.
      await record(Endpoints.userData, '{}');

      final broken = fake((_, _) => ParseResult(
            events: const [],
            failures: const [
              ParseFailure(endpoint: 'e', path: 'streak', reason: 'missing')
            ],
          ));
      await ParserService(db, version: 1, parserFor: (_) => broken).parseNew();
      expect(await events.failures(), hasLength(1));

      final fixed = fake((_, at) => ParseResult(events: [profile(9, at)]));
      await ParserService(db, version: 2, parserFor: (_) => fixed).parseNew();

      expect(await events.failures(), isEmpty);
      expect((await events.allEvents()).single,
          isA<ProfileSnapshot>().having((p) => p.streakCount, 'streak', 9));
    });

    test('counts events by type for the debug screen', () async {
      await record(resultsEndpoint, fixture('exercise_results.json'));
      await record(questionsEndpoint, fixture('exercise_questions.json'));
      await ParserService(db).parseNew();

      final counts = await events.countsByType();
      expect(counts['exerciseAttempt'], 1);
      expect(counts['questionOutcome'], greaterThan(0));
    });

    test('parses a corpus larger than one chunk', () async {
      // The chunking is the part that only breaks at scale, so the test has to
      // cross a boundary rather than assert the constant.
      for (var i = 0; i < ParserService.chunkSize * 2 + 3; i++) {
        await record(Endpoints.topic(i), '{"n": $i}');
      }
      final service = ParserService(
        db,
        parserFor: (_) => fake((_, at) => ParseResult(events: [profile(1, at)])),
      );

      final summary = await service.parseNew();

      expect(summary.snapshotsParsed, ParserService.chunkSize * 2 + 3);
      expect(await service.parseNew(),
          isA<ParseRunSummary>().having((s) => s.snapshotsParsed, 'parsed', 0));
    });
  });

  // -------------------------------------------------------------- replayAll

  group('replayAll', () {
    test('rebuilds every event from raw, discarding what was there', () async {
      await record(resultsEndpoint, fixture('exercise_results.json'));
      final service = ParserService(db);
      await service.parseNew();
      final before = await events.allEvents();

      final summary = await service.replayAll();

      expect(summary.wasReplay, isTrue);
      expect(summary.snapshotsParsed, 1);
      expect(await events.allEvents(), before,
          reason: 'the same raw and the same parser must give the same events');
      expect(await db.select(db.parsedEvents).get(), hasLength(before.length),
          reason: 'rebuilt, not appended to');
    });

    test('a parser fix reaches history, from unchanged snapshots', () async {
      // The claim spec §5.1 makes, tested end to end. Nothing between the
      // store and the assertion touches `raw`.
      await record(Endpoints.userData, '{"user": {"streak": 12}}');

      final buggy = fake((raw, at) => ParseResult(events: [profile(0, at)]));
      await ParserService(db, version: 1, parserFor: (_) => buggy).parseNew();
      expect(
          (await events.allEvents()).single,
          isA<ProfileSnapshot>()
              .having((p) => p.streakCount, 'streak', 0)); // wrong, on disk

      final fixed = fake((raw, at) {
        final body = jsonDecode(raw) as Map<String, Object?>;
        final user = body['user']! as Map<String, Object?>;
        return ParseResult(events: [profile(user['streak']! as int, at)]);
      });
      final replay =
          await ParserService(db, version: 2, parserFor: (_) => fixed)
              .replayAll();

      expect(replay.snapshotsParsed, 1);
      expect(
          (await events.allEvents()).single,
          isA<ProfileSnapshot>().having((p) => p.streakCount, 'streak', 12),
          reason: 'the corrected value was recoverable from raw alone');
    });

    test('never mutates a snapshot', () async {
      // Not a formality. Replay is only possible because `raw` is what
      // StudyGo sent; a service that normalised or restamped it while
      // reparsing would destroy the evidence on the first run and nobody
      // would find out until the second.
      await record(resultsEndpoint, fixture('exercise_results.json'));
      await record(questionsEndpoint, fixture('exercise_questions.json'));
      final before = await db.select(db.snapshots).get();
      final observations = await db.select(db.observations).get();

      final service = ParserService(db);
      await service.parseNew();
      await service.replayAll();
      await service.replayAll();

      expect(await db.select(db.snapshots).get(), before);
      expect(await db.select(db.observations).get(), observations);
    });

    test('is repeatable: two replays produce the same events', () async {
      await record(topicEndpoint, fixture('topic_detail.json'));
      final service = ParserService(db);

      await service.replayAll();
      final first = await events.allEvents();
      await service.replayAll();

      expect(await events.allEvents(), first);
    });

    test('leaves the previous derivation intact when it is interrupted',
        () async {
      // Replay starts by throwing away everything it is about to rebuild. If
      // that were not atomic, a crash halfway would leave the app with a
      // partial history and no way to know it — worse than the stale-but-
      // complete state it started from. Hence one transaction.
      await record(Endpoints.userData, '{}');
      await record(topicEndpoint, fixture('topic_detail.json'));
      await record(resultsEndpoint, fixture('exercise_results.json'));
      await ParserService(db).parseNew();
      final before = await events.allEvents();
      expect(before, isNotEmpty);

      var calls = 0;
      final crashing = ParserService(db, parserFor: (endpoint) {
        // Thrown by the *lookup*, not by a parser: a registry that cannot
        // answer is a broken program, not a surprising payload, and the
        // totality guarantee is about payloads.
        if (++calls > 1) throw StateError('interrupted');
        return Parsers.parserFor(endpoint);
      });

      await expectLater(crashing.replayAll(), throwsStateError);

      expect(await events.allEvents(), before,
          reason: 'rolled back to the complete previous derivation');
    });

    test('rebuilds from an empty database without complaint', () async {
      final summary = await ParserService(db).replayAll();
      expect(summary.snapshotsParsed, 0);
      expect(summary.eventsWritten, 0);
    });

    test('crosses a chunk boundary inside one transaction', () async {
      for (var i = 0; i < ParserService.chunkSize + 5; i++) {
        await record(Endpoints.topic(i), '{"n": $i}');
      }
      final service = ParserService(
        db,
        parserFor: (_) => fake((_, at) => ParseResult(events: [profile(1, at)])),
      );

      final summary = await service.replayAll();

      expect(summary.snapshotsParsed, ParserService.chunkSize + 5);
      expect(await db.select(db.parsedEvents).get(),
          hasLength(ParserService.chunkSize + 5));
    });
  });

  // ------------------------------------------------------- the real fixtures

  group('against the real captures', () {
    test('every fixture endpoint parses without a failure', () async {
      final pairs = {
        Endpoints.userData: 'get_user_data.json',
        Endpoints.itemsOverview: 'items_overview.json',
        Endpoints.scheduledLessons: 'scheduled_lessons.json',
        Endpoints.recentItems: 'recent_items.json',
        topicEndpoint: 'topic_detail.json',
        resultsEndpoint: 'exercise_results.json',
        questionsEndpoint: 'exercise_questions.json',
      };
      for (final entry in pairs.entries) {
        await record(entry.key, fixture(entry.value));
      }

      final summary = await ParserService(db).parseNew();

      expect(summary.snapshotsParsed, pairs.length);
      expect(await events.failures(), isEmpty,
          reason: 'the fixtures are real responses; a failure here means the '
              'parser and the capture disagree');
      expect(summary.eventsWritten, greaterThan(pairs.length));
    });
  });
}
