#!/usr/bin/env bash
# Запуск игры (окно). Аргументы пробрасываются Godot.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec "$ROOT/tools/godot.sh" --path "$ROOT/game" "$@"
