import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/metrics/metrics.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/nestwatch/earned.dart';
import 'package:voortgang/parser/events.dart';

import '../metrics/time_buckets_test.dart' show EuropeAmsterdam;
import '../support/captured.dart';

/// The pace floor is the whole design, so it is the most tested thing here.
/// Both exploits that shaped it are asserted directly: an abandoned exercise
/// earns nothing, and a mashed one earns nothing, while honest work at and
/// below the observed median earns.
void main() {
  // Built inline from the captured identity, like the other five builders in
  // this suite — the counts are chosen per test, which is exactly what this
  // feature turns on, so inheriting them would hide the point.
  ExerciseAttempt attempt({required int questions, required int seconds}) =>
      ExerciseAttempt(
        exerciseId: capturedExerciseId,
        topicId: capturedTopicId,
        topicTitle: capturedTopicTitle,
        chapterId: capturedChapterId,
        chapterTitle: capturedChapterTitle,
        subjectId: capturedSubjectId,
        subjectName: capturedSubjectName,
        finishedAt: DateTime.utc(2026, 8, 24, 10),
        elapsedSeconds: seconds,
        questionsTotal: questions,
        correctCount: 0,
        incorrectCount: questions,
        percentage: 0,
        localizedGrade: null,
        targetGrade: null,
        observedAt: DateTime.utc(2026, 8, 24, 18),
      );

  test('a chapter test earns like any other practice', () {
    const engine = MetricsEngine(TimeBuckets(EuropeAmsterdam()));
    final finishedAt = DateTime.utc(2026, 8, 24, 10);

    final progress = EarnedProgress.on(
      engine,
      [
        chapterTest(
            finishedAt: finishedAt, questionsTotal: 12, elapsedSeconds: 300),
      ],
      engine.buckets.dayOf(finishedAt),
      required: 10,
    );

    expect(progress.honestQuestions, 12);
    expect(progress.honestMinutes, 5);
    expect(progress.earned, isTrue);
  });

  group('the pace floor separates practice from gaming', () {
    test('an abandoned exercise earns nothing, however long it was open', () {
      // Three questions, open four hours: the minutes exploit. Zero pace-valid
      // questions, because 4h/3q is far above the floor but the *count* is
      // what earns, and this is only three.
      final progress = EarnedProgress.of(
        [attempt(questions: 3, seconds: 4 * 3600)],
        required: 20,
      );
      expect(progress.honestQuestions, 3);
      expect(progress.earned, isFalse);
    });

    test('a mashed exercise earns nothing — fast questions do not count', () {
      // Twenty questions in sixty seconds is three seconds each, under the
      // eight-second floor, so none of them count.
      final progress = EarnedProgress.of(
        [attempt(questions: 20, seconds: 60)],
        required: 20,
      );
      expect(progress.honestQuestions, 0);
      expect(progress.earned, isFalse);
    });

    test('honest work at the median pace earns', () {
      // Twenty questions at twenty-four seconds each — the live-store median.
      final progress = EarnedProgress.of(
        [attempt(questions: 20, seconds: 20 * 24)],
        required: 20,
      );
      expect(progress.honestQuestions, 20);
      expect(progress.earned, isTrue);
    });

    test('exactly the floor counts; a hair under does not', () {
      // The boundary is `elapsed >= questions * 8`. Ten questions:
      final justOver = EarnedProgress.of([attempt(questions: 10, seconds: 80)]);
      final justUnder = EarnedProgress.of([attempt(questions: 10, seconds: 79)]);
      expect(justOver.honestQuestions, 10, reason: '80/10 = 8, at the floor');
      expect(justUnder.honestQuestions, 0, reason: '79/10 < 8, under it');
    });

    test('honest and mashed attempts in one day are judged apart', () {
      final progress = EarnedProgress.of([
        attempt(questions: 12, seconds: 12 * 30), // honest, counts
        attempt(questions: 20, seconds: 60), // mash, does not
      ]);
      expect(progress.honestQuestions, 12);
    });

    test('a zero-question attempt is skipped, not divided by', () {
      final progress = EarnedProgress.of([attempt(questions: 0, seconds: 0)]);
      expect(progress.honestQuestions, 0);
    });
  });

  group('the minutes reported beside the questions', () {
    // **Added 2026-09-29 with the counts contract.** A push now reports the
    // work — questions *and* minutes — and nestwatch judges its rungs and
    // gate from both. The minutes come from the same honest attempts as the
    // questions, capped per attempt the way the dashboard caps them, so
    // "practice that counts" has one definition for both numbers.

    test('are the honest attempts\' minutes', () {
      final progress = EarnedProgress.of(
          [attempt(questions: 20, seconds: 600)], required: 20);
      expect(progress.honestMinutes, 10);
    });

    test('a mashed attempt adds neither questions nor minutes', () {
      final progress = EarnedProgress.of([
        attempt(questions: 20, seconds: 600),
        attempt(questions: 20, seconds: 60),
      ], required: 20);
      expect(progress.honestQuestions, 20);
      expect(progress.honestMinutes, 10);
    });

    test('an exercise left open counts its cap, not the wall clock', () {
      // Three questions, open four hours: honest by pace — the floor catches
      // *fast* — so its questions count, and its minutes stop at five a
      // question, as `MetricsEngine.plausibleSecondsFor` stops the dashboard.
      final progress = EarnedProgress.of(
          [attempt(questions: 3, seconds: 4 * 3600)], required: 20);
      expect(progress.honestMinutes, 15);
    });

    test('whole minutes, rounded down', () {
      // A report is a claim the PC pays on; it never rounds in its own favour.
      final progress = EarnedProgress.of(
          [attempt(questions: 10, seconds: 599)], required: 20);
      expect(progress.honestMinutes, 9);
    });
  });

  group('the bar', () {
    test('defaults to 20 when the household set none', () {
      final progress = EarnedProgress.of([attempt(questions: 20, seconds: 600)]);
      expect(progress.required, EarnedProgress.defaultQuestions);
      expect(progress.earned, isTrue);
    });

    test('a household can set it lower', () {
      final progress = EarnedProgress.of(
        [attempt(questions: 8, seconds: 8 * 20)],
        required: 5,
      );
      expect(progress.earned, isTrue, reason: '8 honest questions clears a bar of 5');
    });
  });

  group('one rule, one implementation', () {
    // `EarnedProgress.on` exists because the same count now has two readers:
    // `PracticePush`, which sends it to the PC, and the dashboard header,
    // which shows a parent how far off today is. If those ever diverge the
    // parent is reading a number nobody can reproduce — told "14 of 20"
    // against a push that counted a different 14.
    //
    // Nothing about that is checkable from behaviour once both call the same
    // function; what is checkable is that they still do. Reading source is
    // this project's usual answer to a property Dart cannot reflect on.

    String codeOf(String path) => File(path)
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');

    test('the push counts through EarnedProgress.on', () {
      final push = codeOf('lib/nestwatch/practice_push.dart');

      expect(push, contains('EarnedProgress.on('));
      expect(push, isNot(contains('EarnedProgress.of(')),
          reason: 'inlining the rule here is how it drifts from the screen');
    });

    test('the dashboard counts through EarnedProgress.on', () {
      final dashboard = codeOf('lib/dashboard/dashboard_screen.dart');

      expect(dashboard, contains('EarnedProgress.on('));
      expect(dashboard, isNot(contains('attemptsOnDay')),
          reason: 'selecting the attempts here is the other half of the rule, '
              'and belongs with the rest of it');
    });
  });
}
