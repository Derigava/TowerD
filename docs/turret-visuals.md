# Композитные визуалы турелей

`TurretCompositeView` (`game/scripts/visual/turret_composite_view.gd`, сцена
`game/scenes/visual/TurretCompositeView.tscn`) собирает турель из
восстановленных частей:

| Турель | База | Тело | Ноги | Оружие | Rest angle |
|---|---|---|---|---|---|
| Blue | `818` | `819` | `CannonLegs` | `Cannon` | −90° |
| Green | `818` | `853` | — | `Laser` | −90° |
| Red | `818` | `900` | — | `MissileLauncher` | −90° |
| Yellow | `818` | `919` | `ElectricLegs` | `SparkGun` | 0° |

## Координаты и масштаб

- `game/assets/shapes/png/*.png` восстановлены в 2× (`raster_scale: 2`),
  поэтому shape-спрайты масштабируются на `0.5`.
- Origin фигур — центр (818: 32×32, остальные: 33×33 в 66×66), поэтому
  `Sprite2D.centered = true`.
- Ноги/оружие — `AnimatedSprite2D` с `centered = false` и
  `offset = (0, -height/2)`, то есть origin в левом центре: ствол растёт
  вправо из центра турели. В оригинале оружие Blue/Green/Red повёрнуто на
  −90° (ствол вверх), Yellow — 0°.
- Порядок z: база 0 → тело 1 → ноги 2 → оружие 3 (совпадает с depth в SWF).
- `set_aim(angle)` задаёт `weapon.rotation = angle` (0 — вправо); пивот —
  левый центр оружия.

## Проверка

- Оффлайн-композит Blue в ImageMagick: база 818 + тело 819 + CannonLegs +
  Cannon (−90°) совпадает с `TurretBlue` по силуэту (серое кольцо, синий диск,
  крест-ноги, ствол).
- `game/tests/TestTurretComposite.tscn` проверяет части и поворот ствола.

## Ограничения

- Точные 1–2 px offsets не выверены по пикселям; при визуальном прогоне может
  потребоваться подстройка `offset`/`scale`.
- Индикаторы апгрейдов (`TurretUpgradeLevels`) пока рисуются кодом, не
  спрайтами.
- Композит подключается к `Turret.gd`; при отсутствии ассетов остаётся
  процедурный fallback.
