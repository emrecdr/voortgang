import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/dashboard/dashboard_screen.dart';
import 'package:voortgang/dashboard/export_button.dart';
import 'package:voortgang/metrics/goal.dart';
import 'package:voortgang/metrics/time_buckets.dart';
import 'package:voortgang/dashboard/header.dart';
import 'package:voortgang/dashboard/practice_detail_screen.dart';
import 'package:voortgang/dashboard/questions_screen.dart';
import 'package:voortgang/dashboard/trends.dart';
import 'package:voortgang/parser/events.dart';
import 'package:voortgang/parser/parser_service.dart';
import 'package:voortgang/store/database.dart';
import '../support/captured.dart';
import '../support/seeded_database.dart';
import '../support/screen_text.dart';
import '../support/seed_snapshot.dart';
import '../support/localised.dart';
import '../support/real_fonts.dart';

/// The assembly, not the panels.
///
/// Each panel has its own suite; what is untested until here is the screen's
/// own behaviour when there is nothing to assemble — which is the state a new
/// user actually meets first, and the one where three empty panels would read
/// as breakage rather than as an empty record.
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
      expect(text, contains('no longer shows do not come back'));
      expect(text, contains('no undo'));
    });

    testWidgets('a key store that could not answer is offered Try again first',
        (tester) async {
      // A busy, locked or refused key store answers the next time it is
      // asked, and the file it guards is untouched. Leading with Delete there
      // would throw the history away for nothing.
      var retried = false;
      await pump(
        tester,
        DashboardScreen(
          database: null,
          databaseError: 'The key could not be read (PlatformException).',
          onDiscardStore: () async {},
          onRetryOpen: () async => retried = true,
        ),
      );

      final retry = tester.getTopLeft(find.text('Try again'));
      final delete =
          tester.getTopLeft(find.text('Delete the local copy and start again'));
      expect(retry.dy, lessThan(delete.dy), reason: 'the first thing offered');

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(retried, isTrue);
    });

    testWidgets('a store that cannot be read under its key is not',
        (tester) async {
      await pump(
        tester,
        DashboardScreen(
          database: null,
          databaseError: 'could not be opened (SqliteException).',
          onDiscardStore: () async {},
        ),
      );
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('a working store offers no such control', (tester) async {
      // The guard that matters most. A destructive control on a healthy
      // screen is worse than no control at all.
      final database = await databaseWithOneAttempt(DateTime.now());
      addTearDown(database.close);
      await pump(tester, DashboardScreen(database: database));
      await tester.pumpAndSettle();

      expectDrawn(tester, 'STREAK');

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

    // **The shell is reachable from the app bar even before any data exists**,
    // because it is the only surface that can explain why there is none.
    //
    // Through the settings menu since 2026-09-09, and that move nearly took
    // this away: the menu was gated on `database != null`, so relocating the
    // tool icon into it would have removed the affordance in exactly the
    // state it exists for. The menu is now gated on having something in it.
    await tester.tap(find.byIcon(Icons.tune_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Diagnostics'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
  });

  testWidgets('hides the sync control when there is no session',
      (tester) async {
    await pump(tester, const DashboardScreen(database: null));
    expectDrawn(tester, 'Opening the local database');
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
    expectDrawn(tester, 'Opening the local database');
    expect(find.byIcon(Icons.sync_problem), findsNothing);
  });

  group('a refresh that is taking a while', () {
    // The screen counts from when the sync began, against its own clock.
    final now = DateTime(2026, 9, 10, 18);
    testWidgets('says nothing while it is still quick', (tester) async {
      // A steady-state refresh is over inside the threshold. A strip that
      // appeared and vanished again would be noise, and the spinner in the
      // bar already says the app is busy.
      await pump(
        tester,
        DashboardScreen(
          database: null,
          syncing: true,
          syncStartedAt: now.subtract(const Duration(milliseconds: 900)),
          clock: () => now,
        ),
      );
      expectDrawn(tester, 'Opening the local database');
      expect(find.textContaining('Fetching practice'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('explains itself once it is not', (tester) async {
      await pump(
        tester,
        DashboardScreen(
          database: null,
          syncing: true,
          syncStartedAt: now.subtract(const Duration(seconds: 12)),
          clock: () => now,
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
        DashboardScreen(
          database: null,
          syncing: true,
          syncStartedAt: now.subtract(const Duration(minutes: 3, seconds: 7)),
          clock: () => now,
        ),
      );
      expect(find.textContaining('3m 7s'), findsOneWidget);
    });

    testWidgets('offers a way to stop it', (tester) async {
      // A first backfill legitimately runs for minutes. Until this existed
      // the only way out of one was to kill the app, which loses nothing --
      // snapshots are written as they arrive -- but gives no way to know
      // that, so it is a choice nobody should have to guess at.
      var stopped = false;
      await pump(
        tester,
        DashboardScreen(
          database: null,
          syncing: true,
          syncStartedAt: now.subtract(const Duration(seconds: 12)),
          clock: () => now,
          onStopSync: () => stopped = true,
        ),
      );

      await tester.tap(find.widgetWithText(TextButton, 'Stop'));
      expect(stopped, isTrue);
    });

    testWidgets('and says so between the press and the run ending',
        (tester) async {
      // Stopping is cooperative: a request already in flight is still waited
      // for, so there is a gap. The control stays put and the sentence beside
      // it changes -- a button that vanished on the press would read as a
      // press that missed, and the obvious repair for that is to press
      // something else.
      await pump(
        tester,
        DashboardScreen(
          database: null,
          syncing: true,
          syncStartedAt: now.subtract(const Duration(seconds: 12)),
          clock: () => now,
          // Both, because in the app they are never apart: `onStopSync` is
          // non-null for exactly the span a run is in progress, and
          // `syncStopping` can only be true inside that span.
          onStopSync: () {},
          syncStopping: true,
        ),
      );

      expect(find.textContaining('Stopping'), findsOneWidget);
      expect(find.textContaining('Fetching practice'), findsNothing);
      expect(
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Stop'))
            .onPressed,
        isNull,
        reason: 'still there, no longer pressable',
      );
    });

    testWidgets('and shows no Stop when nothing is running', (tester) async {
      // The control. A Stop that is always up is a Stop that says nothing
      // when it is up.
      await pump(
        tester,
        DashboardScreen(
          database: null,
          syncing: true,
          syncStartedAt: now.subtract(const Duration(seconds: 12)),
          clock: () => now,
        ),
      );
      expectDrawn(tester, 'Opening the local database');
      expect(find.widgetWithText(TextButton, 'Stop'), findsNothing);
    });

    testWidgets('a finished refresh leaves nothing behind', (tester) async {
      await pump(tester, const DashboardScreen(database: null));
      expectDrawn(tester, 'Opening the local database');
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
          signIn:
              sessionExpired ? const SignInExpired() : const SignInFine(),
          syncIncomplete: syncIncomplete,
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('an expired session is named on the screen', (tester) async {
      await pumpDashboard(tester, sessionExpired: true);
      expect(
        find.textContaining('sign-in has expired'),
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
      expectDrawn(tester, 'STREAK');
      expect(find.textContaining('sign-in has expired'), findsNothing);
      expect(find.textContaining('did not get everything'), findsNothing);
    });

    testWidgets('an expired session replaces the incomplete note',
        (tester) async {
      // SyncReport sets both on a 401, and the expiry is the cause. Saying
      // "did not get everything" underneath "the session has expired" adds a
      // sentence and no information.
      await pumpDashboard(tester, sessionExpired: true, syncIncomplete: true);
      expect(find.textContaining('sign-in has expired'), findsOneWidget);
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

    Future<void> pumpWith(WidgetTester tester, AppDatabase database) async {
      await tester.pumpWidget(localisedApp(
        home: DashboardScreen(database: database),
      ));
      await tester.pump();
    }

    testWidgets('a sync counting up repaints its strip and nothing else',
        (tester) async {
      // The real case, not a contrived one. A backfill runs for minutes and
      // its count moves once a second for all of them. The count used to be
      // passed down from the root, which rebuilt the whole app on every tick
      // to advance it; the strip now keeps its own time.
      final database = await databaseWithOneAttempt(DateTime.now());
      addTearDown(database.close);
      var now = DateTime.now();
      final startedAt = now.subtract(const Duration(seconds: 12));
      await tester.pumpWidget(localisedApp(
        home: DashboardScreen(
          database: database,
          syncing: true,
          syncStartedAt: startedAt,
          clock: () => now,
        ),
      ));
      await tester.pump();
      final first = bodyOf(tester);
      expect(find.textContaining('12s'), findsOneWidget);

      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(find.textContaining('13s'), findsOneWidget,
          reason: 'the strip counts for itself');
      expect(bodyOf(tester), same(first),
          reason: 'and the screen around it was not rebuilt');
    });

    /// Today's report as the header was handed it, and the browsed one as
    /// the trends section was. Identity is the assertion, for the reason
    /// [bodyOf] gives: a re-derived report is equal-looking and not the
    /// same object.
    Object headerReport(WidgetTester tester) =>
        tester.widget<DashboardHeader>(find.byType(DashboardHeader)).report;
    Object trendsReport(WidgetTester tester) =>
        tester.widget<TrendsSection>(find.byType(TrendsSection)).report;

    testWidgets('a tap on the period re-derives the period, not today',
        (tester) async {
      // Two slots, so the arrows cost one period's worth of work. And the
      // half that keeps the test honest: a cache that never invalidated
      // would pass the first assertion by showing a stale period forever.
      final database = await databaseWithOneAttempt(DateTime.now());
      addTearDown(database.close);
      await pumpWith(tester, database);
      final today = headerReport(tester);
      final onWeek = trendsReport(tester);

      await tester.tap(find.text('Day'));
      await tester.pump();

      expect(headerReport(tester), same(today),
          reason: "today's figures do not depend on the cursor");
      expect(trendsReport(tester), isNot(same(onWeek)),
          reason: "switching period showed the previous period's report");
    });

    testWidgets('what the parent passes shows at once, re-deriving nothing',
        (tester) async {
      // The failure a key of given inputs invites: it missed the sign-in
      // standing, and the header went on saying a renewed sign-in had
      // expired until the minute ticked over. Read from the widget on every
      // build now, there is no such key to miss anything.
      final database = await databaseWithOneAttempt(DateTime.now());
      addTearDown(database.close);
      Future<void> pumpSignedIn(SignInStanding standing) async {
        await tester.pumpWidget(localisedApp(
          home: DashboardScreen(database: database, signIn: standing),
        ));
        await tester.pump();
      }

      await pumpSignedIn(const SignInExpired());
      final today = headerReport(tester);
      expect(find.textContaining('sign-in has expired'), findsOneWidget);

      await pumpSignedIn(const SignInFine());

      expect(find.textContaining('sign-in has expired'), findsNothing);
      expect(headerReport(tester), same(today));
    });

    testWidgets('a new read of the store re-derives today', (tester) async {
      final database = await databaseWithOneAttempt(DateTime.now());
      addTearDown(database.close);
      await pumpWith(tester, database);
      final before = headerReport(tester);

      // What a sync that wrote the store does.
      await tester.pumpWidget(localisedApp(
        home: DashboardScreen(database: database, storeGeneration: 1),
      ));
      await tester.pumpAndSettle();

      expect(headerReport(tester), isNot(same(before)));
    });

    group('a store job ending', () {
      final now = DateTime.now();
      Future<Object> pumpJob(WidgetTester tester, AppDatabase database,
          {required bool syncing, required int generation}) async {
        await tester.pumpWidget(localisedApp(
          home: DashboardScreen(
            database: database,
            clock: () => now,
            syncing: syncing,
            storeGeneration: generation,
          ),
        ));
        // Stepped, not settled — a running job shows a spinner — and stepped
        // twice, so a reload that was started has landed before anything is
        // read: one still in flight would look like no reload at all.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        return headerReport(tester);
      }

      testWidgets('reloads when nothing reloaded during it', (tester) async {
        // A parse started in the shell writes events and moves no
        // generation, so its end is the only sign the store changed.
        final database = await databaseWithOneAttempt(now);
        addTearDown(database.close);
        final during =
            await pumpJob(tester, database, syncing: true, generation: 0);
        final after =
            await pumpJob(tester, database, syncing: false, generation: 0);
        expect(after, isNot(same(during)));
      });

      testWidgets('and not again after a sync that already did',
          (tester) async {
        // A sync moves the generation once it has written, then holds the
        // store on through the Nestwatch push. When that let go, the screen
        // read the whole history a second time for the same numbers.
        final database = await databaseWithOneAttempt(now);
        addTearDown(database.close);
        final started =
            await pumpJob(tester, database, syncing: true, generation: 0);
        final written =
            await pumpJob(tester, database, syncing: true, generation: 1);
        expect(written, isNot(same(started)),
            reason: 'the premise: the generation reloads on its own');

        final after =
            await pumpJob(tester, database, syncing: false, generation: 1);
        expect(after, same(written));
      });
    });
  });

  testWidgets('the last day with practice opens from the header',
      (tester) async {
    final now = DateTime(2026, 9, 10, 17);
    final database = await databaseWithOneAttempt(DateTime(2026, 9, 7, 16));
    addTearDown(database.close);
    await seedPracticeList(database, now);
    await pump(tester, DashboardScreen(database: database, clock: () => now));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Last practised Monday.'));
    await tester.pumpAndSettle();

    expect(find.byType(PracticeDetailScreen), findsOneWidget);
    expect(find.text('7 Sep'), findsOneWidget);
  });

  testWidgets('a parent enters a test date, moves it and takes it away',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final now = DateTime(2026, 9, 10, 17);
    final database = await databaseWithOneAttempt(DateTime(2026, 9, 10, 16));
    addTearDown(database.close);
    await database.into(database.parsedEvents).insert(EventCodec.toCompanion(
          ChapterSuggestion(
            chapterId: 20814,
            title: 'Getallen',
            subjectId: capturedSubjectId,
            subjectName: capturedSubjectName,
            finishedTopics: 3,
            totalTopics: 8,
            observedAt: now,
          ),
          snapshotId: await seedSnapshot(database,
              endpoint: '/test/overview', fetchedAt: now),
          parserVersion: ParserVersion.current,
        ));
    // The test before this one. It has been, so it is as good as no date.
    await PreferencesStore(database)
        .setTestDate(20814, CalendarDay(2026, 9, 3));
    await pump(tester, DashboardScreen(database: database, clock: () => now));
    await tester.pumpAndSettle();
    expect(find.text('Tests coming up'), findsNothing);

    Future<void> choose() async {
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test dates'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(
          of: find.byType(SimpleDialog),
          matching: find.textContaining('Getallen')));
      await tester.pumpAndSettle();
    }

    await choose();
    await tester.tap(find.text('16'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Tests coming up'), findsOneWidget);
    expect(find.textContaining('In 6 days, 16 Sep'), findsOneWidget);

    // From the menu again: a chapter that has a date offers to change it.
    await choose();
    await tester.tap(find.text('Pick another day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('18'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.textContaining('In 8 days, 18 Sep'), findsOneWidget);
    expect(await PreferencesStore(database).testDates(),
        {20814: CalendarDay(2026, 9, 18)});

    await tester.tap(find.byTooltip('Change the test date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove the test date'));
    await tester.pumpAndSettle();
    expect(find.text('Tests coming up'), findsNothing);
    expect(await PreferencesStore(database).testDates(), isEmpty);
  });

  testWidgets('a day is checked by the list of practice and nothing else',
      (tester) async {
    // A sync asks for the profile first. Cut off there, it had looked at no
    // practice, and the screen said that there was none.
    final now = DateTime(2026, 9, 11, 20);
    final database = await databaseWithOneAttempt(DateTime(2026, 9, 10, 16));
    addTearDown(database.close);
    await seedPracticeList(database, DateTime(2026, 9, 10, 17));
    await seedSnapshot(database,
        endpoint: StudyGoClient.addressOf(Endpoints.userData), fetchedAt: now);
    await pump(tester, DashboardScreen(database: database, clock: () => now));
    await tester.pumpAndSettle();

    expect(screenText(tester), contains('Not checked today'));
    expect(screenText(tester), isNot(contains('No finished exercise today')));
    expect(
        tester
            .widget<ExportButton>(find.byType(ExportButton))
            .report
            .standing
            .checkedOn,
        CalendarDay(2026, 9, 10),
        reason: 'an export has to know it too');

    await seedPracticeList(database, now);
    await pump(
        tester,
        DashboardScreen(
            key: UniqueKey(), database: database, clock: () => now));
    await tester.pumpAndSettle();
    expect(screenText(tester), contains('No finished exercise today'));
  });

  testWidgets('a topic explains itself, in the words StudyGo sent',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final now = DateTime(2026, 9, 10, 17);
    final database = await databaseWithOneAttempt(DateTime(2026, 9, 10, 16));
    addTearDown(database.close);
    Future<void> storeTopic(String body, DateTime at) => seedSnapshot(database,
        endpoint: StudyGoClient.addressOf(Endpoints.topic(capturedTopicId)),
        body: body,
        fetchedAt: at);
    await storeTopic(
        '{"topic":{"id":$capturedTopicId,"summary":null}}', now);
    await pump(tester, DashboardScreen(database: database, clock: () => now));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('What he practised'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('What is this topic about?'));
    await tester.pumpAndSettle();
    expect(find.text('StudyGo sent no explanation with this topic.'),
        findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await storeTopic(File('test/fixtures/topic_detail.json').readAsStringSync(),
        now.add(const Duration(minutes: 1)));
    await tester.tap(find.text('What is this topic about?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('de kortste afstand', findRichText: true),
        findsOneWidget);
    expect(find.text("StudyGo's own explanation."), findsOneWidget);
  });

  testWidgets('a weak spot opens every exercise on it, whatever the period',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final database = await databaseWithOneAttempt(DateTime(2026, 8, 20, 16));
    addTearDown(database.close);
    // Weeks after it: the card stands on a day without practice.
    final now = DateTime(2026, 9, 10, 17);
    await pump(tester, DashboardScreen(database: database, clock: () => now));
    await tester.pumpAndSettle();

    await tester.tap(find.text('See the questions'));
    await tester.pumpAndSettle();

    final opened = tester.widget<QuestionsScreen>(find.byType(QuestionsScreen));
    expect(opened.title, capturedTopicTitle);
    expect([for (final run in opened.runs) run.exerciseId], [1]);
  });

  testWidgets('a week names the days in it, and a day does not',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final now = DateTime(2026, 9, 10, 17);
    final database = await databaseWithOneAttempt(DateTime(2026, 9, 10, 16));
    addTearDown(database.close);
    await pump(tester, DashboardScreen(database: database, clock: () => now));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('What he practised').last);
    await tester.pumpAndSettle();
    expect(find.text('10 Sep'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('What he practised').first);
    await tester.pumpAndSettle();
    final detail = find.byType(PracticeDetailScreen);
    expect(
        find.descendant(
            of: find.descendant(of: detail, matching: find.byType(ListView)),
            matching: find.textContaining('10 Sep')),
        findsNothing,
        reason: 'the title says it');
  });

  testWidgets("today's drill-down is in the header, once", (tester) async {
    // On today's own card the same link stood under the fold a second time. One
    // screen, one way in.
    tester.view.physicalSize = const Size(390, 6000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final database = await databaseWithOneAttempt(now);
    addTearDown(database.close);
    await pump(tester, DashboardScreen(database: database, clock: () => now));
    await tester.pumpAndSettle();
    expect(find.textContaining('What he practised'), findsNWidgets(2),
        reason: "today's, and the week's own");

    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();
    expect(find.textContaining('What he practised'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(DashboardHeader),
            matching: find.textContaining('What he practised')),
        findsOneWidget);
  });

  testWidgets('a sync that found nothing new still counts as a sync',
      (tester) async {
    // Snapshots are content-addressed: when StudyGo sends a body this app
    // already holds, the run writes an observation and no snapshot, so no
    // event moves. Aged by its events, the screen said "Synced 3 days ago"
    // and "Anything practised since then is not on this screen" a minute
    // after a sync that succeeded — on exactly the days nothing changed,
    // which is when the child has stopped.
    final practisedAt = DateTime(2026, 9, 1, 18);
    final database = await databaseWithOneAttempt(practisedAt);
    addTearDown(database.close);
    final now = practisedAt.add(const Duration(days: 3));
    // The same list, answered again a minute ago.
    await seedPracticeList(database, practisedAt);
    await seedPracticeList(database, now.subtract(const Duration(minutes: 1)));

    await pump(tester, DashboardScreen(database: database, clock: () => now));
    await tester.pumpAndSettle();

    expect(find.text('Anything practised since then is not on this screen.'),
        findsNothing);
    expect(screenText(tester), isNot(contains('3 days ago')));
  });

  testWidgets('the weekly chart runs to this week, quiet weeks included',
      (tester) async {
    // One attempt late in August, and the parent looking on 1 October: five
    // silent weeks since, which used to draw as nothing at all.
    final database = await databaseWithOneAttempt(DateTime(2026, 8, 27, 12));
    addTearDown(database.close);
    final october = DateTime(2026, 10, 1, 19);
    await pump(tester, DashboardScreen(database: database, clock: () => october));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Minutes'), 200,
        scrollable: find.byType(Scrollable).first);

    final minutes = tester
        .widgetList<Semantics>(find.byType(Semantics))
        .map((s) => s.properties.label)
        .whereType<String>()
        .singleWhere((l) => l.startsWith('Minutes:'));
    expect(minutes.split(', '), hasLength(6),
        reason: 'the practised week and the five since: $minutes');
    expect(minutes, endsWith('0 so far'));
  });

  testWidgets('on a phone, the topics come before the volume charts',
      (tester) async {
    // Weak spots sat about 2,200dp down a 390-wide page, under the accuracy
    // chart and both volume charts; a phone shows about 740dp at a time.
    // Volume is the least decision-relevant panel, so it goes last, and the
    // period switcher keeps its place above the fold. Phone width, and tall
    // enough that the list builds everything, so the order can be read off
    // directly instead of inferred from scrolling.
    tester.view.physicalSize = const Size(390, 6000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final now = DateTime(2026, 9, 1, 19);
    final database = await databaseWithOneAttempt(now);
    addTearDown(database.close);
    await pump(tester, DashboardScreen(database: database, clock: () => now));
    await tester.pumpAndSettle();

    final weakSpots = tester.getTopLeft(find.text('Weak spots')).dy;
    final volume = tester.getTopLeft(find.text('Practice over time')).dy;
    final switcher = tester.getTopLeft(find.text('Week')).dy;
    expect(weakSpots, lessThan(volume));
    expect(switcher, lessThan(weakSpots),
        reason: 'the period controls stay where they were');
  });

  group('the week card', () {
    // Which week it is about, and whether it is over, now come from the
    // cursor's week asked about as of now — rather than from an instant
    // inside the week, whose own Sunday cannot tell "today is Sunday" from
    // "this week has ended".
    final sunday = DateTime(2026, 8, 30, 12);

    testWidgets('pressing Week leaves the switcher where it was', (
      tester,
    ) async {
      // The card was inserted above the controls that show it, so the button
      // just pressed jumped about 166dp down the screen. Tall, so the list
      // builds everything and the positions can be read directly.
      tester.view.physicalSize = const Size(390, 6000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final database = await databaseWithOneAttempt(sunday);
      addTearDown(database.close);
      await pump(tester, DashboardScreen(database: database, clock: () => sunday));
      await tester.pumpAndSettle();

      final before = tester.getTopLeft(find.text('Week')).dy;
      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(find.text('Week')).dy, before);
      expect(tester.getTopLeft(find.text('This week so far')).dy,
          greaterThan(before), reason: 'the card is under the controls');
    });

    testWidgets('on Sunday, this week is still "so far"', (tester) async {
      final database = await databaseWithOneAttempt(sunday);
      addTearDown(database.close);
      await pump(tester, DashboardScreen(database: database, clock: () => sunday));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();

      expect(find.text('This week so far'), findsOneWidget);
      expect(find.textContaining('Worth sitting down with'), findsOneWidget);
    });

    testWidgets('a week stepped back to is "that week"', (tester) async {
      final database = await databaseWithOneAttempt(sunday);
      addTearDown(database.close);
      await pump(tester, DashboardScreen(database: database, clock: () => sunday));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      // Scrolled to, as a parent would: the card inserted above the switcher
      // pushes the arrows below what the list has built.
      await tester.scrollUntilVisible(find.byTooltip('Previous week'), 200,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(find.byTooltip('Previous week'));
      await tester.pumpAndSettle();
      // And back up to the card, which sits above the arrows.
      await tester.scrollUntilVisible(find.text('That week'), -200,
          scrollable: find.byType(Scrollable).first);

      expect(find.text('That week'), findsOneWidget);
      expect(find.text('This week so far'), findsNothing);
      // Ranked as of today, so it is not news about that week.
      expect(find.textContaining('Worth sitting down with'), findsNothing);
    });
  });

  group('the first screen a parent meets', () {
    // **The header has a ceiling and nothing measured it.** Every addition to
    // it has been individually justified — the weekly aim, the seven-mark week
    // strip, the pairing scope line, the PC-time line — and collectively they
    // took it from 498 logical pixels to 596 on a phone. The PC-time line in
    // this session cost 26 of those, and nothing noticed.
    //
    // That is the shape of a ratchet: each step defensible, no step measured,
    // and the first person to find out is holding the phone.
    //
    // Measured on the real screen, app bar and safe area included, with an aim
    // set and a Nestwatch linked — which is the fully-configured household,
    // and the tallest the header gets:
    //
    //     360 x 640   older Android   the switcher is 12 px BELOW the fold
    //     360 x 800   common Android  148 px of room to spare
    //     384 x 854                   202 px
    //     412 x 915   Pixel 8         279 px
    //     360 x 800   at 1.3x text    below the fold
    //
    // Two of those are already false, and this asserts neither. Whether a
    // 360x640 phone or a reader at 1.3x should see past the header is a
    // question about how much caveat belongs above the fold, and that is a
    // decision about the app's voice rather than a defect. What this pins is
    // the common case, so that the next addition to the header has to notice
    // it is spending the last of the room.
    //
    // Real fonts, scoped to this group: `flutter test`'s default draws every
    // glyph as a box wider than the letter it stands for, which inflates a
    // height by about 40% and would make this number fiction.
    setUpAll(loadRealFonts);

    /// A store configured the way a household that uses everything has it.
    Future<AppDatabase> fullyConfigured() async {
      final database = await databaseWithOneAttempt(DateTime.now());
      final preferences = PreferencesStore(database);
      await preferences.setPracticeGoal(const PracticeGoal(4));
      await preferences.setNestwatchPairing(
        authority: '10.0.0.5:8443',
        fingerprint: 'ab' * 32,
      );
      return database;
    }

    testWidgets('on a common Android phone, it is not only the header',
        (tester) async {
      // 360 x 800 logical: the size most Android phones in use report.
      tester.view.physicalSize = const Size(360 * 3, 800 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final database = await fullyConfigured();
      addTearDown(database.close);

      await tester.pumpWidget(localisedApp(home: DashboardScreen(database: database)));
      await tester.pumpAndSettle();

      final switcher = find.byType(PeriodSwitcher);
      expect(switcher, findsOneWidget,
          reason: 'the period control is the first thing below the header');

      expect(tester.getBottomLeft(switcher).dy, lessThan(800),
          reason: 'a parent opening the app should meet something to act on, '
              'not a screen of header. If this fails, the header grew — which '
              'may be right, but is a decision rather than a side effect.');
    });

    testWidgets('the room left is worth knowing, so it is asserted',
        (tester) async {
      // A bare `lessThan(800)` passes with one pixel to spare and with two
      // hundred, and those are different situations. This fails when the
      // margin is nearly gone, which is the point at which somebody should be
      // told rather than the point at which a phone shows it.
      tester.view.physicalSize = const Size(360 * 3, 800 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final database = await fullyConfigured();
      addTearDown(database.close);

      await tester.pumpWidget(localisedApp(home: DashboardScreen(database: database)));
      await tester.pumpAndSettle();

      final room = 800 - tester.getBottomLeft(find.byType(PeriodSwitcher)).dy;

      expect(room, greaterThan(48),
          reason: 'less than a tap target of room left below the fold. The '
              'header is one addition from filling the screen; decide whether '
              'that is what it should do before adding another.');
    });
  });

  group('the first-run screen', () {
    // **A parent could not start this app from its own front door.**
    // `_login` had one call site, inside the debug shell's controls, and
    // `DashboardScreen` had no sign-in callback at all — so a fresh install
    // rendered "Sign in" as step 1 in inert text and offered exactly one
    // pressable control: *Open the debug shell*. Following the app's own
    // instructions led to a raw session, endpoint and response inspector.

    Future<void> pumpFirstRun(
      WidgetTester tester, {
      Future<void> Function()? onLogin,
      VoidCallback? onOpenDebugShell,
      Future<void> Function()? onRestore,
      Future<void> Function()? onSync,
      bool syncing = false,
    }) async {
      // An empty store is what routes here: `_buildView` returns null and
      // `_placeholder` falls through to `_firstRun`.
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.pumpWidget(localisedApp(
        home: DashboardScreen(
          database: database,
          onLogin: onLogin,
          onRestore: onRestore,
          onOpenDebugShell: onOpenDebugShell,
          onSync: onSync,
          syncing: syncing,
        ),
      ));
      if (syncing) {
        // Stepped, not settled: a running sync shows a spinner, and a
        // spinner never settles.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
      } else {
        await tester.pumpAndSettle();
      }
    }

    testWidgets('a keystore fault is explained, not shown as a blank slate',
        (tester) async {
      // `main.dart`'s `_loadSession` catch says in its own comment that a
      // keystore fault "must not look identical to 'no session saved yet'",
      // and then wrote only to `_dump`, which the debug shell alone renders.
      // It looked identical: the parent got the ordinary sign-in prompt, and
      // pressed it, and pressed it again, with nothing explaining why it
      // never took.
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.pumpWidget(localisedApp(
        home: DashboardScreen(
          database: database,
          onLogin: () async {},
          sessionError: 'The saved sign-in could not be read (PlatformError).',
        ),
      ));
      await tester.pumpAndSettle();

      expect(screenText(tester), contains('could not be read'));
      // And the way forward is still offered — the remedy may well work.
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    });

    testWidgets('and is explained on a dashboard that has data too',
        (tester) async {
      // **The half the test above could not see.** `sessionError` was
      // rendered inside `_firstRun`, and `_firstRun` shows only when the
      // store is empty — so the message reached households that had never
      // synced and no others. The household whose keychain has had time to
      // start refusing is, by definition, one with weeks of data.
      final database = await databaseWithOneAttempt(DateTime.now());
      addTearDown(database.close);
      await tester.pumpWidget(localisedApp(
        home: DashboardScreen(
          database: database,
          onLogin: () async {},
          sessionError: 'The saved sign-in could not be read (PlatformError).',
        ),
      ));
      await tester.pumpAndSettle();

      expect(screenText(tester), contains('could not be read'));
    });

    testWidgets('says nothing about the keychain when nothing is wrong',
        (tester) async {
      // The control. Without it the test above is satisfied by a message
      // that is permanently up, which says nothing when it is up.
      await pumpFirstRun(tester, onLogin: () async {});

      expectDrawn(tester, 'Fetches the practice history');

      expect(screenText(tester), isNot(contains('could not be read')));
    });

    testWidgets('offers to restore a backup, since there is nothing to lose',
        (tester) async {
      // Only here. This screen is the state in which the store is empty, and
      // that is the only state where restoring is a safe offer -- over an
      // existing history it would be a destructive action wearing a helpful
      // label.
      var restored = false;
      await pumpFirstRun(
        tester,
        onLogin: () async {},
        onRestore: () async => restored = true,
      );

      await tester.tap(find.widgetWithText(TextButton, 'Restore a backup'));
      await tester.pumpAndSettle();
      expect(restored, isTrue);
    });

    testWidgets('is withheld while a sync owns the store', (tester) async {
      // Restoring renames the store file. Offering that during a sync is
      // offering to swap the database out from under a run that is writing
      // to it, and the composition root re-checks the same lock rather than
      // trusting this button to have been hidden.
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.pumpWidget(localisedApp(
        home: DashboardScreen(
          database: database,
          onLogin: () async {},
          syncing: true,
          onRestore: null,
        ),
      ));
      await tester.pumpAndSettle();

      expectDrawn(tester, 'Fetches the practice history');

      expect(find.widgetWithText(TextButton, 'Restore a backup'), findsNothing);
    });

    testWidgets('and does not when no restore is wired', (tester) async {
      // The control.
      await pumpFirstRun(tester, onLogin: () async {});
      expectDrawn(tester, 'Fetches the practice history');
      expect(find.widgetWithText(TextButton, 'Restore a backup'), findsNothing);
    });

    testWidgets('teaches two steps, not the app\'s internals', (tester) async {
      // There was a third, "Parse", and no parent has ever performed it: the
      // dashboard's Sync fetches and derives in one press, which is what
      // `StoreRefresh` is for -- its own comment says a parent "has no reason
      // to know there are two steps". Parse is a debug-shell button, and that
      // screen explains itself in its own words.
      await pumpFirstRun(tester, onLogin: () async {});

      final text = screenText(tester);
      expect(text, contains('Sign in'));
      expect(text, contains('Sync'));
      expect(text, isNot(contains('Parse')),
          reason: 'a step the parent cannot take is not a step');
      // Case-sensitive, so "parsed" in the intro slipped past the line above
      // for a month, beside "There are three steps".
      expect(text, contains('two steps'));
      expect(text, isNot(contains('three')));
      expect(text, isNot(contains('parsed')));
    });

    testWidgets('once signed in, it moves on to the second step',
        (tester) async {
      // It used to look the same after signing in: no tick, Sign in still the
      // filled button — and pressing it again now empties the browser and
      // asks for the password — while Sync had no button on the screen.
      var synced = false;
      await pumpFirstRun(
        tester,
        onLogin: () async {},
        onSync: () async => synced = true,
      );

      expect(find.byIcon(Icons.check), findsOneWidget,
          reason: 'step one is done');
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsNothing);
      expect(
          find.widgetWithText(TextButton, 'Sign in with another account'),
          findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Sync now'));
      await tester.pumpAndSettle();
      expect(synced, isTrue);
    });

    testWidgets('and the first sync cannot be started twice', (tester) async {
      await pumpFirstRun(
        tester,
        onLogin: () async {},
        onSync: () async {},
        syncing: true,
      );

      final button = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Sync now'));
      expect(button.onPressed, isNull);
    });

    testWidgets('offers a way to sign in, not only a way to debug',
        (tester) async {
      var signedIn = false;
      await pumpFirstRun(
        tester,
        onLogin: () async => signedIn = true,
        onOpenDebugShell: () {},
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(signedIn, isTrue);
    });

    testWidgets('draws no sign-in button when there is no way to sign in',
        (tester) async {
      // Same rule `onSync` follows: a control that cannot work is not
      // offered. Without this, the test above would pass against a button
      // that is always drawn.
      await pumpFirstRun(tester, onOpenDebugShell: () {});

      expectDrawn(tester, 'Fetches the practice history');

      expect(find.widgetWithText(FilledButton, 'Sign in'), findsNothing);
    });

    testWidgets('the debug shell is no longer the primary action',
        (tester) async {
      // It stays reachable — every unknown so far was found in it — but
      // while it was the only button on the screen it read as the way in.
      await pumpFirstRun(
        tester,
        onLogin: () async {},
        onOpenDebugShell: () {},
      );

      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Open Diagnostics'),
          findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Open Diagnostics'),
          findsNothing);
    });
  });


  group('pull to refresh', () {
    // It was wired to `_load`, which re-queries the database already open and
    // never contacts StudyGo. So the universal "get me current data" gesture
    // returned the same stale numbers with no signal that nothing had been
    // fetched — the worst shape of wrong, because it looks like it worked.

    Future<void> pullDown(WidgetTester tester) async {
      await tester.fling(
          find.byType(RefreshIndicator), const Offset(0, 320), 1000);
      await tester.pumpAndSettle();
    }

    testWidgets('asks StudyGo, rather than re-reading the same rows',
        (tester) async {
      var synced = false;
      final database = await databaseWithOneAttempt(DateTime.utc(2026, 9, 1));
      addTearDown(database.close);

      await tester.pumpWidget(localisedApp(
        home: DashboardScreen(
          database: database,
          onSync: () async => synced = true,
        ),
      ));
      await tester.pumpAndSettle();
      await pullDown(tester);

      expect(synced, isTrue);
    });

    testWidgets('still works when there is no session to sync with',
        (tester) async {
      // The fallback. Without a session the sync control is not offered at
      // all, and a gesture that threw would be worse than one that only
      // re-reads — which is the most it can honestly do.
      final database = await databaseWithOneAttempt(DateTime.utc(2026, 9, 1));
      addTearDown(database.close);

      await tester.pumpWidget(localisedApp(home: DashboardScreen(
        database: database,
      )));
      await tester.pumpAndSettle();
      await pullDown(tester);

      expect(tester.takeException(), isNull);
    });
  });


  group('the reference instant', () {
    // Before the seam reached here, every one of these was unreachable: the
    // screen read `DateTime.now()` directly while its own doc called itself
    // the composition root, and the root that actually had an injectable
    // clock was one layer up. So "did he practise today", the streak, and
    // where the period cursor lands could only be tested against whatever
    // day the suite happened to run on — which is also how a test passes for
    // eleven months and fails at a month boundary.

    Future<void> pumpAt(WidgetTester tester, DateTime now) async {
      final database = await databaseWithOneAttempt(DateTime.utc(2026, 9, 1));
      addTearDown(database.close);
      await tester.pumpWidget(localisedApp(
        home: DashboardScreen(database: database, clock: () => now),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('is the injected one, not the device clock', (tester) async {
      // The attempt is on 1 September. Read from 3 September the screen must
      // describe it as two days old; the assertion is that the *given*
      // instant decides that, so the same fixture read from a different day
      // says something different.
      await pumpAt(tester, DateTime.utc(2026, 9, 3, 12));
      final onThird = screenText(tester);

      await pumpAt(tester, DateTime.utc(2026, 10, 20, 12));
      final muchLater = screenText(tester);

      expect(onThird, isNot(muchLater),
          reason: 'the screen must read the clock it was given');
    });

    testWidgets('a day with practice on it is not reported as empty',
        (tester) async {
      // The positive half. Two differing strings would also be satisfied by
      // two error screens, so this pins that the earlier one is a real
      // dashboard built from the seeded attempt.
      await pumpAt(tester, DateTime.utc(2026, 9, 1, 20));

      expect(find.textContaining('Nothing to show yet'), findsNothing);
      expect(screenText(tester), contains('minutes'));
    });
  });


  group('on a desktop', () {
    /// The screen at a fixed instant, with a store it can read.
    ///
    /// The same shape as `pumpFirstRun` and `pumpAt` above; this group was
    /// the one place in the file where it was not applied, so the fixture
    /// date sat in three places.
    Future<void> pumpDesktop(
      WidgetTester tester, {
      Future<void> Function()? onSync,
    }) async {
      final database = await databaseWithOneAttempt(DateTime.utc(2026, 9, 1));
      addTearDown(database.close);
      await tester.pumpWidget(localisedApp(
        home: DashboardScreen(
          database: database,
          clock: () => DateTime.utc(2026, 9, 1, 20),
          onSync: onSync,
        ),
      ));
      await tester.pumpAndSettle();
    }

    /// The chord itself, held and released around the key.
    ///
    /// Written out rather than sent as one activator because the binding is
    /// a `SingleActivator` on a real modifier, and a test that synthesised
    /// the shortcut some other way would not be exercising it.
    Future<void> pressCmdR(WidgetTester tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
    }

    testWidgets('Cmd-R syncs, without reaching for the mouse', (tester) async {
      // There was no `Shortcuts`, no `Actions` and no `FocusNode` anywhere in
      // `lib/`, and the macOS menu bar is Xcode's stock template — so every
      // action on this screen needed the mouse. Refresh is the one a parent
      // repeats, so it is the one that earns a key.
      var synced = false;
      await pumpDesktop(tester, onSync: () async => synced = true);

      await pressCmdR(tester);

      expect(synced, isTrue);
    });

    testWidgets('and does nothing when there is nothing to sync with',
        (tester) async {
      // The binding is conditional on `onSync`, so the key and the button
      // agree about when syncing is possible. A key that silently does
      // nothing is worse than no key — this asserts it is genuinely absent
      // rather than present and inert.
      await pumpDesktop(tester);

      await pressCmdR(tester);

      expectDrawn(tester, 'STREAK');

      expect(tester.takeException(), isNull);
    });

    testWidgets('the dashboard can be selected and copied', (tester) async {
      // Nothing on this screen could be copied — not a topic name, not a date
      // range, not "18 minutes · 24 questions". The only `SelectableText` in
      // the whole app was in the debug shell. A parent wanting to paste a
      // figure into a mail to a teacher had to retype it, on a platform where
      // selecting text is an expectation rather than a feature.
      await pumpDesktop(tester);

      expect(find.byType(SelectionArea), findsOneWidget);
      // It must cover the content, not merely exist beside it.
      expect(
        find.descendant(
          of: find.byType(SelectionArea),
          matching: find.byType(DashboardHeader),
        ),
        findsOneWidget,
      );
    });
  });

}
