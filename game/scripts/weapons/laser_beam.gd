class_name WeaponLaser
extends Projectile
## Луч (LaserEngine): урон применяется мгновенно в _on_setup, узел живёт
## только для отрисовки (laser_persist = 350 мс в AS2) и сам гаснет.
## В game_world такие узлы попадают в effects, а не в projectiles.

const PERSIST := 0.35

## Таблица из LaserEngine.laserGetType: [макс. урон, цвет, толщина].
## Цвета — как в AS2 (0x00FF00, 0xFFFF00, 0xFF0000, 0x660018, 0x2900FF, 0xEE0000).
const TIERS := [
	[50.0, Color("#00ff00"), 1.0],
	[120.0, Color("#00ff00"), 1.0],
	[400.0, Color("#00ff00"), 1.0],
	[1500.0, Color("#ffff00"), 3.0],
	[3900.0, Color("#ffff00"), 3.0],
	[9300.0, Color("#ffff00"), 3.0],
	[19500.0, Color("#ff0000"), 5.0],
	[35000.0, Color("#ff0000"), 5.0],
	[60000.0, Color("#ff0000"), 5.0],
	[100000.0, Color("#660018"), 6.0],
	[200000.0, Color("#660018"), 6.0],
	[400000.0, Color("#660018"), 6.0],
	[750000.0, Color("#ff00ff"), 7.0],
	[900000.0, Color("#ff00ff"), 7.0],
	[1000000.0, Color("#ff00ff"), 7.0],
	[2000000.0, Color("#42dbfb"), 8.0],
	[3000000.0, Color("#42dbfb"), 8.0],
	[4000000.0, Color("#42dbfb"), 8.0],
	[5000000.0, Color("#0000ee"), 9.0],
	[6000000.0, Color("#0000ee"), 9.0],
	[7000000.0, Color("#0000ee"), 9.0],
]

var _life := PERSIST
var _end := Vector2.ZERO
var _width := 1.0


func is_instant() -> bool:
	return true


func _on_setup(_def: Dictionary) -> void:
	_life = PERSIST
	_end = Vector2.ZERO
	if target == null or not is_instance_valid(target):
		alive = false
		return
	_end = target.global_position - global_position
	_apply_tier(damage)
	# Урон сразу: летящего снаряда нет.
	target.take_damage(damage)


func _apply_tier(the_damage: float) -> void:
	for tier in TIERS:
		if the_damage <= float(tier[0]):
			_color = tier[1]
			_width = float(tier[2])
			return
	_color = Color("#ffffff")
	_width = 10.0


func simulate(dt: float) -> void:
	if not alive:
		return
	_life -= maxf(dt, 0.0)
	modulate.a = clampf(_life / PERSIST, 0.0, 1.0)
	if _life <= 0.0:
		alive = false


func _draw() -> void:
	draw_line(Vector2.ZERO, _end, Color(_color.r, _color.g, _color.b, 0.35), _width + 3.0, true)
	draw_line(Vector2.ZERO, _end, _color, _width, true)
	draw_circle(_end, 3.0, Color(_color.r, _color.g, _color.b, 0.8))
