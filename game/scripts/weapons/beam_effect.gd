class_name BeamEffect
extends Node2D
## Короткий луч для мгновенного оружия (Laser/Spark/Rail).

var from := Vector2.ZERO
var to := Vector2.ZERO
var color := Color("#46d369")
var duration := 0.12
var width := 3.0

var _time_left := 0.0


func setup(p_from: Vector2, p_to: Vector2, p_color: Color, p_duration: float = 0.12, p_width: float = 3.0) -> void:
	from = p_from
	to = p_to
	color = p_color
	duration = maxf(p_duration, 0.01)
	width = p_width
	_time_left = duration
	queue_redraw()


func _process(delta: float) -> void:
	_time_left -= delta
	if _time_left <= 0.0:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var alpha := clampf(_time_left / duration, 0.0, 1.0)
	var c := Color(color.r, color.g, color.b, alpha)
	draw_line(from, to, Color(c.r, c.g, c.b, alpha * 0.25), width * 3.0, true)
	draw_line(from, to, c, width, true)
	draw_circle(to, width * 1.6, Color(c.r, c.g, c.b, alpha * 0.8))
