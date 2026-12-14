# Art Integration Plan — Yggdrasil (Phase B → Phase C)

> **Дата:** 2026-11-20  
> **Цель:** Пошаговый план подключения готовых статичных спрайтов к Godot 4.7.2.  
> **Предусловие:** прочитан [art-inventory.md](art-inventory.md) с полным реестром.  
> **Исполнитель:** агент интеграции (Phase C).  
> **НЕ трогать:** `scripts/*`, `scenes/*` (кроме явно указанных), `project.godot`, `tests/*`.

---

## Шаг 0. Копирование ассетов

```powershell
# Выполнить ОДИН раз из корня проекта:
# (структура assets/sprites/ уже создана)

# Башни (6)
Copy-Item "Yggdrasil_Art/Raw/Towers/Output/legion.laser.png" "assets/sprites/towers/legion/"
Copy-Item "Yggdrasil_Art/Raw/Towers/Output/cult.tentacles.png" "assets/sprites/towers/cult/"
Copy-Item "Yggdrasil_Art/Raw/Towers/Output/elemental.fire.png" "assets/sprites/towers/elemental/"
Copy-Item "Yggdrasil_Art/Raw/Towers/Output/chrono.haste.png" "assets/sprites/towers/chrono/"
Copy-Item "Yggdrasil_Art/Raw/Towers/Output/nature.roots.png" "assets/sprites/towers/nature/"
Copy-Item "Yggdrasil_Art/Raw/Towers/Output/alchemy.poison.png" "assets/sprites/towers/alchemy/"

# Враги (3)
Copy-Item "Yggdrasil_Art/Raw/Enemies/Output/chaos_basic_small.png" "assets/sprites/enemies/"
Copy-Item "Yggdrasil_Art/Raw/Enemies/Output/chaos_basic_medium.png" "assets/sprites/enemies/"
Copy-Item "Yggdrasil_Art/Raw/Enemies/Output/chaos_basic_large.png" "assets/sprites/enemies/"

# VFX (6)
Copy-Item "Yggdrasil_Art/Raw/CombatVFX/Output/muzzle_flash.png" "assets/sprites/vfx/"
Copy-Item "Yggdrasil_Art/Raw/CombatVFX/Output/tracer.png" "assets/sprites/vfx/"
Copy-Item "Yggdrasil_Art/Raw/CombatVFX/Output/impact_sparks.png" "assets/sprites/vfx/"
Copy-Item "Yggdrasil_Art/Raw/CombatVFX/Output/smoke.png" "assets/sprites/vfx/"
Copy-Item "Yggdrasil_Art/Raw/CombatVFX/Output/poison_overlay.png" "assets/sprites/vfx/"
Copy-Item "Yggdrasil_Art/Raw/CombatVFX/Output/frostbite.png" "assets/sprites/vfx/"

# Дорога (8)
Copy-Item "Yggdrasil_Art/Raw/Road/Output/road_*.png" "assets/sprites/road/"

# Окружение (1)
Copy-Item "Yggdrasil_Art/Raw/Environment/Output/twilight_forest_ground.png" "assets/sprites/environment/"

# Иггдрасиль (1)
Copy-Item "Yggdrasil_Art/Raw/Yggdrasil/Output/yggdrasil_base.png" "assets/sprites/yggdrasil/"

# Разлом (1)
Copy-Item "Yggdrasil_Art/Raw/Rifts/Output/chaos_rift.png" "assets/sprites/rifts/"

# HUD (12)
Copy-Item "Yggdrasil_Art/Raw/HUD/Output/counter_*.png" "assets/sprites/hud/"
Copy-Item "Yggdrasil_Art/Raw/HUD/Output/panel_*.png" "assets/sprites/hud/"
Copy-Item "Yggdrasil_Art/Raw/HUD/Output/divider.png" "assets/sprites/hud/"
Copy-Item "Yggdrasil_Art/Raw/HUD/Output/button_*.png" "assets/sprites/hud/"
Copy-Item "Yggdrasil_Art/Raw/HUD/Output/tab_*.png" "assets/sprites/hud/"
```

После копирования — открыть проект в Godot Editor → дождаться автоимпорта `.import` для всех PNG.

---

## Шаг 1. Дорога (TileMap)

### 1.1. Импорт текстур

Открыть Godot Editor → выделить все 8 PNG в `assets/sprites/road/` → Import:
- **Texture2D**
- **2D → Texture → Filter:** включить (для плавного масштабирования)
- **Detect 3D:** выкл

### 1.2. TileSet

Создать `scenes/previews/road_tileset.tres` как **TileSet**:
- Atlas: 256×256 на тайл
- Тайлы: 8 шт.
- **Scale в TileMap:** `256 / 96 = 2.666…` → scale 0.375 (или использовать transform)

### 1.3. TileMapLayer

Создать `RoadTileMapLayer` в основной сцене:
- `z_index = 1` (над окружением, под башнями)
- Назначить TileSet
- Тайлы:
  - `road_horizontal` → cell (x, y) при направлении E/W
  - `road_vertical` → cell (x, y) при направлении N/S
  - `road_turn_NE/NW/SE/SW` → повороты маршрута
  - `road_cross_4` → только визуально, не ветвление

### 1.4. Правила маршрута

Маршрут — массив `path: Array[Vector2i]` в `sim.gd`. Для каждой соседней пары клеток:
- Если `dx != 0` → horizontal tile
- Если `dy != 0` → vertical tile
- Если направление меняется → соответствующий turn tile

---

## Шаг 2. Окружение (фон)

### 2.1. Sprite2D

Создать `Sprite2D` в корне сцены:
- `texture = twilight_forest_ground.png`
- `z_index = 0`
- Размер: 1254×1254
- На поле 15×7 клеток по 96 px = 1440×672 — текстура 1254 px покрывает большую часть
- Режим: **tileable** (бесшовная) → при необходимости `region_rect` + `region_enabled` для повторения

### 2.2. Дополнительные слои окружения — ЗАГЛУШКИ

До генерации комплектов «Парящие террасы» и «Область Хаоса»:
- Использовать `twilight_forest_ground` на всех картах
- Водопады/камни/руины — процедурно или отсутствуют

---

## Шаг 3. Иггдрасиль

### 3.1. Sprite2D

Создать `Sprite2D`:
- `texture = yggdrasil_base.png`
- `z_index = 7` (над врагами/дорогой)
- Позиция: правый край карты
- `offset = (985, 755)` — pivot к основанию ствола
- `scale = 0.5` (1536→768 px, чтобы не перекрывать всю карту)
- Дорога подходит к pivot слева

### 3.2. Анимации — ЗАГЛУШКА

До разделения на слои:
- Использовать ShaderMaterial с `sin(time)` для лёгкого пульса свечения (умножение альфа-канала в области кроны)
- Или статично, без анимации

---

## Шаг 4. Разлом Хаоса

### 4.1. Sprite2D

Создать `Sprite2D`:
- `texture = chaos_rift.png`
- `z_index = 6` (враги выходят из-за foreground edge, но перед основным rift)
- Позиция: левый край карты
- `offset = (1200, 815)` — точка выхода врага на дорогу
- `scale = 0.5` (1536→768 px)

### 4.2. Spawn FX — ЗАГЛУШКА

До отдельных элементов:
- Использовать `spawn_flash` (нет) → заглушка: мгновенное появление врага
- Создать `AnimationPlayer` с fade-in (0→1 modulate alpha, 0.3с)

---

## Шаг 5. Башни

### 5.1. Сцена Tower.tscn

Создать `scenes/previews/tower.tscn` как **Node2D**:
```
Tower (Node2D)
├── Base (Sprite2D)       — неподвижное основание
├── Mechanism (Sprite2D)  — вращаемый механизм (если есть)
├── Core (Sprite2D)       — светящееся ядро
└── SelectionHighlight (Sprite2D) — подсветка/анимация
```

**Настройка на башню:**

| Tower ID | Texture | Scale (→ ~96 px cell) | Pivot (offset × scale) |
|----------|---------|----------------------|------------------------|
| `laser` | `legion.laser.png` | 0.19 (512→96) | (294×0.19, 469×0.19) ≈ (56, 89) |
| `tentacles` | `cult.tentacles.png` | 0.19 | (49, 89) |
| `fire` | `elemental.fire.png` | 0.19 | (42, 89) |
| `haste` | `chrono.haste.png` | 0.18 (512→96) | (53, 89) |
| `roots` | `nature.roots.png` | 0.18 | (46, 89) |
| `poison` | `alchemy.poison.png` | 0.18 | (40, 89) |

> **Замечание:** Scale 0.18–0.19 даёт ~96 px — одна клетка. Башня занимает всю клетку и немного выходит за края (нормально, добавляет глубину). Если нужно строго в клетке, уменьшить до 0.15 (≈77 px).

### 5.2. Отсутствующие 12 башен — ЗАГЛУШКИ

Для `turret, rocket, link, curse, cold, electric, slow, portal, seeds, collector, expander, transmute`:
- **Вариант А:** Цветной круг/квадрат цвета фракции + первая буква имени (Label)
- **Вариант Б:** Placeholder PNG 96×96 с иконкой «?»
- **Вариант В (рекомендуется):** Использовать `approved_style.png` как временный placeholder — или геометрический маркер в `hud.gd` (уже есть процедурная отрисовка)

### 5.3. Размещение на карте

- Каждая башня — отдельный `Node2D` (`Tower` scene)
- `position = cell * 96 + (48, 48)` (центр клетки)
- `z_index = 3`

---

## Шаг 6. Враги

### 6.1. Сцена Enemy.tscn

Создать `scenes/previews/enemy.tscn` как **Node2D**:
```
Enemy (Node2D)
├── Body (Sprite2D)         — основной спрайт
├── StatusOverlay (Sprite2D) — накладка статуса (frostbite/poison/и т.д.)
└── FunctionSign (Sprite2D) — знак функции Хаоса (conductor arc и т.д.)
```

**Настройка по формам:**

| Форма | Texture | Scale (→ ~64 px высота) | Pivot (offset × scale) |
|-------|---------|------------------------|------------------------|
| small | `chaos_basic_small.png` | 0.21 (304→64) | (275×0.21, 290×0.21) ≈ (58, 61) |
| medium | `chaos_basic_medium.png` | 0.15 (414→64) | (378×0.15, 397×0.15) ≈ (57, 60) |
| large | `chaos_basic_large.png` | 0.10 (626→64) | (528×0.10, 600×0.10) ≈ (53, 60) |

### 6.2. Анимации — ЗАГЛУШКА

До генерации листов:
- **Статичный спрайт** (один кадр)
- Добавить `AnimationPlayer` с покачиванием (position.y ±2 px, sin(time)) для имитации idle
- Поворот: `flip_h = true` для движения ← (разрешено для симметричных)

---

## Шаг 7. Боевые VFX

### 7.1. GPUParticles2D

Создать частицы в сцене `CombatVFX` (как autoload или в основной сцене):

**muzzle_flash:**
- `GPUParticles2D`
- `texture = muzzle_flash.png`
- `emitting = true` на 0.1с при выстреле
- Scale: 0.3 (512→154 px, читаемо)
- `z_index = 5`

**tracer:**
- `Sprite2D` между выстрелом и целью
- `texture = tracer.png`
- `offset = (410, 251)`
- Rotation = atan2(to.y - from.y, to.x - from.x)
- Scale.x = distance / 512
- TTL: 0.09с (SHOT_TTL из sim.gd)
- `z_index = 5`

**impact_sparks:**
- `GPUParticles2D` в точке попадания
- `texture = impact_sparks.png`
- `emitting = true` на 0.2с
- Scale: 0.3

**smoke:**
- `GPUParticles2D` в точке взрыва (rocket) / уничтожения врага
- `texture = smoke.png`
- `emitting = true` на 0.5с
- Scale: 0.3

**poison_overlay:**
- `Sprite2D` на враге при отравлении
- `modulate.a` по длительности POISON_TIME (3с)
- `z_index = 8` (над врагом)

**frostbite:**
- `Sprite2D` на враге при обморожении
- `z_index = 8`
- Масштаб под размер врага

### 7.2. Отсутствующие VFX — процедурные ЗАГЛУШКИ

- **Bullet:** `draw_circle` (3 px, yellow) — уже есть в hud.gd
- **Laser beam:** `draw_line` (2 px, red) — уже есть
- **Rocket trail:** `draw_line` + `smoke.png` частицы
- **Зоны (fire, roots, slow, haste, collector):** `draw_circle_arc` полупрозрачным
- **Aura ring:** Тонкий круг цвета фракции, `modulate.a = 0.2`

---

## Шаг 8. Магические связи (Links)

### 8.1. Line2D для связи башен

При `tower.host != SENTINEL`:
- `Line2D` между cell_mod и cell_host
- `width = 4`
- `default_color` по состоянию:
  - preview → Color.CYAN (пунктир через shader)
  - available → Color.GREEN
  - active → Color.GOLD
  - disabled → Color.DIM_GRAY
  - invalid → Color.RED

Альтернативно — `Sprite2D` с текстурами link-ов:
- `tower_active.png` (398×131) → scale 0.5, rotation по вектору
- `tower_beam_middle.png` (382×64) → повторить между головками

### 8.2. Связи врагов (Проводник Хаоса)

- `chaos_conductor_arc.png` между двумя врагами
- `cult_target_link.png` для Культа (тени с печатями)

### 8.3. Частицы передачи свойства

- `property_transfer_motes.png` → `GPUParticles2D` вдоль линии связи

---

## Шаг 9. HUD

### 9.1. Текущая архитектура

Сейчас HUD рисуется процедурно в `hud.gd` (геометрические фигуры, `draw_*`). Замена на спрайты:

### 9.2. Замена компонентов

| Текущий `draw_*` | Новый Sprite2D/TextureRect | Texture |
|------------------|---------------------------|---------|
| Health bar (rect) | `counter_health.png` | 385×122 → scale 0.5 |
| Resource display | `counter_resource.png` | 383×122 → scale 0.5 |
| Wave counter | `counter_wave.png` | 383×121 → scale 0.5 |
| Info panel | `panel_info.png` | 405×179 → scale 0.5 |
| Dock panel | `panel_dock.png` | 409×121 → scale 0.5 |
| Dividers | `divider.png` | 417×38 → scale 0.5 |
| Build/start buttons | `button_normal/highlight/pressed.png` | ~358×131 |

### 9.3. Расположение (альбомная ориентация Android)

```
[Верх: counter_health | counter_resource | counter_wave]
[Центр-низ: panel_dock с табами (tab_legion/cult/elemental)]
[Право: panel_info]
[Низ: button_normal (Start Wave)]
```

### 9.4. Состояния кнопок

```gdscript
# Button states via TextureRect
func _on_button_mouse_entered():
    $Button.texture = preload("res://assets/sprites/hud/button_highlight.png")

func _on_button_mouse_exited():
    $Button.texture = preload("res://assets/sprites/hud/button_normal.png")

func _on_button_pressed():
    $Button.texture = preload("res://assets/sprites/hud/button_pressed.png")
```

### 9.5. Текст поверх спрайтов

Все спрайты HUD — безнадписные (свободные зоны). Использовать `Label` поверх:
- `counter_health` → `Label` «20/20», шрифт 24px
- `counter_resource` → `Label` «100», шрифт 24px
- `counter_wave` → `Label` «Волна 1», шрифт 20px
- `panel_info` → `RichTextLabel` для описания башни

---

## Шаг 10. AssetGallery.tscn (превью всех ассетов)

Создать `scenes/previews/asset_gallery.tscn`:
- **Control root** с ScrollContainer
- **GridContainer** (6 колонок) — по одной карточке на башню (18 карточек, 6 с реальным спрайтом + 12 placeholder)
- **Секция врагов** — 3 спрайта в ряд (small/medium/large)
- **Секция VFX** — 6 анимированных превью
- **Секция Links** — 9 спрайтов
- **Секция Road** — сетка тайлов 4×2
- **Секция HUD** — все 12 компонентов

---

## Шаг 11. Чеклист интеграции

### 11.1. Предварительные условия

- [ ] Все 47 PNG скопированы в `assets/sprites/`
- [ ] Godot Editor открыт, `.import` файлы созданы
- [ ] Структура каталогов `assets/sprites/` соответствует [art-inventory.md](art-inventory.md) §6

### 11.2. Дорога

- [ ] TileSet создан, 8 тайлов настроены
- [ ] TileMapLayer добавлен в основную сцену
- [ ] Клетки маршрута визуализированы тайлами
- [ ] Повороты корректно отображаются (NE/NW/SE/SW)
- [ ] Крестовина — декоративный элемент, не ветвление

### 11.3. Окружение

- [ ] `twilight_forest_ground` размещён как фон (z_index=0)
- [ ] При необходимости — tileable repeat

### 11.4. Иггдрасиль

- [ ] `yggdrasil_base` размещён справа (z_index=7)
- [ ] Pivot (985, 755) настроен через offset
- [ ] Дорога визуально подходит к корням

### 11.5. Разлом

- [ ] `chaos_rift` размещён слева (z_index=6)
- [ ] Точка выхода (1200, 815) совмещена с началом дороги
- [ ] Spawn FX: fade-in через AnimationPlayer (заглушка)

### 11.6. Башни

- [ ] 6 башен из Tower.tscn инстанциируются на карте
- [ ] Scale ~0.18–0.19; pivot настроен
- [ ] 12 отсутствующих → placeholder (геометрия hud.gd)
- [ ] z_index = 3

### 11.7. Враги

- [ ] 3 формы из Enemy.tscn (small/medium/large)
- [ ] Pivot настроен; scale под размер клетки
- [ ] Покачивание idle через AnimationPlayer
- [ ] Движение по маршруту; flip_h для ←

### 11.8. VFX

- [ ] muzzle_flash — частицы при выстреле
- [ ] tracer — Sprite2D между выстрелом и целью
- [ ] impact_sparks — частицы при попадании
- [ ] smoke — частицы при уничтожении
- [ ] poison_overlay — на враге через modulate
- [ ] frostbite — на враге

### 11.9. Links

- [ ] preview → голубой пунктир (или Line2D cyan)
- [ ] available → зелёная стрелка (или Line2D green)
- [ ] active → луч с головками (tower_active.png)
- [ ] disabled → приглушённый (tower_disabled.png)
- [ ] invalid → красный крест (tower_invalid.png)
- [ ] cult_target_link → между целями Культа
- [ ] chaos_conductor_arc → между врагами-проводниками

### 11.10. HUD

- [ ] Три счётчика заменены на спрайты + Label
- [ ] Панели (info, dock) заменены
- [ ] Кнопки (normal/highlight/pressed) с hover-состояниями
- [ ] Табы фракций (legion/cult/elemental)
- [ ] Текст наложен через Label/RichTextLabel

---

## Шаг 12. Что НЕ делать агенту интеграции

- ❌ Не менять `scripts/sim.gd`, `scripts/m2/tower_catalog.gd`, `scripts/hud.gd`
- ❌ Не переименовывать tower ID / enemy функции — маппинг должен совпадать
- ❌ Не удалять процедурную отрисовку из `hud.gd` — добавить спрайты как опцию/поверх
- ❌ Не копировать `Yggdrasil_Art/Raw/` в `assets/` — только в `assets/sprites/`
- ❌ Не создавать `.import` вручную — дать Godot Editor автоимпорт
- ❌ Не менять `project.godot`, если это не добавление autoload/texture import

---

## Приложение A. Быстрый старт (Quick Reference)

```
Game field:    15×7 cells, 96 px/cell → 1440×672 px viewport
Road tiles:    256×256 → scale ×0.375 for 96 px/cell
Tower scale:   ~0.18–0.19 (512→96 px)
Enemy scale:   0.10–0.21 (depending on form, target ~64 px height)
VFX scale:     0.3 (512→154 px, читаемо)
Yggdrasil:     scale 0.5 (1536→768 px)
Rift:          scale 0.5 (1536→768 px)
HUD scale:     0.5 (≈200 px wide panels)
```

## Приложение B. Фракционные цвета (для placeholder/заглушек)

| Фракция | HEX | Применение |
|---------|-----|-----------|
| Легион | `#D4A843` (латунь) | Placeholder, aura ring |
| Культ | `#7B2FBE` (фиолет) | Placeholder, links |
| Элементалисты | `#E8601C` (огонь) | Placeholder |
| Хроно | `#00B4C8` (циан) | Placeholder, portal FX |
| Природа | `#4CAF50` (зелёный) | Placeholder, roots |
| Алхимики | `#8BC34A` (лайм) | Placeholder, poison |

## Приложение C. Файлы .import (автоимпорт Godot)

После копирования PNG в `assets/sprites/`, Godot Editor создаст `.import` файлы автоматически при открытии проекта. Рекомендуемые настройки импорта:

- **Texture2D**
- **Compress → Mode:** VRAM Compressed (для Android)
- **2D → Filter:** On
- **2D → Repeat:** Off (кроме environment ground)
- **Detect 3D:** Off
- **mipmaps:** On (для дальних спрайтов)