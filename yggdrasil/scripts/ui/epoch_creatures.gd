extends RefCounted
const Art := preload("res://scripts/ui/bond_art.gd")
const Magic := preload("res://scripts/ui/invocation.gd")
const Ground := preload("res://scripts/ui/epoch_ground.gd")
const Bestiary := preload("res://scripts/ui/bestiary.gd")

static func tint(e: Dictionary) -> Color:
	if e.get("frozen",0)>0 and e.get("holds",{}).has("ice"): return Color(0.7,1.35,1.65)
	if e.has("born") and e.has("adaptation"):
		match e.adaptation:
			"loop": return Color(1.43,0.77,1.78,0.78)
			"fire": return Color(1.77,0.84,0.51)
			"gold": return Color(1.6,1.34,0.64)
	if e.get("burn",0)>0: return Color(1.48,0.92,0.78)
	if e.get("poison",0)>0: return Color(0.85,1.36,0.64)
	return Color.WHITE

static func echo(h,e: Dictionary,body: Rect2,key: String,dir: String,pose: float) -> void:
	var past: Vector2 = h._w2s(h.sim._pos_on_route(h.sim.route_of(e),e.past))
	var strength := 1.0-clampf(e.echo_in/1.6,0,1)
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

static func surface(h,e: Dictionary,body: Rect2,dir: String) -> void:
	var t: float = 0 if h._reduced_effects else h._anim_t
	var unit := body.size.y
	var p := body.get_center()
	var foot := Vector2(p.x,body.end.y)
	var facing := -1.0 if dir=="w" else 1.0
	if e.get("frozen",0)>0 and e.get("holds",{}).has("ice"):
		Art.light(h,p,unit*1.12,Color("91ddff"),0.54)
		for i in [-1,0,1]:
			Ground.crystal(h,foot+Vector2.RIGHT*unit*i*0.34,unit*(0.38+absf(i)*0.24),i*0.29,false)
	elif e.get("burn",0)>0 or (e.has("born") and e.get("adaptation")=="fire"):
		Magic.paint(h,Magic.FLAME,p-Vector2(0,unit*0.3),unit*(0.95+0.14*sin(t*7+e.get("id",0))),0.95,-0.28*facing)
	elif e.get("poison",0)>0:
		Art.light(h,foot,unit*0.86,Color("bdd538"),0.56)
		for i in 2:
			var v := fposmod(t*1.3+e.get("id",0)*0.17+i*0.48,1)
			h.draw_circle(foot-Vector2(facing*(0.33+v*0.46),v)*unit,unit*0.08,Color("d9f074",sin(PI*v)))
	if e.get("charge",0)>0 and not h._reduced_effects:
		Ground.arc(h,p-Vector2(unit*0.58,0),p+Vector2(unit*0.58,0),t,e.get("id",0),0.65)
	if e.has("prismatic"):
		Ground.crystal(h,p,unit*0.64,-0.32*facing,true)
	if e.has("thief") or e.has("loot"):
		var full := e.has("loot")
		var pack := p-Vector2(facing*0.27,0.15)*unit
		h.draw_circle(pack,unit*0.29,Color("351c16"))
		h.draw_circle(pack,unit*0.22,Color("ad6923" if full else "735139"))
		h.draw_arc(pack,unit*0.23,0,PI,10,Color("e6b255"),1.35,true)
		if full:
			Art.light(h,pack,unit*0.89,Color("ffbc25"),0.82)
			for i in 3:
				h.draw_circle(pack+unit*Vector2((i-1)*0.16,-0.21+0.06*(i%2)),unit*0.106,Color("fff48d"))
	if e.get("holds",{}).has("emerge"):
		var v := 1.0-float(e.holds.emerge)/0.45
		for i in [-1,1]:
			Magic.paint(h,Magic.LEAF,foot+Vector2(i*(0.35+v),-sin(v*PI))*unit,unit*0.65,1-v,v*i)
