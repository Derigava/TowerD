class_name RoadPath
extends Node2D
## Дорога (полилиния пути) из RoadManager.as.
##
## Оригинал рисовал путь линией шириной 28 px и использовал его как маску.
## Здесь достаточно геометрии: длина, позиция по расстоянию, прогресс точки.
## Коллизий нет, ввод не перехватывается.

var width := 28.0
var color := Color("#b2855b")
## Точки пути в локальных координатах узла.
var points := PackedVector2Array()

var _cumulative := PackedFloat32Array()  # длина до i-й точки
var _total := 0.0


## Принимает PackedVector2Array или обычный Array из Vector2/{x,y}.
func setup(waypoints, p_width: float = 28.0, p_color: Color = Color("#b2855b")) -> void:
	points = _parse_points(waypoints)
	width = p_width
	color = p_color
	_build_lengths()
	queue_redraw()


## Безопасное приведение входных данных к PackedVector2Array.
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


## Предрасчёт накопленных длин сегментов (в пикселях).
func _build_lengths() -> void:
	var n := points.size()
	_cumulative = PackedFloat32Array()
	_cumulative.resize(n)
	_total = 0.0
	for i in n:
		_cumulative[i] = _total
		if i + 1 < n:
			_total += points[i].distance_to(points[i + 1])


func get_total_length() -> float:
	return _total


## Позиция на пути по пройденному расстоянию (с зажимом в концы).
func position_at(distance: float) -> Vector2:
	var n := points.size()
	if n == 0:
		return Vector2.ZERO
	if n == 1:
		return points[0]
	if _total <= 0.0:
		return points[n - 1]
	var d := clampf(distance, 0.0, _total)
	# Бинарный поиск сегмента, содержащего d.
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
		return points[lo + 1]
	var t := clampf((d - _cumulative[lo]) / seg_len, 0.0, 1.0)
	return points[lo].lerp(points[lo + 1], t)


## Прогресс точки вдоль пути: 0 — начало, 1 — конец.
func progress_at(point: Vector2) -> float:
	if _total <= 0.0 or points.size() < 2:
		return 0.0
	var along := 0.0
	var best := INF
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var ab := b - a
		var len_sq := ab.length_squared()
		var t := 0.0
		if len_sq > 0.0001:
			t = clampf((point - a).dot(ab) / len_sq, 0.0, 1.0)
		var proj := a + ab * t
		var dist_sq := point.distance_squared_to(proj)
		if dist_sq < best:
			best = dist_sq
			along = _cumulative[i] + ab.length() * t
	return clampf(along / _total, 0.0, 1.0)


## Кратчайшее расстояние от точки до полилинии.
func distance_to_path(point: Vector2) -> float:
	if points.is_empty():
		return 0.0
	if points.size() == 1:
		return point.distance_to(points[0])
	var best := INF
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var ab := b - a
		var len_sq := ab.length_squared()
		var t := 0.0
		if len_sq > 0.0001:
			t = clampf((point - a).dot(ab) / len_sq, 0.0, 1.0)
		var proj := a + ab * t
		best = minf(best, point.distance_squared_to(proj))
	return sqrt(best)


func _draw() -> void:
	if points.size() < 2:
		if points.size() == 1:
			draw_circle(points[0], width * 0.5, color)
		return
	# Тёмная окантовка + основной цвет асфальта/земли.
	draw_polyline(points, Color(0.18, 0.15, 0.12, 1.0), width + 4.0, true)
	draw_polyline(points, color, width, true)
