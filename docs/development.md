# Разработка

## Требования

- Godot 4.8 (бинарь кэшируется в `tools/.cache/godot`; переопределяется `GODOT`).
- Python 3 (только stdlib для `extract_data.py`).
- Java для FFDec (рекомендуется 21).
- ImageMagick (`magick`) и `ffmpeg` для `build_assets.py`.

## Пайплайн данных и ассетов

```
Onslaught2.1_playr.swf
  └─ tools/decompile.sh        → reference/as2, reference/assets
  └─ tools/extract_data.py     → reference/data/*.json
  └─ tools/sync_data.sh        → game/data/*.json
  └─ tools/build_assets.py     → game/assets/{sprites,sounds,fonts,images,shapes}
```

- `reference/` не коммитится и восстанавливается скриптами.
- `game/data/` коммитится: без него игра работает на fallback-данных.
- `game/assets/` не коммитится: генерируется из SWF.

## Структура Godot-проекта

| Путь | Назначение |
|---|---|
| `game/autoload/` | синглтоны: данные, события, сохранения, состояние, звук, время |
| `game/data/` | JSON с балансом и контентом |
| `game/scenes/Main.tscn` | роутер экранов (`menu`, `settings`, `game`, новые экраны) |
| `game/scenes/Game.tscn` | контроллер матча (`Game.gd`) |
| `game/scripts/world/` | `GameWorld` — владелец сущностей |
| `game/scripts/core/` | `RoadPath`, `WaveDirector` |
| `game/scripts/entities/` | `Enemy`, `Turret`, `Projectile` |
| `game/scripts/visual/` | `SpriteLibrary` и визуальные префабы |
| `game/scripts/ui/` | HUD и тема |
| `game/tests/` | headless-тесты |

## Соглашения

- GDScript 4.8, по возможности типизировать переменные, параметры и возвраты.
- `class_name` для переиспользуемых классов; файл — snake_case.
- Логика — в `simulate(dt)` по тику `GameClock`, ввод — в `_unhandled_input`, без физики на кадр.
- Числа баланса — только в JSON, не в коде.
- Комментарии к неочевидным местам — на русском.
- Связи между системами — через сигналы/автолоады; сцены не знают друг о друге.

## Как добавить контент

### Турель
1. Добавить данные в `reference/data/turrets.json` (генерируется `extract_data.py`; для ручных правок — `game/data/turrets.json`).
2. `DataRegistry.get_turret(id)` нормализует `base.weapon_*`, `game_cost`, `upgrades`.
3. Логика — `game/scripts/entities/turret.gd` + `game/scripts/weapons/`.
4. В `GameWorld.build_turret` турель появится автоматически, если id есть в `DataRegistry.buildable_turrets()`.

### Карта
Добавить запись в `maps.json`: `id`, `name`, `base {x,y}`, `waypoints [{x,y}]`. `GameWorld.setup` загрузит её через `DataRegistry.get_map()`.

### Звук
Положить OGG в `game/assets/sounds`, добавить класс в `game/data/sounds.json`/манифест; играть через `Audio.play("ClassName", position)`.

## Тесты

```bash
./tools/test.sh
tools/godot.sh --headless --path game res://tests/TestCombat.tscn
tools/godot.sh --headless --path game res://tests/TestGameFlow.tscn
```

Тестовая сцена — `Node` + скрипт, который печатает `PASS/FAIL`, итог и вызывает `quit(0/1)`. `tools/test.sh` прогоняет `Smoke.tscn` и все `Test*.tscn`.

## Отладка

- Headless-запуск конкретной сцены: `tools/godot.sh --headless --path game res://scenes/Game.tscn`.
- Импорт/проверка парсинга: `tools/godot.sh --headless --path game --import`.
- Логи сцены смотреть в stderr/stdout; `push_error`/`push_warning` в GDScript.
