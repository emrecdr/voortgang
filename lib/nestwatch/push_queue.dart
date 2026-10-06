import 'practice_push.dart';

/// The pushes this app owes the paired Nestwatch: run one at a time, and
/// remembered as owed when one could not get through.
///
/// A plain class rather than fields on the app's root, so its rules can be
/// tested by calling it — they were only reachable by pumping the whole app,
/// and two of them were found that way, after shipping (`HomePage`'s tests
/// still pin the wiring).
final class PushQueue {
  PushQueue({required this.onReport});

  /// Told what each push came to, unless it was nothing: an install with no
  /// Nestwatch has nothing to say.
  final void Function(PushReport report) onReport;

  /// Null until this launch has pushed at all, which [owed] reads as owed:
  /// the launch push is the first retry.
  bool? _owed;

  int _pending = 0;
  Future<void> _tail = Future<void>.value();

  /// Whether coming back to the app should try again.
  ///
  /// The only result worth retrying unprompted is one that could not reach
  /// the PC: every other one either landed or needs a person, and repeating
  /// those on each Cmd-Tab would be a nag.
  bool get owed => _owed ?? true;

  /// Whether a push is in flight or queued — enough on its own for a resume,
  /// which need not add another behind it.
  bool get busy => _pending > 0;

  /// Runs [send] once every push already queued has finished, and hands
  /// what it reports to [onReport].
  ///
  /// **Queued, never dropped.** A push already in flight when a sync
  /// finishes was built from the store *before* that sync; skipping the
  /// second one would lose exactly the practice the sync just fetched. A
  /// repeat after a grant is one more request, which Nestwatch's day latch
  /// answers without paying twice.
  ///
  /// [send] answers null when this install is not linked to a Nestwatch,
  /// which is nothing owed and nothing to say.
  Future<void> push(Future<PushReport?> Function() send) {
    _pending++;
    final run = _tail.then((_) => _once(send));
    _tail = run.catchError((Object _) {});
    return run.whenComplete(() => _pending--);
  }

  Future<void> _once(Future<PushReport?> Function() send) async {
    _owed ??= false;
    PushReport? report;
    try {
      report = await send();
    } catch (_) {
      // Nothing reached the PC — a keychain that would not hand over the
      // Nestwatch cookie, a store read that failed — so the time is owed
      // exactly as an unreachable PC's is, and says as little. Thrown, it
      // landed in whichever caller's catch it met: the launch push in the
      // store opener's, as a store that could not be opened, and a sync's,
      // as a sync that did not finish.
      report = const PushReport(PushResult.unreached);
    }
    if (report == null) {
      _owed = false;
      return;
    }
    _owed = report.result == PushResult.unreached;
    onReport(report);
  }
}
