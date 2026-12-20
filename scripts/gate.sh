#!/usr/bin/env bash
# Quality gate: build + run all tests on the iOS simulator, print only what matters.
# Usage: scripts/gate.sh            (env: SCHEME, SIM, CONFIG)
# Exit 0 = pass. Full log is saved under build/logs/.
set -uo pipefail
cd "$(dirname "$0")/.."

SIM="${SIM:-iPhone 17}"
CONFIG="${CONFIG:-Debug}"
mkdir -p build/logs
LOG="build/logs/gate-$(date +%Y%m%d-%H%M%S).log"

# Find the workspace or project (top level only).
CONTAINER_FLAG=(); CONTAINER=""
WS=$(find . -maxdepth 1 -name '*.xcworkspace' | head -1)
PROJ=$(find . -maxdepth 1 -name '*.xcodeproj' | head -1)
if [[ -n "$WS" ]]; then CONTAINER_FLAG=(-workspace "$WS"); CONTAINER="$WS"
elif [[ -n "$PROJ" ]]; then CONTAINER_FLAG=(-project "$PROJ"); CONTAINER="$PROJ"
else echo "GATE: no .xcworkspace or .xcodeproj at repo root yet (the architect creates it)."; exit 2; fi

# Scheme: $SCHEME, else .gate-scheme, else the first scheme xcodebuild lists.
if [[ -z "${SCHEME:-}" && -f .gate-scheme ]]; then SCHEME=$(head -1 .gate-scheme); fi
if [[ -z "${SCHEME:-}" ]]; then
  SCHEME=$(xcodebuild -list "${CONTAINER_FLAG[@]}" 2>/dev/null | awk '/Schemes:/{f=1;next} f&&NF{gsub(/^ +/,"");print;exit}')
fi
[[ -z "${SCHEME:-}" ]] && { echo "GATE: could not find a scheme in $CONTAINER. Set SCHEME=..."; exit 2; }

echo "GATE: $CONTAINER · scheme $SCHEME · $SIM · $CONFIG"

# Fast pure-logic tests first, if GameCore exists (runs on the Mac, no simulator), in two runs (D-A20):
#   timed: every test bundle whose sources read a clock, one test at a time, so no other test skews a benchmark;
#   rest:  every other bundle, in parallel. `--filter` and `--skip` take the same pattern, so nothing falls between.
# `swift test` exits 0 when a filter matches nothing, so each run must report exactly the tests that were listed.
CORE_STATUS="skipped"; CORE_NOTES=""
CORE_LOG="build/logs/gate-core.log"; CORE_LIST="build/logs/gate-core-tests.txt"
CLOCKS='ContinuousClock|SuspendingClock|DispatchTime|CFAbsoluteTimeGetCurrent|CACurrentMediaTime|mach_(absolute|continuous)_time|clock_gettime|systemUptime|(^|[^A-Za-z0-9_])Date\(\)'
core_run() { # label, expected test count, swift test arguments...
  local label="$1" want="$2" got rc; shift 2
  swift test --package-path Packages/GameCore --skip-build "$@" >"$CORE_LOG" 2>&1; rc=$?
  cat "$CORE_LOG" >>"$LOG"
  got=$(perl -ne '$n += $1 if /Test run with (\d+) tests?\b/; END { print $n+0 }' "$CORE_LOG")
  CORE_NOTES="$CORE_NOTES · $label $got/$want"
  [[ $rc -eq 0 && "$want" -gt 0 && "$got" -eq "$want" ]] || CORE_STATUS="FAIL"
}
if [[ -f Packages/GameCore/Package.swift ]]; then
  CORE_STATUS="pass"
  if swift build --build-tests --package-path Packages/GameCore >>"$LOG" 2>&1 &&
     swift test list --skip-build --package-path Packages/GameCore >"$CORE_LIST" 2>>"$LOG"; then
    TIMED=$(grep -rlE --include='*.swift' "$CLOCKS" Packages/GameCore/Tests | cut -d/ -f4 | sort -u)
    # Each timed bundle must list tests; with no timed bundle at all the pattern is empty and the gate fails.
    for t in ${TIMED:-none}; do
      grep -q "^$t\." "$CORE_LIST" || { CORE_STATUS="FAIL"; CORE_NOTES="$CORE_NOTES · timed bundle $t lists no tests"; }
    done
    PATTERN="^($(echo "${TIMED:-none}" | paste -sd'|' -))\\."
    ALL_N=$(grep -cE '^[A-Za-z0-9_]+\.' "$CORE_LIST"); TIMED_N=$(grep -cE "$PATTERN" "$CORE_LIST")
    core_run "timed, serial ($(echo $TIMED))" "$TIMED_N" --no-parallel --filter "$PATTERN"
    core_run "rest, parallel" "$((ALL_N - TIMED_N))" --skip "$PATTERN"
  else
    CORE_STATUS="FAIL"; CORE_NOTES=" · build or test listing failed"
  fi
fi

# Full build + tests on the simulator. Warnings are errors via build settings set by the architect.
RESULT="build/gate.xcresult"
rm -rf "$RESULT"
xcodebuild test "${CONTAINER_FLAG[@]}" -scheme "$SCHEME" -configuration "$CONFIG" \
  -destination "platform=iOS Simulator,name=$SIM" \
  -derivedDataPath build/DerivedData -resultBundlePath "$RESULT" \
  >>"$LOG" 2>&1
XC=$?

# Every test target must run: each `.testTarget` in Packages/*/Package.swift plus the UI test bundle(s).
# Per-bundle counts come from the result bundle (the log has no bundle names for Swift Testing runs).
# Manifests are read with // and /* */ comments stripped (string literals kept intact), and declarations may
# span lines: `.testTarget` `(` `name: "X"` are matched across whitespace and newlines.
# UI bundles are the `<Name>UITests.xctest` products in the .xcodeproj (here LondonDriveUITests).
STRIPPED=$(cat Packages/*/Package.swift 2>/dev/null | perl -0777 -pe 's{("(?:\\.|[^"\\\n])*")|//[^\n]*|/\*.*?\*/}{defined $1 ? $1 : ""}gse')
UI_BUNDLES=""
[[ -n "$PROJ" && -d UITests ]] && UI_BUNDLES=$(grep -oE '[A-Za-z0-9_]+UITests\.xctest' "$PROJ/project.pbxproj" 2>/dev/null | sed 's/\.xctest$//' | sort -u)
[[ -d UITests && -z "$UI_BUNDLES" ]] && UI_BUNDLES="(no-UITests-product-in-project)"
REQUIRED=$( { echo "$STRIPPED" | perl -0777 -ne 'print "$1\n" while /\.testTarget\s*\(\s*name:\s*"([^"]+)"/g';
              [[ -n "$UI_BUNDLES" ]] && echo "$UI_BUNDLES"; } | sort -u)
BUNDLES="no result bundle"; MISSING=""
if [[ -d "$RESULT" ]] && xcrun xcresulttool get test-results tests --path "$RESULT" >build/logs/gate-tests.json 2>>"$LOG"; then
  SUMMARY=$(REQUIRED="$REQUIRED" python3 -I -c '
import json, os, sys
data = json.load(open("build/logs/gate-tests.json"))
counts = {}
def leaves(n):
    kids = n.get("children", [])
    if n.get("nodeType") == "Test Case": return [n]
    return [x for k in kids for x in leaves(k)]
def walk(n):
    if n.get("nodeType") in ("Unit test bundle", "UI test bundle"):
        cases = leaves(n)
        counts[n["name"]] = (sum(c.get("result") == "Passed" for c in cases), len(cases))
    for k in n.get("children", []): walk(k)
for n in data.get("testNodes", []): walk(n)
print(" · ".join(f"{k} {p}/{t}" for k, (p, t) in sorted(counts.items())))
missing = [r for r in os.environ["REQUIRED"].split() if counts.get(r, (0, 0))[1] == 0]
# No bundles or zero tests in total is never a pass, even if nothing was required.
if not counts or sum(t for _, t in counts.values()) == 0:
    missing.append("(result bundle lists no tests)")
print(" ".join(missing))
print("GATE-SUMMARY-OK")
')
  PY=$?
  # Fail closed: a crash, non-zero exit or missing end marker must never read as "nothing missing".
  if [[ $PY -ne 0 || "$(echo "$SUMMARY" | sed -n 3p)" != "GATE-SUMMARY-OK" ]]; then
    BUNDLES="unparsed"; MISSING="(could not parse $RESULT; python3 exit $PY)"
  else
    BUNDLES=$(echo "$SUMMARY" | sed -n 1p); MISSING=$(echo "$SUMMARY" | sed -n 2p)
  fi
else
  MISSING="(could not read $RESULT)"
fi

# Every `.testTarget(` must yield a name; a mismatch means a declaration form the scan cannot read.
DECLARED=$(echo "$STRIPPED" | perl -0777 -ne '$n++ while /\.testTarget\s*\(/g; END { print $n+0 }')
PARSED=$(echo "$STRIPPED" | perl -0777 -ne '$n++ while /\.testTarget\s*\(\s*name:\s*"[^"]+"/g; END { print $n+0 }')
[[ "$DECLARED" != "$PARSED" ]] && MISSING="${MISSING:+$MISSING }(parsed $PARSED of $DECLARED .testTarget declarations; put name: first)"

ERRORS=$(grep -E '(^|: )error: ' "$LOG" | sort -u)
WARNINGS=$(grep -E ': warning: ' "$LOG" | sort -u)
FAILED_TESTS=$(grep -E "(Test Case .* failed|✘ Test .* failed|Test .* failed after)" "$LOG" | sort -u)

echo "GameCore tests (macOS): $CORE_STATUS$CORE_NOTES"
echo "Bundles (passed/total): $BUNDLES"
[[ -n "$MISSING" ]] && echo "TEST TARGETS THAT DID NOT RUN: $MISSING"
if [[ -n "$ERRORS" ]]; then echo "ERRORS ($(echo "$ERRORS" | wc -l | tr -d ' ')), first 15:"; echo "$ERRORS" | head -15; fi
if [[ -n "$WARNINGS" ]]; then echo "WARNINGS ($(echo "$WARNINGS" | wc -l | tr -d ' ')), first 10:"; echo "$WARNINGS" | head -10; fi
if [[ -n "$FAILED_TESTS" ]]; then echo "FAILED TESTS, first 15:"; echo "$FAILED_TESTS" | head -15; fi

if [[ $XC -eq 0 && "$CORE_STATUS" != "FAIL" && -z "$WARNINGS" && -z "$MISSING" && -n "$BUNDLES" ]]; then
  echo "GATE: PASS · log $LOG"; exit 0
else
  echo "GATE: FAIL (xcodebuild exit $XC) · log $LOG"; exit 1
fi
