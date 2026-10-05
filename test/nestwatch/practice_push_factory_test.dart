import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/nestwatch/nestwatch_session_store.dart';
import 'package:voortgang/nestwatch/practice_push.dart';
import 'package:voortgang/nestwatch/practice_push_factory.dart';
import 'package:voortgang/parser/events.dart';
import 'package:voortgang/session/keystore_queue.dart';
import 'package:voortgang/store/database.dart';

import '../support/captured.dart';
import '../support/fake_secure_storage.dart';

/// Which pairings the push is built for, and what a half-finished one does.
///
/// **A pairing row with no cookie is not "never paired".** A backup carries
/// the preferences row — the address and the pin — and not the keychain, so a
/// restore on a new device lands in exactly this state; a keychain that lost
/// the cookie does too. Built as nothing, it was silent on every earned day
/// while the header said the practice was enough and the dialog said
/// "Linked to …": the child found out at a locked PC.
void main() {
  const engine =
      MetricsEngine(TimeBuckets(FixedOffsetZone(Duration(hours: 2))));
  final now = DateTime.utc(2026, 8, 24, 18); // 20:00 local, on the 24th
  const fingerprint = 'D3:CA:F7:C7:0A:2D:50:F3:67:9C:94:A1:A6:67:DE:2E'
      ':F5:53:EE:25:56:BA:4D:BA:35:FA:56:2B:80:21:5D:65';

  late AppDatabase db;
  late PreferencesStore prefs;
  late Map<String, String> keychain;
  setUp(() {
    KeystoreQueue.resetForTest();
    db = AppDatabase(NativeDatabase.memory());
    prefs = PreferencesStore(db);
    keychain = {};
  });
  tearDown(() => db.close());

  PracticePushFactory factory() => PracticePushFactory(
        preferences: prefs,
        sessions: NestwatchSessionStore(FakeSecureStorage(keychain)),
        engine: engine,
      );

  List<StudyGoEvent> practice({required int questions}) => [
        ExerciseAttempt(
          exerciseId: capturedExerciseId,
          topicId: capturedTopicId,
          topicTitle: capturedTopicTitle,
          chapterId: capturedChapterId,
          chapterTitle: capturedChapterTitle,
          subjectId: capturedSubjectId,
          subjectName: capturedSubjectName,
          finishedAt: DateTime.utc(2026, 8, 24, 10),
          elapsedSeconds: questions * 30,
          questionsTotal: questions,
          correctCount: questions,
          incorrectCount: 0,
          percentage: 100,
          localizedGrade: null,
          targetGrade: null,
          observedAt: now,
        ),
      ];

  test('never paired: there is nothing to push to', () async {
    expect(await factory().build(), isNull);
  });

  group('a pairing whose cookie is not in this keychain', () {
    setUp(() => prefs.setNestwatchPairing(
          authority: '192.168.31.105:8443',
          fingerprint: fingerprint,
        ));

    test('asks to be linked again on a day the practice earned time',
        () async {
      final push = await factory().build();
      expect(push, isNotNull, reason: 'paired is not unpaired');

      final report = await push!.pushIfEarned(practice(questions: 20), now);

      expect(report.result, PushResult.needsPairing,
          reason: 'the sentence with the Link button, not silence');
    });

    test('and says nothing on a day that has not', () async {
      final push = await factory().build();
      final report = await push!.pushIfEarned(practice(questions: 2), now);

      expect(report.result, PushResult.notYetEarned);
    });
  });
}
