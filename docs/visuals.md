# Визуальные ассеты и `SpriteLibrary`

Документ описывает, как устроены нарезанные спрайты Onslaught 2 в `game/assets/sprites`,
как получать их из GDScript и как подключать визуальные префабы к игровым сущностям.

## 1. Источник и манифест

Ассеты собираются `tools/build_assets.py` из декомпилированного SWF и лежат в:

```
game/assets/sprites/<folder>/0001.png, 0002.png, ...
game/assets/sprites/manifest.json
```

`manifest.json` — единственный источник истины для рантайма. Верхний уровень:

```json
{
  "generated_by": "tools/build_assets.py",
  "fps": 31,
  "loop": true,
  "sprite_count": 832,
  "animated_sprite_count": 621,
  "frame_total": 1319,
  "sprites": [ ... ]
}
```

Запись `sprites[]`:

| Поле | Значение |
|---|---|
| `name` | имя символа в Godot (`TurretBlue`, `Attacker0`, ...) |
| `folder` | папка с PNG (`sprites/<folder>/NNNN.png` в путях кадров) |
| `char_id` | исходный SWF Character ID |
| `frame_count` | число кадров (0 у package-заглушек) |
| `width`, `height` | размер общего холста кадра в пикселях |
| `source_gif` | промежуточный GIF (референс) |
| `fps`, `loop` | параметры оригинальной анимации (обычно 31 / true) |
| `class_linkage` | AS2-класс (`turrets.TurretBlue`, `AttackerEngine`, ...) |
| `frames` | пути кадров относительно `res://assets/` |
| `composite_frames` | иерархия глубины/матриц SWF для будущей композитной сборки |

Пути в `frames` имеют вид `sprites/TurretBlue/0001.png`; библиотека добавляет
`res://assets/`, получая `res://assets/sprites/TurretBlue/0001.png`.

`reference/assets/symbols.json` (вне `game/`) содержит полную иерархию SWF:
char_id, дочерние символы, матрицы. Он нужен для композитных объектов
(например, разделения базы и ствола турели), но текущий визуальный слой его
не использует.

## 2. API `SpriteLibrary`

`game/scripts/visual/sprite_library.gd`, `class_name SpriteLibrary`, все методы
статические — экземпляр не нужен. Загрузка ленивая: `SpriteFrames` строится
только для запрошенного символа и кэшируется по имени, 1319 PNG заранее не
грузятся.

```gdscript
# Готовые кадры: одна анимация "default", fps/loop из манифеста.
var frames: SpriteFrames = SpriteLibrary.get_frames("TurretBlue")

# По SWF char_id (710 = Attacker0).
var same: SpriteFrames = SpriteLibrary.get_frames_by_char_id(710)

# Метаданные: {name, width, height, frame_count, class_linkage, fps, loop}.
var info: Dictionary = SpriteLibrary.get_info("TurretBlue")
print(info.width, "x", info.height)

# Разрешение имени: name -> folder -> class_linkage -> хвост после точки.
SpriteLibrary.find_symbol("turrets.TurretBlue") # -> "TurretBlue"
SpriteLibrary.find_symbol("attacker0")         # -> "Attacker0"
SpriteLibrary.find_symbol("__nope__")          # -> ""

# Диагностика/тесты.
SpriteLibrary.is_manifest_loaded()  # true, если манифест разобран
SpriteLibrary.get_sprite_count()    # 832
SpriteLibrary.get_frame_total()     # 1319
SpriteLibrary.get_manifest()        # Dictionary манифеста
SpriteLibrary.clear_frames_cache()  # сбросить только SpriteFrames
```

Поведение при ошибках:

- нет `manifest.json` / битый JSON — `push_warning`, пустые `SpriteFrames`;
- неизвестный символ или отсутствующий PNG — `push_warning`, остальные кадры
  загружаются, игра не падает;
- `class_linkage` встречается у реального символа и у пустой `__Packages`
  заглушки — индексация оставляет запись с кадрами.

`SpriteFrames` общий и кэшированный: **не мутируйте** его на инстансе (не
добавляйте/удаляйте кадры). Для вариантов используйте `modulate`, `scale`,
`flip_h/flip_v`, `offset`.

## 3. Символы для сущностей

| Сущность | Символы |
|---|---|
| Базовые турели | `TurretBlue`, `TurretGreen`, `TurretRed`, `TurretYellow` |
| Остальные турели (если нужны) | `TurretSniper`, `TurretRailgun`, `TurretFusion`, `TurretTargeter`, `TurretDamageUp*`, `TurretRangeUp*`, `TurretRateUp*`, `TurretCombonly` |
| Враги `type_index` 0..8 | `Attacker0` .. `Attacker8` |
| База игрока | `PlayerBase` |
| Пули | `Bullet`, `Bullet2` .. `Bullet9` |
| Ракеты | `Rocket`, `Rocket2` .. `Rocket9`, `RocketLaser`, `RocketNapalm`, `RocketNuke`, `RocketPoison`, `RocketTazer` |
| Лазер/искра | `LaserBeam`, `Spark` |
| Взрывы | `BlastSmall`, `BlastMedium`, `BlastLarge`, `BlastHuge`, `BlastBFG`, `BlastNapalm`, `BlastPoison`, `BlastShockwave` |
| UI | `GameSelect*`, `TurretInfo*`, `Btn*`, `BuildPanel` и т.д. |

Соответствие ID турелей из `DataRegistry` (поле `id`) символам:

```gdscript
const TURRET_SYMBOLS := {
    "Blue": "TurretBlue",
    "Green": "TurretGreen",
    "Red": "TurretRed",
    "Yellow": "TurretYellow",
}
```

Для остальных турелей используйте `class_linkage` из данных/манифеста, например
`find_symbol("turrets.TurretSniper")`.

## 4. Визуальные префабы

Все префабы — чистый визуал (`Node2D`/`AnimatedSprite2D` + скрипт), без
игровой логики и зависимостей от `scripts/entities/**`.

| Сцена | Корень | API |
|---|---|---|
| `scenes/visual/EnemyView.tscn` | `AnimatedSprite2D` | `set_symbol(name)`, `play_idle()`, `@export symbol` |
| `scenes/visual/TurretView.tscn` | `Node2D` + дочерний `AnimatedSprite2D` `Sprite` | `set_symbol(name)`, `set_rotation_deg(deg)`, `set_selected(bool)`, `play_idle()` |
| `scenes/visual/ProjectileView.tscn` | `AnimatedSprite2D` | `set_symbol(name)`, `play_idle()`, `@export symbol` |
| `scenes/visual/BaseView.tscn` | `AnimatedSprite2D` | `set_symbol(name)`, `play_idle()`, `@export symbol` |

- `set_symbol` разрешает имя через `SpriteLibrary.find_symbol`, подставляет
  `SpriteFrames` и запускает `"default"`.
- `TurretView.set_rotation_deg` поворачивает **весь** спрайт: база и ствол
  сейчас единая картинка. API оставлен для будущего разделения на слои.
- `TurretView.set_selected(true)` только меняет `modulate` (тёплый tint), это
  не логика выбора.
- `PreviewBoard.tscn` — витрина 4 турелей, 9 врагов, `PlayerBase`, `Bullet`,
  `BlastLarge` сеткой 4×4. Нужна для визуальной проверки/скриншотов; в
  headless строится без ошибок.

```gdscript
const EnemyViewScene := preload("res://scenes/visual/EnemyView.tscn")

var view := EnemyViewScene.instantiate()
view.set_symbol("Attacker%d" % enemy.type_index)
enemy.add_child(view)          # локальные координаты, без учёта global_position
# или: view.position = enemy.global_position; game_world.add_child(view)
```

## 5. Подключение к игре (следующий шаг, код сущностей не меняется)

Текущие `Enemy`, `Turret`, `Projectile` рисуют заглушки через `_draw()`. Чтобы
добавить спрайты, не меняя их скрипты, создайте дочерний визуальный узел из
`GameWorld` после создания сущности:

```gdscript
# Враги.
var enemy_view := EnemyViewScene.instantiate()
enemy_view.set_symbol("Attacker%d" % enemy.type_index)
enemy.add_child(enemy_view)

# Турели.
var turret_view := TurretViewScene.instantiate()
turret_view.set_symbol(TURRET_SYMBOLS.get(String(turret.def.get("id", "")), "TurretBlue"))
turret.add_child(turret_view)

# Снаряды.
var projectile_view := ProjectileViewScene.instantiate()
projectile_view.set_symbol(_weapon_symbol(projectile))
projectile.add_child(projectile_view)
```

`_weapon_symbol` выбирает по `def.weapon_type`: `Bullet*`, `Rocket*`,
`LaserBeam`, `Spark`. Для поворота ствола турели:

```gdscript
turret_view.set_rotation_deg(rad_to_deg(turret.angle))
```

Когда визуал подключён, заглушки `_draw` в сущностях нужно будет отключить
(отдельная задача в `scripts/entities/**`), иначе они останутся поверх спрайта.
`BaseView` ставится на позицию базы из карты (`map.base`).

## 6. Ограничения

- **GIF-палитра.** PNG получены через GIF-промежуток: до 256 цветов, возможны
  сдвиги и дизеринг относительно SWF. Это визуальное, но не поведенческое отличие.
- **Потеря origin.** Кадры нарезаны с общим холстом, но исходная точка
  регистрации SWF отдельно не хранится. `AnimatedSprite2D.centered = true`,
  поэтому у асимметричных символов возможен сдвиг пивота; компенсируйте
  `offset`/`position` на префабе.
- **Композитные турели.** В манифесте турель — плоская картинка «база + ствол».
  Независимый поворот ствола потребует сборки по `composite_frames` (или
  `reference/assets/symbols.json`) на следующем шаге. `set_rotation_deg` пока
  вращает весь символ.
- **Анимация — только визуал.** `fps` из манифеста (31), `loop = true`; скорость
  врагов/снарядов считается игровым кодом, анимация от него не зависит.
- **Объём.** 832 символа / 1319 кадров. Не вызывайте `get_frames` для всех
  символов заранее: первый импорт PNG может занять время, а память растёт.
- **JSON в экспорте.** `manifest.json` — обычный файл, не ресурс Godot. При
  экспорте добавьте `*.json` в include-фильтр или перенесите манифест в
  `Resource`; иначе в билде `SpriteLibrary` вернёт пустые кадры.
- **Не мутируйте общий `SpriteFrames`** — он кэширован по имени символа.

## 7. Тесты

```bash
tools/.cache/godot/Godot_v4.8-stable_linux.x86_64 \
  --headless --path game res://tests/TestSpriteLibrary.tscn
```

Проверяется: манифест (`832` / `1319`), кадры `TurretBlue` и `Attacker0`
(фактически 9 кадров, не 2), `get_info`, `get_frames_by_char_id`, разрешение
`turrets.TurretBlue`, неизвестный символ без падения, `TurretView` и
`PreviewBoard`. Тест завершается `quit(0)` при успехе и `quit(1)` при провале.
