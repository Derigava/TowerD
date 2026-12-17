#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export XDG_DATA_HOME="$(mktemp -d)"
mkdir -p dist
tools/run.sh --yggdrasil --headless --import >"$XDG_DATA_HOME/import.log" 2>&1
if grep -E 'ERROR:|SCRIPT ERROR:' "$XDG_DATA_HOME/import.log"; then exit 1; fi
for platform in Linux Windows; do
    dir="dist/$platform"
    echo "Exporting $platform"
    mkdir -p "$dir/licenses"
    tools/run.sh --yggdrasil --headless --export-release "$platform" >"$XDG_DATA_HOME/$platform.log" 2>&1
    if grep -E 'ERROR:|SCRIPT ERROR:' "$XDG_DATA_HOME/$platform.log"; then exit 1; fi
    for asset in factions.png canopy.ogg warden.ogg ash_seal.svg scars.png strike_tentacles.wav skill_roots.wav choir_fiy.wav choir_brrgb.wav world_roots.wav aurora.ogg march.ogg states.svg concord.wav thickets.png chronicle.png invocation.png impacts.png foundations.png brood-ash.png brood-frost.png brood-gale.png brood-thorn.png brood-heart.png sigils.json sigils.png undergrowth.png assemblies.png artifacts.png YggdrasilAsh.ttf YggdrasilAshText.ttf YggdrasilAshMono.ttf glade.png crest.png; do
        grep -q "$asset" "$XDG_DATA_HOME/$platform.log"
    done
    cp tools/licenses/*.txt "$dir/licenses/"
    cp yggdrasil/PLAY.txt yggdrasil/docs/States.png "$dir/"
    if [[ "$platform" == "Linux" ]]; then
        test -x "$dir/Yggdrasil.x86_64"
        "$dir/Yggdrasil.x86_64" --headless --quit-after 30 -- --smoke >"$XDG_DATA_HOME/smoke.log" 2>&1
        grep YGGDRASIL_READY "$XDG_DATA_HOME/smoke.log"
        if grep -E 'ERROR:|SCRIPT ERROR:' "$XDG_DATA_HOME/smoke.log"; then exit 1; fi
        tar -czf dist/Yggdrasil-Linux.tar.gz -C dist Linux
        tar -tzf dist/Yggdrasil-Linux.tar.gz | grep 'Linux/Yggdrasil.x86_64'
    else
        test -s "$dir/Yggdrasil.exe"
        test -s "$dir/Yggdrasil.pck"
        (cd dist && zip -q -r -FS Yggdrasil-Windows.zip Windows && unzip -tq Yggdrasil-Windows.zip)
    fi
done
(cd dist && sha256sum Yggdrasil-Linux.tar.gz Yggdrasil-Windows.zip > SHA256SUMS && sha256sum -c SHA256SUMS)
