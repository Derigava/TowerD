# Композитный визуал турелей

`TurretCompositeView` (`game/scenes/visual/TurretCompositeView.tscn`,
`game/scripts/visual/turret_composite_view.gd`) собирает турель из четырёх
отдельных частей вместо единого спрайта `TurretBlue/Green/Red/Yellow`.
Части создаются в `setup()`/`set_turret()`, сцена содержит только корень
`Node2D` со скриптом.

## Порядок отрисовки (z_index)

| Слой   | Узел     | z_index | Тип              |
|--------|----------|---------|------------------|
| База   | `Base`   | 0       | `Sprite2D`       |
| Корпус | `Body`   | 1       | `Sprite2D`       |
| Ноги   | `Legs`   | 2       | `AnimatedSprite2D` |
| Ствол  | `Weapon` | 3       | `AnimatedSprite2D` |

## Маппинг турелей

| id     | base | body | legs          | weapon          | aim offset |
|--------|------|------|---------------|-----------------|------------|
| Blue   | 818  | 819  | CannonLegs    | Cannon          | `0`    |
| Green  | 818  | 853  | —             | Laser           | `0`    |
| Red    | 818  | 900  | —             | MissileLauncher | `0`    |
| Yellow | 818  | 919  | ElectricLegs  | SparkGun        | `0`        |

Источник: `reference/assets/symbols.json` (символы 828/866/910/923 и их
дочерние char_id). У Green/Red ног в исходном символе нет — `Legs` не
создаётся.

## Масштаб и пивоты

- `game/assets/shapes/png/*` — растр с `raster_scale: 2`
  (`shapes/manifest.json`), поэтому `Base`/`Body` рисуются со
  `scale = 0.5`; итоговый размер ≈32–33 px.
- Origin фигуры в её PNG совпадает с центром:
  - `818` — 64×64, origin (32,32);
  - `819/853/900/919` — 66×66, origin (33,33).
  Поэтому `Base`/`Body` используют `centered = true`, `offset = 0`.
- `Legs` (`CannonLegs` 25×24, `ElectricLegs` 24×25) — origin ≈ центр,
  `centered = true`, `offset = 0`.
- `Weapon` — origin у левого центра PNG (ствол растёт вправо/вверх от
  пивота), `centered = false`, `offset = (0, -height/2)`:
  - Cannon 55×11 → `(0, -5.5)`
  - Laser 37×23 → `(0, -11.5)`
  - MissileLauncher 24×26 → `(0, -13.0)`
  - SparkGun 16×17 → `(0, -8.5)`

### Угол

`set_aim(angle_rad)`:

- Все турели: `weapon.rotation = angle` (0 — вправо); спрайт оружия уже
  направлен вправо, поэтому в игре ствол смотрит точно в цель.
- Yellow: `weapon.rotation = angle` (rot 0).

Угол `0` — вправо, как в Godot.

## API

```gdscript
var view := TurretCompositeViewScene.instantiate()
add_child(view)
view.set_turret("Red")        # Blue/Green/Red/Yellow
view.set_aim(angle_to_target) # радианы
view.set_selected(true)       # подсветка через modulate
view.play_idle()              # idle-анимации частей
view.set_tint(Color(0.9, 0.9, 1.0))  # базовый цвет

# Совместимость с Turret.gd:
var ok: bool = view.setup("Red")     # внутри вызывает set_turret(), true при успехе
view.is_ready()
view.weapon
```

`Turret.gd` уже вызывает `setup(id)`, `set_aim(angle)` и `set_selected()`;
`set_tint()` и `play_idle()` доступны для дальнейшей интеграции.

## Ограничения и TODO

- Точные пиксельные смещения не сверены с эталонным ImageMagick-композитом:
  `weapon_offset` для Laser/MissileLauncher/SparkGun и `Legs` подобраны
  аналитически по origin PNG (левый центр / центр). Возможна погрешность
  ±1–2 px. TODO: сверить `compare -metric AE` с `Turret*` спрайтами.
- Спрайты стволов много­кадровые (Cannon 20, Laser 16, MissileLauncher 18,
  SparkGun 11). Анимация играет целиком; кадр выстрела/перезарядки не
  синхронизирован с логикой оружия. TODO: событие «fire» → нужный кадр.
- `TurretYellow` имеет в символе ещё `WeaponLegs` (845) помимо
  `ElectricLegs`; в композит включены только `ElectricLegs` (по заданию).
- Индикаторы `IndicateRate/Range/Damage` (char 556) из исходного символа
  не воспроизводятся — радиус рисует сам `Turret.gd`.

## Тест

`game/tests/TestTurretComposite.tscn`:

```bash
./tools/godot.sh --headless --path game res://tests/TestTurretComposite.tscn
```

Проверяет для всех четырёх id наличие частей, текстуры/SpriteFrames,
отсутствие ног у Green/Red, сдвиг `Weapon.rotation` на `PI/2` между
`set_aim(0)` и `set_aim(PI/2)`, базовый угол 0 у всех,
реакцию `modulate` на `set_selected`/`set_tint` и совместимость `setup()`.
