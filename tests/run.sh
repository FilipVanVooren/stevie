#!/usr/bin/env bash
#
# Stevie test harness - entry point.
#
#   tests/run.sh                    build the default mode, run all cases
#   tests/run.sh 3080 6080          run the cases against those VDP modes
#   tests/run.sh --no-build         skip assembly, use what is in build/bin
#   tests/run.sh editing            run one case file (tests/cases/editing.test.cjs)
#
# Environment:
#   JS99ER_HOME          js99er checkout with its npm dependencies installed
#   STEVIE_TEST_VERBOSE  1 to stream the emulator's own log while tests run
#
set -euo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$TESTS_DIR")"

modes=()
cases=()
build=1

for arg in "$@"; do
    case "$arg" in
        --no-build)      build=0 ;;
        --help | -h)     sed -n '3,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        2480 | 3080 | 6080) modes+=("$arg") ;;
        4880)           printf '\033[1;31m%s\033[0m\n' \
                              "VDP mode 4880 was dropped from the source tree - restore procedure: docs/devs/building.md ('Restoring VDP mode 4880')." >&2
                         exit 1 ;;
        *)               cases+=("$TESTS_DIR/cases/${arg%.test.cjs}.test.cjs") ;;
    esac
done

[ "${#modes[@]}" -gt 0 ] || modes=(3080)
[ "${#cases[@]}" -gt 0 ] || cases=("$TESTS_DIR/cases")

fail() { printf '\033[1;31m%s\033[0m\n' "$*" >&2; exit 1; }
note() { printf '\033[1;33m%s\033[0m\n' "$*"; }

command -v node >/dev/null || fail "node is not on PATH (Node 20 or newer)"

# The emulator lives outside this repository; see tests/README.md.
JS99ER="${JS99ER_HOME:-$(dirname "$(dirname "$ROOT")")/js99er}"
[ -f "$JS99ER/src/app/emulator/classes/ti994a.ts" ] || fail \
    "js99er not found at $JS99ER. Clone it and, if needed, set JS99ER_HOME:
  git clone https://github.com/Rasmus-M/js99er-angular.git '$JS99ER'
  (cd '$JS99ER' && npm install --legacy-peer-deps)"
[ -d "$JS99ER/node_modules/ts-node" ] || fail \
    "js99er dependencies are missing in $JS99ER: (cd '$JS99ER' && npm install --legacy-peer-deps)"
[ -d "$TESTS_DIR/node_modules/jsdom" ] || fail \
    "test dependencies are missing: (cd '$TESTS_DIR' && npm install)"

if [ "$build" -eq 1 ]; then
    note "Assembling ${modes[*]}"
    "$ROOT/build/build.sh" "${modes[@]}" >/dev/null
fi

status=0
for mode in "${modes[@]}"; do
    note "Cases for $mode"
    STEVIE_TEST_MODE="$mode" node --test "${cases[@]}" || status=1
done
exit $status
