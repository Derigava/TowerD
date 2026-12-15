extends RefCounted
# generated module: mirror_supply.gd

# ---------------------------------------------------------------- mirror axis
static func _apply_axis_dict(_simr, value: Variant) -> void:
	if value is Dictionary:
		var d: Dictionary = value
		if d.has("ax") and d.has("ay") and d.has("bx") and d.has("by"):
			_simr.mirror_axis_a = Vector2(float(d["ax"]), float(d["ay"]))
			_simr.mirror_axis_b = Vector2(float(d["bx"]), float(d["by"]))
			_simr.mirror_axis_set = _simr.mirror_axis_a.distance_squared_to(_simr.mirror_axis_b) > 0.000001
			return
	_simr.mirror_axis_a = Vector2.ZERO
	_simr.mirror_axis_b = Vector2.ZERO
	_simr.mirror_axis_set = false

static func mirror_axis_data(_simr) -> Variant:
	if not _simr.mirror_enabled or not _simr.mirror_axis_set:
		return null
	return {"ax": _simr.mirror_axis_a.x, "ay": _simr.mirror_axis_a.y, "bx": _simr.mirror_axis_b.x, "by": _simr.mirror_axis_b.y}

static func mirror_axis_segment(_simr) -> Array:
	if not _simr.mirror_enabled or not _simr.mirror_axis_set:
		return []
	return [_simr.mirror_axis_a, _simr.mirror_axis_b]

static func set_mirror_axis(_simr, a: Vector2, b: Vector2) -> bool:
	_simr.last_error = ""
	if not _simr.mirror_enabled:
		_simr.last_error = "Зеркало не взято в поход"
		return false
	if not (is_finite(a.x) and is_finite(a.y) and is_finite(b.x) and is_finite(b.y)):
		_simr.last_error = "Некорректные точки оси"
		return false
	if a.distance_squared_to(b) <= 0.000001:
		_simr.last_error = "Точки оси должны различаться"
		return false
	var candidates = [a, b]
	for p in candidates:
		if p.x < 0.0 or p.y < 0.0 or p.x > float(_simr.WIDTH) or p.y > float(_simr.HEIGHT):
			_simr.last_error = "Ось должна проходить в пределах поля"
			return false
	if _simr.expedition_active() and bool(_simr.battle_context.get("started", false)):
		_simr.last_error = "Ось фиксируется после старта первой волны"
		return false
	_simr.mirror_axis_a = a
	_simr.mirror_axis_b = b
	_simr.mirror_axis_set = true
	if _simr.expedition_active():
		_simr.battle_context["axis"] = _simr.mirror_axis_data()
	_simr.revision += 1
	return true

static func clear_mirror_axis(_simr) -> bool:
	_simr.last_error = ""
	if not _simr.mirror_enabled:
		_simr.last_error = "Зеркало не взято в поход"
		return false
	if _simr.expedition_active() and bool(_simr.battle_context.get("started", false)):
		_simr.last_error = "Ось фиксируется после старта первой волны"
		return false
	_simr.mirror_axis_set = false
	_simr.mirror_axis_a = Vector2.ZERO
	_simr.mirror_axis_b = Vector2.ZERO
	if _simr.expedition_active():
		_simr.battle_context["axis"] = null
	_simr.revision += 1
	return true

static func mirror_axis_reflect(_simr, point: Vector2) -> Vector2:
	if not _simr.mirror_axis_set:
		return point
	return _simr.Projections.reflect(_simr.mirror_axis_a, _simr.mirror_axis_b, point)


## Valid participation point of the mirror image for a real tower, or SENTINEL.
## Images never become towers; they only supply a point to links/combos.
static func projection_for(_simr, cell: Vector2i) -> Vector2i:
	if not _simr.mirror_enabled or not _simr.mirror_axis_set or not _simr.towers.has(cell):
		return _simr.SENTINEL
	return _simr.Projections.project_cell(_simr.mirror_axis_a, _simr.mirror_axis_b, cell, Vector2i(_simr.WIDTH, _simr.HEIGHT), _simr.road_strokes, _simr.towers)

static func mirror_projections(_simr) -> Dictionary:
	var out: Dictionary = {}
	if not _simr.mirror_enabled or not _simr.mirror_axis_set:
		return out
	for cell in _simr._sorted_cells():
		var proj: Vector2i = _simr.projection_for(cell)
		if proj != _simr.SENTINEL:
			out[cell] = proj
	return out

static func _link_adjacent(_simr, a: Vector2i, b: Vector2i) -> bool:
	if _simr._adjacent(a, b):
		return true
	var pa: Vector2i = _simr.projection_for(a)
	if pa != _simr.SENTINEL and _simr._adjacent(pa, b):
		return true
	var pb: Vector2i = _simr.projection_for(b)
	if pb != _simr.SENTINEL and _simr._adjacent(a, pb):
		return true
	return false

static func expedition_active(_simr) -> bool:
	return _simr.ExpeditionRules.is_expedition(_simr.battle_context)

static func integrity_cap(_simr) -> int:
	return _simr.ExpeditionRules.integrity_cap(_simr.battle_context)

static func tower_allowed(_simr, id: String) -> bool:
	return _simr.ExpeditionRules.allows_tower(_simr.battle_context, id)

static func attach_allowed(_simr) -> bool:
	return _simr.ExpeditionRules.allows_attach(_simr.battle_context)

static func sell_allowed(_simr) -> bool:
	return _simr.ExpeditionRules.allows_sell(_simr.battle_context)

static func roots_allowed(_simr) -> bool:
	return _simr.ExpeditionRules.allows_roots(_simr.battle_context)


# ---------------------------------------------------------------- supplies
## Nearest point on a real route arm for a world-space tap. The returned
## dictionary is a stable preview/target payload (arm + progress).
static func supply_route_point(_simr, world: Vector2, tolerance: float) -> Dictionary:
	return _simr.Supplies.supply_route_point(_simr, world, tolerance)

static func second_tree_preview(_simr, point: Dictionary) -> Dictionary:
	return _simr.Supplies.second_tree_preview(_simr, point)

static func second_tree_error(_simr, point: Dictionary) -> String:
	return _simr.Supplies.second_tree_error(_simr, point)

static func plant_second_tree(_simr, point: Dictionary) -> bool:
	return _simr.Supplies.plant_second_tree(_simr, point)

static func giant_ashes_sources(_simr) -> Array:
	return _simr.Supplies.giant_ashes_sources(_simr)

static func giant_ashes_error(_simr, wave_no: int) -> String:
	return _simr.Supplies.giant_ashes_error(_simr, wave_no)

static func use_giant_ashes(_simr, wave_no: int) -> bool:
	return _simr.Supplies.use_giant_ashes(_simr, wave_no)


# --- last argument ----------------------------------------------------------
static func last_argument_error(_simr, cell: Vector2i, target: Dictionary) -> String:
	return _simr.Supplies.last_argument_error(_simr, cell, target)

static func last_argument_preview(_simr, cell: Vector2i, target: Dictionary) -> Dictionary:
	return _simr.Supplies.last_argument_preview(_simr, cell, target)

static func use_last_argument(_simr, cell: Vector2i, target: Dictionary) -> bool:
	return _simr.Supplies.use_last_argument(_simr, cell, target)


# --- twin coin --------------------------------------------------------------
static func twin_coin_candidates(_simr) -> Array:
	return _simr.Supplies.twin_coin_candidates(_simr)

static func twin_coin_source(_simr, item_uid: String) -> Vector2i:
	return _simr.Supplies.twin_coin_source(_simr, item_uid)

static func twin_coin_error(_simr, source: Vector2i, positions: Array) -> String:
	return _simr.Supplies.twin_coin_error(_simr, source, positions)

static func use_twin_coin(_simr, item_uid: String, source: Vector2i, positions: Array) -> bool:
	return _simr.Supplies.use_twin_coin(_simr, item_uid, source, positions)

