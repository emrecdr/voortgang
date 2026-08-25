import 'package:flutter/material.dart';
import 'package:studygo_tracker/api/studygo_client.dart';
import 'package:studygo_tracker/store/database.dart';

/// Standalone probe: does SQLite link and run on this platform?
///
/// Needs no credentials, no network and no login, so it is safe to run
/// anywhere. Prints PROBE| lines and shows the same result on screen, since
/// on Android the console is the only readable output.
///
/// Task 1 answered this against a throwaway table. It now runs the *real*
/// schema instead, which is a stronger question: the snapshot projections are
/// generated columns over `json_extract`, so a platform whose SQLite build
/// lacks JSON1 would create the table and then fail every insert. That is
/// exactly the kind of failure worth catching on a device rather than in a
/// host test, and it costs nothing to check here.
///
/// Run with:
///   flutter run -d macos   -t tool/db_probe.dart
///   flutter run -d `emulator-5554` -t tool/db_probe.dart
///
/// `flutter run` cannot attach to the VM service on the Android emulator
/// (Phase 1 finding); install the APK and read `adb logcat` for PROBE| lines
/// instead.
Future<String> probe() async {
  final buffer = StringBuffer();
  void log(String line) {
    debugPrint('PROBE|$line');
    buffer.writeln(line);
  }

  AppDatabase? db;
  try {
    db = AppDatabase.memory();
    final store = SnapshotStore(db);
    log('opened in-memory database');

    final version =
        await db.customSelect('select sqlite_version() as v').getSingle();
    log('sqlite_version=${version.data['v']}');

    final id = await store.record(RawResponse(
      endpoint: '/probe/topic',
      statusCode: 200,
      body: '{"topic":{"last_practiced_at":"2026-08-25T09:00:00Z"}}',
      fetchedAt: DateTime.now(),
    ));
    log('recorded snapshot id=$id');

    final latest = await store.latestFor('/probe/topic');
    // Reading this column is what actually evaluates the generated
    // expression, so a missing JSON1 shows up here rather than at insert.
    log('projection topic_last_practiced_at=${latest?.topicLastPracticedAt}');
    if (latest?.topicLastPracticedAt == null) {
      throw StateError('generated column produced no value — JSON1 missing?');
    }

    // The response this store must never drop, and the one the projections
    // would have made un-insertable without their json_valid guard.
    await store.record(RawResponse(
      endpoint: '/probe/unauthorized',
      statusCode: 401,
      body: '<html><body>Unauthorized</body></html>',
      fetchedAt: DateTime.now(),
    ));
    log('recorded a non-JSON 401 body');

    final observations = await store.observationsFor('/probe/topic');
    log('read back ${observations.length} observation(s), '
        'status=${observations.single.statusCode}');

    log('OK');
  } catch (e, stack) {
    log('FAILED ${e.runtimeType}: $e');
    log(stack.toString().split('\n').take(4).join(' | '));
  } finally {
    await db?.close();
  }
  return buffer.toString();
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MaterialApp(
    home: Scaffold(
      appBar: AppBar(title: const Text('DB probe')),
      body: FutureBuilder<String>(
        future: probe(),
        builder: (context, snap) => Padding(
          padding: const EdgeInsets.all(16),
          child: SelectableText(snap.data ?? 'running...'),
        ),
      ),
    ),
  ));
}
