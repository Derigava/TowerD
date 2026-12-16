extends RefCounted
const Art := preload("res://scripts/ui/bond_art.gd")
const Magic := preload("res://scripts/ui/invocation.gd")
const SHEETS := [
	preload("res://assets/animation/epoch_road.png"),
	preload("res://assets/animation/epoch_road_alt.png")
]
enum { COALS, FLAME, ASH, ICE, GLASS, PRISM, TUNNEL, MUSHROOMS, GAS, RIFT, ION, AMBER }
const EARTH := ASH # alternate sheet
const POLLEN := AMBER # alternate sheet

# Both painted sheets have 512 x 256 cells. Keep the upper gutter out of
# the first row so that the foot of a flame rests on the bed of coals.
static func stamp(h,tile: int,p: Vector2,w: float,alt := false,angle := 0.0,
		alpha := 1.0,flip := false,aspect := 1.0) -> void:
	if alpha<=0.005 or w<1: return
	var source := Rect2(512*(tile%3)+8,256*(tile/3)+6,496,244)
	var pivot := Vector2(248,145 if tile<=ASH else 122)
	var scale := w/448.0
	h.draw_set_transform(p,angle,Vector2(-scale if flip else scale,scale*aspect))
	h.draw_texture_rect_region(SHEETS[int(alt)],Rect2(-pivot,source.size),source,Color(Color.WHITE,alpha))
	h.draw_set_transform(Vector2.ZERO)

static func field(h) -> void:
	var road = h.sim.memory.world.road
	var u: float = h._cell
	var t: float = 0 if h._reduced_effects else h._anim_t
	var band: Rect2 = h._board_viewport().grow(u)
	var mouths := {}
	for z in road.sites.values():
		var route: Array = road.routes[z.arm]
		var mid: Vector2 = road.point(h.sim,z)
		var p: Vector2 = h._w2s(mid)
		if not band.has_point(p): continue
		var a: Vector2 = h.sim._pos_on_route(route,z.step-0.47)
		var b: Vector2 = h.sim._pos_on_route(route,z.step+0.47)
		var dir := a.direction_to(b)
		var bank := dir.orthogonal()
		if bank.y>0: bank = -bank
		var seed: int = int(z.step)*13+int(z.arm)*7
		var alt := (seed%7)<3
		var angle := dir.angle()
		if absf(angle)>PI*0.5: angle -= signf(angle)*PI
		if z.has("root"):
			var exit: Dictionary = road.exit_site(z)
			if not exit.is_empty() and (not road.at(z.arm,z.step-1).has("root") or int(z.get("visits",0))%3==2):
				tunnel(h,road,z,exit,u,t,mouths)
		if z.has("scorch") or z.has("ash") or z.has("ember"):
			stamp(h,COALS,p,u*0.99,alt,angle)
			if z.has("ash"):
				stamp(h,ASH,p,u*(0.42+0.21*minf(2,z.ash)),false,angle,1.0,alt)
		if z.has("flame") or z.has("ember"):
			var flicker := 0.5+0.5*sin(t*6+seed)
			Art.light(h,p,u*0.74,Color("ff650a"),0.34+0.1*flicker)
			# Keep fire upright even on a vertical fragment of the path.
			var n := 3 if z.has("flame") or absf(dir.y)>0.5 else 2
			for i in n:
				var pos := p+u*dir*((i+0.5)/n-0.5)*0.83-Vector2(0,0.063*u)
				stamp(h,FLAME,pos,u*0.64,(i%2==0)==alt,0,0.96,alt,1.55+0.23*sin(8*t+i*3+seed))
		if z.has("ice"):
			var power := 0.44 if z.has("cool") else 1.0
			Art.light(h,p,u*0.63,Color("b4f3ff"),0.44*power)
			stamp(h,ICE,p,u*1.04,alt,angle,power)
		if z.has("fissure"):
			stamp(h,GLASS,p,u*1.14,alt,angle)
			Art.light(h,p,u*0.95,Color("ffbe64"),0.7)
		if z.has("glass"):
			stamp(h,GLASS,p,u*0.93,alt,angle)
			Art.light(h,p+dir*u*0.29*sin(t*1.8+seed),u*0.18,Color("e8fff1"),0.56)
		if z.has("plasma") or z.has("thaw") or z.has("live_root"):
			var ink := Color("ff8942") if z.has("plasma") else (Color("81ffb3") if z.has("live_root") else Color("90e6ff"))
			Art.light(h,p,u*1.2,ink,0.88)
			for side in [-1,1]:
				Magic._bolt(h,p-dir*u*0.5+bank*side*u*0.18,p+dir*u*0.5+bank*side*u*0.18,ink,t+side,0.86)
		if z.has("ion"):
			Art.light(h,p,u*0.61,Color("7287ff"),0.48)
			stamp(h,ION,p,u*0.99,alt,angle)
			if not h._reduced_effects:
				stamp(h,ION,p,u*0.99,not alt,angle,0.58*pow(0.5+0.5*sin(t*14+seed),2))
		if z.has("rift"):
			Art.light(h,p,u*0.58,Color("ac4cfa"),0.49)
			stamp(h,RIFT,p,u*0.93,alt,angle+1.17,1.0,false,1.0+0.08*sin(t*2+seed))
		if z.has("prism") or z.has("mirror"):
			var q := p+bank*u*0.21-Vector2(0,u*0.12)
			Art.light(h,q,u*0.56,Color("74ffeb"),0.5)
			stamp(h,PRISM,q,u*0.87,alt)
			Art.light(h,q+Vector2(0,-u*0.12),u*0.21,Color("fff2ff"),0.36+0.34*sin(t*3+seed))
		if z.has("spores"):
			stamp(h,MUSHROOMS,p+bank*u*0.22-Vector2(0,u*0.08),u*0.75,alt)
		if z.has("gas"):
			for i in 2:
				var wave := sin(t*1.7+seed+i*PI)
				var q := p+dir*u*0.09*wave-Vector2(0,u*(0.08+0.055*wave))
				stamp(h,GAS,q,u*1.03,i==1,0.0,0.57+wave*0.21,alt,1.15)
	for p in mouths:
		stamp(h,TUNNEL,p-Vector2(0,u*0.12),u*1.02,mouths[p],0,1,false,1.24)

static func burrow(h,f: Dictionary,v: float,reduced: bool) -> void:
	var route: Array = h.sim.memory.world.road.routes[f.arm]
	var u: float = h._cell
	for i in (1 if reduced else 5):
		var x := 1.0 if reduced else clampf(v*1.35-0.065*i,0,1)
		var p: Vector2 = h._w2s(h.sim._pos_on_route(route,lerpf(f.entry,f.exit,x)))
		var lift := (1.0-i*0.14)*(1.0-smoothstep(0.64,1.0,v))
		stamp(h,EARTH,p-Vector2(0,lift*0.09*u),u*0.61,true,0,lift,i%2==0,1.45)

static func tunnel(h,road,z: Dictionary,exit: Dictionary,u: float,t: float,mouths: Dictionary) -> void:
	var ready := int(z.get("visits",0))%3==2
	var route: Array = road.routes[z.arm]
	mouths[h._w2s(road.point(h.sim,z))] = false
	mouths.get_or_add(h._w2s(road.point(h.sim,exit)),true)
	var f := fposmod(t*0.54,1.0)
	var step := lerpf(z.step,exit.step,f)
	var p: Vector2 = h._w2s(h.sim._pos_on_route(route,step))
	var a: Vector2 = h.sim._pos_on_route(route,step-0.1)
	var b: Vector2 = h.sim._pos_on_route(route,step+0.1)
	stamp(h,POLLEN,p,u*0.78,true,a.angle_to_point(b),sin(f*PI)*(1.0 if ready else 0.55))

static func currents(h) -> void:
	var world = h.sim.memory.world
	var u: float = h._cell
	var t: float = 0 if h._reduced_effects else h._anim_t
	for coin in world.currents.coins:
		var route: Array = world.road.routes[coin.arm]
		var p: Vector2 = h._w2s(world.road.point(h.sim,coin))
		var a: Vector2 = h.sim._pos_on_route(route,coin.step-0.15)
		var b: Vector2 = h.sim._pos_on_route(route,coin.step+0.15)
		Art.light(h,p,u*0.34,Color("ffad22"),0.72)
		stamp(h,AMBER,p-a.direction_to(b)*u*0.23,u*0.82,false,a.angle_to_point(b))
	for cell in world.currents.relays:
		var base: Vector2 = h._cell_center(cell)
		var head := base-Vector2(0,0.54*u)
		if world.currents.arcs.has(cell) and h.sim.towers[cell].id=="electric":
			var origin: Vector2=h._w2s(world.currents.arcs[cell])
			var remaining: float=world.currents.relays[cell]/world.currents.STORM_TIME
			Magic._bolt(h,origin,base,Color("754dff"),t,0.45+0.5*remaining)
			h.draw_circle(base,u*0.45,Color("18153b99"))
			h.draw_arc(base,u*0.46,-PI/2,TAU*remaining-PI/2,36,Color("b9eeff"),2.5,true)
			Magic.paint(h,Magic.BOLT,base,u*0.52,1)
		Art.light(h,head,u*0.72,Color("758fff"),0.66)
		for sign_x in [-1,1]:
			Magic._bolt(h,head,base+Vector2(sign_x*0.32,0.06)*u,Color("b6d8ff"),t+sign_x*0.25,0.92)
