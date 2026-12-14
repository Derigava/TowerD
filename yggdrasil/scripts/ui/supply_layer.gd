extends RefCounted

static func exp_texture(h, path: String) -> Texture2D:
	if not h._exp_tex_cache.has(path):
		h._exp_tex_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return h._exp_tex_cache[path] as Texture2D

static func route_screen_point(h, route: Array, progress: float) -> Vector2:
	if route.is_empty():
		return Vector2.ZERO
	if progress <= 0.0:
		return h._w2s(h.Placement.point(route[0]))
	if progress >= float(route.size() - 1):
		return h._w2s(h.Placement.point(route[route.size() - 1]))
	var i: int = int(floor(progress))
	var f: float = progress - float(i)
	var a: Vector2 = h.Placement.point(route[i])
	var b: Vector2 = h.Placement.point(route[i + 1])
	return h._w2s(a.lerp(b, f))

static func draw_supply_preview_world(h) -> void:
	if not h._expedition_field():
		return
	var trees: Variant = h.sim.get("_second_trees")
	if trees is Array:
		for tree_value in trees as Array:
			var tree: Dictionary = tree_value
			var wp: Vector2 = tree.get("point", Vector2.ZERO)
			var sp: Vector2 = h._w2s(wp)
			var ttl: float = float(tree.get("ttl", 0.0))
			h.draw_arc(sp, h._cell * 0.36, 0.0, TAU, 20, Color(0.75, 0.95, 0.45, 0.65), 2.0, true)
			h.draw_line(sp + Vector2(0, h._cell * 0.22), sp + Vector2(0, -h._cell * 0.24), Color(0.84, 0.67, 0.32), 3.0, true)
			h.draw_circle(sp + Vector2(0, -h._cell * 0.26), h._cell * 0.11, Color(0.55, 0.86, 0.42, 0.85))
			h.draw_string(h._font_mono, sp + Vector2(h._cell * 0.42, -h._cell * 0.18), "%.1f" % ttl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, h.C_PAPER)
	if h._supply_mode == "":
		return
	if h._supply_mode in ["last_argument_target", "second_tree"] and not h._supply_point.is_empty():
		var route: Array = h._supply_point.get("route", [])
		var progress: float = float(h._supply_point.get("progress", 0.0))
		var span: float = 1.2 if h._supply_mode == "last_argument_target" else 0.5
		if not route.is_empty():
			var lo: float = clampf(progress - span, 0.0, float(route.size() - 1))
			var hi: float = clampf(progress + span, 0.0, float(route.size() - 1))
			var a: Vector2 = route_screen_point(h, route, lo)
			var b: Vector2 = route_screen_point(h, route, hi)
			var col = Color("ffb35c") if h._supply_mode == "last_argument_target" else Color("79d76a")
			h.draw_line(a, b, Color(col, 0.78), 7.0, true)
			h.draw_arc(b, 8.0, 0.0, TAU, 20, col, 2.0, true)
			var center: Vector2 = route_screen_point(h, route, progress)
			h.draw_circle(center, 6.0, col)
			if h._supply_mode == "last_argument_target":
				h.draw_line(h._cell_center(h._supply_cell), center, Color("ffcf8a"), 2.0, true)
				h.draw_string(h._font_mono, center + Vector2(10, -10), "Последний залп", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, h.C_PAPER)
	if h._supply_mode == "last_argument_cell" or h._supply_mode == "last_argument_target":
		for c in h.sim.towers:
			var t: Dictionary = h.sim.towers[c]
			if h.sim.ATTACKERS.has(String(t.get("id", ""))):
				var p: Vector2 = h._cell_center(c)
				h.draw_arc(p, h._cell * 0.34, 0.0, TAU, 24, Color("ffcf8a") if c == h._supply_cell or h._supply_mode == "last_argument_cell" else Color("ffe29c66"), 2.0, true)
		if h._supply_cell != Vector2i(-1, -1) and h._supply_mode == "last_argument_cell":
			h.draw_arc(h._cell_center(h._supply_cell), h._cell * 0.38, 0.0, TAU, 24, Color("ffcf8a"), 3.0, true)
	if h._supply_mode == "second_tree" and not h._supply_point.is_empty():
		pass
	if h._supply_mode == "giant_ashes" and h._supply_wave >= 0:
		for e in h.sim.enemies:
			if int(e.get("wave", -1)) == h._supply_wave and float(e.get("hp", 0.0)) > 0.0:
				var ep: Vector2 = h._w2s(h.sim._e_pos(e))
				h.draw_arc(ep, h._cell * 0.42, 0.0, TAU, 20, Color("c895ff"), 2.0, true)
	if h._supply_mode == "twin_coin_positions":
		if h._supply_coin_source != Vector2i(-1, -1):
			h.draw_arc(h._cell_center(h._supply_coin_source), h._cell * 0.42, 0.0, TAU, 28, Color("ffcf6a"), 3.0, true)
		for pcell in h._supply_coin_positions:
			var sp2: Vector2 = h._cell_center(pcell)
			var anchor: Texture2D = exp_texture(h, "res://assets/expedition/fx/anchor.svg")
			if anchor != null:
				h.draw_texture_rect(anchor, Rect2(sp2 - Vector2(20, 20), Vector2(40, 40)), false, Color(1.0, 0.86, 0.52, 0.92))
			else:
				h.draw_arc(sp2, h._cell * 0.28, 0.0, TAU, 24, Color("ffcf6a"), 2.0, true)
			h.draw_circle(sp2, h._cell * 0.13, Color(0.85, 0.62, 0.88, 0.7))

static func draw_expedition_world(h) -> void:
	if not h._expedition_field():
		return
	var mirror_on: bool = bool(h.sim.mirror_enabled)
	if mirror_on and bool(h.sim.mirror_axis_set):
		var sa: Vector2 = h._w2s(h.sim.mirror_axis_a)
		var sb: Vector2 = h._w2s(h.sim.mirror_axis_b)
		h.draw_line(sa, sb, Color(0.72, 0.45, 0.96, 0.72), 2.0, true)
		var axis_tex: Texture2D = exp_texture(h, "res://assets/expedition/fx/axis.svg")
		for point in [sa, sb]:
			if axis_tex != null:
				h.draw_texture_rect(axis_tex, Rect2(point - Vector2(18, 18), Vector2(36, 36)), false, Color(0.90, 0.72, 1.0, 0.95))
			else:
				h.draw_circle(point, 6.0, Color("c38bff"))
		var projections: Dictionary = h.sim.mirror_projections()
		for src in projections.keys():
			var proj: Vector2i = projections[src]
			var from: Vector2 = h._cell_center(src)
			var to: Vector2 = h._cell_center(proj)
			h.draw_line(from, to, Color(0.62, 0.39, 0.82, 0.18), 1.0, true)
			h.draw_circle(to, h._cell * 0.24, Color(0.55, 0.30, 0.72, 0.16))
			h.draw_arc(to, h._cell * 0.29, 0.0, TAU, 28, Color("b884ff"), 2.0, true)
			h.draw_arc(to, h._cell * 0.22, 0.0, TAU, 24, Color("e8c56a"), 1.0, true)
	if h._axis_mode and h._axis_pending_a != null:
		var pa: Vector2 = h._w2s(h._axis_pending_a as Vector2)
		h.draw_circle(pa, 7.0, Color("f0c46a"))
		h.draw_arc(pa, 13.0, 0.0, TAU, 20, Color("f0c46a"), 2.0, true)
	draw_supply_preview_world(h)
