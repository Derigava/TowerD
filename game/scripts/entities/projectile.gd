class_name Projectile
extends Node2D
## Снаряд: самонаведение на цель, урон по достижении.
##
## Оригинальные ShellEngine/LaserEngine/SparkEngine/RocketEngine отличались
## скоростью и обработкой попадания; здесь общая упрощённая модель.

## См. комментарий в turret.gd: preload вместо глобального имени класса.
const EnemyScript := preload("res://scripts/entities/enemy.gd")

var damage := 0.0
var target: EnemyScript = null
var speed := 720.0
var alive := true

var _color := Color("#ffd45a")


## p_def — словарь башни (цвет, тип оружия).
func setup(p_global_position: Vector2, p_target: Enemy, p_damage: float, p_def: Dictionary) -> void:
	global_position = p_global_position
	target = p_target
	damage = p_damage
	alive = true
	_color = _pick_color(p_def)
	queue_redraw()


func _pick_color(p_def: Dictionary) -> Color:
	if typeof(p_def) == TYPE_DICTIONARY:
		var c: Variant = p_def.get("color", null)
		if typeof(c) == TYPE_COLOR:
			return c
		if typeof(c) == TYPE_STRING:
			return Color(c)
		var weapon := String(p_def.get("weapon_type", "Bullet"))
		match weapon:
			"LaserBeam":
				return Color("#46d369")
			"Rocket":
				return Color("#e05353")
			"Spark":
				return Color("#f2c94c")
			_:
				return Color("#ffd45a")
	return Color("#ffd45a")


func simulate(dt: float) -> void:
	if not alive:
		return
	# Цель уничтожена/освобождена — снаряд пропадает.
	if target == null or not is_instance_valid(target) or not target.alive:
		alive = false
		return

	var to_target := target.global_position - global_position
	var dist := to_target.length()
	if dist < 8.0:
		_hit()
		return

	var step := maxf(speed, 0.0) * maxf(dt, 0.0)
	if step <= 0.0:
		return
	if step >= dist:
		global_position = target.global_position
		_hit()
		return

	global_position += to_target / dist * step
	rotation = to_target.angle()


func _hit() -> void:
	if not alive:
		return
	alive = false
	if target != null and is_instance_valid(target):
		target.take_damage(damage)


func _draw() -> void:
	draw_circle(Vector2.ZERO, 4.5, Color(_color.r, _color.g, _color.b, 0.25))
	draw_circle(Vector2.ZERO, 3.0, _color)
	draw_circle(Vector2.ZERO, 1.2, Color(1.0, 1.0, 1.0, 0.85))
