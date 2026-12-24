import 'dart:convert';

import '../api/endpoints.dart';
import '../api/studygo_client.dart';
import '../format/html.dart';
import '../store/database.dart';

/// StudyGo's own explanation of a topic, as HTML, or null when none is stored.
///
/// Read out of the answer on the tap that asks for it, and never derived into
/// an event: it is StudyGo's text, so it belongs on a screen and in no list,
/// export or shared file, and those are built from events.
Future<String?> storedTopicText(AppDatabase database, int topicId) async {
  final stored = await SnapshotStore(database).latestSuccessfulFor(
      '${StudyGoClient.defaultBaseUrl}${Endpoints.topic(topicId)}',
      holding: 'topic');
  if (stored == null) return null;
  final Object? body;
  try {
    body = jsonDecode(stored.raw);
  } on FormatException {
    // Not rethrown: the message quotes the body.
    return null;
  }
  return switch (body) {
    {'topic': {'summary': {'content': final String text}}}
        when plainText(text).trim().isNotEmpty =>
      text,
    _ => null,
  };
}
