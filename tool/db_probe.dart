import 'package:flutter/material.dart';
import 'package:studygo_tracker/store/database.dart';

/// Standalone probe: does SQLite link and run on this platform?
///
/// Needs no credentials, no network and no login, so it is safe to run
/// anywhere. Prints PROBE| lines and shows the same result on screen, since
/// on Android the console is the only readable output.
///
/// Run with:
///   flutter run -d macos   -t tool/db_probe.dart
///   flutter run -d `emulator-5554` -t tool/db_probe.dart
Future<String> probe() async {
  final buffer = StringBuffer();
  void log(String line) {
    debugPrint('PROBE|$line');
    buffer.writeln(line);
  }

  AppDatabase? db;
  try {
    db = AppDatabase.memory();
    log('opened in-memory database');

    await db.into(db.probes).insert(ProbesCompanion.insert(value: 'hello'));
    log('insert ok');

    final rows = await db.select(db.probes).get();
    log('read back ${rows.length} row(s), value="${rows.single.value}"');

    final version = await db
        .customSelect('select sqlite_version() as v')
        .getSingle();
    log('sqlite_version=${version.data['v']}');

    // JSON1 is required by the real schema's generated columns (spec 5.2),
    // so a build of SQLite without it would break Task 2, not Task 1.
    final json = await db
        .customSelect("select json_extract('{\"a\":{\"b\":42}}', '\$.a.b') as v")
        .getSingle();
    log('json1 available, json_extract=${json.data['v']}');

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
