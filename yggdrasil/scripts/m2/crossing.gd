extends RefCounted
## A single transverse cut through an ordered road, including shared fork tiles.
const Geo := preload("res://scripts/m2/placement.gd")
const SPAN := 2.65
const PAIRS := {"BB":"Поперечная растяжка","TT":"Захват с двух сторон","GF":"Огненная черта"}
const PARTNER := {"turret":"turret","tentacles":"tentacles","laser":"fire","fire":"laser"}
const CODE := {"turret":"BB","tentacles":"TT","laser":"GF","fire":"GF"}
const REACH := {"BB":0.26,"TT":1.05,"GF":0.34}
const EPS := 0.0001

static func cut(routes: Array,a: Vector2,b: Vector2) -> Dictionary:
	var length := a.distance_to(b)
	if length>SPAN or length<Geo.SPACING:
		return {}
	var dir := a.direction_to(b)
	var result := {}
	for arm in routes.size():
		var route: Array = routes[arm]
		var prior := -1
		var side := 0.0
		for i in route.size():
			var q := Geo.point(route[i])
			var d := dir.cross(q-a)
			if absf(d)<EPS:
				continue
			# A vertex counts once, and only if the road actually changes sides.
			if prior>=0 and d*side<0 and i-prior<=2:
				var p := Geo.point(route[prior])
				var u := side/(side-d)
				var point := p.lerp(q,u) if i-prior==1 else Geo.point(route[i-1])
				var along := (point-a).dot(dir)
				if along>EPS and along<length-EPS:
					if not result.is_empty() and point.distance_squared_to(result.point)>EPS:
						return {}
					if result.is_empty():
						result = {"point":point,"from":a,"to":b,"arms":{}}
					result.arms[arm] = prior+u if i-prior==1 else float(i-1)
			prior = i
			side = d
	return result

static func between(s,first: Vector2i,second: Vector2i) -> Dictionary:
	var a := Geo.point(first)
	var b := Geo.point(second)
	if a.distance_squared_to(b)>SPAN*SPAN: return {}
	var routes := [s.path]
	if s.Maps.is_fork(s.map_id):
		routes.append(s.Maps.route_for(s.Maps.resolve(s.map_id),1))
	return cut(routes,a,b)

static func preview(s,c: Vector2i,id: String,ready := false) -> Dictionary:
	if not PARTNER.has(id): return {}
	var best := {}
	var distance := INF
	var a := Geo.point(c)
	for other in s.towers:
		if other==c or s.towers[other].id!=PARTNER[id]: continue
		if ready and (not s.connected_tower(other) or not s.special_ready(other) or s.towers[other].get("combo_cd",0)>0): continue
		var d := a.distance_squared_to(Geo.point(other))
		if d>distance or (d==distance and Geo.point(other)>=best.to): continue
		var gate := between(s,c,other)
		if gate.is_empty(): continue
		gate.partner = other
		gate.code = CODE[id]
		best = gate
		distance = d
	return best

static func contact(s,a: Dictionary,dt: float) -> void:
	var gate: Dictionary = a.gate
	a.p = gate.point
	# Wait for first contact, but expire before the next group charge.
	var reach: float = REACH[a.code]
	for e in s.enemies:
		var arm: int = e.get("arm",0)
		if e.hp<=0 or not gate.arms.has(arm): continue
		var pin: float = gate.arms[arm]
		var gap: float = absf(e.progress-pin)
		if gap>reach: continue
		if a.beat==0:
			a.beat = 1
			a.life = minf(a.life,a.age+a.duration)
		s.memory.world.break_guard(s,e,a.code)
		match a.code:
			"BB":
				if a.seen.has(e.id) or a.seen.size()>=6: continue
				a.seen[e.id] = true
				for end in [gate.from,gate.to]:
					s.volley.flash("breach",end,s._e_pos(e),0.18)
				s._damage(e,a.power*0.57)
				if a.seen.size()==6: a.life = a.age
			"TT":
				e.progress = move_toward(e.progress,pin,dt*1.7)
				s.Talents.hold(e,"grasp",0.12)
				s._damage(e,a.power*dt*0.48)
			"GF":
				if a.seen.has(e.id): continue
				a.seen[e.id] = true
				s.Roles.kindle(s,e)
				s._damage(e,a.power*0.46)
				s.volley.flash("flare",gate.point,gate.point,0.25)
