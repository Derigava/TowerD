extends RefCounted
const Art := preload("res://scripts/ui/bond_art.gd")
const Magic := preload("res://scripts/ui/invocation.gd")
const Ground := preload("res://scripts/ui/epoch_ground.gd")
const Bestiary := preload("res://scripts/ui/bestiary.gd")

static func tint(e: Dictionary,shaded := false) -> Color:
	if not shaded and e.get("frozen",0)>0 and e.get("holds",{}).has("ice"): return Color(0.7,1.35,1.65)
	if e.has("exposed"): return Color(1.45,1.18,0.76)
	if e.has("cinder"): return Color(1.26,0.63,0.46)
	if e.has("filter"): return Color(0.79,1.26,0.52)
	if e.has("cracked"): return Color(0.61,1.03,1.37)
	if e.has("mirrored"): return Color(0.87,1.35,1.18)
	if e.has("born") and e.has("adaptation"):
		match e.adaptation:
			"loop": return Color(1.43,0.77,1.78,0.78)
			"fire": return Color(1.77,0.84,0.51)
			"gold": return Color(1.6,1.34,0.64)
	if shaded: return Color.WHITE
	if e.get("burn",0)>0: return Color(1.48,0.92,0.78)
	if e.get("poison",0)>0: return Color(0.85,1.36,0.64)
	return Color.WHITE

static func echo(h,e: Dictionary,body: Rect2,key: String,dir: String,pose: float) -> void:
	var past: Vector2 = h._w2s(h.sim._pos_on_route(h.sim.route_of(e),e.past))
	var strength := 1.0-clampf(e.loop_echo_in/1.6,0,1)
	var ghost := Rect2(past-Vector2(body.size.x*0.5,body.size.y),body.size)
	Art.light(h,past,h._cell*0.48,Color("c972ff"),0.48)
	Bestiary.draw(h,key,ghost,dir,pose,Color(1.8,1.0,2.0,0.29+0.45*strength),{},1,-1,true)
	if h._reduced_effects: return
	var end := body.get_center()
	var start := ghost.get_center()
	h.draw_line(start,end,Color("d39bff55"),1.25,true)
	for i in 3:
		var x := fposmod(strength*2.0+i/3.0,1.0)
		Art.light(h,end.lerp(start,x),h._cell*0.1,Color("f1bfff"),sin(x*PI))

# Draw all frost before the first live body, even in a tightly packed turn.
static func frost_ground(h, ordered: Array) -> void:
	const Reactions := preload("res://scripts/ui/reaction_art.gd")
	for item: Dictionary in ordered:
		var e: Dictionary = item.actor
		if e.get("frozen",0) <= 0 or not e.get("holds",{}).has("ice"):
			continue
		var p: Vector2 = item.point
		var body := Rect2(p + item.geom.body_off, item.geom.body_size)
		var key: String = e.get("warden", e.get("kind", "normal"))
		if e.has("colossus"):
			key = "colossus"
			body = Reactions.beast_box(p, h._cell)
		elif e.has("shaman"):
			body = Reactions.shaman_box(p, h._cell)
		var dir: String = item.pose.dir if not item.pose.is_empty() else h._enemy_dir(e)
		var width := Bestiary.footprint(key, body, dir)
		var foot := Vector2(body.get_center().x, body.end.y - body.size.y * .045)
		Ground.stamp(h, Ground.ICE, foot, width * 1.08, false, 0., .84, false, .75)

static func surface(h,e: Dictionary,body: Rect2,dir: String,shaded := false) -> void:
	var t: float = 0 if h._reduced_effects else h._anim_t
	var unit := body.size.y
	var p := body.get_center()
	var foot := Vector2(p.x,body.end.y)
	var facing := -1.0 if dir=="w" else 1.0
	if shaded:
		var state: Color = h._enemy_materials.status
		var glow := Color("77ceff")*state.r+Color("ff6516")*state.g+Color("8bcf20")*state.b+Color("449fff")*state.a
		var dense: bool = h.sim.enemies.size() >= 12
		glow /= maxf(1.,state.r + state.g + state.b + state.a)
		if h._enemy_materials.used<=32:
			h._light.point(p,unit*1.12,glow,(.10 if dense else .23)+.038*sin(t*8.+e.id))
	else:
		var frozen: bool = e.get("frozen",0)>0 and e.get("holds",{}).has("ice")
		var crowded: bool = h.sim.enemies.size() >= 12
		if not frozen and (e.get("burn",0)>0 or (e.has("born") and e.get("adaptation")=="fire")):
			var size := .54 if crowded else .85
			Magic.paint(h,Magic.FLAME,p-Vector2(0,unit*.43),unit*(size+.08*sin(t*7+e.get("id",0))),.65 if crowded else .9,-.28*facing)
		elif not frozen and e.get("poison",0)>0:
			Art.light(h,foot,unit*0.86,Color("bdd538"),0.56)
			Ground.stamp(h,Ground.GAS,foot-Vector2(facing*0.38,0.28)*unit,unit*1.32,true,0,0.85,facing<0)
		if e.get("charge",0)>0:
			var flicker := 0.0 if h._reduced_effects else sin(t*12+e.get("id",0))
			Ground.stamp(h,Ground.ION,p,unit*1.1,false,0.1*flicker,(.38 if crowded else .72)+.1*flicker)
	if e.has("prismatic"):
		Ground.stamp(h,Ground.PRISM,p-Vector2(0,unit*0.22),unit*1.35,facing<0)
	if e.has("thief") or e.has("loot"):
		var full := e.has("loot")
		var pack := p-Vector2(facing*0.27,0.15)*unit
		if full: Art.light(h,pack,unit*0.89,Color("ffbc25"),0.82)
		var width := unit*(2.0 if full else 1.45)
		Ground.stamp(h,Ground.AMBER,pack-Vector2.RIGHT*facing*width*0.27,width,false,0,1.0 if full else 0.77,facing<0)
	if e.get("holds",{}).has("emerge"):
		var v := 1.0-float(e.holds.emerge)/0.45
		for i in [-1,1]:
			Magic.paint(h,Magic.LEAF,foot+Vector2(i*(0.35+v),-sin(v*PI))*unit,unit*0.65,1-v,v*i)
