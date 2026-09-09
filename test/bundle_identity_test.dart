import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// That the three platforms ship the same app.
///
/// **A bundle identifier is an identity, not a label.** Android refuses to
/// update an install whose `applicationId` changed, and Apple treats a
/// different identifier as a different app with a different container and a
/// different keychain scope. So a platform that disagrees with the others
/// does not fail loudly: it installs beside the real one, with no history in
/// it, and the parent is looking at an empty app that appears to have lost
/// everything.
///
/// The iOS project was generated on 2026-09-09 by `flutter create`, which
/// reads the identifier out of the existing project — so it was right, and
/// this exists because it was right *by inheritance* rather than by anything
/// checking. `flutter create` is also run again whenever a platform is added,
/// and it happily rewrote `.metadata` to claim this project has no Android or
/// macOS side at all.
void main() {
  const expected = 'com.emrec.voortgang';

  String read(String path) => File(path).readAsStringSync();

  test('Android', () {
    expect(
      read('android/app/build.gradle.kts'),
      contains('applicationId = "$expected"'),
    );
  });

  test('macOS', () {
    expect(
      read('macos/Runner/Configs/AppInfo.xcconfig'),
      contains('PRODUCT_BUNDLE_IDENTIFIER = $expected'),
    );
  });

  test('iOS', () {
    // The app target only. The generated project also carries
    // `com.emrec.voortgang.RunnerTests`, which is a different bundle on
    // purpose and would satisfy a naive `contains`.
    final project = read('ios/Runner.xcodeproj/project.pbxproj');
    final app = RegExp('PRODUCT_BUNDLE_IDENTIFIER = $expected;')
        .allMatches(project)
        .length;
    expect(app, greaterThan(0),
        reason: 'the Runner target must carry the shared identifier');
  });

  test('and the project still knows it has all three', () {
    // `flutter create --platforms=ios .` rewrote this file to list only iOS,
    // dropping the Android and macOS entries that were already there. Nothing
    // breaks immediately, which is why it is worth asserting: the next person
    // to run a platform migration would be told this project never had them.
    final metadata = read('.metadata');
    for (final platform in ['android', 'ios', 'macos']) {
      expect(metadata, contains('- platform: $platform'), reason: platform);
    }
  });
}
