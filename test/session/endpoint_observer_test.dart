import 'package:flutter_test/flutter_test.dart';
import 'package:studygo_tracker/session/login_page.dart';

/// The observer is how this project learns StudyGo's API without probing it,
/// so what it records — and what it refuses to record — is load-bearing.
void main() {
  group('observableEndpoint', () {
    test('keeps parameter names, so pagination can be discovered', () {
      // The reason the rule changed. recent_items returns 20 of 105 and the
      // parameter for the rest has never been seen; an observer that threw
      // the query away could never see it either.
      expect(
        observableEndpoint(
            'https://api.studygo.com/api/v3/recent_items?page=2&per_page=20'),
        'https://api.studygo.com/api/v3/recent_items?page&per_page',
      );
    });

    test('never records a parameter value', () {
      final seen = observableEndpoint(
          'https://api.studygo.com/api/v3/thing?token=SUPERSECRET&user_id=189369520');

      expect(seen, isNot(contains('SUPERSECRET')));
      expect(seen, isNot(contains('189369520')));
      expect(seen, 'https://api.studygo.com/api/v3/thing?token&user_id');
    });

    test('a value that looks like a name does not leak either', () {
      // Guards the obvious wrong implementation: splitting on '&' and keeping
      // everything before the first '=' of the *whole* string.
      expect(
        observableEndpoint('https://api.studygo.com/x?a=b=c&d=e'),
        'https://api.studygo.com/x?a&d',
      );
    });

    test('sorts names, so one call is not recorded as two', () {
      expect(
        observableEndpoint('https://api.studygo.com/api/v3/x?b=1&a=2'),
        observableEndpoint('https://api.studygo.com/api/v3/x?a=3&b=4'),
      );
    });

    test('a bare path is unchanged', () {
      expect(
        observableEndpoint('https://api.studygo.com/api/v3/get_user_data'),
        'https://api.studygo.com/api/v3/get_user_data',
      );
    });

    test('an empty parameter still counts as a name', () {
      // `?page=` is how a client asks for the first page in some APIs, and
      // the name is the discovery whether or not it carried a value.
      expect(
        observableEndpoint('https://api.studygo.com/x?page='),
        'https://api.studygo.com/x?page',
      );
    });

    test('ignores page furniture', () {
      for (final url in [
        'https://api.studygo.com/assets/app.js?v=9',
        'https://studygo.com/img/logo.SVG',
        'https://studygo.com/f/x.woff2',
      ]) {
        expect(observableEndpoint(url), isNull, reason: url);
      }
    });

    test('ignores other hosts, including analytics', () {
      for (final url in [
        'https://google-analytics.com/collect?tid=UA-1',
        'https://pagead2.googlesyndication.com/ccm/collect',
        'https://sessions.bugsnag.com/',
      ]) {
        expect(observableEndpoint(url), isNull, reason: url);
      }
    });

    test('keeps subdomains of studygo.com', () {
      // fwiz.studygo.com showed up in the real capture; a host filter that
      // only matched the apex would have missed it.
      expect(
        observableEndpoint('https://fwiz.studygo.com/ns.html'),
        'https://fwiz.studygo.com/ns.html',
      );
    });

    test('a malformed url is ignored rather than thrown on', () {
      expect(observableEndpoint('::: not a url :::'), isNull);
    });
  });
}
