# Иггдрасиль. Карта кода

Пути ниже указаны от [yggdrasil/scripts](../../yggdrasil/scripts). Точка входа в матч находится в [game.gd](../../yggdrasil/scripts/game.gd). Контроллер связывает симуляцию с интерфейсом и хранилищем. Для воспроизведения боя в тесте достаточно создать экземпляр `sim.gd` и вызывать `step(dt)`.

## Где менять игру

| Задача | Модули |
| --- | --- |
| Начало забега, выбор режима, сброс | `sim.gd`, `sim/sim_base.gd` |
| Прогноз, запуск и завершение волн | `sim/waves.gd`, `sim/routes.gd`, формации `m2/formations.gd`, создание врага `m2/spawn.gd` |
| Геометрия, положение на пути, порталы | `sim/routes.gd`, `m2/placement.gd`, `m2/board_rules.gd` |
| Постройка, прокачка, связи | `sim/tower_build.gd`, `sim/linking.gd`, `m2/talents.gd`, `m2/roles.gd` |
| Порядок такта, выбор цели, урон | `sim/combat_flow.gd`, `m2/tower_combat.gd` |
| Движение, гибель и награда | `m2/enemy_movement.gd` |
| Поведение врагов | `m2/chaos.gd`, `m2/confluence.gd`, `m2/wardens.gd` |
| Обычная атака и эффекты во времени | `m2/effects_attack.gd`, `m2/effects_runtime.gd` (точки входа — `m2/tower_effects.gd`) |
| Сбор комбо и исполнение | `m2/combos.gd`, `m2/volley.gd`, `m2/living_combo.gd`, `m2/great_combos.gd`, `m2/crossing.gd`, `m2/laser_chain.gd` |
| Память Хаоса, эпохи и реакции | `m2/chaos_memory.gd`, `weather/catalog.gd`, `weather/observations.gd`, `weather/reactions.gd`, `weather/world.gd`, `weather/currents.gd`, `weather/road.gd` |
| Контроллер матча и сохранения | `game_base.gd`, `game.gd`, `sim/persistence.gd`, `m2/save_reader.gd`, `checkpoint_store.gd`, `record_store.gd`, `discoveries.gd` |
| Экспедиции | `game_expedition.gd`, `expedition/run.gd`, `expedition/run_decode.gd`, `expedition/rules.gd`, `expedition/supply_actions.gd`, `expedition/battle_timeline.gd`, `expedition/store.gd` |
| HUD, меню и ввод | `hud.gd`, `ui/hud_*.gd`, `ui/menu_overlay*.gd`, `ui/menu_maps.gd`, `ui/menu_journal.gd`, `ui/expedition_overlay*.gd`, `ui/expedition_screens.gd` |
| Отрисовка поля и эффектов | `ui/terrain_layer.gd`, `ui/board_actors.gd`, `ui/forest_edges.gd`, `ui/placement_layer.gd`, `ui/shot_layer.gd`, `ui/impact_layer.gd`, `ui/tower_bake.gd`, `ui/epoch_*.gd`, `ui/reaction_art.gd`, `ui/event_banner.gd`, `ui/event_intro.gd`, `ui/world_events.gd` |
| Аудио | `audio/audio_engine.gd`, `audio/battle_mix.gd` |

`sim.gd` и `hud.gd` сохраняют методы, к которым обращаются сцены, обработчики сигналов и тесты. В пределах одного модуля вызывайте локальные функции напрямую. Если метод нужен нескольким подсистемам, оставьте одну точку входа и одно место с реализацией. Передаваемые `sim` и `hud` остаются общими изменяемыми объектами. Важно проверять порядок обработки событий при переносе логики.

## Реакции и волны

- `sim/waves.gd` строит план волны через `m2/wave_gen.gd` и `m2/formations.gd`; формации не меняют бюджет награды, а локальный генератор зависит от зерна забега и номера волны.
- `m2/chaos_memory.gd` — общая точка входа: наблюдения (`weather/observations.gd`), реакции (`weather/reactions.gd`) и постоянные эпохи (`weather/world.gd`, `weather/currents.gd`, `weather/road.gd`). Настройки реакций вынесены в `weather/reactions.gd`, тексты и значки — в `ui/world_events.gd`.
- В кампании остаются авторские Стражи и Золотая лихорадка; Оковы, Колосс, Разлад, Панцирь, Последний рывок и Десятина доступны в обоих режимах. Подробности — в [описании реакций](../chaos-v4/reactive/README.md) и [правилах волн](../chaos-v4/waves.md).

## Эпохи в бесконечной игре

1. Доступ к эпохам определяет `sim.adaptive()`. При сбросе симуляции создаётся новая [память Хаоса](../../yggdrasil/scripts/m2/chaos_memory.gd). Для кампании и экспедиций память остаётся пустой.
2. [Наблюдения](../../yggdrasil/scripts/weather/observations.gd) учитывают смерти и переносы по номеру волны. При завершении нескольких волн за один шаг каждая получает свою запись. Покрытие тропы, вложения и длина цепи берутся с доски в момент завершения. Синтетические враги эпох исключены из подсчёта смертей.
3. `resolve` хранит семь последних записей в порядке завершения. Для эпохи нужны пять голосов. При равенстве действует порядок [каталога](../../yggdrasil/scripts/weather/catalog.gd). `forecast` не меняет состояние. При запуске `prepare` закрепляет эпоху даже при отсутствии свободных мест для обычных противников. Если совпали охота и смена эпохи, приоритет у эпохи.
4. [Мир](../../yggdrasil/scripts/weather/world.gd) обновляется перед движением. Контакты проверяются примерно десять раз в секунду. Отдельно обрабатываются попадания, переносы, рождение и гибель врагов. [Тропа](../../yggdrasil/scripts/weather/road.gd) адресует участок по ветви и пройденному расстоянию. [Разряды, преломление и добыча](../../yggdrasil/scripts/weather/currents.gd) используют собственные часы и не вызывают повторный on_hit.
5. При полной зачистке оставшаяся в пути материя зачисляется, временные связи размыкаются. В контрольную точку попадают эпохи, прогноз, история, таймер роста, следы на тропе и оплаченные ворами подкрепления. Во время боя сохранение возвращает к началу первой незакрытой серии волн. Формат памяти версии 2 игнорирует старые разовые реакции.
6. Прогноз и знаки рисуют `ui/wave_bar.gd`, `ui/weather_art.gd` и `ui/enemy_info.gd`. Сигнал запуска воспроизводит `weather.wav`. Пересоздать звук можно командой `python3 tools/weather_chime.py` из корня репозитория.

Правила и сочетания собраны в [справочнике](../chaos-v4/weather.md). Проверки находятся в [weather_test.gd](../../yggdrasil/tests/weather_test.gd) и [chaos_memory_test.gd](../../yggdrasil/tests/chaos_memory_test.gd). Полный прогон запускается через `./tools/test.sh` из корня проекта.

### Отрисовка эпох

- `ui/epoch_sky.gd` управляет фоном позади HUD. Шейдер `epoch_sky.gdshader` работает только с текстурой поляны. Освещение меняется вместе с последней эпохой. Цвет дороги передаётся в `terrain_layer.gd`. При возвращении к обычной карте фон и цвет сбрасываются.
- `ui/epoch_ground.gd` читает участки всех эпох после подготовки дорожных эффектов. Заросли эпохи и башен используют общий `road_vines`. Два атласа ImageGen `epoch_road.png` и `epoch_road_alt.png` содержат по 12 спрайтов с прозрачным фоном. Их отрисовка идёт между дальними кустами и противниками. Огонь башен сохраняет собственную отрисовку `road_fire`. Визуальный след норы хранит номер ветви и две позиции на ней, чтобы движение земли повторяло изгибы тропы.
- `ui/epoch_creatures.gd` рисует состояния на теле и эхо в точке будущего рождения двойника. Эффекты зависят от живых таймеров. Значок эпохи в прогнозе и подсказки по нажатию остаются в `ui/weather_art.gd`.
