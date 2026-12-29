#!/usr/bin/env bash
# boot-simulator.sh — Boot the first available simulator whose name matches a pattern and print its UDID.
#
# Usage:
#   SIM=$(.ci/boot-simulator.sh <grep -E name pattern> [<grep -E pattern of names to skip>])
#
# Boot progress goes to stderr, so stdout carries only the UDID. When nothing matches, it says so
# and exits 1: a bare `SIM=$(simctl list | grep ...)` under `set -euo pipefail` exits silently
# before any "no simulator" message can print.

set -euo pipefail

PATTERN="${1:-}"
SKIP="${2:-}"

if [[ -z "${PATTERN}" ]]; then
    echo "Usage: $0 <name pattern> [<name pattern to skip>]" >&2
    exit 1
fi

MATCHES=$(xcrun simctl list devices available | grep -E "${PATTERN}" || true)
if [[ -n "${SKIP}" ]]; then
    MATCHES=$(grep -v -E "${SKIP}" <<<"${MATCHES}" || true)
fi
# A device line reads "<name> (<UDID>) (<state>)". The greedy match keeps the last group made only of
# UDID characters, which skips a model suffix such as "(M4)" and the lower-case state.
SIM=$(head -1 <<<"${MATCHES}" | sed 's/.*(\([A-Z0-9-]*\)).*/\1/')

if [[ ! "${SIM}" =~ ^[0-9A-F-]{36}$ ]]; then
    echo "No available simulator matches '${PATTERN}'. Install a runtime via Xcode > Settings > Components." >&2
    exit 1
fi

xcrun simctl shutdown "${SIM}" >/dev/null 2>&1 || true
xcrun simctl boot "${SIM}" >&2
xcrun simctl bootstatus "${SIM}" -b >&2
echo "${SIM}"
