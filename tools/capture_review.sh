#!/usr/bin/env bash
# Generate comparison inputs in separate Godot profiles. Preserve baseline files.
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/dist/review"
profile=$(mktemp -d)
trap 'rm -rf "$profile"' EXIT
export YGG_TEST_PROFILE=isolated
mkdir -p "$out"/{after,ru,en}
capture() {
    local test="$1" folder="$2"
    shift 2
    export XDG_DATA_HOME="$profile/$test-$folder"
    mkdir -p "$XDG_DATA_HOME"
    local log="$out/$folder/$test.log"
    timeout 90 tools/run.sh --audio-driver Dummy -s "tests/$test.gd" "$@" >"$log" 2>&1 || {
        tail -15 "$log" >&2
        return 1
    }
    if grep -E 'ERROR:|FAIL:|was leaked|were leaked' "$log"; then return 1; fi
    find "$XDG_DATA_HOME" -type f \( -name '*.png' -o -name 'mix?.wav' \) -exec cp {} "$out/$folder/" \;
}
capture attack_fx_test after -- --out="$out/after"
capture evolution_capture after
capture bestiary_capture after
capture mix_capture after
for lang in ru en; do
    capture release_flow_test "$lang" --language "$lang"
done
python3 tools/listening_reel.py yggdrasil/assets/audio "$out/after/cues.wav"
python3 tools/review_page.py
echo "$out/comparison.html"
