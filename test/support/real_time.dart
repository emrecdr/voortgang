import 'package:flutter_test/flutter_test.dart';

/// Steps real time and frames until [done], or until [limit] steps have
/// passed.
///
/// For work fake time cannot wait for: a real file being written, a job on
/// another isolate. Each await on it needs a real moment to land and a frame
/// to resume in — `pump` alone gives only the frame, and `pumpAndSettle`
/// never returns while a spinner turns.
Future<void> pumpUntilReal(
  WidgetTester tester,
  bool Function() done, {
  Duration step = const Duration(milliseconds: 20),
  int limit = 500,
}) async {
  for (var i = 0; i < limit && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(step));
    await tester.pump();
  }
}
