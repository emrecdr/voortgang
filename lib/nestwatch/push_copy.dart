import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'practice_push.dart';

/// What to tell the parent about a push attempt, or null to say nothing.
///
/// **One decision in one place, and exhaustive on purpose.** This lived in
/// `main.dart` as three: a `switch` with a `_ => null` wildcard for the two
/// failures worth interrupting for, then an early return on anything that was
/// not [PushResult.granted], then the granted sentence. One value decided
/// three times, in a widget, where no test could reach it.
///
/// The wildcard is the part that mattered. `PracticePush` maps
/// `GrantOutcomeKind` with every case spelled out, and says why: "A sixth
/// outcome is now a compile error here instead", because reading the flags by
/// hand produced the same bug twice. The *reporting* side then threw that away
/// — a ninth [PushResult] would have compiled, and said nothing to the parent,
/// silently. Every case is named below, and the ones that stay quiet say so.
///
/// Silence is a real answer here and most cases take it. An unreachable PC is
/// not something a parent can act on from the phone, and the next sync retries;
/// a day already granted is not news. Only the two remedies a parent can apply
/// in under a minute interrupt, plus the good news they would otherwise learn
/// by walking over to the PC.
///
/// Takes the bundle as a parameter rather than reading a `BuildContext`, for
/// the reason `format/copy.dart` does: a sentence is not a widget, and this way
/// a test can ask for it in either language without pumping anything.
String? earnedTimeSentence(AppLocalizations l, PushReport report) =>
    switch (report.result) {
      // **Nestwatch's figure, never this app's.** The reward is configured on
      // the PC, per integration, so the only honest number is the one the grant
      // came back with — and when it came back without one the sentence loses
      // its number rather than borrowing a default. This once read a local
      // `earnMinutes()` that nothing ever set, and announced thirty minutes
      // whatever was granted.
      PushResult.granted => switch (report.grantedMinutes) {
          final int minutes => l.earnedTimeGranted(minutes),
          null => l.earnedTimeGrantedUnknown,
        },

      // The same good news, with the day named. A grant for practice that
      // finished last night lands on today's budget — the wire cannot express
      // a grant for a past day — so a sentence reading "practised today"
      // would be telling a parent something they may know to be false, on the
      // one screen whose whole worth is that it does not do that.
      PushResult.grantedForYesterday => switch (report.grantedMinutes) {
          final int minutes => l.earnedTimeGrantedYesterday(minutes),
          null => l.earnedTimeGrantedYesterdayUnknown,
        },

      // The two failures worth interrupting for: the child did the work, and
      // the PC said no in a way the parent can undo in under a minute.
      //
      // Separate sentences because they have separate remedies, and a parent
      // sent to the wrong one finds a switch already in the right position and
      // no reason to doubt the message. Nestwatch `8d5f5c3` made every pairing
      // that predates it fail closed, so "link again" is the state an upgraded
      // household lands in — and under one shared message it would have read as
      // "switch it on", forever.
      PushResult.notConfigured => l.earnedTimeNotConfigured,
      PushResult.needsPairing => l.earnedTimeNeedsPairing,

      // The two bars disagree: this app's was met — the header has just said
      // so — and nestwatch's rungs want more. See `PushResult.belowThreshold`.
      PushResult.belowThreshold => l.earnedTimeBelowThreshold,

      // The same "not yet", over a PC the work did unlock. Said, because the
      // sentence above would be false here and the header has just said
      // "enough practice".
      PushResult.gateOpened => l.earnedTimeGateOpened,

      // Nothing happened that a parent did not already know or cannot act on.
      // Each of these is silent in `PushResult`'s own documentation; this is
      // that intent made executable rather than restated.
      PushResult.notYetEarned => null,
      PushResult.alreadyGrantedToday => null,
      PushResult.unreached => null,
      PushResult.notGrantedToday => null,
      PushResult.notUnderstood => null,
      PushResult.dailyCapReached => null,
    };

/// [earnedTimeSentence] as the snack bar that says it, or null to say nothing.
///
/// **One outcome carries an action, because one outcome's remedy is here.**
/// [PushResult.needsPairing] tells the parent to link this device to
/// Nestwatch again, and the dialog that does that is in this app — so the
/// sentence arrives with [onLink] behind a Link button, instead of as four
/// seconds of text pointing at a menu. Reported as the same defect as the
/// expired-session strip on 2026-09-26: an instruction with no door.
///
/// [PushResult.notConfigured] gets no action on purpose. Its remedy is a
/// switch on the PC, and a button here would open a dialog with nothing in it
/// that helps.
///
/// With an action the SDK keeps the bar up until it is used or dismissed, so
/// [SnackBar.showCloseIcon] is on for exactly those bars: a Mac has no swipe
/// to dismiss one with.
SnackBar? earnedTimeSnackBar(
  AppLocalizations l,
  PushReport report, {
  required VoidCallback onLink,
}) {
  final sentence = earnedTimeSentence(l, report);
  if (sentence == null) return null;
  final linkable = report.result == PushResult.needsPairing;
  return SnackBar(
    content: Text(sentence),
    action: linkable
        ? SnackBarAction(label: l.nestwatchLink, onPressed: onLink)
        : null,
    showCloseIcon: linkable,
  );
}
