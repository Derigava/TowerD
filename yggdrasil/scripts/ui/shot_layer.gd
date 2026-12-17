extends RefCounted

static func draw_combo(h, event: Dictionary) -> void:
	if event.code[0] in ["R","T","S","I","B","G","Y","P"]:
		return # The object on the board carries its own impact.
	var id: String = h.Combos.TYPES[event.code[0]]
	var age: float = event.age
	var p = h._w2s(event.to+h.PaintedFx.HIT_OFFSET)
	var start = h._w2s(h.PaintedFx.muzzle(id,event.from,event.to))
	var onset = 0.0 if h._reduced_effects else h._bonds.Chorus.IMPACT
	var t = (age-onset)/0.83
	if t<=0 or t>=1:
		return
	var hits := PackedVector2Array()
	for i in mini(event.targets.size(),4 if h._bonds.quiet else 7):
		var point: Vector2 = h._victim_points.get(event.targets[i],h._w2s(event.hits[i]+h.PaintedFx.HIT_OFFSET))
		hits.append(point)
	h.Magic.combo(h,event,p,start,h._cell,t,hits,h._reduced_effects)

static func draw_chorus_names(h) -> void:
	# Anchor each caption to the actual group. Do not pile titles onto the same
	# target, or let them cover the wave strip at the edge of the field.
	if h._reduced_effects or not h._settings_store.get_bool("effects","shot_effects"):
		return
	var bounds = h._board_viewport().grow(-6)
	var labels := []
	for event in h._bonds.casts:
		if h._bonds.quiet and labels.size()>=2:
			break
		var title: String = h.Combos.TABLE[event.code][0]
		var width = h._font_head.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+12
		var anchor = h._w2s(event.from)
		for cell in event.members:
			anchor.y = minf(anchor.y,h._cell_center(cell).y)
		if not bounds.has_point(h._w2s(event.from)):
			continue
		var orbiting: bool = event.code.begins_with("R")
		var mid = anchor-Vector2(0,h._cell*(1.63 if orbiting else 0.78)+12)
		mid.x = clampf(mid.x,bounds.position.x+width/2,bounds.end.x-width/2)
		if mid.y<bounds.position.y+10:
			mid.y = h._w2s(event.from).y+h._cell*0.52+12
		var rect := Rect2(mid-Vector2(width*0.5,10),Vector2(width,20))
		if labels.any(func(r): return r.intersects(rect)):
			continue
		labels.append(rect)
		var fade := smoothstep(0.1,0.28,event.age)*(1-smoothstep(0.58 if orbiting else 0.92,0.92 if orbiting else 1.36,event.age))
		var great: bool = event.code in h.Combos.GREAT
		var ink: Color = h.C_GOLD if great else h.BondArt.PALE
		h.draw_rect(rect,Color(0.04,0.075,0.09,0.76*fade))
		h.draw_line(Vector2(rect.position.x,rect.end.y),rect.end,Color(ink,fade*0.75),2 if great else 1)
		h._text_c(h._font_head,mid,title,14,Color(ink,fade))

static func draw_shots(h) -> void:
	if not h._settings_store.get_bool("effects", "shot_effects"):
		return
	# Bounded: only the newest MAX_SHOT_VFX events are drawn so a crowded wave
	# can never flood the board (1.0.1 "заведомо ограничить визуальные события").
	var n: int = h.sim.shots.size()
	var limit: int = mini(8,h.MAX_SHOT_VFX) if h._reduced_effects else h.MAX_SHOT_VFX
	var start: int = maxi(0,n-limit)
	h._routes.draw(h,h._reduced_effects)
	var legacy: Array = []
	for i in range(start, n):
		var s = h.sim.shots[i]
		if s.get("kind") in ["satellite","nova"] and h.sim.has_method("try_combo"):
			continue
		if s.get("kind","") in h._routes.DURATIONS or s.get("kind","") in ["roots","recipe_roots"]:
			continue # The persistent ground growth already represents this hit.
		if s.get("kind","") in ["talent","relay","focus","arc","satellite"]:
			h._draw_talent(s)
			continue
		if s.kind == "combo":
			continue
		# S7: у видов с рисованной анимацией старой геометрии больше нет.
		if should_draw_legacy_marker(h, s):
			legacy.append(s)
	# Старый слой: только особые эффекты, которым текстура не замена
	# (портал, резонанс, электричество, семена).
	for ls in legacy:
		h._draw_shot_marker(ls)
	h._draw_fx_primitives(h._shot_fx_primitives(legacy))
	# S7: рисованные кадры атак из атласов — вместо прежних линий и кругов.
	draw_painted_fx(h)
	if h.sim.has_method("try_combo"):
		h.LaserArt.links(h,h.sim.lasers)
		h.VolleyArt.draw(h,h.sim.volley,h._reduced_effects)
		h._combo_energy.draw(h,h.sim.volley)

static func _flush_sprite_batch(h, batch: Dictionary) -> void:
	var idx: PackedInt32Array = batch["idx"]
	if idx.is_empty():
		return
	var tex: Texture2D = batch["tex"]
	if tex == null:
		return
	RenderingServer.canvas_item_add_triangle_array(h.get_canvas_item(), idx,
		batch["pts"], batch["cols"], batch["uvs"], PackedInt32Array(), PackedFloat32Array(),
		tex.get_rid())
	batch["book"] = ""
	batch["tex"] = null
	batch["pts"] = PackedVector2Array()
	batch["cols"] = PackedColorArray()
	batch["uvs"] = PackedVector2Array()
	batch["idx"] = PackedInt32Array()

static func should_draw_legacy_marker(h, s: Dictionary) -> bool:
	return s.get("kind","") not in ["roots","recipe_roots"] and not painted_kind(h, String(s.get("kind", "")))

static func painted_kind(h, kind: String) -> bool:
	return h.PaintedFx.is_painted(kind)

static func tick_painted(h, dt: float) -> void:
	if not h._ok():
		h._painted_fx.reset()
		return
	if String(h.sim.phase) == "prep":
		if not h._painted_fx.events.is_empty():
			h._painted_fx.reset()
		return
	var speed: float = maxf(1.0, float(h.sim.get("speed")))
	var paused = bool(h.sim.get("paused"))
	var sdt: float = 0.0 if paused else minf(dt * speed, 0.10)
	h._painted_fx.advance(sdt)
	if paused or String(h.sim.phase) != "active":
		return
	h._painted_fx.observe(h.sim.shots, {"max_shots": h.MAX_SHOT_VFX})
	h._painted_fx.aim_lashes(h._prev_enemy_pos)

static func painted_seek(h, frac: float) -> void:
	for ev in h._painted_fx.events:
		if bool(ev.get("stream", false)):
			continue
		ev["age"] = float(ev["life"]) * clampf(frac, 0.0, 0.999)

static func draw_painted_fx(h) -> void:
	var draws: Array = h._painted_fx.draw_list({"cell": h._cell, "origin": h._origin,
		"reduced": h._reduced_effects})
	if draws.is_empty():
		return
	# A stream follows the latest aim of one emitter, including moving targets.
	for ev in h._painted_fx.events:
		if not ev.stream:
			continue
		var a = h._w2s(ev.from + h.PaintedFx.LASER_OFFSET)
		var b = h._w2s(ev.to + h.PaintedFx.HIT_OFFSET)
		var alpha = clampf((ev.hold - h._painted_fx.clock) / 0.06,0,1)
		var source = h.Placement.key(ev.from)
		var power := 5.0
		if h.sim.has_method("try_combo"):
			if h.sim.lasers.feeds.has(source) or not h.sim.towers.has(source):
				continue
			power = h.sim.lasers.power.get(source,5)
			if h.sim.volley.mirrors.has(source):
				var facet = h._w2s(h.sim.volley.mirrors[source]+h.PaintedFx.HIT_OFFSET)
				h.LaserArt.stream(h,a,facet,power,alpha,true)
				a = facet
		h.LaserArt.stream(h,a,b,power,alpha)
	var batch: Dictionary = {"book": "", "tex": null, "pts": PackedVector2Array(),
		"cols": PackedColorArray(), "uvs": PackedVector2Array(), "idx": PackedInt32Array()}
	for d in draws:
		h.draw_set_transform(Vector2.ZERO)
		if d.tag=="tentacle":
			_flush_sprite_batch(h, batch)
			h.Tendril.draw(h,d,h._cell,h._reduced_effects)
			continue
		if d.tag=="laser_src":
			_flush_sprite_batch(h, batch)
			h.BondArt.light(h,d.center,h._cell*0.24,h.BondArt.ink("laser"),d.alpha)
			continue
		if h._light.active and d.kind in ["rocket","fire","cold","poison","curse"]:
			if d.tag=="boom":
				h._light.ripple(d.center,h._cell*1.02,clampf((1.0-d.alpha)/.85,0,1))
			var contact: bool = d.tag in ["boom","impact"]
			var radius := 1.25 if d.tag=="boom" else (1.52 if contact else 1.05)
			var ink: Color = h.PaintedFx.tint_for(d.kind)
			if d.kind in ["rocket","fire"]:
				ink = Color("ff6319") if contact else Color("ff8829")
			h._light.point(d.center,h._cell*radius,ink,d.alpha if contact else .67)
		if h.Projectiles.draw(h,d,h._cell,h._reduced_effects) or h.Impacts.draw(h,d,h._cell,h._reduced_effects):
			_flush_sprite_batch(h, batch)
			continue
		var book := String(d["book"])
		var tex: Texture2D = h.PaintedFx.sheet_texture(book)
		if tex == null:
			continue
		var tint: Color = d["tint"]
		if tint.a <= 0.02:
			continue
		if String(batch["book"]) != book:
			_flush_sprite_batch(h, batch)
			batch["book"] = book
			batch["tex"] = tex
		var row := int(d["row"])
		var col := int(d["col"])
		var edges: Array = h.PaintedFx.EDGES
		var size_v: Vector2 = d["size"]
		var center_v: Vector2 = d["center"]
		var rot := float(d["rot"])
		var cr := cos(rot)
		var sr := sin(rot)
		var hx := size_v.x * 0.5
		var hy := size_v.y * 0.5
		var pts: PackedVector2Array = batch["pts"]
		var cols: PackedColorArray = batch["cols"]
		var uvs: PackedVector2Array = batch["uvs"]
		var idxs: PackedInt32Array = batch["idx"]
		var base := pts.size()
		var lx := [-hx, hx, hx, -hx]
		var ly := [-hy, -hy, hy, hy]
		for i in 4:
			pts.append(center_v + Vector2(cr * lx[i] - sr * ly[i], sr * lx[i] + cr * ly[i]))
			cols.append(tint)
		var sheet_sz := tex.get_size()
		var u0 := float(edges[col]) / sheet_sz.x
		var u1 := float(edges[col + 1]) / sheet_sz.x
		var v0 := float(edges[row]) / sheet_sz.y
		var v1 := float(edges[row + 1]) / sheet_sz.y
		uvs.append(Vector2(u0, v0))
		uvs.append(Vector2(u1, v0))
		uvs.append(Vector2(u1, v1))
		uvs.append(Vector2(u0, v1))
		idxs.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
		batch["pts"] = pts
		batch["cols"] = cols
		batch["uvs"] = uvs
		batch["idx"] = idxs
	_flush_sprite_batch(h, batch)
	h.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
