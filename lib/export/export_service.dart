import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../metrics/time_buckets.dart';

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
/// writable, report the **actual** path, and offer the platform's own way
/// out. On a phone that is the share sheet ([share]). On a Mac it is the save
/// window ([save]): the share menu there offers people and other apps, and no
/// folder.
class ExportService {
  /// Overridable so tests need no real filesystem or plugin.
  final Future<Directory> Function() _directory;
  final Future<Directory> Function() _scratch;
  final Future<void> Function(String path, String subject)? _share;
  final Future<String?> Function(String name)? _chooseWhere;

  /// How long an export is left in scratch space before the next export
  /// clears it. See [write].
  static const keepExportsFor = Duration(days: 1);

  ExportService({
    Future<Directory> Function()? directory,
    Future<Directory> Function()? scratch,
    Future<void> Function(String path, String subject)? share,
    Future<String?> Function(String name)? chooseWhere,
  })  : _directory = directory ?? getApplicationDocumentsDirectory,
        _scratch = scratch ?? _exportsDirectory,
        // Named `share` rather than `_share` on purpose: an initializing
        // formal must reuse the private field's name, which would leave
        // callers outside this library unable to name the argument. The same
        // trade StudyGoClient and SyncService make.
        // ignore: prefer_initializing_formals
        _share = share,
        _chooseWhere = chooseWhere ??
            (defaultTargetPlatform == TargetPlatform.macOS
                ? _saveWindow
                : null);

  static Future<String?> _saveWindow(String name) async =>
      (await getSaveLocation(suggestedName: name))?.path;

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

  /// Where a file the parent keeps — a backup — would be written as
  /// [filename], with its directory already made.
  ///
  /// **The operation a caller needs, rather than the ingredient.** `_backUp`
  /// cannot use [write]: `vacuum into` writes the file itself and takes a
  /// path, not bytes. Handed only the directory, it would rebuild the join —
  /// a third spelling of it, after this file's own and the one
  /// `database_file.dart` argues at length belongs in `Uri.resolve` rather
  /// than in string concatenation.
  ///
  /// The `parent.create` goes with it. `_backUp` was relying on
  /// `StoreBackup.write` happening to do the same, which is true and was
  /// nobody's stated contract.
  Future<File> fileFor(String filename) async {
    final file = File(_join(await _directory(), filename));
    await file.parent.create(recursive: true);
    return file;
  }

  /// The day of the newest file kept as [extension], by the name [filenameFor]
  /// gave it, or null when there is none.
  Future<CalendarDay?> newestKept(String extension) async {
    final dir = await _directory();
    if (!dir.existsSync()) return null;
    final named = RegExp(
        '^voortgang-(\\d{4}-\\d{2}-\\d{2})\\.${RegExp.escape(extension)}\$');
    CalendarDay? newest;
    for (final entry in dir.listSync()) {
      final match = named.firstMatch(entry.uri.pathSegments.last);
      final day = match == null ? null : CalendarDay.tryParse(match[1]!);
      if (day == null) continue;
      if (newest == null || day.compareTo(newest) > 0) newest = day;
    }
    return newest;
  }

  /// Writes the export [bytes] as [filename] and returns the file.
  ///
  /// **Not beside the backups.** A CSV or PDF is plaintext practice data
  /// outside the encrypted store, and the documents directory is in the
  /// device's backup — iCloud on iOS, Time Machine for a macOS container —
  /// where these piled up, one per export, for good. Nothing reads an export
  /// back once the share sheet has it, so it goes to an `exports` folder of
  /// the app's temporary directory, which iOS and Android leave out of their
  /// backups, and whatever is there from more than [keepExportsFor] ago is
  /// cleared on the way in. Not cleared at once: a share sheet can still be
  /// reading the file after it has returned.
  ///
  /// Still nowhere near `~/Documents` or `Downloads`: under the Release
  /// sandbox that fails, and a save that works in development and not in the
  /// shipped build is worse than one that is merely inconvenient in both. The
  /// temporary directory is writable in every build this project targets.
  Future<File> write(String filename, List<int> bytes) async {
    final dir = await _scratch();
    await dir.create(recursive: true);
    await _clearStale(dir);
    final file = File(_join(dir, filename));
    await file.writeAsBytes(
      bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
      flush: true,
    );
    return file;
  }

  /// The production scratch space: a folder of the temporary directory that
  /// holds exports and nothing else, so clearing it can touch nothing else.
  static Future<Directory> _exportsDirectory() async {
    const folder = 'exports';
    return Directory(_join(await getTemporaryDirectory(), folder));
  }

  /// [name] inside [dir] — this file's one spelling of the join.
  static String _join(Directory dir, String name) =>
      '${dir.path}${Platform.pathSeparator}$name';

  /// Deletes the files in [dir] last written more than [keepExportsFor] ago.
  ///
  /// Best effort: a file that will not go is left for the next export, never
  /// turned into a failed one. Files only — a folder there is not an export.
  static Future<void> _clearStale(Directory dir) async {
    final cutoff = DateTime.now().subtract(keepExportsFor);
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      try {
        if ((await entity.lastModified()).isBefore(cutoff)) {
          await entity.delete();
        }
      } on FileSystemException {
        // Gone already, or locked by whatever has it open. Either way the
        // export being written does not depend on it.
      }
    }
  }

  /// Whether [save] can ask for a place: on a Mac. A phone's share sheet has
  /// its own way to a folder.
  bool get canSave => _chooseWhere != null;

  /// Copies [file] to a place the parent chooses, and says whether they chose
  /// one. Only where [canSave].
  ///
  /// The bytes are written rather than the file copied. The sandbox opens the
  /// one path the save window returned, and `File.copy` on macOS also sets
  /// attributes on it.
  Future<bool> save(File file) async {
    final chosen = await _chooseWhere!(file.uri.pathSegments.last);
    if (chosen == null) return false;
    await File(chosen).writeAsBytes(await file.readAsBytes(), flush: true);
    return true;
  }

  /// Hands [file] to the platform's share sheet.
  ///
  /// On macOS this is `NSSharingServicePicker`. On Android it is the share
  /// intent, which is how anyone actually moves a document off a phone — a
  /// path in app-private storage would be technically correct and practically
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
