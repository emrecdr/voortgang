import 'dart:io';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../export/export_service.dart';
import '../metrics/time_buckets.dart';
import '../store/store_backup.dart';
import 'theme.dart';

/// The two screens either side of [StoreBackup]: asking for a passphrase, and
/// saying what happened.
///
/// Its own file rather than more of `dashboard_screen.dart` or `main.dart`,
/// both of which the audit already calls too big. Nothing here knows where the
/// store is or how a file is shared — the composition root passes those in —
/// so this stays testable by pumping a dialog rather than by having a
/// database and a keystore.
class BackupFlow {
  BackupFlow._();

  /// The shortest passphrase the dialog will accept.
  ///
  /// Eight, and not a strength meter. This locks a file a parent keeps in
  /// their own storage, not a login anybody can hammer at over a network; the
  /// cipher's own PBKDF2 is what makes a short one expensive to attack. A
  /// meter here would be theatre with a rejection attached.
  static const int minimumPassphrase = 8;

  /// Asks for a passphrase twice and returns it, or null if the parent
  /// backed out.
  ///
  /// Twice, because there is no way to check it later: the passphrase is not
  /// stored, so a typo becomes a file nobody can open, discovered on the day
  /// it was needed. Confirming is the only defence available.
  static Future<String?> askForNewPassphrase(BuildContext context) =>
      showDialog<String>(
        context: context,
        builder: (_) => const _NewPassphraseDialog(),
      );

  /// Asks for the passphrase an existing backup was locked with.
  ///
  /// Once, not twice: this one is checked by trying to open the file, so a
  /// typo answers itself.
  ///
  /// [opens] is that check, asked before the dialog closes, so a passphrase
  /// it refuses is said in place and can be retyped — rather than in a
  /// snackbar after the dialog has gone, which meant picking the file again
  /// from the start. Its labels come from the bundle, as the other dialog's
  /// do, rather than from a caller that has only one configuration of them.
  static Future<String?> askForPassphrase(
    BuildContext context, {
    required Future<bool> Function(String passphrase) opens,
  }) =>
      showDialog<String>(
        context: context,
        builder: (_) => _PassphraseDialog(opens: opens),
      );
}

/// Two fields and the warning, because the passphrase cannot be recovered.
class _NewPassphraseDialog extends StatefulWidget {
  const _NewPassphraseDialog();

  @override
  State<_NewPassphraseDialog> createState() => _NewPassphraseDialogState();
}

class _NewPassphraseDialogState extends State<_NewPassphraseDialog> {
  final _first = TextEditingController();
  final _second = TextEditingController();
  final _secondFocus = FocusNode();

  /// Each field's own complaint, under the field it is about, and null until
  /// the parent has tried once.
  ///
  /// Validating on every keystroke would put "those two do not match" under a
  /// field they are still halfway through typing, which is the one message
  /// guaranteed to be true at that moment and useless.
  String? _tooShort;
  String? _mismatch;
  bool _shown = false;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    _secondFocus.dispose();
    super.dispose();
  }

  void _submit() {
    final l = AppLocalizations.of(context)!;
    final value = _first.text;
    final tooShort = value.length < BackupFlow.minimumPassphrase;
    final mismatch = !tooShort && value != _second.text;
    if (tooShort || mismatch) {
      setState(() {
        _tooShort = tooShort ? l.passphraseTooShort : null;
        _mismatch = mismatch ? l.passphraseMismatch : null;
      });
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l.backUp),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.backUpExplain),
            const SizedBox(height: Gap.section),
            TextField(
              controller: _first,
              autofocus: true,
              obscureText: !_shown,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _secondFocus.requestFocus(),
              decoration: InputDecoration(
                labelText: l.passphrase,
                border: const OutlineInputBorder(),
                // The rule as a hint until it is broken, then as the error,
                // in the same place: under the field it is about.
                helperText: l.passphraseTooShort,
                errorText: _tooShort,
                suffixIcon: _Reveal(
                  shown: _shown,
                  onPressed: () => setState(() => _shown = !_shown),
                ),
              ),
            ),
            const SizedBox(height: Gap.inner),
            TextField(
              controller: _second,
              focusNode: _secondFocus,
              obscureText: !_shown,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l.passphraseAgain,
                border: const OutlineInputBorder(),
                errorText: _mismatch,
              ),
            ),
            const SizedBox(height: Gap.section),
            // The same strip the rest of the app uses for something the
            // parent has to take in, rather than a fourth kind of notice.
            Interrupt.panel(
              icon: Icons.error_outline,
              text: l.passphraseWarning,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.notNow),
        ),
        FilledButton(onPressed: _submit, child: Text(l.backUp)),
      ],
    );
  }
}

/// One field, for a passphrase the file itself will check.
class _PassphraseDialog extends StatefulWidget {
  const _PassphraseDialog({required this.opens});

  final Future<bool> Function(String passphrase) opens;

  @override
  State<_PassphraseDialog> createState() => _PassphraseDialogState();
}

class _PassphraseDialogState extends State<_PassphraseDialog> {
  final _controller = TextEditingController();
  bool _checking = false;
  bool _shown = false;
  String? _refused;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final value = _controller.text;
    if (value.isEmpty || _checking) return;
    setState(() {
      _checking = true;
      _refused = null;
    });
    bool ok;
    try {
      ok = await widget.opens(value);
    } catch (_) {
      // Not a refusal. Handed on, so the restore that follows reports what
      // went wrong the way every other failure is reported, by type.
      ok = true;
    }
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _checking = false;
        _refused = AppLocalizations.of(context)!.restoreWrongPassphrase;
      });
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l.restore),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.restoreExplain),
            const SizedBox(height: Gap.section),
            TextField(
              controller: _controller,
              autofocus: true,
              obscureText: !_shown,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l.passphrase,
                border: const OutlineInputBorder(),
                errorText: _refused,
                suffixIcon: _Reveal(
                  shown: _shown,
                  onPressed: () => setState(() => _shown = !_shown),
                ),
              ),
            ),
            // The check stretches the passphrase — a quarter of a second or
            // more — and a dialog that sat still for it would read as a
            // press that missed.
            if (_checking) ...[
              const SizedBox(height: Gap.inner),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.notNow),
        ),
        FilledButton(
          onPressed: _checking ? null : _submit,
          child: Text(l.restore),
        ),
      ],
    );
  }
}

/// Shows or hides what was typed, in a field for a passphrase nobody can
/// recover — where a typo costs the backup.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.shown, required this.onPressed});

  final bool shown;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return IconButton(
      tooltip: shown ? l.hidePassphrase : l.showPassphrase,
      icon: Icon(shown ? Icons.visibility_off : Icons.visibility),
      onPressed: onPressed,
    );
  }
}

/// Where a backup is written before it is handed to the share sheet.
///
/// Dated rather than fixed, so making a second one does not silently replace
/// the first — a parent with two phones, or one who backs up before each
/// change, ends up with two files rather than one they have to trust.
///
/// Built by [ExportService.filenameFor] rather than beside it, so a backup
/// and an export are named by one convention: two spellings of "dated
/// filename" meant the ISO-order argument that method makes held for only
/// one of them.
String backupFilename(DateTime now) => ExportService.filenameFor(
      generatedAt: now,
      extension: StoreBackup.extension,
    );

/// The last backup, as far as this app can know: the day it was [made] here,
/// and the day one was last [saved] to a folder the parent chose.
///
/// [saved] is null both where none was and where nobody can say: a phone's
/// share sheet ([canSave] false) does not tell where a file ended up.
typedef KeptBackup = ({CalendarDay made, CalendarDay? saved, bool canSave});

/// The newest backup kept among [files], or null for none.
Future<KeptBackup?> lastBackup(ExportService files) async {
  final made = await files.newestKept(StoreBackup.extension);
  if (made == null) return null;
  return (
    made: made,
    saved: await files.newestKept(_savedNote),
    canSave: files.canSave,
  );
}

/// Remembers that a backup was saved outside the app on [at].
///
/// An empty file beside the backups, named by its day as they are, so that
/// [ExportService.newestKept] reads both. The backup is where the parent put
/// it whether or not this can be written, so a failure here is not theirs to
/// hear.
Future<void> rememberSaved(ExportService files, DateTime at) async {
  try {
    final note = await files.fileFor(
        ExportService.filenameFor(generatedAt: at, extension: _savedNote));
    await note.writeAsBytes(const [], flush: true);
  } on FileSystemException {
    // The menu goes on saying what it said.
  }
}

const _savedNote = 'backup-saved-elsewhere';
