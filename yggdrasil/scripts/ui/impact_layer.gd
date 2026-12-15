extends RefCounted

static func draw_shot_marker(h, s: Dictionary) -> void:
	var v = shot_visual(h, s)
	var col: Color = v["color"]
	var a = h._w2s(s.get("from", Vector2.ZERO))
	var b = h._w2s(s.get("to", Vector2.ZERO))
	match String(v["style"]):
		"disc":
			var r: float = maxf(3.0, float(v["radius"]) * h._cell)
			h.draw_circle(b, r, Color(col.r, col.g, col.b, 0.16))
			h.draw_arc(b, r, 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.7), 2.0, true)
			h.draw_circle(b, 3.0, col)
		"burst":
			var r2: float = maxf(3.0, float(v["radius"]) * h._cell)
			h.draw_circle(b, r2, Color(col.r, col.g, col.b, 0.22))
			h.draw_arc(b, r2, 0.0, TAU, 24, col, 2.0, true)
		"bolt":
			draw_bolt(h, a, b, col)
		"teleport":
			h.draw_dashed_line(a, b, Color(col.r, col.g, col.b, 0.9), float(v["width"]), 10.0, true)
			draw_arrow_head(h, a, b, col)
			h.draw_circle(a, 4.0, col)
			h.draw_circle(b, 4.0, col)
		"resonance":
			# Amplified electric impulse (Резонансный лазер): a bolt plus a bright
			# ring at the struck point, visually distinct from a plain electric shot.
			draw_bolt(h, a, b, col)
			h.draw_arc(b, maxf(4.0, h._cell * 0.28), 0.0, TAU, 28, col, 2.5, true)
			h.draw_circle(b, 4.0, col)
		"line":
			# Обычная турель: постоянной линии нет. Путь читают сияние на вершине,
			# подвижное ядро и брызги попадания (attack_fx); здесь только точка удара,
			# иначе кадры 10 % и 50 % совпадали.
			h.draw_circle(b, 3.0, col)
		_:
			h.draw_line(a, b, Color(col.r, col.g, col.b, 0.85), float(v["width"]), true)
			h.draw_circle(b, 3.0, col)

static func shot_fx_primitives(h, shots: Array) -> Array:
	return h.AttackFx.build(shots, {
		"cell": h._cell,
		"origin": h._origin,
		"reduced": h._reduced_effects,
		"ttl_max": shot_ttl_max(h),
		"max_shots": h.MAX_SHOT_VFX,
		"budget": h.AttackFx.MAX_PRIMITIVES,
		"particles": h.AttackFx.MAX_PARTICLES,
		"color_of": Callable(h, "_shot_color"),
	})

static func shot_ttl_max(h) -> float:
	if h.sim == null:
		return h.AttackFx.DEFAULT_TTL
	var sc = h.sim.get_script()
	while sc != null:
		if sc.has_method("get_script_constant_map"):
			var map: Dictionary = sc.get_script_constant_map()
			if map.has("SHOT_TTL"):
				return maxf(0.0001, float(map["SHOT_TTL"]))
		sc = sc.get_base_script()
	return h.AttackFx.DEFAULT_TTL

static func draw_fx_primitive(h, p: Dictionary) -> void:
	var c: Color = p.get("c", Color.WHITE)
	if c.a <= 0.01:
		return
	match String(p.get("t", "")):
		"line":
			var a: Vector2 = p["a"]
			var b: Vector2 = p["b"]
			if bool(p.get("dash", false)):
				h.draw_dashed_line(a, b, c, float(p.get("w", 1.5)), 8.0, true)
			else:
				h.draw_line(a, b, c, float(p.get("w", 1.5)), true)
		"poly":
			var pts: Array = p.get("pts", [])
			if pts.size() >= 2:
				h.draw_polyline(PackedVector2Array(pts), c, float(p.get("w", 1.5)), true)
		"disc":
			h.draw_circle(p["p"], float(p.get("r", 2.0)), c)
		"ring":
			h.draw_arc(p["p"], float(p.get("r", 3.0)), 0.0, TAU, 24, c,
				float(p.get("w", 1.5)), true)
		"tri":
			var tri: Array = p.get("pts", [])
			if tri.size() == 3:
				h.draw_colored_polygon(PackedVector2Array(tri), c)

static func uses_static_line(h, s: Dictionary) -> bool:
	return String(shot_visual(h, s).get("style", "line")) != "line"

static func shot_visual(h, s: Dictionary) -> Dictionary:
	var kind := String(s.get("kind", "turret"))
	var col = shot_color(h, kind)
	var width := 2.0
	var radius := 0.0
	var style := "line"
	match kind:
		"rocket":
			style = "burst"; width = 3.0; radius = maxf(0.5, float(s.get("radius", 0.9)))
		"curse":
			style = "wavy"; width = 2.0
		"fire":
			style = "disc"; width = 2.0; radius = maxf(1.0, float(s.get("radius", 1.3)))
		"cold":
			style = "shard"; width = 2.5
		"electric":
			style = "bolt"; width = 2.0
		"roots":
			style = "disc"; width = 2.5; radius = maxf(0.8, float(s.get("radius", 1.2)))
		"seeds":
			style = "mine"; width = 2.0
		"portal":
			style = "teleport"; width = 3.0
		"recipe_roots":
			style = "disc"; width = 3.0; radius = maxf(1.0, float(s.get("radius", 1.8)))
		"resonance":
			style = "resonance"; width = 3.0
		_:
			style = "line"; width = 2.0
	return {"kind": kind, "color": col, "width": width, "radius": radius, "style": style}

static func draw_bolt(h, a: Vector2, b: Vector2, col: Color) -> void:
	# A short jagged polyline reads as an electric discharge without a texture.
	var pts := PackedVector2Array()
	var seg := 5
	for i in range(seg + 1):
		var t := float(i) / float(seg)
		var p := a.lerp(b, t)
		if i > 0 and i < seg:
			p += Vector2(0, (1.0 if i % 2 == 0 else -1.0) * maxf(2.0, h._cell * 0.12))
		pts.append(p)
	h.draw_polyline(pts, col, 2.0, true)
	h.draw_circle(b, 3.0, col)

static func draw_arrow_head(h, frm: Vector2, to: Vector2, col: Color) -> void:
	var d := to - frm
	if d.length() < 1.0:
		return
	var n := d.normalized()
	var side := Vector2(-n.y, n.x)
	var tip := frm.lerp(to, 0.6)
	var size = maxf(6.0, h._cell * 0.16)
	h.draw_colored_polygon(PackedVector2Array([tip, tip - n * size + side * size * 0.6, tip - n * size - side * size * 0.6]), col)

static func draw_zones(h) -> void:
	h._active_areas.clear()
	if h.sim.has_method("route_cells"):
		h._fires.prepare(h.sim.road_strokes)
		h._vines.prepare(h.sim.road_strokes,0.0 if h._reduced_effects else h._painted_fx.clock)
		if h.WeatherArt.count(h)>0:
			var road = h.sim.memory.world.road
			for site in road.sites.values():
				if site.has("root"): h._vines.grow(road.point(h.sim,site),0.73,0.87)
	var fx = h.sim.get("_fx")
	if fx == null:
		return
	var zones = fx.get("zones")
	if not (zones is Array):
		return
	draw_painted_zones(h, zones)

static func draw_painted_zones(h, zones: Array) -> void:
	var towers = h.sim.towers if h.sim != null else {}
	var patches := {}
	for z in zones:
		var v = h._painted_fx.zone_visual(z,towers,h._cell,h._origin,h._painted_fx.clock,h._reduced_effects)
		if v.is_empty() or v.alpha <= 0.0:
			continue
		# Reapplications extend the footprint without stacking brightness.
		v.effect = z.get("effect","fire")
		v.world = z.pos
		v.radius = z.radius
		var key := [z.pos,z.radius,v.row,v.effect]
		if not patches.has(key) or patches[key].alpha < v.alpha:
			patches[key] = v
	h._active_areas = patches.values()
	for v in h._active_areas:
		if v.rooted or v.effect in ["sprout","bind"]:
			h._vines.grow(v.world,v.radius,v.alpha)
			continue
		if v.effect=="fire":
			h._fires.burn(v.world,v.radius,v.alpha)
		else:
			h.Magic.zone(h,v.effect,v.center,v.size.x*0.5,h._cell,0.0 if h._reduced_effects else h._painted_fx.clock,v.alpha)
	if not h._fires.burning.is_empty():
		for e in h.sim.enemies:
			h._fires.shade(h._enemy_draw_pos(e))
		h._fires.draw(h,h._origin,h._cell,h._painted_fx.clock,h._reduced_effects)

	var bind := 0.0
	if h.sim.has_method("cast_roots") and h.sim.roots_left>0:
		bind = smoothstep(0,0.16,h.sim.ROOT_DURATION-h.sim.roots_left)*smoothstep(0,0.3,h.sim.roots_left)
	if bind>0 or h._vines.has_growth():
		for e in h.sim.enemies:
			var held := smoothstep(0,0.22,e.get("holds",{}).get("snare",0.0))
			h._vines.catch_at(h._enemy_draw_pos(e),held,bind)
	h._vines.draw_bank(h,h._origin,h._cell,false)
	h.WeatherArt.field(h)

static func draw_mines(h) -> void:
	var fx = h.sim.get("_fx")
	if fx == null:
		return
	var mines = fx.get("mines")
	if not (mines is Array):
		return
	for m in mines:
		var c = h._w2s(m.get("pos", Vector2.ZERO))
		var r = maxf(6.0, h._cell * 0.17)
		if m.get("arming",0)>0:
			r *= 1.0-smoothstep(0.0,0.31,m.arming)
		h.draw_circle(c+Vector2.DOWN*r*0.25,r,Color("231409aa"))
		if m.get("combo",false):
			h.Magic.paint(h,h.Magic.SPIKES,c,r*1.95,0.95)
			if m.has("graft"):
				var letter: String = m.graft[-1]
				h.Magic.paint(h,h.Magic.ELEMENT[letter],c-Vector2(0,r*0.64),r*1.31,0.95)
		else:
			h.draw_texture_rect(h.Parts.part("seeds"),Rect2(c-Vector2.ONE*r,Vector2.ONE*r*2),false)

static func zone_visual(h, z: Dictionary) -> Dictionary:
	var recipe: bool = bool(z.get("recipe", false))
	var col: Color = Color("6ee7a0") if recipe else h.C_ENEMY
	var ttl := float(z.get("ttl", 0.0))
	return {"color": col, "radius": float(z.get("radius", 1.0)), "alpha": clampf(ttl / 2.0, 0.12, 0.5)}

static func mine_visual(h, _m: Dictionary) -> Dictionary:
	return {"color": h.C_OK, "radius": 0.22}

static func shot_color(h, kind: String) -> Color:
	match kind:
		"laser":
			return h.C_PAPER
		"poison", "seeds":
			return h.C_OK
		"fire", "rocket":
			return h.C_ENEMY
		"cold":
			return h.C_ACCENT.lightened(0.25)
		"electric":
			return Color("ffe066")
		"curse":
			return Color("c792ea")
		"roots":
			return h.C_OK.darkened(0.15)
		"portal":
			return Color("8fd3ff")
		"recipe_roots":
			return Color("6ee7a0")
		"resonance":
			return Color("9df0ff")
		_:
			return h.C_ACCENT
