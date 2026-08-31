import 'dart:collection';

/// An immutable snapshot of the cookies that constitute a StudyGo session.
///
/// Values are secret. [toString] deliberately omits them so that session
/// material cannot leak into logs or crash reports.
///
/// "Immutable" was a claim rather than a property until 2026-08-31. The map
/// was held by reference and exposed directly, so a caller could keep its own
/// handle and change the session out from under a live client, or reach in
/// through `cookies.values` and edit it in place. Neither was reachable in
/// practice — every construction site passed a fresh literal, and the Phase 1
/// review traced them all before deferring this — but "no current caller does
/// it" is a fact about today, and this class holds credentials.
///
/// So the map is copied on the way in and unmodifiable on the way out. The
/// constructor is no longer `const`, which is the whole cost: a `const`
/// constructor cannot copy, and a `const` map argument is already deeply
/// immutable, so keeping `const` would have meant a guarantee that held only
/// for the callers who did not need it.
class SessionCookies {
  final Map<String, String> _values;

  SessionCookies(Map<String, String> values)
      : _values = Map.unmodifiable(values);

  /// The cookies, as an unmodifiable view.
  ///
  /// Unmodifiable twice over — the field is already unmodifiable — because
  /// the copy above protects this object and the view protects the caller
  /// from believing a write succeeded.
  Map<String, String> get values => UnmodifiableMapView(_values);

  factory SessionCookies.empty() => SessionCookies(const {});

  bool get isEmpty => _values.isEmpty;

  List<String> get names => _values.keys.toList();

  /// Formats as the value of an HTTP `Cookie` request header.
  String toHeaderValue() =>
      _values.entries.map((e) => '${e.key}=${e.value}').join('; ');

  /// True if any of [names] is present. Used to detect that login
  /// succeeded without hardcoding a single cookie name.
  bool hasAny(List<String> names) => names.any((n) => _values.containsKey(n));

  Map<String, dynamic> toJson() => {'values': _values};

  factory SessionCookies.fromJson(Map<String, dynamic> json) =>
      SessionCookies(Map<String, String>.from(json['values'] as Map));

  @override
  String toString() => 'SessionCookies(${_values.keys.join(', ')})';
}
