import 'dart:io';

import 'package:flutter/material.dart';

import '../export/export_service.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';

/// How the sheet of [showFileReady] ended.
///
/// [shared] says only that the share sheet had the file: it does not tell
/// where the file went, or whether it went anywhere. [left] is every way out
/// that is neither.
enum FileOutcome { saved, shared, left }

/// What the app says after it has written a file the parent is meant to keep.
///
/// **A sheet rather than a snackbar, because on Android the file is otherwise
/// unreachable.** A backup goes to the app's documents directory and an export
/// to its temporary one — `export_service.dart` says why each — and on Android
/// both are app-private. Nothing outside the app can open them. Share is not
/// a convenience there; it is the only way the file leaves the device.
///
/// **On a Mac the way out is Save.** The share menu there has no folder in
/// it, so a backup stayed in the sandbox container, and the parent who made
/// it could not find it.
///
/// It used to be a `SnackBarAction` on an eight-second snackbar. Miss the tap
/// and an export had to be run again; miss it on a *backup* and the parent is
/// left with a file they believe protects their history, in the one place a
/// dead phone takes with it. Eight seconds is a poor deadline for a decision
/// that consequential, and a snackbar is the component for something that
/// does not matter if it is missed.
///
/// Not `showModalBottomSheet`'s default dismissible behaviour either: the
/// barrier still dismisses, because trapping somebody in a dialog to make
/// them share a file would be worse, but nothing takes it away on a timer.
///
/// [temporary] is an export: written to scratch space and cleared a day
/// later (see `ExportService.write`), so the sheet says so instead of saying
/// it is kept — and that another is a tap away, which is not true of a
/// backup.
Future<FileOutcome> showFileReady(
  BuildContext context, {
  required File file,
  required ExportService service,
  required String subject,
  bool temporary = false,
}) async {
  final outcome = await showModalBottomSheet<FileOutcome>(
    context: context,
    builder: (_) => _FileReady(
      file: file,
      service: service,
      subject: subject,
      temporary: temporary,
    ),
  );
  return outcome ?? FileOutcome.left;
}

class _FileReady extends StatefulWidget {
  const _FileReady({
    required this.file,
    required this.service,
    required this.subject,
    required this.temporary,
  });

  final File file;
  final ExportService service;
  final String subject;
  final bool temporary;

  @override
  State<_FileReady> createState() => _FileReadyState();
}

class _FileReadyState extends State<_FileReady> {
  /// The type of what went wrong at the place last chosen, or null.
  String? _notSaved;

  Future<void> _share() async {
    await widget.service.share(widget.file, subject: widget.subject);
    if (mounted) Navigator.of(context).pop(FileOutcome.shared);
  }

  /// Closes only once there is a file at the place that was chosen. Backing
  /// out of the save window leaves the offer standing, and so does a folder
  /// that refuses.
  Future<void> _save() async {
    setState(() => _notSaved = null);
    try {
      final saved = await widget.service.save(widget.file);
      if (saved && mounted) Navigator.of(context).pop(FileOutcome.saved);
    } catch (e) {
      // The type, never the message: it holds the path.
      if (mounted) setState(() => _notSaved = '${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final canSave = widget.service.canSave;
    final name = widget.file.uri.pathSegments.last;
    final notSaved = _notSaved;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(Gap.section),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The real name, not a sentence about Documents: under the
            // Release sandbox on macOS this is a container, and claiming
            // otherwise would send somebody looking where the file is not.
            Text(
              widget.temporary ? l.exportReady(name) : l.savedFile(name),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: Gap.inner),
            Text(
              switch ((widget.temporary, canSave)) {
                (true, true) => l.exportReadySave,
                (true, false) => l.exportReadyReach,
                (false, true) => l.savedFileSave,
                (false, false) => l.savedFileReach,
              },
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (notSaved != null) ...[
              const SizedBox(height: Gap.inner),
              Text(
                l.saveFailed(notSaved),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.error),
              ),
            ],
            const SizedBox(height: Gap.section),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: OverflowBar(
                spacing: Gap.inner,
                overflowAlignment: OverflowBarAlignment.end,
                children: [
                  TextButton(
                    // `close`, not `doneSigningIn`. That one is the login
                    // WebView's Done button; borrowing it tied this sheet's
                    // wording to the sign-in flow's in both languages, with
                    // nothing linking the two. `@close` in the ARB says what
                    // it is for: dismissing something that asks nothing.
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l.close),
                  ),
                  // Filled is the one that has to happen for the file to be
                  // any use: Save on a Mac, Share on a phone.
                  if (canSave) ...[
                    TextButton.icon(
                      onPressed: _share,
                      icon: const Icon(Icons.ios_share),
                      label: Text(l.share),
                    ),
                    FilledButton.icon(
                      onPressed: _save,
                      icon: const Icon(Icons.save_alt_outlined),
                      label: Text(l.saveTo),
                    ),
                  ] else
                    FilledButton.icon(
                      onPressed: _share,
                      icon: const Icon(Icons.ios_share),
                      label: Text(l.share),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
