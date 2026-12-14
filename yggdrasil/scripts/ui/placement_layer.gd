extends RefCounted

static func draw_placement(h, c: Vector2i,id: String,ink: Color) -> void:
	var center = h._cell_center(c)
	for other in h.sim.towers:
		if h.Placement.near(c,other) and not (id=="laser" and h.sim.towers[other].id=="laser"):
			h.draw_line(center,h._cell_center(other),Color(ink,0.65),1.5,true)
	# Indicate the actual curb nearest the cursor, including bends.
	if h.sim.has_method("route_cells"):
		var world = h.Placement.point(c)
		var nearest = h.Placement.nearest_road(world,h.sim.road_strokes,h.Placement.CLEARANCE+0.28)
		if nearest.is_finite() and world != nearest:
			var outward = nearest.direction_to(world)
			var edge = h._w2s(nearest+outward*h.RoadLayout.BAND*0.5)
			var tangent = outward.orthogonal()*h._cell*0.15
			h.draw_line(edge-tangent,edge+tangent,ink,2.0,true)
			h.draw_line(edge,center-outward*h._cell*h.Placement.RADIUS,ink,1.6,true)
	h.draw_circle(center,h._cell*h.Placement.RADIUS,Color(ink,0.16))
	h.draw_arc(center,h._cell*h.Placement.RADIUS,0,TAU,36,ink,2,true)
	h.Parts.draw(h,id,center,h._cell*h.Placement.ART_SCALE,center+h.PaintedFx.pivot(id)*h._cell,0,0,0,0,Color(1,1,1,0.72))

static func draw_preview(h) -> void:
	if h.sim.has_method("try_combo"):
		preload("res://scripts/ui/crossing_hint.gd").draw(h)
	# 1.0.1 drag & drop ghost: follows the pointer, tinted valid/invalid with the
	# refusal reason drawn on the cell.
	if h._drag_on:
		draw_drag_ghost(h)
	# ghost of tower being placed (tap-select path)
	if h._build_type != "" and h._in_board(h._hover) and h._tower_at(h._hover).is_empty():
		var ctr = h._cell_center(h._hover)
		var s = h._cell * 0.74
		var rect := Rect2(ctr - Vector2(s, s) * 0.5, Vector2(s, s))
		var ok: bool = h.sim.buildable(h._hover)
		if h.sim.has_method("build_error"):
			ok = ok and String(h.sim.build_error(h._hover, h._build_type)) == ""
		var col = h.C_HEALTH if ok else h.C_ENEMY
		draw_placement(h, h._hover,h._build_type,col)
	# portal guidance (§7, §11.3; 1.0.1: allowed cells + direction + refusal reason)
	if h._build_type == "portal" or (h._drag_on and h._drag_type=="portal"):
		draw_portal_guidance(h)
	# attach preview line
	if h._attach_src.x >= 0:
		var a = h._cell_center(h._attach_src)
		var b = h._pointer if not h._in_board(h._hover) else h._cell_center(h._hover)
		var col = h.C_ACCENT
		var valid := false
		if h._in_board(h._hover) and not h._tower_at(h._hover).is_empty():
			valid = String(h.sim.attach_error(h._attach_src, h._hover)) == ""
			col = h.C_OK if valid else h.C_ENEMY
		h.draw_dashed_line(a, b, col, 2.5, 8.0, true)
		# highlight candidate hosts
		for k in h.sim.towers.keys():
			var cell := k as Vector2i
			if cell == h._attach_src:
				continue
			if String(h.sim.attach_error(h._attach_src, cell)) == "":
				var hr = Rect2(h._cell_center(cell) - Vector2.ONE*h._cell*0.5, Vector2(h._cell, h._cell)).grow(-4)
				h.draw_rect(hr, Color(h.C_OK.r, h.C_OK.g, h.C_OK.b, 0.12), true)
				h.draw_rect(hr, h.C_OK, false, 3.0)

static func draw_built_portals(h) -> void:
	if not h._ok():
		return
	if not h.sim.has_method("portal_endpoints"):
		return
	for k in h.sim.towers.keys():
		var cell := k as Vector2i
		if String((h.sim.towers[k] as Dictionary).get("id", "")) != "portal":
			continue
		var ep = portal_endpoints(h, cell)
		if ep.is_empty() or String(ep.get("error", "")) != "":
			continue
		draw_gate(h, ep,h._selected==cell,false)

static func draw_gate(h, ep: Dictionary,arrows: bool,preview: bool) -> void:
	var anchors := {}
	for trace: PackedVector2Array in ep.traces:
		if trace.size()<2:
			continue
		var path = h._routes.on_road(trace,h.sim.road_strokes)
		if arrows:
			h._routes.trace(h,path,0.0 if h._reduced_effects else h._anim_t,0.95)
		anchors[path[0]] = true
		anchors[path[-1]] = false
	# A shared entrance at a fork can have two different exits.
	for point in anchors:
		var entry: bool = anchors[point]
		var center = h._w2s(point)
		var dial = h._sprites.tex("rift.entry" if entry else "rift.exit")
		if dial!=null:
			h.draw_texture_rect(dial,portal_dial_rect(h, dial,center,h._cell),false,Color(1,0.89,0.80))
		if preview or dial==null:
			var label := "ВХОД" if entry else "ВЫХОД"
			var offset = h._cell*0.42+8
			if center.y-offset<h._board_viewport().position.y+8:
				offset = -h._cell*0.25-10
			var mid = center-Vector2(0,offset)
			var size := Vector2(48 if entry else 54,17)
			var box := Rect2(mid-size*0.5,size)
			h.draw_rect(box,Color("24160dea"))
			h.draw_rect(box,Color("ad8849"),false,1)
			h._text_c(h._font_head,mid,label,12,Color("ffda98" if entry else "d7e5ac"))

static func portal_dial_rect(h, t: Texture2D, center: Vector2, cell_px: float) -> Rect2:
	var s := t.get_size()
	var k := cell_px / 96.0
	var kscale := 0.16 * k
	var kpivot := Vector2(194, 282) * kscale
	var ksize := s * kscale
	return Rect2(center - kpivot, ksize)

static func draw_drag_ghost(h) -> void:
	if not h._in_board(h._drag_cell):
		return
	var ctr = h._cell_center(h._drag_cell)
	var s = h._cell * 0.74
	var rect := Rect2(ctr - Vector2(s, s) * 0.5, Vector2(s, s))
	var ok: bool = h.sim.buildable(h._drag_cell)
	if h.sim.has_method("build_error"):
		ok = ok and String(h.sim.build_error(h._drag_cell, h._drag_type)) == ""
	var col = h.C_HEALTH if ok else h.C_ENEMY
	draw_placement(h, h._drag_cell,h._drag_type,col)
	# a small label follows the pointer so the payload is always legible
	var tag = h._type_name(h._drag_type)
	h.draw_string(h._font_mono, h._drag_pos + Vector2(14, -10), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, h.C_PAPER)
	if not ok:
		h._text_c(h._font_mono, ctr + Vector2(0, h._cell * 0.72), h._build_message(h._drag_cell, h._drag_type), 11, h.C_ENEMY)

static func draw_portal_guidance(h) -> void:
	if not h._ok():
		return
	var cell = h._drag_cell if h._drag_on else h._hover
	if h._in_board(cell):
		draw_portal_preview(h, cell)

static func portal_allowed_cells(h) -> Array:
	var out: Array = []
	if not h._ok():
		return out
	for y in range(h._bh):
		for x in range(h._bw):
			var cell := Vector2i(x, y)
			if not h._tower_at(cell).is_empty():
				continue
			if portal_reason(h, cell) == "":
				out.append(cell)
	return out

static func portal_reason(h, cell: Vector2i) -> String:
	if not h._ok():
		return ""
	if h.sim.has_method("build_error"):
		var e = String(h.sim.build_error(cell, "portal"))
		if e != "":
			return e
	if h.sim.has_method("portal_preview"):
		return String(h.sim.portal_preview(cell).get("error", ""))
	return ""

static func portal_endpoints(h, cell: Vector2i) -> Dictionary:
	if not (h._ok() and h.sim.has_method("portal_endpoints")):
		return {}
	var pv = h.sim.portal_endpoints(cell)
	if not (pv is Dictionary):
		return {}
	return normalise_portal_anchor(h, pv)

static func normalise_portal_anchor(h, pv: Dictionary) -> Dictionary:
	var points: PackedVector2Array = pv.get("points",PackedVector2Array())
	var entry = portal_cell(h, pv.get("entry",null))
	var exit = portal_cell(h, pv.get("exit",null))
	if points.size()>=2:
		entry = h.Placement.key(points[0])
		exit = h.Placement.key(points[-1])
	elif entry.x>=0 and exit.x>=0:
		points = PackedVector2Array([h.Placement.point(entry),h.Placement.point(exit)])
	return {"entry_cell":entry,"exit_cell":exit,"points":points,"traces":pv.get("traces",[points]),"error":String(pv.get("error",""))}

static func draw_portal_preview(h, cell: Vector2i) -> void:
	if not (h._ok() and h.sim.has_method("portal_preview")):
		return
	var pv: Dictionary = h.sim.portal_preview(cell)
	var err := String(pv.get("error", ""))
	if err != "":
		var hr = Rect2(h._cell_center(cell) - Vector2.ONE*h._cell*0.5, Vector2(h._cell, h._cell)).grow(-3)
		h.draw_rect(hr, Color(h.C_ENEMY.r, h.C_ENEMY.g, h.C_ENEMY.b, 0.12), true)
		h.draw_rect(hr, h.C_ENEMY, false, 2.0)
		h._text_c(h._font_mono, h._cell_center(cell) + Vector2(0, h._cell * 0.7), err, 11, h.C_ENEMY)
		return
	var ep = normalise_portal_anchor(h, pv)
	draw_gate(h, ep,true,true)

static func portal_cell(h, v) -> Vector2i:
	# entry/exit may be a path index (int) or an explicit cell (Vector2i).
	if v is Vector2i:
		return v
	if v is int or v is float:
		var idx := int(v)
		if h._ok() and idx >= 0 and idx < h.sim.path.size():
			return h.sim.path[idx] as Vector2i
	return Vector2i(-1, -1)
