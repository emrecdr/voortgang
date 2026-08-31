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

  /// The date-carrying paths in [body], keyed by path, or null when the body
  /// is not JSON at all.
  ///
  /// Extracted from [of] so that a caller wanting the *count* — the endpoint
  /// sweep, which prints one line per endpoint rather than a paragraph — does
  /// not have to read it back out of a rendered string. One scan, one answer,
  /// and no second implementation of "does this look like a date".
  static Map<String, List<String>>? dateFields(String body) {
    final Object? root;
    try {
      root = jsonDecode(body);
    } on FormatException {
      return null;
    }
    final dates = <String, List<String>>{};
    _scan(root, '', dates);
    return dates;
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
    final Object? root;
    try {
      root = jsonDecode(body);
    } on FormatException {
      return 'not JSON (${body.length} bytes)';
    }

    final dates = dateFields(body)!;

    final buffer = StringBuffer()
      ..writeln('shape: ${_sketch(root, 0)}')
      ..write(dates.isEmpty
          ? 'DATE FIELDS: none found'
          : 'DATE FIELDS (${dates.length}):');
    dates.forEach((path, samples) {
      final unique = samples.toSet().toList();
      buffer.write('\n  $path = ${unique.take(3).join(', ')}'
          '${unique.length > 3 ? ' … ${unique.length} distinct' : ''}');
    });
    return buffer.toString();
  }

  static void _scan(Object? node, String path, Map<String, List<String>> out) {
    if (node is Map) {
      node.forEach((key, value) {
        final here = path.isEmpty ? '$key' : '$path.$key';
        if (_dateKey.hasMatch('$key') && _looksTemporal(value)) {
          (out[here] ??= []).add('$value');
        }
        _scan(value, here, out);
      });
    } else if (node is List) {
      // Only the first few elements: a list of 500 words would otherwise
      // produce 500 identical key paths for no extra information.
      for (final item in node.take(5)) {
        _scan(item, '$path[]', out);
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
