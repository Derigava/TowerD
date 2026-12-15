extends RefCounted

# ---------------------------------------------------------------- mirror axis
static func _apply_axis_dict(sim, value: Variant) -> void:
	if value is Dictionary:
		var d: Dictionary = value
		if d.has("ax") and d.has("ay") and d.has("bx") and d.has("by"):
			sim.mirror_axis_a = Vector2(float(d["ax"]), float(d["ay"]))
			sim.mirror_axis_b = Vector2(float(d["bx"]), float(d["by"]))
			sim.mirror_axis_set = sim.mirror_axis_a.distance_squared_to(sim.mirror_axis_b) > 0.000001
			return
	sim.mirror_axis_a = Vector2.ZERO
	sim.mirror_axis_b = Vector2.ZERO
	sim.mirror_axis_set = false

static func mirror_axis_data(sim) -> Variant:
	if not sim.mirror_enabled or not sim.mirror_axis_set:
		return null
	return {"ax": sim.mirror_axis_a.x, "ay": sim.mirror_axis_a.y, "bx": sim.mirror_axis_b.x, "by": sim.mirror_axis_b.y}

static func mirror_axis_segment(sim) -> Array:
	if not sim.mirror_enabled or not sim.mirror_axis_set:
		return []
	return [sim.mirror_axis_a, sim.mirror_axis_b]

static func set_mirror_axis(sim, a: Vector2, b: Vector2) -> bool:
	sim.last_error = ""
	if not sim.mirror_enabled:
		sim.last_error = "Зеркало не взято в поход"
		return false
	if not (is_finite(a.x) and is_finite(a.y) and is_finite(b.x) and is_finite(b.y)):
		sim.last_error = "Некорректные точки оси"
		return false
	if a.distance_squared_to(b) <= 0.000001:
		sim.last_error = "Точки оси должны различаться"
		return false
	var candidates = [a, b]
	for p in candidates:
		if p.x < 0.0 or p.y < 0.0 or p.x > float(sim.WIDTH) or p.y > float(sim.HEIGHT):
			sim.last_error = "Ось должна проходить в пределах поля"
			return false
	if expedition_active(sim) and bool(sim.battle_context.get("started", false)):
		sim.last_error = "Ось фиксируется после старта первой волны"
		return false
	sim.mirror_axis_a = a
	sim.mirror_axis_b = b
	sim.mirror_axis_set = true
	if expedition_active(sim):
		sim.battle_context["axis"] = mirror_axis_data(sim)
	sim.revision += 1
	return true

static func clear_mirror_axis(sim) -> bool:
	sim.last_error = ""
	if not sim.mirror_enabled:
		sim.last_error = "Зеркало не взято в поход"
		return false
	if expedition_active(sim) and bool(sim.battle_context.get("started", false)):
		sim.last_error = "Ось фиксируется после старта первой волны"
		return false
	sim.mirror_axis_set = false
	sim.mirror_axis_a = Vector2.ZERO
	sim.mirror_axis_b = Vector2.ZERO
	if expedition_active(sim):
		sim.battle_context["axis"] = null
	sim.revision += 1
	return true

static func mirror_axis_reflect(sim, point: Vector2) -> Vector2:
	if not sim.mirror_axis_set:
		return point
	return sim.Projections.reflect(sim.mirror_axis_a, sim.mirror_axis_b, point)

## Valid participation point of the mirror image for a real tower, or SENTINEL.
## Images never become towers; they only supply a point to links/combos.
static func projection_for(sim, cell: Vector2i) -> Vector2i:
	if not sim.mirror_enabled or not sim.mirror_axis_set or not sim.towers.has(cell):
		return sim.SENTINEL
	return sim.Projections.project_cell(sim.mirror_axis_a, sim.mirror_axis_b, cell, Vector2i(sim.WIDTH, sim.HEIGHT), sim.road_strokes, sim.towers)

static func mirror_projections(sim) -> Dictionary:
	var out: Dictionary = {}
	if not sim.mirror_enabled or not sim.mirror_axis_set:
		return out
	for cell in sim._sorted_cells():
		var proj: Vector2i = projection_for(sim, cell)
		if proj != sim.SENTINEL:
			out[cell] = proj
	return out

static func _link_adjacent(sim, a: Vector2i, b: Vector2i) -> bool:
	if sim._adjacent(a, b):
		return true
	var pa: Vector2i = projection_for(sim, a)
	if pa != sim.SENTINEL and sim._adjacent(pa, b):
		return true
	var pb: Vector2i = projection_for(sim, b)
	if pb != sim.SENTINEL and sim._adjacent(a, pb):
		return true
	return false

static func expedition_active(sim) -> bool:
	return sim.ExpeditionRules.is_expedition(sim.battle_context)

static func integrity_cap(sim) -> int:
	return sim.ExpeditionRules.integrity_cap(sim.battle_context)

static func tower_allowed(sim, id: String) -> bool:
	return sim.ExpeditionRules.allows_tower(sim.battle_context, id)

static func attach_allowed(sim) -> bool:
	return sim.ExpeditionRules.allows_attach(sim.battle_context)

static func sell_allowed(sim) -> bool:
	return sim.ExpeditionRules.allows_sell(sim.battle_context)

static func roots_allowed(sim) -> bool:
	return sim.ExpeditionRules.allows_roots(sim.battle_context)

# ---------------------------------------------------------------- supplies

# --- last argument ----------------------------------------------------------

# --- twin coin --------------------------------------------------------------
