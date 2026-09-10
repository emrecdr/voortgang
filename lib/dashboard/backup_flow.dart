import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../export/export_service.dart';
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
  /// Once, not twice: this one is checked immediately by trying to open the
  /// file, so a typo answers itself.
  /// Takes only a [BuildContext], as [askForNewPassphrase] does.
  ///
  /// It used to take a title, a body and an action label for its one caller,
  /// which passed `l.restore` for two of the three — parameters that promise
  /// a reusable dialog and deliver one configuration, with the same string
  /// written twice for somebody to later "fix" into a divergence. The dialog
  /// already reads its other two labels out of the bundle; these are read the
  /// same way.
  static Future<String?> askForPassphrase(BuildContext context) =>
      showDialog<String>(
        context: context,
        builder: (_) => const _PassphraseDialog(),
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

  /// Null until the parent has tried once.
  ///
  /// Validating on every keystroke would put "those two do not match" under a
  /// field they are still halfway through typing, which is the one message
  /// guaranteed to be true at that moment and useless.
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  void _submit() {
    final l = AppLocalizations.of(context)!;
    final value = _first.text;
    if (value.length < BackupFlow.minimumPassphrase) {
      setState(() => _error = l.passphraseTooShort);
      return;
    }
    if (value != _second.text) {
      setState(() => _error = l.passphraseMismatch);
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
              obscureText: true,
              decoration: InputDecoration(
                labelText: l.passphrase,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: Gap.inner),
            TextField(
              controller: _second,
              obscureText: true,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l.passphraseAgain,
                border: const OutlineInputBorder(),
                errorText: _error,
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
  const _PassphraseDialog();

  @override
  State<_PassphraseDialog> createState() => _PassphraseDialogState();
}

class _PassphraseDialogState extends State<_PassphraseDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_controller.text.isEmpty) return;
    Navigator.of(context).pop(_controller.text);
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
              obscureText: true,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l.passphrase,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.notNow),
        ),
        FilledButton(onPressed: _submit, child: Text(l.restore)),
      ],
    );
  }
}

/// Where a backup is written before it is handed to the share sheet.
///
/// Dated rather than fixed, so making a second one does not silently replace
/// the first — a parent with two phones, or one who backs up before each
/// change, ends up with two files rather than one they have to trust.
///
/// Built by [ExportService.filenameFor] rather than beside it. Both land in
/// the same directory — `_backUp` writes through the same service the exports
/// do — so two spellings of "dated filename" meant two naming conventions in
/// one folder, and the ISO-order argument that method makes held for only one
/// of them.
String backupFilename(DateTime now) => ExportService.filenameFor(
      generatedAt: now,
      extension: StoreBackup.extension,
    );
