import 'package:flutter/foundation.dart';

import 'store/store_job.dart';

/// Holding the store for one job at a time.
///
/// Here rather than beside [StoreJob], which lives in `lib/store` and stays
/// pure Dart like the rest of that layer: the lock is a [ValueNotifier] so the
/// screens can listen to it, and that is Flutter's.
extension StoreLock on ValueNotifier<StoreJob?>? {
  /// Runs [body] as [job], holding the store for it, and says whether it ran.
  ///
  /// **Check, take, work, release — once.** It was written out at six sites,
  /// and the copies drifted: `_restore` released outside a `finally`, so a
  /// `close()` that threw kept the store locked until the app restarted; and
  /// each Diagnostics panel checked only for the other panel's job, so a
  /// panel pressed during a backup, or during a sync the dashboard had
  /// started, took a lock another job was holding.
  ///
  /// False, without running [body], when any job holds the store. True when
  /// [body] ran — completed, or threw, in which case the error goes on to the
  /// caller after the release. A null lock is no coordination, as for a panel
  /// pumped alone in a test, and always runs.
  ///
  /// The lock is the receiver, read once: a widget disposed while [body] is
  /// in flight still releases the lock it took.
  Future<bool> hold(StoreJob job, Future<void> Function() body) async {
    final lock = this;
    if (lock == null) {
      await body();
      return true;
    }
    if (lock.value != null) return false;
    lock.value = job;
    try {
      await body();
    } finally {
      lock.value = null;
    }
    return true;
  }
}
