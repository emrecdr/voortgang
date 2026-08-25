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

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $SnapshotsTable snapshots = $SnapshotsTable(this);
  late final $ObservationsTable observations = $ObservationsTable(this);
  late final $TopicStatesTable topicStates = $TopicStatesTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    snapshots,
    observations,
    topicStates,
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
          PrefetchHooks Function({bool observationsRefs})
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
          prefetchHooksCallback: ({observationsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (observationsRefs) db.observations],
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
                      referencedItemsForCurrentItem: (item, referencedItems) =>
                          referencedItems.where((e) => e.snapshotId == item.id),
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
      PrefetchHooks Function({bool observationsRefs})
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

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$SnapshotsTableTableManager get snapshots =>
      $$SnapshotsTableTableManager(_db, _db.snapshots);
  $$ObservationsTableTableManager get observations =>
      $$ObservationsTableTableManager(_db, _db.observations);
  $$TopicStatesTableTableManager get topicStates =>
      $$TopicStatesTableTableManager(_db, _db.topicStates);
}
