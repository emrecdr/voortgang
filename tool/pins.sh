#!/bin/sh
#
# How old the claims about the outside world are.
#
# **This exists because of a premise that went stale without anyone noticing.**
# Phase 8 deferred encryption at rest on a written reason — SQLCipher "costs a
# CocoaPods pod on Apple platforms" — that had already stopped being true when
# it was written. `package:sqlite3` had moved to build hooks, this project was
# already past the version threshold, and the document went on being
# persuasive. Phase 9 found it by trying the thing rather than by reading
# about it.
#
# Every guard in `test/` catches two representations *inside* this repository
# disagreeing. None of them can catch a claim about the world outside it, and
# none of them ever will: a test has no network, and one that needed a network
# would be a test that fails on a train.
#
# So the job splits. `pubspec_matches_spec_test.dart` holds the *form* — every
# exact pin says when somebody last checked, and what would make checking
# worthwhile again — and this prints the *age*, which is the part only a
# calendar knows. Deliberately not in `tool/check.sh`: an age is not a
# failure, and a gate that turned into one on an arbitrary Tuesday would be
# ignored within a month.
#
#   tool/pins.sh            # ages only, offline
#   tool/pins.sh --remote   # also ask pub.dev what is newer
#
# Read it when a phase starts. An exact pin is a claim that the newer version
# is unusable, and that is exactly the kind of claim that quietly expires.
set -e

cd "$(dirname "$0")/.."

REMOTE=""
if [ "$1" = "--remote" ]; then
    REMOTE=1
    # Written to a file rather than piped, so the python below can read it
    # without caring whether the network answered.
    flutter pub outdated --no-dev-dependencies > .dart_tool/pins_outdated.txt 2>&1 || true
fi

REMOTE="$REMOTE" python3 - <<'PY'
import os
import re
import datetime

pubspec = open('pubspec.yaml').read()

# An exact pin is a dependency whose constraint starts with a digit: `^1.2.3`
# floats and needs no essay, `1.2.3` is a decision to stop.
pins = [
    (m.group(1), m.group(2))
    for m in re.finditer(r'^  ([a-z_0-9]+): ([0-9][^\s]*)\s*$', pubspec, re.M)
]

def comment_above(name):
    """The contiguous run of `#` lines directly above a pin."""
    at = pubspec.index(f'\n  {name}:')
    lines = pubspec[:at].split('\n')
    block = []
    for line in reversed(lines):
        if line.strip().startswith('#') or not line.strip():
            block.append(line)
        else:
            break
    return '\n'.join(reversed(block))

CHECKED = re.compile(
    r'(?:checked|re-?examined|verified|re-?checked|confirmed)'
    r'[^.\n]{0,60}?\b(20\d{2}-\d{2}-\d{2})\b',
    re.I,
)

today = datetime.date.today()
newer = {}
if os.environ.get('REMOTE'):
    try:
        for line in open('.dart_tool/pins_outdated.txt'):
            parts = line.split()
            if len(parts) >= 4 and parts[0].rstrip('*') in dict(pins):
                newer[parts[0].rstrip('*')] = parts[-1]
    except OSError:
        pass

print()
print('exact pins, oldest check first')
print('-' * 64)

rows = []
for name, version in pins:
    comment = comment_above(name)
    dates = sorted(CHECKED.findall(comment))
    if dates:
        last = datetime.date.fromisoformat(dates[-1])
        rows.append(((today - last).days, name, version, dates[-1]))
    else:
        # The test forbids this, so reaching it means the test was skipped or
        # the convention changed without it.
        rows.append((10**6, name, version, 'never'))

for age, name, version, when in sorted(rows, reverse=True):
    age_text = 'never checked' if when == 'never' else f'{age:4d} days ago'
    extra = f'   newest: {newer[name]}' if name in newer else ''
    print(f'  {name:<26} {version:<10} checked {when}  ({age_text}){extra}')

print()
print('An exact pin is a claim that the newer version is unusable.')
print('The claim has a date; the world does not stop for it.')
if not os.environ.get('REMOTE'):
    print('Run with --remote to see what has been released since.')
print()
PY
