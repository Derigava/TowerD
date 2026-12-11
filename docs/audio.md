# Аудио

## Шины

`game/default_bus_layout.tres` (Godot подхватывает автоматически):

```
Master
├─ Music
├─ SFX
├─ UI
└─ Ambience
```

- `SFX` — игровые звуки (выстрелы, взрывы, база, постройка).
- `UI` — клики, пауза, выбор турели, отказ апгрейда.
- `Music` / `Ambience` — задел на музыку и эмбиент (плееров пока нет).

## Библиотека

Источник — `game/assets/sounds/manifest.json` (генерируется `tools/build_assets.py`):

```json
{ "sounds": [ { "ogg": "sounds/weapon_sale_01.ogg",
                "sound_classes": ["Sell"], "original": "951_951.mp3" } ] }
```

`Audio._build_library()` группирует потоки по `sound_classes`; играть по имени класса:

```gdscript
Audio.play("Cannon", enemy.global_position)
Audio.play("BaseHit")
Audio.play_ui("ClickButton")
```

Если класса нет в манифесте, включается fallback: `game/data/sounds.json` → префиксное совпадение по id → файл с именем класса → префикс по именам файлов.

## Громкость и панорама

- `SaveGame` настройки: `sound` (вкл/выкл), `sound_volume` 0–100, `sound_pan` (сила стерео).
- Громкость применяется к шинам `SFX`/`UI` в dB (`linear_to_db`), аргумент `volume_db` у `play()` — только офсет плеера (без двойного применения).
- `SFX` — `AudioStreamPlayer2D`: позиция по x даёт панораму (`panning_strength`); `UI` — обычный `AudioStreamPlayer` без панорамы.
- Полифония: пул 16 SFX + 4 UI, не более 3 одновременных копий одного класса; при переполнении переиспользуется самый старый канал.
- Вариативность: случайный поток класса + питч ±4% (SFX) / ±2% (UI).

## Пауза

- `Audio` имеет `process_mode = ALWAYS`, UI-плееры работают при `get_tree().paused`.
- SFX-плееры `PROCESS_MODE_PAUSABLE`; логическая пауза `GameClock` не останавливает UI-звуки.

## Как добавить звук

1. Положить `.ogg` в `game/assets/sounds/`.
2. Добавить запись в `manifest.json` (или в `game/data/sounds.json`) с `sound_classes`.
3. Перезапустить импорт Godot (`tools/godot.sh --headless --path game --import`).
4. Играть через `Audio.play("ClassName")`.

## Ограничения

- Все исходные MP3/AIF уже сконвертированы в OGG (Vorbis, q4).
- В headless звук не слышен — тесты проверяют библиотеку, шины и маршрутизацию.
- Музыки/эмбиента в оригинале нет; шины оставлены под будущую переработку.
