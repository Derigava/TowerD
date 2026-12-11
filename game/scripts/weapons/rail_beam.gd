class_name WeaponRailBeam
extends Projectile
## RailLaser.as: луч рельсы, пробивающий всех врагов на линии.
##
## AS2 (RailLaser.laserFire):
##   _loc7 = distance / 900;
##   lineTo(dx / _loc7, dy / _loc7);   // луч длиной 900 px по направлению цели
##   lineStyle(sizes[i], beams[i], alphas[i]);
##   sizes = [40, 30, 20, 10, 3], alphas = [20, 30, 40, 50, 75] (%).
## railHurt через 32 мс делает hitTest(x, y, true) — толщина 40 px даёт
## полуширину попадания 20 px.
##
## Урон в порте наносится сразу (по задаче), визуал живёт 125 мс
## (RailLaser.laser_persist).

const BEAM_LENGTH := 900.0
## Внешний луч толщиной 40 px => полуширина зоны попадания.
const HIT_HALF_WIDTH := 20.0
const PERSIST := 0.125
const ALPHAS := [0.20, 0.30, 0.40, 0.50, 0.75]
const SIZES := [40.0, 30.0, 20.0, 10.0, 3.0]

## RailLaser.railGetType: цвета лучей по урону (0xFFFFFF/0x33CC33/0xFF3333/0xFF33FF).
const WHITE := Color("#ffffff")
const GREEN := Color("#33cc33")
const RED := Color("#ff3333")
const MAGENTA := Color("#ff33ff")

var _life := PERSIST
var _end := Vector2.ZERO
var _beam_colors: Array = []
var _world: Node = null


func is_instant() -> bool:
	return true


## GameWorld передаёт себя до setup(), чтобы луч нашёл всех врагов на линии.
func set_world(world: Node) -> void:
	_world = world


func _on_setup(_p_def: Dictionary) -> void:
	_life = PERSIST
	_beam_colors = _tier_colors(damage)
	if target == null or not is_instance_valid(target):
		alive = false
		return

	var direction: Vector2 = (target.global_position - global_position).normalized()
	if direction == Vector2.ZERO:
		alive = false
		return
	_end = direction * BEAM_LENGTH
	_apply_rail_damage()


## railHurt: attackerHit всем, кто попал под луч (hitTest по нарисованной линии).
func _apply_rail_damage() -> void:
	var hit_ids: Dictionary = {}
	var enemies: Variant = _world.get("enemies") if _world != null else null

	if typeof(enemies) == TYPE_ARRAY:
		for enemy in enemies:
			if not is_instance_valid(enemy) or not bool(enemy.get("alive")):
				continue
			if _point_on_beam(enemy.global_position):
				hit_ids[enemy.get_instance_id()] = true
				enemy.take_damage(damage)
	else:
		# Без мира (unit-режим) луч бьёт только основную цель.
		if target != null and is_instance_valid(target) and bool(target.get("alive")):
			hit_ids[target.get_instance_id()] = true
			target.take_damage(damage)

	# Цель могла не попасть в enemies (тестовый двойник) — добиваем один раз.
	if target != null and is_instance_valid(target) and bool(target.get("alive")):
		if not hit_ids.has(target.get_instance_id()):
			target.take_damage(damage)


func _point_on_beam(point: Vector2) -> bool:
	var local := point - global_position
	var closest := Geometry2D.get_closest_point_to_segment(local, Vector2.ZERO, _end)
	return closest.distance_to(local) <= HIT_HALF_WIDTH


func simulate(dt: float) -> void:
	if not alive:
		return
	_life -= maxf(dt, 0.0)
	modulate.a = clampf(_life / PERSIST, 0.0, 1.0)
	if _life <= 0.0:
		alive = false


## railGetType: 5 слоёв луча; цвет зависит от урона.
func _tier_colors(the_damage: float) -> Array:
	if the_damage <= 4000000.0:
		return [WHITE, WHITE, WHITE, WHITE, GREEN]
	if the_damage <= 9000000.0:
		return [WHITE, WHITE, WHITE, GREEN, GREEN]
	if the_damage <= 15000000.0:
		return [WHITE, WHITE, GREEN, GREEN, GREEN]
	if the_damage <= 25000000.0:
		return [WHITE, WHITE, RED, RED, RED]
	return [WHITE, WHITE, WHITE, MAGENTA, MAGENTA]


func _draw() -> void:
	if _beam_colors.size() != SIZES.size():
		return
	for i in SIZES.size():
		var color: Color = _beam_colors[i]
		draw_line(Vector2.ZERO, _end,
			Color(color.r, color.g, color.b, ALPHAS[i]),
			float(SIZES[i]), true)
