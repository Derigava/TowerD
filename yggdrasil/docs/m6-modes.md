# M6 — Игровые режимы и локальные рекорды (sprint §2.2/§2.3)

Scope: `scripts/sim.gd` (modes), `scripts/record_store.gd` (local records),
`scripts/game.gd` (record fold-in), `scripts/hud.gd` (mode button + result readout),
`tests/m6_mode_test.gd`, `tests/m6_record_test.gd`.

Реализует требование sprint §2.2/§2.3: основной режим с конечной целью и
завершением забега + бесконечный режим с рекордами, без искусственного поражения
и без метапрогрессии (разблокировок, валюты, постоянных улучшений).

## 1. Режимы (`scripts/sim.gd`)

```gdscript
sim.MODE_ENDLESS    # "endless" — по умолчанию; победы нет, только поражение целостности
sim.MODE_CAMPAIGN   # "campaign" — победа после CAMPAIGN_WAVES волн
sim.CAMPAIGN_WAVES  # 50 — предварительная цель (рабочая гипотеза, константа)
sim.mode            # текущий режим (public)
sim.best_wave       # лучшая достигнутая волна текущего забега (public)
sim.new_game(id, game_mode)  # запуск забега с выбором режима
```

- `_check_wave_end()`: в режиме campaign при достижении и полном разрешении
  `CAMPAIGN_WAVES` волны ставится `phase = "win"`; в endless — никогда.
- `best_wave` обновляется при каждом разрешении волны и при поражении.
- `checkpoint()`/`restore()` сохраняют `mode` и `best_wave`; legacy-сейв без полей
  остаётся endless, `best_wave` по умолчанию 0 (миграция без потери).
- Числа баланса не менялись: победа/поражение зависят только от правила, а не от
  скрытых перебалансировок (задание §6.8).

## 2. Локальные рекорды (`scripts/record_store.gd`)

Отдельное от чекпоинта хранилище `user://yggdrasil_records.cfg` (атомарная запись,
кламп значений). Только локальные рекорды, без разблокировок/валюты (§2.3):

```gdscript
var store := RecordStore.new()
store.best_wave("endless")     # -> int
store.record("endless", 15)    # -> true если новый рекорд
```

`game.gd` при завершении забега (`win`/`loss`) записывает `sim.best_wave` в
хранилище для текущего `sim.mode`. Рекорд переживает сброс/новую игру.

## 3. UI (`scripts/hud.gd`)

- Кнопка «Режим: ∞ / Режим: кампания» в верхней панели переключает режим между
  волнами (не посреди волны — чтобы не отбросить чекпоинт молча).
- Экран результата показывает достигнутую волну и режим (читаемая строка, не
  tooltip — мобильный доступ).

## Запуск

```
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m6_mode_test.gd
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m6_record_test.gd
```

Полный набор (26 suites) зелёный.
