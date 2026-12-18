extends RefCounted
## One projection per HUD. Pose tracking publishes a fresh dictionary each
## simulation refresh. Camera changes can invalidate it between physics ticks.
const ActorArt := preload("res://scripts/ui/actor_art.gd")
const Placement := preload("res://scripts/m2/placement.gd")
var _poses: Dictionary = {}
var _origin := Vector2.INF
var _cell := -1.0
var _revision := -1
var _tower_keys: Array = []
var ordered: Array = []
var _points := PackedVector2Array()
var _uv := PackedVector2Array()
var _indices := PackedInt32Array()
var _shade := PackedColorArray([Color(0, 0, 0, 0.28)])

func towers(sim) -> Array:
	if _revision != sim.revision or _tower_keys.size() != sim.towers.size():
		_revision = sim.revision
		_tower_keys = sim.towers.keys()
		_tower_keys.sort_custom(func(a,b): return Placement.point(a).y < Placement.point(b).y)
	return _tower_keys

func _resize(count: int) -> void:
	_points.resize(count * 4)
	var old := _uv.size() >> 2
	_uv.resize(count * 4)
	_indices.resize(count * 6)
	for i in range(old, count):
		var k := i * 4
		_uv[k] = Vector2.ZERO
		_uv[k+1] = Vector2.RIGHT
		_uv[k+2] = Vector2.ONE
		_uv[k+3] = Vector2.DOWN
		var j := i * 6
		_indices[j] = k
		_indices[j+1] = k+1
		_indices[j+2] = k+2
		_indices[j+3] = k
		_indices[j+4] = k+2
		_indices[j+5] = k+3

func prepare(h) -> void:
	var enemies: Array = h.sim.enemies
	if is_same(_poses, h._prev_enemy_pos) and _origin == h._origin and _cell == h._cell \
			and ordered.size() == enemies.size() and _poses.size() == enemies.size():
		return
	if _cell != h._cell:
		_enemy_geom_cache.clear()
	_cell = h._cell
	_origin = h._origin
	_poses = h._prev_enemy_pos
	ordered.clear()
	if _points.size() != enemies.size() * 4:
		_resize(enemies.size())
	var i := 0
	for e: Dictionary in enemies:
		var pose: Dictionary = _poses.get(e.id, {})
		var pos: Vector2 = pose.pos if not pose.is_empty() else h._enemy_draw_pos(e)
		var form: String = pose.form if not pose.is_empty() else h._enemy_form(e)
		var scale: float = pose.scale if not pose.is_empty() else h._actor_scale(e, form)
		var g := _enemy_geom(form, _cell * scale)
		var p := _origin + pos * _cell
		ordered.append({"actor": e, "pose": pose, "point": p, "geom": g, "form": form,
			"warden": e.has("warden")})
		var center := p + Vector2(0, g.shadow_y)
		var extent := Vector2(g.shadow_rx, g.shadow_ry) * 1.45
		_points[i] = center - extent
		_points[i+1] = center + Vector2(extent.x, -extent.y)
		_points[i+2] = center + extent
		_points[i+3] = center + Vector2(-extent.x, extent.y)
		i += 4
	ordered.sort_custom(func(a: Dictionary, b: Dictionary):
		return b.warden if a.warden != b.warden else a.point.y < b.point.y)

func shadows(canvas: CanvasItem, texture: Texture2D) -> void:
	if not _indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _indices,
			_points, _shade, _uv, PackedInt32Array(), PackedFloat32Array(), texture.get_rid())

var _enemy_geom_cache: Dictionary = {}

func _enemy_geom(form: String, unit: float) -> Dictionary:
	var variants: Dictionary = _enemy_geom_cache.get_or_add(form, {})
	var cached: Variant = variants.get(unit)
	if cached != null:
		return cached
	var s_val: float = ActorArt.enemy_scale(form, unit)
	var content: Rect2 = ActorArt.enemy_content(form)
	var pivot: Vector2 = ActorArt.ENEMY_PIVOT
	var body_size: Vector2 = content.size * s_val
	var body_off: Vector2 = -pivot * s_val + content.position * s_val
	var bar_w: float = clampf(unit * 0.39, 13.0, 35.0)
	var bar_h: float = clampf(unit * 0.066, 3.0, 4.0)
	var shadow_rx: float = maxf(4.0, body_size.x * 0.40)
	var g := {
		"body_size": body_size,
		"body_off": body_off,
		"hp_bar": Rect2(0.0, 0.0, bar_w, bar_h),
		"hp_y": body_off.y - ActorArt.HP_GAP - bar_h,
		"shadow_rx": shadow_rx,
		"shadow_ry": shadow_rx * 0.32,
		"shadow_y": unit * 0.06,
		"unit": unit,
	}
	variants[unit] = g
	return g
