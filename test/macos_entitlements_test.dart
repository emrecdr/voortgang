import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// That the shipped macOS build is allowed to do what the app does.
///
/// **This is the one class of defect the whole suite cannot otherwise see.**
/// Every other test here runs against the Dart, where entitlements do not
/// exist; and `DebugProfile.entitlements` turns the sandbox *off*, so a
/// missing permission is invisible in development and appears only in the
/// build a household actually installs. `export_service.dart` states the rule
/// in its own words — "a save that works in development and not in the
/// shipped build is worse than one that is merely inconvenient in both" — and
/// then nothing enforced it.
///
/// It was not hypothetical. Restore was shipped on 2026-09-09 against a
/// Release plist with the sandbox on and no file access at all, so the file
/// picker would have returned a path the app could not open, on the one
/// feature whose entire job is to be there when a device is gone.
void main() {
  /// The keys set true in [plist], read without a parser.
  ///
  /// A regex rather than XML: this asserts on four keys in a file whose shape
  /// is fixed by Xcode, and the alternative is a dependency for one test.
  Set<String> entitlements(String plist) {
    final text = File('macos/Runner/$plist').readAsStringSync();
    final pairs = RegExp(
      r'<key>([^<]+)</key>\s*<(true|false)\s*/>',
      multiLine: true,
    );
    return {
      for (final m in pairs.allMatches(text))
        if (m.group(2) == 'true') m.group(1)!,
    };
  }

  test('both plists parse to something', () {
    // Guards the guard: a regex that matched nothing would satisfy every
    // assertion below by finding no violations.
    expect(entitlements('Release.entitlements'), isNotEmpty);
    expect(entitlements('DebugProfile.entitlements'), isNotEmpty);
  });

  test('the release build is sandboxed', () {
    // The reason the rest of this file matters. Without the sandbox nothing
    // needs declaring and none of these keys does anything.
    expect(
      entitlements('Release.entitlements'),
      contains('com.apple.security.app-sandbox'),
    );
  });

  test('and may open a backup the parent picks, and save one where they choose',
      () {
    // `file_selector`'s own README requires this: under the sandbox an
    // NSOpenPanel hands back a URL the app cannot read without it, and an
    // NSSavePanel one it cannot write. It reaches only what the parent picks
    // in one of those two windows. Read-only was enough until "Save to…":
    // restore still never writes to the parent's own backup.
    expect(
      entitlements('Release.entitlements'),
      contains('com.apple.security.files.user-selected.read-write'),
      reason: 'the sandbox refuses the chosen file without this. It cannot be '
          'caught in development, where DebugProfile switches the sandbox off.',
    );
  });

  test('and may still reach StudyGo', () {
    // The sync is the app. Named here because it is in the same file and the
    // same one line away from being deleted by somebody tidying.
    expect(
      entitlements('Release.entitlements'),
      contains('com.apple.security.network.client'),
    );
  });

  test('the debug profile grants at least what release does', () {
    // The two drift in the direction nobody notices: a permission added for a
    // new feature goes into whichever file was open, and if that was Release
    // alone the feature still works in development for the wrong reason.
    // Debug may hold more — it runs unsandboxed and hosts the test server —
    // but never less, or development is a weaker environment than production
    // and cannot exercise what production must.
    final release = entitlements('Release.entitlements')
      ..remove('com.apple.security.app-sandbox');
    final debug = entitlements('DebugProfile.entitlements');

    expect(
      release.difference(debug),
      isEmpty,
      reason: 'these are granted in the shipped build and not in development, '
          'so nothing anybody runs locally exercises them',
    );
  });
}
