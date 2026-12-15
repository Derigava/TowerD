extends RefCounted

static func board_backdrop(h) -> void:
	var band = h._board_viewport()
	if h._sky.layer.visible or h.GroveUI.field(h, h._board_backdrop_rect(), Color(0.94, 0.99, 0.96)):
		for i in 12:
			var shade := Color(0.02,0.08,0.05,0.28*pow(1.0-i/12.0,2))
			h.draw_rect(Rect2(band.position+Vector2.DOWN*i*2,Vector2(band.size.x,2)),shade)
			h.draw_rect(Rect2(band.position+Vector2.DOWN*(band.size.y-2-i*2),Vector2(band.size.x,2)),shade)
		return
	# fallback: the carved plate (the S6 language) still fills the band.
	h.draw_style_box(h._sb_panel, band)

static func draw_board(h) -> void:
	if grid_building(h):
		h.draw_rect(h._board.grow(-h.Placement.RADIUS*h._cell),Color(h.C_GOLD,0.48),false,1.0)

static func grid_building(h) -> bool:
	if h._build_type != "" or h._drag_on or h._drag_type != "":
		return true
	if h._attach_src.x >= 0:
		return true
	return false

static func draw_grid(h) -> void:
	var building = grid_building(h)
	var a := 0.13 if building else 0.085
	var c = Color(h.C_GRID.r, h.C_GRID.g, h.C_GRID.b, a)
	for x in range(h._bw + 1):
		var px = h._origin.x + x * h._cell
		h.draw_line(Vector2(px, h._board.position.y), Vector2(px, h._board.end.y), c, 1.0)
	for y in range(h._bh + 1):
		var py = h._origin.y + y * h._cell
		h.draw_line(Vector2(h._board.position.x, py), Vector2(h._board.end.x, py), c, 1.0)

static func road_routes(h) -> Array:
	var routes: Array = []
	if not (h.sim.path as Array).is_empty():
		routes.append(h.sim.path)
	var mid := ""
	if h.sim != null and h.sim is Object:
		var v: Variant = h.sim.get("map_id")
		if v != null:
			mid = String(v)
	if mid != "" and h.Maps.has(mid) and h.Maps.is_fork(mid):
		var m: Dictionary = h.Maps.resolve(mid)
		for arm in range((m.get("branches", []) as Array).size()):
			append_route(h, routes, h.Maps.route_for(m, arm))
	if h.sim != null and h.sim.has_method("route_of"):
		for e in h.sim.enemies:
			var r: Variant = h.sim.route_of(e)
			if r is Array:
				append_route(h, routes, r as Array)
	return routes

static func append_route(h, routes: Array, route: Array) -> void:
	if route.is_empty():
		return
	for known in routes:
		if known == route:
			return
	routes.append(route)

static func road_layout(h) -> Dictionary:
	return h.RoadLayout.build(road_routes(h))

static func road_tiles(h) -> Array:
	return h.RoadLayout.tiles(road_layout(h))

static func draw_path(h) -> void:
	# S5: the road is the full set of walkable cells (Sim.route_cells()), not just
	# sim.path — on a fork the second arm carries enemies and needs its road too.
	# One tile per cell: a shared entrance or merge tail is drawn exactly once.
	var layout: Dictionary = road_layout(h)
	h._forest.prepare(layout,Vector2(h._bw,h._bh))
	h._forest.ground(h,h._origin,h._cell)
	for t in h.RoadLayout.tiles(layout):
		draw_road_tile(h, t as Dictionary)
	if h._settings_store.get_bool("effects","shot_effects"):
		h._world.ground(h,h._origin,h._cell,h._reduced_effects)
	h._forest.foliage(h,h._origin,h._cell,h.sim.towers,0.0 if h._reduced_effects else h._anim_t,grid_building(h),h._world.feet,h._world.pressure)
	if not bool(layout.get("has_route", false)):
		return
	# start / end markers: one entrance, one tree (from the layout, not sim.path).
	var p0 = h._cell_center(layout["entrance"] as Vector2i)
	var rf: Dictionary = h._sprites.rift_draw(p0, h._cell)
	if rf.has("texture"):
		h._world.rift(h,p0,h._cell,h._reduced_effects)
		var r: Rect2 = rf.rect
		r = Rect2(p0+(r.position-p0)*(1+h._world.pressure*0.16),r.size*(1+h._world.pressure*0.16))
		h.draw_texture_rect(rf.texture,r,false,Color.WHITE.lerp(Color("e698ba"),h._world.pressure*0.66))
		draw_motes(h, r.get_center(), Color("df9eb5"), true)
	else:
		h.draw_circle(p0, h._cell * 0.22, h.C_PAPER)
		h._text_c(h._font_mono, p0, "ВХОД", 11, h.C_BG)
	draw_marker_end(h, h._cell_center(layout["exit"] as Vector2i))

static func draw_road_tile(h, t: Dictionary) -> void:
	var c: Vector2i = t["cell"] as Vector2i
	var kind := String(t["kind"])
	if kind == "":
		return
	var base_kind := kind
	if kind == "t_junction":
		var axis: Vector2i = t["axis"] as Vector2i
		base_kind = "horizontal" if axis.x != 0 else "vertical"
	var rd: Dictionary = h._sprites.road_draw(base_kind, h._cell_center(c), h._cell)
	if not rd.has("texture"):
		var r = Rect2(Vector2(c) * h._cell + h._origin, Vector2(h._cell, h._cell))
		h.draw_rect(r, Color(h.C_DEEP.r, h.C_DEEP.g, h.C_DEEP.b, 0.5), true)
		return
	h.draw_texture_rect(rd["texture"], rd["rect"], false,h._sky.road_light)
	if kind == "t_junction":
		draw_road_stub(h, h._cell_center(c), t["stub"] as Vector2i, t["axis"] as Vector2i)

static func draw_road_stub(h, ctr: Vector2, dir: Vector2i, axis: Vector2i) -> void:
	if dir == Vector2i.ZERO:
		return
	var vertical := absi(dir.y) == 1
	var probe: Dictionary = h._sprites.road_draw("vertical" if vertical else "horizontal", ctr, h._cell)
	if not probe.has("texture"):
		return
	var tex: Texture2D = probe["texture"]
	var rect: Rect2 = probe["rect"]
	var s := tex.get_size()
	var edge = h.RoadLayout.ROAD_EDGE
	var src := Rect2()
	var dst := Rect2()
	if dir == Vector2i(0, -1):
		src = Rect2(0, 0, s.x, s.y * edge)
		dst = Rect2(rect.position, Vector2(rect.size.x, rect.size.y * edge))
	elif dir == Vector2i(0, 1):
		src = Rect2(0, s.y * (1.0 - edge), s.x, s.y * edge)
		dst = Rect2(rect.position + Vector2(0, rect.size.y * (1.0 - edge)),
			Vector2(rect.size.x, rect.size.y * edge))
	elif dir == Vector2i(1, 0):
		src = Rect2(s.x * (1.0 - edge), 0, s.x * edge, s.y)
		dst = Rect2(rect.position + Vector2(rect.size.x * (1.0 - edge), 0),
			Vector2(rect.size.x * edge, rect.size.y))
	else:
		src = Rect2(0, 0, s.x * edge, s.y)
		dst = Rect2(rect.position, Vector2(rect.size.x * edge, rect.size.y))
	h.draw_texture_rect_region(tex, dst, src,h._sky.road_light)

static func draw_motes(h, source: Vector2, tint: Color, rising: bool) -> void:
	if h._reduced_effects:
		return
	for i in (11+h._world.stage if rising else roundi(h._world.health*13)):
		var seed = i * 2.39996
		var age = fposmod(seed + h._anim_t * (0.20 + sin(seed) * 0.06), 1.0)
		var offset := Vector2(0.61 * sin(seed) + sin(5 * age + seed) * 0.21, age * 1.65 - 0.68)
		if rising:
			offset.y = -age * 1.4 + 0.18
			offset.x *= 0.73
		var p = source + offset * h._cell
		var alpha := sin(age * PI)
		h.draw_circle(p, h._cell * 0.065, Color(tint, 0.16 * alpha))
		h.draw_circle(p, h._cell * 0.024, Color(tint, alpha))

static func draw_marker_end(h, e: Vector2) -> void:
	var yg: Dictionary = h._sprites.yggdrasil_draw(e, h._cell)
	if yg.has("texture"):
		h._world.tree(h,yg.rect,yg.texture,h._cell,h._reduced_effects)
		draw_motes(h, yg.rect.get_center(), Color("b86838").lerp(Color("ffda77"),h._world.health), false)
		return
	var r = h._cell * 0.26
	var col = h.C_ACCENT
	# diamond crystal = the tree to defend
	var pts := PackedVector2Array([e + Vector2(0, -r), e + Vector2(r, 0), e + Vector2(0, r), e + Vector2(-r, 0)])
	h.draw_colored_polygon(pts, col)
	h.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), h.C_PAPER, 1.5, true)

static func draw_ranges(h) -> void:
	# range of selected tower, or of the tower type being previewed
	if h._selected.x >= 0 and not h._tower_at(h._selected).is_empty():
		draw_range_ring(h, h._selected, float(h.sim.tower_range(h._selected)), h.C_ACCENT)
	elif h._drag_on and h._settings_store.get_bool("effects","range_hint") and h._in_board(h._drag_cell):
		draw_range_ring(h, h._drag_cell,float(h._types().get(h._drag_type,{}).get("range",0)),h.C_ACCENT,true)
	elif h._settings_store.get_bool("effects", "range_hint") and h._build_type != "" and h._in_board(h._hover) and h._tower_at(h._hover).is_empty():
		var info: Dictionary = h._types().get(h._build_type, {})
		draw_range_ring(h, h._hover, float(info.get("range", 0.0)), h.C_ACCENT, true)

static func draw_range_ring(h, c: Vector2i, rng: float, col: Color, ghost: bool = false) -> void:
	if rng <= 0.0:
		return
	var rr = rng * h._cell
	var ctr = h._cell_center(c)
	var gold := Color("ffe29c") if not ghost else Color("c4deb3")
	h.draw_circle(ctr,rr,Color(gold,0.043),true,-1,true)
	for step in 6:
		h.draw_arc(ctr,rr-step*1.7,0,TAU,112,Color(gold,0.11*(1.0-step/6.0)),2,true)
	h.draw_arc(ctr,rr,0,TAU,120,Color(gold,0.7),1.35,true)
	var phase = 0.0 if h._reduced_effects else h._anim_t*0.075
	for i in 16:
		var a := TAU*i/16
		var v := Vector2.from_angle(a)
		var tangent := v.orthogonal()
		var p = ctr+v*rr
		if i%4==0:
			var gem := PackedVector2Array([p-v*7,p+tangent*4,p+v*7,p-tangent*4])
			h.draw_colored_polygon(gem,Color("58391b"))
			gem.append(gem[0])
			h.draw_polyline(gem,gold,1.5,true)
			h.draw_circle(p,1.8,h.C_PAPER)
		else:
			h.draw_line(p-v*3,p+v*2,Color(gold,0.8),1.4,true)
	for j in 4:
		var start = phase+j*PI*0.5
		h.draw_arc(ctr,rr-5,start,start+0.38,18,Color(gold,0.64),1.4,true)
