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

# Fast pure-logic tests first, if GameCore exists (runs on the Mac, no simulator).
CORE_STATUS="skipped"
if [[ -f Packages/GameCore/Package.swift ]]; then
  if swift test --package-path Packages/GameCore >>"$LOG" 2>&1; then CORE_STATUS="pass"; else CORE_STATUS="FAIL"; fi
fi

# Full build + tests on the simulator. Warnings are errors via build settings set by the architect.
xcodebuild test "${CONTAINER_FLAG[@]}" -scheme "$SCHEME" -configuration "$CONFIG" \
  -destination "platform=iOS Simulator,name=$SIM" \
  -derivedDataPath build/DerivedData \
  >>"$LOG" 2>&1
XC=$?

ERRORS=$(grep -E '(^|: )error: ' "$LOG" | sort -u)
WARNINGS=$(grep -E ': warning: ' "$LOG" | sort -u)
FAILED_TESTS=$(grep -E "(Test Case .* failed|✘ Test .* failed|Test .* failed after)" "$LOG" | sort -u)
EXECUTED=$(grep -E 'Executed [0-9]+ tests?' "$LOG" | tail -1)
SWIFT_TESTING=$(grep -E 'Test run with [0-9]+ tests? ' "$LOG" | tail -2)

echo "GameCore tests: $CORE_STATUS"
[[ -n "$EXECUTED" ]] && echo "XCTest: ${EXECUTED## }"
[[ -n "$SWIFT_TESTING" ]] && echo "Swift Testing: $SWIFT_TESTING"
if [[ -n "$ERRORS" ]]; then echo "ERRORS ($(echo "$ERRORS" | wc -l | tr -d ' ')), first 15:"; echo "$ERRORS" | head -15; fi
if [[ -n "$WARNINGS" ]]; then echo "WARNINGS ($(echo "$WARNINGS" | wc -l | tr -d ' ')), first 10:"; echo "$WARNINGS" | head -10; fi
if [[ -n "$FAILED_TESTS" ]]; then echo "FAILED TESTS, first 15:"; echo "$FAILED_TESTS" | head -15; fi

if [[ $XC -eq 0 && "$CORE_STATUS" != "FAIL" && -z "$WARNINGS" ]]; then
  echo "GATE: PASS · log $LOG"; exit 0
else
  echo "GATE: FAIL (xcodebuild exit $XC) · log $LOG"; exit 1
fi
