# Комбо, Join, Link и Fusion (Onslaught 2) — игровая спека

Статус: draft для M3. Источник истины — AS2 (`reference/as2/__Packages/...`) и экстракция (`game/data/*.json`).
Все числа ниже взяты из AS2 буквально; где число не найдено — стоит «уточнить».

Обозначения: `r` = red, `g` = green, `b` = blue, `y` = yellow. «Турель-кастер» — турель, которая
непосредственно стреляет комбо (Combonly после трансформа или обычная турель в assist-режиме).

---

## 1. Обзор: четыре сущности и как игрок их запускает

### 1.1 Что есть что

| Сущность | Что это по факту | Файлы |
|---|---|---|
| **Join** | Ручное «подчинение» до 3 турелей одному **Targeter**. Targeter раздаёт им свою цель, и они стреляют по ней, даже если цель вне их собственного радиуса. Это UI-назначение, а не близость: курсор должен попасть в турель (±17 px). | `TurretJoiner.as:73-147`, `turrets/TurretTargeter.as:160-269` |
| **Combo (Combonly)** | Отдельная турель `Combonly` (cost **5000**, unlock 1600). Сканирует цветные турели в радиусе **70 px**, предлагает доступные комбо, по клику **навсегда пожирает** нужный набор союзников и превращается в обычную турель-пушку, которая затем **бесконечно повторяет** это комбо каждые `recharge` мс. | `turrets/TurretCombonly.as:251-602`, `Combos.as` |
| **Combo (assist)** | Обычная цветная турель, у которой `combo_capable=true` (апгрейд damage до 100 %), стреляет комбо сама, а соседние цветные турели уходят в **перезарядку** (`combo_next`), но **не уничтожаются**. Условия у каждого класса свои (для Green — `TurretGreen.as:180-198`). | `Turret.as:1423-1660`, `TurretGreen.as` |
| **Link** | Цепочка зелёных лазеров: лидер выстреливает один снаряд, в который суммируется урон соседних `link_capable` турелей, готовых стрелять, с множителем **1.25**. Соседи при этом реально тратят свой выстрел (визуально стреляют). | `Turret.as:1824-1950`, `TurretGreen.as:107-198` |
| **Fusion** | Отдельная покупаемая супер-турель (cost **12000**, unlock 1400). Соседние `fusion_capable` турели (Green, Yellow) стреляют **в неё**; она накапливает их урон ×**1.15** и раз в **6000 мс** выпускает накопленное одним мощным выстрелом. | `turrets/TurretFusion.as:1-368` |

> Важно: Fusion — **не слияние турелей**. Это самостоятельная постройка, которая «собирает» выстрелы
> соседей. В `ModDefaults.as:287-309` у неё обычные `turret_cost/turret_unlock`; никакого merge-кода нет.

### 1.2 Как игрок это запускает (UX-петля)

**Join**
1. Игрок выбирает Targeter (клик по турели → `TurretManager.turretSelect`, `TurretManager.as:80-119`).
2. Нажимает кнопку Join (`TurretManager.turretJoin`, `TurretManager.as:546-563`) → `Targeter.joinFrom()`.
3. Появляется `TurretJoiner`, следующий за курсором (`TurretJoiner.as:36-72`). Курсор подсвечивается:
   - зелёная линия/`CanJoin` — можно присоединить;
   - жёлтая (`AlreadyJoined`) — уже в группе, клик **отсоединит**;
   - красная (`CannotJoin`) — нельзя (`join_possible=false`, вне PlayArea, далеко).
4. Клик (`onRelease`) → `joinTo` или `joinUnjoin`. Лимит 3, при переполнении вытесняется самый старый.
5. Линии группы рисуются от Targeter к каждой турели (`joinShow`, `TurretTargeter.as:218-240`).

**Combonly**
1. Постройка Combonly (5000). Она не стреляет (`weapon_damage=0`, `weapon_type=undefined`).
2. Раз в **1000 мс** (`setInterval(...,1000)`, `TurretCombonly.as:83`) она пересканирует округу
   (`comboScan`) и в режиме `cycle` переключает предлагаемое комбо, подсвечивая цветом (`TheColour`).
3. Клик по Combonly (`onPress`, строки 183-212) фиксирует текущее предложение:
   `combo_mode="fire"`, `combo_to_fire=...`, `combo_take=...`, затем `comboChoose(цвет)`.
4. `comboChoose` проверяет наличие, **удаляет** выбранных союзников (`active=false` → `turretSold` → `removeMyself`),
   переносит их `cash_value` кастеру, вешает пушку (`MissileLauncher`/`SparkGun`/`Laser`/`Cannon`)
   и через **1.5 с** включает `comboActivate` (стрельба).
5. Дальше кастер сам ищет цель в своём радиусе и стреляет комбо каждые `recharge` мс с `combo_silent=true`
   (без повторного пожирания).

**Assist-комбо**: апгрейд damage до 100 % (`comboActivate`, `Turret.as:1423-1441`) → турель сама
выбирает комбо по своим условиям и тратит перезарядку соседей.

**Fusion**: просто постройка; игрок ставит её рядом с Green/Yellow, чтобы те «кормили» её.

Горячие клавиши в AS2 не найдены (кнопки — UI-методы `TurretManager`). Для Godot предлагаем:
`J` — join, `ЛКМ` — подтвердить комбо у Combonly, `X` — отсоединить всё (уточнить в `GameStatus`/опциях, не читали).

---

## 2. Join: правила, лимиты, группа, отображение

### 2.1 Кто с кем соединяется

| Правило | Значение | Источник |
|---|---|---|
| Кто может инициировать join | Только `Targeter` (единственный класс с `joinFrom/joinTo`) | `TurretTargeter.as:160-269` |
| Кого можно присоединить | Любая турель с `join_possible=true` (по умолчанию true) | `Turret.as:148`, `TurretJoiner.as:122` |
| Кого нельзя | Модификаторы (`TurretModify.as:48`: `join_possible=false`) | `TurretModify.as:48` |
| Ограничение по цвету/типу | **Нет** | — |
| Лимит группы | `join_max = 3` | `Turret.as:149` |
| Поведение при переполнении | `join_to.shift()` → вытесняется первый (FIFO), затем `push` | `TurretTargeter.as:183-187` |
| Повторный join той же турели | `joinToAlready` → true, ничего не меняется | `TurretTargeter.as:179-182, 257-269` |
| Отсоединение | `joinUnjoin(tur)` фильтрует массив | `TurretTargeter.as:194-212` |
| Сам себя | `if(_loc9_ == this.turret) return false` | `TurretJoiner.as:118-121` |
| Вне игрового поля | `PlayArea.hitTest` обязателен | `TurretJoiner.as:84-87` |

### 2.2 Геометрия и «радиус»

Join — это **не радиус вокруг Targeter**, а снап курсора на турель:

| Параметр | Значение | Источник |
|---|---|---|
| Поисковый бокс вокруг курсора | `±30 px` по X и Y | `TurretJoiner.as:78-81, 95` |
| Максимальная дистанция курсор→турель | `17 px` (иначе `return false`) | `TurretJoiner.as:82, 109-112` |
| Снап | при `< 17 px` курсор телепортируется в центр турели | `TurretJoiner.as:113-117` |
| Выбор из нескольких | ближайшая по `trigDistanceTo` | `TurretJoiner.as:88-104` |

### 2.3 Что даёт группа

`Targeter.update()` (строки 94-121) каждый тик:
1. Берёт цель `targetAvailableOrAcquire(...)` по своему `weapon_range_effective` и `target_type="fast"`.
2. Ведёт луч (`targetPaint`) и вызывает `turretTryFiring(target)`.
3. `turretTryFiring` (122-145) **для каждого** `join_to` вызывает `turretTryFiring(the_target)` и `turretBearTarget(the_target)`.

Следствия, которые надо воспроизвести:
- присоединённые турели получают **чужую цель** и ведут огонь по ней;
- проверки дистанции у присоединённой турели в этом пути **нет** — она стреляет по цели Targeter
  даже за пределами своего радиуса (это и есть основная ценность);
- Targeter сам урона не наносит (`weapon_damage=0`), он «сенсор»;
- `target_reacquire=true` → после залпа цель сбрасывается (перевыбор каждый цикл).

### 2.4 Отображение

| Элемент | Значение | Источник |
|---|---|---|
| Контейнеры линий | `JoinLinesIn`, `JoinLinesOut` в `OverlayManager` | `TurretTargeter.as:70-77` |
| Стиль | `lineStyle(5, 16750848, 20)`, GlowFilter `16750848/20/4/4/2` | `TurretTargeter.as:229-230` |
| Анимация | fade-in/out `0.3 c` (`autoAlpha` 0→100) | `TurretTargeter.as:238-239, 241-249` |
| Маркеры Join-курсора | `CanJoin` (зелёный, линия `4521796`), `AlreadyJoined` (жёлтый, `16777062`), `CannotJoin` (красный, `16729156`) | `TurretJoiner.as:43-68` |
| Луч Targeter→цель | `lineStyle(1, 16729156, 60)` + GlowFilter | `TurretTargeter.as:146-159` |

### 2.5 Крайние случаи join

- **Продажа Targeter**: `onSell` → `joinHide()` + `target_beam.removeMovieClip()`; линии исчезают,
  `join_to` умирает вместе с объектом. Присоединённые турели не ломаются (обратных ссылок нет).
- **Продажа присоединённой турели**: `TurretManager.turretSold` шлёт `notifyGone` всем;
  `Targeter.onTurretGone` → `joinUnjoin`. (`TurretManager.as:320-335`, `TurretTargeter.as:90-93`).
- **Перемещение**: `TurretManager.turretMove` → `turretMoved()` + `notifyMove` всем; линии перерисовываются.
- **Пауза/конец игры**: `turretJoin` блокируется при `game_paused`/`game_over` (`TurretManager.as:546-563`).
- **Сохранение/загрузка**: `turretGetLayout` (`TurretManager.as:411-437`) **не сохраняет** `join_to`.
  После загрузки группа распадается. Для Godot — сохранять явно (см. §7).

---

## 3. Комбо: полный список `combo_data`

Источник чисел: `Combos.as:40-205`; дубликат в `game/data/mods.json:627-789`. `Combos.data()` применяет
моды (`mod.modCombo`), `data_raw()` — нет (`Combos.as:11-26`). Ниже — `data_raw`.

### 3.1 Снаряды/кластеры (projectile-комбо)

| id | recharge, мс | bullet_damage | blast_damage | blast_type | cluster_qty | cluster_damage | cluster_holding | Прочее |
|---|---:|---:|---:|---|---:|---:|---|---|
| `clusterbomb` | 5000 | 5 000 000 | 7 000 000 | BlastSmall | 6 | 3 300 000 | true | — |
| `sparky_clusterbomb` | 5000 | 5 500 000 | 4 700 000 | BlastSmall | 8 | 800 000 | true | `cluster_type=ClusterSpark` |
| `big_clusterbomb` | 6200 | 8 000 000 | 8 000 000 | BlastLarge | 10 | 4 500 000 | true | — |
| `big_sparky_clusterbomb` | 6200 | 6 000 000 | 5 000 000 | BlastLarge | 12 | **15 000** | true | `ClusterSpark` |
| `laser_clusterbomb` | 10000 | 2 000 000 | 4 000 000 | BlastMedium | 5 | 2 000 000 | true | `cluster_laser_damage=700 000` |
| `big_laser_clusterbomb` | 11400 | 4 000 000 | 6 000 000 | BlastLarge | 5 | 2 000 000 | true | `cluster_laser_damage=900 000` |

### 3.2 Минные комбо (летят в точку дороги)

| id | recharge | bullet_damage | blast_damage | blast_type | qty | cluster_damage | Прочее |
|---|---:|---:|---:|---|---:|---:|---|
| `landmine` | 7000 | 10 000 000 | 9 000 000 | BlastSmall | — | — | снаряд `Landmine`, `move_speed=220` |
| `big_landmine` | 7000 | 9 000 000 | 15 000 000 | BlastLarge | — | — | `LandmineBig`, 220 |
| `sparky_landmine` | 7000 | 9 000 000 | 15 000 000 | BlastSmall | 8 | **не задан** | `LandmineSparky`, `ClusterSpark`, 220 |
| `big_cluster_landmine` | 8000 | 9 000 000 | 15 000 000 | BlastLarge | 10 | 4 500 000 | `LandmineBigCluster`, holding, 220 |
| `big_laser_cluster_landmine` | 10800 | 7 000 000 | 9 000 000 | BlastLarge | 10 | 2 000 000 | `…Laser`, `cluster_laser_damage=1 000 000`, holding, 220 |

Все минные комбо выбирают точку появления из `RoadManager.getMinePoints()` в радиусе
`upgradeGetMax("range")` от турели (`Turret.as:1659-1680`); BlackHole — в радиусе `combo_hole_range=90`
(`Turret.as:125, 1681-1702`).

### 3.3 BFG/ракеты

| id | recharge | bullet | blast | laser_damage | laser_range | laser_rate | rocket_damage | move_speed |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `bfg` | 9000 | 5 800 000 | 7 500 000 | 4 200 000 | 250 | 180 | — | 60 |
| `tazer_bfg` | 9000 | 5 800 000 | 7 500 000 | 4 200 000 | 250 | 180 | — | 60 |
| `rocket_bfg` | 9000 | 6 500 000 | 7 500 000 | 4 500 000 | 250 | 180 | 2 000 000 | 60 |
| `laser_rocket` | 3000 | 2 000 000 | — | 2 000 000 | 200 | — | — | 100 |
| `tazer_rocket` | 3000 | 2 000 000 | — | 2 000 000 | 200 | — | — | 100 |
| `poison_rocket` | 5000 | 1 000 | 100 | — | — | — | — | 150 |
| `nuke` | 7400 | 9 000 000 | 60 000 000 | — | — | — | — | 150 |

Доп. поля:
- `laser_rocket`: `laserblast_damage=1 000 000`, `laserblast_qty=6`, `laserblast_range=300`
  (`Turret.as:1254-1277`). `laserblast_damage` **не** проходит через `modifyDamage` — баг/особенность.
- `tazer_bfg`: `laser_type=Spark`, `bullet_poison = max(int(weapon_poison_effective), 20)` (`Turret.as:1199-1205`).
- `poison_rocket`: `blast_poison=2` **жёстко в коде**, в data поля нет (`Turret.as:1313`).
- `nuke`: `blast_type=BlastHuge`, звук `BlastLarge`.

### 3.4 Особые

| id | recharge | Параметры |
|---|---:|---|
| `blackhole` | 20000 | `blackhole_radius=120`, `blackhole_duration=3000`, `blackhole_eject=false`; снаряд `BlackHole` |
| `shockwave` | 9000 | `bullet_damage=1 000 000`, `bullet_poison=100`, `blast_damage=1 000 000`, `blast_poison=75`, `blast_type=BlastShockwave`, снаряд `Spark` |
| `napalm` | 6500 | `bullet_damage=2 000 000`, `blast_damage=2 500 000`, `napalm_quantity=16`, `napalm_timing=75` мс, `napalm_jit=30 px`, `blast_type=BlastNapalm` |

### 3.5 Модификаторы урона

Все `bullet_damage`/`blast_damage`/`cluster_damage`/`cluster_laser_damage`/`laser_damage` проходят через
`modifyDamage(x) = clamp((x + modify_damage_added) * modify_damage_mult, ≥0)`, множитель зажимается
снизу в **0.2** (`Turret.as:782-804`). Recharge модами **не** меняется. Исключение — `laserblast_damage`
(см. выше) и `blast_poison` у poison_rocket.

---

## 4. Требования комбо и логика выбора (`comboScan` / `comboChoose`)

### 4.1 Таблица правил (порядок = порядок в AS2)

`TurretCombonly.comboScan`, `TurretCombonly.as:251-386`. Условия проверяются по количеству
`combo_<colour>.length` **подходящих** турелей (см. 4.2). Каждое правило пишет в слот своего цвета,
поэтому **позднее правило перезаписывает раннее для того же цвета**.

| # | Условие | Слот | Комбо | Требуется r/g/b/y | Строка |
|---:|---|---|---|---|---:|
| 1 | b≥2 | Blue | Landmine | 0/0/2/0 | 264 |
| 2 | r≥1, b≥1 | Blue | ClusterBomb | 1/0/1/0 | 269 |
| 3 | g≥1, r≥1 | Red | LaserRocket | 1/1/0/0 | 274 |
| 4 | y≥1, r≥1 | Red | TazerRocket | 1/0/0/1 | 279 |
| 5 | r≥1, b≥2 | Blue | BigLandmine | 1/0/2/0 | 284 |
| 6 | b≥2, y≥1 | Blue | SparkyLandmine | 0/0/2/1 | 289 |
| 7 | r≥2, b≥1 | Blue | BigClusterBomb | 2/0/1/0 | 294 |
| 8 | b≥2, r≥1 | Red | Nuke | 1/0/2/0 | 299 |
| 9 | y≥3, g≥1 | Yellow | BlackHole | 0/1/0/3 | 304 |
| 10 | r≥1, g≥1, b≥1 | Blue | LaserClusterBomb | 1/1/1/0 | 309 |
| 11 | r≥1, y≥1, b≥1 | Yellow | TazerBFG | 1/0/1/1 | 314 |
| 12 | r≥1, g≥1, b≥1 | Green | BFG | 1/1/1/0 | 319 |
| 13 | r≥1, g≥1, b≥1 | Red | PoisonGas | 1/1/1/0 | 324 |
| 14 | r≥1, y≥1, b≥1 | Blue | SparkyClusterBomb | 1/0/1/1 | 329 |
| 15 | y≥2, g≥1, b≥1 | Yellow | Shockwave | 0/1/1/2 | 334 |
| 16 | r≥2, g≥1, b≥1 | Blue | BigLaserClusterBomb | 2/1/1/0 | 339 |
| 17 | r≥2, g≥1, b≥1 | Green | RocketBFG | 2/1/1/0 | 344 |
| 18 | r≥2, y≥1, b≥1 | Red | Napalm | 2/0/1/1 | 349 |
| 19 | r≥2, b≥2 | Blue | BigClusterLandmine | 2/0/2/0 | 354 |
| 20 | r≥2, b≥2, g≥1 | Blue | BigLaserClusterBombLandmine | 2/1/2/0 | 359 |

### 4.2 Кто считается «подходящим»

`comboCountColoursRegardless` (`TurretCombonly.as:257, 1480-1520`):
- турель не кастер,
- `active != false`,
- **`combo_capable == true`** (то есть у неё апгрейд damage прокачан до 100 %),
- `turret_type` ровно `"Red" | "Green" | "Blue" | "Yellow"`.

Радиус: `comboGetInRange` берёт турели с `trigDistanceTo ≤ combo_range`, по умолчанию **70 px**
(`Turret.as:115, 1703-1728`). `combo_never=true` исключает турель.

`comboCountColours` (без `Regardless`) дополнительно требует `comboCanFire()` у союзника — используется
в assist-режиме (обычная турель), а не в Combonly.

### 4.3 Итоговый приоритет (после перезаписи)

| Слот | Победитель (по убыванию приоритета) |
|---|---|
| **Blue** | #20 BigLaserClusterBombLandmine → #19 BigClusterLandmine → #16 BigLaserClusterBomb → #14 SparkyClusterBomb → #10 LaserClusterBomb → #7 BigClusterBomb → #6 SparkyLandmine → #5 BigLandmine → #2 ClusterBomb → #1 Landmine |
| **Red** | #18 Napalm → #13 PoisonGas → #8 Nuke → #4 TazerRocket → #3 LaserRocket |
| **Green** | #17 RocketBFG → #12 BFG |
| **Yellow** | #15 Shockwave → #11 TazerBFG → #9 BlackHole |

То есть одновременно игроку предлагается **не более 4 комбо** (по одному на цвет). Порядок обхода
в AS2 — `for..in` по объекту, то есть **не детерминирован**; для Godot задаём явный порядок
Blue → Green → Red → Yellow.

### 4.4 Выбор, перезарядка, `comboCanFire`

Поток Combonly:
1. `update` каждые 1000 мс: `comboScan()` → `combo_types` (список цветов), `combo_weapons[цвет]`, `combo_needs[цвет]`.
2. `cycle`: `combo_type_count = (combo_type_count+1) % combo_types.length` — переключение раз в 1000 мс.
3. Клик: `onPress` → `combo_mode="fire"`, `combo_take = combo_needs[цвет]` → `comboChoose(цвет)`.
4. `comboChoose` (`TurretCombonly.as:387-461`):
   - заново собирает `comboGetInRange`/`comboCountColoursRegardless`;
   - для каждого цвета сверяет `array.length >= combo_take[цвет]`, иначе откат в `choose`;
   - берёт `arrayPick` нужного количества, ставит `active=false`, `cash_value` переносит кастеру,
     через твин 2 с вызывает `turretSold + removeMyself` (**безвозвратно**);
   - `comboWeaponAttach` (462-520) вешает оружие, через 1.5 с `comboActivate` → `active=true`, тик `frame_space=70`.
5. `turretTryFiring` (167-182): цель в `weapon_range_effective`, `comboCanFire()` → `comboFire(target)`.

`comboCanFire` (`Turret.as:1637-1658`) — **все** условия:
```
active == true
combo_capable == true
now - weapon_fired >= weapon_rate_msec      // обычный rate турели соблюдается
now >= combo_next                            // перезарядка комбо
```
`comboFired` (`Turret.as:1580-1594`): `combo_next = now + combo_recharge`, `combo_fire_count++`, звук `Combo`.
`combo_recharge` выставляется из data **при каждом выстреле** (`this.combo_recharge = data.recharge`, например `Turret.as:808`).

Assist-путь: `comboTake(list)` (`Turret.as:1555-1579`):
```
assist.combo_fired = now
assist.combo_assist_count++
assist.combo_next  = now + CASTER.combo_recharge - 1
attachMovie("SpecialTake") + звук/поворот
```
То есть перезарядка союзников = перезарядка **кастера** (минус 1 мс), сами союзники не гибнут.

### 4.5 Расход союзников: два разных набора

Колонка «scan» — что требует Combonly и что он **пожирает** (это одно и то же множество).
Колонка «assist» — кого `comboFire*` отправляет в перезарядку в assist-режиме (`comboTake`).

| Комбо | scan/пожирает (r/g/b/y) | assist-перезарядка | Строки `Turret.as` |
|---|---|---|---|
| ClusterBomb | 1/0/1/0 | red×1 | 824 |
| SparkyClusterBomb | 1/0/1/1 | red×1, yellow×1 | 849-850 |
| BigClusterBomb | 2/0/1/0 | red×2 | 875 |
| BigSparkyClusterBomb | 2/0/1/1 | red×2, yellow×1 | 901-902 |
| LaserClusterBomb | 1/1/1/0 | green-link + red×1 | 912, 930 |
| BigLaserClusterBomb | 2/1/1/0 | green-link + red×2 | 940, 958 |
| Landmine | 0/0/2/0 | blue×1 | 991 |
| BigLandmine | 1/0/2/0 | red×1, blue×1 | 1024-1025 |
| SparkyLandmine | 0/0/2/1 | red×1, blue×1, yellow×1 | 1060-1062 |
| BigClusterLandmine | 2/0/2/0 | red×2, blue×1 | 1099-1100 |
| BigLaserClusterLandmine | 2/1/2/0 | red×2, blue×1, green×1 | 1138-1140 |
| BFG | 1/1/1/0 | red×1, blue×1 (+linkFire) | 1173-1174, 1151 |
| TazerBFG | 1/0/1/1 | red×1, blue×1 | 1212-1213 |
| RocketBFG | 2/1/1/0 | red×1, blue×1 (+linkFire) | 1247-1248, 1223 |
| LaserRocket | 1/1/0/0 | только green-link (блок `comboTake` пуст) | 1258, 1272-1274 |
| TazerRocket | 1/0/0/1 | yellow×1 через `comboTakePoison` (тратится только poison, не урон) | 1291 |
| PoisonGas | 1/1/1/0 | green×1, blue×1 | 1319-1320 |
| Nuke | 1/0/2/0 | blue×2 | 1343 |
| BlackHole | 0/1/0/3 | yellow×2, green×1 | 1367-1368 |
| Shockwave | 0/1/1/2 | green-link + yellow×1, blue×1 | 1379, 1392-1393 |
| Napalm | 2/0/1/1 | yellow×1, blue×1, red×1 | 1415-1417 |

> Расхождения scan↔fire — это **не ошибка чтения**, а реальная асимметрия AS2 (например, Nuke
> требует `r1+b2`, но в assist-режиме в перезарядку уходят только `blue×2`; green в BFG/Shockwave
> не тратится, а линкуется). В Godot это надо описать явно двумя полями.

---

## 5. Targeter / Link

### 5.1 Link (зелёные лазеры)

Свойства: `link_capable=true`, `link_wanted=true`, `link_offered=true` только у Green
(`TurretGreen.as:23-25`). База `Turret.as:132-140`.

| Параметр | Значение | Источник |
|---|---|---|
| `link_mult` | **1.25** | `Turret.as:134` |
| `link_capable` | true только у Green (в базе false) | `TurretGreen.as:23` |
| Радиус линка | `weapon_range_effective` турели (Green: 100 → до 320 по апгрейдам) | `Turret.as:1839` |
| `link_qty_in_range` | число `link_capable` в радиусе | `Turret.as:1824-1847` |
| `link_offered` | true, если турель может стрелять (`turretCanFire`) | `TurretGreen.as:113-120` |
| `link_wanted` | true, если есть цель | `TurretGreen.as:121-126` |
| `link_fire_count` / `link_assist_count` | счётчики лидера / ассистента | `Turret.as:1920, 1925` |
| `link_last_damage` | урон последнего залпа | `Turret.as:1927, 1948` |
| `link_chain_size` | объявлен, но в `linkFire` не инкрементируется — **не используется** (уточнить) | `Turret.as:140` |

Алгоритм `linkFire(target, damage, lead)` (`Turret.as:1891-1950`):
1. Если `link_qty_in_range == 0` → обычный `turretFire`.
2. `linkOffered(false)` на себе (защита от рекурсии).
3. Собирает всех в радиусе с `link_offered == true`, снимает у них флаг (чтобы не зациклиться).
4. Каждому: доворачивает ствол, рекурсивно `linkFire(this, 0, lead=false)`, умножает результат на `link_mult`,
   прибавляет к суммарному урону.
5. Лидер стреляет **одним** снарядом с суммарным уроном; ассистенты при этом тоже помечаются
   выстрелившими (`turretFire(..., no_sound=true)` внутри рекурсии) и уходят в свой `weapon_rate_msec`.
6. `lead=true` → `link_fire_count++`, иначе `link_assist_count++`.

Следствие: урон лидера = `own + Σ(assist × 1.25)`, причём вложенные цепочки умножаются повторно —
потенциально `1.25^n`. Это надо ограничить (см. риски).

Выбор комбо у Green (`TurretGreen.comboFire`, 180-198):
```
if red >= 2 and blue >= 1  -> comboFireRocketBFG
if red >= 1 and blue >= 1  -> comboFireBFG
else                        -> linkFire(target, weapon_damage_effective, true)
```
Комбо приоритетнее линка. Условия Red/Blue/Yellow-классов **не прочитаны** — TODO (см. §10).

### 5.2 Targeter

| Параметр | Значение | Источник |
|---|---|---|
| `weapon_damage` | 0 (урона нет) | `TurretTargeter.as:41` |
| `weapon_range` | 120, апгрейды 140/170/200/230 (цены 250/350/500/700) | `TurretTargeter.as:42, 52-59` |
| `weapon_rate` | 240 | `TurretTargeter.as:43` |
| `target_type` | `"fast"` | `TurretTargeter.as:32` |
| `target_reacquire` | true | `TurretTargeter.as:33` |
| `weapon_rotate` / idle | 360 / 90 °/с | `TurretTargeter.as:30-31` |
| Стоимость | 1400, unlock 1200 | `ModDefaults.as:314-317` |
| `join_max` | 3 (наследуется) | `Turret.as:149` |

Луч рисуется только при наличии цели; иначе ствол вращается вхолостую (`weapon_rotate_idle`).

---

## 6. Fusion

`turrets/TurretFusion.as`. Самостоятельная турель, cost 12000, unlock 1400 (`ModDefaults.as:287-309`).

| Параметр | Значение | Источник |
|---|---|---|
| `weapon_damage` | 1 000 000 | `TurretFusion.as:50` |
| `weapon_range` | 300 (апгрейды 400/500) | 51, 67-70 |
| `weapon_rate` | 30 (апгрейды 60/90) | 52, 71-74 |
| `frame_space` | **64 мс** (быстрый тик сбора) | 39 |
| `weapon_type` | `Spark` | 54 |
| `fusion_mult_damage` | **1.15** | 42 |
| `fusion_mult_poison` | **1.15** | 43 |
| `store_time` | **6000 мс** — минимальный интервал между выстрелами Fusion | 37 |
| `fusion_qty_in_range` | число `fusion_capable` в радиусе `weapon_range_effective` | 222-245 |
| `fusion_capable` | true у Green и Yellow | `TurretGreen.as:26`, `TurretYellow.as:40` |

### 6.1 Механика

1. `fusionGetInRange` собирает `fusion_capable` турели в радиусе.
2. `update` (95-155): каждый тик выбирает из списка **одну** готовую (`turretCanFire`) и вызывает
   `neighbour.turretFire(this, neighbour.weapon_damage_effective)` — сосед стреляет **в саму Fusion**.
3. Попадание идёт в `attackerHit(damage)` → `store_damage += damage × 1.15`; `attackerPoison` → `store_poison += poison × 1.15` (214-221).
4. `fusionCanFire` = `now - weapon_fired > store_time` (345-349). Иначе — обычная стрельба по цели.
5. `fusionFire` (350-367):
   ```
   dmg  = min(weapon_damage_effective, store_damage)
   shot = dmg + weapon_damage_effective
   poison = min(100, store_poison)
   store_damage -= dmg; store_poison -= poison
   ```
   То есть за выстрел снимается не больше `weapon_damage_effective` (1 000 000 база), а сам выстрел
   всегда содержит базовый урон.
6. Glow (265-344): `units = floor(store_damage / 500 000)`, `k = units % 80`, пульсация ×1.1.
   - `units > 0` → White;
   - `units ≥ 80` → White + Blue;
   - `units ≥ 160` → White + Blue + Red;
   - `units ≥ 240` → все три + звук `FusionMax`.
   Звуки: `FusionLow` → `FusionMed` → `FusionHigh` → `FusionMax`.
7. `onMove` двигает три glow-оверлея; `onSell` удаляет их (83-94, 187-202).

### 6.2 Проблема баланса (зафиксировать)

Сосед стреляет уроном 25 (Green база), Fusion хранит `25×1.15 = 28.75` за попадание, а её собственный
урон — 1 000 000. При базовых числах вклад «кормления» ≈ 0.00003 %. Либо в оригинале Fusion задумана
под поздно-игровые значения (Green с модами до ~35 000+), либо множитель должен быть процентным.
**Решение для Godot — отдельный design-tweak, не копировать слепо** (см. §10).

---

## 7. Freakout (кратко)

Точные формулы активации **не прочитаны** — TODO. Что известно из данных:

| Параметр | Blue | Green | Red | Yellow | Sniper/Railgun/Fusion |
|---|---:|---:|---:|---:|---:|
| `freak_capable` | true | false | false | true | false |
| `freak_length` | 5000 | 5000 | 5000 | 5000 | 5000 |
| `freak_space` | 80000 | 80000 | 80000 | 80000 | 180000 |
| `freak_damage_mult` | 3 | 3 | 3 | 3 | 3 |
| `freak_range_mult` | 0 | 0 | 0 | 0 | 0 |
| `freak_rate_mult` | 4 | 4 | 4 | 4 | 4 |
| `freak_level_damage` | 4 | 4 | 4 | 4 | 3 |
| `freak_level_range` | 0 | 0 | 0 | 0 | 2 |
| `freak_level_rate` | 4 | 4 | 4 | 4 | 2 |

Источник: `ModDefaults.as:66-78, 90-102, 114-126, 138-150, 253-262, 276-285, 299-308`;
`game/data/turrets.json` (per-turret `freakout`).

Связь с комбо: `comboCanFire` freakout **не учитывает** — множители, скорее всего, применяются в
`modifyUpdate`/`modifyStat` и влияют на комбо через `weapon_damage_effective`/`weapon_rate_msec`.
Проверить при чтении `Turret.as` 240-770. Для M3 достаточно: параметры вынести в JSON, механику —
заглушкой (`can_freakout()` возвращает false), пока не прочитан код.

---

## 8. Данные для Godot

### 8.1 Схема `game/data/combos.json` (новый файл)

```json
{
  "version": 1,
  "combos": {
    "big_landmine": {
      "display": "Big Landmine",
      "recharge_ms": 7000,
      "requires": {"red": 1, "green": 0, "blue": 2, "yellow": 0},
      "fire_mode": "consuming",           // consuming | assist | both
      "projectile": "LandmineBig",
      "move_speed": 220,
      "bullet_damage": 9000000,
      "blast": {"type": "BlastLarge", "damage": 15000000, "poison": 0},
      "cluster": null,
      "laser": null,
      "extra": {"target": "mine_point", "search_radius": "weapon_range"}
    }
  },
  "scan_rules": [
    {"order": 1,  "slot": "Blue",   "combo": "landmine",                       "requires": {"blue": 2}},
    {"order": 2,  "slot": "Blue",   "combo": "clusterbomb",                    "requires": {"red": 1, "blue": 1}},
    {"order": 20, "slot": "Blue",   "combo": "big_laser_cluster_landmine",     "requires": {"red": 2, "blue": 2, "green": 1}}
  ]
}
```

`scan_rules` обязателен: он кодирует **порядок и перезапись** из §4.1. Без него поведение не воспроизвести.

### 8.2 Что добавить в `game/data/turrets.json`

| Поле | Где | Зачем |
|---|---|---|
| `combo_range` | per-turret (70) | радиус скана Combonly |
| `combo_scan_interval_ms` | Combonly (1000) | период пересканирования/цикла |
| `join_snap_px` | global (17) | порог снапа Join-курсора |
| `join_search_box_px` | global (30) | бокс поиска цели join |
| `join_max` | per-turret (3) | лимит группы |
| `link_mult` | global (1.25) | множитель линка |
| `link_capable` | per-turret (Green) | участие в линке |
| `fusion_capable` | per-turret (Green, Yellow) | «кормит» Fusion |
| `fusion_mult_damage` / `fusion_mult_poison` | global (1.15) | накопление |
| `store_time_ms` | Fusion (6000) | пауза между выстрелами |
| `consume_on_combo` | Combonly (true) | пожирание (вкл/выкл для sandbox) |
| `combo_capable_requires_damage_pct` | global (100) | гейт `comboActivate` |
| `freak_*` | уже есть | ок |
| `turret_resale` | global | возврат при продаже (значение **уточнить**, в прочитанных файлах не найдено) |

### 8.3 Чего не хватает в текущей экстракции

1. **Таблица `scan_rules`** (20 правил с порядком и перезаписью) — в JSON отсутствует полностью.
2. В `combo_defaults` нет `requires` (сколько и каких цветов).
3. Нет `projectile`/`blast_type`/`cluster_type`/`laser_type`/`bullet_poison`/`sound` — они зашиты в `comboFire*`.
4. Нет флага «пожирает / assist» и разных наборов `scan` vs `comboTake`.
5. Нет `combo_range` (70) в per-turret секции Combonly (только в `base_class_defaults`).
6. Нет интервала скана 1000 мс и длительности твинов 1.5 с / 2 с.
7. Нет геометрии Join (17 / 30 px).
8. `link_chain_size` есть, но семантика не определена.
9. Нет поведения Fusion «сосед стреляет в Fusion» (только числа).
10. Нет `turret_resale`.
11. Нет mine-точек: только `RoadManager.getMinePoints()` (шаг 4 px), файла `GameManagerMapping` в
    проекте **нет** (glob пустой) — уточнить, откуда брать точки дороги в Godot.
12. `poison_rocket.blast_poison=2` зашит в коде, в данных отсутствует.

### 8.4 Предлагаемый API Godot

```gdscript
# --- данные ---
class_name ComboDef extends Resource
@export var id: String
@export var display_name: String
@export var recharge_ms: int = 5000
@export var requires: Dictionary = {"red": 0, "green": 0, "blue": 0, "yellow": 0}
@export var fire_mode: String = "consuming"      # consuming | assist | both
@export var projectile: String
@export var bullet_damage: float
@export var blast_type: String
@export var blast_damage: float
@export var cluster: Dictionary = {}              # qty/damage/holding/type
@export var laser: Dictionary = {}                # damage/range/rate
@export var move_speed: float
@export var extra: Dictionary = {}

class_name ComboRule extends Resource
@export var order: int
@export var slot: String                          # Blue/Green/Red/Yellow
@export var combo_id: String
@export var requires: Dictionary

# --- турель ---
signal combo_fired(combo_id: String)
signal combo_available_changed(offers: Array)
signal join_changed(group: Array)

@export var combo_capable: bool = false
@export var combo_never: bool = false
@export var combo_range: float = 70.0
@export var combo_recharge_ms: int = 5000
var combo_next: int = 0
var combo_in_range: Array[Turret] = []

func combo_activate() -> bool                     # upgrade damage == 100
func combo_can_fire() -> bool
func combo_count_colours(regardless := false) -> Dictionary   # {red:[],green:[],blue:[],yellow:[]}
func combo_scan() -> Array[ComboOffer]            # детерминированный порядок Blue→Green→Red→Yellow
func combo_choose(offer: ComboOffer) -> bool      # пожирание + трансформ
func combo_fire(target: Node2D) -> void
func combo_take(assists: Array[Turret]) -> void   # только cooldown
func combo_pick(count: int, list: Array) -> Array # аналог arrayPick

# --- link ---
func link_get_in_range() -> void
func link_fire(target: Node2D, damage: float, lead: bool) -> float
func link_offer(state: bool) -> void
func link_want(state: bool) -> void

# --- fusion ---
func fusion_get_in_range() -> void
func fusion_absorb(damage: float, poison: float) -> void
func fusion_can_fire() -> bool
func fusion_fire(target: Node2D) -> void

# --- join ---
func join_from() -> void
func join_to(turret: Turret) -> bool
func join_unjoin(turret: Turret) -> void
func join_show() -> void
func join_hide() -> void

# --- мир ---
# GameWorld
func get_mine_points() -> Array[Vector2]
func nearest_mine_point(from: Vector2, max_range: float) -> Vector2
func spawn_projectile(kind: String, opts: Dictionary) -> Node2D
func turret_sold(turret: Turret) -> void          # notify_gone + лимит
func weapon_combo_fired() -> void                 # метрика/кэш

# --- менеджер ---
# ComboRegistry (autoload)
func scan(turrets: Array[Turret], origin: Turret) -> Array[ComboOffer]
func apply_mods(combo: ComboDef) -> ComboDef      # аналог Combos.data()
```

Требования к реализации:
- `scan` детерминирован: сначала все Blue-правила по возрастанию `order`, затем Green, Red, Yellow;
  в каждом слоте побеждает последнее сработавшее правило.
- Все расчёты урона — через `ModifyStats.damage(x)`, чтобы exchange-моды работали так же, как в AS2.
- `combo_in_range` обновлять **событийно** (`notify_new`/`notify_gone` при постройке/продаже/перемещении),
  но дополнительно раз в 250 мс сверять дистанции (в AS2 есть только событийное обновление → устаревание).

---

## 9. План реализации M3

| Шаг | Объём (≤1 день) | Результат | Проверка |
|---|---|---|---|
| **M3.1** | Схема `combos.json` + `ComboDef`/`ComboRule` + загрузчик + `scan` | Данные и чистая функция выбора комбо | Юнит-тест: 20 правил, приоритеты, таблица кейсов §9.1 |
| **M3.2** | Combonly: скан, цикл, клик, пожирание, трансформ, повтор | Полный цикл Combonly с заглушкой снаряда | Кейсы A-D; счётчик турелей уменьшается на N |
| **M3.3** | Проектайлы комбо: cluster/landmine/bfg/nuke/blackhole/napalm/shockwave | Реальный урон по площади | Кейс A: 3 blue + 1 red → BigLandmine 9M+15M |
| **M3.4** | Join: Targeter, joiner-курсор, линии, FIFO | Фокус-огонь до 3 турелей | Кейс Join J1-J3 |
| **M3.5** | Link: цепочка, 1.25, защита от рекурсии, счётчики | Зелёные линкуются | Кейс L1: 25 + 2×31.25 = 87.5 |
| **M3.6** | Fusion: сбор, 1.15, store_time, glow-пороги | Работает поглощение | Кейс F1 + решение по балансу |
| **M3.7** | Assist-комбо у Green (+ каркас для остальных), freakout-заглушка, edge-cases | Паритет по Green | Кейс G1: 2 red + 1 blue у Green → RocketBFG |

Порядок обязателен: M3.1 → M3.2 (данные и выбор — самое рискованное). Join/Link/Fusion независимы
и могут идти параллельно после M3.2.

### 9.1 Тест-кейсы с числами

Предпосылка всех кейсов: союзники имеют `combo_capable=true` (damage-апгрейд 100 %), находятся в
`combo_range=70` от Combonly, апгрейдов модов нет (`modify*=1`).

**A. 3 Blue + 1 Red.**
- Blue-слот: срабатывают #1 (b2), #2 (r1b1), #5 (r1b2) → побеждает #5 **BigLandmine** (r1,b2).
- Red-слот: #8 (b2r1) → **Nuke** (r1,b2).
- Итого 2 предложения, оба требуют **2 blue + 1 red** (третий синий остаётся в живых).
- BigLandmine: `recharge=7000`, `bullet=9 000 000`, `blast=15 000 000` (BlastLarge), снаряд летит 220 px/с в mine-точку.
- Nuke: `recharge=7400`, `bullet=9 000 000`, `blast=60 000 000` (BlastHuge), `move_speed=150`.
- Проверка: после выбора Nuke турелей стало −3 (2 blue + 1 red), кастер через 1.5 с стреляет Nuke.

**B. 1 Red + 1 Green + 1 Blue.**
- Blue #10 **LaserClusterBomb** (r1,g1,b1), Green #12 **BFG**, Red #13 **PoisonGas**. Три варианта.
- LaserClusterBomb: `recharge=10000`, bullet 2M, 5 кластеров ×2M + laser 700k, blast 4M (BlastMedium).
- BFG: `recharge=9000`, bullet 5.8M, blast 7.5M (BlastBFG), laser 4.2M / 250 px / 180 rpm, move 60.
- PoisonGas: `recharge=5000`, bullet 1000, blast 100, move 150, `blast_poison=2`.
- Проверка: выбор BFG пожирает ровно r1+g1+b1; кастер получает `Cannon/Laser/...` по цвету слота (Green → Laser).

**C. 2 Red + 1 Green + 1 Blue.**
- Blue #16 **BigLaserClusterBomb** (r2,g1,b1), Green #17 **RocketBFG** (перекрыл BFG), Red #13 **PoisonGas** (r1,g1,b1, т.к. #18 требует yellow).
- RocketBFG: bullet 6.5M, blast 7.5M, laser 4.5M, rocket 2M, move 60.
- Проверка: Green-слот = RocketBFG, не BFG (ключевой тест перезаписи).

**D. 3 Yellow + 1 Green.**
- Yellow #9 **BlackHole** (y3,g1). Единственное предложение.
- `recharge=20000`, radius 120, duration 3000, точка в радиусе 90 от турели.
- Проверка: нет предложений в Blue/Green/Red.

**E. 2 Yellow + 1 Green + 1 Blue.**
- Yellow #15 **Shockwave** (y2,g1,b1) перекрывает #9 (y3 не хватает). Единственное.
- Урон: bullet 1M + poison 100, blast 1M + poison 75, `recharge=9000`.

**F. 2 Red + 2 Blue + 1 Green.**
- Blue #20 **BigLaserClusterBombLandmine** (r2,b2,g1), Green #17 RocketBFG, Red #13 PoisonGas.
- BigLaserClusterBombLandmine: bullet 7M, blast 9M, 10 кластеров ×2M, cluster_laser 1M, holding, move 220, recharge 10800.
- Проверка: слот Blue = #20, а не #19 (нужен g1).

**J. Join.**
- J1: Targeter + 3 турели → 4-я вытесняет первую (`shift`), в группе всегда 3.
- J2: курсор в 20 px от турели → join невозможен (`>17`); в 10 px → снап и join.
- J3: модификатор (`join_possible=false`) → `CannotJoin`, клик ничего не делает.

**L. Link.**
- L1: Green-лидер (25 урона) + 2 Green в радиусе, оба `link_offered` → выстрел `25 + 2×(25×1.25) = 87.5`.
- L2: один из соседей на перезарядке → `25 + 31.25 = 56.25`.
- L3: соседей нет → обычные 25.
- L4 (анти-рекурсия): A↔B готовы одновременно → флаг `link_offered=false` не даёт бесконечной цепочке.

**F. Fusion.**
- F1: 1 Green (rate 60 → 1000 мс, урон 25) кормит Fusion. За 6000 мс ~6 попаданий × 28.75 = 172.5 в стоке.
  Выстрел Fusion = `1 000 000 + min(1 000 000, 172.5) = 1 000 172.5`. Демонстрирует проблему §6.2.
- F2: 4 Green в радиусе → один выстрел соседа за тик 64 мс, т.е. до ~15 попаданий/с.
- F3: glow — 0 в стоке → все оверлеи скрыты; `store=40 000 000` → `units=80` → White+Blue; `≥120 000 000` → все три.

**G. Assist-комбо (Green).**
- G1: Green с `combo_capable`, рядом 2 Red + 1 Blue → `comboFireRocketBFG`; Red и Blue уходят в
  `combo_next = now + 9000 − 1`, но остаются на карте.
- G2: рядом 1 Red + 1 Blue → BFG.
- G3: только Red → комбо нет, обычный `linkFire`.

---

## 10. Крайние случаи

| Ситуация | Поведение AS2 | Что делать в Godot |
|---|---|---|
| Продажа турели из группы Join | `turretSold` → `notifyGone` → `Targeter.onTurretGone` → `joinUnjoin`; линии перерисовываются | То же, событийно |
| Продажа самого Targeter | `onSell` → `joinHide`, луч удаляется; `join_to` исчезает с объектом | Очищать группу и линии |
| Продажа союзника во время скана Combonly | `comboChoose` пересобирает списки и проверяет количество; при нехватке — откат в `choose` | Пересканировать перед подтверждением (атомарная транзакция) |
| Апгрейд во время Join | `Targeter.onUpgrade` пуст; радиус меняется только у Targeter, группа не пересобирается | Пересчитывать только радиус/луч |
| Выход из радиуса комбо | `combo_in_range` обновляется лишь по `notifyNew/Gone`; при перемещении — `notifyMove` всем | События + периодическая сверка 250 мс |
| Пауза | `turretJoin`/`onPress` блокируются `game_paused`; таймеры `update` продолжают идти, `GameClock` замирает | Останавливать `combo_next`/таймеры через pause-aware clock |
| Лимит турелей | `turret_limit` из `GameStatus.game_challenge.turretlimit` (`GameManager.as:288`, `BuildShape.as:182-184`); пожирание вызывает `turretSold` → `turret_counter--`, слот освобождается | Разрешить комбо обходить лимит (как в оригинале), но логировать |
| Exchange-моды | `modifyStat`: `mult = max(mult, 0.2)`; damage ×(−0.4) режет урон комбо; range-моды сужают link/fusion радиус; recharge не трогают | Применять `ModifyStats` ко всем полям урона, радиусы брать из `weapon_range_effective` |
| `combo_never=true` | Sniper/Railgun/Fusion/Combonly/Targeter не участвуют в комбо | Флаг в JSON, фильтр в скане |
| Повторный клик по Combonly в `fire` | Комбо уже выбрано, повторного пожирания нет (`combo_silent=true`) | Идемпотентность |
| Нет mine-точек в радиусе | `comboPickOne([])` вернёт пусто → `_loc5_` undefined; в AS2 это потенциальный краш/холостой выстрел | Явно: не стрелять, показать «нет цели» |
| Сейв/лоад | `join_to` не сохраняется, группа рвётся | Сохранять `join_to` по стабильным id |
| Смерть/снос турели во время 2-секундного твина пожирания | `onComplete` вызывает `turretSold`/`removeMyself` повторно | Идемпотентный `despawn(turret)` |

---

## 11. Открытые вопросы и неточности AS2

1. **Где вызывается `comboActivate`** у обычных турелей (кроме Combonly). В прочитанном коде — только
   определение; предположительно в `upgradeDamage` при 100 %. Уточнить.
2. **Условия комбо у Red/Blue/Yellow-классов** (`comboFire` в `TurretRed/Blue/Yellow.as`) не прочитаны.
   Для Green — есть (`TurretGreen.as:180-198`). Нужны для паритета assist-режима.
3. **Freakout**: формулы активации/длительности/взаимодействия с `modifyUpdate` — TODO.
4. **`turret_resale`**: значение не найдено (в `TurretManager.as:354` используется, объявление не читали).
5. **`link_chain_size`**: объявлен, но не инкрементируется — мёртвое поле?
6. **`laserblast_damage`** не проходит `modifyDamage` — баг или задумка?
7. **`poison_rocket.blast_poison=2`** зашит в коде, поля в данных нет.
8. **Fusion-баланс**: 25 урона соседа против 1 000 000 собственного — механика почти не влияет.
9. **Порядок `combo_types`** в AS2 — `for..in` (недетерминирован). В Godot нужен явный.
10. **`GameManagerMapping`** — файла нет; mine-точки только в `RoadManager.as:113-207` (шаг 4 px).
11. **`shield`/`combo_silent`** в `comboFire*`: блоки `if(opts.combo_silent != true)` местами пустые
    (LaserRocket, TazerRocket) — осознанно или недоделка?
12. **Стоимость/возврат при пожирании**: `cash_value` переносится кастеру, но формула `cash_value`
    при постройке не прочитана (уточнить, равен ли она `turret_cost`).

---

## 12. Резюме

- **Join** — ручная привязка до 3 турелей к Targeter (снап 17 px, бокс 30 px, FIFO); даёт общую цель
  и стрельбу за пределами своего радиуса. Не связан с цветом.
- **Combonly** — «конструктор комбо»: 20 упорядоченных правил, максимум 4 предложения (по цвету),
  пожирание союзников (они должны быть `combo_capable`), трансформ в постоянную комбо-пушку.
- **Assist-комбо** — та же таблица чисел, но союзники только уходят в перезарядку.
- **Link** — цепочка Green с множителем 1.25, урон суммируется в один снаряд.
- **Fusion** — отдельная турель, собирает выстрелы Green/Yellow ×1.15 и раз в 6 с бьёт накопленным.
- Все числа — из `Combos.as` / `mods.json`; ключевой риск переноса — потеря порядка правил `comboScan`.

## 13. Пять главных рисков реализации

1. **Порядок и перезапись правил `comboScan`.** Если хранить требования как «набор», а не как
   упорядоченный список со слотами, комбо будут выбираться неверно (пример: 2 red + 1 blue даёт
   BigClusterBomb, а 2 red + 1 green + 1 blue — уже BigLaserClusterBomb). Митигация: `scan_rules` с `order`.
2. **Два разных «расхода» союзников.** Пожирание (Combonly, безвозвратно, с переносом `cash_value` и
   уменьшением `turret_counter`) vs перезарядка (assist, `combo_next = now + recharge − 1`). Смешение
   ломает экономику. Митигация: разные методы (`combo_choose` / `combo_take`) и явный `fire_mode`.
3. **Масштаб чисел.** AS2-урон 1e6…6e7 при HP крипов 10 и множителе 1.125/волна. Прямой перенос даст
   «ваншот всего»; нужен единый коэффициент масштабирования и пересчёт `attacker_energy`.
4. **Событийное обновление радиусов.** `combo_in_range`, `link_in_range`, `fusion_in_range`
   пересобираются только по `notify*`; при паузе/перемещении/сейв-лоаде возможны устаревшие списки и
   стрельба «по памяти». Митигация: событийно + периодическая сверка, очистка на pause/save.
5. **Fusion-механика в текущих числах почти мертва** (вклад соседей ~0.00003 % от базового урона).
   Слепой перенос создаст бесполезную турель за 12 000. Митигация: дизайн-решение до M3.6 —
   либо процент от урона соседей, либо соизмеримые значения, либо множитель 1.15 применять к
   накопленному за длительное окно.

Плюс сопутствующие: недетерминированный порядок цикла Combonly, отсутствие `link_chain_size`,
сейв `join_to`, и `laserblast_damage` вне модификаторов — учесть при код-ревью M3.
