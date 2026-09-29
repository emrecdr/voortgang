import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Where an exported file goes, and how the user gets at it.
///
/// The awkward fact this class exists to handle: **macOS is sandboxed in
/// Release and not in Debug.** `DebugProfile.entitlements` sets
/// `app-sandbox` false — deliberately, because the keychain would otherwise
/// return -34018 (see `SecureSessionStore`) — while `Release.entitlements`
/// sets it true. So `getApplicationDocumentsDirectory()` returns the real
/// `~/Documents` in the build used for development and a container path in
/// the build that would actually be installed.
///
/// A message reading "saved to Documents" is therefore true in Debug and a
/// lie in Release, and testing only the convenient configuration is exactly
/// how that ships. The resolution is not to guess: write somewhere always
/// writable, report the **actual** path, and offer the platform's own share
/// sheet, which is how a file leaves a sandbox on macOS and the only way
/// anyone moves a document on a phone.
class ExportService {
  /// Overridable so tests need no real filesystem or plugin.
  final Future<Directory> Function() _directory;
  final Future<void> Function(String path, String subject)? _share;

  ExportService({
    Future<Directory> Function()? directory,
    Future<void> Function(String path, String subject)? share,
  })  : _directory = directory ?? getApplicationDocumentsDirectory,
        // Named `share` rather than `_share` on purpose: an initializing
        // formal must reuse the private field's name, which would leave
        // callers outside this library unable to name the argument. The same
        // trade StudyGoClient and SyncService make.
        // ignore: prefer_initializing_formals
        _share = share;

  /// Hands [text] to the platform's share sheet.
  ///
  /// A separate entry point from [share] rather than a nullable file on it:
  /// the two are different acts. That one gives somebody a document to keep;
  /// this gives them a sentence to send, and on every platform the sheet
  /// offers a different set of destinations for each.
  ///
  /// Goes through the same injected seam, so a test asserts on what would
  /// have been shared without a plugin.
  Future<void> shareText(String text, {required String subject}) async {
    final custom = _share;
    if (custom != null) return custom(text, subject);
    await SharePlus.instance.share(ShareParams(text: text, subject: subject));
  }

  /// Where [filename] would be written, with its directory already made.
  ///
  /// **The operation a caller needs, rather than the ingredient it needed
  /// twice.** `_backUp` cannot use [write]: `vacuum into` writes the file
  /// itself and takes a path, not bytes. So it took [directory] and rebuilt
  /// the join — a third spelling of it, after this file's own and the one
  /// `database_file.dart` argues at length belongs in `Uri.resolve` rather
  /// than in string concatenation.
  ///
  /// The `parent.create` goes with it. `_backUp` was relying on
  /// `StoreBackup.write` happening to do the same, which is true and was
  /// nobody's stated contract.
  ///
  /// Now the next change to where a handed-to-the-parent file lives — a
  /// subdirectory, a per-child folder — lands in one place and reaches both.
  Future<File> fileFor(String filename) async {
    final dir = await _directory();
    final file = File('${dir.path}${Platform.pathSeparator}$filename');
    await file.parent.create(recursive: true);
    return file;
  }

  /// Writes [bytes] as [filename] and returns the file.
  ///
  /// The app's own documents directory, which is writable under every
  /// combination of platform and sandbox this project targets. Nothing here
  /// tries to reach `~/Documents` or `Downloads`: under the Release sandbox
  /// that fails, and a save that works in development and not in the shipped
  /// build is worse than one that is merely inconvenient in both.
  Future<File> write(String filename, List<int> bytes) async {
    final file = await fileFor(filename);
    await file.writeAsBytes(
      bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
      flush: true,
    );
    return file;
  }

  /// Hands [file] to the platform's share sheet.
  ///
  /// On macOS this is `NSSharingServicePicker`, which is how a sandboxed app
  /// legitimately gets a file out of its container without the
  /// user-selected-files entitlement. On Android it is the share intent,
  /// which is how anyone actually moves a document off a phone — a path in
  /// app-private storage would be technically correct and practically
  /// useless.
  Future<void> share(File file, {required String subject}) async {
    final custom = _share;
    if (custom != null) return custom(file.path, subject);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], subject: subject),
    );
  }

  /// A filename that sorts chronologically and cannot collide across periods.
  ///
  /// ISO order rather than a local format: exports accumulate in one
  /// directory, and `2026-08-26` sorting next to `2026-09-02` is worth more
  /// than `26-08-2026` reading naturally to a Dutch eye.
  ///
  /// **`voortgang-`, not `studygo-`.** This line was the last place in `lib/`
  /// still carrying the project's old name: the 2026-09-07 rename updated the
  /// export *tests* and missed the one production string, so every file this
  /// app handed a parent went out named after somebody else's product. The
  /// same argument the PDF's metadata settled — a file this app hands outward
  /// says what made it.
  ///
  /// [period] is omitted by the one caller that does not have one. A backup
  /// is not a report about a week or a month, and its extension already reads
  /// `voortgang-backup` — so naming the period as well produced
  /// `voortgang-backup-2026-09-09.voortgang-backup`, which says it twice in a
  /// filename a parent reads off a share sheet.
  static String filenameFor({
    String? period,
    required DateTime generatedAt,
    required String extension,
  }) {
    final stamp = generatedAt.toIso8601String().split('T').first;
    return 'voortgang-${period == null ? '' : '$period-'}$stamp.$extension';
  }
}
