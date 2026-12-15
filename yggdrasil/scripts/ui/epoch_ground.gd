extends RefCounted
const Art := preload("res://scripts/ui/bond_art.gd")
const Land := preload("res://scripts/ui/living_world.gd")
const Magic := preload("res://scripts/ui/invocation.gd")

static func field(h) -> void:
	var road = h.sim.memory.world.road
	var u: float = h._cell
	var t: float = 0 if h._reduced_effects else h._anim_t
	var band: Rect2 = h._board_viewport().grow(u)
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
		var angle := dir.angle()
		if z.has("root"):
			h._vines.grow(mid,0.73,0.87)
			var exit: Dictionary = road.exit_site(z)
			if not exit.is_empty() and (not road.at(z.arm,z.step-1).has("root") or int(z.get("visits",0))%3==2):
				tunnel(h,road,z,exit,u,t)
		if z.has("scorch") or z.has("ash") or z.has("ember"):
			Land.stamp(h,seed%3,p,u*0.94,angle,0.94)
			if z.has("ash"):
				for i in int(z.ash)*3:
					var q := p+u*(dir*cos(i*4+seed)*0.31+bank*(sin(i+seed)*0.13))
					Art.light(h,q,u*0.21,Color("211b21"),0.94)
					h.draw_circle(q,u*0.029,Color("dbb799"))
		if z.has("flame") or z.has("ember"):
			var size := 0.7 if z.has("flame") else 0.49
			h._fires.burn(mid,size,1.0)
			Art.light(h,p,u*0.76,Color("ff650a"),0.44+0.08*sin(t*4+seed))
		if z.has("ice"):
			var power := 0.44 if z.has("cool") else 1.0
			Land.stamp(h,3+seed%3,p,u*1.02,angle,power)
			Art.light(h,p,u*0.64,Color("b4f3ff"),0.74*power)
			for side in [-1,1]:
				for i in 3:
					var pos: Vector2 = p+u*(dir*(i-1)*0.24+bank*side*0.18)
					crystal(h,pos,u*(0.13+0.12*absf(sin(seed+i+side)))*power,0.4*sin(i+seed),false)
		if z.has("glass"):
			Land.stamp(h,3+seed%3,p,u*0.79,angle,0.75)
			h.draw_set_transform(p,angle,Vector2.ONE*u)
			h.draw_colored_polygon(PackedVector2Array([Vector2(-0.39,0.09),Vector2(-0.24,-0.15),Vector2(0.36,-0.11),Vector2(0.24,0.15)]),Color("6edccc99"))
			for i in 3:
				var x := -0.26+0.18*i+0.045*sin(t*1.8+seed)
				h.draw_line(Vector2(x,0.11),Vector2(x+0.14,-0.12),Color("effffbca"),0.018 if i!=1 else 0.054,true)
			h.draw_set_transform(Vector2.ZERO)
		if z.has("ion"):
			Land.stamp(h,seed%3,p,u*0.9,angle,0.8)
			Art.light(h,p,u*0.61,Color("7287ff"),0.64)
			for side in [-1,1]:
				arc(h,p-dir*u*0.38,p+dir*u*0.38,t,seed+side*4,0.76)
				crystal(h,p+dir*u*0.36*side,u*0.22,0.45*side,false)
		if z.has("rift"): fissure(h,p,bank,dir,u,t,seed)
		if z.has("prism"):
			var q := p+bank*u*0.24
			Art.light(h,q,u*0.52,Color("74ffeb"),0.55)
			crystal(h,q,u*0.53,0.13*sin(t+seed),true)
			for i in 3:
				var end := p+u*(-bank*0.23+dir*(0.16*i-0.16))
				h.draw_line(q-Vector2(0,u*0.21),end,[Color("fc9588ad"),Color("ffed9cc4"),Color("77fbffcc")][i],u*0.032,true)
		if z.has("spores"):
			for i in 3:
				var q := p+u*(bank*0.22+dir*(i-1)*0.17)
				var r := u*(0.041+0.026*(i%2))
				h.draw_line(q,q-Vector2(0,r*1.7),Color("c7bd8c"),r*0.6,true)
				h.draw_circle(q-Vector2(0,r*1.7),r*1.28,Color("52324b"))
				h.draw_circle(q-Vector2(0,r*1.99),r,Color("cf7690"))
				h.draw_circle(q-Vector2(r*0.28,r*2.29),r*0.33,Color("ffedbb"))
		if z.has("gas"):
			for i in 5:
				var f := fposmod(t*0.38+i*0.39+seed*0.7,1)
				var q := p+u*(dir*(i-2)*0.16+Vector2(0,-f*0.32))
				Art.light(h,q,u*0.39,Color("add93e"),0.73*sin(PI*f))
				h.draw_circle(q,u*0.027,Color("f3f78c",sin(PI*f)),false,1.2,true)

static func crystal(h,p: Vector2,r: float,tilt: float,prism: bool) -> void:
	h.draw_set_transform(p,tilt,Vector2.ONE*r)
	var a := Vector2(0,-1)
	var b := Vector2(-0.32,-0.24)
	var c := Vector2(0.28,-0.32)
	var foot := Vector2(0,0.05)
	var ridge := Vector2(-0.035,-0.35)
	h.draw_colored_polygon(PackedVector2Array([a,b,ridge]),Color("c4ffeb" if prism else "e0fbff"))
	h.draw_colored_polygon(PackedVector2Array([a,ridge,c]),Color("54afc1" if prism else "74bde5"))
	h.draw_colored_polygon(PackedVector2Array([b,foot,c,ridge]),Color("8958af" if prism else "3c759f"))
	h.draw_polyline(PackedVector2Array([b,a,c,foot,b]),Color("242441bc"),0.041,true)
	h.draw_line(a,ridge,Color.WHITE,0.038,true)
	h.draw_set_transform(Vector2.ZERO)

static func arc(h,a: Vector2,b: Vector2,t: float,seed: int,alpha: float) -> void:
	var side := a.direction_to(b).orthogonal()*minf(9.0,a.distance_to(b)*0.17)
	var bolt := PackedVector2Array()
	for i in 9:
		var x := i*0.125
		var bend := 0.62*sin(seed+i*8.2+t*14.0)+0.45*cos(i*3.4-t*9.0)
		bolt.append(a.lerp(b,x)+side*bend*sin(PI*x))
	h.draw_polyline(bolt,Color("7a9cff",alpha*0.36),4.0,true)
	h.draw_polyline(bolt,Color("edf7ff",alpha),1.24,true)

static func fissure(h,p: Vector2,bank: Vector2,dir: Vector2,u: float,t: float,seed: int) -> void:
	Art.light(h,p,u*0.66,Color("b065e1"),0.7)
	Land.stamp(h,6+seed%3,p,u*0.94,dir.angle(),0.72)
	var edge := PackedVector2Array()
	var other := PackedVector2Array()
	for j in 13:
		var v := j/12.0
		var x := 0.078*sin(v*5.9+seed)+0.021*sin(j*2.67)
		var center := p+u*(bank*(v-0.5)*0.77+dir*x)
		var gap := dir*u*(0.089+0.018*sin(t*2+seed+j))*sin(PI*v)
		edge.append(center+gap)
		other.append(center-gap)
	h.draw_polyline(edge,Color("753baf"),u*0.082,true)
	h.draw_polyline(other,Color("b063c7"),u*0.074,true)
	other.reverse()
	edge.append_array(other)
	h.draw_colored_polygon(edge,Color("190d2c"))
	h.draw_polyline(edge,Color("e8b1ff"),1.25,true)
	for i in 5:
		var a := TAU*i/5+0.18*sin(t+i)
		var r := Vector2.from_angle(a)*u*(0.13+0.09*cos(t*2+i))
		h.draw_circle(p+r,u*0.022,Color("faeaff"))

static func burrow(h,f: Dictionary,v: float,reduced: bool) -> void:
	var route: Array = h.sim.memory.world.road.routes[f.arm]
	var u: float = h._cell
	for i in (1 if reduced else 6):
		var x := 1.0 if reduced else clampf(v*1.35-0.065*i,0,1)
		var p: Vector2 = h._w2s(h.sim._pos_on_route(route,lerpf(f.entry,f.exit,x)))
		var lift := (1.0-i*0.14)*(1.0-smoothstep(0.64,1.0,v))
		Land.stamp(h,6+(i%3),p,u*0.53,0.2*sin(i),lift)
		var q := p+u*Vector2(0.09*cos(2*i),-lift*0.21)
		h.draw_circle(q,u*0.082*lift,Color("65482d"))
		h.draw_circle(q+Vector2.UP*0.024*u,u*0.052*lift,Color("ac8851"))

static func tunnel(h,road,z: Dictionary,exit: Dictionary,u: float,t: float) -> void:
	var ready := int(z.get("visits",0))%3==2
	var route: Array = road.routes[z.arm]
	for endpoint in [z,exit]:
		var p: Vector2 = h._w2s(road.point(h.sim,endpoint))
		h.draw_set_transform(p,0,Vector2(1,0.56))
		h.draw_circle(Vector2.ZERO,u*0.235,Color("765035"))
		h.draw_circle(Vector2.ZERO,u*0.19,Color("1c1715"))
		h.draw_arc(Vector2.ZERO,u*0.2,0,PI,12,Color("d09e52" if ready else "84994b"),u*0.044,true)
		h.draw_set_transform(Vector2.ZERO)
		if endpoint==exit: Magic.paint(h,Magic.BRIAR,p-Vector2(0,u*0.11),u*0.31,0.88)
	for i in 6:
		var f := fposmod(t*0.54-i*0.053,1.0)
		var q: Vector2 = h._w2s(h.sim._pos_on_route(route,lerpf(z.step,exit.step,f)))
		h.draw_circle(q,u*(0.046 if ready else 0.034),Color("e0bc60" if ready else "c5d36a",sin(f*PI)*(1-i/7.0)))

static func currents(h) -> void:
	var world = h.sim.memory.world
	var u: float = h._cell
	var t: float = 0 if h._reduced_effects else h._anim_t
	for coin in world.currents.coins:
		var route: Array = world.road.routes[coin.arm]
		var p: Vector2 = h._w2s(world.road.point(h.sim,coin))
		for i in 5:
			var q: Vector2 = h._w2s(h.sim._pos_on_route(route,coin.step-i*0.11))
			Art.light(h,q,u*(0.27-0.036*i),Color("ffa723"),0.84)
		h.draw_circle(p,u*0.079,Color("ffdf65"))
		h.draw_circle(p,u*0.042,Color("fff3bb"))
	for cell in world.currents.relays:
		var base: Vector2 = h._cell_center(cell)
		var head := base-Vector2(0,0.54*u)
		Art.light(h,head,u*0.72,Color("758fff"),0.66)
		for sign_x in [-1,1]:
			Magic._bolt(h,head,base+Vector2(sign_x*0.32,0.06)*u,Color("b6d8ff"),t+sign_x*0.25,0.92)
