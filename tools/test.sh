#!/usr/bin/env bash
# Смоук-проверка проекта + прогон тестовых сцен, если они есть.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
launcher="$ROOT/tools/godot.sh"
GAME="$ROOT/yggdrasil"
"$launcher" --headless --path "$GAME" --import
exec bash "$GAME/tests/run_headless.sh"
