import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every field of every event must appear in that event's `==`.
///
/// This is a guard on a chain, not a style rule. The chain is:
///
/// 1. `parser_service_test`'s round trip asserts
///    `allEvents() == oneOfEach(...)` — *"value equality, so this compares
///    every field of every type"*, as its own reason string puts it.
/// 2. That claim is only as good as `operator ==`.
/// 3. Dart does not check that `==` lists every field, and never will —
///    a partial `==` is legal, common, and sometimes correct.
///
/// So a field added to an event but forgotten in `==` makes the round trip
/// blind to it, and `EventCodec` may then drop it on the way to the database
/// with nothing failing. That is not hypothetical: it is exactly the shape of
/// the v3 `givenAnswer` loss, where a value that existed in the parser did
/// not survive into storage and no test could see the difference.
///
/// Reading the source is the only way to ask this question. Dart has no
/// reflection in a Flutter test, and the property is about what the code
/// *says*, not what one instance does — a value-based test would need an
/// instance that differs in the forgotten field, which is precisely the
/// instance nobody thinks to write.
///
/// Precedent for the technique is `time_buckets_test`'s sweep for
/// `DateTime.now(` across `lib/metrics`. Same reasoning: some invariants are
/// about the text.
void main() {
  /// The concrete types that carry equality in `events.dart`.
  ///
  /// Pinned as a set rather than discovered, so that this test fails when a
  /// new event type is added without equality at all — the case a
  /// "check whatever you find" sweep would pass in silence.
  const expected = {
    'ExerciseAttempt',
    'QuestionOption',
    'QuestionOutcome',
    'TopicSnapshot',
    'ProfileSnapshot',
    'PlannedLesson',
    'PracticeSuggestion',
    'ChapterSuggestion',
    'AvailableLesson',
  };

  /// `observedAt` is declared once, on the sealed base, so it is not among
  /// any subtype's own field declarations — and it is the field a replay is
  /// most sensitive to. Required explicitly of every event.
  const inherited = 'observedAt';

  late final Map<String, _EventClass> classes;

  setUpAll(() {
    final source = File('lib/parser/events.dart').readAsStringSync();
    expect(source, contains('class ExerciseAttempt'),
        reason: 'run from the package root');
    classes = _parse(source);
  });

  test('every class that should carry equality still does', () {
    expect(classes.keys.toSet(), expected,
        reason: 'a new event type needs == and hashCode, and needs adding '
            'to the set in this test');
  });

  test('no class was parsed as having no fields', () {
    // The failure mode of a source-reading test: a regex that matches
    // nothing passes every assertion built on it.
    for (final entry in classes.entries) {
      expect(entry.value.fields, isNotEmpty, reason: entry.key);
    }
  });

  test('the field list is not missing a declaration form', () {
    // Everything above is built on one regex for `final X y;`. A field
    // declared in a shape it does not match — a function type, an inferred
    // type, `late final` — would be invisible to every assertion here, and
    // the guard would pass while ignoring the one field somebody just added.
    //
    // The constructors name the same set a second way, as `this.y`
    // parameters, and the two are required to agree. That is the same demand
    // this file makes of the code it reads, turned back on the way it reads
    // it: a lone reading cannot notice that it is wrong.
    for (final entry in classes.entries) {
      expect(entry.value.fields.toSet(), entry.value.constructed,
          reason: '${entry.key}: the `final X y;` declarations and the '
              'constructor disagree about which fields exist, so one of the '
              'two readings in this test is missing something');
    }
  });

  test('every declared field appears in ==', () {
    for (final entry in classes.entries) {
      final missing = entry.value.fields
          .where((field) => !entry.value.equality.contains(field))
          .toList();
      expect(missing, isEmpty,
          reason: '${entry.key}.== ignores $missing, so two events differing '
              'only there compare equal — and the codec round trip cannot '
              'see whether storage kept them');
    }
  });

  test('every event compares its inherited observedAt', () {
    for (final entry in classes.entries) {
      if (!entry.value.isEvent) continue;
      expect(entry.value.equality, contains(inherited),
          reason: '${entry.key} is a StudyGoEvent; a replay that changed when '
              'it was observed would compare equal to the original');
    }
    // And the one type here that is not an event does not pretend to be.
    expect(classes['QuestionOption']!.isEvent, isFalse);
  });

  test('hashCode covers exactly what == covers', () {
    // A field in == but not hashCode is a legal collision. A field in
    // hashCode but not == is a broken contract: equal objects with unequal
    // hashes, which corrupts any Set or Map holding them. Requiring the two
    // to match rules out the second and keeps the first from creeping in.
    //
    // Compared over the field names only. Both expressions carry identifiers
    // that are not fields — `identical` and `other` in one, `hashAll` in the
    // other — and those are noise, not disagreement.
    for (final entry in classes.entries) {
      final known = {...entry.value.fields, inherited};
      expect(entry.value.hash.intersection(known),
          entry.value.equality.intersection(known),
          reason: entry.key);
    }
  });
}

class _EventClass {
  _EventClass(this.fields, this.constructed, this.equality, this.hash,
      this.isEvent);

  /// Fields declared on the class itself, as `final X y;` lines.
  final List<String> fields;

  /// The same set read a second way, from the constructor: its `this.y`
  /// parameters plus any field assigned in the initializer list.
  ///
  /// Both forms are needed. `TopicSnapshot.exerciseIds` takes a plain
  /// parameter and assigns `List.unmodifiable(exerciseIds)` so the stored
  /// list cannot be mutated through the caller's reference — a `this.y`
  /// parameter could not do that. Reading only `this.y` reported it missing,
  /// which is how this comment came to be written.
  ///
  /// An inherited field arrives as `super.y` and is deliberately not here.
  final Set<String> constructed;

  /// Field names referenced inside `operator ==`.
  final Set<String> equality;

  /// Field names referenced inside `hashCode`.
  final Set<String> hash;

  /// Whether it extends the sealed `StudyGoEvent` base.
  final bool isEvent;
}

/// The classes in [source] that declare `operator ==`, by name.
///
/// Deliberately small: this reads a file whose shape is known and is asserted
/// against a pinned list of names, so it does not need to survive arbitrary
/// Dart. Anything it fails to understand shows up as a missing class or an
/// empty field list, both of which fail above.
Map<String, _EventClass> _parse(String source) {
  final heads =
      RegExp(r'^(?:final |sealed |abstract )*class (\w+)([^{]*)\{', multiLine: true)
          .allMatches(source)
          .toList();
  final out = <String, _EventClass>{};

  for (var i = 0; i < heads.length; i++) {
    final name = heads[i].group(1)!;
    final isEvent = heads[i].group(2)!.contains('extends StudyGoEvent');
    final body = source.substring(
        heads[i].end, i + 1 < heads.length ? heads[i + 1].start : source.length);

    final equality = _namesIn(body, 'bool operator ==(Object other)');
    if (equality == null) continue;

    out[name] = _EventClass(
      RegExp(r'^  final [\w<>?, ]+ (\w+);', multiLine: true)
          .allMatches(body)
          .map((m) => m.group(1)!)
          .toList(),
      {
        for (final m in RegExp(r'this\.(\w+)').allMatches(body))
          m.group(1)!,
        // `}) : field = expr, other = expr;` — the initializer list.
        for (final list in RegExp(r'\)\s*:\s*([^;]+);').allMatches(body))
          for (final m in RegExp(r'(\w+)\s*=(?!=)').allMatches(list.group(1)!))
            m.group(1)!,
      },
      equality,
      _namesIn(body, 'int get hashCode') ?? const {},
      isEvent,
    );
  }
  return out;
}

/// The identifiers in the expression that follows [signature], up to the `;`
/// that ends it.
///
/// Both members here are expression-bodied and neither expression contains a
/// semicolon, so "to the next `;`" is exact rather than approximate.
Set<String>? _namesIn(String body, String signature) {
  final start = body.indexOf(signature);
  if (start < 0) return null;
  final end = body.indexOf(';', start);
  if (end < 0) return null;
  return RegExp(r'\b([a-z]\w*)\b')
      .allMatches(body.substring(start + signature.length, end))
      .map((m) => m.group(1)!)
      .toSet();
}
