# UI-референс

## Ruffle (оригинальный SWF)

Оригинал можно запускать в Ruffle, но **preloader упирается в MochiAds/домен-чек** и не доходит до меню в офлайне. В ходе разведки:

- Ruffle 0.6/0.8 запускается, ввод (XTest/XWarp) работает, но экран меню остаётся невидимым/пустым;
- предположительно игра ждёт `mochiDone` от рекламного сервера (`GameStatus.local_mode == false`);
- спуфинг URL `onslaught.playr.co.uk` не помогает.

Поэтому эталон UI берём из двух источников:

1. **Спрайты** `game/assets/sprites` — все экраны/кнопки/панели (`GameSelect*`, `TurretInfo*`, `WeaponRack`, `BuildPanel`, `MiniMap` и т.д.).
2. **AS2-исходник** `reference/as2/__Packages` — логика и раскладка (`GameSelect*.as`, `turretinfo/*.as`, `HUD`, `PrefData`).

## Как попробовать Ruffle вручную

```bash
# скачать nightly linux x86_64, распаковать в tools/.cache/ruffle
tools/.cache/ruffle/ruffle --width 720 --height 535 \
  --spoof-url http://onslaught.playr.co.uk/Onslaught2.1_playr.swf \
  --save-directory /tmp/opencode/ruffle_save \
  Onslaught2.1_playr.swf
```

Если меню не появляется — это ограничение preloader/рекламы, а не сборки порта. Для скриншотов UI используйте файлы спрайтов: `game/assets/sprites/GameSelectMode/0001.png` и соседние.

## Что это значит для порта

- Мы не сверяем пиксели по живой игре; сверяем по спрайтам и AS2.
- Композитные элементы (турели, кнопки с состояниями) собираем из символов и `symbols.json`.
- Онлайн-экран (рейтинги/шеринг) в порт не входит.
