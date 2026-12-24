import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../store/database.dart';
import 'earned.dart';
import 'nestwatch_client.dart';
import 'nestwatch_session_store.dart';
import 'pair_invite.dart';
import 'pinned_client.dart';
import 'practice_push.dart';
import 'practice_push_factory.dart';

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
    this.clientBuilder,
  });

  /// Identifies the one line that reports what the *stored pairing* is worth,
  /// so a test can read it apart from the rest of the dialog.
  ///
  /// **This exists because a screen-wide `contains` cannot tell two widgets
  /// apart, and one silently did not.** `nestwatchExplain` sits nine lines
  /// above this sentence and ends with `nestwatch pair --integration studygo`.
  /// The test named "a PC with no integration at all says which remedy"
  /// asserted that phrase against `screenText`, so it was satisfied by the
  /// explainer no matter what the remedy line said — verified by deleting the
  /// remedy clause outright and watching the test still pass. It had been
  /// green since the day it was written, guarding nothing.
  ///
  /// A key rather than a longer literal: matching the whole sentence would
  /// pin the copy instead of the widget, and every reword would edit a test
  /// that has no opinion about wording.
  static const scopeSentenceKey = Key('nestwatch-scope-sentence');

  final AppDatabase database;

  /// Where the Nestwatch session cookie is kept. Injected so a widget test can
  /// supply a fake — the real one reaches `flutter_secure_storage`, which has
  /// no platform implementation under `flutter test` and throws. The same seam
  /// [SecureSessionStore] offers, for the same reason.
  final NestwatchSessionStore? sessions;

  /// Builds the client used to redeem a pasted link and to ask what it is
  /// worth. Injected for the same reason [sessions] is, and added when the
  /// dialog gained a decision worth testing: a link carrying the wrong scope
  /// must be refused *before* the cookie is stored, and an untested refusal is
  /// only a comment. Defaults to the real, pinned client.
  final PairingSink Function({
    required String authority,
    required List<int> fingerprint,
    String? sessionCookie,
  })? clientBuilder;

  @override
  State<NestwatchDialog> createState() => _NestwatchDialogState();
}

class _NestwatchDialogState extends State<NestwatchDialog> {
  final _link = TextEditingController();
  late final PreferencesStore _preferences = PreferencesStore(widget.database);
  late final NestwatchSessionStore _sessions =
      widget.sessions ?? NestwatchSessionStore();
  late final _newClient = widget.clientBuilder ?? NestwatchClient.new;

  ({String authority, String fingerprint})? _paired;

  /// What the stored pairing turned out to be allowed to do, once asked.
  ///
  /// Null while the answer is outstanding, which is why the linked line
  /// renders without it rather than waiting: the address is known locally and
  /// instantly, and a settings screen that blocked on a LAN round trip would
  /// look broken on exactly the machine that is switched off.
  PairingScope? _scope;

  /// Whether the pairing row is here and this device's key for it is not —
  /// a backup restored on another device, or a keychain that lost the cookie.
  /// No request can be made without it, so there is no scope to ask about;
  /// and it is not the PC refusing, so it is not
  /// [PairingScopeKind.needsPairing]'s sentence either.
  bool _keyMissing = false;
  int _questions = EarnedProgress.defaultQuestions;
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
      _scope = null;
      _keyMissing = false;
      _questions = questions ?? EarnedProgress.defaultQuestions;
      _loaded = true;
    });
    if (paired != null) unawaited(_checkScope());
  }

  /// Asks the paired Nestwatch what this app's credential is actually allowed
  /// to do, and shows the answer.
  ///
  /// **Why a settings screen makes a network call at all.** Until this, a
  /// pairing that had stopped working was invisible here — the line said
  /// "Linked to 192.168.1.40" because a row existed locally, and the only code
  /// that ever contacted the PC ran *behind the earning bar* in
  /// [PracticePush]. So a dead link announced itself on the first day the
  /// child earned time and not before: a transient snackbar, on the one day it
  /// mattered, instead of on the screen built to answer "is this working".
  /// Nestwatch's scoped pairing made that concrete rather than theoretical —
  /// any session paired before it now fails closed.
  Future<void> _checkScope() async {
    final client = await PracticePushFactory.clientFor<PairingSink>(
      _preferences,
      _sessions,
      build: _newClient,
    );
    if (client == null) {
      if (mounted) setState(() => _keyMissing = true);
      return;
    }
    final scope = await _scopeOf(client);
    await _rememberReward(scope);
    if (!mounted) return;
    setState(() => _scope = scope);
  }

  /// Caches the PC's reward so the dashboard can state the rule offline.
  ///
  /// **Written only when the server actually said a number.** The dashboard
  /// header says "3 of 20 questions towards 25 minutes of PC time", and the
  /// 25 is Nestwatch's figure — the reward is configured on the PC per
  /// integration and this app has never had a right to invent it. So the two
  /// unknowing provider states leave the stored value alone rather than
  /// clearing it: an older Nestwatch, or one that could not be reached,
  /// is not evidence that the reward changed.
  ///
  /// A cache and therefore stale-able. It refreshes whenever this screen is
  /// opened, and nothing depends on it being current — the granted sentence
  /// still quotes what the grant itself returned. The worst case is a header
  /// stating last week's rule until somebody opens this screen.
  Future<void> _rememberReward(PairingScope scope) async {
    if (scope.provider case ProviderInstalled(:final int minutes)) {
      await _preferences.setEarnMinutes(minutes);
    }
  }

  /// [NestwatchClient.sessionScope], with every failure to connect folded into
  /// "nothing answered" — but for another certificate than the pinned one, which
  /// says the link has had its day.
  Future<PairingScope> _scopeOf(PairingSink client) async {
    try {
      return await client.sessionScope(expecting: PracticePush.source);
    } on CertificateMismatch {
      return const PairingScope(PairingScopeKind.needsPairing);
    } catch (_) {
      return const PairingScope(PairingScopeKind.unreached);
    }
  }

  /// Redeems the pasted link, keeps the session cookie, and records the pairing.
  ///
  /// The cookie is proof the token was accepted: `GET /p/{token}` redirects
  /// either way — Nestwatch does that so a guesser cannot tell a live pairing
  /// from a dead one — so a returned cookie is the only signal that it worked.
  /// Puts the clipboard's text in the link field, trimmed — a copied link
  /// often carries a newline — and leaves linking to the button.
  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
    if (text == null || text.isEmpty || !mounted) return;
    setState(() {
      _link.text = text;
      _error = null;
    });
  }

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
      cookie = await _newClient(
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
    // **The link is checked before it is kept, because this is the only moment
    // the answer is cheap to act on.** Nestwatch mints the dashboard link and
    // this app's integration link in the same form — the scope lives in
    // `pairing.json` on the PC and never in the link — so the two are
    // indistinguishable here until the server is asked. A dashboard link
    // stored now would work perfectly and silently carry every capability the
    // parent has on that machine.
    //
    // **Refused only on a definite wrong answer.** `unknown` pairs: an older
    // Nestwatch has no scope to report and an unreachable one has not
    // declined, and a household whose link is fine must not be unable to pair
    // because a verification step could not run. Fail open on the check, fail
    // closed on the answer.
    final scope = await _scopeOf(_newClient(
      authority: invite.authority,
      fingerprint: invite.fingerprint,
      sessionCookie: cookie,
    ));
    if (!mounted) return;
    if (!scope.mayBeStored) {
      // Nothing is saved, so the wrong credential is not kept. The token is
      // spent either way — `GET /p/{token}` is one-use — which is why the
      // message names the command that mints the right one rather than
      // suggesting a retry with the same link.
      setState(() {
        _busy = false;
        _error = l.nestwatchLinkWrongScope;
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

  /// The one line under "Linked to …" that says whether this will work.
  ///
  /// **Takes the whole scope, not just its kind.** A link can be exactly the
  /// right kind and grant nothing, because the integration behind it is
  /// switched off or was never installed on that PC. Told only the kind, this
  /// line says "checked: this link may only add PC time" over such a session,
  /// and the only way to find out otherwise is for a child to clear the bar
  /// and receive nothing.
  ///
  /// The provider only qualifies `ours`. Every other kind has a problem with
  /// the *link*, which is the more urgent framing and the one whose remedy
  /// comes first — telling a parent to switch something on for a link that was
  /// never this app's would send them to the wrong machine.
  ///
  /// A `switch` expression rather than a chain of `if`s for the reason
  /// [GrantOutcome.kind] gives: a fifth scope should stop this compiling, not
  /// fall through to whichever branch happens to be last.
  static String _scopeSentence(AppLocalizations l, PairingScope scope) =>
      switch (scope.kind) {
        PairingScopeKind.ours => switch (scope.provider) {
            // Installed and on, or a build too old to say. Both read as
            // verified, because neither gives a parent anything to do.
            ProviderInstalled(enabled: true) => l.nestwatchScopeVerified,
            ProviderUnstated() => l.nestwatchScopeVerified,
            ProviderInstalled(enabled: false) => l.nestwatchScopeSwitchedOff,
            ProviderAbsent() => l.nestwatchScopeNoIntegration,
          },
        PairingScopeKind.foreign => l.nestwatchScopeWrong,
        PairingScopeKind.needsPairing => l.nestwatchScopeLapsed,
        PairingScopeKind.unreached => l.nestwatchScopeUnreached,
        PairingScopeKind.unknown => l.nestwatchScopeUnknown,
      };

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
                  // Where it stands first. Four sentences on how to pair
                  // stood above "Linked to …" on every visit after pairing,
                  // which is every visit but the first.
                  Text(
                    paired == null
                        ? l.nestwatchNotLinked
                        : l.nestwatchLinked(paired.authority),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  if (paired != null && (_keyMissing || _scope != null)) ...[
                    const SizedBox(height: 4),
                    Text(
                      _keyMissing
                          ? l.nestwatchLinkKeyMissing
                          : _scopeSentence(l, _scope!),
                      key: NestwatchDialog.scopeSentenceKey,
                      // Red for the ones the parent must act on, ordinary
                      // text for the rest. An unreachable PC is not a fault
                      // and must not be dressed as one — see `needsAttention`.
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: _keyMissing || _scope!.needsAttention
                                ? Theme.of(context).colorScheme.error
                                : null,
                          ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (paired == null) ...[
                    // Above the field it explains: how to get the link.
                    Text(l.nestwatchExplain),
                    const SizedBox(height: 16),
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
                        // One press, because on a phone long-pressing a
                        // field to paste a hundred-character link is the
                        // fiddliest step of pairing.
                        suffixIcon: IconButton(
                          tooltip:
                              MaterialLocalizations.of(context).pasteButtonLabel,
                          icon: const Icon(Icons.content_paste),
                          onPressed: _busy ? null : _paste,
                        ),
                      ),
                    ),
                  ] else ...[
                    _QuestionsField(
                      value: _questions,
                      label: l.nestwatchQuestionsNeeded,
                      enabled: !_busy,
                      onChanged: (value) async {
                        setState(() => _questions = value);
                        await _preferences.setEarnQuestions(value);
                      },
                    ),
                    const SizedBox(height: 16),
                    // Last, and quieter: once linked, its first two
                    // sentences are what the bar above means, and the rest
                    // is how pairing was done.
                    Text(
                      l.nestwatchExplain,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant),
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

  /// One, then the multiples of [_step]. Adding and subtracting five went
  /// 20, 15, 10, 5, 1 — and then 6, 11, 16, 21, so once at one the default of
  /// twenty could never be set again. A value stored off the grid snaps to it.
  static int _fewer(int value) => value <= _step
      ? _min
      : (value % _step == 0 ? value - _step : value - value % _step);

  static int _more(int value) =>
      ((value ~/ _step + 1) * _step).clamp(_min, _max);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Row(
      children: [
        Expanded(child: Text(label)),
        IconButton(
          // What the button does, not what is written on it. A tooltip is
          // what a screen reader announces, and "minus five" names a
          // quantity without naming the action — the two here were the last
          // untranslated strings on a parent-facing screen.
          tooltip: l.nestwatchFewerQuestions(_step),
          onPressed: enabled && value > _min
              ? () => onChanged(_fewer(value))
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
          tooltip: l.nestwatchMoreQuestions(_step),
          onPressed: enabled && value < _max
              ? () => onChanged(_more(value))
              : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}
