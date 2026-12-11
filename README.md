# TowerD — порт Onslaught 2 на Godot

Полный 1:1 порт Flash-игры **Onslaught 2** (ActionScript 2, 720×535) на **Godot 4.8 + GDScript**. Цель — сначала повторить оригинал по числам и поведению, затем переработать игру.

> Оригинальный SWF и восстановленные из него ассеты не публикуются: репозиторий содержит только код, данные и инструменты. Сборка игры требует наличия `Onslaught2.1_playr.swf` в корне.

## Быстрый старт

Требования: Godot 4.8, Python 3, Java (для FFDec), ImageMagick (`magick`) и `ffmpeg` для сборки ассетов.

```bash
# 1. Восстановить исходник и ассеты из SWF (FFDec 26.6)
./tools/decompile.sh

# 2. Извлечь игровые данные в JSON
python3 tools/extract_data.py

# 3. Скопировать данные в Godot-проект
./tools/sync_data.sh

# 4. Собрать ассеты для Godot (PNG-кадры, OGG, шрифты)
./tools/build_assets.py

# 5. Запустить игру
./tools/run.sh
```

Альтернатива: открыть `game/project.godot` в Godot 4.8. Godot автоматически скачивается в `tools/.cache/godot` скриптом `tools/godot.sh` (или задайте `GODOT=/path/to/godot`).

## Проверка

```bash
./tools/test.sh
```

Скрипт делает импорт проекта и прогоняет тестовые сцены: `game/tests/Smoke.tscn`, `game/tests/TestCombat.tscn`, `game/tests/TestGameFlow.tscn` и другие `Test*.tscn`.

Отдельный запуск:

```bash
tools/godot.sh --headless --path game res://tests/TestCombat.tscn
tools/godot.sh --headless --path game res://tests/Smoke.tscn
```

## Структура

```
tools/            декомпиляция, извлечение данных, сборка ассетов, запуск и тесты
reference/        восстановленный референс (AS2, ассеты, спека) — не коммитится
game/             Godot-проект
  autoload/       DataRegistry, Events, SaveGame, GameState, Audio, GameClock
  data/           извлечённые JSON (турели, враги, карты, челленджи, моды)
  scenes/         Main, экраны, Game, HUD
  scripts/        core (road, wave director), entities, world, ui, visual
  tests/          headless-тесты
docs/             GameSpec, архитектура, план, управление, разработка, статус
```

## Документация

- [`docs/GameSpec.md`](docs/GameSpec.md) — механики, формулы и числа оригинала.
- [`docs/architecture/architecture.md`](docs/architecture/architecture.md) — архитектура порта.
- [`docs/planning/milestones.md`](docs/planning/milestones.md) — план M0–M8 и чек-лист паритета.
- [`docs/controls.md`](docs/controls.md) — управление.
- [`docs/development.md`](docs/development.md) — как разрабатывать и добавлять контент.
- [`docs/status.md`](docs/status.md) — текущий статус.

## Лицензия и права

Игра Onslaught 2 и её ассеты принадлежат правообладателям. Проект — личный порт для изучения и переработки; не распространяйте оригинальные ассеты и встроенные коммерческие шрифты.
