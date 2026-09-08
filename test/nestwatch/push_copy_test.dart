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
    expect(PushResult.values, hasLength(9));

    for (final result in PushResult.values) {
      // Every one must be reachable without throwing. A `switch` missing a
      // case throws at runtime rather than returning null.
      expect(() => sentenceFor(result), returnsNormally,
          reason: '${result.name} is not handled');
    }
  });

  test('nothing quiet is quiet by accident', () {
    // Exactly four results say something. If a fifth starts to, that is a
    // decision about interrupting a parent and should be made on purpose.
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
}
