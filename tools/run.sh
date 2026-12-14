#!/usr/bin/env bash
# Запуск игры (окно). Аргументы пробрасываются Godot.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
project=yggdrasil
if [[ ${1:-} == --yggdrasil ]]; then
    shift
fi
exec "$ROOT/tools/godot.sh" --path "$ROOT/$project" "$@"
