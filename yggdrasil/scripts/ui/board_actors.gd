extends RefCounted
const Parts = preload("res://scripts/ui/tower_parts.gd")
const Talents = preload("res://scripts/m2/talents.gd")
const Placement = preload("res://scripts/m2/placement.gd")
const LaserArt := preload("res://scripts/ui/laser_art.gd")
const PaintedFx := preload("res://scripts/ui/painted_fx.gd")
const ActorArt := preload("res://scripts/ui/actor_art.gd")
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
	var at = Parts.draw(h,id,center,h._cell*Placement.ART_SCALE,hub,angle,0.0 if h._reduced_effects else h._anim_t,flash,kick,Color.WHITE,0.0 if h._reduced_effects else h._bonds.resonance.get(c,0.0),t.get("learned",false) or (h.sim.has_method("special_ready") and h.sim.special_ready(c)),t)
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
	var unit = h._cell*Placement.ART_SCALE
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
			if cell == h._selected:
				var ring := ActorArt.ellipse_points(ctr,0.54*unit,0.36*unit,48)
				ring.append(ring[0])
				h.draw_polyline(ring,Color("472c19"),4,true)
				h.draw_polyline(ring,h.C_GOLD,2,true)
			h._draw_assembly(cell,t,ctr)
			var glow := ActorArt.tower_glow(id,ctr,unit)
			var light: Color = glow.color
			var gem: Vector2 = ctr+Vector2.DOWN*unit*0.035
			h.draw_circle(gem,unit*0.077,Color(light,0.32))
			h.draw_circle(gem,unit*0.035,light.lightened(0.32))
			if cell == h._attach_src:
				h.draw_rect(rect.grow(3), h.C_OK, false, 2.0)
			# level pips
			var lvl2 := int(t.get("level", 1))
			if lvl2 > 1:
				for i in range(lvl2):
					var pip: Vector2 = ctr+Vector2((i-(lvl2-1)*0.5)*clampf(unit*0.14,3,7),unit*0.24)
					h.draw_circle(pip,2.1,Color("271b11"))
					h.draw_circle(pip,1.25,h.C_GOLD)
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
		if t.get("combo_cd",0) > 0 and Combos.TABLE.has(t.get("last_combo","")):
			var code: String = t.last_combo
			var fraction := float(t.combo_cd) / float(Combos.TABLE[code][1])
			h._charge_bar(ctr,unit,1-fraction,BondArt.ink(Combos.TYPES[code[0]]))


## World position where the HUD must draw enemy `e`. Fork enemies walk their own
## arm, so drawing must use the per-enemy route (Sim.enemy_position); falling
## back to sim.enemy_pos(progress) would snap them onto the primary path.
static func actor_scale(h, e: Dictionary,form: String) -> float:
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
	var a: Vector2 = h.sim._pos_on_route(path,f-0.28)
	var b: Vector2 = h.sim._pos_on_route(path,f+0.28)
	# Keep sparse waves centred. Open lanes gradually as a pack fills
	# the route, so the first few arrivals never walk along a curb.
	var lane = (posmod(int(e.get("id",0))*3,5)-2)*0.069*smoothstep(6,14,h.sim.enemies.size())
	return pos+a.direction_to(b).orthogonal()*lane

static func enemy_draw_pos(h, e: Dictionary) -> Vector2:
	var cached: Dictionary = h._prev_enemy_pos.get(e.get("id",-1),{})
	return cached.pos if not cached.is_empty() else h._lane_position(e)


static func draw_enemies(h) -> void:
	h._health_bars.clear()
	h._victim_points.clear()
	# Fading bodies stay beneath the advancing pack.
	for rec in h._dying.values():
		var dp = h._w2s(rec.pos)
		var fading := 1.0-smoothstep(0.0,0.48,float(rec.t))
		if fading<=0.001:
			continue
		var last_body = ActorArt.enemy_body_rect(rec.form,dp,h._cell*rec.get("scale",1.0))
		var ash := Color.WHITE.lerp(Color("665049"),1.0-fading)
		ash.a = fading
		if Bestiary.draw(h,rec.key,last_body,rec.dir,rec.pose,ash,{},1.0,float(rec.t),h._reduced_effects):
			continue
		var df: Dictionary = h._sprites.enemy_death_frame(rec.form,rec.t)
		if df.has("texture"):
			h.draw_texture_rect_region(df.texture,ActorArt.enemy_rect(rec.form,dp,h._cell),df.src,ash)
	var ordered: Array = h.sim.enemies.duplicate()
	ordered.sort_custom(func(a,b):
		if a.has("warden")!=b.has("warden"):
			return b.has("warden")
		return h._enemy_draw_pos(a).y < h._enemy_draw_pos(b).y)
	for e in ordered:
		var p = h._w2s(h._enemy_draw_pos(e))
		h._victim_points[e.id] = p+PaintedFx.HIT_OFFSET*h._cell
		var r = h._cell * 0.24
		var col = h.C_ENEMY
		var kind := String(e.get("kind", "normal"))
		var pose: Dictionary = h._prev_enemy_pos.get(e.id,{})
		var form: String = pose.form if not pose.is_empty() else h._enemy_form(e)
		var dir: String = pose.dir if not pose.is_empty() else h._enemy_dir(e)
		var clock := float(pose.get("pose",0.0))
		var unit = h._cell*h._actor_scale(e,form)
		var sh: Dictionary = ActorArt.enemy_shadow(form, p, unit)
		h.draw_colored_polygon(
			ActorArt.ellipse_points(sh["center"] as Vector2, float(sh["rx"]), float(sh["ry"]), 22),
			sh["color"] as Color)
		var tint := Color("ffd499") if e.get("shell",0)>0 else Color.WHITE
		tint *= Epoch.tint(e)
		var hit = float(h._hit_clock.get(int(e.id),1.0))
		if hit<0.12 and not h._reduced_effects:
			tint = tint.lerp(Color(1.48,1.28,1.12),1.0-hit/0.12)
		var key: String = e.get("warden",kind)
		var body := ActorArt.enemy_body_rect(form,p,unit)
		if e.has("echo_in"): Epoch.echo(h,e,body,key,dir,clock)
		if not Bestiary.draw(h,key,body,dir,clock,tint,e,hit,-1.0,h._reduced_effects):
			# Legacy sprites are the fallback for an unillustrated creature.
			var frame = h._sprites.enemy_walk_frame(form,clock,dir)
			if frame.has("texture"):
				var box = ActorArt.enemy_rect(form,p,h._cell)
				var rim := ActorArt.rim_modulate()
				rim.a = 0.36
				for off in ActorArt.enemy_rim_offsets(h._cell):
					h.draw_texture_rect_region(frame.texture,Rect2(box.position+off*0.64,box.size),frame.src,rim)
				h.draw_texture_rect_region(frame.texture,box,frame.src,tint)
			else:
				h.draw_circle(p,r,col)
			h._draw_chaos_marker(p,r*0.42,kind,h.C_BG)
		# The silhouette identifies the primary type. Only a secondary
		# function needs a badge, offset to leave the gait unobstructed.
		Epoch.surface(h,e,body,dir)
		var fn2 := String(e.get("fn2",""))
		if not fn2.is_empty():
			var mark: Vector2 = p+Vector2(r*0.9,-r*0.9)
			var mark_size := clampf(r*0.33,3.5,6.5)
			h.draw_circle(mark,mark_size+2.0,h.C_BG)
			h._draw_chaos_marker(mark,mark_size,fn2,h.C_PAPER)
		# hp bar (S6): стоит НАД видимым телом — крупный силуэт его не перекрывает
		var mhp: float = max(0.001, float(e.get("max_hp", 1.0)))
		var frac: float = clamp(float(e.get("hp", 1.0)) / mhp, 0.0, 1.0)
		var bar: Rect2 = ActorArt.enemy_hp_rect(form, p, unit)
		if not e.has("warden"):
			bar.size.x = clampf(unit*0.39,13,35)
			bar.size.y = clampf(unit*0.066,2,4)
			bar.position.y += unit*0.08
			bar.position.x = p.x-bar.size.x*0.5
		var marks = h._enemy_marks(e)
		if e.has("warden") or e.get("merge_count",1)>1:
			h._health_bars.push_front([bar,frac,marks,int(e.get("merge_count",1)),float(e.get("shell",0))/mhp])
		else:
			h._health_bars.append([bar,frac,marks])


static func enemy_marks(h, e: Dictionary) -> Array:
	var harvest: bool = e.get("rc",0)>0 and h.sim.recipe_active(e.rc_cell) and h.sim._fx._recipe_awarded<h.sim._fx.RECIPE_WAVE_CAP
	return h._statuses.active(e,h.sim.roots_left>0,h.sim.portal_reentry,harvest,h._active_areas,h.sim.enemy_position(e))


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
static func enemy_dir(h, e: Dictionary) -> String:
	var prog: float = float(e.get("progress", 0.0))
	var a: Vector2
	var b: Vector2
	if h.sim.has_method("enemy_position"):
		a = h.sim.enemy_position(e)
		var ahead: Dictionary = e.duplicate()
		ahead["progress"] = prog + 0.2
		b = h.sim.enemy_position(ahead)
	else:
		a = h.sim.enemy_pos(prog)
		b = h.sim.enemy_pos(prog + 0.2)
	var d := b - a
	if absf(d.x) >= absf(d.y):
		return "e" if d.x >= 0.0 else "w"
	return "s" if d.y >= 0.0 else "n"


static func draw_chaos_marker(h, c: Vector2, r: float, kind: String, col: Color) -> void:
	ActorArt.chaos_marker(h,c,r,kind,col)
