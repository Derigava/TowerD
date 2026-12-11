extends Control
## Поле редактора карт 720x480: сетка, путь, точки, база и ввод мыши.
## Координаты контрола совпадают с игровыми 1:1.

signal changed
signal message(text: String, is_error: bool)

const UITheme = preload("res://scripts/ui/ui_theme.gd")
const MapDocument = preload("res://scripts/editor/map_document.gd")

const DEFAULT_FIELD := Vector2(720.0, 480.0)

const COL_BG := Color(0.055, 0.063, 0.075)
const COL_GRID := Color(0.165, 0.188, 0.227, 0.45)
const COL_GRID_MAJOR := Color(0.235, 0.267, 0.318, 0.65)
const COL_ROAD := Color(0.698, 0.522, 0.357, 0.85)   # #b2855b как в GameWorld
const COL_ROAD_CENTER := Color(0.910, 0.851, 0.749, 0.35)
const COL_POINT := Color(0.878, 0.639, 0.243)        # ACCENT
const COL_POINT_HOVER := Color(1.0, 0.87, 0.60)
const COL_START := Color(0.435, 0.812, 0.592)        # #6fcf97
const COL_BASE := Color(0.498, 0.820, 0.784)         # #7fd1c8
const COL_DANGER := Color(0.851, 0.325, 0.310)

const POINT_RADIUS := 6.0
const HIT_RADIUS := 14.0
const ROAD_WIDTH := 28.0
const BASE_RADIUS := 22.0

var field_size := DEFAULT_FIELD
var grid_size := 20
var snap_enabled := false
var tool := "add"

var _doc = null
var _hover := Vector2(-1.0, -1.0)
var _mouse_inside := false
var _drag_point := -1
var _drag_base := false
var _drag_moved := false


func _ready() -> void:
	custom_minimum_size = field_size
	size = field_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	resized.connect(_on_resized)


func setup(document) -> void:
	_doc = document
	queue_redraw()


func set_tool(new_tool: String) -> void:
	tool = new_tool
	_drag_point = -1
	_drag_base = false
	queue_redraw()


func set_snap(enabled: bool) -> void:
	snap_enabled = enabled
	queue_redraw()


func _on_resized() -> void:
	if size.x > 0.0 and size.y > 0.0:
		field_size = size
	queue_redraw()


## --------------------------------------------------------------- input ----

func _gui_input(event: InputEvent) -> void:
	if _doc == null:
		return
	if event is InputEventMouseMotion:
		_mouse_inside = true
		_hover = _clamp_point(event.position)
		if (_drag_point >= 0 or _drag_base) and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			if not _drag_moved:
				_doc.push_undo()
				_drag_moved = true
			var target := _apply_snap(_hover)
			if _drag_point >= 0:
				_doc.move_waypoint(_drag_point, target, false)
			else:
				_doc.set_base(target, false)
			changed.emit()
		queue_redraw()
		accept_event()
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_mouse_inside = true
			_hover = _clamp_point(event.position)
			_handle_press(event.position)
		else:
			_end_drag()
		queue_redraw()
		accept_event()
		return


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_mouse_inside = false
		if _drag_point < 0 and not _drag_base:
			queue_redraw()


func _handle_press(local_position: Vector2) -> void:
	var point := _clamp_point(local_position)
	var target := _apply_snap(point)
	match tool:
		"add":
			var index: int = _doc.add_waypoint(target)
			if index >= 0:
				message.emit("Waypoint %d added." % (index + 1), false)
				changed.emit()
			else:
				message.emit("A waypoint already exists there.", true)
		"insert":
			var segment: int = _doc.closest_segment(point, HIT_RADIUS)
			if segment >= 0:
				var projected: Vector2 = _doc.project_on_segment(segment, point)
				var index: int = _doc.insert_waypoint(segment + 1, _apply_snap(projected))
				if index >= 0:
					message.emit("Waypoint inserted at #%d." % (index + 1), false)
					changed.emit()
			else:
				message.emit("Click on the road line to insert a waypoint.", true)
		"erase":
			var index: int = _doc.nearest_waypoint(point, HIT_RADIUS)
			if index >= 0:
				if _doc.remove_waypoint(index):
					message.emit("Waypoint %d removed." % (index + 1), false)
					changed.emit()
				else:
					message.emit("A map needs at least 2 waypoints.", true)
			elif _doc.is_near_base(point, HIT_RADIUS):
				_doc.clear_base()
				message.emit("Base removed. Set a new base with the Base tool.", false)
				changed.emit()
			else:
				message.emit("Click a waypoint or the base to erase it.", true)
		"move":
			var index: int = _doc.nearest_waypoint(point, HIT_RADIUS)
			if index >= 0:
				_drag_point = index
				_drag_base = false
				_drag_moved = false
			elif _doc.is_near_base(point, HIT_RADIUS):
				_drag_point = -1
				_drag_base = true
				_drag_moved = false
			else:
				message.emit("Click a waypoint or the base to drag it.", true)
		"base":
			_doc.set_base(target)
			message.emit("Base set. It should sit at the end of the road.", false)
			changed.emit()
		_:
			pass


func _end_drag() -> void:
	if _drag_moved:
		message.emit("Point moved.", false)
		changed.emit()
	_drag_point = -1
	_drag_base = false
	_drag_moved = false


## --------------------------------------------------------------- helpers ---

func _clamp_point(point: Vector2) -> Vector2:
	return Vector2(
		clampf(point.x, 0.0, field_size.x),
		clampf(point.y, 0.0, field_size.y)
	)


func _apply_snap(point: Vector2) -> Vector2:
	var p := _clamp_point(point)
	if not snap_enabled:
		return p
	p.x = clampf(roundf(p.x / float(grid_size)) * float(grid_size), 0.0, field_size.x)
	p.y = clampf(roundf(p.y / float(grid_size)) * float(grid_size), 0.0, field_size.y)
	return p


static func _dist_to_segment(point: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var length_sq := ab.length_squared()
	if length_sq <= 0.0001:
		return point.distance_to(a)
	var t := clampf((point - a).dot(ab) / length_sq, 0.0, 1.0)
	return point.distance_to(a + ab * t)


## ---------------------------------------------------------------- drawing ---

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, field_size), COL_BG)
	_draw_grid()
	draw_rect(Rect2(Vector2.ZERO, field_size), UITheme.BORDER, false, 1.0)

	if _doc == null:
		return

	_draw_road()
	_draw_insert_preview()
	_draw_points()
	_draw_base()
	_draw_labels()


func _draw_grid() -> void:
	var step := float(grid_size)
	if step <= 0.0:
		return
	var x := 0.0
	var column := 0
	while x <= field_size.x + 0.5:
		var major := column % 6 == 0
		draw_line(Vector2(x, 0.0), Vector2(x, field_size.y),
			COL_GRID_MAJOR if major else COL_GRID, 1.0)
		x += step
		column += 1
	var y := 0.0
	var row := 0
	while y <= field_size.y + 0.5:
		var major := row % 6 == 0
		draw_line(Vector2(0.0, y), Vector2(field_size.x, y),
			COL_GRID_MAJOR if major else COL_GRID, 1.0)
		y += step
		row += 1


func _draw_road() -> void:
	var points: PackedVector2Array = _doc.waypoints
	for i in range(points.size() - 1):
		draw_line(points[i], points[i + 1], COL_ROAD, ROAD_WIDTH, true)
	for i in range(points.size() - 1):
		draw_line(points[i], points[i + 1], COL_ROAD_CENTER, 2.0, true)


func _draw_insert_preview() -> void:
	if tool != "insert" or not _mouse_inside:
		return
	var segment: int = _doc.closest_segment(_hover, HIT_RADIUS)
	if segment < 0:
		return
	var a: Vector2 = _doc.waypoints[segment]
	var b: Vector2 = _doc.waypoints[segment + 1]
	draw_line(a, b, Color(UITheme.ACCENT.r, UITheme.ACCENT.g, UITheme.ACCENT.b, 0.35), ROAD_WIDTH + 4.0, true)
	var preview: Vector2 = _apply_snap(_doc.project_on_segment(segment, _hover))
	draw_circle(preview, POINT_RADIUS + 2.0, Color(UITheme.ACCENT.r, UITheme.ACCENT.g, UITheme.ACCENT.b, 0.35))
	draw_arc(preview, POINT_RADIUS + 2.0, 0.0, TAU, 20, UITheme.ACCENT, 2.0, true)


func _draw_points() -> void:
	var points: PackedVector2Array = _doc.waypoints
	var hover_index := -1
	if _mouse_inside and tool in ["move", "erase"]:
		hover_index = _doc.nearest_waypoint(_hover, HIT_RADIUS)

	for i in points.size():
		var point := points[i]
		var active := i == hover_index or i == _drag_point
		var color := COL_POINT_HOVER if active else COL_POINT
		draw_circle(point, POINT_RADIUS + (2.0 if active else 0.0), color)
		draw_arc(point, POINT_RADIUS + (2.0 if active else 0.0), 0.0, TAU, 20,
			Color(0.04, 0.05, 0.06), 1.5, true)
		draw_string(ThemeDB.fallback_font, point + Vector2(POINT_RADIUS + 3.0, -POINT_RADIUS + 1.0),
			str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UITheme.TEXT)

	if not points.is_empty():
		var start := points[0]
		draw_arc(start, 11.0, 0.0, TAU, 24, COL_START, 2.0, true)
		draw_string(ThemeDB.fallback_font, start + Vector2(-18.0, 26.0), "START",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 9, COL_START)


func _draw_base() -> void:
	var color := COL_BASE if _doc.has_base else COL_DANGER
	var alpha := 0.18 if _doc.has_base else 0.10
	draw_circle(_doc.base, BASE_RADIUS, Color(color.r, color.g, color.b, alpha))
	draw_arc(_doc.base, BASE_RADIUS, 0.0, TAU, 32, color, 2.0, true)
	draw_circle(_doc.base, 6.0, color)
	var label := "BASE" if _doc.has_base else "BASE?"
	draw_string(ThemeDB.fallback_font, _doc.base + Vector2(-18.0, BASE_RADIUS + 14.0), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)


func _draw_labels() -> void:
	var hint := "LMB: act  •  Ctrl+Z: undo  •  Ctrl+S: save"
	draw_string(ThemeDB.fallback_font, Vector2(8.0, field_size.y - 8.0), hint,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(UITheme.MUTED.r, UITheme.MUTED.g, UITheme.MUTED.b, 0.7))
	if snap_enabled:
		draw_string(ThemeDB.fallback_font, Vector2(8.0, 14.0), "SNAP %d" % grid_size,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UITheme.ACCENT)
