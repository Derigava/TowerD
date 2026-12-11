#!/usr/bin/env bash
# Копирует извлечённые из AS2 данные в Godot-проект.
# Источник: reference/data (генерируется tools/extract_data.py)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/reference/data"
DST="$ROOT/game/data"

mkdir -p "$DST"
if [ ! -d "$SRC" ]; then
    echo "Нет $SRC — сначала запусти python3 tools/extract_data.py" >&2
    exit 1
fi

shopt -s nullglob
files=("$SRC"/*.json)
if [ ${#files[@]} -eq 0 ]; then
    echo "В $SRC нет JSON-файлов" >&2
    exit 1
fi
cp -v "${files[@]}" "$DST"/
echo "Синхронизировано ${#files[@]} файлов -> game/data"
