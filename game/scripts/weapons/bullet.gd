class_name WeaponBullet
extends Projectile
## Пуля (ShellEngine): самонаведение, 900 px/s, попадание на 3 px.
## Используется для weapon_type "Bullet" и его апгрейдов Bullet2..Bullet9.

const SHELL_SPEED := 900.0
const SHELL_IMPACT_RANGE := 3.0


func _default_speed() -> float:
	return SHELL_SPEED


func _default_impact_range() -> float:
	return SHELL_IMPACT_RANGE


func _draw() -> void:
	# Небольшой вытянутый снаряд.
	draw_circle(Vector2.ZERO, 3.5, Color(_color.r, _color.g, _color.b, 0.25))
	draw_line(Vector2(-3.0, 0.0), Vector2(3.0, 0.0), _color, 2.0, true)
	draw_circle(Vector2(2.0, 0.0), 1.5, Color(1.0, 1.0, 1.0, 0.9))
