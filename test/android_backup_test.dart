import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// What leaves the phone with the app's data, and what does not.
///
/// **Nothing, on purpose — and until 2026-09-28 only half of that was true.**
/// The manifest's `allowBackup="false"` keeps the encrypted store out of
/// Google's cloud backup, so an uninstall destroys it (README). But Android's
/// own documentation says that for apps targeting Android 12 or higher, on
/// devices from some manufacturers, that attribute "doesn't disable
/// device-to-device transfers". This app targets 36. A transfer to a new phone
/// could then carry the encrypted store and the wrapped key that opens it —
/// but not the hardware Keystore key that unwraps *that* — and the new phone
/// would open on "cannot be read". The documented control is a
/// `dataExtractionRules` file with a `<device-transfer>` section.
///
/// Source guards, because Android cannot be built on the development machine
/// and a missing attribute here fails silently on a device, not in a build.
void main() {
  final manifest =
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
  final rulesFile = File('android/app/src/main/res/xml/data_extraction_rules.xml');

  /// Every domain Android's documentation lists for these rules.
  const domains = [
    'root', 'file', 'database', 'sharedpref', 'external',
    'device_root', 'device_file', 'device_database', 'device_sharedpref',
  ];

  test('cloud backup stays off', () {
    expect(manifest, contains('android:allowBackup="false"'));
  });

  test('the manifest points at the extraction rules', () {
    expect(manifest,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'));
    expect(rulesFile.existsSync(), isTrue);
  });

  for (final section in ['cloud-backup', 'device-transfer']) {
    test('$section excludes every domain, and includes nothing', () {
      final rules = rulesFile.readAsStringSync();
      final body = RegExp('<$section>(.*?)</$section>', dotAll: true)
          .firstMatch(rules)
          ?.group(1);
      expect(body, isNotNull, reason: 'no <$section> section');
      // An <include> narrows a section to what it names, so a stray one
      // would turn "exclude everything" into "send this".
      expect(body, isNot(contains('<include')));
      for (final domain in domains) {
        expect(body, contains('<exclude domain="$domain" path="."'),
            reason: '$domain is not excluded from $section');
      }
    });
  }
}
