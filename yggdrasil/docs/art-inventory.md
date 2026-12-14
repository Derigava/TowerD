# Art Inventory — Yggdrasil (Phase B)

> **Дата:** 2026-11-20  
> **Статус:** Phase B «Инвентаризация» — зафиксированы пробелы, подготовлены требования.  
> **Источник:** `Yggdrasil_Art/Raw/<Category>/Output/*.png`  
> **Целевая структура:** `assets/sprites/<category>/`  
> **Интеграция:** см. [art-integration-plan.md](art-integration-plan.md)

---

## 1. Сводка (Summary)

| Категория | Готово | Частично | Отсутствует | Всего требуется |
|-----------|--------|----------|-------------|-----------------|
| **Towers** | 6 | 0 | 12 | 18 |
| **Enemies** | 3 | 0 | 7+ функций, все анимации | 3 формы × multi-anim |
| **CombatVFX** | 6 | 0 | ~25 (снаряды, статусы, зоны) | 31+ |
| **Links** | 9 | 0 | 4+ (рецепты, стыки) | 13+ |
| **Road** | 8 | 0 | 12+ (вход, выход, мосты, T-тайлы) | 20+ |
| **Environment** | 1 | 0 | 2 комплекта + слои | 3 комплекта |
| **Yggdrasil** | 1 | 0 | 8+ слоёв + анимации | 9+ |
| **Rifts** | 1 | 0 | 6+ элементов + Chrono-порталы | 7+ |
| **HUD** | 12 | 0 | ~40 (иконки, табы, экраны) | 52+ |

**Всего PNG в Output:** 47 шт.  
**Готово к интеграции (статика, альфа проверена):** 47 шт.  
**Требует полной генерации:** ~130+ позиций (раздел 4).

---

## 2. Полный реестр ассетов

### 2.1. Towers (Башни)

| # | ID | Файл | Размер, px | Альфа | Pivot (px) | Назначение | Анимации | Пригодность | Примечания |
|---|----|------|-----------|-------|------------|-----------|----------|-------------|-----------|
| 1 | `legion.laser` | `legion.laser.png` | 512×490 | ✅ | (294, 469) | Лазер Легиона | Статика (idle) | ✅ Готов (статика) | Силуэт утверждён; нужны: idle 4–6 кд, activate/attack, вращаемая верхняя часть, upgrade I→III, selected, under_construction |
| 2 | `cult.tentacles` | `cult.tentacles.png` | 512×490 | ✅ | (258, 470) | Щупальца Культа | Статика (idle) | ✅ Готов (статика) | Нужны: idle 4–6 кд, area attack, upgrade I→III, selected |
| 3 | `elemental.fire` | `elemental.fire.png` | 512×490 | ✅ | (222, 470) | Огонь Элементалистов | Статика (idle) | ✅ Готов (статика) | Нужны: idle, zone attack, burn overlay, upgrade I→III |
| 4 | `chrono.haste` | `chrono.haste.png` | 512×534 | ✅ | (293, 494) | Ускоритель Хроно | Статика (idle) | ✅ Готов (статика) | Нужны: idle, working aura, upgrade I→III, haste pulse |
| 5 | `nature.roots` | `nature.roots.png` | 512×534 | ✅ | (258, 494) | Корни Природы | Статика (idle) | ✅ Готов (статика) | Нужны: idle, area attack, root growth, upgrade I→III |
| 6 | `alchemy.poison` | `alchemy.poison.png` | 512×534 | ✅ | (221, 494) | Яд Алхимиков | Статика (idle) | ✅ Готов (статика) | Нужны: idle, cloud attack, toxin layer, upgrade I→III |

**Отсутствуют (12):**

| # | ID | Имя | Фракция | Роль |
|---|----|-----|---------|------|
| 7 | `legion.turret` | Турель | Легион | Attacker (single, скорострельная) |
| 8 | `legion.rocket` | Ракетница | Легион | Attacker (splash, взрыв) |
| 9 | `cult.link` | Связь | Культ | Modifier (перенос урона) |
| 10 | `cult.curse` | Проклятие | Культ | Attacker + Modifier (порча) |
| 11 | `elemental.cold` | Холод | Элементалисты | Attacker + Modifier (обморожение) |
| 12 | `elemental.electric` | Электричество | Элементалисты | Attacker + Modifier (разряд) |
| 13 | `chrono.slow` | Замедление | Хроно | Aura (замедление) |
| 14 | `chrono.portal` | Временная петля | Хроно | Portal (перенос) |
| 15 | `nature.seeds` | Семена | Природа | Attacker (mine) |
| 16 | `nature.collector` | Сборщик | Природа | Aura (экономика) |
| 17 | `alchemy.expander` | Расширитель | Алхимики | Modifier (радиус) |
| 18 | `alchemy.transmute` | Трансмутация | Алхимики | Producer (материал) |

**Маппинг на `sim.gd` TYPES:** все 18 ID валидны; FACTIONS сверены.  
**Маппинг на `tower_catalog.gd`:** 12 новых ID (rocket … transmute) — код готов, арта нет.

### 2.2. Enemies (Враги Хаоса)

| # | ID | Файл | Размер, px | Альфа | Pivot (px) | Назначение | Анимации | Пригодность | Примечания |
|---|----|------|-----------|-------|------------|-----------|----------|-------------|-----------|
| 1 | `chaos_basic_small` | `chaos_basic_small.png` | 488×304 | ✅ | (275, 290) | Мелкий базовый организм | Статика (1 кадр) | ⚠️ Только поза | Нужны: idle 4–6, walk 6–8 (4 dir), hit 2–4, death 6–8 |
| 2 | `chaos_basic_medium` | `chaos_basic_medium.png` | 667×414 | ✅ | (378, 397) | Средний базовый организм | Статика (1 кадр) | ⚠️ Только поза | То же, что выше |
| 3 | `chaos_basic_large` | `chaos_basic_large.png` | 907×626 | ✅ | (528, 600) | Крупный базовый организм | Статика (1 кадр) | ⚠️ Только поза | То же, что выше |

**Отсутствуют полностью:**

| ID функции | Описание | Требования |
|-----------|----------|------------|
| `chaos.merge` | Слияние | FX слияния + новый слитый силуэт + переходная анимация |
| `chaos.regenerator` | Регенератор | Орган/венчик + целительный импульс к другой твари |
| `chaos.parasite` | Паразит | Остроугольный симбиот + FX высасывания материала |
| `chaos.splitter` | Делитель | Сегментированный панцирь + 2 мелких потомка + FX разрыва |
| `chaos.incubator` | Инкубатор | Массивный носитель + капсулы + FX выпуска потомков |
| `chaos.conductor` | Проводник | Костяные антенны + дуги распределения урона |
| `chaos.exciter` | Возбудитель | Нестабильное ядро + ускоряющие импульсы |

**Также отсутствуют:** модульные накладки функций (наросты/ауры), пиктограммы-сигнатуры (8 шт. для HUD), листы анимаций по направлениям.

### 2.3. CombatVFX (Боевые эффекты)

| # | ID | Файл | Размер, px | Альфа | Pivot (px) | Назначение | Пригодность | Примечания |
|---|----|------|-----------|-------|------------|-----------|-------------|-----------|
| 1 | `muzzle_flash` | `muzzle_flash.png` | 512×512 | ✅ | (262, 252) | Золотая вспышка выстрела | ✅ Готов | Точка выстрела башни |
| 2 | `tracer` | `tracer.png` | 512×512 | ✅ | (410, 251) | Золотой след снаряда → | ✅ Готов | Позиция головной части |
| 3 | `impact_sparks` | `impact_sparks.png` | 512×512 | ✅ | (243, 237) | Янтарные искры попадания | ✅ Готов | Точка попадания |
| 4 | `smoke` | `smoke.png` | 512×512 | ✅ | (240, 430) | Серо-лавандовый дым | ✅ Готов | Точка появления дыма |
| 5 | `poison_overlay` | `poison_overlay.png` | 512×512 | ✅ | (256, 256) | Лаймовые капли яда | ✅ Готов | Отдельный слой снаряда |
| 6 | `frostbite` | `frostbite.png` | 512×512 | ✅ | (249, 254) | Голубые ледяные осколки | ✅ Готов | Центр цели |

**Отсутствуют:**

| Категория | Позиции |
|-----------|---------|
| Снаряды | bullet (turret), rocket + trail, laser beam head/mid/tail, tentacle swipe, curse mark, cold shard, electric arc, seed mine, root spine |
| Зоны/области | fire_zone, root_zone, slow_aura, haste_aura, collector_aura, expander_ring |
| Статусные накладки | slow_overlay, electric_charge, portal_used, curse_stigma, merge_fx, heal_pulse, parasite_drain, split_burst, incubate_hatch, conductor_arc_fx, exciter_pulse |
| Статусные иконки | 18+ иконок (poison, frostbite, slow, burn, charge, curse, portal_used, merge, heal, parasite, split, incubate, conductor, exciter, link, expand, haste, collect) |

### 2.4. Links (Магические связи)

| # | ID | Файл | Размер, px | Альфа | Pivot | Назначение | Пригодность | Примечания |
|---|----|------|-----------|-------|-------|-----------|-------------|-----------|
| 1 | `tower_preview` | `tower_preview.png` | 344×50 | ✅ | center | Голубой пунктир предпросмотра | ✅ Готов | |
| 2 | `tower_available` | `tower_available.png` | 304×55 | ✅ | center | Салатовая стрелка допустимой связи | ✅ Готов | |
| 3 | `tower_active` | `tower_active.png` | 398×131 | ✅ | center | Активный луч с головками | ✅ Готов | |
| 4 | `tower_disabled` | `tower_disabled.png` | 309×53 | ✅ | center | Приглушённые звенья с разрывом | ✅ Готов | |
| 5 | `tower_invalid` | `tower_invalid.png` | 299×76 | ✅ | center | Красная линия с крестом | ✅ Готов | |
| 6 | `cult_target_link` | `cult_target_link.png` | 390×133 | ✅ | center | Теневые нити Культа с печатями | ✅ Готов | Связь между целями |
| 7 | `chaos_conductor_arc` | `chaos_conductor_arc.png` | 357×130 | ✅ | center | Дуга Проводника с костяными наконечниками | ✅ Готов | Связь врагов |
| 8 | `property_transfer_motes` | `property_transfer_motes.png` | 283×93 | ✅ | center(0.5,0.5) | Частицы передачи свойства → | ✅ Готов | |
| 9 | `tower_beam_middle` | `tower_beam_middle.png` | 382×64 | ✅ | center(0.5,0.5) | Промежуточный участок луча | ⚠️ Стык | Бесшовное повторение требует доработки стыка |

**Отсутствуют:** раздельные головки луча (head/tail caps), визуалы рецептов (Корни-сборщики, Резонансный лазер), линия от башни к корням Иггдрасиля.

### 2.5. Road (Дорожные тайлы)

| # | ID | Файл | Размер, px | Альфа | Pivot | Назначение | Пригодность | Примечания |
|---|----|------|-----------|-------|-------|-----------|-------------|-----------|
| 1 | `road_horizontal` | `road_horizontal.png` | 256×256 | ✅ | (128, 128) | Горизонтальный прямой участок | ✅ Готов | Кромки проверены |
| 2 | `road_vertical` | `road_vertical.png` | 256×256 | ✅ | (128, 128) | Вертикальный прямой участок | ✅ Готов | Кромки проверены |
| 3 | `road_turn_NE` | `road_turn_NE.png` | 256×256 | ✅ | (128, 128) | Поворот N→E | ✅ Готов | Кромки проверены |
| 4 | `road_turn_NW` | `road_turn_NW.png` | 256×256 | ✅ | (128, 128) | Поворот N→W | ✅ Готов | Кромки проверены |
| 5 | `road_turn_SE` | `road_turn_SE.png` | 256×256 | ✅ | (128, 128) | Поворот S→E | ✅ Готов | Кромки проверены |
| 6 | `road_turn_SW` | `road_turn_SW.png` | 256×256 | ✅ | (128, 128) | Поворот S→W | ✅ Готов | Кромки проверены |
| 7 | `road_cross_4` | `road_cross_4.png` | 256×256 | ✅ | (128, 128) | Крестовина 4 направления | ✅ Готов | Декоративный, не ветвление |
| 8 | `road_debug_preview` | `road_debug_preview.png` | 256×256 | ✅ | (128, 128) | Превью-сборка | ✅ Готов | 128 px/клетка |

**Отсутствуют:** road_entrance (вход от разлома), road_exit_roots (выход к корням), road_bridge_h/v (мосты), road_t_N/E/S/W (T-тайлы декора), road_portal_anchor_in/out (якоря Хроно), road_broken (сломанные сегменты), road_edge (плавные кромки), road_device_area (площадка Хроно-устройства).

### 2.6. Environment (Окружение)

| # | ID | Файл | Размер, px | Альфа | Pivot | Назначение | Пригодность | Примечания |
|---|----|------|-----------|-------|-------|-----------|-------------|-----------|
| 1 | `twilight_forest_ground` | `twilight_forest_ground.png` | 1254×1254 | ❌ | (0,0) tile | Базовый грунт сумеречного леса | ⚠️ Один слой | Непрозрачный; бесшовный по 40 px стыкам |

**Отсутствуют полностью:**
- Комплект «Парящие террасы с водопадами» (ground, water, waterfalls, floating rocks, vines)
- Комплект «Область Хаоса» (scorched ground, corruption, dark crystals)
- Отдельные слои: vegetation, rocks, ruins, shadows, foreground, ambient particles
- Площадки строительства: free, occupied, highlighted, ghost, invalid, under_construction
- Мостовые арки/подпорки (совместимые с Road)

### 2.7. Yggdrasil (Иггдрасиль)

| # | ID | Файл | Размер, px | Альфа | Pivot (px) | Назначение | Пригодность | Примечания |
|---|----|------|-----------|-------|------------|-----------|-------------|-----------|
| 1 | `yggdrasil_base` | `yggdrasil_base.png` | 1536×1024 | ✅ | (985, 755) | Сборный силуэт Мирового древа | ⚠️ Один слой | Все слои в одном спрайте |

**Отсутствуют:** раздельные слои (roots_back, trunk, crown_back, crown_front, inner_light, roots_front, ground_contact_shadow, damage_overlay, health_reaction), idle_particles, анимации (pulse idle, damage react, enhanced glow, fading), LOD (дальний вариант).

### 2.8. Rifts (Разлом Хаоса)

| # | ID | Файл | Размер, px | Альфа | Pivot (px) | Назначение | Пригодность | Примечания |
|---|----|------|-----------|-------|------------|-----------|-------------|-----------|
| 1 | `chaos_rift` | `chaos_rift.png` | 1536×1024 | ✅ | выход ~(1200, 815) | Разлом Хаоса | ⚠️ Один слой | Все элементы в одном спрайте |

**Отсутствуют:** раздельные элементы (rift_frame, rift_vortex, rift_shards, rift_shadow, spawn_flash), foreground edge (перекрытие врага при выходе), Chrono-порталы (chrono_entry, chrono_exit, chrono_device, teleport_out, teleport_in, temporal_mark_used, invalid_marker).

### 2.9. HUD (Интерфейс)

| # | ID | Файл | Размер, px | Альфа | Pivot | Назначение | Пригодность | Примечания |
|---|----|------|-----------|-------|-------|-----------|-------------|-----------|
| 1 | `counter_health` | `counter_health.png` | 385×122 | ✅ | TL | Счётчик здоровья | ✅ Готов | Свободная зона под число |
| 2 | `counter_resource` | `counter_resource.png` | 383×122 | ✅ | TL | Счётчик материала | ✅ Готов | Свободная зона под число |
| 3 | `counter_wave` | `counter_wave.png` | 383×121 | ✅ | TL | Счётчик волны | ✅ Готов | Свободная зона под число |
| 4 | `panel_info` | `panel_info.png` | 405×179 | ✅ | TL | Информационная панель | ✅ Готов | Под текст/описание |
| 5 | `panel_dock` | `panel_dock.png` | 409×121 | ✅ | TL | Панель-док | ✅ Готов | |
| 6 | `divider` | `divider.png` | 417×38 | ✅ | center | Разделитель | ✅ Готов | |
| 7 | `button_normal` | `button_normal.png` | 356×131 | ✅ | center | Кнопка (normal) | ✅ Готов | |
| 8 | `button_highlight` | `button_highlight.png` | 359×131 | ✅ | center | Кнопка (hover) | ✅ Готов | Ширина +3 px vs normal |
| 9 | `button_pressed` | `button_pressed.png` | 357×131 | ✅ | center | Кнопка (pressed) | ✅ Готов | Ширина +1 px vs normal |
| 10 | `tab_legion` | `tab_legion.png` | 386×139 | ✅ | center | Вкладка «Легион» | ✅ Готов | |
| 11 | `tab_cult` | `tab_cult.png` | 387×139 | ✅ | center | Вкладка «Культ» | ✅ Готов | |
| 12 | `tab_elemental` | `tab_elemental.png` | 388×139 | ✅ | center | Вкладка «Элементалисты» | ✅ Готов | |

**Отсутствуют:**

| Категория | Позиции |
|-----------|---------|
| Табы фракций | chrono, nature, alchemy (3 шт.) |
| Иконки башен | 18 шт. по утверждённым силуэтам |
| Фракционные знаки | 6 шт. (легион, культ, элементалисты, хроно, природа, алхимики) |
| Сигнатуры Хаоса | 8 шт. (basic, merge, regen, parasite, split, incubator, conductor, exciter) |
| Статусные иконки | 12+ шт. (poison, burn, frostbite, slow, charge, curse, link, portal_used, expand, haste, collect, transmute) |
| Индикаторы | health_bar, upgrade_available, recipe_active, material_gain/loss, parasite_drain |
| Экраны | pause, victory, defeat, settings |
| Прочее | tower_card_bg, mod_slot (0/1/2), range_indicator, target_priority, price_highlight, insufficient_material, build_ghost, sell_highlight |

---

## 3. Маппинг на игровые сущности (код)

### 3.1. Tower ID → Asset

| Tower ID (sim.gd TYPES) | Фракция | Роль | Asset файл | Статус |
|-------------------------|---------|------|-----------|--------|
| `turret` | Легион | Attacker (M1) | ❌ | Нет |
| `laser` | Легион | Attacker (M1) | `legion.laser.png` | ✅ Статика |
| `rocket` | Легион | Attacker (M2) | ❌ | Нет |
| `tentacles` | Культ | Attacker (M1) | `cult.tentacles.png` | ✅ Статика |
| `link` | Культ | Modifier (M2) | ❌ | Нет |
| `curse` | Культ | Attacker+Mod (M2) | ❌ | Нет |
| `fire` | Элементалисты | Attacker+Mod (M2) | `elemental.fire.png` | ✅ Статика |
| `cold` | Элементалисты | Attacker+Mod (M2) | ❌ | Нет |
| `electric` | Элементалисты | Attacker+Mod (M2) | ❌ | Нет |
| `slow` | Хроно | Aura (M1) | ❌ | Нет |
| `portal` | Хроно | Portal (M2) | ❌ | Нет |
| `haste` | Хроно | Aura (M2) | `chrono.haste.png` | ✅ Статика |
| `roots` | Природа | Attacker (M2) | `nature.roots.png` | ✅ Статика |
| `seeds` | Природа | Attacker (M2) | ❌ | Нет |
| `collector` | Природа | Aura (M2) | ❌ | Нет |
| `poison` | Алхимики | Attacker+Mod (M1) | `alchemy.poison.png` | ✅ Статика |
| `expander` | Алхимики | Modifier (M1) | ❌ | Нет |
| `transmute` | Алхимики | Producer (M2) | ❌ | Нет |

### 3.2. Enemy function → Asset

| Функция (Chaos) | В GDD | В sim.gd (specials) | Asset | Статус |
|-----------------|-------|--------------------|-------|--------|
| normal | ✅ | `"normal"` | small/medium/large (статика) | ⚠️ Только поза |
| healer / regenerator | ✅ | `"healers"` (M1) | ❌ | Нет |
| merge | ✅ | `"merge"` | ❌ | Нет |
| split / splitter | ✅ | `"split"` | ❌ | Нет |
| parasite | ✅ | `"parasite"` | ❌ | Нет |
| conductor | ✅ | `"conductor"` | ❌ | Нет |
| incubator | ✅ | `"incubator"` | ❌ | Нет |
| agitator / exciter | ✅ | `"agitator"` | ❌ | Нет |

### 3.3. VFX → Attack kind (из sim.gd / tower_catalog.gd)

| Attack kind | Используется | VFX Asset | Статус |
|------------|-------------|-----------|--------|
| single (turret) | turret, cold, electric | muzzle_flash + tracer + impact_sparks | ⚠️ Нет bullet |
| beam (laser) | laser | ❌ | Нет beam head/mid/tail |
| area (tentacles) | tentacles | ❌ | Нет swipe FX |
| cloud (poison) | poison, curse | poison_overlay | ⚠️ Нет curse cloud |
| splash (rocket) | rocket | tracer (reuse) + smoke | ⚠️ Нет rocket+explosion |
| zone (fire) | fire | ❌ | Нет fire_zone |
| mine (seeds) | seeds | ❌ | Нет seed_mine |
| aura | slow, haste, collector | ❌ | Нет aura circles |

---

## 4. Пробелы для генерации (Gap Analysis)

### 4.1. Критические (блокируют интеграцию в Godot)

1. **12 отсутствующих башен** — без них код TYPES/FACTIONS/ATTACKERS не имеет визуального представления.
2. **Анимации врагов** — один статичный кадр на форму; нет walk/idle/hit/death листов.
3. **Снаряды для M1/M2 атак** — bullet, rocket, laser beam, tentacle swipe, curse cloud, fire zone, root area, seed mine, cold shard, electric arc.
4. **Tower upgrade states (I→III)** — разница уровней визуально не выражена.
5. **Chrono-порталы** — устройство + входной/выходной якоря отсутствуют полностью.

### 4.2. Крупные (блокируют полноценный геймплей)

6. **7 функций Хаоса** — merge, regen, parasite, splitter, incubator, conductor, exciter — без визуальных отличий.
7. **Раздельные слои Иггдрасиля** — нельзя анимировать слои по отдельности.
8. **Раздельные элементы Разлома** — нельзя сделать foreground edge, spawn FX.
9. **Статусные накладки** — отравление, обморожение, замедление и т.д. не видны на врагах.
10. **Aura-зоны** — slow/haste/collector зоны не визуализированы.

### 4.3. Средние (HUD, окружение, декор)

11. **3 таба фракций** (Хроно, Природа, Алхимия).
12. **18 иконок башен** + 6 фракционных знаков + 8 сигнатур Хаоса.
13. **Статусные иконки** (12+ шт.).
14. **2 недостающих комплекта окружения** (террасы + область Хаоса).
15. **Дорожные тайлы:** entrance, exit_roots, bridge, T-тайлы, portal anchors.

### 4.4. График генерации (рекомендуемый)

| Волна | Содержание |
|-------|-----------|
| Wave 2 | 12 башен (turret, rocket, link, curse, cold, electric, slow, portal, seeds, collector, expander, transmute) |
| Wave 3 | Анимации врагов (idle, walk, hit, death для 3 форм) + 7 функций Хаоса |
| Wave 4 | Снаряды + зоны + статусные накладки |
| Wave 5 | Раздельные слои Иггдрасиля + Разлома + Chrono-порталы |
| Wave 6 | HUD: иконки, табы, экраны |
| Wave 7 | Окружение (2 комплекта) + дорожные спец-тайлы |

---

## 5. Технические параметры (pivot, scale, sizes)

### 5.1. Игровое поле и масштаб

| Параметр | Значение |
|----------|---------|
| Размер поля (клетки) | 15×7 (W×H) — `sim.gd: WIDTH=15, HEIGHT=7` |
| Baseline клетки | ~64 px (заявлено в задании); дорожный debug_preview — 128 px/клетка |
| Рекомендуемый игровой масштаб клетки | **96 px** (из PROMPT §1, компромисс 64↔128) |
| Тайлы дороги | 256×256 → scale ×0.375 для 96 px/клетка |

### 5.2. Pivot points

| Категория | Правило привязки |
|-----------|-----------------|
| Башни | Центр основания (нижняя опора), указан в WAVE01.md |
| Враги | Между лап, линия опоры (NOTES.md) |
| Дорожные тайлы | Центр (128, 128) — ROAD_WAVE1.md |
| VFX (снаряды) | Точка эмиссии: muzzle_flash на стволе, tracer на головной части |
| VFX (попадания) | Центр цели: impact_sparks, frostbite |
| Links (связи) | Левый край (модификатор) → правый край (носитель), центры головок |
| Links (beam) | Центр (0.5, 0.5) для среднего участка |
| Иггдрасиль | Основание ствола между корнями (985, 755) |
| Разлом | Выход на дорожку ~(1200, 815) |
| HUD | Левый верхний угол для панелей, центр для кнопок |

### 5.3. Слои (z-order)

```
Layer 0: Environment (ground, water, vegetation, ruins — behind)
Layer 1: Road tiles
Layer 2: Yggdrasil roots_back, Rift frame
Layer 3: Towers (base + mechanism + core)
Layer 4: Enemies
Layer 5: VFX projectiles, impacts
Layer 6: Links (beams between towers/enemies)
Layer 7: Yggdrasil trunk/crown, Rift foreground
Layer 8: Foreground environment (overlap)
Layer 9: HUD (topmost)
```

---

## 6. Целевая структура `assets/sprites/`

```
assets/sprites/
├── towers/
│   ├── legion/
│   │   ├── legion.laser.png          # 512×490 → scale ~0.19 for 96px cell
│   │   ├── legion.turret.png         # ❌ Wave 2
│   │   └── legion.rocket.png         # ❌ Wave 2
│   ├── cult/
│   │   ├── cult.tentacles.png
│   │   ├── cult.link.png             # ❌
│   │   └── cult.curse.png            # ❌
│   ├── elemental/
│   │   ├── elemental.fire.png
│   │   ├── elemental.cold.png        # ❌
│   │   └── elemental.electric.png    # ❌
│   ├── chrono/
│   │   ├── chrono.slow.png           # ❌
│   │   ├── chrono.portal.png         # ❌
│   │   └── chrono.haste.png
│   ├── nature/
│   │   ├── nature.roots.png
│   │   ├── nature.seeds.png          # ❌
│   │   └── nature.collector.png      # ❌
│   └── alchemy/
│       ├── alchemy.poison.png
│       ├── alchemy.expander.png      # ❌
│       └── alchemy.transmute.png     # ❌
├── enemies/
│   ├── chaos_basic_small.png
│   ├── chaos_basic_medium.png
│   └── chaos_basic_large.png
├── vfx/
│   ├── muzzle_flash.png
│   ├── tracer.png
│   ├── impact_sparks.png
│   ├── smoke.png
│   ├── poison_overlay.png
│   └── frostbite.png
├── road/
│   ├── road_horizontal.png
│   ├── road_vertical.png
│   ├── road_turn_NE.png
│   ├── road_turn_NW.png
│   ├── road_turn_SE.png
│   ├── road_turn_SW.png
│   ├── road_cross_4.png
│   └── road_debug_preview.png
├── environment/
│   └── twilight_forest_ground.png
├── yggdrasil/
│   └── yggdrasil_base.png
├── rifts/
│   └── chaos_rift.png
└── hud/
    ├── counter_health.png
    ├── counter_resource.png
    ├── counter_wave.png
    ├── panel_info.png
    ├── panel_dock.png
    ├── divider.png
    ├── button_normal.png
    ├── button_highlight.png
    ├── button_pressed.png
    ├── tab_legion.png
    ├── tab_cult.png
    └── tab_elemental.png
```

**Структура создана** (`assets/sprites/` с подкаталогами), **файлы НЕ скопированы** — ожидается команда оркестратора на копирование. Команда для PowerShell:

```powershell
# Башни
Copy-Item "Yggdrasil_Art/Raw/Towers/Output/legion.laser.png" "assets/sprites/towers/legion/"
Copy-Item "Yggdrasil_Art/Raw/Towers/Output/cult.tentacles.png" "assets/sprites/towers/cult/"
Copy-Item "Yggdrasil_Art/Raw/Towers/Output/elemental.fire.png" "assets/sprites/towers/elemental/"
Copy-Item "Yggdrasil_Art/Raw/Towers/Output/chrono.haste.png" "assets/sprites/towers/chrono/"
Copy-Item "Yggdrasil_Art/Raw/Towers/Output/nature.roots.png" "assets/sprites/towers/nature/"
Copy-Item "Yggdrasil_Art/Raw/Towers/Output/alchemy.poison.png" "assets/sprites/towers/alchemy/"

# Враги
Copy-Item "Yggdrasil_Art/Raw/Enemies/Output/*.png" "assets/sprites/enemies/"

# VFX
Copy-Item "Yggdrasil_Art/Raw/CombatVFX/Output/*.png" "assets/sprites/vfx/"

# Дорога
Copy-Item "Yggdrasil_Art/Raw/Road/Output/*.png" "assets/sprites/road/"

# Окружение
Copy-Item "Yggdrasil_Art/Raw/Environment/Output/*.png" "assets/sprites/environment/"

# Иггдрасиль
Copy-Item "Yggdrasil_Art/Raw/Yggdrasil/Output/*.png" "assets/sprites/yggdrasil/"

# Разлом
Copy-Item "Yggdrasil_Art/Raw/Rifts/Output/*.png" "assets/sprites/rifts/"

# HUD
Copy-Item "Yggdrasil_Art/Raw/HUD/Output/*.png" "assets/sprites/hud/"
```

> ⚠️ Godot `.import` файлы необходимо пересоздать после копирования — вручную или через Editor.

---

## 7. Примечания по качеству

| Проблема | Затронутые ассеты | Рекомендация |
|----------|-------------------|-------------|
| Крупный исходный размер (512–1536 px) | Все | Downscale до 128–256 px для runtime; исходники в source_generated/ |
| Стык beam_middle | tower_beam_middle | Доработать для бесшовного повторения (tileable) |
| Непрозрачный environment ground | twilight_forest_ground | OK — фоновый слой, альфа не требуется |
| Один слой Yggdrasil/Rift | yggdrasil_base, chaos_rift | Разделить на слои для анимации и z-order |
| Разная ширина кнопок | button_normal/highlight/pressed | Использовать единый размер контрола; разница ±3 px |
| Нет анимаций нигде | Все категории | Все 47 PNG — статика; требуется генерация листов |