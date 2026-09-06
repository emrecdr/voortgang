#!/usr/bin/env python3
"""Find widget assertions that can be satisfied by something other than the thing under test.

Two failure modes, both of which shipped green in this repository:

  1. `expect(screenText(tester), contains('X'))` where `X` also appears in a
     *second* localization string that renders on the same screen. The
     assertion is then answered by the wrong widget. This is how "a PC with no
     integration at all says which remedy" guarded nothing for weeks:
     `nestwatchExplain` ends with the same phrase the remedy line was checked
     for, nine lines above it in the same dialog.

  2. `expect(find.textContaining('X'), findsWidgets)` — "one or more" is
     satisfied by any impostor. `findsOneWidget` is self-defending (a second
     match makes the count 2 and fails) and `findsNothing` can only
     false-*fail*, so only the one-or-more matchers are reported.

Neither check can prove a finding: whether two strings actually co-render is a
question about a screen, not about text. Mode 1 in particular flags every
language smoke test, which asserts a Dutch word precisely because any Dutch
word will do. Treat output as candidates and settle each by mutation — delete
the string under test and confirm the assertion goes red.

    python3 tool/audit_screen_assertions.py
"""

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
# One-or-more matchers. findsNWidgets(n) is an exact count and belongs with the safe ones.
LOOSE = re.compile(r"^(findsWidgets|findsAtLeastNWidgets|findsAny)")

TEXT_CONTAINING = re.compile(
    r"expect\(\s*find\.textContaining\(\s*(?P<lit>'(?:[^'\\]|\\.)*')[^;]*?,\s*(?P<m>\w+(?:\(\d+\))?)",
    re.S,
)
EXPECT = re.compile(
    r"expect\(\s*(?P<target>[A-Za-z_][\w.()\[\]' ]*?)\s*,\s*(?P<matcher>[^;]*?)\);", re.S
)
ASSIGNED_FROM_SCREEN = re.compile(r"final\s+(\w+)\s*=\s*screenText\(tester\)")
# `isNot(contains(X))` is the safe direction: a second string carrying X can only
# make it false-FAIL, never false-pass, so the negated form is not reported.
CONTAINS = re.compile(r"contains\('(?P<lit>(?:[^'\\]|\\.){3,})'\)")


def localised_strings():
    """Every user-visible string, per locale, from the .arb files."""
    out = {}
    for arb in sorted((ROOT / "lib" / "l10n").glob("app_*.arb")):
        data = json.loads(arb.read_text())
        out[arb.stem.removeprefix("app_")] = {
            key: value
            for key, value in data.items()
            if not key.startswith("@") and isinstance(value, str)
        }
    return out


def main():
    locales = localised_strings()
    loose, ambiguous = [], []

    for path in sorted((ROOT / "test").rglob("*_test.dart")):
        source = path.read_text()
        rel = path.relative_to(ROOT)

        for match in TEXT_CONTAINING.finditer(source):
            if LOOSE.match(match.group("m")):
                line = source[: match.start()].count("\n") + 1
                loose.append((rel, line, match.group("lit"), match.group("m")))

        # Only files that scrape a whole screen can suffer mode 1.
        if "screenText" not in source:
            continue
        # Scope per test body. Variable names like `text` are reused across
        # tests in a file, and the pure-function tests that sit alongside the
        # widget ones assert on a returned string with no screen involved --
        # both produce false positives when a file is treated as one scope.
        for block in re.split(r"\n  (?=test(?:Widgets)?\()", source):
            offset = source.index(block)
            scraped = set(ASSIGNED_FROM_SCREEN.findall(block))
            for match in EXPECT.finditer(block):
                target = match.group("target").strip()
                if target not in scraped and target != "screenText(tester)":
                    continue
                for lit_match in CONTAINS.finditer(match.group("matcher")):
                    if match.group("matcher")[max(0, lit_match.start() - 6):lit_match.start()] == "isNot(":
                        continue
                    literal = lit_match.group("lit").replace("\\'", "'")
                    line = source[: offset + match.start()].count("\n") + 1
                    for locale, table in locales.items():
                        keys = sorted(k for k, v in table.items() if literal in v)
                        if len(keys) >= 2:
                            ambiguous.append((rel, line, locale, literal, keys))

    print(f"one-or-more matchers on find.textContaining: {len(loose)}")
    for rel, line, literal, matcher in loose:
        print(f"  {rel}:{line}  {literal} + {matcher}")

    print(f"\nscreen-wide `contains` whose literal lives in 2+ strings: {len(ambiguous)}")
    for rel, line, locale, literal, keys in ambiguous:
        print(f"  {rel}:{line}  [{locale}] {literal!r}")
        shown = ", ".join(keys[:6])
        print(f"      satisfiable by {len(keys)}: {shown}{' …' if len(keys) > 6 else ''}")

    # Candidates, not failures — see the module docstring. Never a non-zero exit.
    return 0


if __name__ == "__main__":
    sys.exit(main())
