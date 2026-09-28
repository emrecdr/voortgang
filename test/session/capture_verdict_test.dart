import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/api/studygo_client.dart';
import 'package:voortgang/session/login_page.dart';
import 'package:voortgang/session/session_cookies.dart';

/// Whether what the login page's browser holds counts as a sign-in.
///
/// **Pulled out of the page on 2026-09-28, because the page cannot be tested
/// and this decision had a hole.** The automatic capture declined a token the
/// app already knew was dead (`7d14735`); "I've signed in" — the button a
/// parent presses — took the jar regardless, dead token and all, and put the
/// app straight back to "the session has expired". It also took an *empty*
/// jar, which signs nobody in and looks like success.
void main() {
  SessionCookies jar(String? token, {Map<String, String> other = const {}}) =>
      SessionCookies({
        ...other,
        StudyGoClient.authCookieName: ?token,
      });
  bool deadIs(SessionCookies cookies, String dead) =>
      cookies.values[StudyGoClient.authCookieName] == dead;

  group('the automatic check', () {
    test('takes a session cookie that is not known dead', () {
      expect(captureVerdict(jar('fresh'), manual: false, diagnostics: false),
          CaptureVerdict.capture);
    });

    test('waits, silently, while the jar holds the dead one', () {
      expect(
          captureVerdict(jar('old'),
              manual: false,
              diagnostics: false,
              isDead: (c) => deadIs(c, 'old')),
          CaptureVerdict.wait);
    });

    test('waits while there is nothing yet', () {
      expect(captureVerdict(jar(null), manual: false, diagnostics: false),
          CaptureVerdict.wait);
    });
  });

  group('"I\'ve signed in"', () {
    test('refuses the sign-in that ran out, and says so', () {
      // The hole. A parent opens the page, sees StudyGo, presses the button
      // — before or instead of signing in — and the refused token came back.
      expect(
          captureVerdict(jar('old'),
              manual: true,
              diagnostics: false,
              isDead: (c) => deadIs(c, 'old')),
          CaptureVerdict.stillExpired);
    });

    test('refuses an empty jar for a parent, and says so', () {
      expect(captureVerdict(jar(null), manual: true, diagnostics: false),
          CaptureVerdict.nothingYet);
    });

    test('takes a live session the automatic check did not see', () {
      // What the button is for: StudyGo's page signing in over XHR, with no
      // navigation for the automatic check to hang on.
      expect(captureVerdict(jar('fresh'), manual: true, diagnostics: false),
          CaptureVerdict.capture);
    });

    test('keeps its override in Diagnostics, where finding names is the job',
        () {
      expect(
          captureVerdict(jar(null, other: {'unexpected': 'x'}),
              manual: true, diagnostics: true),
          CaptureVerdict.capture);
    });

    test('but not even there does it take a token known to be dead', () {
      expect(
          captureVerdict(jar('old'),
              manual: true,
              diagnostics: true,
              isDead: (c) => deadIs(c, 'old')),
          CaptureVerdict.stillExpired);
    });
  });
}
