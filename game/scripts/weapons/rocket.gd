class_name WeaponRocket
extends Projectile
## Ракета (RocketEngine): медленнее пули, 250 px/s, попадание на 8 px.
## Плавный поворот (rotate_speed 270 град/с в AS2) здесь упрощён до
## самонаведения базового Projectile — см. отчёт об отклонениях.

const ROCKET_SPEED := 250.0
const ROCKET_IMPACT_RANGE := 8.0


func _default_speed() -> float:
	return ROCKET_SPEED


func _default_impact_range() -> float:
	return ROCKET_IMPACT_RANGE


func _draw() -> void:
	# Корпус ракеты и «пламя» позади.
	draw_line(Vector2(-9.0, 0.0), Vector2(-3.0, 0.0), Color(1.0, 0.55, 0.2, 0.75), 3.0, true)
	draw_circle(Vector2.ZERO, 5.0, Color(_color.r, _color.g, _color.b, 0.3))
	draw_circle(Vector2.ZERO, 3.5, _color)
	draw_circle(Vector2(1.5, 0.0), 1.4, Color(1.0, 1.0, 1.0, 0.9))
