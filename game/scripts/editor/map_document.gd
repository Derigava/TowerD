extends RefCounted
## Документ карты для редактора (M6).
##
## Чистая модель без UI: список waypoint'ов, база, отмена, сериализация
## в формат SaveGame.save_custom_map()/DataRegistry.get_map():
##   { name, base: {x,y}, waypoints: [{x,y}, ...] }
##
## Координаты — игровые пиксели поля 720x480 (1:1 с GameWorld).

const FIELD_SIZE := Vector2(720.0, 480.0)
const MIN_WAYPOINTS := 2
const MIN_POINT_DISTANCE := 1.0
const UNDO_LIMIT := 64

var waypoints: PackedVector2Array = PackedVector2Array()
var base := FIELD_SIZE * 0.5
var has_base := false
var name := ""
var id := ""
## TODO(M6+): mine points не редактируются в UI, но формат уже проносим.
var mine_points: Array = []

var _undo: Array[Dictionary] = []


func reset() -> void:
	waypoints = PackedVector2Array()
	base = FIELD_SIZE * 0.5
	has_base = false
	name = ""
	id = ""
	mine_points = []
	_undo.clear()


func clear_geometry() -> void:
	push_undo()
	waypoints = PackedVector2Array()
	has_base = false
	base = FIELD_SIZE * 0.5


func has_undo() -> bool:
	return not _undo.is_empty()


func push_undo() -> void:
	_undo.append({
		"waypoints": waypoints.duplicate(),
		"base": base,
		"has_base": has_base,
	})
	if _undo.size() > UNDO_LIMIT:
		_undo.remove_at(0)


func undo() -> bool:
	if _undo.is_empty():
		return false
	var snapshot: Dictionary = _undo.pop_back()
	waypoints = snapshot["waypoints"]
	base = snapshot["base"]
	has_base = snapshot["has_base"]
	return true


func clamp_to_field(point: Vector2) -> Vector2:
	return Vector2(
		clampf(point.x, 0.0, FIELD_SIZE.x),
		clampf(point.y, 0.0, FIELD_SIZE.y)
	)


func nearest_waypoint(point: Vector2, radius: float) -> int:
	var best := -1
	var best_distance := radius
	for i in waypoints.size():
		var distance := waypoints[i].distance_to(point)
		if distance <= best_distance:
			best_distance = distance
			best = i
	return best


func is_near_base(point: Vector2, radius: float) -> bool:
	return has_base and base.distance_to(point) <= radius


func add_waypoint(point: Vector2) -> int:
	var p := clamp_to_field(point)
	if _is_duplicate(p):
		return -1
	push_undo()
	waypoints.append(p)
	return waypoints.size() - 1


func insert_waypoint(index: int, point: Vector2) -> int:
	var p := clamp_to_field(point)
	if _is_duplicate(p):
		return -1
	var at := clampi(index, 0, waypoints.size())
	push_undo()
	waypoints.insert(at, p)
	return at


func remove_waypoint(index: int) -> bool:
	if index < 0 or index >= waypoints.size():
		return false
	if waypoints.size() <= MIN_WAYPOINTS:
		return false
	push_undo()
	waypoints.remove_at(index)
	return true


## push_undo=false нужен при перетаскивании: отмена ставится один раз в начале.
func move_waypoint(index: int, point: Vector2, push_history: bool = true) -> bool:
	if index < 0 or index >= waypoints.size():
		return false
	if push_history:
		push_undo()
	waypoints[index] = clamp_to_field(point)
	return true


func set_base(point: Vector2, push_history: bool = true) -> void:
	if push_history:
		push_undo()
	base = clamp_to_field(point)
	has_base = true


func clear_base(push_history: bool = true) -> void:
	if not has_base:
		return
	if push_history:
		push_undo()
	has_base = false


## Индекс сегмента (0-based, между i и i+1), ближайшего к точке.
func closest_segment(point: Vector2, max_distance: float) -> int:
	if waypoints.size() < 2:
		return -1
	var best := -1
	var best_distance := max_distance
	for i in range(waypoints.size() - 1):
		var distance := _distance_to_segment(point, waypoints[i], waypoints[i + 1])
		if distance <= best_distance:
			best_distance = distance
			best = i
	return best


func project_on_segment(index: int, point: Vector2) -> Vector2:
	if index < 0 or index + 1 >= waypoints.size():
		return clamp_to_field(point)
	var a := waypoints[index]
	var b := waypoints[index + 1]
	var ab := b - a
	var length_sq := ab.length_squared()
	if length_sq <= 0.0001:
		return a
	var t := clampf((point - a).dot(ab) / length_sq, 0.0, 1.0)
	return a + ab * t


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if waypoints.size() < MIN_WAYPOINTS:
		errors.append("Add at least %d waypoints." % MIN_WAYPOINTS)
	if not has_base:
		errors.append("Set a base point.")
	for point in waypoints:
		if point.x < 0.0 or point.x > FIELD_SIZE.x or point.y < 0.0 or point.y > FIELD_SIZE.y:
			errors.append("All waypoints must be inside the 720x480 field.")
			break
	if has_base and (base.x < 0.0 or base.x > FIELD_SIZE.x or base.y < 0.0 or base.y > FIELD_SIZE.y):
		errors.append("The base must be inside the 720x480 field.")
	for i in range(1, waypoints.size()):
		if waypoints[i].distance_to(waypoints[i - 1]) < MIN_POINT_DISTANCE:
			errors.append("Waypoints %d and %d overlap." % [i, i + 1])
			break
	return errors


func is_valid() -> bool:
	return validate().is_empty()


func to_dict() -> Dictionary:
	var points: Array = []
	for point in waypoints:
		points.append({"x": _round1(point.x), "y": _round1(point.y)})
	var data := {
		"name": name,
		"base": {"x": _round1(base.x), "y": _round1(base.y)},
		"waypoints": points,
	}
	if not mine_points.is_empty():
		data["mine_points"] = mine_points.duplicate(true)
	return data


## Загружает карту в формате maps.json/SaveGame. base может отсутствовать.
func load_dict(data: Dictionary) -> void:
	waypoints = PackedVector2Array()
	base = FIELD_SIZE * 0.5
	has_base = false
	mine_points = []
	name = String(data.get("name", ""))
	id = String(data.get("id", ""))

	var raw_points: Variant = data.get("waypoints", data.get("road", []))
	if typeof(raw_points) == TYPE_ARRAY:
		for item in raw_points:
			if typeof(item) == TYPE_DICTIONARY:
				waypoints.append(clamp_to_field(Vector2(
					float(item.get("x", 0.0)),
					float(item.get("y", 0.0))
				)))

	var raw_base: Variant = data.get("base", null)
	if typeof(raw_base) == TYPE_DICTIONARY and raw_base.has("x") and raw_base.has("y"):
		base = clamp_to_field(Vector2(float(raw_base["x"]), float(raw_base["y"])))
		has_base = true

	var raw_mines: Variant = data.get("mine_points", [])
	if typeof(raw_mines) == TYPE_ARRAY:
		mine_points = raw_mines.duplicate(true)

	_undo.clear()


func _is_duplicate(point: Vector2) -> bool:
	for existing in waypoints:
		if existing.distance_to(point) < MIN_POINT_DISTANCE:
			return true
	return false


static func _distance_to_segment(point: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var length_sq := ab.length_squared()
	if length_sq <= 0.0001:
		return point.distance_to(a)
	var t := clampf((point - a).dot(ab) / length_sq, 0.0, 1.0)
	return point.distance_to(a + ab * t)


static func _round1(value: float) -> float:
	return snappedf(value, 0.1)
