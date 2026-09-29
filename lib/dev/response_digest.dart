import 'dart:convert';

/// Summarises a JSON response so the debug shell can answer two questions
/// without a human reading the whole body: what shape is this, and does it
/// carry dates?
///
/// The second question is the one blocking Phase 2. If practice results come
/// back already stamped with a date, the app can derive daily/weekly history
/// from the API alone and needs no server; if they only ever describe current
/// state, history has to be accumulated locally over time.
///
/// This deliberately reports keys and date values only. Vocabulary content and
/// personal fields stay out of the digest — they are not what we are asking.
class ResponseDigest {
  /// Keys whose *name* suggests a timestamp.
  static final RegExp _dateKey = RegExp(
    r'date|time|_at$|_on$|timestamp|deadline|due|expire|streak|last_|first_',
    caseSensitive: false,
  );

  /// Values that actually look like a date, so a key called `update_time`
  /// holding a boolean is not reported as history.
  static final RegExp _isoish = RegExp(r'^\d{4}-\d{2}-\d{2}');

  /// Keys whose *name* suggests an amount of time rather than a moment.
  ///
  /// Added 2026-09-27 for the question the date pass cannot answer: StudyGo
  /// shows study time per lesson and chapter, so some response carries it,
  /// and a field like `study_time_in_seconds: 2430` has a name [_dateKey]
  /// matches and a value that is not a date — so it was scanned and dropped.
  static final RegExp _durationKey = RegExp(
    r'second|minute|hour|duration|elapsed|spent|study_?time|learn(ing)?_?time|total_?time',
    caseSensitive: false,
  );

  /// Whether a field's own name says it is a forecast rather than a record.
  ///
  /// StudyGo sends planning estimates — the same for every student — beside
  /// whatever it measures. The digest does not judge a field; it repeats what
  /// the name admits, because "is this time he actually spent?" is exactly
  /// what a reader pastes it to ask.
  static bool isNamedAsEstimate(String path) => _estimateKey.hasMatch(path);

  static final RegExp _estimateKey =
      RegExp(r'estimate|remaining', caseSensitive: false);

  /// The date-carrying paths in [body], keyed by path, or null when the body
  /// is not JSON at all.
  ///
  /// Extracted from [of] so that a caller wanting the *count* — the endpoint
  /// sweep, which prints one line per endpoint rather than a paragraph — does
  /// not have to read it back out of a rendered string. One scan, one answer,
  /// and no second implementation of "does this look like a date".
  static Map<String, List<String>>? dateFields(String body) {
    final decoded = _decode(body);
    return decoded == null ? null : _fields(decoded.root, _isDate);
  }

  /// The paths in [body] holding an amount of time, or null when the body is
  /// not JSON — the same contract as [dateFields], for durations.
  ///
  /// A number under a duration-named key, and nothing else: a `null`
  /// estimate or a prose `"duration": "long"` is not an amount. Estimates are
  /// kept and left for [isNamedAsEstimate] to label, since a response
  /// holding only estimates is itself the answer "StudyGo does not send what
  /// he spent here".
  static Map<String, List<String>>? durationFields(String body) {
    final decoded = _decode(body);
    return decoded == null ? null : _fields(decoded.root, _isDuration);
  }

  static bool _isDate(String key, Object? value) =>
      _dateKey.hasMatch(key) && _looksTemporal(value);

  static bool _isDuration(String key, Object? value) =>
      _durationKey.hasMatch(key) && value is num;

  /// [body] decoded, or null when it is not JSON — a record, so a body that
  /// is JSON's own `null` is still told apart from one that is not JSON.
  static ({Object? root})? _decode(String body) {
    try {
      return (root: jsonDecode(body));
    } on FormatException {
      return null;
    }
  }

  /// How many samples one path keeps before it stops learning anything.
  static const int maxSamplesPerPath = 1000;

  /// The distinct calendar days any dated field in [body] mentions, sorted.
  ///
  /// **The number that decides whether an endpoint is worth an afternoon**, and
  /// the one [dateFields] could not answer. "Three dated fields" is true of a
  /// response holding a year of practice and of one holding a single
  /// `generated_at`; "47 days, 2026-02-11 to 2026-09-01" is true of only the
  /// first.
  ///
  /// Days rather than instants, because the question is coverage — the streak
  /// gap is measured in days StudyGo counted and this app did not see, so a
  /// hundred timestamps within one afternoon is one day of history and should
  /// read as one. This is the standard shape of a profile over a temporal
  /// column: cardinality and range, not a sample.
  ///
  /// Still dates and nothing else, so a sweep remains safe to paste anywhere.
  /// An epoch integer is converted; anything else is taken as its leading
  /// `yyyy-mm-dd`, which is what [_isoish] already matched to admit it.
  static List<String> datedDays(String body) {
    final fields = dateFields(body);
    if (fields == null) return const [];
    final days = <String>{};
    for (final samples in fields.values) {
      for (final sample in samples) {
        final day = _dayOf(sample);
        if (day != null) days.add(day);
      }
    }
    return days.toList()..sort();
  }

  /// `yyyy-mm-dd` for one sampled value, or null when it is neither shape.
  static String? _dayOf(String sample) {
    final epoch = int.tryParse(sample);
    if (epoch != null) {
      // Seconds or milliseconds, matching what [_looksTemporal] admits.
      final ms = epoch > 100000000000 ? epoch : epoch * 1000;
      final at = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
      return '${at.year.toString().padLeft(4, '0')}-'
          '${at.month.toString().padLeft(2, '0')}-'
          '${at.day.toString().padLeft(2, '0')}';
    }
    final match = _isoish.firstMatch(sample);
    return match?.group(0);
  }

  /// The top-level shape of [body], or null when it is not JSON.
  static String? shapeOf(String body) {
    try {
      return _sketch(jsonDecode(body), 0);
    } on FormatException {
      return null;
    }
  }

  /// Renders [body] as a digest, or explains why it could not.
  static String of(String body) {
    final decoded = _decode(body);
    if (decoded == null) return 'not JSON (${body.length} bytes)';
    final root = decoded.root;

    final buffer = StringBuffer('shape: ${_sketch(root, 0)}');
    _section(buffer, 'DATE FIELDS', _fields(root, _isDate));
    _section(buffer, 'DURATION FIELDS', _fields(root, _isDuration),
        note: (path) =>
            isNamedAsEstimate(path) ? '  (named as an estimate)' : '');
    return buffer.toString();
  }

  /// One section of [of]: a heading, then each path with up to three of its
  /// distinct values.
  static void _section(
    StringBuffer buffer,
    String heading,
    Map<String, List<String>> fields, {
    String Function(String path)? note,
  }) {
    buffer.write(fields.isEmpty
        ? '\n$heading: none found'
        : '\n$heading (${fields.length}):');
    fields.forEach((path, samples) {
      final unique = samples.toSet().toList();
      buffer.write('\n  $path = ${unique.take(3).join(', ')}'
          '${unique.length > 3 ? ' … ${unique.length} distinct' : ''}'
          '${note?.call(path) ?? ''}');
    });
  }

  /// Every value in [root] that [keep] admits, by path.
  static Map<String, List<String>> _fields(
    Object? root,
    bool Function(String key, Object? value) keep,
  ) {
    final out = <String, List<String>>{};
    _scan(root, '', out, keep);
    return out;
  }

  /// Collects every value [keep] admits, by path. One walk for both passes,
  /// so the bounds and the list handling below are decided once.
  static void _scan(
    Object? node,
    String path,
    Map<String, List<String>> out,
    bool Function(String key, Object? value) keep,
  ) {
    if (node is Map) {
      node.forEach((key, value) {
        final here = path.isEmpty ? '$key' : '$path.$key';
        if (keep('$key', value)) {
          // Bounded per *path* instead of per list. A cap is still wanted — a
          // pathological body should not be able to hold the digest's memory
          // hostage — but this one costs no signal: [datedDays] needs distinct
          // days, and a thousand samples from one field is far past the point
          // where another changes the answer.
          final samples = out[here] ??= [];
          if (samples.length < maxSamplesPerPath) samples.add('$value');
        }
        _scan(value, here, out, keep);
      });
    } else if (node is List) {
      // **Every element, not the first five — and the old comment said why it
      // did not matter, which was the mistake.** It read "a list of 500 words
      // would otherwise produce 500 identical key paths for no extra
      // information". They do not produce 500 paths: every element of a list
      // is scanned under the *same* path, so they collapse into one key with
      // 500 values. What the cap threw away was not paths, it was the values —
      // which is the entire signal.
      //
      // Concretely, and measured before changing it: an endpoint returning 105
      // dated practice items and an endpoint returning one `generated_at`
      // both reported `1 dated field`. The sweep's own doc calls that count
      // "the single most informative number here", and it could not tell a
      // year of history from a clock reading.
      //
      // The rendered digest stays exactly as short, because [of] already
      // truncates to three samples and a count. It is the count that becomes
      // true.
      for (final item in node) {
        _scan(item, '$path[]', out, keep);
      }
    }
  }

  static bool _looksTemporal(Object? value) {
    if (value is String) return _isoish.hasMatch(value);
    // Epoch seconds or milliseconds, roughly 2001–2100.
    if (value is int) return value > 1000000000 && value < 4000000000000;
    return false;
  }

  static String _sketch(Object? node, int depth) {
    if (depth > 2) return '…';
    if (node is Map) {
      final keys = node.keys.take(20).toList();
      final more = node.length > keys.length ? ' +${node.length - keys.length}' : '';
      return '{${keys.map((k) => '$k: ${_sketch(node[k], depth + 1)}').join(', ')}$more}';
    }
    if (node is List) {
      if (node.isEmpty) return '[]';
      return '[${node.length} × ${_sketch(node.first, depth + 1)}]';
    }
    if (node is String) return 'str';
    if (node is num) return 'num';
    if (node is bool) return 'bool';
    return 'null';
  }
}
