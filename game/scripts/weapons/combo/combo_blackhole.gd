class_name ComboBlackHole
extends Node2D
## Чёрная дыра комбо: тянет живых врагов к центру и периодически наносит урон.
##
## TODO(combos): в combo_defaults у blackhole нет поля урона; AS2 убивает
## попавших врагов через AttackerEngine.attackerBlackHoled(). На первом этапе
## урон берётся из blast_damage/bullet_damage (в текущем JSON это 0), а основная
## механика — притяжение по dt. Расход турелей и «поглощение» — следующий этап.

var alive := true
var radius := 80.0
var duration := 2.0
var damage := 0.0
var pull_speed := 180.0

var _age := 0.0
var _damage_timer := 0.0
var _world: Node = null
var _held_enemies: Array = []


func setup(p_world: Node, p_position: Vector2, p_radius: float,
		p_duration: float, p_damage: float) -> void:
	_world = p_world
	global_position = p_position
	radius = maxf(p_radius, 1.0)
	duration = maxf(p_duration, 0.05)
	damage = maxf(p_damage, 0.0)
	_age = 0.0
	_damage_timer = 0.0
	alive = true
	_apply_damage()
	queue_redraw()


func simulate(dt: float) -> void:
	if not alive:
		return
	var step := maxf(dt, 0.0)
	_age += step
	_pull_enemies(step)

	_damage_timer += step
	if _damage_timer >= 0.5:
		_damage_timer = 0.0
		_apply_damage()

	if _age >= duration:
		alive = false
		_release_enemies()
		return
	queue_redraw()


func _release_enemies() -> void:
	for enemy in _held_enemies:
		if is_instance_valid(enemy):
			enemy.held = false
	_held_enemies.clear()


func _pull_enemies(dt: float) -> void:
	if _world == null:
		return
	var list: Variant = _world.get("enemies")
	if typeof(list) != TYPE_ARRAY:
		return
	for enemy in list:
		if not is_instance_valid(enemy) or not enemy.alive:
			continue
		var offset: Vector2 = global_position - enemy.global_position
		var distance := offset.length()
		if distance <= 0.001 or distance > radius:
			continue
		enemy.held = true
		if not _held_enemies.has(enemy):
			_held_enemies.append(enemy)
		var move := minf(pull_speed * dt, distance)
		enemy.global_position += offset / distance * move


func _apply_damage() -> void:
	if damage <= 0.0 or _world == null:
		return
	if _world.has_method("damage_enemies_in_radius"):
		_world.damage_enemies_in_radius(global_position, radius, damage)


func _draw() -> void:
	var t := clampf(_age / duration, 0.0, 1.0)
	var pulse := 0.75 + 0.25 * sin(_age * 12.0)
	var c := Color("#a98bff")
	draw_circle(Vector2.ZERO, radius, Color(c.r, c.g, c.b, 0.08))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(c.r, c.g, c.b, 0.55), 2.0, true)
	draw_circle(Vector2.ZERO, 18.0 * pulse, Color(0.08, 0.03, 0.18, 0.85))
	draw_arc(Vector2.ZERO, 10.0 * pulse, 0.0, TAU, 24, Color(1, 1, 1, 0.65 - t * 0.35), 2.0, true)
