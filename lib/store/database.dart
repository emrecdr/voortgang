import 'package:drift/drift.dart';
import 'package:drift/native.dart';

part 'database.g.dart';

/// Throwaway table for the Task 1 linkage probe.
///
/// The real schema is Task 2. This exists only to answer whether SQLite
/// actually links and runs on each platform — "it resolved in pub" is not
/// evidence of that, particularly on Android, where the system library is
/// not reliably dlopen-able.
class Probes extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get value => text()();
}

@DriftDatabase(tables: [Probes])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// In-memory database. Still exercises the native library, so it is a
  /// genuine linkage test while needing no filesystem or path_provider.
  AppDatabase.memory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 1;
}
