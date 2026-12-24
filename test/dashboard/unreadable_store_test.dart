import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/dashboard_screen.dart';
import 'package:voortgang/parser/parser_service.dart';
import 'package:voortgang/store/database.dart';

import '../support/localised.dart';
import '../support/screen_text.dart';
import '../support/seed_snapshot.dart';

/// What the dashboard says when the store opens but will not read.
///
/// **This file exists because that branch had never been executed.** No test
/// anywhere referenced `couldNotReadEvents`; the screen rendered
/// `'${l.couldNotReadEvents}\n\n$_error'` with `_error` holding the raw
/// caught object, and nothing could fail.
///
/// The leak that hides behind is not sqlite-specific and not hypothetical:
///
///   * `ParsedEventStore.allEvents()` builds its list with no per-row guard,
///     so one unreadable row throws out of the whole read.
///   * `EventCodec.decode` calls `jsonDecode` on [ParsedEvents.payload].
///   * Dart's `FormatException` quotes the source it choked on — verified in
///     a scratch VM, not assumed.
///   * That source is the column holding the free text a child typed.
///
/// So a single corrupt byte printed a child's answer onto the parent's main
/// screen — the exact outcome `ParsedEventRow`'s hand-written redacting
/// `toString` exists to prevent, reintroduced one layer up.
///
/// The payload below therefore carries a sentence that could only have come
/// from the stored answer, so the assertion names a leak as the leak rather
/// than as a count.
void main() {
  /// The text a `FormatException` would quote if it quoted the payload.
  ///
  /// Distinctive on purpose: a failure message says *this sentence reached
  /// the screen*, rather than reporting that some string was too long.
  const answer = 'de hoofdstad van Frankrijk is Parijs';

  /// A store whose one event row cannot be decoded.
  ///
  /// Truncated JSON rather than a wrong type, because truncation is what
  /// makes `FormatException` quote its input — a well-formed payload with an
  /// unexpected shape throws a `TypeError`, which carries no source text and
  /// would let this test pass against the very bug it exists for.
  Future<AppDatabase> databaseWithAnUnreadableRow() async {
    final database = AppDatabase(NativeDatabase.memory());
    await database.into(database.parsedEvents).insert(
          ParsedEventsCompanion.insert(
            snapshotId: await seedSnapshot(database),
            parserVersion: ParserVersion.current,
            type: 'exerciseAttempt',
            occurredAt: Value(DateTime.utc(2026, 9, 1)),
            payload: '{"observedAt":1,"answer":"$answer"',
          ),
        );
    return database;
  }

  /// The screen over that store, and everything it managed to say.
  ///
  /// The three tests below vary in what they assert and in nothing else, so
  /// the setup is stated once — the shape `header_test.dart`'s own `pump`
  /// helper already uses.
  Future<String> pumpUnreadable(WidgetTester tester) async {
    final database = await databaseWithAnUnreadableRow();
    addTearDown(database.close);

    await tester.pumpWidget(localisedApp(home: DashboardScreen(
      database: database,
      // As the app passes it for every store but one from a newer version,
      // and that one never gets as far as being read.
      onDiscardStore: () async {},
    )));
    await tester.pumpAndSettle();
    return screenText(tester);
  }

  testWidgets('a payload that cannot be decoded never reaches the screen',
      (tester) async {
    expect(await pumpUnreadable(tester), isNot(contains(answer)),
        reason: 'the stored answer must not survive into an error message');
  });

  testWidgets('it says the practice could not be read, and names the type',
      (tester) async {
    // The positive half, and the one that makes the assertion above mean
    // something: a screen that rendered nothing at all would satisfy an
    // `isNot(contains(...))` perfectly.
    final text = await pumpUnreadable(tester);
    expect(text, contains('could not be read'));
    // The type, which is what a parent can quote to somebody who can help,
    // and which carries nothing from the payload.
    expect(text, contains('FormatException'));
  });

  testWidgets('it offers the same explanation the open failure gets',
      (tester) async {
    // Both faults mean "the local copy is unreadable" and both are
    // survivable. Before this, one got a dedicated screen naming what was
    // safe and the other got two lines of bare text.
    expect(await pumpUnreadable(tester),
        contains('Nothing has happened to the StudyGo'));
  });
}
