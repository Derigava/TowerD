# Комбо, join и слияние — рабочая спека

Источник: AS2 (`Combos.as`, `TurretCombonly.as`, `TurretFusion.as`, `TurretJoiner.as`, `TurretTargeter.as`, `turrets/Turret.as`), `game/data/mods.json` → `combo_defaults`.

## 1. Join (Targeter)

- Targeter (`Targeter`, cost 1400) не стреляет; он назначает цель и связывает до `join_max = 3` соседних турелей.
- Джойн доступен турелям с `flags.join_possible = true` (базовые и Sniper/Railgun; модификаторы — нет).
- Радиус джойна — небольшая зона вокруг таргетера (в AS2 проверка ~17 px у курсора и общий диапазон; в порте используем настраиваемый `join_range`, старт 70 px).
- Связанные турели используют цель таргетера (общий таргетинг), рисуется линия.
- Связь снимается при продаже/выходе из радиуса; таргетер пересобирает список.

## 2. Combonly и комбо

- `Combonly` (cost 5000) сканирует цвета турелей в `combo_range` (70 px).
- Требования (упрощённая приоритетная таблица из `TurretCombonly.comboScan`):
  - red + 2 blue → `big_clusterbomb`
  - 2 red + blue → `big_clusterbomb`
  - 3 yellow + green → `blackhole`
  - 2 blue → `landmine`
  - red + blue → `clusterbomb`
  - green + red → `laser_rocket`
  - yellow + red → `tazer_rocket`
  - red + green + blue → `laser_clusterbomb` / `bfg` / `poison_rocket` (выбор по типу)
  - red + yellow + blue → `tazer_bfg`
  - yellow + 2 blue + red → `shockwave`
  - 2 red + yellow + blue → `napalm`
  - 2 red + 2 blue → `big_cluster_landmine`
- Перезарядка — `combo_recharge` из `combo_defaults` (обычно 5–10 с; `combo_rate_msec` 8000 мс).
- В оригинале выбор комбо «тратит» турели (становится обычной турелью). В порте первый этап: **без расхода турелей**, только урон/эффект; расход — следующий этап.
- Эффекты первого этапа: `clusterbomb` (AoE-взрыв), `blackhole` (притяжение + урон), `shockwave` (радиальный удар), `landmine` (взрыв в точке).

Данные `combo_defaults` (пример `clusterbomb`): `recharge 5000`, `bullet_damage 5 000 000`, `cluster_damage 3 300 000`, `cluster_qty 6`, `blast_damage 7 000 000`; `blackhole` и `shockwave` — из того же файла.

## 3. Fusion

- `Fusion` — отдельная покупаемая турель (12000), не merge: копит урон (`store_time 6000`), `fusion_mult_damage 1.15`, урон = `min(effective, store) + effective`.
- Требует целей в радиусе; визуальный glow при накоплении. Реализация — после join/combos.

## 4. Freakout

- Доступен базовым турелям при уровнях damage ≥4 и rate ≥4 (range ≥0).
- Длительность `freak_length` 5000 мс, множители damage/rate, перезарядка `freak_space`.
- Реализация — после комбо; данные уже в `turrets.json`.

## 5. API для Godot

- `Turret.joined_by` / `join_targets: Array` (Targeter).
- `Turret.combo_counts: Dictionary` (Blue/Green/Red/Yellow в радиусе).
- `GameWorld.fire_combo(type: String, origin: Vector2, target: Enemy)`.
- `DataRegistry.combo_defs()`.
- Эффект комбо — отдельный `ComboBlast` (AoE, визуал, урон один раз).

## 6. Тесты

- Targeter связывает максимум 3, снимает связь при продаже.
- Combonly с 2 blue + 1 red выбирает `clusterbomb` и наносит `blast_damage` в радиусе.
- 3 yellow + 1 green → `blackhole` (притяжение/урон).
- Перезарядка не даёт стрелять чаще `combo_rate_msec`.
- Существующие 505 проверок остаются зелёными.

## 7. Риски

- Порядок ветвлений в AS2 перезаписывает ключи цветов — нужна явная приоритетная таблица.
- Расход турелей/апгрейдов при комбо может ломать экономику.
- Производительность поиска цветов при 16 турелях — кэшировать раз в 200 мс.
- Визуальные линии join и эффекты не должны влиять на ввод.
