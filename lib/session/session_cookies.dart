/// An immutable snapshot of the cookies that constitute a StudyGo session.
///
/// Values are secret. [toString] deliberately omits them so that session
/// material cannot leak into logs or crash reports.
class SessionCookies {
  final Map<String, String> values;

  const SessionCookies(this.values);

  factory SessionCookies.empty() => const SessionCookies({});

  bool get isEmpty => values.isEmpty;

  List<String> get names => values.keys.toList();

  /// Formats as the value of an HTTP `Cookie` request header.
  String toHeaderValue() =>
      values.entries.map((e) => '${e.key}=${e.value}').join('; ');

  /// True if any of [names] is present. Used to detect that login
  /// succeeded without hardcoding a single cookie name.
  bool hasAny(List<String> names) =>
      names.any((n) => values.containsKey(n));

  Map<String, dynamic> toJson() => {'values': values};

  factory SessionCookies.fromJson(Map<String, dynamic> json) =>
      SessionCookies(Map<String, String>.from(json['values'] as Map));

  @override
  String toString() => 'SessionCookies(${values.keys.join(', ')})';
}
