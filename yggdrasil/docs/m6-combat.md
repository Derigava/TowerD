# M6 — Боевая система: приоритеты, две функции, портал N-клеток, «Резонансный лазер»

Scope: `scripts/sim.gd`, `scripts/m2/board_rules.gd`, `scripts/m2/chaos.gd`,
`scripts/m2/tower_effects.gd`, `tests/m6_combat_test.gd`. Реализует задание sprint
Phase C (§6) поверх `mvp-v1.1.1` без изменения существующего публичного API
симуляции и без нарушения зелёного набора.

## 1. Приоритеты целей (GDD §9.3)

Публичный контракт для HUD:

```gdscript
sim.TARGET_PRIORITIES   # Array of {id:int, name:String}, 4 режима:
                        # 0 Ближайший к Иггдрасилю (по умолчанию, старый порядок)
                        # 1 Первый вошедший в радиус (наименьший enemy id)
                        # 2 Минимальное здоровье
                        # 3 Максимальное здоровье
sim.target_priority(cell) -> int            # текущий режим башни (0 по умолчанию)
sim.set_target_priority(cell, mode) -> bool # сменить; false + last_error при ошибке
```

- Детерминизм: при равенстве параметра берётся меньший `enemy_id`.
- Режим хранится в `towers[cell]["priority"]`, сохраняется в `checkpoint()`/
  `restore()`; legacy-сейвы без поля дают режим 0.
- `_targets_in_range(origin, radius, kind, priority)` теперь принимает приоритет;
  все вызывающие (`_update_m1_tower`, `_update_m2_tower`, `_do_beam`) передают
  `target_priority(cell)`.

## 2. Две функции на врага (GDD §8.1)

- Поле врага `fn2: String` — вторая функция Хаоса; `kind` остаётся основной.
- `Chaos.configure(e)` готовит таймеры ОБЕИХ функций; `_has_fn(e, fn)` проверяет
  `kind` или `fn2`, поэтому все функции (healer/merge/split/parasite/incubator/
  conductor/agitator) работают на любой из двух позиций.
- Слияние: выживший сохраняет `fn2`, если её ещё не имел; деление/инкубатор —
  потомки наследуют `fn2`.
- Спавн: `plan` может содержать Dictionary `{"kind":…, "fn2":…}` (иначе String).

## 3. Портал повторного допуска через N клеток (GDD §7.2.п6)

- `Board.TD_REENTRY_CELLS = 8` (> 2·`PORTAL_DISTANCE` = 6 → нет плотного цикла).
- `Board.TD_MAX_TELEPORTS = 3`.
- `Board.advance_with_portals_reenter(enemy, next, portals)` — альтернатива
  пожизненному запрету: враг допускается повторно только пройдя N новых клеток
  (`td_progress`) и не более `TD_MAX_TELEPORTS` раз.
- `sim.portal_reentry: bool` (по умолчанию `false` — пожизненный запрет, как
  раньше). Когда `true`, `_update_enemies` использует повторный допуск. Это
  изолированная экспериментальная возможность; основные карты её не включают.

## 4. Рецепт «Резонансный лазер» (GDD §6.2)

- Участники: `laser` (лидер) + `portal` + `electric`, все III уровня, соединены
  через граф соседства только самих участников (та же локальность, что у
  «Корней-сборщиков»).
- `Board.recipe_resonance_laser_cells(towers, leader)` и
  `Board.recipe_resonance_laser_valid(...)` — валидация кандидата/закреплённого
  набора.
- `sim.recipe_cells` / `toggle_recipe` / `_locked_members` / `_recipe_valid_for`
  диспетчеризуют по типу лидера (laser → резонанс, иначе корни-сборщики).
- Эффект в `tower_effects.on_hit`: лазер с активным рецептом ставит метку
  `res_mark` (жизнь `RESONANCE_MARK_LIFE`); если цель прошла петлю
  (`td_count > 0`) и повторно облучена — метка детонирует усиленным электрическим
  зарядом (`RESONANCE_CHARGE`, кап `RESONANCE_CHARGE_CAP`), метка расходуется.
  Событие отрисовки `_emit(... "resonance")`.

## Запуск

```
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m6_combat_test.gd
```

Полный набор (sim, m2_*, m3_save, m5_acceptance и др.) остаётся зелёным.
