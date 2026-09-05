import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/session/keystore_queue.dart';

/// That two keystore operations never overlap.
///
/// **The bug this guards bricked the app on a fresh Android install.**
/// `_loadSession` and `_openDatabase` were each fired as an unawaited future
/// from `initState`; both reach `flutter_secure_storage`, and concurrently
/// they deadlock on its platform channel. The app then sits on the launch
/// image forever, with no crash, no log line and no database created.
///
/// Nothing in this suite meets the real channel — the keystore is faked
/// everywhere — so no test could have caught the deadlock itself. What a test
/// *can* hold is the property that prevents it, which is that the app never
/// asks for two at once.
void main() {
  /// Records the maximum number of operations in flight at any moment.
  ///
  /// The whole assertion, in one number. Anything above one is the shape of
  /// the failure, whatever the operations happened to be.
  ({Future<T> Function(Future<T> Function()) run, int Function() peak})
      overlapWatcher<T>() {
    var live = 0;
    var peak = 0;
    return (
      run: (body) async {
        live++;
        peak = live > peak ? live : peak;
        try {
          return await body();
        } finally {
          live--;
        }
      },
      peak: () => peak,
    );
  }

  test('operations fired together still run one at a time', () async {
    final watch = overlapWatcher<int>();

    // Ten at once, each yielding several times, which is what makes an
    // unqueued version interleave.
    final results = await Future.wait([
      for (var i = 0; i < 10; i++)
        KeystoreQueue.run(() => watch.run(() async {
              for (var t = 0; t < 3; t++) {
                await Future<void>.delayed(Duration.zero);
              }
              return i;
            })),
    ]);

    expect(watch.peak(), 1,
        reason: 'two keystore operations in flight is the deadlock');
    expect(results, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
        reason: 'and they finish in the order they were asked for');
  });

  test('without the queue the same work does overlap', () async {
    // Guards the guard. If the watcher could not see an overlap, the test
    // above would pass against a queue that did nothing.
    final watch = overlapWatcher<int>();
    await Future.wait([
      for (var i = 0; i < 10; i++)
        watch.run(() async {
          for (var t = 0; t < 3; t++) {
            await Future<void>.delayed(Duration.zero);
          }
          return i;
        }),
    ]);
    expect(watch.peak(), greaterThan(1));
  });

  test('a failure releases the next operation', () async {
    // A keystore error on launch must not silently prevent every later read.
    // The chain advances on failure as well as success.
    await expectLater(
      KeystoreQueue.run(() async => throw StateError('keystore is unhappy')),
      throwsA(isA<StateError>()),
    );

    expect(await KeystoreQueue.run(() async => 'still works'), 'still works');
  });

  test('the error reaches the caller, not just the chain', () async {
    // The chain swallows the error to keep moving; the caller must not have
    // it swallowed for them.
    Object? seen;
    try {
      await KeystoreQueue.run(() async => throw ArgumentError('bad key'));
    } catch (e) {
      seen = e;
    }
    expect(seen, isA<ArgumentError>());
  });

  test('the queue drains', () async {
    // So a later test starting on a non-empty queue cannot be blamed for a
    // timeout somewhere else.
    unawaited(KeystoreQueue.run(() async => 1));
    unawaited(KeystoreQueue.run(() async => 2));
    await KeystoreQueue.idle;
    expect(true, isTrue);
  });

  test('a reset frees a tail that is never going to complete', () async {
    // The case the test above cannot reach, and the reason [resetForTest]
    // exists. Draining works when the outstanding operation finishes; a widget
    // test that ends while a keystore read is in flight leaves one that never
    // does, and every later call in that file — one isolate — queues behind it
    // silently. `idle` is no help there: awaiting it *is* the hang.
    final stuck = Completer<void>();
    unawaited(KeystoreQueue.run(() => stuck.future));

    var behind = false;
    unawaited(KeystoreQueue.run(() async => behind = true));
    await Future<void>.delayed(Duration.zero);
    expect(behind, isFalse, reason: 'queued behind an operation that never ends');

    KeystoreQueue.resetForTest();
    expect(await KeystoreQueue.run(() async => 'after'), 'after');
    // Still stuck: the reset frees the *queue*, not the operations already
    // chained onto the discarded tail. That is the honest scope of the fix —
    // it lets the next test run, it does not rescue the previous one.
    expect(behind, isFalse);

    stuck.complete();
  });
}
