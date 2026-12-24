import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/api/endpoints.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/parser/topic_text.dart';
import 'package:voortgang/store/database.dart';

import '../support/seed_snapshot.dart';

/// StudyGo's own explanation of a topic, out of the answer already stored.
void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> store(String body, {int id = 1620}) => seedSnapshot(db,
      endpoint: '${StudyGoClient.defaultBaseUrl}${Endpoints.topic(id)}',
      body: body,
      fetchedAt: DateTime.utc(2026, 9, 1));

  test('is the summary of the captured topic', () async {
    await store(File('test/fixtures/topic_detail.json').readAsStringSync());

    expect(await storedTopicText(db, 1620), contains('de kortste afstand'));
  });

  test('is nothing for a topic never fetched', () async {
    await store(File('test/fixtures/topic_detail.json').readAsStringSync());

    expect(await storedTopicText(db, 7), isNull);
  });

  for (final (what, summary) in [
    ('no summary', null),
    ('no text in it', {'content': null}),
    ('an empty paragraph', {'content': '<p> </p>'}),
    ('something else', {'content': 12}),
    ('a summary of another shape', 'text'),
  ]) {
    test('and nothing when StudyGo sends $what', () async {
      await store(jsonEncode({
        'topic': {'id': 1620, 'summary': summary}
      }));

      expect(await storedTopicText(db, 1620), isNull);
    });
  }

  test('a body that is not JSON says nothing, and does not throw', () async {
    // It holds "topic", which is all the store asks before handing it over.
    await store('{"topic": {"id": 1620, "summary": ');

    expect(await storedTopicText(db, 1620), isNull);
  });
}
