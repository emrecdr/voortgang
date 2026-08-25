// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $ProbesTable extends Probes with TableInfo<$ProbesTable, Probe> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProbesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'probes';
  @override
  VerificationContext validateIntegrity(
    Insertable<Probe> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Probe map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Probe(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $ProbesTable createAlias(String alias) {
    return $ProbesTable(attachedDatabase, alias);
  }
}

class Probe extends DataClass implements Insertable<Probe> {
  final int id;
  final String value;
  const Probe({required this.id, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['value'] = Variable<String>(value);
    return map;
  }

  ProbesCompanion toCompanion(bool nullToAbsent) {
    return ProbesCompanion(id: Value(id), value: Value(value));
  }

  factory Probe.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Probe(
      id: serializer.fromJson<int>(json['id']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'value': serializer.toJson<String>(value),
    };
  }

  Probe copyWith({int? id, String? value}) =>
      Probe(id: id ?? this.id, value: value ?? this.value);
  Probe copyWithCompanion(ProbesCompanion data) {
    return Probe(
      id: data.id.present ? data.id.value : this.id,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Probe(')
          ..write('id: $id, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Probe && other.id == this.id && other.value == this.value);
}

class ProbesCompanion extends UpdateCompanion<Probe> {
  final Value<int> id;
  final Value<String> value;
  const ProbesCompanion({
    this.id = const Value.absent(),
    this.value = const Value.absent(),
  });
  ProbesCompanion.insert({
    this.id = const Value.absent(),
    required String value,
  }) : value = Value(value);
  static Insertable<Probe> custom({
    Expression<int>? id,
    Expression<String>? value,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (value != null) 'value': value,
    });
  }

  ProbesCompanion copyWith({Value<int>? id, Value<String>? value}) {
    return ProbesCompanion(id: id ?? this.id, value: value ?? this.value);
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProbesCompanion(')
          ..write('id: $id, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ProbesTable probes = $ProbesTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [probes];
}

typedef $$ProbesTableCreateCompanionBuilder =
    ProbesCompanion Function({Value<int> id, required String value});
typedef $$ProbesTableUpdateCompanionBuilder =
    ProbesCompanion Function({Value<int> id, Value<String> value});

class $$ProbesTableFilterComposer
    extends Composer<_$AppDatabase, $ProbesTable> {
  $$ProbesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ProbesTableOrderingComposer
    extends Composer<_$AppDatabase, $ProbesTable> {
  $$ProbesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ProbesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ProbesTable> {
  $$ProbesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$ProbesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ProbesTable,
          Probe,
          $$ProbesTableFilterComposer,
          $$ProbesTableOrderingComposer,
          $$ProbesTableAnnotationComposer,
          $$ProbesTableCreateCompanionBuilder,
          $$ProbesTableUpdateCompanionBuilder,
          (Probe, BaseReferences<_$AppDatabase, $ProbesTable, Probe>),
          Probe,
          PrefetchHooks Function()
        > {
  $$ProbesTableTableManager(_$AppDatabase db, $ProbesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProbesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProbesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ProbesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> value = const Value.absent(),
              }) => ProbesCompanion(id: id, value: value),
          createCompanionCallback:
              ({Value<int> id = const Value.absent(), required String value}) =>
                  ProbesCompanion.insert(id: id, value: value),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ProbesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ProbesTable,
      Probe,
      $$ProbesTableFilterComposer,
      $$ProbesTableOrderingComposer,
      $$ProbesTableAnnotationComposer,
      $$ProbesTableCreateCompanionBuilder,
      $$ProbesTableUpdateCompanionBuilder,
      (Probe, BaseReferences<_$AppDatabase, $ProbesTable, Probe>),
      Probe,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ProbesTableTableManager get probes =>
      $$ProbesTableTableManager(_db, _db.probes);
}
