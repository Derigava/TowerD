# Yggdrasil (Иггдрасиль)

Игра-оборона на **Godot 4.8**: защитите Древо от волн Хаоса, расставляйте
башни, соединяйте их в цепочки и собирайте автоматические комбо. Доступны
бесконечный режим, кампания на 50 волн и отдельный режим «Экспедиции».

## Запуск и проверки

```bash
./tools/run.sh              # запуск из корня репозитория
./tools/test.sh             # импорт ресурсов и полный headless-прогон
bash yggdrasil/tests/run_headless.sh
```

Путь к Godot 4.8 можно переопределить переменной `GODOT`. По умолчанию
используется `tools/.cache/godot/Godot_v4.8-stable_linux.x86_64`.

## Сборка

| Платформа | Команда | Результат |
| --- | --- | --- |
| Android | `./tools/apk.sh` | `dist/Yggdrasil-Android.apk` |
| Linux и Windows | `./tools/release.sh` | `dist/Yggdrasil-Linux.tar.gz`, `dist/Yggdrasil-Windows.zip` |
| Проверка выпуска | `./tools/check-release.sh` | смоук-запуск и автопрохождение карт |

Android-сборка: Android 7+ (`minSdk 24`), `arm64-v8a` и `x86_64`, пакет
`org.towerd.yggdrasil`. Нужны JDK 21, Android SDK (`ANDROID_HOME` или
`tools/.cache/android/sdk`) и шаблоны Godot 4.8 в `tools/.cache/templates/`.
Ключ подписи хранится вне репозитория: `~/.local/share/towerd/android-signing/`
или каталог из `YGG_SIGN_DIR`.

## Структура

```
yggdrasil/            Godot-проект
  assets/             спрайты, шрифты, звук, анимации, интерфейс
  data/               данные экспедиций
  localization/       CSV и импортированные переводы (ru/en)
  scenes/             game.tscn, asset_gallery.tscn
  scripts/            game, sim, m2, weather, expedition, ui, audio
  tests/              headless-проверки и стенды захвата/замеров
docs/                 документация и справочники
tools/                запуск, тесты, сборка, генераторы ассетов
```

## Документация

- [Систематизированный указатель](docs/README.md)
- [Архитектура и карта кода](docs/architecture/yggdrasil.md)
- [Управление](docs/controls.md) и [руководство игрока](yggdrasil/PLAY.txt)
- [Комбо](docs/chaos-v4/combos.md), [эпохи](docs/chaos-v4/weather.md),
  [волны и реакции](docs/chaos-v4/waves.md)
- [Экспедиции](docs/expeditions-v3/README.md)
- [План и результаты оптимизации](docs/planning/optimization-150fps.md)

## Лицензия

Игра Yggdrasil и её ассеты принадлежат правообладателям. Лицензии движка находятся в `tools/licenses/`.
