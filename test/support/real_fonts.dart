import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the SDK's own Roboto and Material icon font into a widget test.
///
/// Without this, `flutter test` draws every glyph as a filled box. That is
/// enough to assert a string is present and useless for anything that looks
/// at what was actually drawn — which is two things here: the golden harness
/// in `test/ui_preview/`, and the contrast guideline in
/// `test/dashboard/accessibility_test.dart`, which samples rendered pixels
/// and would otherwise be measuring the contrast of a rectangle against its
/// own background.
///
/// **The location is derived, not written down.** This began life inside
/// `preview_test.dart` with the font directory hardcoded as an absolute path
/// under one developer's home. It worked there and could not work anywhere
/// else, and the failure mode was quiet: no font, no error, just boxes and a
/// golden that would be regenerated from them by whoever ran
/// `--update-goldens` next. The path is now found by walking up from the test
/// binary, which lives inside the same Flutter cache the fonts do.
Future<void> loadRealFonts() async {
  final directory = _materialFonts();
  if (directory == null) {
    // Loudly, and as a failure of this function rather than as a puzzling
    // golden diff or an inexplicable contrast pass three files away.
    throw StateError(
      'Could not find the SDK material_fonts directory by walking up from '
      '${Platform.resolvedExecutable}. Tests that inspect rendered pixels '
      'cannot run without it.',
    );
  }

  for (final entry in const {
    'Roboto': ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf'],
    'MaterialIcons': ['MaterialIcons-Regular.otf'],
  }.entries) {
    final loader = FontLoader(entry.key);
    var any = false;
    for (final name in entry.value) {
      final file = File('${directory.path}/$name');
      if (!file.existsSync()) continue;
      any = true;
      loader.addFont(
          Future.value(ByteData.view(file.readAsBytesSync().buffer)));
    }
    if (any) await loader.load();
  }
}

/// The SDK's bundled font directory, found by walking up from the running
/// test binary.
///
/// A widget test executes from inside the Flutter SDK's own cache — the exact
/// depth differs between the Dart VM and `flutter_tester`, and between
/// SDK layouts — so this climbs rather than counting `.parent` calls, which
/// is what the original did and what tied it to one machine's install.
///
/// Bounded at eight levels so a layout this does not understand fails fast
/// instead of walking to the filesystem root.
Directory? _materialFonts() {
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    final candidate = Directory('${dir.path}/artifacts/material_fonts');
    if (candidate.existsSync()) return candidate;
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}
