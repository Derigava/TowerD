#!/usr/bin/env bash
# Run with --preview for stills only. Use an isolated Godot profile in both modes.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mkdir -p "$root/tools/.cache" "$root/dist"
cache="$(mktemp -d "$root/tools/.cache/showcase.XXXXXXXX")"
trap 'rm -rf -- "$cache"' EXIT
export XDG_DATA_HOME="$cache"
"$root/tools/godot.sh" --path "$root/yggdrasil" --audio-driver Dummy \
    --resolution 1152x648 --windowed --disable-vsync --fixed-fps 30 \
    --script tests/showcase22.gd -- "$@" 2>&1 | tee "$cache/record.log"

if grep -Eq "^(SCRIPT )?ERROR:" "$cache/record.log"; then
    echo "Godot reported capture errors." >&2
    exit 1
fi
frames="$cache/godot/app_userdata/Yggdrasil"
cp "$frames"/demo22-*.png /tmp/
if [[ " $* " == *" --preview "* ]]; then
    exit 0
fi
clips=()
titles=("Спутники ракетницы" "Лазерная ракета" "Термошок" "Жатва бездны" "Полярный разряд" "Слияние на 42-й волне")
echo ';FFMETADATA1' > "$cache/chapters"
codes=(R RG FI TC YI merge)
dest=Combinations-2.2.mp4
if [[ " $* " == *" --lasers "* ]]; then
    codes=(G GGG GGGGGG)
    titles=("Одиночный лазер" "Три кристалла" "Шесть кристаллов")
    dest=Laser-chain.mp4
elif [[ " $* " == *" --duets "* ]]; then
    codes=(BB BRG GF YI Ia TC Cx PF SF TT FI)
    titles=("Ловушка" "Призматический каскад" "Плавильный луч" "Полярный разряд" "Остановка времени" "Жатва бездны" "Кровная связь" "Горючая смесь" "Огнецвет" "Воронка" "Термошок")
    dest=Duets.mp4
fi
for code in "${codes[@]}"; do
    part="$frames/$code.rgb"
    if [[ $(stat -c %s "$part") != $((1152 * 420 * 3 * 135)) ]]; then
        echo "Incomplete clip $part" >&2
        exit 1
    fi
    i=${#clips[@]}
    printf '[CHAPTER]\nTIMEBASE=1/30\nSTART=%s\nEND=%s\ntitle=%s\n' \
        "$((135 * i))" "$((135 * (i + 1)))" "${titles[i]}" >> "$cache/chapters"
    clips+=("$part")
done
cat "${clips[@]}" | ffmpeg -hide_banner -loglevel error -f rawvideo -pixel_format rgb24 \
    -video_size 1152x420 -framerate 30 -i pipe:0 -f ffmetadata -i "$cache/chapters" \
    -map 0:v -map_chapters 1 -an -c:v libx264 -crf 15 -preset medium -g 135 \
    -vf 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p' -colorspace bt709 \
    -color_primaries bt709 -color_trc bt709 -movflags +faststart "$cache/showcase.mp4"
mv -f -- "$cache/showcase.mp4" "$root/dist/$dest"
echo "$root/dist/$dest"
