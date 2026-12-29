#!/usr/bin/env bash
# check-coverage.sh — Fail CI if Sonas/ source coverage drops below 80%
# Constitution §II: coverage gate ≥80% on Sonas/ source target
# NOTE: Constitution §II references src/ but this project uses Sonas/ as the source
# directory. This script intentionally uses Sonas/ per the actual project structure.
# A formal constitution amendment is pending (two-contributor sign-off required).
#
# Usage:
#   .ci/check-coverage.sh <path/to/coverage.json>
#   Called after: xcodebuild test -enableCodeCoverage YES -resultBundlePath <bundle>.xcresult
#   The coverage JSON is produced by: xcrun xccov view --report --json <bundle>.xcresult
#   (`mise run coverage-ios` does both steps for the tests-unit-ios result bundle).
#
# Fails closed: if the report has no single, non-empty figure for the target, the gate fails
# rather than passing with a warning, so a format change can't switch it off unnoticed.

set -euo pipefail

THRESHOLD=80
COVERAGE_JSON="${1:-}"
TARGET="Sonas.app"

if [[ -z "${COVERAGE_JSON}" ]]; then
    echo "Usage: $0 <coverage.json>" >&2
    exit 1
fi

if [[ ! -f "${COVERAGE_JSON}" ]]; then
    echo "ERROR: Coverage file not found: ${COVERAGE_JSON}" >&2
    exit 1
fi

# Extract coverage percentage for the Sonas target using jq
if ! command -v jq &>/dev/null; then
    echo "ERROR: jq is required. Install with: brew install jq" >&2
    exit 1
fi

COVERAGE=$(jq -r --arg target "${TARGET}" '
  [.targets[] | select(.name == $target)]
  | if length != 1 or .[0].executableLines == 0 then empty
    else (.[0].coveredLines / .[0].executableLines * 100 | floor) end
' "${COVERAGE_JSON}" 2>/dev/null || echo "")

if [[ ! "${COVERAGE}" =~ ^[0-9]+$ ]]; then
    echo "ERROR: Could not read one coverage figure for target '${TARGET}' from ${COVERAGE_JSON}." >&2
    exit 1
fi

echo "Coverage for ${TARGET}: ${COVERAGE}%"

if ((COVERAGE < THRESHOLD)); then
    echo "ERROR: Coverage ${COVERAGE}% is below the required threshold of ${THRESHOLD}%." >&2
    echo "Add unit tests in SonasTests/Unit/ to bring coverage up to ${THRESHOLD}%." >&2
    exit 1
fi

echo "✓ Coverage gate passed (${COVERAGE}% >= ${THRESHOLD}%)"
