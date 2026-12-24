// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $SnapshotsTable extends Snapshots
    with TableInfo<$SnapshotsTable, Snapshot> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SnapshotsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _endpointMeta = const VerificationMeta(
    'endpoint',
  );
  @override
  late final GeneratedColumn<String> endpoint = GeneratedColumn<String>(
    'endpoint',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sha256Meta = const VerificationMeta('sha256');
  @override
  late final GeneratedColumn<String> sha256 = GeneratedColumn<String>(
    'sha256',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _rawMeta = const VerificationMeta('raw');
  @override
  late final GeneratedColumn<String> raw = GeneratedColumn<String>(
    'raw',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _firstFetchedAtMeta = const VerificationMeta(
    'firstFetchedAt',
  );
  @override
  late final GeneratedColumn<DateTime> firstFetchedAt =
      GeneratedColumn<DateTime>(
        'first_fetched_at',
        aliasedName,
        false,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _topicLastPracticedAtMeta =
      const VerificationMeta('topicLastPracticedAt');
  @override
  late final GeneratedColumn<String> topicLastPracticedAt =
      GeneratedColumn<String>(
        'topic_last_practiced_at',
        aliasedName,
        true,
        generatedAs: GeneratedAs(
          _jsonOrNull(raw, r'$.topic.last_practiced_at'),
          false,
        ),
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _exerciseFinishedAtMeta =
      const VerificationMeta('exerciseFinishedAt');
  @override
  late final GeneratedColumn<String> exerciseFinishedAt =
      GeneratedColumn<String>(
        'exercise_finished_at',
        aliasedName,
        true,
        generatedAs: GeneratedAs(
          _jsonOrNull(raw, r'$.exercise.finished_at'),
          false,
        ),
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    endpoint,
    sha256,
    raw,
    firstFetchedAt,
    topicLastPracticedAt,
    exerciseFinishedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'snapshots';
  @override
  VerificationContext validateIntegrity(
    Insertable<Snapshot> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('endpoint')) {
      context.handle(
        _endpointMeta,
        endpoint.isAcceptableOrUnknown(data['endpoint']!, _endpointMeta),
      );
    } else if (isInserting) {
      context.missing(_endpointMeta);
    }
    if (data.containsKey('sha256')) {
      context.handle(
        _sha256Meta,
        sha256.isAcceptableOrUnknown(data['sha256']!, _sha256Meta),
      );
    } else if (isInserting) {
      context.missing(_sha256Meta);
    }
    if (data.containsKey('raw')) {
      context.handle(
        _rawMeta,
        raw.isAcceptableOrUnknown(data['raw']!, _rawMeta),
      );
    } else if (isInserting) {
      context.missing(_rawMeta);
    }
    if (data.containsKey('first_fetched_at')) {
      context.handle(
        _firstFetchedAtMeta,
        firstFetchedAt.isAcceptableOrUnknown(
          data['first_fetched_at']!,
          _firstFetchedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_firstFetchedAtMeta);
    }
    if (data.containsKey('topic_last_practiced_at')) {
      context.handle(
        _topicLastPracticedAtMeta,
        topicLastPracticedAt.isAcceptableOrUnknown(
          data['topic_last_practiced_at']!,
          _topicLastPracticedAtMeta,
        ),
      );
    }
    if (data.containsKey('exercise_finished_at')) {
      context.handle(
        _exerciseFinishedAtMeta,
        exerciseFinishedAt.isAcceptableOrUnknown(
          data['exercise_finished_at']!,
          _exerciseFinishedAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {endpoint, sha256},
  ];
  @override
  Snapshot map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Snapshot(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      endpoint: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}endpoint'],
      )!,
      sha256: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sha256'],
      )!,
      raw: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}raw'],
      )!,
      firstFetchedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}first_fetched_at'],
      )!,
      topicLastPracticedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}topic_last_practiced_at'],
      ),
      exerciseFinishedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}exercise_finished_at'],
      ),
    );
  }

  @override
  $SnapshotsTable createAlias(String alias) {
    return $SnapshotsTable(attachedDatabase, alias);
  }
}

class Snapshot extends DataClass implements Insertable<Snapshot> {
  final int id;
  final String endpoint;
  final String sha256;
  final String raw;
  final DateTime firstFetchedAt;

  /// Projections of the raw JSON, not copies of it. Null for endpoints that
  /// do not carry the field, which is most of them. Changing what is
  /// extracted re-projects all history — see spec section 5.2.
  ///
  /// The `json_valid` guard is not defensive decoration. `json_extract`
  /// *raises* `malformed JSON` rather than returning null when handed a
  /// non-JSON string, and sqlite evaluates a generated column during INSERT
  /// even when the column is VIRTUAL. An unguarded projection therefore makes
  /// it impossible to insert a body that is not JSON — which is precisely the
  /// HTML error page a 401 returns, the one response this store is most
  /// required to keep. Confirmed against sqlite 3.51 on 2026-08-25: both the
  /// STORED and the VIRTUAL form fail the insert outright.
  final String? topicLastPracticedAt;
  final String? exerciseFinishedAt;
  const Snapshot({
    required this.id,
    required this.endpoint,
    required this.sha256,
    required this.raw,
    required this.firstFetchedAt,
    this.topicLastPracticedAt,
    this.exerciseFinishedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['endpoint'] = Variable<String>(endpoint);
    map['sha256'] = Variable<String>(sha256);
    map['raw'] = Variable<String>(raw);
    map['first_fetched_at'] = Variable<DateTime>(firstFetchedAt);
    return map;
  }

  SnapshotsCompanion toCompanion(bool nullToAbsent) {
    return SnapshotsCompanion(
      id: Value(id),
      endpoint: Value(endpoint),
      sha256: Value(sha256),
      raw: Value(raw),
      firstFetchedAt: Value(firstFetchedAt),
    );
  }

  factory Snapshot.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Snapshot(
      id: serializer.fromJson<int>(json['id']),
      endpoint: serializer.fromJson<String>(json['endpoint']),
      sha256: serializer.fromJson<String>(json['sha256']),
      raw: serializer.fromJson<String>(json['raw']),
      firstFetchedAt: serializer.fromJson<DateTime>(json['firstFetchedAt']),
      topicLastPracticedAt: serializer.fromJson<String?>(
        json['topicLastPracticedAt'],
      ),
      exerciseFinishedAt: serializer.fromJson<String?>(
        json['exerciseFinishedAt'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'endpoint': serializer.toJson<String>(endpoint),
      'sha256': serializer.toJson<String>(sha256),
      'raw': serializer.toJson<String>(raw),
      'firstFetchedAt': serializer.toJson<DateTime>(firstFetchedAt),
      'topicLastPracticedAt': serializer.toJson<String?>(topicLastPracticedAt),
      'exerciseFinishedAt': serializer.toJson<String?>(exerciseFinishedAt),
    };
  }

  Snapshot copyWith({
    int? id,
    String? endpoint,
    String? sha256,
    String? raw,
    DateTime? firstFetchedAt,
    Value<String?> topicLastPracticedAt = const Value.absent(),
    Value<String?> exerciseFinishedAt = const Value.absent(),
  }) => Snapshot(
    id: id ?? this.id,
    endpoint: endpoint ?? this.endpoint,
    sha256: sha256 ?? this.sha256,
    raw: raw ?? this.raw,
    firstFetchedAt: firstFetchedAt ?? this.firstFetchedAt,
    topicLastPracticedAt: topicLastPracticedAt.present
        ? topicLastPracticedAt.value
        : this.topicLastPracticedAt,
    exerciseFinishedAt: exerciseFinishedAt.present
        ? exerciseFinishedAt.value
        : this.exerciseFinishedAt,
  );
  @override
  String toString() {
    return (StringBuffer('Snapshot(')
          ..write('id: $id, ')
          ..write('endpoint: $endpoint, ')
          ..write('sha256: $sha256, ')
          ..write('raw: $raw, ')
          ..write('firstFetchedAt: $firstFetchedAt, ')
          ..write('topicLastPracticedAt: $topicLastPracticedAt, ')
          ..write('exerciseFinishedAt: $exerciseFinishedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    endpoint,
    sha256,
    raw,
    firstFetchedAt,
    topicLastPracticedAt,
    exerciseFinishedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Snapshot &&
          other.id == this.id &&
          other.endpoint == this.endpoint &&
          other.sha256 == this.sha256 &&
          other.raw == this.raw &&
          other.firstFetchedAt == this.firstFetchedAt &&
          other.topicLastPracticedAt == this.topicLastPracticedAt &&
          other.exerciseFinishedAt == this.exerciseFinishedAt);
}

class SnapshotsCompanion extends UpdateCompanion<Snapshot> {
  final Value<int> id;
  final Value<String> endpoint;
  final Value<String> sha256;
  final Value<String> raw;
  final Value<DateTime> firstFetchedAt;
  const SnapshotsCompanion({
    this.id = const Value.absent(),
    this.endpoint = const Value.absent(),
    this.sha256 = const Value.absent(),
    this.raw = const Value.absent(),
    this.firstFetchedAt = const Value.absent(),
  });
  SnapshotsCompanion.insert({
    this.id = const Value.absent(),
    required String endpoint,
    required String sha256,
    required String raw,
    required DateTime firstFetchedAt,
  }) : endpoint = Value(endpoint),
       sha256 = Value(sha256),
       raw = Value(raw),
       firstFetchedAt = Value(firstFetchedAt);
  static Insertable<Snapshot> custom({
    Expression<int>? id,
    Expression<String>? endpoint,
    Expression<String>? sha256,
    Expression<String>? raw,
    Expression<DateTime>? firstFetchedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (endpoint != null) 'endpoint': endpoint,
      if (sha256 != null) 'sha256': sha256,
      if (raw != null) 'raw': raw,
      if (firstFetchedAt != null) 'first_fetched_at': firstFetchedAt,
    });
  }

  SnapshotsCompanion copyWith({
    Value<int>? id,
    Value<String>? endpoint,
    Value<String>? sha256,
    Value<String>? raw,
    Value<DateTime>? firstFetchedAt,
  }) {
    return SnapshotsCompanion(
      id: id ?? this.id,
      endpoint: endpoint ?? this.endpoint,
      sha256: sha256 ?? this.sha256,
      raw: raw ?? this.raw,
      firstFetchedAt: firstFetchedAt ?? this.firstFetchedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (endpoint.present) {
      map['endpoint'] = Variable<String>(endpoint.value);
    }
    if (sha256.present) {
      map['sha256'] = Variable<String>(sha256.value);
    }
    if (raw.present) {
      map['raw'] = Variable<String>(raw.value);
    }
    if (firstFetchedAt.present) {
      map['first_fetched_at'] = Variable<DateTime>(firstFetchedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SnapshotsCompanion(')
          ..write('id: $id, ')
          ..write('endpoint: $endpoint, ')
          ..write('sha256: $sha256, ')
          ..write('raw: $raw, ')
          ..write('firstFetchedAt: $firstFetchedAt')
          ..write(')'))
        .toString();
  }
}

class $ObservationsTable extends Observations
    with TableInfo<$ObservationsTable, Observation> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ObservationsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _snapshotIdMeta = const VerificationMeta(
    'snapshotId',
  );
  @override
  late final GeneratedColumn<int> snapshotId = GeneratedColumn<int>(
    'snapshot_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES snapshots (id)',
    ),
  );
  static const VerificationMeta _statusCodeMeta = const VerificationMeta(
    'statusCode',
  );
  @override
  late final GeneratedColumn<int> statusCode = GeneratedColumn<int>(
    'status_code',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fetchedAtMeta = const VerificationMeta(
    'fetchedAt',
  );
  @override
  late final GeneratedColumn<DateTime> fetchedAt = GeneratedColumn<DateTime>(
    'fetched_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, snapshotId, statusCode, fetchedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'observations';
  @override
  VerificationContext validateIntegrity(
    Insertable<Observation> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('snapshot_id')) {
      context.handle(
        _snapshotIdMeta,
        snapshotId.isAcceptableOrUnknown(data['snapshot_id']!, _snapshotIdMeta),
      );
    } else if (isInserting) {
      context.missing(_snapshotIdMeta);
    }
    if (data.containsKey('status_code')) {
      context.handle(
        _statusCodeMeta,
        statusCode.isAcceptableOrUnknown(data['status_code']!, _statusCodeMeta),
      );
    } else if (isInserting) {
      context.missing(_statusCodeMeta);
    }
    if (data.containsKey('fetched_at')) {
      context.handle(
        _fetchedAtMeta,
        fetchedAt.isAcceptableOrUnknown(data['fetched_at']!, _fetchedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_fetchedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Observation map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Observation(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      snapshotId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}snapshot_id'],
      )!,
      statusCode: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}status_code'],
      )!,
      fetchedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}fetched_at'],
      )!,
    );
  }

  @override
  $ObservationsTable createAlias(String alias) {
    return $ObservationsTable(attachedDatabase, alias);
  }
}

class Observation extends DataClass implements Insertable<Observation> {
  final int id;
  final int snapshotId;
  final int statusCode;
  final DateTime fetchedAt;
  const Observation({
    required this.id,
    required this.snapshotId,
    required this.statusCode,
    required this.fetchedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['snapshot_id'] = Variable<int>(snapshotId);
    map['status_code'] = Variable<int>(statusCode);
    map['fetched_at'] = Variable<DateTime>(fetchedAt);
    return map;
  }

  ObservationsCompanion toCompanion(bool nullToAbsent) {
    return ObservationsCompanion(
      id: Value(id),
      snapshotId: Value(snapshotId),
      statusCode: Value(statusCode),
      fetchedAt: Value(fetchedAt),
    );
  }

  factory Observation.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Observation(
      id: serializer.fromJson<int>(json['id']),
      snapshotId: serializer.fromJson<int>(json['snapshotId']),
      statusCode: serializer.fromJson<int>(json['statusCode']),
      fetchedAt: serializer.fromJson<DateTime>(json['fetchedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'snapshotId': serializer.toJson<int>(snapshotId),
      'statusCode': serializer.toJson<int>(statusCode),
      'fetchedAt': serializer.toJson<DateTime>(fetchedAt),
    };
  }

  Observation copyWith({
    int? id,
    int? snapshotId,
    int? statusCode,
    DateTime? fetchedAt,
  }) => Observation(
    id: id ?? this.id,
    snapshotId: snapshotId ?? this.snapshotId,
    statusCode: statusCode ?? this.statusCode,
    fetchedAt: fetchedAt ?? this.fetchedAt,
  );
  Observation copyWithCompanion(ObservationsCompanion data) {
    return Observation(
      id: data.id.present ? data.id.value : this.id,
      snapshotId: data.snapshotId.present
          ? data.snapshotId.value
          : this.snapshotId,
      statusCode: data.statusCode.present
          ? data.statusCode.value
          : this.statusCode,
      fetchedAt: data.fetchedAt.present ? data.fetchedAt.value : this.fetchedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Observation(')
          ..write('id: $id, ')
          ..write('snapshotId: $snapshotId, ')
          ..write('statusCode: $statusCode, ')
          ..write('fetchedAt: $fetchedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, snapshotId, statusCode, fetchedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Observation &&
          other.id == this.id &&
          other.snapshotId == this.snapshotId &&
          other.statusCode == this.statusCode &&
          other.fetchedAt == this.fetchedAt);
}

class ObservationsCompanion extends UpdateCompanion<Observation> {
  final Value<int> id;
  final Value<int> snapshotId;
  final Value<int> statusCode;
  final Value<DateTime> fetchedAt;
  const ObservationsCompanion({
    this.id = const Value.absent(),
    this.snapshotId = const Value.absent(),
    this.statusCode = const Value.absent(),
    this.fetchedAt = const Value.absent(),
  });
  ObservationsCompanion.insert({
    this.id = const Value.absent(),
    required int snapshotId,
    required int statusCode,
    required DateTime fetchedAt,
  }) : snapshotId = Value(snapshotId),
       statusCode = Value(statusCode),
       fetchedAt = Value(fetchedAt);
  static Insertable<Observation> custom({
    Expression<int>? id,
    Expression<int>? snapshotId,
    Expression<int>? statusCode,
    Expression<DateTime>? fetchedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (snapshotId != null) 'snapshot_id': snapshotId,
      if (statusCode != null) 'status_code': statusCode,
      if (fetchedAt != null) 'fetched_at': fetchedAt,
    });
  }

  ObservationsCompanion copyWith({
    Value<int>? id,
    Value<int>? snapshotId,
    Value<int>? statusCode,
    Value<DateTime>? fetchedAt,
  }) {
    return ObservationsCompanion(
      id: id ?? this.id,
      snapshotId: snapshotId ?? this.snapshotId,
      statusCode: statusCode ?? this.statusCode,
      fetchedAt: fetchedAt ?? this.fetchedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (snapshotId.present) {
      map['snapshot_id'] = Variable<int>(snapshotId.value);
    }
    if (statusCode.present) {
      map['status_code'] = Variable<int>(statusCode.value);
    }
    if (fetchedAt.present) {
      map['fetched_at'] = Variable<DateTime>(fetchedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ObservationsCompanion(')
          ..write('id: $id, ')
          ..write('snapshotId: $snapshotId, ')
          ..write('statusCode: $statusCode, ')
          ..write('fetchedAt: $fetchedAt')
          ..write(')'))
        .toString();
  }
}

class $TopicStatesTable extends TopicStates
    with TableInfo<$TopicStatesTable, TopicState> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TopicStatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _topicIdMeta = const VerificationMeta(
    'topicId',
  );
  @override
  late final GeneratedColumn<int> topicId = GeneratedColumn<int>(
    'topic_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastTouchedMeta = const VerificationMeta(
    'lastTouched',
  );
  @override
  late final GeneratedColumn<int> lastTouched = GeneratedColumn<int>(
    'last_touched',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastSyncedAtMeta = const VerificationMeta(
    'lastSyncedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastSyncedAt = GeneratedColumn<DateTime>(
    'last_synced_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [topicId, lastTouched, lastSyncedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'topic_states';
  @override
  VerificationContext validateIntegrity(
    Insertable<TopicState> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('topic_id')) {
      context.handle(
        _topicIdMeta,
        topicId.isAcceptableOrUnknown(data['topic_id']!, _topicIdMeta),
      );
    }
    if (data.containsKey('last_touched')) {
      context.handle(
        _lastTouchedMeta,
        lastTouched.isAcceptableOrUnknown(
          data['last_touched']!,
          _lastTouchedMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastTouchedMeta);
    }
    if (data.containsKey('last_synced_at')) {
      context.handle(
        _lastSyncedAtMeta,
        lastSyncedAt.isAcceptableOrUnknown(
          data['last_synced_at']!,
          _lastSyncedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastSyncedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {topicId};
  @override
  TopicState map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TopicState(
      topicId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}topic_id'],
      )!,
      lastTouched: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_touched'],
      )!,
      lastSyncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_synced_at'],
      )!,
    );
  }

  @override
  $TopicStatesTable createAlias(String alias) {
    return $TopicStatesTable(attachedDatabase, alias);
  }
}

class TopicState extends DataClass implements Insertable<TopicState> {
  final int topicId;
  final int lastTouched;
  final DateTime lastSyncedAt;
  const TopicState({
    required this.topicId,
    required this.lastTouched,
    required this.lastSyncedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['topic_id'] = Variable<int>(topicId);
    map['last_touched'] = Variable<int>(lastTouched);
    map['last_synced_at'] = Variable<DateTime>(lastSyncedAt);
    return map;
  }

  TopicStatesCompanion toCompanion(bool nullToAbsent) {
    return TopicStatesCompanion(
      topicId: Value(topicId),
      lastTouched: Value(lastTouched),
      lastSyncedAt: Value(lastSyncedAt),
    );
  }

  factory TopicState.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TopicState(
      topicId: serializer.fromJson<int>(json['topicId']),
      lastTouched: serializer.fromJson<int>(json['lastTouched']),
      lastSyncedAt: serializer.fromJson<DateTime>(json['lastSyncedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'topicId': serializer.toJson<int>(topicId),
      'lastTouched': serializer.toJson<int>(lastTouched),
      'lastSyncedAt': serializer.toJson<DateTime>(lastSyncedAt),
    };
  }

  TopicState copyWith({
    int? topicId,
    int? lastTouched,
    DateTime? lastSyncedAt,
  }) => TopicState(
    topicId: topicId ?? this.topicId,
    lastTouched: lastTouched ?? this.lastTouched,
    lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
  );
  TopicState copyWithCompanion(TopicStatesCompanion data) {
    return TopicState(
      topicId: data.topicId.present ? data.topicId.value : this.topicId,
      lastTouched: data.lastTouched.present
          ? data.lastTouched.value
          : this.lastTouched,
      lastSyncedAt: data.lastSyncedAt.present
          ? data.lastSyncedAt.value
          : this.lastSyncedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TopicState(')
          ..write('topicId: $topicId, ')
          ..write('lastTouched: $lastTouched, ')
          ..write('lastSyncedAt: $lastSyncedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(topicId, lastTouched, lastSyncedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TopicState &&
          other.topicId == this.topicId &&
          other.lastTouched == this.lastTouched &&
          other.lastSyncedAt == this.lastSyncedAt);
}

class TopicStatesCompanion extends UpdateCompanion<TopicState> {
  final Value<int> topicId;
  final Value<int> lastTouched;
  final Value<DateTime> lastSyncedAt;
  const TopicStatesCompanion({
    this.topicId = const Value.absent(),
    this.lastTouched = const Value.absent(),
    this.lastSyncedAt = const Value.absent(),
  });
  TopicStatesCompanion.insert({
    this.topicId = const Value.absent(),
    required int lastTouched,
    required DateTime lastSyncedAt,
  }) : lastTouched = Value(lastTouched),
       lastSyncedAt = Value(lastSyncedAt);
  static Insertable<TopicState> custom({
    Expression<int>? topicId,
    Expression<int>? lastTouched,
    Expression<DateTime>? lastSyncedAt,
  }) {
    return RawValuesInsertable({
      if (topicId != null) 'topic_id': topicId,
      if (lastTouched != null) 'last_touched': lastTouched,
      if (lastSyncedAt != null) 'last_synced_at': lastSyncedAt,
    });
  }

  TopicStatesCompanion copyWith({
    Value<int>? topicId,
    Value<int>? lastTouched,
    Value<DateTime>? lastSyncedAt,
  }) {
    return TopicStatesCompanion(
      topicId: topicId ?? this.topicId,
      lastTouched: lastTouched ?? this.lastTouched,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (topicId.present) {
      map['topic_id'] = Variable<int>(topicId.value);
    }
    if (lastTouched.present) {
      map['last_touched'] = Variable<int>(lastTouched.value);
    }
    if (lastSyncedAt.present) {
      map['last_synced_at'] = Variable<DateTime>(lastSyncedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TopicStatesCompanion(')
          ..write('topicId: $topicId, ')
          ..write('lastTouched: $lastTouched, ')
          ..write('lastSyncedAt: $lastSyncedAt')
          ..write(')'))
        .toString();
  }
}

class $ParsedEventsTable extends ParsedEvents
    with TableInfo<$ParsedEventsTable, ParsedEventRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ParsedEventsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _snapshotIdMeta = const VerificationMeta(
    'snapshotId',
  );
  @override
  late final GeneratedColumn<int> snapshotId = GeneratedColumn<int>(
    'snapshot_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES snapshots (id)',
    ),
  );
  static const VerificationMeta _parserVersionMeta = const VerificationMeta(
    'parserVersion',
  );
  @override
  late final GeneratedColumn<int> parserVersion = GeneratedColumn<int>(
    'parser_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _occurredAtMeta = const VerificationMeta(
    'occurredAt',
  );
  @override
  late final GeneratedColumn<DateTime> occurredAt = GeneratedColumn<DateTime>(
    'occurred_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _subjectIdMeta = const VerificationMeta(
    'subjectId',
  );
  @override
  late final GeneratedColumn<int> subjectId = GeneratedColumn<int>(
    'subject_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    snapshotId,
    parserVersion,
    type,
    occurredAt,
    subjectId,
    payload,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'parsed_events';
  @override
  VerificationContext validateIntegrity(
    Insertable<ParsedEventRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('snapshot_id')) {
      context.handle(
        _snapshotIdMeta,
        snapshotId.isAcceptableOrUnknown(data['snapshot_id']!, _snapshotIdMeta),
      );
    } else if (isInserting) {
      context.missing(_snapshotIdMeta);
    }
    if (data.containsKey('parser_version')) {
      context.handle(
        _parserVersionMeta,
        parserVersion.isAcceptableOrUnknown(
          data['parser_version']!,
          _parserVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_parserVersionMeta);
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('occurred_at')) {
      context.handle(
        _occurredAtMeta,
        occurredAt.isAcceptableOrUnknown(data['occurred_at']!, _occurredAtMeta),
      );
    }
    if (data.containsKey('subject_id')) {
      context.handle(
        _subjectIdMeta,
        subjectId.isAcceptableOrUnknown(data['subject_id']!, _subjectIdMeta),
      );
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ParsedEventRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ParsedEventRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      snapshotId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}snapshot_id'],
      )!,
      parserVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}parser_version'],
      )!,
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      occurredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}occurred_at'],
      ),
      subjectId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}subject_id'],
      ),
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
    );
  }

  @override
  $ParsedEventsTable createAlias(String alias) {
    return $ParsedEventsTable(attachedDatabase, alias);
  }
}

class ParsedEventsCompanion extends UpdateCompanion<ParsedEventRow> {
  final Value<int> id;
  final Value<int> snapshotId;
  final Value<int> parserVersion;
  final Value<String> type;
  final Value<DateTime?> occurredAt;
  final Value<int?> subjectId;
  final Value<String> payload;
  const ParsedEventsCompanion({
    this.id = const Value.absent(),
    this.snapshotId = const Value.absent(),
    this.parserVersion = const Value.absent(),
    this.type = const Value.absent(),
    this.occurredAt = const Value.absent(),
    this.subjectId = const Value.absent(),
    this.payload = const Value.absent(),
  });
  ParsedEventsCompanion.insert({
    this.id = const Value.absent(),
    required int snapshotId,
    required int parserVersion,
    required String type,
    this.occurredAt = const Value.absent(),
    this.subjectId = const Value.absent(),
    required String payload,
  }) : snapshotId = Value(snapshotId),
       parserVersion = Value(parserVersion),
       type = Value(type),
       payload = Value(payload);
  static Insertable<ParsedEventRow> custom({
    Expression<int>? id,
    Expression<int>? snapshotId,
    Expression<int>? parserVersion,
    Expression<String>? type,
    Expression<DateTime>? occurredAt,
    Expression<int>? subjectId,
    Expression<String>? payload,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (snapshotId != null) 'snapshot_id': snapshotId,
      if (parserVersion != null) 'parser_version': parserVersion,
      if (type != null) 'type': type,
      if (occurredAt != null) 'occurred_at': occurredAt,
      if (subjectId != null) 'subject_id': subjectId,
      if (payload != null) 'payload': payload,
    });
  }

  ParsedEventsCompanion copyWith({
    Value<int>? id,
    Value<int>? snapshotId,
    Value<int>? parserVersion,
    Value<String>? type,
    Value<DateTime?>? occurredAt,
    Value<int?>? subjectId,
    Value<String>? payload,
  }) {
    return ParsedEventsCompanion(
      id: id ?? this.id,
      snapshotId: snapshotId ?? this.snapshotId,
      parserVersion: parserVersion ?? this.parserVersion,
      type: type ?? this.type,
      occurredAt: occurredAt ?? this.occurredAt,
      subjectId: subjectId ?? this.subjectId,
      payload: payload ?? this.payload,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (snapshotId.present) {
      map['snapshot_id'] = Variable<int>(snapshotId.value);
    }
    if (parserVersion.present) {
      map['parser_version'] = Variable<int>(parserVersion.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (occurredAt.present) {
      map['occurred_at'] = Variable<DateTime>(occurredAt.value);
    }
    if (subjectId.present) {
      map['subject_id'] = Variable<int>(subjectId.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ParsedEventsCompanion(')
          ..write('id: $id, ')
          ..write('snapshotId: $snapshotId, ')
          ..write('parserVersion: $parserVersion, ')
          ..write('type: $type, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('subjectId: $subjectId, ')
          ..write('payload: $payload')
          ..write(')'))
        .toString();
  }
}

class $ParseFailuresTable extends ParseFailures
    with TableInfo<$ParseFailuresTable, StoredParseFailure> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ParseFailuresTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _snapshotIdMeta = const VerificationMeta(
    'snapshotId',
  );
  @override
  late final GeneratedColumn<int> snapshotId = GeneratedColumn<int>(
    'snapshot_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES snapshots (id)',
    ),
  );
  static const VerificationMeta _parserVersionMeta = const VerificationMeta(
    'parserVersion',
  );
  @override
  late final GeneratedColumn<int> parserVersion = GeneratedColumn<int>(
    'parser_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endpointMeta = const VerificationMeta(
    'endpoint',
  );
  @override
  late final GeneratedColumn<String> endpoint = GeneratedColumn<String>(
    'endpoint',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  @override
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
    'path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reasonMeta = const VerificationMeta('reason');
  @override
  late final GeneratedColumn<String> reason = GeneratedColumn<String>(
    'reason',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    snapshotId,
    parserVersion,
    endpoint,
    path,
    reason,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'parse_failures';
  @override
  VerificationContext validateIntegrity(
    Insertable<StoredParseFailure> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('snapshot_id')) {
      context.handle(
        _snapshotIdMeta,
        snapshotId.isAcceptableOrUnknown(data['snapshot_id']!, _snapshotIdMeta),
      );
    } else if (isInserting) {
      context.missing(_snapshotIdMeta);
    }
    if (data.containsKey('parser_version')) {
      context.handle(
        _parserVersionMeta,
        parserVersion.isAcceptableOrUnknown(
          data['parser_version']!,
          _parserVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_parserVersionMeta);
    }
    if (data.containsKey('endpoint')) {
      context.handle(
        _endpointMeta,
        endpoint.isAcceptableOrUnknown(data['endpoint']!, _endpointMeta),
      );
    } else if (isInserting) {
      context.missing(_endpointMeta);
    }
    if (data.containsKey('path')) {
      context.handle(
        _pathMeta,
        path.isAcceptableOrUnknown(data['path']!, _pathMeta),
      );
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    if (data.containsKey('reason')) {
      context.handle(
        _reasonMeta,
        reason.isAcceptableOrUnknown(data['reason']!, _reasonMeta),
      );
    } else if (isInserting) {
      context.missing(_reasonMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StoredParseFailure map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoredParseFailure(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      snapshotId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}snapshot_id'],
      )!,
      parserVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}parser_version'],
      )!,
      endpoint: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}endpoint'],
      )!,
      path: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}path'],
      )!,
      reason: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reason'],
      )!,
    );
  }

  @override
  $ParseFailuresTable createAlias(String alias) {
    return $ParseFailuresTable(attachedDatabase, alias);
  }
}

class StoredParseFailure extends DataClass
    implements Insertable<StoredParseFailure> {
  final int id;
  final int snapshotId;
  final int parserVersion;
  final String endpoint;
  final String path;
  final String reason;
  const StoredParseFailure({
    required this.id,
    required this.snapshotId,
    required this.parserVersion,
    required this.endpoint,
    required this.path,
    required this.reason,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['snapshot_id'] = Variable<int>(snapshotId);
    map['parser_version'] = Variable<int>(parserVersion);
    map['endpoint'] = Variable<String>(endpoint);
    map['path'] = Variable<String>(path);
    map['reason'] = Variable<String>(reason);
    return map;
  }

  ParseFailuresCompanion toCompanion(bool nullToAbsent) {
    return ParseFailuresCompanion(
      id: Value(id),
      snapshotId: Value(snapshotId),
      parserVersion: Value(parserVersion),
      endpoint: Value(endpoint),
      path: Value(path),
      reason: Value(reason),
    );
  }

  factory StoredParseFailure.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoredParseFailure(
      id: serializer.fromJson<int>(json['id']),
      snapshotId: serializer.fromJson<int>(json['snapshotId']),
      parserVersion: serializer.fromJson<int>(json['parserVersion']),
      endpoint: serializer.fromJson<String>(json['endpoint']),
      path: serializer.fromJson<String>(json['path']),
      reason: serializer.fromJson<String>(json['reason']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'snapshotId': serializer.toJson<int>(snapshotId),
      'parserVersion': serializer.toJson<int>(parserVersion),
      'endpoint': serializer.toJson<String>(endpoint),
      'path': serializer.toJson<String>(path),
      'reason': serializer.toJson<String>(reason),
    };
  }

  StoredParseFailure copyWith({
    int? id,
    int? snapshotId,
    int? parserVersion,
    String? endpoint,
    String? path,
    String? reason,
  }) => StoredParseFailure(
    id: id ?? this.id,
    snapshotId: snapshotId ?? this.snapshotId,
    parserVersion: parserVersion ?? this.parserVersion,
    endpoint: endpoint ?? this.endpoint,
    path: path ?? this.path,
    reason: reason ?? this.reason,
  );
  StoredParseFailure copyWithCompanion(ParseFailuresCompanion data) {
    return StoredParseFailure(
      id: data.id.present ? data.id.value : this.id,
      snapshotId: data.snapshotId.present
          ? data.snapshotId.value
          : this.snapshotId,
      parserVersion: data.parserVersion.present
          ? data.parserVersion.value
          : this.parserVersion,
      endpoint: data.endpoint.present ? data.endpoint.value : this.endpoint,
      path: data.path.present ? data.path.value : this.path,
      reason: data.reason.present ? data.reason.value : this.reason,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoredParseFailure(')
          ..write('id: $id, ')
          ..write('snapshotId: $snapshotId, ')
          ..write('parserVersion: $parserVersion, ')
          ..write('endpoint: $endpoint, ')
          ..write('path: $path, ')
          ..write('reason: $reason')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, snapshotId, parserVersion, endpoint, path, reason);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoredParseFailure &&
          other.id == this.id &&
          other.snapshotId == this.snapshotId &&
          other.parserVersion == this.parserVersion &&
          other.endpoint == this.endpoint &&
          other.path == this.path &&
          other.reason == this.reason);
}

class ParseFailuresCompanion extends UpdateCompanion<StoredParseFailure> {
  final Value<int> id;
  final Value<int> snapshotId;
  final Value<int> parserVersion;
  final Value<String> endpoint;
  final Value<String> path;
  final Value<String> reason;
  const ParseFailuresCompanion({
    this.id = const Value.absent(),
    this.snapshotId = const Value.absent(),
    this.parserVersion = const Value.absent(),
    this.endpoint = const Value.absent(),
    this.path = const Value.absent(),
    this.reason = const Value.absent(),
  });
  ParseFailuresCompanion.insert({
    this.id = const Value.absent(),
    required int snapshotId,
    required int parserVersion,
    required String endpoint,
    required String path,
    required String reason,
  }) : snapshotId = Value(snapshotId),
       parserVersion = Value(parserVersion),
       endpoint = Value(endpoint),
       path = Value(path),
       reason = Value(reason);
  static Insertable<StoredParseFailure> custom({
    Expression<int>? id,
    Expression<int>? snapshotId,
    Expression<int>? parserVersion,
    Expression<String>? endpoint,
    Expression<String>? path,
    Expression<String>? reason,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (snapshotId != null) 'snapshot_id': snapshotId,
      if (parserVersion != null) 'parser_version': parserVersion,
      if (endpoint != null) 'endpoint': endpoint,
      if (path != null) 'path': path,
      if (reason != null) 'reason': reason,
    });
  }

  ParseFailuresCompanion copyWith({
    Value<int>? id,
    Value<int>? snapshotId,
    Value<int>? parserVersion,
    Value<String>? endpoint,
    Value<String>? path,
    Value<String>? reason,
  }) {
    return ParseFailuresCompanion(
      id: id ?? this.id,
      snapshotId: snapshotId ?? this.snapshotId,
      parserVersion: parserVersion ?? this.parserVersion,
      endpoint: endpoint ?? this.endpoint,
      path: path ?? this.path,
      reason: reason ?? this.reason,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (snapshotId.present) {
      map['snapshot_id'] = Variable<int>(snapshotId.value);
    }
    if (parserVersion.present) {
      map['parser_version'] = Variable<int>(parserVersion.value);
    }
    if (endpoint.present) {
      map['endpoint'] = Variable<String>(endpoint.value);
    }
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (reason.present) {
      map['reason'] = Variable<String>(reason.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ParseFailuresCompanion(')
          ..write('id: $id, ')
          ..write('snapshotId: $snapshotId, ')
          ..write('parserVersion: $parserVersion, ')
          ..write('endpoint: $endpoint, ')
          ..write('path: $path, ')
          ..write('reason: $reason')
          ..write(')'))
        .toString();
  }
}

class $SnapshotParsesTable extends SnapshotParses
    with TableInfo<$SnapshotParsesTable, SnapshotParse> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SnapshotParsesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _snapshotIdMeta = const VerificationMeta(
    'snapshotId',
  );
  @override
  late final GeneratedColumn<int> snapshotId = GeneratedColumn<int>(
    'snapshot_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES snapshots (id)',
    ),
  );
  static const VerificationMeta _parserVersionMeta = const VerificationMeta(
    'parserVersion',
  );
  @override
  late final GeneratedColumn<int> parserVersion = GeneratedColumn<int>(
    'parser_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _parsedAtMeta = const VerificationMeta(
    'parsedAt',
  );
  @override
  late final GeneratedColumn<DateTime> parsedAt = GeneratedColumn<DateTime>(
    'parsed_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _eventCountMeta = const VerificationMeta(
    'eventCount',
  );
  @override
  late final GeneratedColumn<int> eventCount = GeneratedColumn<int>(
    'event_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _failureCountMeta = const VerificationMeta(
    'failureCount',
  );
  @override
  late final GeneratedColumn<int> failureCount = GeneratedColumn<int>(
    'failure_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    snapshotId,
    parserVersion,
    parsedAt,
    eventCount,
    failureCount,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'snapshot_parses';
  @override
  VerificationContext validateIntegrity(
    Insertable<SnapshotParse> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('snapshot_id')) {
      context.handle(
        _snapshotIdMeta,
        snapshotId.isAcceptableOrUnknown(data['snapshot_id']!, _snapshotIdMeta),
      );
    } else if (isInserting) {
      context.missing(_snapshotIdMeta);
    }
    if (data.containsKey('parser_version')) {
      context.handle(
        _parserVersionMeta,
        parserVersion.isAcceptableOrUnknown(
          data['parser_version']!,
          _parserVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_parserVersionMeta);
    }
    if (data.containsKey('parsed_at')) {
      context.handle(
        _parsedAtMeta,
        parsedAt.isAcceptableOrUnknown(data['parsed_at']!, _parsedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_parsedAtMeta);
    }
    if (data.containsKey('event_count')) {
      context.handle(
        _eventCountMeta,
        eventCount.isAcceptableOrUnknown(data['event_count']!, _eventCountMeta),
      );
    } else if (isInserting) {
      context.missing(_eventCountMeta);
    }
    if (data.containsKey('failure_count')) {
      context.handle(
        _failureCountMeta,
        failureCount.isAcceptableOrUnknown(
          data['failure_count']!,
          _failureCountMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_failureCountMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {snapshotId, parserVersion};
  @override
  SnapshotParse map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SnapshotParse(
      snapshotId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}snapshot_id'],
      )!,
      parserVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}parser_version'],
      )!,
      parsedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}parsed_at'],
      )!,
      eventCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}event_count'],
      )!,
      failureCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}failure_count'],
      )!,
    );
  }

  @override
  $SnapshotParsesTable createAlias(String alias) {
    return $SnapshotParsesTable(attachedDatabase, alias);
  }
}

class SnapshotParse extends DataClass implements Insertable<SnapshotParse> {
  final int snapshotId;
  final int parserVersion;
  final DateTime parsedAt;
  final int eventCount;
  final int failureCount;
  const SnapshotParse({
    required this.snapshotId,
    required this.parserVersion,
    required this.parsedAt,
    required this.eventCount,
    required this.failureCount,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['snapshot_id'] = Variable<int>(snapshotId);
    map['parser_version'] = Variable<int>(parserVersion);
    map['parsed_at'] = Variable<DateTime>(parsedAt);
    map['event_count'] = Variable<int>(eventCount);
    map['failure_count'] = Variable<int>(failureCount);
    return map;
  }

  SnapshotParsesCompanion toCompanion(bool nullToAbsent) {
    return SnapshotParsesCompanion(
      snapshotId: Value(snapshotId),
      parserVersion: Value(parserVersion),
      parsedAt: Value(parsedAt),
      eventCount: Value(eventCount),
      failureCount: Value(failureCount),
    );
  }

  factory SnapshotParse.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SnapshotParse(
      snapshotId: serializer.fromJson<int>(json['snapshotId']),
      parserVersion: serializer.fromJson<int>(json['parserVersion']),
      parsedAt: serializer.fromJson<DateTime>(json['parsedAt']),
      eventCount: serializer.fromJson<int>(json['eventCount']),
      failureCount: serializer.fromJson<int>(json['failureCount']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'snapshotId': serializer.toJson<int>(snapshotId),
      'parserVersion': serializer.toJson<int>(parserVersion),
      'parsedAt': serializer.toJson<DateTime>(parsedAt),
      'eventCount': serializer.toJson<int>(eventCount),
      'failureCount': serializer.toJson<int>(failureCount),
    };
  }

  SnapshotParse copyWith({
    int? snapshotId,
    int? parserVersion,
    DateTime? parsedAt,
    int? eventCount,
    int? failureCount,
  }) => SnapshotParse(
    snapshotId: snapshotId ?? this.snapshotId,
    parserVersion: parserVersion ?? this.parserVersion,
    parsedAt: parsedAt ?? this.parsedAt,
    eventCount: eventCount ?? this.eventCount,
    failureCount: failureCount ?? this.failureCount,
  );
  SnapshotParse copyWithCompanion(SnapshotParsesCompanion data) {
    return SnapshotParse(
      snapshotId: data.snapshotId.present
          ? data.snapshotId.value
          : this.snapshotId,
      parserVersion: data.parserVersion.present
          ? data.parserVersion.value
          : this.parserVersion,
      parsedAt: data.parsedAt.present ? data.parsedAt.value : this.parsedAt,
      eventCount: data.eventCount.present
          ? data.eventCount.value
          : this.eventCount,
      failureCount: data.failureCount.present
          ? data.failureCount.value
          : this.failureCount,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SnapshotParse(')
          ..write('snapshotId: $snapshotId, ')
          ..write('parserVersion: $parserVersion, ')
          ..write('parsedAt: $parsedAt, ')
          ..write('eventCount: $eventCount, ')
          ..write('failureCount: $failureCount')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    snapshotId,
    parserVersion,
    parsedAt,
    eventCount,
    failureCount,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SnapshotParse &&
          other.snapshotId == this.snapshotId &&
          other.parserVersion == this.parserVersion &&
          other.parsedAt == this.parsedAt &&
          other.eventCount == this.eventCount &&
          other.failureCount == this.failureCount);
}

class SnapshotParsesCompanion extends UpdateCompanion<SnapshotParse> {
  final Value<int> snapshotId;
  final Value<int> parserVersion;
  final Value<DateTime> parsedAt;
  final Value<int> eventCount;
  final Value<int> failureCount;
  final Value<int> rowid;
  const SnapshotParsesCompanion({
    this.snapshotId = const Value.absent(),
    this.parserVersion = const Value.absent(),
    this.parsedAt = const Value.absent(),
    this.eventCount = const Value.absent(),
    this.failureCount = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SnapshotParsesCompanion.insert({
    required int snapshotId,
    required int parserVersion,
    required DateTime parsedAt,
    required int eventCount,
    required int failureCount,
    this.rowid = const Value.absent(),
  }) : snapshotId = Value(snapshotId),
       parserVersion = Value(parserVersion),
       parsedAt = Value(parsedAt),
       eventCount = Value(eventCount),
       failureCount = Value(failureCount);
  static Insertable<SnapshotParse> custom({
    Expression<int>? snapshotId,
    Expression<int>? parserVersion,
    Expression<DateTime>? parsedAt,
    Expression<int>? eventCount,
    Expression<int>? failureCount,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (snapshotId != null) 'snapshot_id': snapshotId,
      if (parserVersion != null) 'parser_version': parserVersion,
      if (parsedAt != null) 'parsed_at': parsedAt,
      if (eventCount != null) 'event_count': eventCount,
      if (failureCount != null) 'failure_count': failureCount,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SnapshotParsesCompanion copyWith({
    Value<int>? snapshotId,
    Value<int>? parserVersion,
    Value<DateTime>? parsedAt,
    Value<int>? eventCount,
    Value<int>? failureCount,
    Value<int>? rowid,
  }) {
    return SnapshotParsesCompanion(
      snapshotId: snapshotId ?? this.snapshotId,
      parserVersion: parserVersion ?? this.parserVersion,
      parsedAt: parsedAt ?? this.parsedAt,
      eventCount: eventCount ?? this.eventCount,
      failureCount: failureCount ?? this.failureCount,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (snapshotId.present) {
      map['snapshot_id'] = Variable<int>(snapshotId.value);
    }
    if (parserVersion.present) {
      map['parser_version'] = Variable<int>(parserVersion.value);
    }
    if (parsedAt.present) {
      map['parsed_at'] = Variable<DateTime>(parsedAt.value);
    }
    if (eventCount.present) {
      map['event_count'] = Variable<int>(eventCount.value);
    }
    if (failureCount.present) {
      map['failure_count'] = Variable<int>(failureCount.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SnapshotParsesCompanion(')
          ..write('snapshotId: $snapshotId, ')
          ..write('parserVersion: $parserVersion, ')
          ..write('parsedAt: $parsedAt, ')
          ..write('eventCount: $eventCount, ')
          ..write('failureCount: $failureCount, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PreferencesTable extends Preferences
    with TableInfo<$PreferencesTable, Preference> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PreferencesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _practiceDaysPerWeekMeta =
      const VerificationMeta('practiceDaysPerWeek');
  @override
  late final GeneratedColumn<int> practiceDaysPerWeek = GeneratedColumn<int>(
    'practice_days_per_week',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _languageTagMeta = const VerificationMeta(
    'languageTag',
  );
  @override
  late final GeneratedColumn<String> languageTag = GeneratedColumn<String>(
    'language_tag',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nestwatchAuthorityMeta =
      const VerificationMeta('nestwatchAuthority');
  @override
  late final GeneratedColumn<String> nestwatchAuthority =
      GeneratedColumn<String>(
        'nestwatch_authority',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _nestwatchFingerprintMeta =
      const VerificationMeta('nestwatchFingerprint');
  @override
  late final GeneratedColumn<String> nestwatchFingerprint =
      GeneratedColumn<String>(
        'nestwatch_fingerprint',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _earnQuestionsMeta = const VerificationMeta(
    'earnQuestions',
  );
  @override
  late final GeneratedColumn<int> earnQuestions = GeneratedColumn<int>(
    'earn_questions',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _earnMinutesMeta = const VerificationMeta(
    'earnMinutes',
  );
  @override
  late final GeneratedColumn<int> earnMinutes = GeneratedColumn<int>(
    'earn_minutes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _earnGrantedOnMeta = const VerificationMeta(
    'earnGrantedOn',
  );
  @override
  late final GeneratedColumn<String> earnGrantedOn = GeneratedColumn<String>(
    'earn_granted_on',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastSyncMeta = const VerificationMeta(
    'lastSync',
  );
  @override
  late final GeneratedColumn<String> lastSync = GeneratedColumn<String>(
    'last_sync',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    practiceDaysPerWeek,
    languageTag,
    nestwatchAuthority,
    nestwatchFingerprint,
    earnQuestions,
    earnMinutes,
    earnGrantedOn,
    lastSync,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'preferences';
  @override
  VerificationContext validateIntegrity(
    Insertable<Preference> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('practice_days_per_week')) {
      context.handle(
        _practiceDaysPerWeekMeta,
        practiceDaysPerWeek.isAcceptableOrUnknown(
          data['practice_days_per_week']!,
          _practiceDaysPerWeekMeta,
        ),
      );
    }
    if (data.containsKey('language_tag')) {
      context.handle(
        _languageTagMeta,
        languageTag.isAcceptableOrUnknown(
          data['language_tag']!,
          _languageTagMeta,
        ),
      );
    }
    if (data.containsKey('nestwatch_authority')) {
      context.handle(
        _nestwatchAuthorityMeta,
        nestwatchAuthority.isAcceptableOrUnknown(
          data['nestwatch_authority']!,
          _nestwatchAuthorityMeta,
        ),
      );
    }
    if (data.containsKey('nestwatch_fingerprint')) {
      context.handle(
        _nestwatchFingerprintMeta,
        nestwatchFingerprint.isAcceptableOrUnknown(
          data['nestwatch_fingerprint']!,
          _nestwatchFingerprintMeta,
        ),
      );
    }
    if (data.containsKey('earn_questions')) {
      context.handle(
        _earnQuestionsMeta,
        earnQuestions.isAcceptableOrUnknown(
          data['earn_questions']!,
          _earnQuestionsMeta,
        ),
      );
    }
    if (data.containsKey('earn_minutes')) {
      context.handle(
        _earnMinutesMeta,
        earnMinutes.isAcceptableOrUnknown(
          data['earn_minutes']!,
          _earnMinutesMeta,
        ),
      );
    }
    if (data.containsKey('earn_granted_on')) {
      context.handle(
        _earnGrantedOnMeta,
        earnGrantedOn.isAcceptableOrUnknown(
          data['earn_granted_on']!,
          _earnGrantedOnMeta,
        ),
      );
    }
    if (data.containsKey('last_sync')) {
      context.handle(
        _lastSyncMeta,
        lastSync.isAcceptableOrUnknown(data['last_sync']!, _lastSyncMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Preference map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Preference(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      practiceDaysPerWeek: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}practice_days_per_week'],
      ),
      languageTag: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}language_tag'],
      ),
      nestwatchAuthority: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nestwatch_authority'],
      ),
      nestwatchFingerprint: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nestwatch_fingerprint'],
      ),
      earnQuestions: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}earn_questions'],
      ),
      earnMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}earn_minutes'],
      ),
      earnGrantedOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}earn_granted_on'],
      ),
      lastSync: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_sync'],
      ),
    );
  }

  @override
  $PreferencesTable createAlias(String alias) {
    return $PreferencesTable(attachedDatabase, alias);
  }
}

class Preference extends DataClass implements Insertable<Preference> {
  /// Always [Preferences.singletonId].
  final int id;

  /// Days per week the child is meant to practise, or null for no goal.
  ///
  /// Nullable rather than zero-for-none: zero days is not a goal anybody set,
  /// and storing the absence of a goal as a number invites arithmetic on it.
  /// The range is validated on the way out by `PracticeGoal.fromStored`, not
  /// by a constraint here — a database edited by hand should yield "no goal"
  /// rather than a crash on launch.
  final int? practiceDaysPerWeek;

  /// The language the interface is in, as a BCP-47 tag, or null to follow the
  /// device.
  ///
  /// Null is the default and means "whatever the device says", which on a
  /// Dutch machine means Dutch. It is stored as a tag rather than as an enum
  /// so that adding a third language is an ARB file and a menu entry rather
  /// than a migration.
  ///
  /// Validated on the way out rather than here, for the same reason
  /// `practiceDaysPerWeek` is: a tag this build does not support should read
  /// back as "follow the device" rather than crash a launch.
  final String? languageTag;

  /// Where the household's Nestwatch answers, as `host:port`, or null when
  /// this app has never been paired with one.
  ///
  /// Stored beside the goal rather than in the keystore because it is not a
  /// secret — it is the same address every device on the LAN can see — and a
  /// preferences row is readable by the settings dialog without a keystore
  /// round-trip. The thing that *is* a secret, the session cookie the pairing
  /// produced, lives in the keystore under [DatabaseKeyStore]'s neighbour and
  /// never here.
  final String? nestwatchAuthority;

  /// The SHA-256 of Nestwatch's certificate, uppercase hex colon-separated —
  /// byte-identical to what `nestwatch install` prints and the pairing QR
  /// carries, so there is one spelling of a fingerprint across both projects.
  ///
  /// Null exactly when [nestwatchAuthority] is null: an authority without a
  /// pin would mean connecting unpinned, which the client refuses to do.
  final String? nestwatchFingerprint;

  /// Questions that must be honestly practised today before bonus time is
  /// pushed, or null for the default. "Honestly" is the pace floor in
  /// `nestwatch/earned.dart`, not a raw count — a raw count is a minute of
  /// clicking.
  final int? earnQuestions;

  /// Bonus minutes one crossed threshold is worth, or null for the default.
  final int? earnMinutes;

  /// The local day (`yyyy-mm-dd`) a grant last succeeded, or null.
  ///
  /// The *server's* once-per-day latch is the authority; this is what lets
  /// the app skip a doomed push and tell the parent "already granted today"
  /// without a network round-trip.
  final String? earnGrantedOn;

  /// How the last sync ended, as a [LastSync] name, or null before the first.
  final String? lastSync;
  const Preference({
    required this.id,
    this.practiceDaysPerWeek,
    this.languageTag,
    this.nestwatchAuthority,
    this.nestwatchFingerprint,
    this.earnQuestions,
    this.earnMinutes,
    this.earnGrantedOn,
    this.lastSync,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || practiceDaysPerWeek != null) {
      map['practice_days_per_week'] = Variable<int>(practiceDaysPerWeek);
    }
    if (!nullToAbsent || languageTag != null) {
      map['language_tag'] = Variable<String>(languageTag);
    }
    if (!nullToAbsent || nestwatchAuthority != null) {
      map['nestwatch_authority'] = Variable<String>(nestwatchAuthority);
    }
    if (!nullToAbsent || nestwatchFingerprint != null) {
      map['nestwatch_fingerprint'] = Variable<String>(nestwatchFingerprint);
    }
    if (!nullToAbsent || earnQuestions != null) {
      map['earn_questions'] = Variable<int>(earnQuestions);
    }
    if (!nullToAbsent || earnMinutes != null) {
      map['earn_minutes'] = Variable<int>(earnMinutes);
    }
    if (!nullToAbsent || earnGrantedOn != null) {
      map['earn_granted_on'] = Variable<String>(earnGrantedOn);
    }
    if (!nullToAbsent || lastSync != null) {
      map['last_sync'] = Variable<String>(lastSync);
    }
    return map;
  }

  PreferencesCompanion toCompanion(bool nullToAbsent) {
    return PreferencesCompanion(
      id: Value(id),
      practiceDaysPerWeek: practiceDaysPerWeek == null && nullToAbsent
          ? const Value.absent()
          : Value(practiceDaysPerWeek),
      languageTag: languageTag == null && nullToAbsent
          ? const Value.absent()
          : Value(languageTag),
      nestwatchAuthority: nestwatchAuthority == null && nullToAbsent
          ? const Value.absent()
          : Value(nestwatchAuthority),
      nestwatchFingerprint: nestwatchFingerprint == null && nullToAbsent
          ? const Value.absent()
          : Value(nestwatchFingerprint),
      earnQuestions: earnQuestions == null && nullToAbsent
          ? const Value.absent()
          : Value(earnQuestions),
      earnMinutes: earnMinutes == null && nullToAbsent
          ? const Value.absent()
          : Value(earnMinutes),
      earnGrantedOn: earnGrantedOn == null && nullToAbsent
          ? const Value.absent()
          : Value(earnGrantedOn),
      lastSync: lastSync == null && nullToAbsent
          ? const Value.absent()
          : Value(lastSync),
    );
  }

  factory Preference.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Preference(
      id: serializer.fromJson<int>(json['id']),
      practiceDaysPerWeek: serializer.fromJson<int?>(
        json['practiceDaysPerWeek'],
      ),
      languageTag: serializer.fromJson<String?>(json['languageTag']),
      nestwatchAuthority: serializer.fromJson<String?>(
        json['nestwatchAuthority'],
      ),
      nestwatchFingerprint: serializer.fromJson<String?>(
        json['nestwatchFingerprint'],
      ),
      earnQuestions: serializer.fromJson<int?>(json['earnQuestions']),
      earnMinutes: serializer.fromJson<int?>(json['earnMinutes']),
      earnGrantedOn: serializer.fromJson<String?>(json['earnGrantedOn']),
      lastSync: serializer.fromJson<String?>(json['lastSync']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'practiceDaysPerWeek': serializer.toJson<int?>(practiceDaysPerWeek),
      'languageTag': serializer.toJson<String?>(languageTag),
      'nestwatchAuthority': serializer.toJson<String?>(nestwatchAuthority),
      'nestwatchFingerprint': serializer.toJson<String?>(nestwatchFingerprint),
      'earnQuestions': serializer.toJson<int?>(earnQuestions),
      'earnMinutes': serializer.toJson<int?>(earnMinutes),
      'earnGrantedOn': serializer.toJson<String?>(earnGrantedOn),
      'lastSync': serializer.toJson<String?>(lastSync),
    };
  }

  Preference copyWith({
    int? id,
    Value<int?> practiceDaysPerWeek = const Value.absent(),
    Value<String?> languageTag = const Value.absent(),
    Value<String?> nestwatchAuthority = const Value.absent(),
    Value<String?> nestwatchFingerprint = const Value.absent(),
    Value<int?> earnQuestions = const Value.absent(),
    Value<int?> earnMinutes = const Value.absent(),
    Value<String?> earnGrantedOn = const Value.absent(),
    Value<String?> lastSync = const Value.absent(),
  }) => Preference(
    id: id ?? this.id,
    practiceDaysPerWeek: practiceDaysPerWeek.present
        ? practiceDaysPerWeek.value
        : this.practiceDaysPerWeek,
    languageTag: languageTag.present ? languageTag.value : this.languageTag,
    nestwatchAuthority: nestwatchAuthority.present
        ? nestwatchAuthority.value
        : this.nestwatchAuthority,
    nestwatchFingerprint: nestwatchFingerprint.present
        ? nestwatchFingerprint.value
        : this.nestwatchFingerprint,
    earnQuestions: earnQuestions.present
        ? earnQuestions.value
        : this.earnQuestions,
    earnMinutes: earnMinutes.present ? earnMinutes.value : this.earnMinutes,
    earnGrantedOn: earnGrantedOn.present
        ? earnGrantedOn.value
        : this.earnGrantedOn,
    lastSync: lastSync.present ? lastSync.value : this.lastSync,
  );
  Preference copyWithCompanion(PreferencesCompanion data) {
    return Preference(
      id: data.id.present ? data.id.value : this.id,
      practiceDaysPerWeek: data.practiceDaysPerWeek.present
          ? data.practiceDaysPerWeek.value
          : this.practiceDaysPerWeek,
      languageTag: data.languageTag.present
          ? data.languageTag.value
          : this.languageTag,
      nestwatchAuthority: data.nestwatchAuthority.present
          ? data.nestwatchAuthority.value
          : this.nestwatchAuthority,
      nestwatchFingerprint: data.nestwatchFingerprint.present
          ? data.nestwatchFingerprint.value
          : this.nestwatchFingerprint,
      earnQuestions: data.earnQuestions.present
          ? data.earnQuestions.value
          : this.earnQuestions,
      earnMinutes: data.earnMinutes.present
          ? data.earnMinutes.value
          : this.earnMinutes,
      earnGrantedOn: data.earnGrantedOn.present
          ? data.earnGrantedOn.value
          : this.earnGrantedOn,
      lastSync: data.lastSync.present ? data.lastSync.value : this.lastSync,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Preference(')
          ..write('id: $id, ')
          ..write('practiceDaysPerWeek: $practiceDaysPerWeek, ')
          ..write('languageTag: $languageTag, ')
          ..write('nestwatchAuthority: $nestwatchAuthority, ')
          ..write('nestwatchFingerprint: $nestwatchFingerprint, ')
          ..write('earnQuestions: $earnQuestions, ')
          ..write('earnMinutes: $earnMinutes, ')
          ..write('earnGrantedOn: $earnGrantedOn, ')
          ..write('lastSync: $lastSync')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    practiceDaysPerWeek,
    languageTag,
    nestwatchAuthority,
    nestwatchFingerprint,
    earnQuestions,
    earnMinutes,
    earnGrantedOn,
    lastSync,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Preference &&
          other.id == this.id &&
          other.practiceDaysPerWeek == this.practiceDaysPerWeek &&
          other.languageTag == this.languageTag &&
          other.nestwatchAuthority == this.nestwatchAuthority &&
          other.nestwatchFingerprint == this.nestwatchFingerprint &&
          other.earnQuestions == this.earnQuestions &&
          other.earnMinutes == this.earnMinutes &&
          other.earnGrantedOn == this.earnGrantedOn &&
          other.lastSync == this.lastSync);
}

class PreferencesCompanion extends UpdateCompanion<Preference> {
  final Value<int> id;
  final Value<int?> practiceDaysPerWeek;
  final Value<String?> languageTag;
  final Value<String?> nestwatchAuthority;
  final Value<String?> nestwatchFingerprint;
  final Value<int?> earnQuestions;
  final Value<int?> earnMinutes;
  final Value<String?> earnGrantedOn;
  final Value<String?> lastSync;
  const PreferencesCompanion({
    this.id = const Value.absent(),
    this.practiceDaysPerWeek = const Value.absent(),
    this.languageTag = const Value.absent(),
    this.nestwatchAuthority = const Value.absent(),
    this.nestwatchFingerprint = const Value.absent(),
    this.earnQuestions = const Value.absent(),
    this.earnMinutes = const Value.absent(),
    this.earnGrantedOn = const Value.absent(),
    this.lastSync = const Value.absent(),
  });
  PreferencesCompanion.insert({
    this.id = const Value.absent(),
    this.practiceDaysPerWeek = const Value.absent(),
    this.languageTag = const Value.absent(),
    this.nestwatchAuthority = const Value.absent(),
    this.nestwatchFingerprint = const Value.absent(),
    this.earnQuestions = const Value.absent(),
    this.earnMinutes = const Value.absent(),
    this.earnGrantedOn = const Value.absent(),
    this.lastSync = const Value.absent(),
  });
  static Insertable<Preference> custom({
    Expression<int>? id,
    Expression<int>? practiceDaysPerWeek,
    Expression<String>? languageTag,
    Expression<String>? nestwatchAuthority,
    Expression<String>? nestwatchFingerprint,
    Expression<int>? earnQuestions,
    Expression<int>? earnMinutes,
    Expression<String>? earnGrantedOn,
    Expression<String>? lastSync,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (practiceDaysPerWeek != null)
        'practice_days_per_week': practiceDaysPerWeek,
      if (languageTag != null) 'language_tag': languageTag,
      if (nestwatchAuthority != null) 'nestwatch_authority': nestwatchAuthority,
      if (nestwatchFingerprint != null)
        'nestwatch_fingerprint': nestwatchFingerprint,
      if (earnQuestions != null) 'earn_questions': earnQuestions,
      if (earnMinutes != null) 'earn_minutes': earnMinutes,
      if (earnGrantedOn != null) 'earn_granted_on': earnGrantedOn,
      if (lastSync != null) 'last_sync': lastSync,
    });
  }

  PreferencesCompanion copyWith({
    Value<int>? id,
    Value<int?>? practiceDaysPerWeek,
    Value<String?>? languageTag,
    Value<String?>? nestwatchAuthority,
    Value<String?>? nestwatchFingerprint,
    Value<int?>? earnQuestions,
    Value<int?>? earnMinutes,
    Value<String?>? earnGrantedOn,
    Value<String?>? lastSync,
  }) {
    return PreferencesCompanion(
      id: id ?? this.id,
      practiceDaysPerWeek: practiceDaysPerWeek ?? this.practiceDaysPerWeek,
      languageTag: languageTag ?? this.languageTag,
      nestwatchAuthority: nestwatchAuthority ?? this.nestwatchAuthority,
      nestwatchFingerprint: nestwatchFingerprint ?? this.nestwatchFingerprint,
      earnQuestions: earnQuestions ?? this.earnQuestions,
      earnMinutes: earnMinutes ?? this.earnMinutes,
      earnGrantedOn: earnGrantedOn ?? this.earnGrantedOn,
      lastSync: lastSync ?? this.lastSync,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (practiceDaysPerWeek.present) {
      map['practice_days_per_week'] = Variable<int>(practiceDaysPerWeek.value);
    }
    if (languageTag.present) {
      map['language_tag'] = Variable<String>(languageTag.value);
    }
    if (nestwatchAuthority.present) {
      map['nestwatch_authority'] = Variable<String>(nestwatchAuthority.value);
    }
    if (nestwatchFingerprint.present) {
      map['nestwatch_fingerprint'] = Variable<String>(
        nestwatchFingerprint.value,
      );
    }
    if (earnQuestions.present) {
      map['earn_questions'] = Variable<int>(earnQuestions.value);
    }
    if (earnMinutes.present) {
      map['earn_minutes'] = Variable<int>(earnMinutes.value);
    }
    if (earnGrantedOn.present) {
      map['earn_granted_on'] = Variable<String>(earnGrantedOn.value);
    }
    if (lastSync.present) {
      map['last_sync'] = Variable<String>(lastSync.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PreferencesCompanion(')
          ..write('id: $id, ')
          ..write('practiceDaysPerWeek: $practiceDaysPerWeek, ')
          ..write('languageTag: $languageTag, ')
          ..write('nestwatchAuthority: $nestwatchAuthority, ')
          ..write('nestwatchFingerprint: $nestwatchFingerprint, ')
          ..write('earnQuestions: $earnQuestions, ')
          ..write('earnMinutes: $earnMinutes, ')
          ..write('earnGrantedOn: $earnGrantedOn, ')
          ..write('lastSync: $lastSync')
          ..write(')'))
        .toString();
  }
}

class $TestDatesTable extends TestDates
    with TableInfo<$TestDatesTable, TestDate> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TestDatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _chapterIdMeta = const VerificationMeta(
    'chapterId',
  );
  @override
  late final GeneratedColumn<int> chapterId = GeneratedColumn<int>(
    'chapter_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [chapterId, day];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'test_dates';
  @override
  VerificationContext validateIntegrity(
    Insertable<TestDate> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('chapter_id')) {
      context.handle(
        _chapterIdMeta,
        chapterId.isAcceptableOrUnknown(data['chapter_id']!, _chapterIdMeta),
      );
    }
    if (data.containsKey('day')) {
      context.handle(
        _dayMeta,
        day.isAcceptableOrUnknown(data['day']!, _dayMeta),
      );
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {chapterId};
  @override
  TestDate map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TestDate(
      chapterId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}chapter_id'],
      )!,
      day: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}day'],
      )!,
    );
  }

  @override
  $TestDatesTable createAlias(String alias) {
    return $TestDatesTable(attachedDatabase, alias);
  }
}

class TestDate extends DataClass implements Insertable<TestDate> {
  final int chapterId;

  /// The local day, `yyyy-mm-dd`.
  final String day;
  const TestDate({required this.chapterId, required this.day});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['chapter_id'] = Variable<int>(chapterId);
    map['day'] = Variable<String>(day);
    return map;
  }

  TestDatesCompanion toCompanion(bool nullToAbsent) {
    return TestDatesCompanion(chapterId: Value(chapterId), day: Value(day));
  }

  factory TestDate.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TestDate(
      chapterId: serializer.fromJson<int>(json['chapterId']),
      day: serializer.fromJson<String>(json['day']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'chapterId': serializer.toJson<int>(chapterId),
      'day': serializer.toJson<String>(day),
    };
  }

  TestDate copyWith({int? chapterId, String? day}) =>
      TestDate(chapterId: chapterId ?? this.chapterId, day: day ?? this.day);
  TestDate copyWithCompanion(TestDatesCompanion data) {
    return TestDate(
      chapterId: data.chapterId.present ? data.chapterId.value : this.chapterId,
      day: data.day.present ? data.day.value : this.day,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TestDate(')
          ..write('chapterId: $chapterId, ')
          ..write('day: $day')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(chapterId, day);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TestDate &&
          other.chapterId == this.chapterId &&
          other.day == this.day);
}

class TestDatesCompanion extends UpdateCompanion<TestDate> {
  final Value<int> chapterId;
  final Value<String> day;
  const TestDatesCompanion({
    this.chapterId = const Value.absent(),
    this.day = const Value.absent(),
  });
  TestDatesCompanion.insert({
    this.chapterId = const Value.absent(),
    required String day,
  }) : day = Value(day);
  static Insertable<TestDate> custom({
    Expression<int>? chapterId,
    Expression<String>? day,
  }) {
    return RawValuesInsertable({
      if (chapterId != null) 'chapter_id': chapterId,
      if (day != null) 'day': day,
    });
  }

  TestDatesCompanion copyWith({Value<int>? chapterId, Value<String>? day}) {
    return TestDatesCompanion(
      chapterId: chapterId ?? this.chapterId,
      day: day ?? this.day,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (chapterId.present) {
      map['chapter_id'] = Variable<int>(chapterId.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TestDatesCompanion(')
          ..write('chapterId: $chapterId, ')
          ..write('day: $day')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $SnapshotsTable snapshots = $SnapshotsTable(this);
  late final $ObservationsTable observations = $ObservationsTable(this);
  late final $TopicStatesTable topicStates = $TopicStatesTable(this);
  late final $ParsedEventsTable parsedEvents = $ParsedEventsTable(this);
  late final $ParseFailuresTable parseFailures = $ParseFailuresTable(this);
  late final $SnapshotParsesTable snapshotParses = $SnapshotParsesTable(this);
  late final $PreferencesTable preferences = $PreferencesTable(this);
  late final $TestDatesTable testDates = $TestDatesTable(this);
  late final Index observationsSnapshot = Index(
    'observations_snapshot',
    'CREATE INDEX observations_snapshot ON observations (snapshot_id)',
  );
  late final Index parsedEventsOccurredAt = Index(
    'parsed_events_occurred_at',
    'CREATE INDEX parsed_events_occurred_at ON parsed_events (occurred_at)',
  );
  late final Index parsedEventsSubject = Index(
    'parsed_events_subject',
    'CREATE INDEX parsed_events_subject ON parsed_events (subject_id)',
  );
  late final Index parsedEventsSnapshot = Index(
    'parsed_events_snapshot',
    'CREATE INDEX parsed_events_snapshot ON parsed_events (snapshot_id)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    snapshots,
    observations,
    topicStates,
    parsedEvents,
    parseFailures,
    snapshotParses,
    preferences,
    testDates,
    observationsSnapshot,
    parsedEventsOccurredAt,
    parsedEventsSubject,
    parsedEventsSnapshot,
  ];
}

typedef $$SnapshotsTableCreateCompanionBuilder =
    SnapshotsCompanion Function({
      Value<int> id,
      required String endpoint,
      required String sha256,
      required String raw,
      required DateTime firstFetchedAt,
    });
typedef $$SnapshotsTableUpdateCompanionBuilder =
    SnapshotsCompanion Function({
      Value<int> id,
      Value<String> endpoint,
      Value<String> sha256,
      Value<String> raw,
      Value<DateTime> firstFetchedAt,
    });

final class $$SnapshotsTableReferences
    extends BaseReferences<_$AppDatabase, $SnapshotsTable, Snapshot> {
  $$SnapshotsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$ObservationsTable, List<Observation>>
  _observationsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.observations,
    aliasName: 'snapshots__id__observations__snapshot_id',
  );

  $$ObservationsTableProcessedTableManager get observationsRefs {
    final manager = $$ObservationsTableTableManager(
      $_db,
      $_db.observations,
    ).filter((f) => f.snapshotId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_observationsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ParsedEventsTable, List<ParsedEventRow>>
  _parsedEventsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.parsedEvents,
    aliasName: 'snapshots__id__parsed_events__snapshot_id',
  );

  $$ParsedEventsTableProcessedTableManager get parsedEventsRefs {
    final manager = $$ParsedEventsTableTableManager(
      $_db,
      $_db.parsedEvents,
    ).filter((f) => f.snapshotId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_parsedEventsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ParseFailuresTable, List<StoredParseFailure>>
  _parseFailuresRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.parseFailures,
    aliasName: 'snapshots__id__parse_failures__snapshot_id',
  );

  $$ParseFailuresTableProcessedTableManager get parseFailuresRefs {
    final manager = $$ParseFailuresTableTableManager(
      $_db,
      $_db.parseFailures,
    ).filter((f) => f.snapshotId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_parseFailuresRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$SnapshotParsesTable, List<SnapshotParse>>
  _snapshotParsesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.snapshotParses,
    aliasName: 'snapshots__id__snapshot_parses__snapshot_id',
  );

  $$SnapshotParsesTableProcessedTableManager get snapshotParsesRefs {
    final manager = $$SnapshotParsesTableTableManager(
      $_db,
      $_db.snapshotParses,
    ).filter((f) => f.snapshotId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_snapshotParsesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$SnapshotsTableFilterComposer
    extends Composer<_$AppDatabase, $SnapshotsTable> {
  $$SnapshotsTableFilterComposer({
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

  ColumnFilters<String> get endpoint => $composableBuilder(
    column: $table.endpoint,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sha256 => $composableBuilder(
    column: $table.sha256,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get raw => $composableBuilder(
    column: $table.raw,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get firstFetchedAt => $composableBuilder(
    column: $table.firstFetchedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get topicLastPracticedAt => $composableBuilder(
    column: $table.topicLastPracticedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get exerciseFinishedAt => $composableBuilder(
    column: $table.exerciseFinishedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> observationsRefs(
    Expression<bool> Function($$ObservationsTableFilterComposer f) f,
  ) {
    final $$ObservationsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.observations,
      getReferencedColumn: (t) => t.snapshotId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ObservationsTableFilterComposer(
            $db: $db,
            $table: $db.observations,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> parsedEventsRefs(
    Expression<bool> Function($$ParsedEventsTableFilterComposer f) f,
  ) {
    final $$ParsedEventsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.parsedEvents,
      getReferencedColumn: (t) => t.snapshotId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParsedEventsTableFilterComposer(
            $db: $db,
            $table: $db.parsedEvents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> parseFailuresRefs(
    Expression<bool> Function($$ParseFailuresTableFilterComposer f) f,
  ) {
    final $$ParseFailuresTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.parseFailures,
      getReferencedColumn: (t) => t.snapshotId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParseFailuresTableFilterComposer(
            $db: $db,
            $table: $db.parseFailures,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> snapshotParsesRefs(
    Expression<bool> Function($$SnapshotParsesTableFilterComposer f) f,
  ) {
    final $$SnapshotParsesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.snapshotParses,
      getReferencedColumn: (t) => t.snapshotId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SnapshotParsesTableFilterComposer(
            $db: $db,
            $table: $db.snapshotParses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$SnapshotsTableOrderingComposer
    extends Composer<_$AppDatabase, $SnapshotsTable> {
  $$SnapshotsTableOrderingComposer({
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

  ColumnOrderings<String> get endpoint => $composableBuilder(
    column: $table.endpoint,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sha256 => $composableBuilder(
    column: $table.sha256,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get raw => $composableBuilder(
    column: $table.raw,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get firstFetchedAt => $composableBuilder(
    column: $table.firstFetchedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get topicLastPracticedAt => $composableBuilder(
    column: $table.topicLastPracticedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get exerciseFinishedAt => $composableBuilder(
    column: $table.exerciseFinishedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SnapshotsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SnapshotsTable> {
  $$SnapshotsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get endpoint =>
      $composableBuilder(column: $table.endpoint, builder: (column) => column);

  GeneratedColumn<String> get sha256 =>
      $composableBuilder(column: $table.sha256, builder: (column) => column);

  GeneratedColumn<String> get raw =>
      $composableBuilder(column: $table.raw, builder: (column) => column);

  GeneratedColumn<DateTime> get firstFetchedAt => $composableBuilder(
    column: $table.firstFetchedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get topicLastPracticedAt => $composableBuilder(
    column: $table.topicLastPracticedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get exerciseFinishedAt => $composableBuilder(
    column: $table.exerciseFinishedAt,
    builder: (column) => column,
  );

  Expression<T> observationsRefs<T extends Object>(
    Expression<T> Function($$ObservationsTableAnnotationComposer a) f,
  ) {
    final $$ObservationsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.observations,
      getReferencedColumn: (t) => t.snapshotId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ObservationsTableAnnotationComposer(
            $db: $db,
            $table: $db.observations,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> parsedEventsRefs<T extends Object>(
    Expression<T> Function($$ParsedEventsTableAnnotationComposer a) f,
  ) {
    final $$ParsedEventsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.parsedEvents,
      getReferencedColumn: (t) => t.snapshotId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParsedEventsTableAnnotationComposer(
            $db: $db,
            $table: $db.parsedEvents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> parseFailuresRefs<T extends Object>(
    Expression<T> Function($$ParseFailuresTableAnnotationComposer a) f,
  ) {
    final $$ParseFailuresTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.parseFailures,
      getReferencedColumn: (t) => t.snapshotId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParseFailuresTableAnnotationComposer(
            $db: $db,
            $table: $db.parseFailures,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> snapshotParsesRefs<T extends Object>(
    Expression<T> Function($$SnapshotParsesTableAnnotationComposer a) f,
  ) {
    final $$SnapshotParsesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.snapshotParses,
      getReferencedColumn: (t) => t.snapshotId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SnapshotParsesTableAnnotationComposer(
            $db: $db,
            $table: $db.snapshotParses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$SnapshotsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SnapshotsTable,
          Snapshot,
          $$SnapshotsTableFilterComposer,
          $$SnapshotsTableOrderingComposer,
          $$SnapshotsTableAnnotationComposer,
          $$SnapshotsTableCreateCompanionBuilder,
          $$SnapshotsTableUpdateCompanionBuilder,
          (Snapshot, $$SnapshotsTableReferences),
          Snapshot,
          PrefetchHooks Function({
            bool observationsRefs,
            bool parsedEventsRefs,
            bool parseFailuresRefs,
            bool snapshotParsesRefs,
          })
        > {
  $$SnapshotsTableTableManager(_$AppDatabase db, $SnapshotsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SnapshotsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SnapshotsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SnapshotsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> endpoint = const Value.absent(),
                Value<String> sha256 = const Value.absent(),
                Value<String> raw = const Value.absent(),
                Value<DateTime> firstFetchedAt = const Value.absent(),
              }) => SnapshotsCompanion(
                id: id,
                endpoint: endpoint,
                sha256: sha256,
                raw: raw,
                firstFetchedAt: firstFetchedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String endpoint,
                required String sha256,
                required String raw,
                required DateTime firstFetchedAt,
              }) => SnapshotsCompanion.insert(
                id: id,
                endpoint: endpoint,
                sha256: sha256,
                raw: raw,
                firstFetchedAt: firstFetchedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$SnapshotsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                observationsRefs = false,
                parsedEventsRefs = false,
                parseFailuresRefs = false,
                snapshotParsesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (observationsRefs) db.observations,
                    if (parsedEventsRefs) db.parsedEvents,
                    if (parseFailuresRefs) db.parseFailures,
                    if (snapshotParsesRefs) db.snapshotParses,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (observationsRefs)
                        await $_getPrefetchedData<
                          Snapshot,
                          $SnapshotsTable,
                          Observation
                        >(
                          currentTable: table,
                          referencedTable: $$SnapshotsTableReferences
                              ._observationsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SnapshotsTableReferences(
                                db,
                                table,
                                p0,
                              ).observationsRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.snapshotId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (parsedEventsRefs)
                        await $_getPrefetchedData<
                          Snapshot,
                          $SnapshotsTable,
                          ParsedEventRow
                        >(
                          currentTable: table,
                          referencedTable: $$SnapshotsTableReferences
                              ._parsedEventsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SnapshotsTableReferences(
                                db,
                                table,
                                p0,
                              ).parsedEventsRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.snapshotId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (parseFailuresRefs)
                        await $_getPrefetchedData<
                          Snapshot,
                          $SnapshotsTable,
                          StoredParseFailure
                        >(
                          currentTable: table,
                          referencedTable: $$SnapshotsTableReferences
                              ._parseFailuresRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SnapshotsTableReferences(
                                db,
                                table,
                                p0,
                              ).parseFailuresRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.snapshotId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (snapshotParsesRefs)
                        await $_getPrefetchedData<
                          Snapshot,
                          $SnapshotsTable,
                          SnapshotParse
                        >(
                          currentTable: table,
                          referencedTable: $$SnapshotsTableReferences
                              ._snapshotParsesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SnapshotsTableReferences(
                                db,
                                table,
                                p0,
                              ).snapshotParsesRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.snapshotId == item.id,
                              ),
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$SnapshotsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SnapshotsTable,
      Snapshot,
      $$SnapshotsTableFilterComposer,
      $$SnapshotsTableOrderingComposer,
      $$SnapshotsTableAnnotationComposer,
      $$SnapshotsTableCreateCompanionBuilder,
      $$SnapshotsTableUpdateCompanionBuilder,
      (Snapshot, $$SnapshotsTableReferences),
      Snapshot,
      PrefetchHooks Function({
        bool observationsRefs,
        bool parsedEventsRefs,
        bool parseFailuresRefs,
        bool snapshotParsesRefs,
      })
    >;
typedef $$ObservationsTableCreateCompanionBuilder =
    ObservationsCompanion Function({
      Value<int> id,
      required int snapshotId,
      required int statusCode,
      required DateTime fetchedAt,
    });
typedef $$ObservationsTableUpdateCompanionBuilder =
    ObservationsCompanion Function({
      Value<int> id,
      Value<int> snapshotId,
      Value<int> statusCode,
      Value<DateTime> fetchedAt,
    });

final class $$ObservationsTableReferences
    extends BaseReferences<_$AppDatabase, $ObservationsTable, Observation> {
  $$ObservationsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $SnapshotsTable _snapshotIdTable(_$AppDatabase db) =>
      db.snapshots.createAlias('observations__snapshot_id__snapshots__id');

  $$SnapshotsTableProcessedTableManager get snapshotId {
    final $_column = $_itemColumn<int>('snapshot_id')!;

    final manager = $$SnapshotsTableTableManager(
      $_db,
      $_db.snapshots,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_snapshotIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ObservationsTableFilterComposer
    extends Composer<_$AppDatabase, $ObservationsTable> {
  $$ObservationsTableFilterComposer({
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

  ColumnFilters<int> get statusCode => $composableBuilder(
    column: $table.statusCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get fetchedAt => $composableBuilder(
    column: $table.fetchedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$SnapshotsTableFilterComposer get snapshotId {
    final $$SnapshotsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.snapshotId,
      referencedTable: $db.snapshots,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SnapshotsTableFilterComposer(
            $db: $db,
            $table: $db.snapshots,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ObservationsTableOrderingComposer
    extends Composer<_$AppDatabase, $ObservationsTable> {
  $$ObservationsTableOrderingComposer({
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

  ColumnOrderings<int> get statusCode => $composableBuilder(
    column: $table.statusCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get fetchedAt => $composableBuilder(
    column: $table.fetchedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$SnapshotsTableOrderingComposer get snapshotId {
    final $$SnapshotsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.snapshotId,
      referencedTable: $db.snapshots,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SnapshotsTableOrderingComposer(
            $db: $db,
            $table: $db.snapshots,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ObservationsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ObservationsTable> {
  $$ObservationsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get statusCode => $composableBuilder(
    column: $table.statusCode,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => column);

  $$SnapshotsTableAnnotationComposer get snapshotId {
    final $$SnapshotsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.snapshotId,
      referencedTable: $db.snapshots,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SnapshotsTableAnnotationComposer(
            $db: $db,
            $table: $db.snapshots,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ObservationsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ObservationsTable,
          Observation,
          $$ObservationsTableFilterComposer,
          $$ObservationsTableOrderingComposer,
          $$ObservationsTableAnnotationComposer,
          $$ObservationsTableCreateCompanionBuilder,
          $$ObservationsTableUpdateCompanionBuilder,
          (Observation, $$ObservationsTableReferences),
          Observation,
          PrefetchHooks Function({bool snapshotId})
        > {
  $$ObservationsTableTableManager(_$AppDatabase db, $ObservationsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ObservationsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ObservationsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ObservationsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> snapshotId = const Value.absent(),
                Value<int> statusCode = const Value.absent(),
                Value<DateTime> fetchedAt = const Value.absent(),
              }) => ObservationsCompanion(
                id: id,
                snapshotId: snapshotId,
                statusCode: statusCode,
                fetchedAt: fetchedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int snapshotId,
                required int statusCode,
                required DateTime fetchedAt,
              }) => ObservationsCompanion.insert(
                id: id,
                snapshotId: snapshotId,
                statusCode: statusCode,
                fetchedAt: fetchedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$ObservationsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({snapshotId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (snapshotId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.snapshotId,
                                referencedTable: $$ObservationsTableReferences
                                    ._snapshotIdTable(db),
                                referencedColumn: $$ObservationsTableReferences
                                    ._snapshotIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ObservationsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ObservationsTable,
      Observation,
      $$ObservationsTableFilterComposer,
      $$ObservationsTableOrderingComposer,
      $$ObservationsTableAnnotationComposer,
      $$ObservationsTableCreateCompanionBuilder,
      $$ObservationsTableUpdateCompanionBuilder,
      (Observation, $$ObservationsTableReferences),
      Observation,
      PrefetchHooks Function({bool snapshotId})
    >;
typedef $$TopicStatesTableCreateCompanionBuilder =
    TopicStatesCompanion Function({
      Value<int> topicId,
      required int lastTouched,
      required DateTime lastSyncedAt,
    });
typedef $$TopicStatesTableUpdateCompanionBuilder =
    TopicStatesCompanion Function({
      Value<int> topicId,
      Value<int> lastTouched,
      Value<DateTime> lastSyncedAt,
    });

class $$TopicStatesTableFilterComposer
    extends Composer<_$AppDatabase, $TopicStatesTable> {
  $$TopicStatesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get topicId => $composableBuilder(
    column: $table.topicId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastTouched => $composableBuilder(
    column: $table.lastTouched,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastSyncedAt => $composableBuilder(
    column: $table.lastSyncedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TopicStatesTableOrderingComposer
    extends Composer<_$AppDatabase, $TopicStatesTable> {
  $$TopicStatesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get topicId => $composableBuilder(
    column: $table.topicId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastTouched => $composableBuilder(
    column: $table.lastTouched,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastSyncedAt => $composableBuilder(
    column: $table.lastSyncedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TopicStatesTableAnnotationComposer
    extends Composer<_$AppDatabase, $TopicStatesTable> {
  $$TopicStatesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get topicId =>
      $composableBuilder(column: $table.topicId, builder: (column) => column);

  GeneratedColumn<int> get lastTouched => $composableBuilder(
    column: $table.lastTouched,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastSyncedAt => $composableBuilder(
    column: $table.lastSyncedAt,
    builder: (column) => column,
  );
}

class $$TopicStatesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TopicStatesTable,
          TopicState,
          $$TopicStatesTableFilterComposer,
          $$TopicStatesTableOrderingComposer,
          $$TopicStatesTableAnnotationComposer,
          $$TopicStatesTableCreateCompanionBuilder,
          $$TopicStatesTableUpdateCompanionBuilder,
          (
            TopicState,
            BaseReferences<_$AppDatabase, $TopicStatesTable, TopicState>,
          ),
          TopicState,
          PrefetchHooks Function()
        > {
  $$TopicStatesTableTableManager(_$AppDatabase db, $TopicStatesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TopicStatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TopicStatesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TopicStatesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> topicId = const Value.absent(),
                Value<int> lastTouched = const Value.absent(),
                Value<DateTime> lastSyncedAt = const Value.absent(),
              }) => TopicStatesCompanion(
                topicId: topicId,
                lastTouched: lastTouched,
                lastSyncedAt: lastSyncedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> topicId = const Value.absent(),
                required int lastTouched,
                required DateTime lastSyncedAt,
              }) => TopicStatesCompanion.insert(
                topicId: topicId,
                lastTouched: lastTouched,
                lastSyncedAt: lastSyncedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TopicStatesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TopicStatesTable,
      TopicState,
      $$TopicStatesTableFilterComposer,
      $$TopicStatesTableOrderingComposer,
      $$TopicStatesTableAnnotationComposer,
      $$TopicStatesTableCreateCompanionBuilder,
      $$TopicStatesTableUpdateCompanionBuilder,
      (
        TopicState,
        BaseReferences<_$AppDatabase, $TopicStatesTable, TopicState>,
      ),
      TopicState,
      PrefetchHooks Function()
    >;
typedef $$ParsedEventsTableCreateCompanionBuilder =
    ParsedEventsCompanion Function({
      Value<int> id,
      required int snapshotId,
      required int parserVersion,
      required String type,
      Value<DateTime?> occurredAt,
      Value<int?> subjectId,
      required String payload,
    });
typedef $$ParsedEventsTableUpdateCompanionBuilder =
    ParsedEventsCompanion Function({
      Value<int> id,
      Value<int> snapshotId,
      Value<int> parserVersion,
      Value<String> type,
      Value<DateTime?> occurredAt,
      Value<int?> subjectId,
      Value<String> payload,
    });

final class $$ParsedEventsTableReferences
    extends BaseReferences<_$AppDatabase, $ParsedEventsTable, ParsedEventRow> {
  $$ParsedEventsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $SnapshotsTable _snapshotIdTable(_$AppDatabase db) =>
      db.snapshots.createAlias('parsed_events__snapshot_id__snapshots__id');

  $$SnapshotsTableProcessedTableManager get snapshotId {
    final $_column = $_itemColumn<int>('snapshot_id')!;

    final manager = $$SnapshotsTableTableManager(
      $_db,
      $_db.snapshots,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_snapshotIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ParsedEventsTableFilterComposer
    extends Composer<_$AppDatabase, $ParsedEventsTable> {
  $$ParsedEventsTableFilterComposer({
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

  ColumnFilters<int> get parserVersion => $composableBuilder(
    column: $table.parserVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get subjectId => $composableBuilder(
    column: $table.subjectId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  $$SnapshotsTableFilterComposer get snapshotId {
    final $$SnapshotsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.snapshotId,
      referencedTable: $db.snapshots,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SnapshotsTableFilterComposer(
            $db: $db,
            $table: $db.snapshots,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ParsedEventsTableOrderingComposer
    extends Composer<_$AppDatabase, $ParsedEventsTable> {
  $$ParsedEventsTableOrderingComposer({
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

  ColumnOrderings<int> get parserVersion => $composableBuilder(
    column: $table.parserVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get subjectId => $composableBuilder(
    column: $table.subjectId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  $$SnapshotsTableOrderingComposer get snapshotId {
    final $$SnapshotsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.snapshotId,
      referencedTable: $db.snapshots,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SnapshotsTableOrderingComposer(
            $db: $db,
            $table: $db.snapshots,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ParsedEventsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ParsedEventsTable> {
  $$ParsedEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get parserVersion => $composableBuilder(
    column: $table.parserVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<DateTime> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get subjectId =>
      $composableBuilder(column: $table.subjectId, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  $$SnapshotsTableAnnotationComposer get snapshotId {
    final $$SnapshotsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.snapshotId,
      referencedTable: $db.snapshots,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SnapshotsTableAnnotationComposer(
            $db: $db,
            $table: $db.snapshots,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ParsedEventsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ParsedEventsTable,
          ParsedEventRow,
          $$ParsedEventsTableFilterComposer,
          $$ParsedEventsTableOrderingComposer,
          $$ParsedEventsTableAnnotationComposer,
          $$ParsedEventsTableCreateCompanionBuilder,
          $$ParsedEventsTableUpdateCompanionBuilder,
          (ParsedEventRow, $$ParsedEventsTableReferences),
          ParsedEventRow,
          PrefetchHooks Function({bool snapshotId})
        > {
  $$ParsedEventsTableTableManager(_$AppDatabase db, $ParsedEventsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ParsedEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ParsedEventsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ParsedEventsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> snapshotId = const Value.absent(),
                Value<int> parserVersion = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<DateTime?> occurredAt = const Value.absent(),
                Value<int?> subjectId = const Value.absent(),
                Value<String> payload = const Value.absent(),
              }) => ParsedEventsCompanion(
                id: id,
                snapshotId: snapshotId,
                parserVersion: parserVersion,
                type: type,
                occurredAt: occurredAt,
                subjectId: subjectId,
                payload: payload,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int snapshotId,
                required int parserVersion,
                required String type,
                Value<DateTime?> occurredAt = const Value.absent(),
                Value<int?> subjectId = const Value.absent(),
                required String payload,
              }) => ParsedEventsCompanion.insert(
                id: id,
                snapshotId: snapshotId,
                parserVersion: parserVersion,
                type: type,
                occurredAt: occurredAt,
                subjectId: subjectId,
                payload: payload,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$ParsedEventsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({snapshotId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (snapshotId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.snapshotId,
                                referencedTable: $$ParsedEventsTableReferences
                                    ._snapshotIdTable(db),
                                referencedColumn: $$ParsedEventsTableReferences
                                    ._snapshotIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ParsedEventsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ParsedEventsTable,
      ParsedEventRow,
      $$ParsedEventsTableFilterComposer,
      $$ParsedEventsTableOrderingComposer,
      $$ParsedEventsTableAnnotationComposer,
      $$ParsedEventsTableCreateCompanionBuilder,
      $$ParsedEventsTableUpdateCompanionBuilder,
      (ParsedEventRow, $$ParsedEventsTableReferences),
      ParsedEventRow,
      PrefetchHooks Function({bool snapshotId})
    >;
typedef $$ParseFailuresTableCreateCompanionBuilder =
    ParseFailuresCompanion Function({
      Value<int> id,
      required int snapshotId,
      required int parserVersion,
      required String endpoint,
      required String path,
      required String reason,
    });
typedef $$ParseFailuresTableUpdateCompanionBuilder =
    ParseFailuresCompanion Function({
      Value<int> id,
      Value<int> snapshotId,
      Value<int> parserVersion,
      Value<String> endpoint,
      Value<String> path,
      Value<String> reason,
    });

final class $$ParseFailuresTableReferences
    extends
        BaseReferences<_$AppDatabase, $ParseFailuresTable, StoredParseFailure> {
  $$ParseFailuresTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $SnapshotsTable _snapshotIdTable(_$AppDatabase db) =>
      db.snapshots.createAlias('parse_failures__snapshot_id__snapshots__id');

  $$SnapshotsTableProcessedTableManager get snapshotId {
    final $_column = $_itemColumn<int>('snapshot_id')!;

    final manager = $$SnapshotsTableTableManager(
      $_db,
      $_db.snapshots,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_snapshotIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ParseFailuresTableFilterComposer
    extends Composer<_$AppDatabase, $ParseFailuresTable> {
  $$ParseFailuresTableFilterComposer({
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

  ColumnFilters<int> get parserVersion => $composableBuilder(
    column: $table.parserVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get endpoint => $composableBuilder(
    column: $table.endpoint,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnFilters(column),
  );

  $$SnapshotsTableFilterComposer get snapshotId {
    final $$SnapshotsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.snapshotId,
      referencedTable: $db.snapshots,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SnapshotsTableFilterComposer(
            $db: $db,
            $table: $db.snapshots,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ParseFailuresTableOrderingComposer
    extends Composer<_$AppDatabase, $ParseFailuresTable> {
  $$ParseFailuresTableOrderingComposer({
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

  ColumnOrderings<int> get parserVersion => $composableBuilder(
    column: $table.parserVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get endpoint => $composableBuilder(
    column: $table.endpoint,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnOrderings(column),
  );

  $$SnapshotsTableOrderingComposer get snapshotId {
    final $$SnapshotsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.snapshotId,
      referencedTable: $db.snapshots,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SnapshotsTableOrderingComposer(
            $db: $db,
            $table: $db.snapshots,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ParseFailuresTableAnnotationComposer
    extends Composer<_$AppDatabase, $ParseFailuresTable> {
  $$ParseFailuresTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get parserVersion => $composableBuilder(
    column: $table.parserVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get endpoint =>
      $composableBuilder(column: $table.endpoint, builder: (column) => column);

  GeneratedColumn<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => column);

  GeneratedColumn<String> get reason =>
      $composableBuilder(column: $table.reason, builder: (column) => column);

  $$SnapshotsTableAnnotationComposer get snapshotId {
    final $$SnapshotsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.snapshotId,
      referencedTable: $db.snapshots,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SnapshotsTableAnnotationComposer(
            $db: $db,
            $table: $db.snapshots,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ParseFailuresTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ParseFailuresTable,
          StoredParseFailure,
          $$ParseFailuresTableFilterComposer,
          $$ParseFailuresTableOrderingComposer,
          $$ParseFailuresTableAnnotationComposer,
          $$ParseFailuresTableCreateCompanionBuilder,
          $$ParseFailuresTableUpdateCompanionBuilder,
          (StoredParseFailure, $$ParseFailuresTableReferences),
          StoredParseFailure,
          PrefetchHooks Function({bool snapshotId})
        > {
  $$ParseFailuresTableTableManager(_$AppDatabase db, $ParseFailuresTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ParseFailuresTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ParseFailuresTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ParseFailuresTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> snapshotId = const Value.absent(),
                Value<int> parserVersion = const Value.absent(),
                Value<String> endpoint = const Value.absent(),
                Value<String> path = const Value.absent(),
                Value<String> reason = const Value.absent(),
              }) => ParseFailuresCompanion(
                id: id,
                snapshotId: snapshotId,
                parserVersion: parserVersion,
                endpoint: endpoint,
                path: path,
                reason: reason,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int snapshotId,
                required int parserVersion,
                required String endpoint,
                required String path,
                required String reason,
              }) => ParseFailuresCompanion.insert(
                id: id,
                snapshotId: snapshotId,
                parserVersion: parserVersion,
                endpoint: endpoint,
                path: path,
                reason: reason,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$ParseFailuresTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({snapshotId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (snapshotId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.snapshotId,
                                referencedTable: $$ParseFailuresTableReferences
                                    ._snapshotIdTable(db),
                                referencedColumn: $$ParseFailuresTableReferences
                                    ._snapshotIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ParseFailuresTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ParseFailuresTable,
      StoredParseFailure,
      $$ParseFailuresTableFilterComposer,
      $$ParseFailuresTableOrderingComposer,
      $$ParseFailuresTableAnnotationComposer,
      $$ParseFailuresTableCreateCompanionBuilder,
      $$ParseFailuresTableUpdateCompanionBuilder,
      (StoredParseFailure, $$ParseFailuresTableReferences),
      StoredParseFailure,
      PrefetchHooks Function({bool snapshotId})
    >;
typedef $$SnapshotParsesTableCreateCompanionBuilder =
    SnapshotParsesCompanion Function({
      required int snapshotId,
      required int parserVersion,
      required DateTime parsedAt,
      required int eventCount,
      required int failureCount,
      Value<int> rowid,
    });
typedef $$SnapshotParsesTableUpdateCompanionBuilder =
    SnapshotParsesCompanion Function({
      Value<int> snapshotId,
      Value<int> parserVersion,
      Value<DateTime> parsedAt,
      Value<int> eventCount,
      Value<int> failureCount,
      Value<int> rowid,
    });

final class $$SnapshotParsesTableReferences
    extends BaseReferences<_$AppDatabase, $SnapshotParsesTable, SnapshotParse> {
  $$SnapshotParsesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $SnapshotsTable _snapshotIdTable(_$AppDatabase db) =>
      db.snapshots.createAlias('snapshot_parses__snapshot_id__snapshots__id');

  $$SnapshotsTableProcessedTableManager get snapshotId {
    final $_column = $_itemColumn<int>('snapshot_id')!;

    final manager = $$SnapshotsTableTableManager(
      $_db,
      $_db.snapshots,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_snapshotIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$SnapshotParsesTableFilterComposer
    extends Composer<_$AppDatabase, $SnapshotParsesTable> {
  $$SnapshotParsesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get parserVersion => $composableBuilder(
    column: $table.parserVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get parsedAt => $composableBuilder(
    column: $table.parsedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get eventCount => $composableBuilder(
    column: $table.eventCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get failureCount => $composableBuilder(
    column: $table.failureCount,
    builder: (column) => ColumnFilters(column),
  );

  $$SnapshotsTableFilterComposer get snapshotId {
    final $$SnapshotsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.snapshotId,
      referencedTable: $db.snapshots,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SnapshotsTableFilterComposer(
            $db: $db,
            $table: $db.snapshots,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SnapshotParsesTableOrderingComposer
    extends Composer<_$AppDatabase, $SnapshotParsesTable> {
  $$SnapshotParsesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get parserVersion => $composableBuilder(
    column: $table.parserVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get parsedAt => $composableBuilder(
    column: $table.parsedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get eventCount => $composableBuilder(
    column: $table.eventCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get failureCount => $composableBuilder(
    column: $table.failureCount,
    builder: (column) => ColumnOrderings(column),
  );

  $$SnapshotsTableOrderingComposer get snapshotId {
    final $$SnapshotsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.snapshotId,
      referencedTable: $db.snapshots,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SnapshotsTableOrderingComposer(
            $db: $db,
            $table: $db.snapshots,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SnapshotParsesTableAnnotationComposer
    extends Composer<_$AppDatabase, $SnapshotParsesTable> {
  $$SnapshotParsesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get parserVersion => $composableBuilder(
    column: $table.parserVersion,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get parsedAt =>
      $composableBuilder(column: $table.parsedAt, builder: (column) => column);

  GeneratedColumn<int> get eventCount => $composableBuilder(
    column: $table.eventCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get failureCount => $composableBuilder(
    column: $table.failureCount,
    builder: (column) => column,
  );

  $$SnapshotsTableAnnotationComposer get snapshotId {
    final $$SnapshotsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.snapshotId,
      referencedTable: $db.snapshots,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SnapshotsTableAnnotationComposer(
            $db: $db,
            $table: $db.snapshots,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SnapshotParsesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SnapshotParsesTable,
          SnapshotParse,
          $$SnapshotParsesTableFilterComposer,
          $$SnapshotParsesTableOrderingComposer,
          $$SnapshotParsesTableAnnotationComposer,
          $$SnapshotParsesTableCreateCompanionBuilder,
          $$SnapshotParsesTableUpdateCompanionBuilder,
          (SnapshotParse, $$SnapshotParsesTableReferences),
          SnapshotParse,
          PrefetchHooks Function({bool snapshotId})
        > {
  $$SnapshotParsesTableTableManager(
    _$AppDatabase db,
    $SnapshotParsesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SnapshotParsesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SnapshotParsesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SnapshotParsesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> snapshotId = const Value.absent(),
                Value<int> parserVersion = const Value.absent(),
                Value<DateTime> parsedAt = const Value.absent(),
                Value<int> eventCount = const Value.absent(),
                Value<int> failureCount = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SnapshotParsesCompanion(
                snapshotId: snapshotId,
                parserVersion: parserVersion,
                parsedAt: parsedAt,
                eventCount: eventCount,
                failureCount: failureCount,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int snapshotId,
                required int parserVersion,
                required DateTime parsedAt,
                required int eventCount,
                required int failureCount,
                Value<int> rowid = const Value.absent(),
              }) => SnapshotParsesCompanion.insert(
                snapshotId: snapshotId,
                parserVersion: parserVersion,
                parsedAt: parsedAt,
                eventCount: eventCount,
                failureCount: failureCount,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$SnapshotParsesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({snapshotId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (snapshotId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.snapshotId,
                                referencedTable: $$SnapshotParsesTableReferences
                                    ._snapshotIdTable(db),
                                referencedColumn:
                                    $$SnapshotParsesTableReferences
                                        ._snapshotIdTable(db)
                                        .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$SnapshotParsesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SnapshotParsesTable,
      SnapshotParse,
      $$SnapshotParsesTableFilterComposer,
      $$SnapshotParsesTableOrderingComposer,
      $$SnapshotParsesTableAnnotationComposer,
      $$SnapshotParsesTableCreateCompanionBuilder,
      $$SnapshotParsesTableUpdateCompanionBuilder,
      (SnapshotParse, $$SnapshotParsesTableReferences),
      SnapshotParse,
      PrefetchHooks Function({bool snapshotId})
    >;
typedef $$PreferencesTableCreateCompanionBuilder =
    PreferencesCompanion Function({
      Value<int> id,
      Value<int?> practiceDaysPerWeek,
      Value<String?> languageTag,
      Value<String?> nestwatchAuthority,
      Value<String?> nestwatchFingerprint,
      Value<int?> earnQuestions,
      Value<int?> earnMinutes,
      Value<String?> earnGrantedOn,
      Value<String?> lastSync,
    });
typedef $$PreferencesTableUpdateCompanionBuilder =
    PreferencesCompanion Function({
      Value<int> id,
      Value<int?> practiceDaysPerWeek,
      Value<String?> languageTag,
      Value<String?> nestwatchAuthority,
      Value<String?> nestwatchFingerprint,
      Value<int?> earnQuestions,
      Value<int?> earnMinutes,
      Value<String?> earnGrantedOn,
      Value<String?> lastSync,
    });

class $$PreferencesTableFilterComposer
    extends Composer<_$AppDatabase, $PreferencesTable> {
  $$PreferencesTableFilterComposer({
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

  ColumnFilters<int> get practiceDaysPerWeek => $composableBuilder(
    column: $table.practiceDaysPerWeek,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get languageTag => $composableBuilder(
    column: $table.languageTag,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nestwatchAuthority => $composableBuilder(
    column: $table.nestwatchAuthority,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nestwatchFingerprint => $composableBuilder(
    column: $table.nestwatchFingerprint,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get earnQuestions => $composableBuilder(
    column: $table.earnQuestions,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get earnMinutes => $composableBuilder(
    column: $table.earnMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get earnGrantedOn => $composableBuilder(
    column: $table.earnGrantedOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastSync => $composableBuilder(
    column: $table.lastSync,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PreferencesTableOrderingComposer
    extends Composer<_$AppDatabase, $PreferencesTable> {
  $$PreferencesTableOrderingComposer({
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

  ColumnOrderings<int> get practiceDaysPerWeek => $composableBuilder(
    column: $table.practiceDaysPerWeek,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get languageTag => $composableBuilder(
    column: $table.languageTag,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nestwatchAuthority => $composableBuilder(
    column: $table.nestwatchAuthority,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nestwatchFingerprint => $composableBuilder(
    column: $table.nestwatchFingerprint,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get earnQuestions => $composableBuilder(
    column: $table.earnQuestions,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get earnMinutes => $composableBuilder(
    column: $table.earnMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get earnGrantedOn => $composableBuilder(
    column: $table.earnGrantedOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSync => $composableBuilder(
    column: $table.lastSync,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PreferencesTableAnnotationComposer
    extends Composer<_$AppDatabase, $PreferencesTable> {
  $$PreferencesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get practiceDaysPerWeek => $composableBuilder(
    column: $table.practiceDaysPerWeek,
    builder: (column) => column,
  );

  GeneratedColumn<String> get languageTag => $composableBuilder(
    column: $table.languageTag,
    builder: (column) => column,
  );

  GeneratedColumn<String> get nestwatchAuthority => $composableBuilder(
    column: $table.nestwatchAuthority,
    builder: (column) => column,
  );

  GeneratedColumn<String> get nestwatchFingerprint => $composableBuilder(
    column: $table.nestwatchFingerprint,
    builder: (column) => column,
  );

  GeneratedColumn<int> get earnQuestions => $composableBuilder(
    column: $table.earnQuestions,
    builder: (column) => column,
  );

  GeneratedColumn<int> get earnMinutes => $composableBuilder(
    column: $table.earnMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<String> get earnGrantedOn => $composableBuilder(
    column: $table.earnGrantedOn,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastSync =>
      $composableBuilder(column: $table.lastSync, builder: (column) => column);
}

class $$PreferencesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PreferencesTable,
          Preference,
          $$PreferencesTableFilterComposer,
          $$PreferencesTableOrderingComposer,
          $$PreferencesTableAnnotationComposer,
          $$PreferencesTableCreateCompanionBuilder,
          $$PreferencesTableUpdateCompanionBuilder,
          (
            Preference,
            BaseReferences<_$AppDatabase, $PreferencesTable, Preference>,
          ),
          Preference,
          PrefetchHooks Function()
        > {
  $$PreferencesTableTableManager(_$AppDatabase db, $PreferencesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PreferencesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PreferencesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PreferencesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> practiceDaysPerWeek = const Value.absent(),
                Value<String?> languageTag = const Value.absent(),
                Value<String?> nestwatchAuthority = const Value.absent(),
                Value<String?> nestwatchFingerprint = const Value.absent(),
                Value<int?> earnQuestions = const Value.absent(),
                Value<int?> earnMinutes = const Value.absent(),
                Value<String?> earnGrantedOn = const Value.absent(),
                Value<String?> lastSync = const Value.absent(),
              }) => PreferencesCompanion(
                id: id,
                practiceDaysPerWeek: practiceDaysPerWeek,
                languageTag: languageTag,
                nestwatchAuthority: nestwatchAuthority,
                nestwatchFingerprint: nestwatchFingerprint,
                earnQuestions: earnQuestions,
                earnMinutes: earnMinutes,
                earnGrantedOn: earnGrantedOn,
                lastSync: lastSync,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> practiceDaysPerWeek = const Value.absent(),
                Value<String?> languageTag = const Value.absent(),
                Value<String?> nestwatchAuthority = const Value.absent(),
                Value<String?> nestwatchFingerprint = const Value.absent(),
                Value<int?> earnQuestions = const Value.absent(),
                Value<int?> earnMinutes = const Value.absent(),
                Value<String?> earnGrantedOn = const Value.absent(),
                Value<String?> lastSync = const Value.absent(),
              }) => PreferencesCompanion.insert(
                id: id,
                practiceDaysPerWeek: practiceDaysPerWeek,
                languageTag: languageTag,
                nestwatchAuthority: nestwatchAuthority,
                nestwatchFingerprint: nestwatchFingerprint,
                earnQuestions: earnQuestions,
                earnMinutes: earnMinutes,
                earnGrantedOn: earnGrantedOn,
                lastSync: lastSync,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PreferencesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PreferencesTable,
      Preference,
      $$PreferencesTableFilterComposer,
      $$PreferencesTableOrderingComposer,
      $$PreferencesTableAnnotationComposer,
      $$PreferencesTableCreateCompanionBuilder,
      $$PreferencesTableUpdateCompanionBuilder,
      (
        Preference,
        BaseReferences<_$AppDatabase, $PreferencesTable, Preference>,
      ),
      Preference,
      PrefetchHooks Function()
    >;
typedef $$TestDatesTableCreateCompanionBuilder =
    TestDatesCompanion Function({Value<int> chapterId, required String day});
typedef $$TestDatesTableUpdateCompanionBuilder =
    TestDatesCompanion Function({Value<int> chapterId, Value<String> day});

class $$TestDatesTableFilterComposer
    extends Composer<_$AppDatabase, $TestDatesTable> {
  $$TestDatesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get chapterId => $composableBuilder(
    column: $table.chapterId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TestDatesTableOrderingComposer
    extends Composer<_$AppDatabase, $TestDatesTable> {
  $$TestDatesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get chapterId => $composableBuilder(
    column: $table.chapterId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TestDatesTableAnnotationComposer
    extends Composer<_$AppDatabase, $TestDatesTable> {
  $$TestDatesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get chapterId =>
      $composableBuilder(column: $table.chapterId, builder: (column) => column);

  GeneratedColumn<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => column);
}

class $$TestDatesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TestDatesTable,
          TestDate,
          $$TestDatesTableFilterComposer,
          $$TestDatesTableOrderingComposer,
          $$TestDatesTableAnnotationComposer,
          $$TestDatesTableCreateCompanionBuilder,
          $$TestDatesTableUpdateCompanionBuilder,
          (TestDate, BaseReferences<_$AppDatabase, $TestDatesTable, TestDate>),
          TestDate,
          PrefetchHooks Function()
        > {
  $$TestDatesTableTableManager(_$AppDatabase db, $TestDatesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TestDatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TestDatesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TestDatesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> chapterId = const Value.absent(),
                Value<String> day = const Value.absent(),
              }) => TestDatesCompanion(chapterId: chapterId, day: day),
          createCompanionCallback:
              ({
                Value<int> chapterId = const Value.absent(),
                required String day,
              }) => TestDatesCompanion.insert(chapterId: chapterId, day: day),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TestDatesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TestDatesTable,
      TestDate,
      $$TestDatesTableFilterComposer,
      $$TestDatesTableOrderingComposer,
      $$TestDatesTableAnnotationComposer,
      $$TestDatesTableCreateCompanionBuilder,
      $$TestDatesTableUpdateCompanionBuilder,
      (TestDate, BaseReferences<_$AppDatabase, $TestDatesTable, TestDate>),
      TestDate,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$SnapshotsTableTableManager get snapshots =>
      $$SnapshotsTableTableManager(_db, _db.snapshots);
  $$ObservationsTableTableManager get observations =>
      $$ObservationsTableTableManager(_db, _db.observations);
  $$TopicStatesTableTableManager get topicStates =>
      $$TopicStatesTableTableManager(_db, _db.topicStates);
  $$ParsedEventsTableTableManager get parsedEvents =>
      $$ParsedEventsTableTableManager(_db, _db.parsedEvents);
  $$ParseFailuresTableTableManager get parseFailures =>
      $$ParseFailuresTableTableManager(_db, _db.parseFailures);
  $$SnapshotParsesTableTableManager get snapshotParses =>
      $$SnapshotParsesTableTableManager(_db, _db.snapshotParses);
  $$PreferencesTableTableManager get preferences =>
      $$PreferencesTableTableManager(_db, _db.preferences);
  $$TestDatesTableTableManager get testDates =>
      $$TestDatesTableTableManager(_db, _db.testDates);
}
