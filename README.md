<img src="docs/screenshots/cover.jpg" width="100%" alt="Иггдрасиль · Yggdrasil — Хранитель Мирового древа">

<div align="center">

**[Скачать игру](https://github.com/Derigava/TowerD/releases)** · [Как играть](yggdrasil/PLAY.txt) · [Управление](docs/controls.md) · [English](#english)

Windows · Linux · Android · Русский · English

</div>

**Иггдрасиль** — tower defense в духе **Onslaught 2**. Из разлома к Мировому древу идут стаи Хаоса. Стройте башни по обе стороны дороги, соединяйте их в цепи и ловите целые стаи на перекрёстном огне.

![Тридцатая волна на «Проломе». Лазеры бьют по стае, а у противоположного края дороги ждут Щупальца.](docs/screenshots/battle.jpg)

## Два берега одной тропы

Выберите Щупальца Культа и поставьте по башне с каждой стороны дороги. Ромб на тропе при размещении второй башни покажет, где сработает ловушка. Откройте таланты обеих башен. Как только первый враг пересечёт линию, Щупальца потянут стаю с двух сторон.

У шести фракций **18 башен**. Из них можно собрать **24 обычных и 6 великих комбо**. Каждое открытие попадает в журнал после первого срабатывания.

<p align="center">
  <a href="docs/screenshots/towers.jpg"><img src="docs/screenshots/towers.jpg" width="49%" alt="Все 18 башен на последней стадии развития"></a>
  <a href="docs/screenshots/bestiary.jpg"><img src="docs/screenshots/bestiary.jpg" width="49%" alt="Бестиарий Хаоса"></a>
</p>

## Сколько волн выдержит Древо?

**Кампания** длится 50 волн. Каждую десятую на тропу выходит Страж. Победа над ним восстанавливает часть целостности Древа. Начните с прямой дороги на «Проломе» или разделите оборону между двумя рукавами «Разлома».

**В бесконечном режиме** Хаос запоминает, как вы сражаетесь. Если стаи раз за разом гибнут в огне, может наступить Пепельный век. Теперь холод превращает пепел в стекло, а выстрел Турели разбивает его и ранит врагов осколками. Всего эпох восемь, и каждая остаётся до конца забега.

<p align="center">
  <a href="docs/screenshots/maps.jpg"><img src="docs/screenshots/maps.jpg" width="49%" alt="Выбор одной из пяти карт"></a>
  <a href="docs/screenshots/epochs.jpg"><img src="docs/screenshots/epochs.jpg" width="49%" alt="Восемь эпох Хаоса"></a>
</p>

## Первая партия

[Откройте раздел Releases](https://github.com/Derigava/TowerD/releases) и выберите файл для своей платформы в списке **Assets**.

| Платформа | Файл | Требования и запуск |
| --- | --- | --- |
| Linux | `Yggdrasil-Linux.tar.gz` | x86_64, OpenGL 3.3. Распакуйте архив и запустите `Yggdrasil.x86_64`. |
| Windows | `Yggdrasil-Windows.zip` | x86_64. Распакуйте архив, запустите `Yggdrasil.exe`; `Yggdrasil.pck` должен лежать рядом. |
| Android | `Yggdrasil-Android.apk` | Android 7+ (`minSdk 24`), `arm64-v8a` и `x86_64`. Игра работает в альбомной ориентации. |

В меню выберите **Новая игра → Пролом → Кампания → Старт**. Поставьте два Щупальца из Культа и Замедление из Хроно так, чтобы их зоны действия пересекались. Пока стая замедлена, Щупальца успеют ударить несколько раз.

<details>
<summary><b>Управление на ПК и телефоне</b></summary>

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

</details>

<details>
<summary><b>Справочник игрока · со спойлерами</b></summary>

- [Все рецепты комбо](docs/chaos-v4/combos.md)
- [Условия наступления эпох](docs/chaos-v4/weather.md)
- [Волны и формации](docs/chaos-v4/waves.md)
- [Реакции Хаоса](docs/chaos-v4/reactive/README.md)

</details>

<details>
<summary><b>Разработка · Godot 4.8 и GDScript</b></summary>

[Документация](docs/README.md) · [Архитектура](docs/architecture/yggdrasil.md) · [Оптимизация](docs/planning/optimization-150fps.md) · [Экспедиции](docs/expeditions-v3/README.md) (экспериментальный режим, скрыт в релизе)

### Запуск из исходников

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

### GitHub Actions

Workflow [`.github/workflows/release.yml`](.github/workflows/release.yml)
собирает релизные версии для Linux, Windows и Android и прикрепляет готовые
файлы к GitHub Release.

- **Автоматически** — при пуше тега вида `v*`:

  ```bash
  git tag v2.2.0
  git push origin v2.2.0
  ```

- **Вручную** — `Actions → Release builds → Run workflow`. Если указать тег,
  workflow создаст или обновит GitHub Release. Если оставить поле пустым,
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

Контрольные суммы SHA-256 публикуются в `SHA256SUMS`; локальная сборка
Android также создаёт `Yggdrasil-Android.apk.sha256`. В Linux- и
Windows-архивах лежит [`PLAY.txt`](yggdrasil/PLAY.txt) — краткое
руководство игрока.

### Структура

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

</details>

## English

**Yggdrasil** is a tower defense game inspired by **Onslaught 2**. Link lasers into a single beam, set traps across the road and defend the World Tree through 50 waves on any of five maps. In endless mode, Chaos remembers how you fight. Burn enough enemies and you may usher in the Age of Ash.

**[Download for Windows, Linux or Android](https://github.com/Derigava/TowerD/releases)** · Play in English or Russian.

---

«Иггдрасиль» — самостоятельная игра, идейный наследник Onslaught 2. Проект не связан с правообладателями оригинала.

Игра Yggdrasil и её ассеты принадлежат правообладателям. Лицензии движка
находятся в [`tools/licenses/`](tools/licenses/), а уведомления включаются
в релизные архивы.
