import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/store/store_job.dart';
import 'package:voortgang/store_lock.dart';

/// The one place the store is taken and given back.
void main() {
  late ValueNotifier<StoreJob?> lock;
  setUp(() => lock = ValueNotifier<StoreJob?>(null));
  tearDown(() => lock.dispose());

  test('holds the store for the job while it runs, then gives it back',
      () async {
    StoreJob? during;
    final ran = await lock.hold(StoreJob.backup, () async {
      during = lock.value;
    });

    expect(ran, isTrue);
    expect(during, StoreJob.backup);
    expect(lock.value, isNull);
  });

  test('runs nothing, and takes nothing, while another job holds it',
      () async {
    lock.value = StoreJob.sync;
    var called = false;
    final ran = await lock.hold(StoreJob.restore, () async => called = true);

    expect(ran, isFalse);
    expect(called, isFalse);
    expect(lock.value, StoreJob.sync, reason: 'not released by a refusal');
  });

  test('gives it back when the work throws, and the error goes on',
      () async {
    // The defect this replaced: one of six hand-written copies released
    // outside a `finally`, and a throw kept the store locked until restart.
    await expectLater(
      lock.hold(StoreJob.restore, () async => throw StateError('closed')),
      throwsStateError,
    );
    expect(lock.value, isNull);
  });

  test('with no lock at all, just runs', () async {
    const ValueNotifier<StoreJob?>? none = null;
    var called = false;
    expect(await none.hold(StoreJob.parse, () async => called = true), isTrue);
    expect(called, isTrue);
  });
}
