import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/store/database.dart';

/// A snapshot row for a test that needs one to exist, and its id.
///
/// **This exists because the foreign keys used not to be enforced.** Two test
/// fixtures inserted `parsed_events` rows claiming `snapshot_id: 1` while the
/// `snapshots` table was empty, and one of them said so out loud:
///
/// > Foreign keys are off (no `PRAGMA foreign_keys`), so the snapshot the
/// > event claims to come from does not have to exist.
///
/// That comment was accurate and was describing a defect. The pragma is on
/// now (see `AppDatabase.migration`), so those fixtures were building a
/// database state production could not reach — an event descended from
/// nothing, which the parser has no way to produce and the store has no way
/// to hold. Tests that assert against an impossible state prove less than
/// they appear to, whatever they report.
///
/// The body is minimal unless a test reads the snapshot back and passes one.
/// The others need a row to point at, and a realistic body would invite a
/// later reader to believe the payload below it was parsed from this. It is
/// `{}` so that it obviously was not.
Future<int> seedSnapshot(
  AppDatabase database, {
  String endpoint = '/test/seed',
  String body = '{}',
  int statusCode = 200,
  DateTime? fetchedAt,
}) =>
    SnapshotStore(database).record(RawResponse(
      endpoint: endpoint,
      statusCode: statusCode,
      body: body,
      // Fixed rather than `DateTime.now()`: a drift `DateTimeColumn` is unix
      // seconds, and two seeds in the same second would be one row by the
      // `{endpoint, sha256}` unique key. Callers wanting two distinct
      // snapshots pass different endpoints, which is the field that
      // distinguishes them anyway.
      fetchedAt: fetchedAt ?? DateTime(2026, 8, 25, 9),
    ));

/// The list of practice, answered [at]. What makes a day a checked one.
Future<int> seedPracticeList(AppDatabase database, DateTime at) => seedSnapshot(
    database,
    endpoint: StudyGoClient.addressOf(Endpoints.recentItems),
    body: '{"recent_items":[],"total_count":0}',
    fetchedAt: at);
