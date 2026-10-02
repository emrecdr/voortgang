import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/nestwatch/practice_push.dart';
import 'package:voortgang/nestwatch/push_copy.dart';

import '../support/localised.dart';

/// What a parent is told after a push, and — mostly — what they are not.
///
/// This lived in `main.dart` as three decisions: a `switch` with a `_ => null`
/// wildcard, an early return on anything that was not `granted`, and then the
/// granted sentence. One value decided three times, inside a widget, where no
/// test could reach it. Six of the eight results fell through the wildcard.
void main() {
  final l = stringsFor();

  String? sentenceFor(PushResult result, {int? minutes}) =>
      earnedTimeSentence(l, PushReport(result, grantedMinutes: minutes));

  group('what is said', () {
    test('a grant states the minutes Nestwatch reported', () {
      expect(sentenceFor(PushResult.granted, minutes: 25),
          'Earned 25 minutes of PC time');
    });

    test('a grant with no figure loses the number rather than inventing one',
        () {
      // The reward is configured on the PC, so the only honest number is the
      // one that came back. A default here once announced thirty minutes
      // whatever was granted.
      expect(sentenceFor(PushResult.granted), 'Earned PC time');
    });

    test('zero minutes is a figure, not an absence', () {
      // `null` means the server said nothing; `0` means it said zero. The
      // distinction is the whole reason `grantedMinutes` is nullable, and a
      // `minutes ?? …` would have collapsed it.
      expect(sentenceFor(PushResult.granted, minutes: 0),
          'Earned 0 minutes of PC time');
    });

    test('the unpaired refusal does not assume a phone', () {
      // The app runs on a Mac as much as a phone — U5 made the keychain copy
      // device-neutral for the same reason, and this sentence was missed.
      final unpaired = sentenceFor(PushResult.needsPairing)!;
      expect(unpaired, contains('this device'));
      expect(unpaired, isNot(contains('phone')));
    });

    test('the two fixable refusals name different remedies', () {
      final off = sentenceFor(PushResult.notConfigured);
      final unpaired = sentenceFor(PushResult.needsPairing);

      expect(off, isNotNull);
      expect(unpaired, isNotNull);
      // The point of keeping them apart: a parent sent to the wrong one finds
      // a switch already in the right position and no reason to doubt it.
      expect(off, isNot(unpaired));
      expect(off, contains('Nestwatch'));
      expect(unpaired, contains('link'));
    });
  });

  group('when the two bars disagree', () {
    // A push goes only once this app's own bar is met — so the header has
    // just said "Enough practice for PC time today" — and nestwatch answered
    // that its rungs want more. Silence would leave that sentence standing
    // over a PC that added nothing.
    test('the parent hears that the PC wants more', () {
      final sentence = sentenceFor(PushResult.belowThreshold)!;
      expect(sentence, contains('PC'));
      expect(sentence, contains('more'));
    });

    test('unless the work opened the gate, when the PC is open', () {
      // The same answer from nestwatch, over a PC the work unlocked.
      // "The PC asks for more" there would send a parent to make the child
      // practise for nothing.
      final sentence = sentenceFor(PushResult.gateOpened)!;
      expect(sentence, contains('unlocked'));
      expect(sentence, isNot(sentenceFor(PushResult.belowThreshold)));
    });
  });

  group('what is not said', () {
    // Silence is a real answer and most results take it. Each of these is
    // documented as silent on `PushResult` itself; this is that intent made
    // executable rather than restated.
    for (final quiet in const {
      PushResult.notYetEarned: 'the day is simply not over',
      PushResult.alreadyGrantedToday: 'not news; the minutes are already there',
      PushResult.unreached: 'nothing a parent can act on from the phone',
      PushResult.notGrantedToday: 'an idempotency replay across midnight',
      PushResult.notUnderstood: 'no remedy to name',
      PushResult.dailyCapReached: 'no more minutes today, and nothing to fix',
    }.entries) {
      test('${quiet.key.name} says nothing — ${quiet.value}', () {
        expect(sentenceFor(quiet.key), isNull);
      });
    }
  });

  test('every result is decided, and none by a wildcard', () {
    // The guard on the group above. Two things could make it vacuous: a new
    // `PushResult` that nobody added a case for, and a `_ =>` wildcard put
    // back to silence the analyzer when that happens.
    //
    // The first is already a compile error — verified by adding a ninth case
    // and watching `non_exhaustive_switch_expression` fire — so this asserts
    // the count, which is what tells a reader the list below is complete.
    // Eleven since 2026-09-29: `belowThreshold` and `dailyCapReached` came
    // with nestwatch's counts contract, each decided on purpose above. Twelve
    // since 2026-10-03: `gateOpened`, read back after a `below_threshold`.
    expect(PushResult.values, hasLength(12));

    for (final result in PushResult.values) {
      // Every one must be reachable without throwing. A `switch` missing a
      // case throws at runtime rather than returning null.
      expect(() => sentenceFor(result), returnsNormally,
          reason: '${result.name} is not handled');
    }
  });

  test('nothing quiet is quiet by accident', () {
    // Exactly six results say something. If a seventh starts to, that is a
    // decision about interrupting a parent and should be made on purpose —
    // as the fifth, `belowThreshold`, was on 2026-09-29, and the sixth,
    // `gateOpened`, on 2026-10-03.
    //
    // The fourth is [PushResult.grantedForYesterday], and it speaks for the
    // same reason [PushResult.granted] does: the child did the work and the
    // minutes have landed. It is a separate case rather than the same one
    // because the sentence must not say "today" about last night — this
    // screen's whole worth is that it does not claim things a parent may
    // know to be false.
    final speaking = PushResult.values
        .where((r) => sentenceFor(r, minutes: 25) != null)
        .toSet();

    expect(speaking, {
      PushResult.granted,
      PushResult.grantedForYesterday,
      PushResult.belowThreshold,
      PushResult.gateOpened,
      PushResult.notConfigured,
      PushResult.needsPairing,
    });
  });

  test('a late grant names the day rather than implying today', () {
    // The distinction the separate case exists for. Both sentences report the
    // same minutes on the same budget; only one of them would be a lie about
    // when the child practised.
    final today = sentenceFor(PushResult.granted, minutes: 25);
    final late = sentenceFor(PushResult.grantedForYesterday, minutes: 25);

    expect(late, isNot(today));
    expect(late, contains('25'));
    expect(late, contains('Yesterday'));
    expect(today, isNot(contains('Yesterday')));
  });

  group('what can be done about it, from here', () {
    // **A sentence that tells the parent to do something needs a door.**
    // "Link this device to Nestwatch again" arrived as a snack bar with
    // nothing to press, gone after four seconds, while the dialog that does
    // it sat two taps away in a menu. The same defect as the expired-session
    // strip (`7d14735`), in the other place this app gives instructions.
    SnackBar? barFor(PushResult result, {VoidCallback? onLink}) =>
        earnedTimeSnackBar(l, PushReport(result), onLink: onLink ?? () {});

    test('the unpaired refusal offers the linking, and it goes there', () {
      var opened = 0;
      final bar = barFor(PushResult.needsPairing, onLink: () => opened++);

      expect(bar!.action?.label, 'Link');
      bar.action!.onPressed();
      expect(opened, 1);
    });

    test('and can be put away without doing it', () {
      // An action makes the bar persist until acted on or dismissed — the
      // SDK's own rule, so a parent who reads slowly is not raced by it. On a
      // Mac there is no swipe, so dismissing needs a control of its own.
      expect(barFor(PushResult.needsPairing)!.showCloseIcon, isTrue);
    });

    test('a remedy that lives on the PC offers nothing here', () {
      // "Switch the integration on in Nestwatch" is done on the PC. A button
      // here would open a dialog with nothing in it that helps.
      final bar = barFor(PushResult.notConfigured);
      expect(bar, isNotNull);
      expect(bar!.action, isNull);
    });

    test('good news offers nothing either', () {
      expect(barFor(PushResult.granted)!.action, isNull);
    });

    test('and silence stays silence', () {
      expect(barFor(PushResult.notYetEarned), isNull);
    });
  });
}
