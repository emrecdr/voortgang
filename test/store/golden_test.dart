import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/store/database.dart';

/// Golden tests over real captured responses.
///
/// Two distinct guarantees are checked here. First, that the store is honestly
/// lossless: whatever StudyGo sent comes back out identical, because every
/// later phase derives from that column and a store that quietly normalised
/// its input would poison all of them. Second, that the fixtures themselves
/// stay scrubbed — asserted positively, by looking for the placeholders, since
/// a test that named the real identifiers would commit the very data the
/// scrubber exists to remove.
void main() {
  final dir = Directory('test/fixtures');
  final fixtures = dir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.json'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  test('the fixture set is present', () {
    expect(fixtures, isNotEmpty);
    // Nine since 2026-09-08: the tutoring catalogue
    // (`public_lessons.json`) and the account's own recommendations
    // (`user_recommended_lessons.json`), both observed that day. The count is spelled out
    // rather than derived so that a fixture appearing or vanishing is a
    // decision somebody made, not a number that quietly follows the folder.
    expect(fixtures.length, 9, reason: 'one per confirmed endpoint');
  });

  group('every fixture', () {
    for (final file in fixtures) {
      final name = file.uri.pathSegments.last;

      test('$name is valid JSON', () {
        expect(() => jsonDecode(file.readAsStringSync()), returnsNormally);
      });

      test('$name round-trips through the store byte-for-byte', () async {
        final db = AppDatabase.memory();
        addTearDown(db.close);
        final store = SnapshotStore(db);
        final body = file.readAsStringSync();

        await store.record(RawResponse(
          endpoint: 'https://api.studygo.com/$name',
          statusCode: 200,
          body: body,
          fetchedAt: DateTime.utc(2026, 8, 25, 12),
        ));

        final stored = await store.latestFor('https://api.studygo.com/$name');
        expect(stored?.raw, body, reason: 'the store must not normalise');
      });
    }
  });

  test('no fixture carries a real identity', () {
    // Positive assertions only. Naming the real values here would put them in
    // git, which is exactly what tool/scrub_fixture.py exists to prevent.
    for (final file in fixtures) {
      final json = jsonDecode(file.readAsStringSync());
      _forEachKey(json, (key, value) {
        if (value is! String) return;
        if (key == 'email') {
          expect(value, endsWith('@example.invalid'), reason: file.path);
        }
        if (key == 'last_name') {
          expect(value, 'Example', reason: file.path);
        }
        if (key == 'first_name' || key == 'user_first_name') {
          expect(value, 'Student', reason: file.path);
        }
      });
    }
  });

  test('the traversal can still read what it needs', () {
    // Guards the fields SyncService depends on. If StudyGo renames one, this
    // fails with the field name rather than sync silently doing nothing.
    final recent = jsonDecode(
        File('test/fixtures/recent_items.json').readAsStringSync());
    expect(recent['total_count'], isA<int>());
    final first = (recent['recent_items'] as List).first;
    expect(first['link']['type'], 'topic');
    expect(first['link']['id'], isA<int>());
    expect(first['last_touched']['timestamp'], isA<int>());

    final topic =
        jsonDecode(File('test/fixtures/topic_detail.json').readAsStringSync());
    expect(topic['topic']['exercises'], isA<List>());
    expect(topic['topic']['exercises'].first['id'], isA<int>());
    expect(topic['topic']['last_practiced_at'], isA<String>());

    final results = jsonDecode(
        File('test/fixtures/exercise_results.json').readAsStringSync());
    expect(results['exercise']['elapsed_time_in_seconds'], isA<int>());
    expect(results['exercise']['correct_answers_percentage'], isA<int>());
    expect(results['exercise']['finished_at'], isA<String>());
  });
}

void _forEachKey(Object? node, void Function(String key, Object? value) visit) {
  if (node is Map) {
    node.forEach((key, value) {
      visit('$key', value);
      _forEachKey(value, visit);
    });
  } else if (node is List) {
    for (final item in node) {
      _forEachKey(item, visit);
    }
  }
}
