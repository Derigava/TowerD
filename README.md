# TowerD — порт Onslaught 2 на Godot

Полный 1:1 порт Flash-игры **Onslaught 2** (ActionScript 2, 720×535) на **Godot 4.8 + GDScript**. Цель — сначала повторить оригинал по числам и поведению, затем переработать игру.

> Оригинальный SWF и восстановленные из него ассеты не публикуются: репозиторий содержит только код, данные и инструменты. Сборка игры требует наличия `Onslaught2.1_playr.swf` в корне.

## Что уже работает

- Кампания на 13 картах (12 + туториал), выбор сложности, челленджи, sandbox/sandbox2, туториал.
- Турели: Cannon/Laser/Rocket/Tazer, Sniper, Railgun, модификаторы (Damage/Range/Rate + exchange), апгрейды, продажа 70%, разблокировки по убийствам.
- Враги Attacker0–8 с анимациями, волны и скейлинг по сложности, экономика, жизни, победа/поражение.
- Композитные визуалы турелей (база/тело/ноги/вращающийся ствол), спрайты снарядов/врагов/базы.
- HUD: верхняя панель, скроллящийся магазин, панель турели с апгрейдами и продажей, пауза, результат.
- Редактор карт: waypoints/base, сохранение/загрузка/удаление, Play Test; кастомные карты играются.
- Сохранения и настройки в `user://save.json`, звук на шинах Master/SFX/UI.
- Join через Targeter и базовые комбо (clusterbomb/landmine/blackhole/shockwave), пауза-меню, моды (редактор JSON + runtime-оверрайды).

## Быстрый старт

Требования: Godot 4.8, Python 3, Java (для FFDec), ImageMagick (`magick`) и `ffmpeg` для сборки ассетов.

```bash
./tools/decompile.sh          # 1. восстановить AS2 и ассеты из SWF (FFDec 26.6)
python3 tools/extract_data.py # 2. извлечь игровые данные в JSON
./tools/sync_data.sh          # 3. скопировать данные в Godot-проект
./tools/build_assets.py       # 4. собрать PNG-кадры, OGG, шрифты
./tools/run.sh                # 5. запустить игру
```

Альтернатива: открыть `game/project.godot` в Godot 4.8. Godot скачивается в `tools/.cache/godot` скриптом `tools/godot.sh` (или задайте `GODOT=/path/to/godot`).

## Проверка

```bash
./tools/test.sh
```

Импорт проекта + прогон всех `Test*.tscn` и `Smoke.tscn`: бой, апгрейды, оружие, комбо/модификаторы, карты, редактор, сохранения, звук, UI. Сейчас — 21 тестовая сцена, 709 проверок, всё зелёное.

Отдельный запуск:

```bash
tools/godot.sh --headless --path game res://tests/TestCombat.tscn
```

## Структура

```
tools/            декомпиляция, извлечение данных, сборка ассетов, запуск и тесты
reference/        восстановленный референс (AS2, ассеты, спека) — не коммитится
game/             Godot-проект
  autoload/       DataRegistry, Events, SaveGame, GameState, Audio, GameClock (+ Mods)
  data/           извлечённые JSON (турели, враги, карты, челленджи, моды)
  scenes/         Main, экраны, Game, HUD, визуалы
  scripts/        core, entities, world, weapons, editor, visual, ui
  tests/          headless-тесты
docs/             GameSpec, архитектура, план, комбо, визуалы, аудио, статус
```

## Документация

- [`docs/GameSpec.md`](docs/GameSpec.md) — механики, формулы и числа оригинала.
- [`docs/architecture/architecture.md`](docs/architecture/architecture.md) — архитектура порта.
- [`docs/planning/milestones.md`](docs/planning/milestones.md) — план M0–M8.
- [`docs/design/combos.md`](docs/design/combos.md) — комбо/join/слияние.
- [`docs/controls.md`](docs/controls.md), [`docs/development.md`](docs/development.md), [`docs/status.md`](docs/status.md).
- [`docs/turret-visuals.md`](docs/turret-visuals.md), [`docs/audio.md`](docs/audio.md), [`docs/assets-pipeline.md`](docs/assets-pipeline.md).

## Лицензия и права

Игра Onslaught 2 и её ассеты принадлежат правообладателям. Проект — личный порт для изучения и переработки; не распространяйте оригинальные ассеты и встроенные коммерческие шрифты.
