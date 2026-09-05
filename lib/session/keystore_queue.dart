import 'dart:async';

/// One keystore operation at a time — for every caller in this isolate,
/// which today means every caller there is.
///
/// **"Process-wide" was claimed here and is not what a `static` gives you.**
/// Dart statics are per-isolate; measured 2026-09-02 by spawning a second
/// isolate and watching it start with its own empty queue. The claim holds in
/// the shipped app only because exactly one isolate touches the keystore —
/// drift's background isolate receives the database key as a copied `String`
/// and never asks for it. Anything that adds a second engine or isolate with
/// keystore access (a background-sync worker, for instance) steps outside
/// this guard and must bring its own serialisation — and note that an OS file
/// lock is not it: `RandomAccessFile.lock` is process-scoped, so a second
/// isolate in the same process acquires it in 0ms (also measured).
///
/// **This exists because two overlapping reads bricked the app.** On a fresh
/// Android install, `_loadSession` and `_openDatabase` were each fired as an
/// unawaited future from `initState`; both reach `flutter_secure_storage`, and
/// concurrently they deadlock on its platform channel. The symptom is the
/// worst kind available: the launch image, forever, with no crash, no log
/// line and no database created.
///
/// **Sequencing the two callers fixed that instance and not the class.** The
/// two overlapping calls were an accident of scheduling — they had been one
/// frame apart since Phase 1 and only met when the localisation delegates
/// changed what else the first frame waits on. A third caller added later
/// would be one accident away all over again, and would fail the same
/// unsearchable way.
///
/// So the invariant is enforced where it can be, rather than remembered at
/// each call site: every keystore operation in this app goes through [run],
/// and [run] does not start one until the last has finished.
///
/// **Not a lock, a queue.** A lock that could be forgotten is the thing being
/// replaced. Chaining onto the previous future means the ordering is a
/// property of the type rather than of everybody's discipline.
///
/// Failures do not poison the chain: an operation that throws still releases
/// the next one, because a keystore error on launch must not silently prevent
/// every later read.
abstract final class KeystoreQueue {
  /// The tail of the queue. Completed to begin with, so the first call runs
  /// immediately rather than waiting for a timer.
  static Future<void> _tail = Future<void>.value();

  /// Runs [operation] once every operation queued before it has finished.
  static Future<T> run<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    // The chain advances on failure as well as success, hence the swallow —
    // the error still reaches the caller through `result`.
    _tail = result.then<void>((_) {}, onError: (_, _) {});
    return result;
  }

  /// Whether anything is currently queued. Tests only.
  ///
  /// Exposed so a test can assert the queue drains rather than sampling a
  /// timer and hoping. Note that `await`ing it inside `testWidgets` parks
  /// forever — that body runs under `FakeAsync`, whose clock only advances
  /// when the test pumps — so a widget test pumps instead.
  static Future<void> get idle => _tail;

  /// Empties the chain. **Tests only, and specifically `setUp`.**
  ///
  /// [_tail] is a `static`, so it is per-isolate — and a test *file* is one
  /// isolate running many tests. A widget test that ends while a keystore
  /// operation is still in flight leaves the tail permanently unresolved, and
  /// every keystore call in every later test in that file chains behind it and
  /// never runs. There is no error: the futures simply never complete, so the
  /// failures land on whatever the screen happened to say, one or more tests
  /// away from the one that caused them.
  ///
  /// That is not hypothetical — it is how it was found. Adding a keystore read
  /// to a screen's load made five tests fail in a file where only one had
  /// changed, and each of them passed in isolation.
  ///
  /// Discarding rather than draining is deliberate: the pending operation
  /// belongs to a test that has already finished, and waiting for it is the
  /// hang this exists to prevent.
  ///
  /// **Call it inside the test body, never from `setUp`.** `setUp` runs in the
  /// real zone; a `testWidgets` body runs under `FakeAsync`. A future created
  /// in the real zone has its continuations queued where the fake clock never
  /// looks, so every operation chaining onto a tail made there parks forever —
  /// trading a jam that starts after one bad test for one that starts
  /// immediately, in every test. Both were measured; the second is worse and
  /// looks identical from the failure message.
  static void resetForTest() => _tail = Future<void>.value();
}
