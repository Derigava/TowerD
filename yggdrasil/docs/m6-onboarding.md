# M6 — Онбординг (sprint Phase F «Онбординг»)

Scope: `scripts/ui/onboarding.gd` (новый), `scripts/hud.gd` (хостинг + авто-показ),
`scripts/ui/menu_overlay.gd` (пункт «Обучение»), `scripts/ui/settings_store.gd`
(флаг `onboarding_seen`), `tests/m6_onboarding_test.gd`.

Реализует требование sprint Phase F: краткое интерактивное обучение, объясняющее
ключевые механики, **без длинной последовательности обязательных текстовых окон**.

## Дизайн

- 7 коротких шагов, по одному понятию и одному предложению:
  Размещение → Экономика → Улучшения → Соседство → Рецепты → Приоритеты → Волны.
- Кнопки «Далее» и «Пропустить» на каждом шаге; последний шаг — «Готово».
- Оверлей только направляет — **никогда не мутирует симуляцию**.
- Показывается **один раз** при первой новой игре (persisted-флаг
  `interface.onboarding_seen` в `SettingsStore`); повторно — через меню («Обучение»).

## API

```gdscript
const Onboarding := preload("res://scripts/ui/onboarding.gd")
Onboarding.STEPS         # [{title, text}] — короткий список шагов
o.start()                # показать с первого шага
o.next()                 # следующий шаг / завершить на последнем
o.finish()               # закрыть + эмитнуть finished
signal finished          # HUD помечает "seen" и сохраняет
```

HUD: `_show_onboarding()` (показ), `_onboarding_finished()` (флаг + flush).
Авто-показ — в `_menu_new_game(...)` при первой игре.

## Запуск

```
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m6_onboarding_test.gd
Godot_v4.7.2-stable_win64.exe --path . --script tests/visual_onboarding.gd -- --out=docs/_shots
```

Полный набор (28 suites) зелёный; скриншот `13_onboarding` в `docs/_shots/`.
