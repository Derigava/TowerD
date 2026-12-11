#!/usr/bin/env bash
# Единая точка запуска Godot для проекта.
# Можно переопределить бинарь: GODOT=/path/to/godot ./tools/godot.sh ...
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEFAULT_GODOT="$ROOT/tools/.cache/godot/Godot_v4.8-stable_linux.x86_64"
GODOT="${GODOT:-$DEFAULT_GODOT}"

if [ ! -x "$GODOT" ]; then
    echo "Godot не найден: $GODOT" >&2
    echo "Установи Godot 4.8 или задай GODOT=/path/to/godot" >&2
    exit 127
fi

exec "$GODOT" "$@"
