class_name Turret
extends Node2D
## Башня (Turret.as + TurretBlue/Green/Red/Yellow.as), упрощённая до сути:
## поиск цели в радиусе, поворот ствола, выстрел с интервалом 60/rate секунд.
## Мир (GameWorld) передаётся снаружи и предоставляет find_target/spawn_projectile.

## Ссылка на класс врага через preload, чтобы скрипт парсился и без
## сгенерированного кэша глобальных class_name (первый запуск из CLI).
const EnemyScript := preload("res://scripts/entities/enemy.gd")

var def: Dictionary = {}
## Угол ствола в радианах (совпадает с rotation узла).
var angle := 0.0
var target: EnemyScript = null
var cooldown := 0.0
## Показывать радиус действия (выбор башни в UI).
var selected := false

var _world: Node = null
var _base_color := Color("#9aa4b2")
var _barrel_color := Color("#e8e8e8")


func setup(p_def: Dictionary, p_world: Node) -> void:
	def = p_def.duplicate(true) if typeof(p_def) == TYPE_DICTIONARY else {}
	_world = p_world
	cooldown = 0.0
	target = null
	angle = 0.0
	rotation = 0.0
	_base_color = _parse_color(def.get("color", "#9aa4b2"), Color("#9aa4b2"))
	_barrel_color = _base_color.lightened(0.45)
	queue_redraw()


func simulate(dt: float) -> void:
	if dt <= 0.0:
		return
	cooldown -= dt

	if _world == null or not _world.has_method("find_target"):
		return

	var range := float(def.get("range", 0.0))
	target = _world.find_target(global_position, range, target)

	if target != null and is_instance_valid(target) and target.alive:
		angle = (target.global_position - global_position).angle()
		rotation = angle
	else:
		target = null
		return

	if cooldown <= 0.0:
		var rate := maxf(float(def.get("rate", 0.0)), 0.001)
		# Интервал между выстрелами: 60 / rate секунд (как weapon_rate_msec).
		cooldown = 60.0 / rate
		if _world.has_method("spawn_projectile"):
			_world.spawn_projectile(self, target, float(def.get("damage", 0.0)), def)


func _parse_color(value, fallback: Color) -> Color:
	if typeof(value) == TYPE_COLOR:
		return value
	if typeof(value) == TYPE_STRING:
		return Color(value)
	return fallback


func _draw() -> void:
	# Радиус действия — только у выбранной башни.
	if selected:
		var range := float(def.get("range", 0.0))
		if range > 0.0:
			var fill := Color(_base_color.r, _base_color.g, _base_color.b, 0.15)
			draw_circle(Vector2.ZERO, range, fill)
			draw_arc(Vector2.ZERO, range, 0.0, TAU, 64, Color(_base_color.r, _base_color.g, _base_color.b, 0.55), 1.5, true)

	# Основание.
	draw_circle(Vector2.ZERO, 12.0, _base_color)
	draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 24, Color(0.05, 0.05, 0.07, 0.9), 2.0, true)
	draw_circle(Vector2.ZERO, 4.0, _base_color.lightened(0.35))
	# Ствол смотрит по локальной оси +X, узел повёрнут на angle.
	draw_line(Vector2.ZERO, Vector2(18.0, 0.0), _barrel_color, 4.0, true)
