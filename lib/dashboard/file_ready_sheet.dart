import 'dart:io';

import 'package:flutter/material.dart';

import '../export/export_service.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';

/// What the app says after it has written a file the parent is meant to keep.
///
/// **A sheet rather than a snackbar, because on Android the file is otherwise
/// unreachable.** Both writers here put their output in the app's documents
/// directory, which `export_service.dart` explains is the only location
/// writable under every platform-and-sandbox combination this project
/// targets — and which on Android is app-private. Nothing outside the app can
/// open it. Share is not a convenience there; it is the only way the file
/// leaves the device.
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
Future<void> showFileReady(
  BuildContext context, {
  required File file,
  required ExportService service,
  required String subject,
}) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (sheetContext) {
      final l = AppLocalizations.of(sheetContext)!;
      final theme = Theme.of(sheetContext);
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
                l.savedFile(file.uri.pathSegments.last),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: Gap.inner),
              Text(
                l.savedFileReach,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: Gap.section),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    // `close`, not `doneSigningIn`. That one is the login
                    // WebView's Done button; borrowing it tied this sheet's
                    // wording to the sign-in flow's in both languages, with
                    // nothing linking the two. `@close` in the ARB says what
                    // it is for: dismissing something that asks nothing.
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: Text(l.close),
                  ),
                  const SizedBox(width: Gap.inner),
                  // Filled, because it is the one that has to happen for the
                  // file to be any use on a phone.
                  FilledButton.icon(
                    onPressed: () async {
                      await service.share(file, subject: subject);
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                      }
                    },
                    icon: const Icon(Icons.ios_share),
                    label: Text(l.share),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
