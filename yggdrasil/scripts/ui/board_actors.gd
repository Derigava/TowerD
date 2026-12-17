extends RefCounted
const Parts = preload("res://scripts/ui/tower_parts.gd")
const Talents = preload("res://scripts/m2/talents.gd")
const Placement = preload("res://scripts/m2/placement.gd")
const LaserArt := preload("res://scripts/ui/laser_art.gd")
const PaintedFx := preload("res://scripts/ui/painted_fx.gd")
const ActorArt := preload("res://scripts/ui/actor_art.gd")
const Reactions=preload("res://scripts/ui/reaction_art.gd")
const Epoch := preload("res://scripts/ui/epoch_creatures.gd")
const Bestiary := preload("res://scripts/ui/bestiary.gd")
const Combos = preload("res://scripts/m2/combos.gd")
const Magic := preload("res://scripts/ui/invocation.gd")
const BondArt := preload("res://scripts/ui/bond_art.gd")
static func tick_aim(h, dt: float) -> void:
	if not h._ok() or h.sim.paused:
		return
	h._aim_clock -= dt
	if h._aim_clock <= 0 and h.sim.has_method("_targets_in_range"):
		h._aim_clock = 0.10
		h._tracking.clear()
		for c in h.sim.towers:
			if h.sim.towers[c].id not in ["turret","rocket","laser","electric","fire","cold","curse","poison","tentacles"]:
				continue
			var targets: Array = h.sim._targets_in_range(Placement.point(c),h.sim.tower_range(c)+0.65,"single",h.sim.target_priority(c))
			if not targets.is_empty():
				h._tracking[c] = targets[0]
	for c in h._bearing.keys():
		if not h.sim.towers.has(c):
			h._bearing.erase(c)
			h._recoil.erase(c)
			h._last_pose.erase(c)
	for c in h.sim.towers:
		var t: Dictionary = h.sim.towers[c]
		var angle: float = h._bearing.get(c,-0.58 if t.id=="rocket" else 0.0)
		var a := Placement.point(c) + PaintedFx.pivot(t.id)
		if t.id=="laser" and h.sim.has_method("try_combo") and h.sim.lasers.feeds.has(c):
			var next: Vector2i = h.sim.lasers.feeds[c]
			angle = rotate_toward(angle,a.angle_to_point(Placement.point(next)+PaintedFx.LASER_OFFSET),dt*17)
		elif h._tracking.has(c) or t.has("aim"):
			var target: Vector2 = h.sim._e_pos(h._tracking[c]) if h._tracking.has(c) else t.aim
			var desired := a.angle_to_point(target+PaintedFx.HIT_OFFSET)
			angle = rotate_toward(angle,desired,dt*17)
		elif t.id in ["rocket","turret"] and not h._reduced_effects:
			var sweep = sin(h._anim_t*0.9+a.x*2.2+a.y)*0.44
			var rest = PI/2 if a.y<h._bh*0.5 else -PI/2
			angle = rotate_toward(angle,rest+sweep,dt*1.85)
		h._bearing[c] = angle
		h._recoil[c] = maxf(0,h._recoil.get(c,0.0)-dt/0.18)
	var updated := {}
	for i in range(h.sim.shots.size()-1,-1,-1):
		var shot: Dictionary = h.sim.shots[i]
		if shot.kind not in ["turret","rocket","electric","curse","fire","poison","cold","laser","combo","seeds","tentacles","roots"]:
			continue
		var c := Placement.key(shot.from)
		if not h.sim.towers.has(c):
			continue
		var id: String = h.sim.towers[c].id
		if shot.kind != id and shot.kind != "combo":
			continue
		if updated.has(c):
			continue
		updated[c] = true
		if not is_same(h._last_pose.get(c),shot):
			h._last_pose[c] = shot
			var aim: Vector2 = shot.to
			if id=="laser" and h.sim.has_method("try_combo"):
				aim = h.sim.volley.mirrors.get(c,aim)
			h._bearing[c] = (shot.from+PaintedFx.pivot(id)).angle_to_point(aim+PaintedFx.HIT_OFFSET)
			h._recoil[c] = 1.0 if id!="laser" else 0.2

static func draw_assembly(h, c: Vector2i,t: Dictionary,center: Vector2) -> void:
	var id: String = t.id
	var angle: float = h._bearing.get(c,-0.58 if id=="rocket" else 0.0)
	var hub = center + PaintedFx.pivot(id)*h._cell
	var kick: float = h._recoil.get(c,0.0)
	if not h._reduced_effects and h._bonds.recoil.has(c):
		kick = h._bonds.recoil[c]
	var flash := float(t.get("flash",0))/0.36
	var color := ActorArt.tower_light(id)
	var machine := id in ["turret","rocket"]
	var resonance := 0.0 if h._reduced_effects else float(h._bonds.resonance.get(c, 0.0))
	var at: Vector2 = hub
	var energy: Dictionary = h._tower_energy.sample(h,c,t,kick,resonance) if h._tower_energy.enabled else {}
	var blending: bool = energy.get("blending",false)
	var baked = null if h._reduced_effects or blending else preload("res://scripts/ui/tower_bake.gd").get_baked(h, c, t)
	if baked != null:
		var box: Vector2 = baked["box"]
		var draw_rect := Rect2(center - box * 0.5, box)
		var tint := Color.WHITE
		if flash > 0.01:
			tint = tint.lerp(Color(1.45, 1.32, 1.12), clampf(flash, 0.0, 1.0) * 0.85)
		if resonance > 0.01:
			tint = tint.lerp(Color(1.18, 1.28, 1.48), clampf(resonance, 0.0, 1.0) * 0.55)
		if kick > 0.02:
			var grow: float = float(h._cell) * 0.035 * kick
			draw_rect = draw_rect.grow_individual(grow, grow, grow * 0.5, grow * 0.25)
		if h._anim_t > 0.0:
			draw_rect.position.y += sin(h._anim_t * 2.4 + center.x * 0.03) * h._cell * 0.006
		h.draw_texture_rect(baked["tex"], draw_rect, false, tint)
	else:
		# Match the baked rest pose at both ends of a growth transition.
		# Moving weapons retain their actual bearing and recoil throughout.
		var rest := blending and not machine
		var pose_time: float = 0. if h._reduced_effects or rest else h._anim_t
		var learned: bool = t.get("learned",false) or (h.sim.has_method("special_ready") and h.sim.special_ready(c))
		at = Parts.draw(h,id,center,h._cell*Placement.ART_SCALE,hub,0. if rest else angle,
			pose_time,flash,kick,Color.WHITE,resonance,learned,t,
			energy.ranks if blending else Vector3(-1,-1,-1))
	if not energy.is_empty():
		h._tower_energy.draw(h,c,at,angle,energy,baked)
	if machine and kick>0.45:
		var muzzle = at + PaintedFx.barrel_vector(id,angle)*h._cell
		h.draw_circle(muzzle,h._cell*0.11*kick,Color("ffba4988"))
		h.draw_circle(muzzle,h._cell*0.048*kick,Color("fffbd7"))
	if id=="rocket":
		for i in int(t.get("satellites",0)):
			var offset := Talents.orbit(t,i)
			var tangent := Vector2(-(offset.y+(0.47+0.10*floori(i/3.0))*Placement.ART_SCALE)*2,offset.x*0.5)
			h._draw_satellite(center+offset*h._cell,tangent.angle())
	if t.get("learned",false) and t.get("combo_cd",0)<=0:
		var charge := 1.0-clampf(t.get("skill_cd",0)/float(Talents.DATA[id][2]),0,1)
		h._charge_bar(center,h._cell*Placement.ART_SCALE,charge,color)

const DECOR_SEG := 10
static var _decor_cos := PackedFloat32Array()
static var _decor_sin := PackedFloat32Array()

static func _ensure_decor_lut() -> void:
	if _decor_cos.size() == DECOR_SEG:
		return
	_decor_cos.resize(DECOR_SEG)
	_decor_sin.resize(DECOR_SEG)
	for i in DECOR_SEG:
		var a := TAU * float(i) / float(DECOR_SEG)
		_decor_cos[i] = cos(a)
		_decor_sin[i] = sin(a)

static func _add_disc(pts: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array,
		center: Vector2, radius: float, color: Color) -> void:
	var base := pts.size()
	pts.append(center)
	cols.append(color)
	for i in DECOR_SEG:
		pts.append(center + Vector2(_decor_cos[i] * radius, _decor_sin[i] * radius))
		cols.append(color)
	for i in DECOR_SEG:
		idx.append(base)
		idx.append(base + 1 + i)
		idx.append(base + 1 + ((i + 1) % DECOR_SEG))

static func _draw_tower_decor(h) -> void:
	var key: Array = [h._origin, h._cell, h.sim.revision]
	var cache: Dictionary = h._tower_decor_cache
	if cache.get("key") != key:
		_ensure_decor_lut()
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var idx := PackedInt32Array()
		var unit: float = h._cell * Placement.ART_SCALE
		for cell in h.sim.towers:
			var t: Dictionary = h.sim.towers[cell]
			var id := String(t.get("id", ""))
			if Parts.part(id) == null:
				continue
			var ctr: Vector2 = h._cell_center(cell)
			var light: Color = ActorArt.tower_light(id)
			var gem: Vector2 = ctr + Vector2.DOWN * unit * 0.035
			_add_disc(pts, cols, idx, gem, unit * 0.077, Color(light, 0.32))
			_add_disc(pts, cols, idx, gem, unit * 0.035, light.lightened(0.32))
			var lvl := int(t.get("level", 1))
			if lvl > 1:
				for i in range(lvl):
					var pip := ctr + Vector2((i - (lvl - 1) * 0.5) * clampf(unit * 0.14, 3, 7), unit * 0.24)
					_add_disc(pts, cols, idx, pip, 2.1, Color("271b11"))
					_add_disc(pts, cols, idx, pip, 1.25, h.C_GOLD)
		cache = {"key": key, "pts": pts, "cols": cols, "idx": idx}
		h._tower_decor_cache = cache
	if not (cache["idx"] as PackedInt32Array).is_empty():
		RenderingServer.canvas_item_add_triangle_array(h.get_canvas_item(),
			cache["idx"], cache["pts"], cache["cols"])

static func _append_charge_bar(pts: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array,
		p: Vector2, unit: float, fill: float, color: Color) -> void:
	var left := p + Vector2(-0.20, 0.14) * unit
	var width := unit * 0.4
	var weight := clampf(unit * 0.045, 1.5, 3.5)
	var hh := (weight + 2.0) * 0.5
	var b := pts.size()
	pts.append(left + Vector2(0, -hh))
	pts.append(left + Vector2(width, -hh))
	pts.append(left + Vector2(width, hh))
	pts.append(left + Vector2(0, hh))
	var bg := Color("13100ff0")
	for _i in 4:
		cols.append(bg)
	idx.append_array(PackedInt32Array([b, b + 1, b + 2, b, b + 2, b + 3]))
	var fw := width * clampf(fill, 0.0, 1.0)
	if fw > 0.01:
		var hf := weight * 0.5
		var fc := color.lightened(0.24)
		var b2 := pts.size()
		pts.append(left + Vector2(0, -hf))
		pts.append(left + Vector2(fw, -hf))
		pts.append(left + Vector2(fw, hf))
		pts.append(left + Vector2(0, hf))
		for _i in 4:
			cols.append(fc)
		idx.append_array(PackedInt32Array([b2, b2 + 1, b2 + 2, b2, b2 + 2, b2 + 3]))

static func charge_bar(h, p: Vector2, unit: float, fill: float, color: Color) -> void:
	var left := p+Vector2(-0.20,0.14)*unit
	var width := unit*0.4
	var weight := clampf(unit*0.045,1.5,3.5)
	h.draw_line(left,left+Vector2.RIGHT*width,Color("13100ff0"),weight+2)
	h.draw_line(left,left+Vector2.RIGHT*width*clampf(fill,0,1),color.lightened(0.24),weight)

static func draw_satellite(h, p: Vector2,angle: float,factor := 1.0) -> void:
	var tex = PaintedFx.frame_texture(PaintedFx.FLIGHT,PaintedFx.R_ROCKET,int(h._anim_t*12)%4)
	if tex:
		h.draw_set_transform(p,angle,Vector2.ONE)
		h.draw_texture_rect(tex,Rect2(-Vector2.ONE*h._cell*0.15*factor,Vector2.ONE*h._cell*0.30*factor),false)
		h.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)

static func draw_talent(h, ev: Dictionary) -> void:
	var a = h._w2s(ev.from)
	var b = h._w2s(ev.to+PaintedFx.HIT_OFFSET)
	match ev.kind:
		"satellite":
			var u := clampf(1-ev.ttl/0.24,0,1)
			var p: Vector2 = a.lerp(b,u)
			h.draw_line(a.lerp(p,0.6),p,Color("ffae5288"),2.5,true)
			h._draw_satellite(p,a.angle_to_point(b))
		"relay":
			return # Continuous links are rendered from the actual circuit.
		"focus":
			LaserArt.stream(h,a+PaintedFx.LASER_OFFSET*h._cell,b,ev.get("power",5),clampf(ev.ttl*4,0,1))
		"arc":
			Magic._bolt(h,a,b,Color("ffe085"),ev.ttl,0.85)
		"talent":
			var u := clampf(1-ev.ttl/0.48,0,1)
			Magic.talent(h,ev.source,a,b,h._cell,u,h._reduced_effects)

static func draw_towers(h) -> void:
	h._tower_energy.begin(h)
	var unit = h._cell*Placement.ART_SCALE
	var bar_pts := PackedVector2Array()
	var bar_cols := PackedColorArray()
	var bar_idx := PackedInt32Array()
	var ordered: Array = h.sim.towers.keys()
	ordered.sort_custom(func(a,b): return Placement.point(a).y < Placement.point(b).y)
	for k in ordered:
		var cell := k as Vector2i
		var t: Dictionary = h.sim.towers[cell]
		var ctr = h._cell_center(cell)
		var s: float = unit * 0.74
		var id := String(t.get("id", ""))
		var col = h._role_color(id)
		var rect := Rect2(ctr - Vector2(s, s) * 0.5, Vector2(s, s))
		Parts.shadow(h,ctr,unit)
		if Parts.part(id) != null:
			# Свет фракции берётся из ActorArt.tower_glow(id, ctr, unit).color (кэш декора).
			if cell == h._selected:
				var ring := ActorArt.ellipse_points(ctr,0.54*unit,0.36*unit,48)
				ring.append(ring[0])
				h.draw_polyline(ring,Color("472c19"),4,true)
				h.draw_polyline(ring,h.C_GOLD,2,true)
			h._draw_assembly(cell,t,ctr)
			if cell == h._selected:
				var rank := clampi(int(t.get("level",1)),1,5)
				for pip in rank:
					var point: Vector2 = ctr + Vector2((pip-(rank-1)*0.5)*6,unit*0.38)
					h.draw_circle(point,3.1,Color("241c26"))
					h.draw_circle(point,1.9,h.C_GOLD)
			if cell == h._attach_src:
				h.draw_rect(rect.grow(3), h.C_OK, false, 2.0)
		else:
			if h._is_attacker(id):
				h.draw_rect(rect, col, true)
				h.draw_rect(rect, col.darkened(0.5), false, 2.0)
			else:
				h.draw_rect(rect, Color(h.C_BG.r, h.C_BG.g, h.C_BG.b, 0.85), true)
				h.draw_rect(rect, col, false, 2.0)
			# glyph
			h._text_c(h._font_mono, ctr, h._type_glyph(id), int(max(11.0, h._cell * 0.34)), h.C_BG if h._is_attacker(id) else col)
			# level pips
			var lvl := int(t.get("level", 1))
			for i in range(lvl):
				var px := rect.position.x + 6 + i * 7
				h.draw_circle(Vector2(px, rect.end.y - 5), 2.0, h.C_ACCENT)
			# selection
			if cell == h._selected:
				h.draw_arc(ctr,h._cell*0.43,0,TAU,48,h.C_ACCENT,2,true)
			if cell == h._attach_src:
				h.draw_rect(rect.grow(3), h.C_OK, false, 2.0)
		if t.has("bound") or t.has("discord") or t.has("unsealed"):
			Reactions.seal(h,t,ctr,s)
		if t.get("combo_cd", 0) > 0 and Combos.TABLE.has(t.get("last_combo", "")):
			var code: String = t.last_combo
			var fraction := float(t.combo_cd) / float(Combos.TABLE[code][1])
			_append_charge_bar(bar_pts, bar_cols, bar_idx, ctr, unit, 1.0 - fraction, BondArt.ink(Combos.TYPES[code[0]]))
	if not bar_idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(h.get_canvas_item(), bar_idx, bar_pts, bar_cols)
	_draw_tower_decor(h)
	h._tower_energy.finish()


## World position where the HUD must draw enemy `e`. Fork enemies walk their own
## arm, so drawing must use the per-enemy route (Sim.enemy_position); falling
## back to sim.enemy_pos(progress) would snap them onto the primary path.
static func actor_scale(h, e: Dictionary,form: String) -> float:
	if e.has("colossus"): return 1.8
	if e.has("warden"):
		return 1.17 if e.get("wave",0)==50 else 1.05
	var base: float = {"small":0.86,"medium":0.77,"large":0.69}[form]
	return base*(1.0+minf(0.49,log(float(e.get("merge_count",1)))*0.215))

static func lane_position(h, e: Dictionary) -> Vector2:
	if not h.sim.has_method("enemy_position"):
		return h.sim.enemy_pos(float(e.get("progress",0.0)))
	var pos: Vector2 = h.sim.enemy_position(e)
	if e.has("warden") or h.sim.enemies.size()<=6 or not h.sim.has_method("route_of"):
		return pos
	# Fixed lanes on the stone band. A symmetric tangent eases through a
	# corner without changing progress or the actual target used by combat.
	var path: Array = h.sim.route_of(e)
	var f := float(e.get("progress",0.0))
	var a: Vector2 = route_point(path, f - 0.28)
	var b: Vector2 = route_point(path, f + 0.28)
	# Keep sparse waves centred. Open lanes gradually as a pack fills
	# the route, so the first few arrivals never walk along a curb.
	var lane = (posmod(int(e.get("id",0))*3,5)-2)*0.069*smoothstep(6,14,h.sim.enemies.size())
	return pos+a.direction_to(b).orthogonal()*lane

static func enemy_draw_pos(h, e: Dictionary) -> Vector2:
	var cached: Dictionary = h._prev_enemy_pos.get(e.get("id",-1),{})
	return cached.pos if not cached.is_empty() else h._lane_position(e)


static var _enemy_geom_cache: Dictionary = {}

static func _enemy_geom(form: String, unit: float) -> Dictionary:
	var key := "%s:%.4f" % [form, unit]
	var cached: Variant = _enemy_geom_cache.get(key)
	if cached != null:
		return cached
	var s_val: float = ActorArt.enemy_scale(form, unit)
	var content: Rect2 = ActorArt.enemy_content(form)
	var pivot: Vector2 = ActorArt.ENEMY_PIVOT
	var body_size: Vector2 = content.size * s_val
	var body_off: Vector2 = -pivot * s_val + content.position * s_val
	var bar_w: float = clampf(unit * 0.39, 13.0, 35.0)
	var bar_h: float = clampf(unit * 0.066, 2.0, 4.0)
	var shadow_rx: float = maxf(4.0, body_size.x * 0.40)
	var g := {
		"body_size": body_size,
		"body_off": body_off,
		"hp_bar": Rect2(0.0, 0.0, bar_w, bar_h),
		"hp_y": body_off.y + unit * 0.08,
		"shadow_rx": shadow_rx,
		"shadow_ry": shadow_rx * 0.32,
		"shadow_y": unit * 0.06,
		"unit": unit,
	}
	_enemy_geom_cache[key] = g
	return g

static func draw_enemies(h) -> void:
	h._enemy_materials.begin(h)
	h._health_bars.clear()
	h._victim_points.clear()
	# Fading bodies stay beneath the advancing pack.
	for rec in h._dying.values():
		var dp: Vector2 = h._w2s(rec.pos)
		var fading: float = 1.0 - smoothstep(0.0, 0.48, float(rec.t))
		if fading <= 0.001:
			continue
		var last_body: Rect2 = ActorArt.enemy_body_rect(rec.form, dp, h._cell * float(rec.get("scale", 1.0)))
		var ash := Color.WHITE.lerp(Color("665049"), 1.0 - fading)
		ash.a = fading
		if rec.key=="Великий шаман": last_body=Reactions.shaman_box(dp,h._cell)
		if rec.key=="colossus": last_body=Reactions.beast_box(dp,h._cell)
		if Bestiary.draw(h, rec.key, last_body, rec.dir, rec.pose, ash, {}, 1.0, float(rec.t), h._reduced_effects):
			continue
		var df: Dictionary = h._sprites.enemy_death_frame(rec.form, rec.t)
		if df.has("texture"):
			h.draw_texture_rect_region(df.texture, ActorArt.enemy_rect(rec.form, dp, h._cell), df.src, ash)
	var ordered: Array = h.sim.enemies.duplicate()
	var prev_map: Dictionary = h._prev_enemy_pos
	ordered.sort_custom(func(a, b):
		if a.has("warden") != b.has("warden"):
			return b.has("warden")
		var pa: Dictionary = prev_map.get(a.id, {})
		var pb: Dictionary = prev_map.get(b.id, {})
		var ya: float = (pa.pos as Vector2).y if not pa.is_empty() else h._enemy_draw_pos(a).y
		var yb: float = (pb.pos as Vector2).y if not pb.is_empty() else h._enemy_draw_pos(b).y
		return ya < yb)
	var origin: Vector2 = h._origin
	var cell: float = h._cell
	var hit_offset: Vector2 = PaintedFx.HIT_OFFSET * cell
	var contact_tex: Texture2D = Parts._contact()
	var spts := PackedVector2Array()
	var scols := PackedColorArray()
	var suvs := PackedVector2Array()
	var sidx := PackedInt32Array()
	var shade := Color(0.0, 0.0, 0.0, 0.28)
	var geoms := {}
	for e in ordered:
		var pose0: Dictionary = prev_map.get(e.id, {})
		var wp0: Vector2 = pose0.pos if not pose0.is_empty() else h._enemy_draw_pos(e)
		var p0: Vector2 = origin + wp0 * cell
		var form0: String = pose0.form if not pose0.is_empty() else h._enemy_form(e)
		var unit0: float = cell * (float(pose0.scale) if not pose0.is_empty() else h._actor_scale(e, form0))
		var g0: Dictionary = _enemy_geom(form0, unit0)
		geoms[e.id] = g0
		var center: Vector2 = p0 + Vector2(0.0, float(g0["shadow_y"]))
		var rx: float = float(g0["shadow_rx"]) * 1.45
		var ry: float = float(g0["shadow_ry"]) * 1.45
		var base := spts.size()
		spts.append(center + Vector2(-rx, -ry))
		spts.append(center + Vector2(rx, -ry))
		spts.append(center + Vector2(rx, ry))
		spts.append(center + Vector2(-rx, ry))
		for _k in 4:
			scols.append(shade)
		suvs.append(Vector2.ZERO)
		suvs.append(Vector2(1.0, 0.0))
		suvs.append(Vector2.ONE)
		suvs.append(Vector2(0.0, 1.0))
		sidx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	if contact_tex != null and not sidx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(h.get_canvas_item(), sidx, spts, scols,
			suvs, PackedInt32Array(), PackedFloat32Array(), contact_tex.get_rid())
	for e in ordered:
		var pose: Dictionary = prev_map.get(e.id, {})
		var wp: Vector2 = pose.pos if not pose.is_empty() else h._enemy_draw_pos(e)
		var p: Vector2 = origin + wp * cell
		h._victim_points[e.id] = p + hit_offset
		var form: String = pose.form if not pose.is_empty() else h._enemy_form(e)
		var dir: String = pose.dir if not pose.is_empty() else h._enemy_dir(e)
		var clock: float = float(pose.get("pose", 0.0))
		var g: Dictionary = geoms.get(e.id, {})
		if g.is_empty():
			var unit_f: float = cell * (float(pose.scale) if not pose.is_empty() else h._actor_scale(e, form))
			g = _enemy_geom(form, unit_f)
		var unit: float = float(g["unit"])
		var body_size: Vector2 = g["body_size"]
		var body_off: Vector2 = g["body_off"]
		var body := Rect2(p + body_off, body_size)
		var kind := String(e.get("kind", "normal"))
		var r := cell * 0.24
		var tint := Color("ffd499") if e.get("shell", 0) > 0 else Color.WHITE
		var skin = h._enemy_materials if h._enemy_materials.select_actor(e) else null
		tint *= Epoch.tint(e,skin!=null)
		var hit := float(h._hit_clock.get(int(e.id), 1.0))
		if hit < 0.12 and not h._reduced_effects:
			tint = tint.lerp(Color(1.48, 1.28, 1.12), 1.0 - hit / 0.12)
		var key: String = e.get("warden", kind)
		if e.has("colossus"):
			key="colossus"
			body=Reactions.beast_box(p,cell)
			Reactions.dust(h,p,cell,clock)
		if e.has("loop_echo_in"):
			Epoch.echo(h, e, body, key, dir, clock)
		if e.has("shaman"):
			body=Reactions.shaman_box(p,cell)
			Reactions.ritual(h,p,cell,dir)
		if not Bestiary.draw(h, key, body, dir, clock, tint, e, hit, -1.0, h._reduced_effects,skin):
			var frame = h._sprites.enemy_walk_frame(form, clock, dir)
			if frame.has("texture"):
				var box = ActorArt.enemy_rect(form, p, h._cell)
				var rim := ActorArt.rim_modulate()
				rim.a = 0.36
				for off in ActorArt.enemy_rim_offsets(h._cell):
					h.draw_texture_rect_region(frame.texture, Rect2(box.position + off * 0.64, box.size), frame.src, rim)
				if skin:
					skin.frame = frame.src
					skin.piece(frame.texture,frame.src)
					h.draw_set_transform(box.position,0.,box.size/frame.src.size)
					skin.paint(h,frame.src.position,tint,e.id)
					h.draw_set_transform(Vector2.ZERO)
				else:
					h.draw_texture_rect_region(frame.texture, box, frame.src, tint)
			else:
				h.draw_circle(p, r, h.C_ENEMY)
			h._draw_chaos_marker(p, r * 0.42, kind, h.C_BG)
		Epoch.surface(h, e, body, dir,skin!=null)
		if e.has("loot"):
			var gold := mini(7,e.loot)
			var pack := body.get_center()
			BondArt.light(h,pack,cell*(0.32+0.06*gold),Color("ffb634"),0.68)
			for i in gold:
				var a: float=i*2.4+(0 if h._reduced_effects else h._anim_t*2)
				h.draw_circle(pack+Vector2.from_angle(a)*cell*0.29,2,Color("fff29f"))
		var fn2 := String(e.get("fn2", ""))
		if not fn2.is_empty():
			var mark: Vector2 = p + Vector2(r * 0.9, -r * 0.9)
			var mark_size := clampf(r * 0.33, 3.5, 6.5)
			h.draw_circle(mark, mark_size + 2.0, h.C_BG)
			h._draw_chaos_marker(mark, mark_size, fn2, h.C_PAPER)
		var mhp: float = max(0.001, float(e.get("max_hp", 1.0)))
		var frac: float = clamp(float(e.get("hp", 1.0)) / mhp, 0.0, 1.0)
		if e.get("beats",0)>=3:
			h.draw_arc(p-Vector2(0,cell*0.28),cell*0.37,PI*0.92,TAU*0.96,18,Color("86dcff"),2.0,true)
		var bar: Rect2 = g["hp_bar"]
		bar.size.y = maxf(3.0,bar.size.y)
		if not e.has("warden"):
			bar = Rect2(p.x - bar.size.x * 0.5, p.y + float(g["hp_y"]), bar.size.x, bar.size.y)
		else:
			bar = ActorArt.enemy_hp_rect(form, p, unit)
		if e.has("colossus") or e.has("shaman"):
			bar.position.y=p.y-cell*(1.38 if e.has("colossus") else 1.55)
		var marks = h._enemy_marks(e)
		if e.has("warden") or e.get("merge_count", 1) > 1:
			h._health_bars.push_front([bar, frac, marks, int(e.get("merge_count", 1)), float(e.get("shell", 0)) / mhp])
		else:
			h._health_bars.append([bar, frac, marks])

static func enemy_marks(h, e: Dictionary) -> Array:
	var harvest: bool = e.get("rc",0)>0 and h.sim.recipe_active(e.rc_cell) and h.sim.active_waves.any(func(w): return w.wave==e.get("wave",0) and w.get("extra",0)<h.sim.memory.reactions.cap(w.wave))
	return h._statuses.active(e,false,h.sim.portal_reentry,harvest,h._active_areas,h.sim.enemy_position(e))


static func enemy_form(h, e: Dictionary) -> String:
	if e.has("warden"):
		return "large"
	var mhp: float = float(e.get("max_hp", 20.0))
	if mhp >= 120.0:
		return "large"
	if mhp >= 45.0:
		return "medium"
	return "small"


## Facing direction of an enemy ("e"/"w"/"n"/"s") from its route direction: compare
## the enemy's position with the position a small progress ahead. Deterministic and
## fork-aware (uses enemy_position when the sim exposes it).
static func route_point(route: Array, progress: float) -> Vector2:
	var n := route.size()
	if n == 0:
		return Vector2.ZERO
	if progress <= 0.0:
		var c0: Vector2i = route[0]
		return Vector2(c0.x + 0.5, c0.y + 0.5)
	if progress >= float(n - 1):
		var cn: Vector2i = route[n - 1]
		return Vector2(cn.x + 0.5, cn.y + 0.5)
	var i := int(floor(progress))
	var f := progress - float(i)
	var ca: Vector2i = route[i]
	var cb: Vector2i = route[i + 1]
	return Vector2(ca.x + 0.5 + float(cb.x - ca.x) * f, ca.y + 0.5 + float(cb.y - ca.y) * f)

static func route_dir(route: Array, f: float) -> String:
	var n := route.size()
	if n < 2:
		return "e"
	var fi := minf(f + 0.2, float(n - 1))
	var i := clampi(int(floor(f)), 0, n - 1)
	if i >= n - 1:
		i = n - 2
	var fi_i := int(floor(fi))
	if fi_i > i:
		# Проверяем, не сворачивает ли маршрут на отрезке f..f+0.2.
		var i2 := mini(n - 2, fi_i)
		var d0x: int = route[i + 1].x - route[i].x
		var d0y: int = route[i + 1].y - route[i].y
		var same := true
		for si in range(i, i2 + 1):
			var sx: int = route[si + 1].x - route[si].x
			var sy: int = route[si + 1].y - route[si].y
			if sx != d0x or sy != d0y:
				same = false
				break
		if not same:
			var a := route_point(route, f)
			var b := route_point(route, fi)
			var d := b - a
			if absf(d.x) >= absf(d.y):
				return "e" if d.x >= 0.0 else "w"
			return "s" if d.y >= 0.0 else "n"
		if absf(float(d0x)) >= absf(float(d0y)):
			return "e" if d0x > 0 else ("w" if d0x < 0 else "e")
		return "s" if d0y > 0 else ("n" if d0y < 0 else "s")
	if i < 0 or i >= n - 1:
		return "e"
	var dx: int = route[i + 1].x - route[i].x
	var dy: int = route[i + 1].y - route[i].y
	if absf(float(dx)) >= absf(float(dy)):
		return "e" if dx >= 0 else "w"
	return "s" if dy >= 0 else "n"

static func enemy_dir(h, e: Dictionary) -> String:
	var prog: float = float(e.get("progress", 0.0))
	if h.sim.has_method("enemy_position") and h.sim.has_method("route_of"):
		return route_dir(h.sim.route_of(e), prog)
	var a: Vector2
	var b: Vector2
	if h.sim.has_method("enemy_position"):
		a = h.sim.enemy_position(e)
		b = h.sim.enemy_pos(prog + 0.2)
	else:
		a = h.sim.enemy_pos(prog)
		b = h.sim.enemy_pos(prog + 0.2)
	var d := b - a
	if absf(d.x) >= absf(d.y):
		return "e" if d.x >= 0.0 else "w"
	return "s" if d.y >= 0.0 else "n"

static func lane_tangent(route: Array, f: float) -> Vector2:
	var n := route.size()
	if n < 2:
		return Vector2.RIGHT
	var lo := maxi(0, int(floor(f - 0.28)))
	var hi := mini(n - 2, int(floor(f + 0.28)))
	if hi < lo:
		var si := clampi(int(floor(f)), 0, n - 2)
		var c0: Vector2i = route[si]
		var c1: Vector2i = route[si + 1]
		var raw := Vector2(c1.x - c0.x, c1.y - c0.y)
		return raw.normalized() if raw != Vector2.ZERO else Vector2.RIGHT
	var first: Vector2i = route[lo + 1] - route[lo]
	var lo_c: Vector2i = route[lo]
	var hi_c: Vector2i = route[hi + 1]
	var same := true
	for si in range(lo, hi + 1):
		var d: Vector2i = route[si + 1] - route[si]
		if d != first:
			same = false
			break
	if not same:
		return route_point(route, f - 0.28).direction_to(route_point(route, f + 0.28))
	var dv := Vector2(first.x, first.y)
	return dv.normalized() if dv != Vector2.ZERO else Vector2.RIGHT


static func draw_chaos_marker(h, c: Vector2, r: float, kind: String, col: Color) -> void:
	ActorArt.chaos_marker(h,c,r,kind,col)
