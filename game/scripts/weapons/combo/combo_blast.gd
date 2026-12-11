class_name ComboBlast
extends Node2D
## Визуал AoE-комбо: расширяющееся кольцо + вспышка.
##
## Урон наносит GameWorld.spawn_combo_blast() один раз в момент создания,
## поэтому этот узел живёт только как короткий эффект и не влияет на бой.
## Живёт в мировом слое effects и удаляется через queue_free() после duration.

var alive := true
var radius := 70.0
var duration := 0.45
var color := Color("#ffb347")

var _age := 0.0


func setup(p_position: Vector2, p_radius: float, p_kind: String = "") -> void:
	global_position = p_position
	radius = maxf(p_radius, 1.0)
	color = _color_for(p_kind)
	_age = 0.0
	alive = true
	queue_redraw()


func simulate(dt: float) -> void:
	if not alive:
		return
	_age += maxf(dt, 0.0)
	if _age >= duration:
		alive = false
		return
	queue_redraw()


func _draw() -> void:
	var t := clampf(_age / duration, 0.0, 1.0)
	var current := radius * (0.35 + t * 0.65)
	var alpha := 1.0 - t

	# Заливка и два кольца создают простой «взрыв» без ассетов.
	draw_circle(Vector2.ZERO, current, Color(color.r, color.g, color.b, alpha * 0.12))
	draw_arc(Vector2.ZERO, current, 0.0, TAU, 48, Color(color.r, color.g, color.b, alpha * 0.85), 3.0, true)
	draw_arc(Vector2.ZERO, current * 0.62, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, alpha * 0.45), 1.5, true)
	draw_circle(Vector2.ZERO, 5.0 * (1.0 - t), Color(1.0, 1.0, 1.0, alpha))


func _color_for(kind: String) -> Color:
	match kind:
		"shockwave":
			return Color("#ffd84d")
		"landmine", "big_landmine", "big_cluster_landmine":
			return Color("#ff8a3d")
		"napalm":
			return Color("#ff5b2e")
		"blackhole":
			return Color("#a98bff")
		"laser_clusterbomb", "big_laser_clusterbomb":
			return Color("#55e07a")
		_:
			return Color("#ffb347")
