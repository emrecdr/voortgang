import 'package:http/http.dart' as http;

import 'api/studygo_client.dart';
import 'parser/parser_service.dart';
import 'session/session_cookies.dart';
import 'store/database.dart';
import 'sync/sync_service.dart';

/// One press of "Sync now", as a parent means it: fetch, then derive.
///
/// The debug shell keeps sync and parse on separate buttons because
/// diagnosing them separately is the entire point of that screen — a sync that
/// stored a body the parser cannot read is two different problems, and one
/// button would hide which. The dashboard is the opposite case. A parent has
/// no reason to know there are two steps, and pressing one of them alone does
/// nothing they can see: `SyncService` writes snapshots, the dashboard reads
/// events, and nothing turns the first into the second except the parser.
///
/// So this exists rather than the dashboard calling `SyncService.sync()`
/// directly, which would leave a button that fetches a month of practice and
/// changes nothing on screen — the most confusing failure the app could have,
/// because it is not a failure.
///
/// Sits above the layers rather than inside `sync/` or `parser/`: it composes
/// them and neither should learn about the other to make that possible.
class StoreRefresh {
  const StoreRefresh({
    required this.session,
    required this.database,
    required this.httpClient,
    this.requestInterval = SyncService.defaultRequestInterval,
    this.shouldCancel,
  });

  final SessionCookies session;
  final AppDatabase database;

  /// Reused rather than created per refresh — `http.Client` pools
  /// connections, and a backfill is precisely where that matters.
  final http.Client httpClient;

  /// Overridable so a widget test does not spend the real 250 ms per request.
  /// Production always uses the default: the pacing exists for StudyGo's
  /// benefit rather than this app's.
  final Duration requestInterval;

  /// Asked before each request; true stops the run. Null never stops it.
  ///
  /// Passed through rather than acted on here, because the only thing that
  /// can stop mid-run is the traversal — by the time this class regains
  /// control the fetch is over and there is nothing left to cancel. The parse
  /// below deliberately still runs: it derives what already arrived, which is
  /// the same reason it runs after an incomplete sync.
  final bool Function()? shouldCancel;

  /// Fetches, parses what arrived, and reports what the fetch could not do.
  ///
  /// The parse runs even when the sync came back incomplete. A run that
  /// stopped early still wrote snapshots, and the half that arrived is worth
  /// showing — refusing to derive it would punish the user twice for one
  /// failed request.
  ///
  /// Returns the sync's own report, which is what the dashboard's banners are
  /// built from. How it ends is on record in the store from before the first
  /// request, so that a run the app was quit in is not taken for a whole one:
  /// see [LastSync]. `SyncService.sync` is documented never to throw for anything
  /// StudyGo can do to it, so anything that escapes here came from sqlite and
  /// is the caller's to render — as a type, never a message, because a sqlite
  /// exception can quote the statement parameter holding a raw response body.
  Future<SyncReport> run() => onRecord(database, () async {
        final report = await SyncService(
          client: StudyGoClient(httpClient: httpClient, session: session),
          snapshots: SnapshotStore(database),
          topicStates: TopicStateStore(database),
          requestInterval: requestInterval,
          shouldCancel: shouldCancel ?? _neverCancel,
        ).sync();
        await ParserService(database).parseNew();
        return report;
      });
}

/// Runs [sync] with how it ends on record in [database] from before its first
/// request. For everything that syncs, or a warning from the run before comes
/// back at the next launch over a store that has been completed since.
Future<SyncReport> onRecord(
    AppDatabase database, Future<SyncReport> Function() sync) async {
  final preferences = PreferencesStore(database);
  await preferences.setLastSync(LastSync.started);
  final report = await sync();
  await preferences.setLastSync(howItEnded(report));
  return report;
}

/// What there is to remember of [report] once the app has been closed.
LastSync howItEnded(SyncReport report) => switch (report) {
      SyncReport(unreachable: true) => LastSync.unreachable,
      SyncReport(incomplete: true) => LastSync.incomplete,
      _ => LastSync.complete,
    };

/// The default for [StoreRefresh.shouldCancel]: no caller asked to stop.
///
/// A top-level function rather than a closure at the call site, so the same
/// tear-off is reused rather than a new one allocated per run.
bool _neverCancel() => false;
