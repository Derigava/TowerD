<div align="center">

# Иггдрасиль (Yggdrasil)

**Tower defense на Godot 4.8 и идейный наследник Onslaught 2: защитите Мировое древо от волн Хаоса**

[![Идейный наследник Onslaught 2](https://img.shields.io/badge/идейный%20наследник-Onslaught%202-e07b39)](#почему-это-наследник-onslaught-2)
[![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478cbf?logo=godotengine&logoColor=white)](https://godotengine.org)
[![Версия 2.2.0](https://img.shields.io/badge/версия-2.2.0-b8893f)](https://github.com/Derigava/TowerD/releases)
[![Платформы](https://img.shields.io/badge/платформы-Linux%20%7C%20Windows%20%7C%20Android-2b7a78)](#сборки)
[![Языки](https://img.shields.io/badge/языки-русский%20%2F%20english-4d7c52)](#возможности)
[![Release builds](https://github.com/Derigava/TowerD/actions/workflows/release.yml/badge.svg)](https://github.com/Derigava/TowerD/actions/workflows/release.yml)

[Сборки](https://github.com/Derigava/TowerD/releases) · [Документация](docs/README.md) · [Управление](docs/controls.md) · [Руководство игрока](yggdrasil/PLAY.txt)

<img src="docs/screenshots/title.jpg" alt="Главное меню «Иггдрасиля»" width="100%">

</div>

«Иггдрасиль» (Yggdrasil, репозиторий TowerD) — игра в жанре **tower defense**
(башенная оборона) на **Godot 4.8** и **идейный наследник Onslaught 2**.
Защищайте Мировое древо от волн Хаоса: расставляйте башни вдоль тропы,
соединяйте атакующие и поддерживающие постройки в цепочки, открывайте
таланты и собирайте автоматические комбо. Вам доступны кампания на 50 волн
и бесконечный режим, где Хаос запоминает вашу оборону и постепенно
переписывает законы тропы.

## Почему это наследник Onslaught 2

«Иггдрасиль» — самостоятельная игра, выросшая из любви к классической
формуле Onslaught 2: враги идут по тропе к вашей базе, а вы строите и
улучшаете башни по обе стороны дороги. Проект не связан с
правообладателями Onslaught 2 — это идейный (духовный), а не официальный
наследник.

| Знакомая формула Onslaught 2 | Что предлагает «Иггдрасиль» |
| --- | --- |
| Башни вдоль тропы и волны врагов | 5 карт, включая развилку, формации и Стражей каждые 10 волн |
| Прокачка обороны и выбор между уроном и экономикой | 3 стадии башен, отдельные ветки улучшений, Сборщик и Трансмутация |
| Синергии и комбо | Автоматические связи, 24 обычных и 6 великих комбо, приёмы «Два берега» |
| Долгие забеги | Кампания на 50 волн и бесконечный режим с 8 эпохами Хаоса |

## Возможности

- **5 карт:** «Пролом», «Скрученный тракт», «Разлом», «Тени извилин» и
  «Корневая заводь» — от прямой линии до развилки с двумя рукавами.
- **6 фракций и 18 башен:** атакующие, поддерживающие постройки и
  модификаторы; у каждой башни три стадии роста и отдельные ветки
  улучшений.
- **Связи и комбо:** автоматические связи соседних башен, 24 обычных и
  6 великих рецептов, а также особые приёмы «Два берега» через дорогу.
- **Стражи:** каждые 10 волн кампании выходит Страж с несколькими фазами
  и приёмами; победа над ним восстанавливает целостность Древа.
- **Эпохи Хаоса:** в бесконечном режиме 8 постоянных эпох меняют тропу,
  врагов и правила боя — от Пепельного века до Преломления.
- **Кампания и бесконечный режим:** 50 волн с целостностью Древа 20/20,
  рекорды, автосохранение и продолжение партии.
- **ПК и Android:** русский и английский языки, три режима графики,
  масштабирование интерфейса и встроенная диагностика FPS.

## Скриншоты

| Бой с башнями и связями | Выбор карты |
| --- | --- |
| ![Бой на тропе](docs/screenshots/battle.jpg) | ![Выбор карты «Разлом»](docs/screenshots/maps.jpg) |

| 18 башен на максимальной стадии | Бестиарий существ |
| --- | --- |
| ![Башни Иггдрасиля](docs/screenshots/towers.jpg) | ![Бестиарий](docs/screenshots/bestiary.jpg) |

![Восемь эпох Хаоса](docs/screenshots/epochs.jpg)

## Сборки

Готовые сборки публикуются в разделе
[GitHub Releases](https://github.com/Derigava/TowerD/releases).

| Платформа | Файл | Требования и запуск |
| --- | --- | --- |
| Linux | `Yggdrasil-Linux.tar.gz` | x86_64, OpenGL 3.3. Распакуйте архив и запустите `Yggdrasil.x86_64`. |
| Windows | `Yggdrasil-Windows.zip` | x86_64. Распакуйте архив, запустите `Yggdrasil.exe`; `Yggdrasil.pck` должен лежать рядом. |
| Android | `Yggdrasil-Android.apk` | Android 7+ (`minSdk 24`), `arm64-v8a` и `x86_64`. Игра работает в альбомной ориентации. |

Контрольные суммы SHA-256 публикуются в `SHA256SUMS`; локальная сборка
Android также создаёт `Yggdrasil-Android.apk.sha256`. В Linux- и
Windows-архивах лежит [`PLAY.txt`](yggdrasil/PLAY.txt) — краткое
руководство игрока.

## Управление

| Действие | Клавиши и жесты |
| --- | --- |
| Построить или выбрать башню | ЛКМ / касание; карточку можно перетащить на поле |
| Вызвать волну | `W` или кнопка «Волна»; досрочный вызов приносит материю |
| Пауза | `Пробел` |
| Скорость ×1 / ×2 | `F` |
| Меню / закрыть панель | `Esc` или ПКМ |
| Масштаб и панорама | Колесо мыши, щипок двумя пальцами, перетаскивание поля |

Подробнее — в [docs/controls.md](docs/controls.md) и
[yggdrasil/PLAY.txt](yggdrasil/PLAY.txt).

## Запуск из исходников

Нужен **Godot 4.8**. Путь к исполняемому файлу можно переопределить
переменной `GODOT`; по умолчанию используется
`tools/.cache/godot/Godot_v4.8-stable_linux.x86_64`.

```bash
git clone https://github.com/Derigava/TowerD.git
cd TowerD
./tools/run.sh              # запуск игры
./tools/test.sh             # импорт ресурсов и headless-набор тестов
./tools/check-release.sh    # тесты, проверка карт, сборка и smoke-запуск Linux
```

### Сборка архивов

| Платформа | Команда | Результат |
| --- | --- | --- |
| Linux и Windows | `./tools/release.sh` | `dist/Yggdrasil-Linux.tar.gz`, `dist/Yggdrasil-Windows.zip` |
| Android | `./tools/apk.sh` | `dist/Yggdrasil-Android.apk` |

Для Android нужны JDK 21, Android SDK (`ANDROID_HOME` или
`tools/.cache/android/sdk`) и шаблоны экспорта Godot 4.8 в
`tools/.cache/templates/`. Ключ подписи хранится вне репозитория:
`~/.local/share/towerd/android-signing/` или каталог из `YGG_SIGN_DIR`.

## GitHub Actions

Workflow [`.github/workflows/release.yml`](.github/workflows/release.yml)
собирает релизные версии для Linux, Windows и Android и прикрепляет готовые
файлы к GitHub Release.

- **Автоматически** — при пуше тега вида `v*`:

  ```bash
  git tag v2.2.0
  git push origin v2.2.0
  ```

- **Вручную** — `Actions → Release builds → Run workflow`. Если указать тег,
  workflow создаст или обновит GitHub Release; если оставить поле пустым,
  собранные файлы останутся в артефактах запуска. Флажок `prerelease`
  помечает релиз как предварительный.

Workflow скачивает Godot 4.8 и шаблоны экспорта (с кешированием),
устанавливает JDK 21 и Android SDK, запускает `tools/release.sh` и
`tools/apk.sh`, формирует общий `SHA256SUMS` и публикует три архива.

Для стабильной подписи Android-обновлений добавьте секреты репозитория:

| Секрет | Значение |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Содержимое `game.p12` в base64: `base64 -w0 ~/.local/share/towerd/android-signing/game.p12` |
| `ANDROID_KEYSTORE_PASSWORD` | Содержимое файла `pass` из того же каталога |

Если секреты не заданы, `tools/apk.sh` создаст временный ключ только для
текущего запуска. Перед публикацией обновлений настройте секреты, чтобы
все APK были подписаны одним ключом. Тег релиза не меняет версию в
`project.godot` и `export_presets.cfg` автоматически — обновите её заранее.

## Частые вопросы

**«Иггдрасиль» — это ремейк Onslaught 2?** Нет. Это самостоятельная игра и
идейный наследник Onslaught 2: знакомая оборона тропы, но собственный мир,
башни, комбо и эпохи. Проект не связан с правообладателями оригинала.

**На каких платформах запускается игра?** Linux и Windows (x86_64), а также
Android 7+ (`arm64-v8a`, `x86_64`).

**На чём написана игра?** На Godot 4.8 и GDScript; исходники, тесты и
инструменты сборки находятся в этом репозитории.

**Где скачать свежую сборку?** В разделе
[GitHub Releases](https://github.com/Derigava/TowerD/releases); также
доступен запуск из исходников и сборка через GitHub Actions.

## Структура

```text
.github/workflows/    релизные сборки Linux, Windows и Android
yggdrasil/            проект Godot 4.8
  assets/             спрайты, шрифты, звук, анимации, интерфейс
  data/               данные экспедиций
  localization/       CSV и импортированные переводы (ru/en)
  scenes/             game.tscn, asset_gallery.tscn
  scripts/            game, sim, m2, weather, expedition, ui, audio
  tests/              headless-проверки и стенды захвата/замеров
docs/                 документация, отчёты и скриншоты
tools/                запуск, тесты, сборка, генераторы ассетов
```

## Документация

- [Систематизированный указатель](docs/README.md)
- [Архитектура и карта кода](docs/architecture/yggdrasil.md)
- [Управление](docs/controls.md) и [руководство игрока](yggdrasil/PLAY.txt)
- [Комбо](docs/chaos-v4/combos.md), [эпохи](docs/chaos-v4/weather.md),
  [волны и реакции](docs/chaos-v4/waves.md)
- [Реакции Хаоса](docs/chaos-v4/reactive/README.md)
- [План и результаты оптимизации](docs/planning/optimization-150fps.md)
- [Материалы экспериментального режима «Экспедиции»](docs/expeditions-v3/README.md)
  (сохранён в коде и документации, но скрыт из меню релизной сборки)

## About in English

**Yggdrasil** is a tower defense game built with Godot 4.8 and a spiritual
successor to **Onslaught 2**. Defend the World Tree from waves of Chaos across
five maps, 18 towers, 30 combos and eight evolving Chaos epochs. The game is
available on Linux, Windows and Android with Russian and English localization.
See [GitHub Releases](https://github.com/Derigava/TowerD/releases) for builds.

## Лицензия

Игра Yggdrasil и её ассеты принадлежат правообладателям. Лицензии движка
находятся в [`tools/licenses/`](tools/licenses/), а уведомления включаются
в релизные архивы.
