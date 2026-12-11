class_name Enemy
extends Node2D
## Атакующий (Attacker0..8) в упрощённом виде.
##
## Оригинальный AttackerEngine двигал юнит по списку путевых точек и уменьшал
## энергетическое здоровье при попаданиях. Здесь та же модель по пикселям.

signal died(enemy)
signal reached_base(enemy)

var alive := true
## Удерживается комбо (чёрная дыра): путь не двигает юнита, пока эффект активен.
var held := false
## Пройденное расстояние в пикселях (для таргетинга "first").
var progress := 0.0

var hp := 1.0
var max_hp := 1.0
var speed := 60.0
var bounty := 1
var type_index := 0

var _points := PackedVector2Array()
var _cumulative := PackedFloat32Array()
var _total := 0.0
var _tint := Color("#d05a5a")
var _sprite: AnimatedSprite2D = null


func setup(p_type_index: int, p_hp: float, p_speed: float, p_bounty: int, p_waypoints) -> void:
	type_index = p_type_index
	hp = p_hp
	max_hp = p_hp
	speed = p_speed
	bounty = p_bounty
	alive = true
	progress = 0.0
	_points = _parse_points(p_waypoints)
	_build_lengths()
	_tint = _type_color(type_index)
	_apply_sprite()
	if not _points.is_empty():
		global_position = _points[0]
	queue_redraw()


## Спрайт врага из манифеста (Attacker0..8). Если символа нет — рисуем круг.
func _apply_sprite() -> void:
	var symbol := "Attacker%d" % type_index
	var frames: SpriteFrames = SpriteLibrary.get_frames(symbol)
	if frames == null or frames.get_frame_count("default") == 0:
		if _sprite != null:
			_sprite.queue_free()
			_sprite = null
		return
	if _sprite == null:
		_sprite = AnimatedSprite2D.new()
		_sprite.centered = true
		add_child(_sprite)
	_sprite.sprite_frames = frames
	_sprite.play("default")


func _parse_points(source) -> PackedVector2Array:
	var out := PackedVector2Array()
	if source == null:
		return out
	if typeof(source) == TYPE_PACKED_VECTOR2_ARRAY:
		return (source as PackedVector2Array).duplicate()
	if typeof(source) == TYPE_ARRAY:
		for item in source:
			if typeof(item) == TYPE_VECTOR2:
				out.append(item)
			elif typeof(item) == TYPE_DICTIONARY:
				out.append(Vector2(float(item.get("x", 0.0)), float(item.get("y", 0.0))))
			elif typeof(item) == TYPE_ARRAY and (item as Array).size() >= 2:
				out.append(Vector2(float(item[0]), float(item[1])))
	return out


func _build_lengths() -> void:
	var n := _points.size()
	_cumulative = PackedFloat32Array()
	_cumulative.resize(n)
	_total = 0.0
	for i in n:
		_cumulative[i] = _total
		if i + 1 < n:
			_total += _points[i].distance_to(_points[i + 1])


## Движение по маршруту. progress — пройденные пиксели.
func simulate(dt: float) -> void:
	if not alive:
		return
	if held:
		return
	if _points.is_empty():
		_reach_base()
		return
	if dt <= 0.0:
		return
	progress = minf(progress + maxf(speed, 0.0) * dt, _total)
	global_position = _position_at(progress)
	if progress >= _total - 0.0001:
		_reach_base()


## Дошёл до конца пути: сигнал + выключение. Вызывается один раз.
func _reach_base() -> void:
	if not alive:
		return
	progress = _total
	if not _points.is_empty():
		global_position = _points[_points.size() - 1]
	alive = false
	reached_base.emit(self)


func take_damage(amount: float) -> void:
	if not alive:
		return
	hp = maxf(hp - maxf(amount, 0.0), 0.0)
	queue_redraw()
	if hp <= 0.0:
		alive = false
		died.emit(self)


func _position_at(distance: float) -> Vector2:
	var n := _points.size()
	if n == 0:
		return global_position
	if n == 1:
		return _points[0]
	var d := clampf(distance, 0.0, _total)
	var lo := 0
	var hi := n - 1
	while lo + 1 < hi:
		var mid := (lo + hi) >> 1
		if _cumulative[mid] <= d:
			lo = mid
		else:
			hi = mid
	var seg_len := _cumulative[lo + 1] - _cumulative[lo]
	if seg_len <= 0.0001:
		return _points[lo + 1]
	var t := clampf((d - _cumulative[lo]) / seg_len, 0.0, 1.0)
	return _points[lo].lerp(_points[lo + 1], t)


func _type_color(index: int) -> Color:
	var palette := [
		Color("#d05a5a"),
		Color("#d08a4a"),
		Color("#c9c24a"),
		Color("#68b85a"),
		Color("#4ab0a0"),
		Color("#4a86c9"),
		Color("#7a6ad0"),
		Color("#b45ac0"),
		Color("#c94a8a"),
	]
	return palette[posmod(index, palette.size())]


func _draw() -> void:
	# При наличии спрайта рисуем только полоску здоровья.
	if _sprite == null:
		draw_circle(Vector2.ZERO, 7.0, _tint)
		draw_arc(Vector2.ZERO, 7.0, 0.0, TAU, 14, Color(0.08, 0.08, 0.1, 0.9), 1.5, true)
	if max_hp > 0.0:
		var ratio := clampf(hp / max_hp, 0.0, 1.0)
		var bar_y := -14.0 if _sprite == null else -20.0
		var bar := Rect2(-8.0, bar_y, 16.0, 3.0)
		draw_rect(bar, Color(0.05, 0.05, 0.06, 0.75))
		var fill_color := Color(0.85, 0.25, 0.25).lerp(Color(0.3, 0.85, 0.35), ratio)
		draw_rect(Rect2(-8.0, bar_y, 16.0 * ratio, 3.0), fill_color)
