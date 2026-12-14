#!/usr/bin/env bash
# Two complete campaigns, six real-time clips. Raw RGB occupies about 1.6 GB.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mkdir -p "$root/tools/.cache" "$root/dist"
cache="$(mktemp -d "$root/tools/.cache/late.XXXXXXXX")"
trap 'rm -rf -- "$cache"' EXIT
export XDG_DATA_HOME="$cache"
"$root/tools/godot.sh" --path "$root/yggdrasil" --audio-driver Dummy \
    --resolution 1152x648 --windowed --disable-vsync --fixed-fps 30 -s tests/late_capture.gd

frames="$cache/godot/app_userdata/Yggdrasil"
clips=()
for wave in 30 40 50; do
    for map in fork origin; do
        part="$frames/$map-$wave.rgb"
        if [[ $(stat -c %s "$part") != $((1152 * 648 * 3 * 120)) ]]; then
            echo "Incomplete clip $part" >&2
            exit 1
        fi
        clips+=("$part")
    done
done
cat "${clips[@]}" | ffmpeg -hide_banner -loglevel error -f rawvideo -pixel_format rgb24 \
    -video_size 1152x648 -framerate 30 -i pipe:0 -an -c:v libx264 -crf 15 -preset medium \
    -vf 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p' -colorspace bt709 \
    -color_primaries bt709 -color_trc bt709 -movflags +faststart "$cache/late.mp4"
mv -f -- "$cache/late.mp4" "$root/dist/Late-2.1.mp4"
echo "$root/dist/Late-2.1.mp4"
