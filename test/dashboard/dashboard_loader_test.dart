import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/dashboard_loader.dart';
import 'package:voortgang/metrics/goal.dart';
import 'package:voortgang/store/database.dart';

import '../support/seeded_database.dart';

/// The dashboard's one read of the store, asserted without a widget.
///
/// **That is the point of it existing.** These rules — that a failure becomes
/// a type before anything can render it, that the settings and the events
/// come from the same read — used to live inside a twelve-hundred-line
/// `State`, reachable only by pumping a screen with a database under it. A
/// test could confirm what appeared; it could not confirm what was *not*
/// allowed to appear.
void main() {
  test('reads the events and the settings together', () async {
    // One read answers both, which is what stops the header rendering a goal
    // against a stale event list.
    final database = await databaseWithOneAttempt(DateTime.utc(2026, 9, 1));
    addTearDown(database.close);
    await PreferencesStore(database).setPracticeGoal(PracticeGoal(4));

    final data = await DashboardLoader(database).load();

    expect(data.failed, isFalse);
    expect(data.events, hasLength(1));
    expect(data.goal?.daysPerWeek, 4);
  });

  test('an unset goal is null rather than zero', () async {
    // Zero days is not a goal anybody set, and storing the absence of one as
    // a number invites arithmetic on it.
    final database = await databaseWithOneAttempt(DateTime.utc(2026, 9, 1));
    addTearDown(database.close);

    final data = await DashboardLoader(database).load();

    expect(data.goal, isNull);
    expect(data.nestwatchLinked, isFalse);
  });

  test('a store that cannot be read yields a type, never the exception',
      () async {
    // **The rule this class exists to make unbreakable.** `EventCodec.decode`
    // calls `jsonDecode` on a payload; Dart's `FormatException` quotes the
    // source it choked on; and that source is the column holding free text a
    // child typed into an exercise. One corrupt byte once printed a child's
    // answer onto the parent's dashboard.
    //
    // A corrupt payload rather than a closed connection, because this is the
    // failure the rule was written for: the free text is *in* the payload, so
    // the exception that quotes it is the one a real store produces.
    final database = await databaseWithOneAttempt(DateTime.utc(2026, 9, 1));
    addTearDown(database.close);
    await database.customStatement(
      "update parsed_events set payload = 'de-afstand-van-een-punt'",
    );

    final data = await DashboardLoader(database).load();

    expect(data.failed, isTrue);
    expect(data.errorType, isNotNull);
    // A type name has no spaces in it. An exception's `toString()` does, and
    // that is exactly the thing that must never reach here.
    expect(data.errorType, isNot(contains(' ')));
    expect(data.events, isEmpty);
  });

  test('survives a payload that parses but is the wrong shape', () async {
    // A different failure from the one above, and the screen has no try/catch
    // any more: if this class can throw, a bad row takes the app down instead
    // of explaining itself. Valid JSON, so `jsonDecode` succeeds and the
    // codec is what objects.
    final database = await databaseWithOneAttempt(DateTime.utc(2026, 9, 1));
    addTearDown(database.close);
    await database.customStatement(
      "update parsed_events set payload = '[]'",
    );

    await expectLater(DashboardLoader(database).load(), completes);
    expect((await DashboardLoader(database).load()).failed, isTrue);
  });
}
