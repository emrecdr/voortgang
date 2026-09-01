import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/dashboard/dashboard_screen.dart';
import 'package:voortgang/parser/events.dart';
import 'package:voortgang/parser/parser_service.dart';
import 'package:voortgang/store/database.dart';
import '../support/captured.dart';
import '../support/seed_snapshot.dart';
import '../support/screen_text.dart';
import '../support/localised.dart';

/// The assembly, not the panels.
///
/// Each panel has its own suite; what is untested until here is the screen's
/// own behaviour when there is nothing to assemble — which is the state a new
/// user actually meets first, and the one where three empty panels would read
/// as breakage rather than as an empty record.
/// A database holding one attempt, observed [observedAt].
///
/// The screen renders its header only when there is something to age — an
/// empty store gets `_firstRun` instead — so a banner test needs at least one
/// event in the table, descended from a real snapshot row.
///
/// The snapshot used to be omitted, on the grounds that foreign keys were not
/// enforced. They are now, and this is the state the store can actually hold.
Future<AppDatabase> databaseWithOneAttempt(DateTime observedAt) async {
  final database = AppDatabase(NativeDatabase.memory());
  final attempt = ExerciseAttempt(
    exerciseId: 1,
    topicId: capturedTopicId,
    topicTitle: capturedTopicTitle,
    chapterId: capturedChapterId,
    chapterTitle: capturedChapterTitle,
    subjectId: capturedSubjectId,
    subjectName: capturedSubjectName,
    finishedAt: observedAt,
    elapsedSeconds: 60,
    questionsTotal: 10,
    correctCount: 5,
    incorrectCount: 5,
    percentage: 50,
    localizedGrade: null,
    targetGrade: null,
    observedAt: observedAt,
  );
  await database.into(database.parsedEvents).insert(
        EventCodec.toCompanion(attempt,
            snapshotId: await seedSnapshot(database),
            parserVersion: ParserVersion.current),
      );
  return database;
}

void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(localisedApp(home: child));
    await tester.pump();
  }

  testWidgets('with no database open it says so rather than showing zeros',
      (tester) async {
    await pump(tester, const DashboardScreen(database: null));
    expect(find.textContaining('Opening the local database'), findsOneWidget);
  });

  testWidgets('a store that failed to open is not reported as still opening',
      (tester) async {
    // These two states were rendered identically, because both leave
    // `database` null. "Opening the local database…" is a promise, and for a
    // store that cannot be opened it is a promise the app will never keep --
    // it said it forever, with the explanation on a screen a parent has no
    // reason to visit.
    //
    // Encryption is what made this worth fixing rather than noting: a
    // keystore entry that is gone takes the store with it, which is a cause a
    // parent can actually meet.
    await pump(
      tester,
      const DashboardScreen(
        database: null,
        databaseError: 'The local database could not be opened '
            '(SqliteException).',
      ),
    );
    expect(find.textContaining('could not be opened'), findsOneWidget);
    expect(find.textContaining('Opening the local database'), findsNothing);
  });

  group('the way out of a store that cannot be read', () {
    // Encryption is what made a permanent failure possible. Before it, every
    // reason the store could fail to open was transient or a bug; a key that
    // is gone is neither — the file is intact, correct and unreadable, and
    // retrying cannot change that.

    testWidgets('offers to start again, and asks first', (tester) async {
      var discarded = false;
      await pump(
        tester,
        DashboardScreen(
          database: null,
          databaseError: 'could not be opened (SqliteException).',
          onDiscardStore: () async => discarded = true,
        ),
      );

      await tester.tap(find.text('Delete the local copy and start again'));
      await tester.pumpAndSettle();

      expect(discarded, isFalse,
          reason: 'tapping must open the confirmation, not delete');
      expect(find.text('Start the local copy again?'), findsOneWidget);
    });

    testWidgets('declining leaves the store alone', (tester) async {
      var discarded = false;
      await pump(
        tester,
        DashboardScreen(
          database: null,
          databaseError: 'could not be opened.',
          onDiscardStore: () async => discarded = true,
        ),
      );
      await tester.tap(find.text('Delete the local copy and start again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep it'));
      await tester.pumpAndSettle();

      expect(discarded, isFalse);
    });

    testWidgets('confirming runs it', (tester) async {
      var discarded = false;
      await pump(
        tester,
        DashboardScreen(
          database: null,
          databaseError: 'could not be opened.',
          onDiscardStore: () async => discarded = true,
        ),
      );
      await tester.tap(find.text('Delete the local copy and start again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete and start again'));
      await tester.pumpAndSettle();

      expect(discarded, isTrue);
    });

    testWidgets('the confirmation says what does not come back',
        (tester) async {
      // The honest half. Practice history is re-fetchable — StudyGo serves
      // dated history, which is what this whole app rests on. The record that
      // a topic was *unchanged* at a given moment is not: it was established
      // by asking at that moment.
      await pump(
        tester,
        DashboardScreen(
          database: null,
          databaseError: 'could not be opened.',
          onDiscardStore: () async {},
        ),
      );
      await tester.tap(find.text('Delete the local copy and start again'));
      await tester.pumpAndSettle();

      final text = screenText(tester);
      expect(text, contains('does not touch anything on StudyGo'));
      expect(text, contains('does not come back'));
      expect(text, contains('no undo'));
    });

    testWidgets('a working store offers no such control', (tester) async {
      // The guard that matters most. A destructive control on a healthy
      // screen is worse than no control at all.
      final database = await databaseWithOneAttempt(DateTime.now());
      addTearDown(database.close);
      await pump(tester, DashboardScreen(database: database));
      await tester.pumpAndSettle();

      expect(find.textContaining('Delete the local copy'), findsNothing);
    });
  });

  testWidgets('the failure names a type and never a message', (tester) async {
    // The rule the refresh error already follows. A sqlite exception can
    // quote the statement parameter it failed on, and that parameter is a raw
    // StudyGo response body -- which is where the child's answers live.
    await pump(
      tester,
      const DashboardScreen(
        database: null,
        databaseError: 'The local database could not be opened '
            '(SqliteException).\n\nNothing has been lost from StudyGo.',
      ),
    );
    final text = screenText(tester);
    expect(text, contains('SqliteException'));
    expect(text, isNot(contains('INSERT')));
    expect(text, isNot(contains('raw')));
  });

  testWidgets('offers the debug shell when there is nothing to show',
      (tester) async {
    var opened = false;
    await pump(
      tester,
      DashboardScreen(
        database: null,
        onOpenDebugShell: () => opened = true,
      ),
    );

    // The shell is reachable from the app bar even before any data exists;
    // it is the only surface that can explain why there is none.
    await tester.tap(find.byIcon(Icons.build_outlined));
    await tester.pump();
    expect(opened, isTrue);
  });

  testWidgets('hides the sync control when there is no session',
      (tester) async {
    await pump(tester, const DashboardScreen(database: null));
    expect(find.byIcon(Icons.sync), findsNothing);
  });

  testWidgets('a refresh that threw says so, and keeps saying it',
      (tester) async {
    // Not a snackbar. The one thing a parent would do about this is press the
    // button again, and a message that has faded by the time they look up
    // from the spinner cannot be acted on.
    await pump(
      tester,
      const DashboardScreen(
        database: null,
        syncError: 'The refresh did not finish (SqliteException).',
      ),
    );
    expect(find.textContaining('did not finish'), findsOneWidget);

    // Still there a frame later: nothing dismisses it but the next refresh.
    await tester.pump(const Duration(seconds: 8));
    expect(find.textContaining('did not finish'), findsOneWidget);
  });

  testWidgets('with nothing wrong there is no error strip', (tester) async {
    await pump(tester, const DashboardScreen(database: null));
    expect(find.byIcon(Icons.sync_problem), findsNothing);
  });

  group('a refresh that is taking a while', () {
    testWidgets('says nothing while it is still quick', (tester) async {
      // A steady-state refresh is over inside the threshold. A strip that
      // appeared and vanished again would be noise, and the spinner in the
      // bar already says the app is busy.
      await pump(
        tester,
        const DashboardScreen(
          database: null,
          syncing: true,
          syncElapsed: Duration(milliseconds: 900),
        ),
      );
      expect(find.textContaining('Fetching practice'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('explains itself once it is not', (tester) async {
      await pump(
        tester,
        const DashboardScreen(
          database: null,
          syncing: true,
          syncElapsed: Duration(seconds: 12),
        ),
      );
      expect(find.textContaining('Fetching practice'), findsOneWidget);
      expect(find.textContaining('12s'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
    });

    testWidgets('counts in minutes once a backfill is really running',
        (tester) async {
      // The case this exists for. A first backfill runs for minutes with no
      // per-request progress to report, so a number that visibly advances is
      // the only evidence the app is working rather than hung.
      await pump(
        tester,
        const DashboardScreen(
          database: null,
          syncing: true,
          syncElapsed: Duration(minutes: 3, seconds: 7),
        ),
      );
      expect(find.textContaining('3m 7s'), findsOneWidget);
    });

    testWidgets('a finished refresh leaves nothing behind', (tester) async {
      await pump(tester, const DashboardScreen(database: null));
      expect(find.textContaining('Fetching practice'), findsNothing);
    });
  });

  testWidgets('a sync in flight disables the control rather than hiding it',
      (tester) async {
    await pump(
      tester,
      DashboardScreen(
        database: null,
        syncing: true,
        onSync: () async {},
      ),
    );

    // Disabled and visibly working: a control that vanished mid-run would
    // read as the app having lost the session.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.sync), findsNothing);
  });

  group('what the last sync could not do', () {
    // The banners these assert on live in `header.dart` and were already
    // tested there against a hand-built SyncFreshness. What was never tested
    // — and was in fact broken — is that the screen ever passes the flags in.
    // `_freshness` built a SyncFreshness from the events alone, so both of
    // these banners were unreachable in the running app.
    late AppDatabase database;

    setUp(() async {
      database = await databaseWithOneAttempt(DateTime.now());
    });

    tearDown(() async => database.close());

    Future<void> pumpDashboard(
      WidgetTester tester, {
      bool sessionExpired = false,
      bool syncIncomplete = false,
    }) async {
      await tester.pumpWidget(localisedApp(
        home: DashboardScreen(
          database: database,
          sessionExpired: sessionExpired,
          syncIncomplete: syncIncomplete,
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('an expired session is named on the screen', (tester) async {
      await pumpDashboard(tester, sessionExpired: true);
      expect(
        find.textContaining('session has expired'),
        findsOneWidget,
      );
    });

    testWidgets('an incomplete run warns the numbers may be low',
        (tester) async {
      await pumpDashboard(tester, syncIncomplete: true);
      expect(
        find.textContaining('did not get everything'),
        findsOneWidget,
      );
    });

    testWidgets('a clean run says neither', (tester) async {
      await pumpDashboard(tester);
      expect(find.textContaining('session has expired'), findsNothing);
      expect(find.textContaining('did not get everything'), findsNothing);
    });

    testWidgets('an expired session replaces the incomplete note',
        (tester) async {
      // SyncReport sets both on a 401, and the expiry is the cause. Saying
      // "did not get everything" underneath "the session has expired" adds a
      // sentence and no information.
      await pumpDashboard(tester, sessionExpired: true, syncIncomplete: true);
      expect(find.textContaining('session has expired'), findsOneWidget);
      expect(find.textContaining('did not get everything'), findsNothing);
    });
  });

  group('the derived view is computed once per change, not once per frame',
      () {
    /// The memoised body, as the screen actually hands it to the scroll view.
    ///
    /// Identity is the assertion. `_buildView` caches a `_DashboardView` and
    /// hands back the same `body` widget until one of its inputs moves, so a
    /// rebuild that changed nothing the report depends on must yield the very
    /// same object. Rebuilding it would produce an equal-looking widget that
    /// is not identical, which is precisely the difference between the cache
    /// working and the cache being decorative.
    Widget bodyOf(WidgetTester tester) => tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .child;

    Future<void> pumpWith(
      WidgetTester tester,
      AppDatabase database,
      Duration elapsed,
    ) async {
      await tester.pumpWidget(localisedApp(
        home: DashboardScreen(database: database, syncElapsed: elapsed),
      ));
      await tester.pump();
    }

    testWidgets('the sync ticker does not re-derive every metric',
        (tester) async {
      // The real case, not a contrived one. `_HomePageState._refresh` runs a
      // one-second `Timer.periodic` for the whole length of a sync purely to
      // advance the elapsed counter, and every one of those ticks rebuilds
      // this screen. Before the memo each tick re-ran `standingAt` — five
      // passes over the entire event stream — plus two report assemblies, for
      // a list that had not changed.
      final database = await databaseWithOneAttempt(DateTime.now());
      addTearDown(database.close);

      await pumpWith(tester, database, const Duration(seconds: 3));
      final first = bodyOf(tester);

      await pumpWith(tester, database, const Duration(seconds: 4));
      expect(bodyOf(tester), same(first),
          reason: 'a tick of the elapsed counter rebuilt the whole report');
    });

    testWidgets('moving the cursor does re-derive it', (tester) async {
      // The other half, and the one that keeps the test honest: a cache that
      // never invalidates would pass the assertion above by showing stale
      // numbers forever.
      final database = await databaseWithOneAttempt(DateTime.now());
      addTearDown(database.close);

      await pumpWith(tester, database, const Duration(seconds: 3));
      final onDay = bodyOf(tester);

      await tester.tap(find.text('Week'));
      await tester.pump();
      expect(bodyOf(tester), isNot(same(onDay)),
          reason: 'switching period showed the previous period\'s report');
    });
  });
}
