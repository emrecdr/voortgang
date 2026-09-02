import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../store/database.dart';
import 'earned.dart';
import 'nestwatch_client.dart';
import 'nestwatch_session_store.dart';
import 'pair_invite.dart';

/// Link this app to the household's Nestwatch, and set how much practice earns
/// PC time.
///
/// **Paste, not scan.** Nestwatch prints the pairing link as text *and* as a QR
/// code, and a camera would be the nicer phone gesture — but it costs a camera
/// permission, a scanner dependency that opens its own socket (the class
/// `MOBILE-APP.md` warns a pinning audit must clear), and store paperwork on a
/// monitoring app. The link is already on screen next to the QR, so pasting
/// asks for nothing new. A scanner can be added later without changing
/// anything below it.
///
/// The link carries the certificate fingerprint in its `#fp=` fragment, so
/// linking is *verified* first contact rather than trust-on-first-use — which
/// is why [PairInvite] refuses a link without one rather than falling back to
/// asking a human to compare 64 hex characters.
///
/// **What this screen deliberately does not offer** is the reward. How many
/// minutes practice earns is set on the PC, per integration, because a phone
/// that is lost or spoofed must not be able to choose its own reward. This
/// screen sets only the bar — how much practice counts as enough — which is a
/// fact about the child's day and belongs where the practice data is.
class NestwatchDialog extends StatefulWidget {
  const NestwatchDialog({
    super.key,
    required this.database,
    this.sessions,
  });

  final AppDatabase database;

  /// Where the Nestwatch session cookie is kept. Injected so a widget test can
  /// supply a fake — the real one reaches `flutter_secure_storage`, which has
  /// no platform implementation under `flutter test` and throws. The same seam
  /// [SecureSessionStore] offers, for the same reason.
  final NestwatchSessionStore? sessions;

  @override
  State<NestwatchDialog> createState() => _NestwatchDialogState();
}

class _NestwatchDialogState extends State<NestwatchDialog> {
  final _link = TextEditingController();
  late final PreferencesStore _preferences = PreferencesStore(widget.database);
  late final NestwatchSessionStore _sessions =
      widget.sessions ?? NestwatchSessionStore();

  ({String authority, String fingerprint})? _paired;
  int? _questions;
  bool _busy = false;
  String? _error;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final paired = await _preferences.nestwatchPairing();
    final questions = await _preferences.earnQuestions();
    if (!mounted) return;
    setState(() {
      _paired = paired;
      _questions = questions ?? EarnedProgress.defaultQuestions;
      _loaded = true;
    });
  }

  /// Redeems the pasted link, keeps the session cookie, and records the pairing.
  ///
  /// The cookie is proof the token was accepted: `GET /p/{token}` redirects
  /// either way — Nestwatch does that so a guesser cannot tell a live pairing
  /// from a dead one — so a returned cookie is the only signal that it worked.
  Future<void> _linkNestwatch() async {
    final l = AppLocalizations.of(context)!;
    final invite = PairInvite.parse(_link.text);
    if (invite == null) {
      setState(() => _error = l.nestwatchBadLink);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? cookie;
    try {
      cookie = await NestwatchClient(
        authority: invite.authority,
        fingerprint: invite.fingerprint,
      ).redeemPairing(invite.token);
    } catch (_) {
      // The type is not inspected and never shown: an unreachable server, a
      // refused token and a certificate that did not match the pin all mean
      // the same thing to a parent — ask Nestwatch for a fresh link.
      cookie = null;
    }
    if (!mounted) return;
    if (cookie == null) {
      setState(() {
        _busy = false;
        _error = l.nestwatchLinkRefused;
      });
      return;
    }
    await _sessions.save(cookie);
    await _preferences.setNestwatchPairing(
      authority: invite.authority,
      fingerprint: invite.fingerprintHex,
    );
    if (!mounted) return;
    _link.clear();
    setState(() => _busy = false);
    await _load();
    if (mounted) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(l.nestwatchLinkedNow)));
    }
  }

  /// Forgets the pairing and the cookie together.
  ///
  /// Both, because either alone is a half-linked state: a stored address with
  /// no cookie authenticates nothing, and a cookie with no address has nowhere
  /// to go. `setNestwatchPairing(null)` also clears the granted-on day, so a
  /// later link to a *different* machine does not inherit today's record.
  Future<void> _unlink() async {
    setState(() => _busy = true);
    await _sessions.clear();
    await _preferences.setNestwatchPairing();
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final paired = _paired;

    return AlertDialog(
      title: Text(l.nestwatchTitle),
      content: !_loaded
          ? const SizedBox(
              height: 64, child: Center(child: CircularProgressIndicator()))
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.nestwatchExplain),
                  const SizedBox(height: 16),
                  Text(
                    paired == null
                        ? l.nestwatchNotLinked
                        : l.nestwatchLinked(paired.authority),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  if (paired == null) ...[
                    TextField(
                      controller: _link,
                      enabled: !_busy,
                      minLines: 1,
                      maxLines: 3,
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: l.nestwatchPasteLink,
                        errorText: _error,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ] else ...[
                    _QuestionsField(
                      value: _questions ?? EarnedProgress.defaultQuestions,
                      label: l.nestwatchQuestionsNeeded,
                      enabled: !_busy,
                      onChanged: (value) async {
                        setState(() => _questions = value);
                        await _preferences.setEarnRule(questions: value);
                      },
                    ),
                  ],
                ],
              ),
            ),
      actions: [
        if (_loaded && paired != null)
          TextButton(
            onPressed: _busy ? null : _unlink,
            child: Text(l.nestwatchUnlink),
          ),
        if (_loaded && paired == null)
          FilledButton(
            onPressed: _busy ? null : _linkNestwatch,
            child: Text(l.nestwatchLink),
          ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }
}

/// The practice bar, as a stepper rather than a free text field.
///
/// A number a parent picks from a small range does not need a keyboard, and a
/// stepper cannot produce the states a text field can — empty, negative,
/// "twenty". The bounds are the ones [EarnedProgress] treats as meaningful:
/// one question is a bar that anything clears, and eighty is well past a
/// day's honest homework.
class _QuestionsField extends StatelessWidget {
  const _QuestionsField({
    required this.value,
    required this.label,
    required this.enabled,
    required this.onChanged,
  });

  final int value;
  final String label;
  final bool enabled;
  final ValueChanged<int> onChanged;

  static const int _min = 1;
  static const int _max = 80;
  static const int _step = 5;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label)),
        IconButton(
          tooltip: '-$_step',
          onPressed: enabled && value > _min
              ? () => onChanged((value - _step).clamp(_min, _max))
              : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        SizedBox(
          width: 40,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton(
          tooltip: '+$_step',
          onPressed: enabled && value < _max
              ? () => onChanged((value + _step).clamp(_min, _max))
              : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}
