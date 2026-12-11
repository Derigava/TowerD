class_name Projectile
extends Node2D
## Базовый снаряд: самонаведение на цель, урон по достижении.
##
## Оригинальные ShellEngine/LaserEngine/SparkEngine/RocketEngine отличались
## скоростью и обработкой попадания. Общий интерфейс оружия:
##   setup(pos, target, damage, def), simulate(dt), alive, is_instant(),
##   impact_range.
## Наследники (game/scripts/weapons/*.gd) переопределяют скорость, радиус
## попадания и, для мгновенного оружия, применяют урон прямо в _on_setup.

## См. комментарий в turret.gd: preload вместо глобального имени класса.
const EnemyScript := preload("res://scripts/entities/enemy.gd")

var damage := 0.0
## Цель duck-typed (Enemy или тестовый двойник с alive/global_position).
var target = null
var speed := 720.0
## Дистанция, на которой снаряд считается попавшим (impact_range в AS2).
var impact_range := 8.0
var alive := true

var _color := Color("#ffd45a")
var _sprite: AnimatedSprite2D = null


## p_def — словарь башни (цвет, тип оружия).
func setup(p_global_position: Vector2, p_target, p_damage: float, p_def: Dictionary) -> void:
	global_position = p_global_position
	target = p_target
	damage = p_damage
	alive = true
	speed = _default_speed()
	impact_range = _default_impact_range()
	_color = _pick_color(p_def)
	_on_setup(p_def)
	if not is_instant():
		_apply_sprite(p_def)
	queue_redraw()


## Спрайт снаряда по типу оружия (Bullet, Bullet2..9, Rocket...).
func _apply_sprite(p_def: Dictionary) -> void:
	var weapon := String(p_def.get("weapon_type", "Bullet")) if typeof(p_def) == TYPE_DICTIONARY else "Bullet"
	var symbol := SpriteLibrary.find_symbol(weapon)
	if symbol == "":
		symbol = weapon
	var frames: SpriteFrames = SpriteLibrary.get_frames(symbol)
	if frames == null or frames.get_frame_count("default") == 0:
		return
	_sprite = AnimatedSprite2D.new()
	_sprite.centered = true
	_sprite.sprite_frames = frames
	_sprite.play("default")
	add_child(_sprite)


## Виртуальные хуки для наследников-снарядов.
func _default_speed() -> float:
	return 720.0


func _default_impact_range() -> float:
	return 8.0


func _on_setup(_p_def: Dictionary) -> void:
	pass


## true у мгновенного оружия (лазер/искра): урон уже нанесён в _on_setup,
## узел нужен только для визуализации. GameWorld кладёт такие узлы в effects.
func is_instant() -> bool:
	return false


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

	var to_target: Vector2 = target.global_position - global_position
	var dist: float = to_target.length()
	if dist < impact_range:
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
	if _sprite != null:
		return
	draw_circle(Vector2.ZERO, 4.5, Color(_color.r, _color.g, _color.b, 0.25))
	draw_circle(Vector2.ZERO, 3.0, _color)
	draw_circle(Vector2.ZERO, 1.2, Color(1.0, 1.0, 1.0, 0.85))
