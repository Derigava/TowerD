extends Node2D
## Одноразовая запечка неподвижной основы башни (без турелей/ракетниц) в
## текстуру SubViewport. Анимация и отклик добавляются трансформацией/тоном в HUD,
## поэтому дорогой векторный Parts.draw не повторяется каждый кадр.

const Parts := preload("res://scripts/ui/tower_parts.gd")
const Placement := preload("res://scripts/m2/placement.gd")
const PaintedFx := preload("res://scripts/ui/painted_fx.gd")
const MACHINES := ["turret", "rocket"]

var job: Dictionary = {}

func _draw() -> void:
	if job.is_empty():
		return
	Parts.draw(self, String(job["id"]), job["center"], float(job["cell"]),
		job["hub"], 0.0, 0.0, 0.0, 0.0, Color.WHITE, 0.0, bool(job["learned"]), job["tower"])

static func _track_sig(t: Dictionary) -> String:
	var tr: Dictionary = t.get("track", {})
	return "%d,%d,%d,%d" % [int(t.get("level", 1)), int(tr.get("rate", 1)),
		int(tr.get("damage", 1)), int(tr.get("range", 1))]

static func _px_scale(h) -> float:
	var win: Window = h.get_window()
	if win == null:
		return 1.0
	var vis: Vector2 = h.get_viewport().get_visible_rect().size
	if vis.x <= 0.0:
		return 1.0
	return clampf(float(win.size.x) / vis.x, 1.0, 3.0)

static func _key(h, cell: Vector2i, t: Dictionary, learned: bool) -> String:
	return "%s|%s|%s|%.2f|%.2f" % [String(t.get("id", "")), _track_sig(t), str(learned),
		float(h._cell), _px_scale(h)] + ("|compact" if h._quality < 2 else "")

static func get_baked(h, cell: Vector2i, t: Dictionary):
	var id := String(t.get("id", ""))
	if MACHINES.has(id) or Parts.part(id) == null:
		return null
	var learned: bool = t.get("learned", false) or (h.sim.has_method("special_ready") and h.sim.special_ready(cell))
	var key := _key(h, cell, t, learned)
	var cache: Dictionary = h._tower_bakes
	var baked: Variant = cache.get(key)
	if baked == null:
		return null
	if int(baked["frame"]) == Engine.get_process_frames():
		return null # текстура отрисуется в следующем кадре
	return baked

static func ensure_bakes(h) -> void:
	if h == null or h.sim == null or not h._ok():
		return
	var cache: Dictionary = h._tower_bakes
	var order: Array = h._tower_bakes_order
	var scale := _px_scale(h)
	var wanted := {}
	for cell in h.sim.towers:
		var t: Dictionary = h.sim.towers[cell]
		var id := String(t.get("id", ""))
		if MACHINES.has(id) or Parts.part(id) == null:
			continue
		var learned: bool = t.get("learned", false) or (h.sim.has_method("special_ready") and h.sim.special_ready(cell))
		var key := _key(h, cell, t, learned)
		wanted[key] = true
		if cache.has(key):
			continue
		var box: Vector2 = Vector2(1.9, 1.9) * float(h._cell)
		var center: Vector2 = box * 0.5
		# Bound the render-target footprint at high zoom and high display density.
		var limit := 512.0 if h._quality == 2 else 256.0
		var density := minf(scale, limit / box.x)
		var vp := SubViewport.new()
		vp.size = Vector2i(maxi(8, ceili(box.x * density)), maxi(8, ceili(box.y * density)))
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.gui_disable_input = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		h.add_child(vp)
		var node: Node2D = load("res://scripts/ui/tower_bake.gd").new()
		node.scale = Vector2.ONE * density
		node.job = {
			"id": id,
			"center": center,
			"cell": h._cell * Placement.ART_SCALE,
			"hub": center + PaintedFx.pivot(id) * h._cell,
			"learned": learned,
			"tower": {"track": (t.get("track", {}) as Dictionary).duplicate(), "level": int(t.get("level", 1))},
		}
		vp.add_child(node)
		node.queue_redraw()
		cache[key] = {
			"tex": vp.get_texture(),
			"box": box,
			"cell": h._cell,
			"frame": Engine.get_process_frames(),
			"vp": vp,
			"node": node,
		}
		order.append(key)
	# Чистим только устаревшие ключи и ограничиваем кэш.
	for i in range(order.size() - 1, -1, -1):
		var k: String = String(order[i])
		if not wanted.has(k):
			var old: Dictionary = cache.get(k, {})
			if not old.is_empty() and old.get("vp") != null:
				old["vp"].queue_free()
			cache.erase(k)
			order.remove_at(i)
	while order.size() > 64:
		var k2: String = String(order[0])
		order.remove_at(0)
		var old2: Dictionary = cache.get(k2, {})
		if not old2.is_empty() and old2.get("vp") != null:
			old2["vp"].queue_free()
		cache.erase(k2)
