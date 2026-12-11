# Onslaught 2 — игровая спецификация (реверс AS2)

Документ описывает игровую логику оригинального Flash-ролика
`Onslaught2.1_playr.swf` (Flash 8 / ActionScript 2, 720×535, 31 fps) по
декомпилированному исходнику в `reference/as2/`. Все числа взяты из кода, а не
из визуальных наблюдений. Машиночитаемые данные лежат в `reference/data/*.json`
и генерируются скриптом `tools/extract_data.py`.

## 0. Данные и соответствие исходникам

| JSON | Содержимое | Основные исходники |
|---|---|---|
| `turrets.json` | 18 классов турелей (база + 17 наследников), статы, массивы апгрейдов, freakout, флаги | `__Packages/turrets/*.as`, `GameManager.as` |
| `enemies.json` | 9 визуальных типов атакующих, HP/скорость/награда, таблицы сложности, генерация волн | `Attacker0..8.as`, `AttackerEngine.as`, `AttackerManager.as`, `WaveManager.as` |
| `maps.json` | 12 карт + туториал, база, waypoint-ы, правило mine_points | `RoadManager.as#layoutBuild/roadBuild` |
| `challenges.json` | 15 пресетов (включая debug `Test`), каталог опций, кодирование | `GameSelectChallenge.as`, `GameManager.as` |
| `mods.json` | библиотека модов: items, assets, defaults, combo defaults | `mods/ModDefaults.as`, `mods/ModManager.as`, `Combos.as` |
| `constants.json` | GameStatus/GameManager/PrefData/GameSettings, клавиши, разблокировки | `GameStatus.as`, `GameManager.as`, `PrefData.as`, `KeyboardManager.as` |
| `sounds.json` | 52 звуковых id, классы звуков, где вызываются | `SoundPlayer.as` |
| `strings.json` | режимы таргетинга, описания турелей, UI-подписи, сообщения | `WeaponReviews.as`, `turretinfo/*.as`, `GameSelectMode.as`, `GameManager.as` |

`undefined` в AS2 сериализуется в JSON как `null`. Числовые массивы апгрейдов
индексируются с 0; «уровень» турели тоже начинается с 0.

## 1. Архитектура и tick-модель

Игра — набор MovieClip-менеджеров, создаваемых `GameManager.resetGame()`:

- `GameClock` — единственные «игровые часы» (`GameClock.timeNow()`).
- `RoadManager` — карта, waypoint-ы, база, mine_points.
- `CashManager` — деньги, `total_spent`.
- `TurretManager` — постройка/продажа/выбор/join/upgrade турелей.
- `AttackerManager` + `WaveManager` — волны и враги.
- `BulletManager` — все снаряды/снаряды-эффекты.
- `TurretInfo` + подпанели — UI, сообщения, статы.
- `KeyboardManager`, `OverlayManager`, `SmokeManager`.

`GameClock` обновляется каждый кадр (`onEnterFrame`):

```
time_now    += real_delta_ms * (GameStatus.game_speed / 100)   // если не paused/over
time_eternal += real_delta_ms                                   // всегда
```

Тайминги игровых подсистем (`setInterval`), мс:

| Подсистема | Интервал |
|---|---|
| `GameClock` | каждый кадр (`onEnterFrame`, `frame_space=32` не используется для интервала) |
| `AttackerManager.update` | 200 |
| `WaveManager.update` | 200 |
| `AttackerEngine` (движение, effect-based) | 64 (эффекты) |
| `Turret` (база) | 70 (`TurretFusion` — 64; `TurretCombonly` в режиме выбора — 1000, в fire — 70) |
| `TurretManager` | 66 |
| `BulletManager` | 1000 (только очистка мёртвых) |
| `ShellEngine` | 32 |
| `RocketEngine` | 32 (+ случайные 0..10) |
| `LandmineEngine` | 150 |
| `LaserEngine` (луч живёт) | 350 мс (`RailLaser` 125 мс) |
| `SparkEngine`/`RailLaser.railHurt` | 32 |
| `gameWinCheck` | 1000 |
| `TurretInfo` обновление | 200, `TurretInfoGame` — 1000 |

Все скорости в игре — «пиксели в секунду» либо «выстрелы в минуту». Перевод
темпа стрельбы:

```
weapon_rate_msec = 1000 / (weapon_rate_effective / 60) = 60000 / rate
```

## 2. Игровое поле и карта

- Игровая область: `720 × 480`; экран/сцена: `720 × 535`
  (`GameStatus.game_area_x/y`, `game_screen_x/y`).
- Координаты карт заданы в этой же системе; `RoadManager` рисует дорогу
  (`line_width = 28`, цвет `11700315`, alpha 100).
- База игрока — `map_bases.<id>`; враги идут по `waypoint_list[1..N]` и при
  выходе за последний waypoint наносят урон базе.
- `waypoint_total` по умолчанию 12, но для каждой карты пересчитывается по
  длине массива.
- `mine_points` (точки для landmine/blackhole) строятся в `roadBuild()`, а не в
  `layoutBuild()`: для каждого сегмента `WaypointN → WaypointN+1`
  `step = floor(length / 4)`; для `i=1..step` пушится
  `{x: round(x0 + i/step*dx), y: round(y0 + i/step*dy), waypoint: N+1}`.
  То есть точки идут каждые ~4 px, концы сегментов не дублируются.

Карты (`maps.json`):

| id | name | waypoint-ов |
|---|---|---|
| map1 | Classic | 13 |
| map2 | Incoming | 12 |
| map3 | Ells | 12 |
| map4 | Looping | 31 |
| map5 | Sinus | 15 |
| map6 | Puzzle | 14 |
| map7 | Squarely | 16 |
| map8 | Inspired | 16 |
| map9 | Lyne | 2 |
| map10 | Penta | 18 |
| map11 | Bad Pipe | 37 |
| map12 | Miss Direction | 34 |
| tutorial | Quick Tutorial | 4 |

Алиас `standard` указывает на `map1`.

## 3. Турели

### 3.1 Базовые правила (`turrets/Turret.as`)

- `frame_space = 70`; `weapon_rotate = 270`°/с; `target_type = "near"`.
- Базовый урон/дальность/темп у базового класса 0; наследники задают значения.
- `display_name` дополняется номером: `display_name + turret_num`.
- `weapon_must_face = true` — нельзя стрелять, пока ствол не довернулся;
  у Red/Yellow `false`.
- `target_reacquire` — после выстрела сбрасывать цель (Yellow/Targeter).
- `turret_resale = 0.7`; `cash_value` — сумма вложений (стартовая цена + все
  апгрейды); продажа даёт `ceil(cash_value * 0.7)`.

### 3.2 Эффективные статы

Эффективные значения считаются так:

```
stat_effective = max(0, (stat_base + modify_stat_added) * max(0.2, modify_stat_mult))
```

Для damage/range/rate/poison отдельно. Модификаторы складываются в
`modify_*_added` и `modify_*_mult`; `mult` по умолчанию 1.

### 3.3 Список турелей (18 классов)

`cost` — цена из `GameManager.turrets_cost` (именно её использует магазин).
`class_cost` — `static var turret_cost` в классе; у `DamageUpBig` они
расходятся (8500 против 85000, см. §12). `Generic` — базовый `Turret`,
`Modify` — базовый класс модификаторов; они не строятся.

| id | display | cost | dmg | range | rate | weapon_type | Особенности |
|---|---|---:|---:|---:|---:|---|---|
| Blue | Cannon | 10 | 15 | 130 | 100 | Bullet | freakout; combo-capable при 100% damage |
| Green | Laser | 15 | 25 | 100 | 60 | LaserBeam | link/fusion; цепные лазеры |
| Red | Rocket | 20 | 50 | 200 | 50 | Rocket | holding pattern; combo |
| Yellow | Tazer | 50 | 50 | 70 | 60 | Spark | poison, charge, freakout, fusion |
| Sniper | Sniper | 12000 | 3 000 000 | 300 | 30 | BulletSniper | modify_possible=false, combo_never |
| Railgun | Railgun | 12000 | 4 000 000 | 300 | 30 | RailLaser | combo_never, пробивающий луч |
| Fusion | Fusion | 12000 | 1 000 000 | 300 | 30 | Spark | собирает урон/яд в радиусе |
| Combonly | Combonly | 5000 | 0 | 300 | 250 | — | строит комбо из турелей в радиусе |
| Targeter | Targeter | 1400 | 0 | 120 | 240 | — | join до 3 турелей, вызывает их огонь |
| RangeUp | Ranger | 2000 | — | 80 | — | — | +100 range |
| DamageUp | Boom | 5000 | — | 80 | — | — | +0.4 damage mult |
| RateUp | Speed | 3000 | — | 80 | — | — | +1.2 rate mult |
| RangeUpExchange | RangerEx | 1000 | — | 80 | — | — | +100 range, −0.25 rate mult |
| RateUpExchange | SpeedEx | 1200 | — | 80 | — | — | +0.6 rate, −0.4 dmg, −0.1 range |
| DamageUpBig | BigBang | 8500 | — | 80 | — | — | +1.0 damage mult |
| DamageUpBigExchange | BigBangEx | 3500 | — | 80 | — | — | +1.0 dmg, −0.3 range, −0.3 rate |
| Generic | Generic | — | 0 | 0 | 0 | Bullet | базовый класс |
| Modify | Modify | — | — | 80 | — | — | базовый модификатор |

Точные массивы апгрейдов (cost/amount) — в `turrets.json`. Пример Blue:
`upgrade_damage_cost = [20,50,100,250,600,1000,1100,1200,1500]`,
`upgrade_damage_amount = [30,60,150,400,1200,3100,8500,19400,46000]`,
`upgrade_range_*` — 5 уровней, `upgrade_rate_*` — 7 уровней.
Цепочки снарядов: Blue `Bullet, Bullet, Bullet2..Bullet9`;
Red `Rocket, Rocket, Rocket2..Rocket9`; у остальных один тип.
Все модификаторы наследуют от `TurretModify` единственный
`upgrade_range = {cost:[1500], amount:[130]}`. У `Combonly`/`Targeter`
`weapon_type` равен `undefined` (в JSON `null`).

### 3.4 Апгрейды

```
amount = upgrade_<kind>_amount[level]
cost   = upgrade_<kind>_cost[level]
если amount == undefined -> максимум
при покупке: stat = amount; level++; cash_value += cost
процент = floor(level / len(amount) * 100)
```

Апгрейд задаёт **абсолютное** новое значение (не прибавку). Купить «max» —
цикл покупок, пока есть деньги. Апгрейды доступны только если не
`game_over`/`game_paused`.

### 3.5 Таргетинг

Режимы (`target_modes`): `near` Nearest, `far` Furthest, `weak` Weakest,
`strong` Strongest, `slow` Slowest, `fast` Fastest, `old` Oldest,
`young` Youngest.

Алгоритм `targetAvailableOrAcquire`:

1. Если текущая цель существует и в радиусе — оставить её.
2. Иначе `targetAcquire`: берутся враги в квадрате `±range`, затем
   фильтр по реальному расстоянию `< range`, затем выбор по режиму
   (`energy`, `move_speed`, `age`, квадрат расстояния).
3. `target_box_static = true` у турелей: квадрат кэшируется до движения/апгрейда.
4. Направленный режим (`D`): доступен не всем; спреды
   `wide=50°`, `medium=30°`, `narrow=15°`; при `TA_MODE_ENGAGED` цель должна
   быть в секторе.

### 3.6 Freakout

- Активируется, когда `upgrade_damage_level >= freak_level_damage` и
  `upgrade_range_level >= freak_level_range` и
  `upgrade_rate_level >= freak_level_rate`.
- Первый запуск не раньше `now + 60000` мс после активации.
- Следующий запуск:
  `now + freak_space/2 + random(0..freak_space/2) - upgrade_rate_level*freak_rate_mult*1000`.
- Предупреждение 3000 мс, затем на `freak_length` (5000 мс) применяются
  `modifyGain("damage_mult", freak_damage_mult)`,
  `range_mult`, `rate_mult`. Это **прибавки к множителю**: при базовом
  множителе 1 и `freak_damage_mult=3` итог ×4, при `freak_rate_mult=4` — ×5.
- Купить немедленный freakout: `floor(остаток_сек) * 250$`
  (`GameStatus.freak_now_cost_sec`).

## 4. Снаряды, урон и blast-эффекты

- `Projectile` — база: `bullet_damage`, `blast`, `cluster`, `laser_*`,
  `rocket_*`, `napalm_*`, `offscreen_*`, `holding_*`.
- `ShellEngine`: скорость 900 px/s, `impact_range = 3`, прямой удар
  `attackerHit(bullet_damage, turret)`.
- `RocketEngine`: скорость 250 px/s (по умолчанию), поворот 270°/с,
  `impact_range = 8`, может входить в holding pattern; при попадании вызывает
  `projectileBlast()` и `projectileCluster()`, затем прямой урон.
- `LaserEngine`: мгновенный луч, живёт 350 мс, наносит `bullet_damage`
  цели. Толщина/цвет зависят от урона (таблица в `LaserEngine.laserGetType`).
- `SparkEngine`: попадание наносит `attackerPoison(bullet_poison, true)` и
  `attackerHit(bullet_damage)`.
- `LandmineEngine`: летит к `mine_location` 1000 мс, затем «заряжена»;
  каждые 150 мс ищет цель в радиусе 20 и при обнаружении делает blast+cluster.
- `BlastEngine`: типы `tiny/small/medium/large/huge/poison/bfg` с
  `time/size/decay` (см. код); урон всем в радиусе `blast_size/2`,
  дополнительно `attackerPoison(weapon_poison)`.
- `ClusterBlastEngine`: выпускает `cluster_qty` ракет по кругу радиусом 30 px
  с шагом 360/qty.
- `RailLaser`: луч 125 мс, тик урона каждые 32 мс, пробивает всех на линии.
- `BlackHole`: притягивает, обнуляет `cash_bounty`, удаляет без killing-credit.
- `AttackerHit`: `energy -= damage`; при `<=0` — смерть, награда, звук;
  иначе `energy_pct = ceil(energy/energy_start*100)`.
- Poison: `move_speed /= poison` (или `-= poison` при `minus=true`),
  минимум 5; восстановление +2 px/s раз в секунду до `move_speed_init`.

## 5. Комбо, Fusion, Join, Combonly

### 5.1 Комбо

- Турель становится `combo_capable`, когда damage-апгрейд достиг 100%
  (`upgradeAsPercent("damage") == 100`).
- `combo_in_range` — другие `combo_capable` турели в радиусе `combo_range = 70`.
- Комбо-выстрел выбирается по набору цветов соседей (`Red/Green/Blue/Yellow`);
  логика выбора — в `Turret* .comboFire()`. Например:
  - Red: 2 Blue → Nuke; 1 Red+1 Yellow+1 Blue → Napalm; 1 Blue+1 Green →
    PoisonGas; 1 Yellow → TazerRocket; 1 Green → LaserRocket.
  - Green: 2 Red+1 Blue → RocketBFG; 1 Red+1 Blue → BFG.
  - Yellow: 2 Yellow+1 Green → BlackHole; 1 Yellow+1 Blue+1 Green →
    Shockwave; 1 Red+1 Blue → TazerBFG.
  - Blue: 2 Red+1 Green+1 Blue → BigLaserClusterLandmine и т.д.
- Параметры комбо (`recharge`, `bullet_damage`, `blast_damage`,
  `cluster_qty`, `cluster_damage`, `laser_*`, `rocket_*`, `napalm_*`,
  `blackhole_*`) — в `mods.json#combo_defaults` (источник `Combos.as`).
- Участники комбо получают `combo_next = now + combo_recharge - 1` и
  временно не могут использоваться снова.

### 5.2 Fusion

- `Fusion` каждые ~64 мс выбирает `fusion_capable` турели (Green/Yellow) в
  радиусе своей эффективной дальности и заставляет их стрелять **в себя**
  (`turretFire(this, damage)`), те наносят ему `attackerHit/attackerPoison`.
- `TurretFusion.attackerHit` накапливает `store_damage += damage * 1.15`;
  `attackerPoison` — `store_poison += poison * 1.15`.
- Своя стрельба (`store_time = 6000` мс кулдаун):
  `shot = min(weapon_damage_effective, store_damage) + weapon_damage_effective`,
  poison = `min(100, store_poison)`, затем вычитает потраченное.
- Свечение/звук зависят от `store_damage / 500000` (Low/Med/High/Max).

### 5.3 Join (Targeter)

- `Targeter` может «приджойнить» до `join_max = 3` турелей; `J` — начать join.
- `Targeter.update` при наводке вызывает `turretTryFiring(цель)` у
  присоединённых турелей и `turretBearTarget(цель)`.
- `join_to` хранится в массиве; при продаже/удалении — `joinUnjoin`.

### 5.4 Combonly

- Строится за 5000; в радиусе 200/300 ищет готовые к комбо турели.
- Сканирует доступные комбо (комбинации цветов) и циклически предлагает их;
  по клику «поглощает» нужные турели (они продаются/исчезают с blur-эффектом),
  превращаясь в комбо-турель с выбранным оружием.
- Требования комбо (цвет→количество) — в `TurretCombonly.comboScan()`.

## 6. Враги, волны, сложность

### 6.1 Типы

9 символов `Attacker0..Attacker8`, все регистрируются на класс
`AttackerEngine`; отличаются только визуалом. HP/скорость/награда — общие
параметры движка + масштабирование:

- `energy_start = 10`, `move_speed = 60`, `cash_bounty = 1`,
  `scale_bump = 1`, `waypoint_jitter = 19` px.
- `repoint` (поворот тела к следующему waypoint): `[false,true,false,true,true,true,false,true,true]`
  для Attacker0..8 (`WaveManager.attacker_point`).

### 6.2 Генерация волн

- `WaveManager` каждые 200 мс; новый враг каждые `attacker_spacing = 700` мс.
- `AttackerManager.wave_spacing = 20000` мс между волнами (можно ускорить
  кнопкой Next Wave / `Space`).
- `attacker_types = 9`; тип врага: `(wave_num - 1) % 9`.
- Wave size по умолчанию 10; в челленджах может быть списком, курсор
  циклически перебирает значения.
- `scale_bump = 10 / wave_size` (или 1, если `attacker_size_change=false`);
  на него умножаются energy и bounty, чтобы суммарная сложность волны не
  зависела от размера.
- `attacker_energy` умножается на `attacker_upgrade_rate` при каждом
  `_waveNext()`. Если для номера волны задан `attacker_hp_rate_<diff>[wave]`,
  этот коэффициент заменяет `attacker_upgrade_rate` на этом шаге.
- `attacker_value = wave_num`; `cash_bounty = round(attacker_value * scale_bump)`.
- `wave_follow = true` — следующая волна отправляется, как только все враги и
  волны мертвы.

### 6.3 Таблицы HP (ключ = номер волны, значение = новый множитель)

| Сложность | Скорость | hp_rate |
|---|---:|---|
| easy | 60 | 1:1.3, 10:1.2, 30:1.15, 40:1.1, 60:1.09, 80:1.05, 100:1.04, 120:1.03, 200:1.02 |
| medium | 60 | 1:1.3, 10:1.2, 20:1.25, 30:1.15, 40:1.1, 60:1.09, 80:1.05, 100:1.04, 120:1.03, 200:1.02 |
| hard | 80 | 1:1.4, 10:1.3, 30:1.2, 40:1.1, 60:1.05, 100:1.04, 120:1.03, 200:1.02 |
| extreme | 80 | 1:1.125 (дальше постоянно) |

Пример: easy, волна 1 → `energy = 10*1.3 = 13`; волны 2–9 множатся на 1.3;
на волне 10 коэффициент становится 1.2 и т.д.

## 7. Экономика

- Стартовые деньги: easy/medium/hard/extreme = 30; sandbox = 100000;
  sandbox2 = 1000000; debug = 10000000.
- `CashManager`: `cashSpend` уменьшает `player_cash` и увеличивает
  `total_spent`; `cashWin` добавляет награду; `cashUnspend` уменьшает
  `total_spent` (используется при продаже).
- Убийство: награда `cash_bounty` + всплывающий текст.
- Продажа: `ceil(cash_value * 0.7)`.
- `score = total_kills * total_spent` (в конце игры/челленджа).
- `total_spent` также показывается в статистике; `total_shots`,
  `total_combos`, `total_kills` ведутся `GameManager`.

## 8. Жизни, победа, поражение

- `player_lives = 10`.
- Враг, дошедший до конца пути, вызывает `roadBaseHit()`:
  `player_lives--`; при 0 — `gameOver()`.
- `gameOver()`: `game_over = true`; в челлендже — `challengeLost()` и
  сохранение результата.
- Челлендж-победа:
  - kill target достигнут (`total_kills >= kill_target`) → `killTargetHit()`:
    `noMoreWaves()`, сообщение, проверка победы;
  - wave limit достигнут (`wave_num >= wave_limit`) → `waveLimitHit()`:
    `noMoreWaves()`, сообщение;
  - time limit истёк → `timeLimitHit()`: если все цели выполнены — победа,
    иначе поражение.
  - `gameWinCheck()` ждёт, пока не останется волн/врагов, затем `gameWin()`.
- `Space`/Next Wave отправляет волну вручную (если не пауза/конец).

## 9. Разблокировки и режимы

Проверки хранятся в `SharedObject "onslaught"`:

```
ModesAvailable[mode] == MD5("98230192" + mode + "912837123")
ModesComplete[mode]  == MD5("98230192" + mode + "912837123")
```

| Что | Условие в коде | Сообщение |
|---|---|---|
| extreme | `normal`, `total_kills == 2000` | «...defeat 200 waves...» (текст говорит про волны, условие — киллы) |
| sandbox | `normal`, `game_diff == "medium"`, `total_kills == 4000` | «...400 waves in medium...» |
| sandbox2 | `normal`, `game_diff == "hard"`, `total_kills == 4000` | «...super sandbox...» |
| modding | `modeIsComplete("easy") && medium && hard` | «...unlocks the modding interface...» |
| challenge | завершён tutorial | «...unlocked the challenge mode.» |
| tutorial complete | `gameWin()` при `game_type == "tutorial"` | — |

Турели открываются по `total_kills` (`GameManager.turrets_unlock`):
300 RangeUp, 450 DamageUp, 550 RateUpExchange, 700 RangeUpExchange,
850 RateUp, 1000 DamageUpBig, 1100 DamageUpBigExchange, 1200 Targeter,
1300 Sniper, 1400 Fusion, 1500 Railgun, 1600 Combonly.

`debug_mode` открывает всё и даёт 10 000 000.

## 10. Челленджи

### 10.1 Кодирование

```
encoded = "challenge;" + difficulty + ";" + objective + ";" + cash + ";" +
          timelimit + ";" + turretlimit + ";" + wavesize + ";" + wavespeed
```

`undefined` при конкатенации превращается в строку `"undefined"`.
`challengeParseWaveLimit`: `split(",")`, если первый элемент `"w"` —
`parseInt(второй)`. `challengeParseKillTarget`: если первый `"k"` — второй
элемент **строкой** (сравнение с числом coercive). `challengeParseWaveSize`
и `challengeParseWaveSpeed`: `split(",")`, при `undefined` → `[10]` / `[60]`;
элементы остаются строками.

Лучший результат: `score = total_spent * total_kills`; для kill-target
сравнивается `kills`, иначе `score`. Ключ хранения —
`MD5("98230192" + challenge_mode + "912837123")`.

### 10.2 Пресеты (15, порядок = порядок в массиве)

| # | name | diff | objective | cash | time | turret | wavesize | wavespeed | примечание |
|---:|---|---|---|---:|---:|---:|---|---|---|
| 0 | Test | easy | k,10 | 3000 | — | — | 10 | 60 | только debug |
| 1 | Warmup | easy | — | 30 | 60 | — | 10 | 60 | |
| 2 | Threetown | easy | w,300 | 30 | — | — | 10 | 60 | |
| 3 | Spiffles | hard | w,100 | 30 | 1200 | — | 10 | 60 | |
| 4 | Limitations | medium | w,300 | 30 | — | 15 | 10 | 60 | |
| 5 | Problem3 | easy | k,3000 | 3000 | 1200 | — | 3 | 90 | |
| 6 | Bounce | medium | k,4000 | 3000 | 1200 | — | 10,9,...,1 | 60 | |
| 7 | Bludgeon | hard | — | 30 | 900 | 15 | 1 | 90 | |
| 8 | Longshine | medium | k,1000 | 500 | — | 10 | 1,2,3 | 60 | |
| 9 | Speedshine | medium | k,1000 | 500 | — | 10 | 1,2,3 | 120 | |
| 10 | Hardshine | hard | k,1000 | 500 | — | 10 | 1,2,3 | 120 | |
| 11 | Duration | hard | w,500 | 30 | 1800 | — | 10 (число!) | 60 | см. TODO |
| 12 | Clockers | hard | — | 30 | 1200 | 8 | 10,10,10,1 | 90 | |
| 13 | Ripples | medium | w,500 | 30 | 1800 | — | 10 | 60,40 | |
| 14 | Smollocks | hard | w,500 | 30 | 1800 | 15 | 10 | 60,40 | |

Пресетов без debug — 14; `Test` добавляется только при `debug_mode`.
Пользовательский челлендж: `name = "Custom challenge"`, `preset = false`;
если encoded совпал с пресетом, подставляется имя пресета и `preset = true`.
Начальная форма селекторов (`challenges.json#custom.default_form`):
easy / без objective / $30 / без лимитов времени и турелей / wave size "10" /
wave speed "60".

Каталог опций (`challenges.json#options`): difficulty, objective, cash,
timelimit, turretlimit, wavesize, wavespeed. В нём есть исходные баги:
опция «Extreme!» пушится в `cash` (а не в `difficulty`), у turretlimit
подписи не совпадают с data (например, data 9 подписан «8 Turrets»),
«3 mins» имеет data 280.

## 11. Модификации (mods)

- `mods.ModDefaults` — эталонная библиотека:
  - `item_library` — 36 пунктов (`TurretBlue`, `Combo_*`, `GameSettings`, ...);
  - `defaults` — значения по умолчанию для турелей и `GameSettings`
    (HP-таблицы, скорости, cash, wave_size, spacing и т.д.);
  - `asset_library` — описание каждого редактируемого поля
    (`title/desc/min/max/step/unit/key_field/val_field/key_asset/val_asset`,
    вложенные `key_data`/`val_data`);
  - `mod_assets` — тип каждого поля (`boolean/string/number/integer/array/arrayIndexed`).
- Типы (`mods.ModManager`): `MOD_BOOLEAN="boolean"`, `MOD_STRING="string"`,
  `MOD_NUMBER="number"`, `MOD_INT="integer"`, `MOD_ARRAY="array"`,
  `MOD_ARRAY_INDEXED="arrayIndexed"`.
- Правки модов хранятся в `SharedObject "onslaught".data.mods[mod_name]`
  как дельты; `ModManager.modObject` применяет только реально изменённые
  поля (сравнение с дефолтом).
- `GameManager.resetGame` при `GameStatus.mod_active` подменяет
  `turrets_available`, `turrets_cost`, `turrets_unlock`,
  `starting_cash_levels`; `modManagers` — параметры волн; `modTurret` —
  статы/апгрейды; `modCombo` — параметры комбо.
- Важно: без активных дельт игра использует значения из AS2-классов, а
  `ModDefaults` — это база для редактора, а не применяемые статы.

## 12. Сохранения и настройки

`SharedObject.getLocal("onslaught").data`:

- `PrefPlayerName`, `PrefLeagueID`, `PrefLeaguePass`, `PrefLeagueSubmit`,
  `PrefAccountLogin`, `PrefAccountPass`, `PrefWaveSpace`,
  `PrefWaveFollow`, `PrefWaveRemember`, `PrefSound`, `PrefSoundVolume`,
  `PrefSoundPan`, `PrefSoundNextWave`, `PrefSmoke`, `PrefSmokeMax`,
  `PrefQuality`, `PrefTimeScale`.
- `ModesAvailable`, `ModesComplete` — массивы-хеши.
- `ChallengeBestGame` — массив по MD5-ключу.
- `ModActive` (bool), `mods` (object по имени мода).
- `MapsSaved` — пользовательские карты (map tools).

Дефолты (`settingsSetDefault`): PrefWaveSpace=20, PrefWaveFollow=false,
PrefWaveRemember=false, PrefSound=GameStatus.sound_on (true),
PrefSoundVolume=80, PrefSoundPan=1.6, PrefSoundNextWave=true,
PrefQuality="high", PrefTimeScale=100; строки пустые; `ModesAvailable`,
`ModesComplete`, `ChallengeBestGame` — пустые массивы, `ModActive=false`.
`PrefSmoke`/`PrefSmokeMax` берутся из GameStatus (`true`, 100), если не заданы.

Звук: `sound_volume=80`, `sound_pan_max=1.6`, `chan_max=16`;
`SoundPlayer.play(class, src)` ищет `class` и `class+NN` (`01..99`) в
`sound_library`, случайный вариант, панорама по `x/game_screen_x`.
52 звуковых id — в `sounds.json`; реальные файлы экспортируются в
`reference/assets/sounds`.

## 13. UI и строки

- Вкладки `TurretInfo`: Build, General, Upgrades, Combos, Specific, Pause,
  Game, Keys, Next Wave, Settings, Messages, Sandbox, Game Over.
- Кнопки игры: Restart, Main Menu, Settings, Map Mode.
- Режимы: Easy/Medium/Hard/Extreme/Sandbox/Quick Tutorial/Map Tools/
  Challenge Games/Mods.
- Тултипы турелей и рейтинги damage/range/rate — `strings.json#turret_reviews`.
- Все сообщения (welcome, unlock, ошибки карт, челленджи) —
  `strings.json#messages`; динамические части отмечены `<...>`.
- Клавиши (`constants.json#keybindings`): 1–8 — турели (Shift — продвинутые),
  9/0/- — exchanger-турели, Q/W/E — апгрейд damage/range/rate (Shift — max),
  A — Targeter (debug), B — купить текущий, C — показать радиус комбо,
  D — направленный режим (Shift — set), F — фокус, G — настройки,
  H — подсказка, I — панель, J — join, L — lock target, M — move,
  P — pause, R — радиус, S — sell, T — cycle target, Space — next wave,
  Esc — cancel, Enter — купить предмет, стрелки — листать магазин.

## 14. TODO / неоднозначности

1. **DamageUpBig**: `static var turret_cost = 85000`, но
   `GameManager.turrets_cost.DamageUpBig = 8500` (и ModDefaults 8500).
   Магазин использует 8500; 85000, вероятно, артефакт. В JSON сохранены оба.
2. **attacker_upgrade_rate**: `AttackerManager = 1.3`, `ModDefaults
   GameSettings = 1.125`. В рантайме `GameManager.attacker_upgrade_rate = 1.3`
   передаётся в менеджер; 1.125 — только база редактора модов/экстремальная
   таблица. Для extreme первый ключ hp_rate = 1.125.
3. **Challenge «Test»**: единственный debug-only пресет; нормальных пресетов
   14. В `challenges.json` `count = 15`, `preset_count_excluding_debug = 14`.
4. **Duration.wavesize = 10 (number)**: `challengeParseWaveSize` вызывает
   `.split(",")`; в AS2 это потенциальная ошибка. При портировании число
   следует приводить к строке `"10"`.
5. **Extreme difficulty option** в `GameSelectChallenge` пушится в
   `_loc2_.cash`, а не в `difficulty` (баг оригинала). Пресет с
   `difficulty:"extreme"` всё равно возможен.
6. **turretlimit labels**: data 9 подписан «8 Turrets», data 5 встречается
   дважды («8 Turrets» и «5 Turrets»); **timelimit** «3 mins» = 280 с (а не
   180). Значения сохранены как в коде.
7. **challengeParseKillTarget** возвращает строку; сравнение
   `total_kills >= kill_target` работает за счёт coercive-сравнения.
8. **modeUpdate** использует `total_kills == 2000/4000`, хотя тексты
   сообщений говорят про «200/400 waves». Условия и тексты сохранены.
9. **killTargetHit** выставляет `wave_limit_hit = true` (похоже на
   copy-paste); это влияет на `gameWinCheck`, но не ломает победу.
10. **Fusion**: сбор урона через `attackerHit`/`attackerPoison` — это
    следствие того, что fusion-турели стреляют в саму Fusion; в коде нет
    отдельного «collect»-вызова. Механика восстановлена по связке
    `turretFire(this, ...)` + методов Fusion.
11. **UI-тексты из таймлайна**: статические надписи, лежащие в символах
    (не в AS2-классах), в `strings.json` не входят; там только строки из
    AS2. Часть подписей может быть в `reference/as2/*.as` symbol-скриптах.
12. **OnslaughtObject** находится в `reference/as2/DoInitAction_7.as`
    (symbol script), а не в `__Packages/OnslaughtObject.as`
    (там лежит `com.nesium.Trazzle`).
13. **mine_points** считаются в `roadBuild()`, а не в `layoutBuild()`;
    в задании упоминался `layoutBuild`, но логика именно в `roadBuild`.
14. **9 типов врагов** визуально различаются, но не имеют разных HP;
    HP задаётся общей формулой. Это не ошибка извлечения.
15. **ComboData.recharge** по умолчанию 5000, но у всех combo в `Combos.as`
    recharge задан явно.
16. **Класс `Turret`/`Modify`** включены в 18 классов, но не являются
    строящимися (`buildable=false`).
17. **Freakout супертурелей**: `ModDefaults` задаёт для Sniper/Railgun/Fusion
    `freak_space=180000`, `freak_level_damage=3`, `freak_level_range=2`,
    `freak_level_rate=2`, но AS2-классы этих полей не переопределяют. Без
    активных модов действуют базовые `80000 / 4 / 0 / 4`, а
    `freak_capable=false`, поэтому механика не включается. В `turrets.json`
    сохранены эффективные значения AS2-классов; значения ModDefaults — в
    `mods.json`.

## 15. Быстрая проверка значений

- `TurretBlue`: cost 10, damage 15, range 130, rate 100,
  `upgrade_damage_amount[0] = 30`, `upgrade_bullet[0] = "Bullet"`,
  `freak_capable = true`, `freak_level_damage/rate = 4`.
- `map1` (Classic): base `{574.9, 75.7}`, 13 waypoint-ов, первый
  `{0, 446.2}`, последний `{574.4, 129.1}`.
- `challenges`: 15 записей, `Warmup` = easy / cash 30 / timelimit 60 /
  wavesize "10" / wavespeed "60".
- `enemies`: 9 типов, easy speed 60, extreme speed 80, extreme hp_rate
  `{1: 1.125}`.
- `mods`: 36 item_library, 79 asset_library, 40 mod_assets
  (18 записей турелей/менеджеров + 21 combo + служебный `_note`).
