#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../yggdrasil"
export XDG_DATA_HOME="$(mktemp -d)" YGG_TEST_PROFILE=isolated
echo "Temporary profile $XDG_DATA_HOME"
timeout 30 ../tools/godot.sh --script tests/release_flow_test.gd >"$XDG_DATA_HOME/flow.log" 2>&1
grep 'PASS: fresh boot' "$XDG_DATA_HOME/flow.log"
if grep -E 'ERROR:|WARNING:' "$XDG_DATA_HOME/flow.log"; then exit 1; fi
bash tests/run_headless.sh
for map in serpentine fork labyrinth root_bend; do
    ../tools/godot.sh --headless --script tests/all_maps_campaign_test.gd -- "$map"
done
../tools/release.sh
cd ../dist
tar xzf Yggdrasil-Linux.tar.gz -C "$XDG_DATA_HOME"
cd "$XDG_DATA_HOME/Linux"
timeout 20 ./Yggdrasil.x86_64 --quit-after 90 --verbose >../launch.log 2>&1
grep 'OpenGL API' ../launch.log
if grep -E 'ERROR:|WARNING:' ../launch.log; then exit 1; fi
