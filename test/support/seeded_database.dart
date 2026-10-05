import 'package:drift/native.dart';
import 'package:voortgang/parser/events.dart';
import 'package:voortgang/parser/parser_service.dart';
import 'package:voortgang/store/database.dart';

import 'captured.dart';
import 'seed_snapshot.dart';

/// A database holding one attempt, observed [observedAt].
///
/// The screen renders its header only when there is something to age — an
/// empty store gets `_firstRun` instead — so a banner test needs at least one
/// event in the table, descended from a real snapshot row.
///
/// The snapshot used to be omitted, on the grounds that foreign keys were not
/// enforced. They are now, and this is the state the store can actually hold.
Future<AppDatabase> databaseWithOneAttempt(DateTime observedAt) async {
  final database = AppDatabase(NativeDatabase.memory());
  final attempt = ExerciseAttempt(
    exerciseId: 1,
    topicId: capturedTopicId,
    topicTitle: capturedTopicTitle,
    chapterId: capturedChapterId,
    chapterTitle: capturedChapterTitle,
    subjectId: capturedSubjectId,
    subjectName: capturedSubjectName,
    finishedAt: observedAt,
    elapsedSeconds: 60,
    questionsTotal: 10,
    correctCount: 5,
    incorrectCount: 5,
    percentage: 50,
    localizedGrade: null,
    targetGrade: null,
    observedAt: observedAt,
  );
  await database.into(database.parsedEvents).insert(
        EventCodec.toCompanion(attempt,
            // Fetched when the event says its body was first seen, which is
            // what `observedAt` means. The seed's fixed default made every
            // store claim StudyGo answered on 25 Aug at 09:00, whatever the
            // test said — and the header now ages a store by that answer.
            snapshotId: await seedSnapshot(database, fetchedAt: observedAt),
            parserVersion: ParserVersion.current),
      );
  return database;
}
