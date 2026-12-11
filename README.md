# TowerD — порт Onslaught 2 на Godot (GDScript)

Полный 1:1 порт Flash-игры **Onslaught 2** (AS2) на Godot 4.8 + GDScript.
Оригинальный SWF не коммитится; референс-исходник и ассеты восстанавливаются скриптом.

## Быстрый старт

```bash
./tools/decompile.sh          # восстановить reference/ (AS2-исходник + ассеты)
./tools/build_assets.py       # собрать ассеты для Godot
./tools/run.sh                # запустить игру
```

## Структура

- `reference/` — декомпилированный референс (AS2, ассеты, спека). В git не входит.
- `tools/` — декомпиляция, извлечение данных, сборка ассетов.
- `game/` — Godot-проект.
