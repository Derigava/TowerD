#!/usr/bin/env bash
# Смоук-проверка проекта + прогон тестовых сцен, если они есть.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="$ROOT/tools/godot.sh"
GAME="$ROOT/game"

echo "== import / parse check"
"$GODOT" --headless --path "$GAME" --import

status=0
while IFS= read -r scene; do
    rel="${scene#"$GAME"/}"
    echo "== test scene: $rel"
    if ! "$GODOT" --headless --path "$GAME" "res://$rel"; then
        status=1
    fi
done < <(find "$GAME/tests" -maxdepth 1 \( -name 'Test*.tscn' -o -name 'Smoke.tscn' \) -type f 2>/dev/null | sort)

if [ "$status" -eq 0 ]; then
    echo "OK"
else
    echo "FAILED" >&2
fi
exit "$status"
