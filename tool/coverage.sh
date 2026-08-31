#!/bin/sh
#
# What the suite does not reach.
#
# Deliberately NOT part of `tool/check.sh`, and therefore not a gate. A
# coverage threshold in the pre-commit hook would be answered the way every
# coverage threshold is answered — by writing tests that execute lines rather
# than tests that establish anything — and this project's tests are worth more
# than that. The number is here to be *read*, occasionally, and to turn "we do
# not know what is untested" into a list.
#
# Generated code is excluded. `lib/store/database.g.dart` is 1,883 lines drift
# wrote, and counting it moved the figure by sixteen points while saying
# nothing about anything anybody chose.
#
#   tool/coverage.sh            # the summary, least-covered first
#   tool/coverage.sh --lines lib/metrics/reports.dart
#                               # the uncovered line numbers in one file
#
# Read once on 2026-08-31, at 86.0% of hand-written lib/. The shortfall was
# almost entirely `==`, `hashCode` and `toString` on value types, which is
# where it should be — except that `PracticeGoal`'s equality is what the
# dashboard memo caches on, and nothing had ever compared two of them. That
# gap is closed in `goal_test.dart`; the rest was left alone on purpose.
set -e

cd "$(dirname "$0")/.."

if [ "$1" != "--lines" ]; then
    # The rendered tags are excluded for the same reason CI splits them out:
    # they need a rasteriser whose output is platform-dependent, and coverage
    # is a question about which code ran, not about how it looked.
    echo "==> flutter test --coverage"
    flutter test --coverage --reporter compact \
        --exclude-tags "preview || rendered" >/dev/null
fi

python3 - "$@" <<'PY'
import sys

records = {}
current = None
for raw in open('coverage/lcov.info'):
    line = raw.strip()
    if line.startswith('SF:'):
        current, hits = line[3:], []
    elif line.startswith('DA:') and current:
        number, count = line[3:].split(',')
        hits.append((int(number), int(count)))
    elif line == 'end_of_record' and current:
        records[current] = hits
        current = None

# Generated code is not a decision anybody made, so it is not a decision
# anybody can be said to have left untested.
written = {f: h for f, h in records.items() if not f.endswith('.g.dart')}

if len(sys.argv) > 2 and sys.argv[1] == '--lines':
    want = sys.argv[2]
    for path, hits in written.items():
        if path.endswith(want):
            missed = [n for n, c in hits if c == 0]
            print(f'{want}: {len(missed)} uncovered')
            print('  ' + ', '.join(str(n) for n in missed))
            break
    else:
        print(f'no coverage record for {want}')
    raise SystemExit

covered = sum(1 for h in written.values() for _, c in h if c > 0)
total = sum(len(h) for h in written.values())
print(f'\nhand-written lib/: {covered}/{total} = {100 * covered / total:.1f}%')
print('(generated .g.dart excluded)\n')

rows = []
for path, hits in written.items():
    if not hits:
        continue
    hit = sum(1 for _, c in hits if c > 0)
    name = path.split('/lib/')[-1] if '/lib/' in path else path
    rows.append((hit / len(hits), len(hits) - hit, name, hit, len(hits)))

for ratio, missed, name, hit, count in sorted(rows)[:15]:
    print(f'  {100 * ratio:5.1f}%  {missed:4d} unreached  {name}  ({hit}/{count})')
PY
