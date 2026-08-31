#!/bin/sh
#
# Everything that has to be true before a change is worth keeping.
#
# One script rather than a list of commands in two places. The pre-commit hook
# in `tool/hooks/` calls it and so does `.github/workflows/ci.yml`, so the
# local gate and the remote gate cannot drift into checking different things —
# which is the same defect class this project's tests were written to catch,
# applied to the tests themselves.
#
# Any arguments are passed through to `flutter test`, which is how CI runs the
# golden harness on one platform and everything else on another:
#
#   tool/check.sh                        # everything
#   tool/check.sh --exclude-tags preview # everything but the goldens
#   tool/check.sh --tags preview         # only the goldens
#
set -e

cd "$(dirname "$0")/.."

echo "==> flutter analyze"
flutter analyze

echo "==> flutter test $*"
# Compact rather than the default: outside a terminal `flutter test`
# prints a line per test, which buries a failure under 900 passes in a
# hook's output and in a CI log alike.
flutter test --reporter compact "$@"
