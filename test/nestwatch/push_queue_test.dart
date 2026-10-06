import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/nestwatch/practice_push.dart';
import 'package:voortgang/nestwatch/push_queue.dart';

/// The queue's rules, called directly rather than through the whole app.
void main() {
  late List<PushReport> reported;
  late PushQueue queue;
  setUp(() {
    reported = [];
    queue = PushQueue(onReport: reported.add);
  });

  Future<PushReport?> Function() answering(PushResult result) =>
      () async => PushReport(result);

  test('is owed before this launch has pushed at all', () {
    // The launch push is the first retry.
    expect(queue.owed, isTrue);
  });

  test('a push that could not reach the PC stays owed; one that did is not',
      () async {
    await queue.push(answering(PushResult.unreached));
    expect(queue.owed, isTrue);

    await queue.push(answering(PushResult.granted));
    expect(queue.owed, isFalse);
  });

  test('one that needs a person is not retried unprompted', () async {
    await queue.push(answering(PushResult.needsPairing));
    expect(queue.owed, isFalse, reason: 'repeating it on each switch nags');
  });

  test('an install with no Nestwatch owes nothing and says nothing',
      () async {
    await queue.push(() async => null);
    expect(queue.owed, isFalse);
    expect(reported, isEmpty);
  });

  test('a send that throws is owed, said as unreached, and thrown nowhere',
      () async {
    await queue.push(() async => throw StateError('keychain refused'));
    expect(queue.owed, isTrue);
    expect(reported.single.result, PushResult.unreached);
  });

  test('pushes wait for each other and none is dropped', () async {
    final first = Completer<PushReport?>();
    final order = <String>[];
    final a = queue.push(() {
      order.add('first starts');
      return first.future;
    });
    final b = queue.push(() async {
      order.add('second starts');
      return const PushReport(PushResult.granted);
    });
    await Future<void>.delayed(Duration.zero);

    expect(order, ['first starts'], reason: 'queued behind the one in flight');
    expect(queue.busy, isTrue);

    first.complete(const PushReport(PushResult.unreached));
    await Future.wait([a, b]);
    expect(order, ['first starts', 'second starts']);
    expect(reported.map((r) => r.result),
        [PushResult.unreached, PushResult.granted]);
    expect(queue.busy, isFalse);
    expect(queue.owed, isFalse, reason: 'the later push landed');
  });
}
