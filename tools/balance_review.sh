#!/usr/bin/env bash
# Run one isolated deterministic matrix and regenerate the CSVs from live data.
set -euo pipefail
cd "$(dirname "$0")/.."
out=${1:-dist/review}
mkdir -p "$out/balance"
export XDG_DATA_HOME="$(mktemp -d)"
trap 'rm -rf "$XDG_DATA_HOME"' EXIT
tools/run.sh --headless --script tests/tower_probe.gd >"$out/tower-final.log" 2>&1
tools/run.sh --headless --script tests/balance_probe.gd -- bench >"$out/combo.log" 2>&1
for strategy in mass control direct upgrade combo mixed; do
    for map in serpentine fork labyrinth root_bend; do
        log="$out/balance/$strategy-$map.log"
        rc=0
        YGG_STRATEGY="$strategy" tools/run.sh --headless --script tests/all_maps_campaign_test.gd -- "$map" >"$log" 2>&1 || rc=$?
        if (( rc != 0 )) && ! grep -q 'stopped on wave .* integrity 0' "$log"; then
            cat "$log" >&2
            exit "$rc"
        fi
    done
done
python3 tools/balance_report.py "$out" "$out"
