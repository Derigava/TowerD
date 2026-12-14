#!/usr/bin/env bash
# Запуск игры (окно). Аргументы пробрасываются Godot.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
project=game
if [[ ${1:-} == --yggdrasil ]]; then
    project=yggdrasil
    shift
fi
exec "$ROOT/tools/godot.sh" --path "$ROOT/$project" "$@"
