# TowerD — архитектура

Актуально на 2026-12-12. Основано на ревизии кода и отчёте архитектурного агента.

## 1. Карта систем

```
Main.tscn (Main.gd)                 экранный роутер (menu / settings / game)
└─ screens/Menu, Settings           UI на Control, кодовая сборка
└─ Game.tscn (Game.gd)              контроллер матча
   ├─ World (game_world.gd)         владелец сущностей, дороги, базы, волн
   │  ├─ RoadPath                   геометрия пути (длина/позиция/прогресс)
   │  ├─ Turrets (Node2D)           Turret.simulate(dt)
   │  ├─ Enemies (Node2D)           Enemy.simulate(dt)
   │  ├─ Projectiles (Node2D)       Projectile.simulate(dt)
   │  └─ WaveDirector               спавн/скейлинг волн
   └─ UI/CanvasLayer
      └─ HUD (hud.gd)               верхняя панель, магазин, результат
```

Глобальные автолоады (порядок загрузки):

1. `DataRegistry` — 8 JSON из `game/data/`.
2. `Events` — шина экранов и игровых сигналов.
3. `SaveGame` — `user://save.json`, настройки/прогресс/кастомные карты.
4. `GameState` — состояние матча (режим, сложность, деньги, жизни, волна).
5. `Audio` — пул каналов, библиотека классов звуков.
6. `GameClock` — фиксированные тики 60 Гц, пауза и скорость.

## 2. Время и детерминизм

- Логика идёт фиксированным шагом 1/60 с. `GameClock.tick(dt)` — единственный источник игрового времени.
- `Game._on_tick` вызывает `world.simulate(dt)`; порядок: WaveDirector → Enemies → Turrets → Projectiles → GameState.tick → cleanup/win-check.
- Пауза логическая: тики не эмитятся, UI продолжает работать. `SceneTree.paused` намеренно не используется.
- Скорость 1×/2×/4× умножает накопление, а не размер шага. При лагах — максимум 8 тиков за кадр, долг сбрасывается.
- Оригинальные `setInterval` (frame_space 64/70/100/200 мс) выражаются в секундах внутри систем; ставка турелей — выстрелов в минуту (`interval = 60 / rate`).

## 3. Данные

Все числа — в JSON (`game/data`), код — только правила:

| Файл | Содержимое |
|---|---|
| `turrets.json` | 18 турелей: `base.weapon_*`, `game_cost`, `upgrades`, `extra_arrays.upgrade_bullet`, flags/freakout |
| `enemies.json` | 9 типов, таблицы HP-скейлинга и скоростей по сложностям, wave_generation |
| `maps.json` | 13 карт (12 + tutorial): base и waypoints |
| `challenges.json` | 15 пресетов (+debug) и формат objective |
| `mods.json` | библиотека ассетов/дефолтов модов |
| `constants.json` | game_manager, game_status_defaults, unlocks, keybindings |
| `sounds.json` | классы звуков, library, места вызова |
| `strings.json` | UI-тексты, описания турелей, сообщения |

`DataRegistry` нормализует реальные схемы: список турелей → словарь по id, `base.weapon_damage/range/rate` → `damage/range/rate`, `game_cost`, `upgrades`. При отсутствии файлов — fallback (4 турели, Classic, 30 cash, 10 жизней).

## 4. Сцены и сущности

- `GameWorld` создаёт слои и владеет массивами `enemies/turrets/projectiles`; UI и контроллер не лезут внутрь сущностей, кроме публичных методов.
- `Turret` получает `world.find_target()` и `world.spawn_projectile()`; не знает про HUD.
- `Enemy` двигается по waypoints в пикселях, `progress` используется для таргетинга.
- `WaveDirector` знает только `spawn_enemy()` и `enemy_count()` мира.
- Смерть/доход/жизни обрабатываются в `GameWorld` через сигналы `Enemy.died/reached_base`.
- Z-порядок слоёв: road 0, turrets 10, enemies 20, projectiles 30, HUD — CanvasLayer 10.

## 5. UI

- `Main` — роутер: `menu`, `settings`, `game`; отсутствующая сцена показывает error-card, не крашит приложение.
- HUD строится кодом на `Control`; верхняя панель 34 px, нижняя 52 px, оверлей результата.
- Сигналы HUD: `turret_selected`, `pause_toggled`, `speed_toggled`, `restart_requested`, `menu_requested`.
- Ввод матча: ЛКМ — постройка, ПКМ/Esc — отмена, Space — пауза, F — скорость, 1–9 — выбор турели.
- Панели-бары имеют `MOUSE_FILTER_STOP`, чтобы клики не проваливались в мир.

## 6. Сохранения

- `user://save.json`, `version: 1`, debounce 0.5 с, бэкап `.bak` при повреждении.
- Поля: `settings`, `unlocks`, `completed`, `best`, `custom_maps`, `player_name` — смысловой аналог Flash SharedObject `onslaught`.
- Частые изменения (ползунки) пишутся отложенно; при закрытии окна — принудительный save.

## 7. Ассеты

- `tools/decompile.sh`: FFDec 26.6 autoDeobfuscate → `reference/as2`, `reference/assets` (GIF-спрайты с общим холстом, SVG-шейпы, звук, шрифты).
- `tools/build_assets.py`: GIF → PNG-кадры `game/assets/sprites/<Symbol>/0001.png` + `manifest.json` (832 символа, 1319 кадров, fps 31); MP3 → OGG; шрифты/картинки/шейпы.
- `game/assets/` не коммитится (генерируется), `game/data/` коммитится.
- Следующий шаг: `SpriteLibrary` (ленивые `SpriteFrames` из манифеста) и визуальные префабы сущностей (в работе у scene-builder). Композитные турели (base + WeaponLegs + barrel) потребуют иерархии из `reference/assets/symbols.json`.

## 8. Известные несоответствия / долги

1. Визуал сущностей пока примитивный (`_draw`), спрайты не подключены — в работе.
2. `symbols.json` не копируется в `game/` — нужно добавить в `build_assets.py` после завершения пайплайна.
3. Модификаторы/комбо/слияние/join и спецоружие (Rocket/Laser/Spark уже в работе) — M3.
4. Экран выбора карты/сложности/челленджей/модов/редактора — только базовое меню, M5–M7.
5. `strings.json` не подключён к UI (английские строки зашиты) — локализация позже.
6. Онлайн-фичи исключены; шаринг карт будет локальным файлом.

## 9. Проверки

- `game/tests/Smoke.tscn` — данные, ключевые числа AS2, автолоады.
- `game/tests/TestCombat.tscn` — 25 юнит-тестов дороги/врагов/турелей/снарядов/волн.
- `game/tests/TestGameFlow.tscn` — интеграционный сценарий матча (в работе у QA).
- `tools/test.sh` — импорт проекта + прогон всех `Test*.tscn`.
