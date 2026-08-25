import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/api/endpoints.dart';

/// These assertions are deliberately literal. The catalogue's value is that
/// every path in it was observed coming from StudyGo's own client, so a typo
/// or a well-meaning "cleanup" that changes one must fail here rather than
/// silently start requesting a path nobody ever saw the real client use.
void main() {
  group('Endpoints', () {
    test('the fixed paths are exactly what was observed', () {
      expect(Endpoints.userData, '/api/v3/get_user_data');
      expect(Endpoints.recentItems, '/api/v3/recent_items');
      expect(Endpoints.itemsOverview, '/api/v3/items_overview');
      expect(Endpoints.scheduledLessons, '/api/v3/tutoring/scheduled_lessons');
    });

    test('topic interpolates the id and keeps the observed query string', () {
      expect(Endpoints.topic(1620),
          '/api/v3/public/topics/1620?source=topic_detail');
    });

    test('exerciseResults interpolates the id', () {
      expect(Endpoints.exerciseResults(409016402),
          '/api/v3/public/exercises/409016402/results');
    });

    test('exerciseQuestions interpolates the id', () {
      expect(Endpoints.exerciseQuestions(409016402),
          '/api/v3/public/exercises/409016402/questions');
    });

    test('a different id changes only the id', () {
      // Guards against an id accidentally being hard-coded back in — the
      // sampled ids from the HAR are the obvious thing to leave behind.
      expect(Endpoints.topic(1), '/api/v3/public/topics/1?source=topic_detail');
      expect(Endpoints.exerciseResults(7), '/api/v3/public/exercises/7/results');
      expect(
          Endpoints.exerciseQuestions(7), '/api/v3/public/exercises/7/questions');
    });

    test('every path is root-relative, so joining a base URL is unambiguous',
        () {
      // StudyGoClient.fetch concatenates rather than resolves. A path that
      // lost its leading slash would produce a valid-looking but wrong URL.
      final all = [
        Endpoints.userData,
        Endpoints.recentItems,
        Endpoints.itemsOverview,
        Endpoints.scheduledLessons,
        Endpoints.topic(1620),
        Endpoints.exerciseResults(409016402),
        Endpoints.exerciseQuestions(409016402),
      ];
      for (final path in all) {
        expect(path, startsWith('/api/v3/'), reason: path);
      }
    });
  });
}
