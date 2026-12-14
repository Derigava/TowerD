extends RefCounted
## A cast is owned by the simulation. Only world coordinates and ages are
## exported to the renderer. Moving a body never changes its assigned road.
const Talents := preload("res://scripts/m2/talents.gd")
const Roles := preload("res://scripts/m2/roles.gd")

static func start(a: Dictionary) -> void:
	var code: String = a.code
	a.lead = code[0]
	a.p = a.first
	a.nodes = []
	a.seen = {}
	a.charge = 0.0
	a.next = 0.36
	a.life = 2.18
	a.style = {"D":"hedge","F":"front","S":"bud","I":"ice","Y":"storm","C":"seal",
		"T":"grasp","P":"spore","G":"mirror","B":"salvo"}[a.lead]
	match a.style:
		"bud","ice":
			a.life = 4.8 if a.lead=="S" else 3.25
		"salvo":
			if code.count("B")>1:
				a.style = "wire"
				a.life = 3.9
			else:
				a.life = 1.94
		"front","hedge","storm":
			a.life = 2.7 if "h" not in code else 1.88
		"mirror":
			a.life = 2.4
		"seal","spore":
			a.life = 2.35
			a.next = 0.48
		"grasp":
			a.life = 1.88
			a.next = 0.41
	a.last = a.first
	a.anchor = a.progress
	a.victim = {}
	a.release = 0.0

static func together(s,a: Dictionary) -> bool:
	# Already launched shells, hearths and planted seeds survive a sale.
	for h in a.helpers:
		if not is_same(s.towers.get(h.cell),h.ref):
			return false
		if bool(h.get("mirrored",false)) and s.has_method("projection_for"):
			if s.projection_for(h.cell) != h.get("position", Vector2i(-1,-1)):
				return false
	return true

static func road(s,a: Dictionary,offset: float) -> Vector2:
	return s._pos_on_route(a.route,a.progress+offset)

static func zone(s,a: Dictionary,p: Vector2,kind: String,r: float,rate: float,life: float) -> void:
	s._fx._add_zone(p,r,a.power*rate,life,a.cell,false,kind=="bind")
	s._fx.zones.back().merge({"combo":true,"effect":kind})

static func burst(s,a: Dictionary,p: Vector2,r: float,factor: float,kind := "") -> void:
	for e in s._targets_in_range(p,r,"area"):
		match kind:
			"poison":
				s._apply_poison(e)
				e.venom = mini(3,int(e.get("venom",0))+1)
			"fire": Roles.kindle(s,e)
			"shock","ice","snare","stasis": Talents.hold(e,kind,0.46)
			"gold":
				e.bounty = maxi(1,e.get("bounty",0))
				e.bounty_time = 3.0
		s._damage(e,a.power*factor)

static func bolt(s,src: Vector2,e: Dictionary,damage: float) -> void:
	s.volley.flash("current",src,s._e_pos(e),0.21)
	s.volley.flashes.back().hit_id = e.id
	e.charge = 3.0
	s._damage(e,damage)

static func ray(s,src: Vector2,dst: Vector2,damage: float,duration := 0.22) -> void:
	s.volley.flash("ray",src,dst,duration)
	s.volley.flashes.back().power = damage/duration

static func victim(s,a: Dictionary,near: Vector2,r: float,priority: int) -> Dictionary:
	var list: Array = s._targets_in_range(near,r,"single",priority)
	return {} if list.is_empty() else list[0]

static func pass_charge(s,a: Dictionary,dst: Vector2) -> void:
	# Each lens, claw or seed is intercepted in flight by a specific helper.
	var h: Dictionary = a.helpers[a.beat%a.helpers.size()]
	if not is_same(s.towers.get(h.cell),h.ref):
		return
	h.ref.flash = 0.34
	h.ref.aim = dst
	s.volley.flash("infuse",h.pos,dst,0.32)
	s.volley.flashes.back().id = h.ref.id
	s.volley.flashes.back().letter = h.letter
	s.volley.flashes.back().ground = a.style in ["ice","bud","wire","hedge","front"]

static func step(s,a: Dictionary,dt: float) -> void:
	match a.style:
		"grasp","spore","seal": _attached(s,a,dt)
		"front","hedge","storm": _march(s,a)
		"salvo","mirror": _battery(s,a)
		"ice","bud","wire": _traps(s,a)

# A seal rides one living body. Merge keeps the seal, death releases its
# remaining energy and allows the nearest neighbour to inherit it.
static func _host(s,a: Dictionary) -> Dictionary:
	for e in s.enemies:
		if e.hp>0 and (e.id==a.target or a.target in e.get("merged_ids",[])):
			return e
	return {}

static func _attached(s,a: Dictionary,dt: float) -> void:
	if a.release>0:
		return
	var v := _host(s,a)
	var code: String = a.code
	var grip: bool = a.style=="grasp"
	var reach: float = s.tower_range(a.cell)+0.55
	if grip and not v.is_empty() and s._e_pos(v).distance_to(a.origin)>reach:
		v = {}
	if v.is_empty():
		if not a.victim.is_empty() and a.victim.hp<=0:
			if a.style=="seal":
				a.charge = minf(a.power*1.45,a.charge+maxf(0,a.hp)*0.38)
			if a.style=="spore" and "F" in code:
				s.volley.flash("flare",a.p,a.p,0.35)
				zone(s,a,a.p,"fire",0.62,0.08,1.35)
			a.victim = {}
		v = victim(s,a,a.origin if grip else a.p,reach if grip else maxf(a.r,1.9),s.TARGET_PRIORITY_MAX_HP)
		if v.is_empty():
			a.victim = {}
			return
		s.volley.flash("venom" if a.style=="spore" else "debt",a.p,s._e_pos(v),0.26)
		a.anchor = v.progress
	if a.victim.is_empty() or a.victim.id!=v.id:
		a.victim = v
		a.target = v.id
		a.hp = v.hp
		a.anchor = v.progress
		pass_charge(s,a,s._e_pos(v))
	a.p = s._e_pos(v)
	if a.style=="seal":
		a.charge = minf(a.power*1.45,a.charge+maxf(0,a.hp-v.hp)*0.38)
		a.hp = v.hp
	if grip and a.age>0.4 and a.age<a.life-0.31:
		# Constant travel in route space, including right angles and forks.
		var stop := maxf(0,a.anchor-(1.55 if code=="TT" else 0.83))
		if v.progress>stop:
			v.progress = move_toward(v.progress,stop,dt*1.33)
		Talents.hold(v,"grasp",0.12)
		a.p = s._e_pos(v)
	if a.age>=a.life-0.30 and a.release==0:
		a.release = a.age
		_finish_host(s,a,v)
		return
	if a.age<a.next:
		return
	a.next += 0.45 if grip else 0.55
	pass_charge(s,a,a.p)
	a.beat += 1
	if grip:
		_squeeze(s,a,v)
	elif a.style=="seal":
		v.curse = maxf(2.0,v.get("curse",0))
		s.volley.flash("debt",a.p,a.p,0.24)
		var nearby: Array = s._targets_in_range(a.p,a.r,"area")
		var peer := Talents._echo_target(s,nearby,v.id,a.p,true)
		if not peer.is_empty():
			var q: Vector2 = s._e_pos(peer)
			if "T" in code and Talents.same_route(s,peer,v):
				peer.progress = move_toward(peer.progress,v.progress,0.65)
				s.volley.flash("grip",a.helpers[0].pos,q,0.34)
			if "Y" in code:
				bolt(s,a.p,peer,a.power*0.21)
			else:
				s.volley.flash("siphon",q,a.p,0.41)
				s._damage(peer,a.power*0.17)
			a.charge = minf(a.power*1.45,a.charge+a.power*0.15)
		if "P" in code:
			s._apply_poison(v)
		s._damage(v,a.power*0.18)
	elif a.style=="spore":
		s._apply_poison(v)
		Roles.poison(s,v)
		a.charge = minf(3,a.charge+1)
		var others: Array = s._targets_in_range(a.p,a.r,"area")
		var next := Talents._echo_target(s,others,v.id,a.p,true)
		if not next.is_empty():
			s.volley.flash("venom",a.p,s._e_pos(next),0.28)
			s._apply_poison(next)
			if "C" in code:
				next.curse = 2.0
				next.doom = 0.68
				next.debt = next.get("debt",0)+a.power*0.21
			if "t" in code:
				next.bounty = 2
				next.bounty_time = 4.0
			s._damage(next,a.power*0.19)
		if "e" in code:
			zone(s,a,a.p,"gas",a.r*0.7,0.09,1.65)
		s._damage(v,a.power*0.13)

static func _squeeze(s,a: Dictionary,v: Dictionary) -> void:
	var code: String = a.code
	if "D" in code:
		zone(s,a,a.p,"bind",0.79,0.09,1.9)
	if "C" in code:
		v.curse = 2.0
		v.doom = 0.65
		v.debt = v.get("debt",0)+a.power*0.10
		a.charge += a.power*0.14
	if "P" in code:
		s._apply_poison(v)
		zone(s,a,a.p,"gas",0.76,0.1,1.45)
	if "a" in code:
		Talents.hold(v,"stasis",0.68)
	for other in s._targets_in_range(a.p,a.r*0.81,"area"):
		if other.id!=v.id and Talents.same_route(s,other,v):
			other.progress = move_toward(other.progress,v.progress,0.55 if code=="TT" else 0.26)
			Talents.hold(other,"grasp",0.22)
		s._damage(other,a.power*0.19)

static func _finish_host(s,a: Dictionary,v: Dictionary) -> void:
	var code: String = a.code
	var p: Vector2 = a.p
	if a.style=="spore":
		if "I" in code:
			Talents.hold(v,"ice",0.7)
			Roles.shatter(s,v,a.power*0.44)
		elif "F" in code:
			s.volley.flash("flare",p,p,0.45)
			zone(s,a,p,"fire",1.05,0.17,2.4)
		elif "t" in code:
			s.volley.flash("gold",p,p,0.48)
			v.bounty = 2
			v.bounty_time = 4.0
		else:
			zone(s,a,p,"gas",a.r,0.16,2.0)
		burst(s,a,p,a.r,0.28+0.11*a.charge,"fire" if "F" in code else "poison")
		return
	if "p" in code:
		v.progress = maxf(0,minf(v.progress,a.anchor)-2.0)
		s.volley.flash("return",p,s._e_pos(v),0.46)
	if "P" in code:
		zone(s,a,p,"gas",a.r*0.81,0.13,2.2)
	if "C" in code:
		s.volley.flash("debt",p,p,0.43)
		var due: float = a.charge+a.power*0.38
		s._damage(v,due)
		if "x" in code or code=="CT":
			for other in s._targets_in_range(p,a.r,"area").slice(0,4):
				if other.id!=v.id:
					s.volley.flash("siphon",p,s._e_pos(other),0.35)
					s._damage(other,due*0.40)
	if a.style=="grasp":
		burst(s,a,p,a.r*0.85,0.37,"snare" if "D" in code else "grasp")

# The storm moves upstream as a conductor. Flame and roots leave independent
# hearths on the same arm. A short route folds the front back into the pack.
static func _march(s,a: Dictionary) -> void:
	var code: String = a.code
	var u := clampf((a.age-0.24)/(a.life-0.36),0,1)
	var reach := minf(4.0,1.7+a.r*0.85)
	var depth := minf(a.progress,reach)
	var off := -u*reach
	if off < -depth:
		off = -2*depth-off
	if "h" in code:
		off = -minf(a.progress,reach)*(1.0-absf(2*u-1))
	a.p = road(s,a,off)
	if a.age<a.next:
		return
	a.next += 0.31 if "h" in code else 0.415
	if a.beat<a.helpers.size() or a.beat==3:
		pass_charge(s,a,a.p)
	a.beat += 1
	var p: Vector2 = a.p
	var first: bool = a.beat%2==1
	match a.style:
		"front":
			if "I" in code and first:
				# Each cold plug is shattered by the following fire front.
				burst(s,a,p,0.82,0.11,"ice")
				s.volley.flash("icebud",p,p,0.46)
				a.plug = p
			else:
				if a.has("plug"):
					var plug: Vector2 = a.plug
					a.erase("plug")
					s.volley.flash("steam",plug,plug,0.42)
					burst(s,a,plug,1.12,0.39,"fire")
				zone(s,a,p,"fire",0.78,0.095,1.85)
			if "D" in code:
				zone(s,a,p,"bind",0.77,0.055,2.0)
				burst(s,a,p,0.78,0.09,"snare")
			if "Y" in code:
				var e := victim(s,a,p,a.r,s.TARGET_PRIORITY_MAX_HP)
				if not e.is_empty():
					bolt(s,p,e,a.power*0.28)
			if "P" in code:
				zone(s,a,p,"gas",0.68,0.06,1.8)
				burst(s,a,p,0.82,0.08,"poison")
				var e := victim(s,a,p,a.r,s.TARGET_PRIORITY_NEAREST)
				if not e.is_empty() and first:
					s.volley.launch(s,a.cell,e,a.helpers.back().pos,a.power*0.24)
			burst(s,a,p,0.84,0.15)
		"hedge":
			zone(s,a,p,"bind",0.73,0.07,2.14)
			burst(s,a,p,0.8,0.15,"snare")
			if "F" in code and a.beat>1:
				zone(s,a,a.last,"fire",0.74,0.12,1.85)
			if "S" in code and first:
				_plant(s,a,p)
			for e in s._targets_in_range(p,1.05,"area"):
				if "T" in code and s.route_of(e)==a.route:
					s.volley.flash("grip",p,s._e_pos(e),0.38)
					e.progress = move_toward(e.progress,maxf(0,a.progress+off),0.55)
				if "I" in code:
					Talents.hold(e,"ice",0.43)
					e.frost = 4.0
				if "m" in code:
					e.bounty_time = 3.0
					e.bounty = maxi(1,e.get("bounty",0))
					if not a.seen.has(e.id):
						s.volley.flash("gold",s._e_pos(e),a.helpers.back().pos,0.42)
						a.seen[e.id] = true
		"storm":
			_storm(s,a,p)
	a.last = p

static func _storm(s,a: Dictionary,p: Vector2) -> void:
	var code: String = a.code
	var nearby: Array = s._targets_in_range(p,a.r,"area")
	var src := p
	var remaining := 3 if code.count("Y")>1 else 2
	if "F" in code:
		zone(s,a,p,"fire",0.7,0.085,1.5)
	if code=="YYYG":
		for e in nearby:
			if s.route_of(e)==a.route:
				e.progress = move_toward(e.progress,maxf(0,a.progress-a.beat*0.48),0.45)
	while remaining>0 and not nearby.is_empty():
		var e := Talents._echo_target(s,nearby,-1,src,false,true)
		if e.is_empty():
			break
		nearby.erase(e)
		var q: Vector2 = s._e_pos(e)
		if "I" in code:
			if a.seen.has(e.id) or e.get("frost",0)>0:
				e.frost = 0
				a.seen.erase(e.id)
				Roles.shatter(s,e,a.power*0.11)
			else:
				a.seen[e.id] = true
				e.frost = 3.0
				Talents.hold(e,"ice",0.49)
				s.volley.flash("icebud",q,q,0.44)
				s.volley.flashes.back().hit_id = e.id
		bolt(s,src,e,a.power*(0.22 if remaining==2 else 0.14))
		if "G" in code and remaining==1:
			ray(s,a.helpers.back().pos,q,a.power*0.19)
			s._damage(e,a.power*0.19)
		if "B" in code and remaining==2:
			s.volley.flash("breach",a.helpers[code.find("B")-1].pos,q,0.16)
			s._damage(e,a.power*0.11)
			if code=="YYBG":
				e.progress = maxf(0,e.progress-0.39)
		if "R" in code and remaining==1 and a.beat%2==0:
			s.volley.launch(s,a.cell,e,p,a.power*0.17)
		src = q
		remaining -= 1

static func _plant(s,a: Dictionary,p: Vector2) -> void:
	# Graft onto an existing nearby seed first. A field full of ordinary
	# seeds must not prevent a pair from using its shared ability.
	var seed := {}
	var best := 0.52
	for m in s._fx.mines:
		if m.has("graft"):
			continue
		var distance: float = p.distance_to(m.pos)
		if distance<best:
			best = distance
			seed = m
	if seed.is_empty():
		if s._fx.mines.size()>=s._fx.MAX_MINES:
			return
		seed = {"pos":p,"cell":a.cell,"damage":0.0}
		s._fx.mines.append(seed)
		s.volley.flash("pod",a.origin,p,0.31)
	else:
		s.volley.flash("gold" if "m" in a.code else "pod",a.p,seed.pos,0.31)
	seed.merge({"damage":maxf(seed.damage,a.power*0.34),"combo":true,"graft":a.code,
		"ttl":6.0,"arming":0.30},true)

# Seed payload is copied at planting time. It can wait for a later enemy,
# persists after the cast and never produces another generation of seeds.
static func germinate(s,m: Dictionary,e: Dictionary) -> void:
	var code: String = m.graft
	var a := {"cell":m.cell,"power":m.damage}
	var p: Vector2 = m.pos
	if "F" in code:
		zone(s,a,p,"fire",1.04,0.37,2.35)
		s.volley.flash("flare",p,p,0.48)
	if "D" in code:
		zone(s,a,p,"bind",0.89,0.23,2.1)
		burst(s,a,p,0.9,0.15,"snare")
	if "P" in code:
		zone(s,a,p,"gas",1.18,0.23,2.12)
		burst(s,a,p,1.18,0.09,"poison")
	if "Y" in code:
		for other in s._targets_in_range(p,1.65,"area").slice(0,3):
			Talents.hold(other,"ice",0.59)
			bolt(s,p,other,m.damage*0.68)
	if "p" in code:
		e.progress = maxf(0,e.progress-1.6)
		s.volley.flash("return",p,s._e_pos(e),0.37)
	if "m" in code:
		burst(s,a,p,1.12,0.12,"gold")
		s.volley.flash("gold",p,p,0.46)

static func _traps(s,a: Dictionary) -> void:
	var code: String = a.code
	if a.age>=a.next and a.beat<4:
		var offset: float = a.beat*0.81*(-1 if a.progress>=2.43 else 1)
		var p := road(s,a,offset)
		a.p = p
		if a.style=="bud":
			_plant(s,a,p)
		elif a.style=="wire":
			if a.beat%2==0:
				var end := road(s,a,offset+(-0.81 if offset<0 or a.progress>=2.43 else 0.81))
				a.nodes.append({"p":p,"end":end,"age":0.0,"hits":{},"left":3})
		else:
			a.nodes.append({"p":p,"age":0.0,"left":1})
			burst(s,a,p,0.79,0.07,"ice")
		pass_charge(s,a,p)
		a.next += 0.33
		a.beat += 1
	if a.style=="bud" and a.beat==4:
		a.life = a.age

static func watches(s,a: Dictionary,dt: float) -> void:
	for n in a.nodes:
		if n.left<=0:
			continue
		n.age += dt
		if n.age<0.31:
			continue
		if a.style=="wire":
			_wire(s,a,n)
		elif a.style=="ice":
			var e := victim(s,a,n.p,0.72,s.TARGET_PRIORITY_NEAREST)
			if not e.is_empty() or n.age>=1.66:
				_break_ice(s,a,n,e)
				n.left = 0

static func _break_ice(s,a: Dictionary,n: Dictionary,e: Dictionary) -> void:
	var p: Vector2 = n.p
	var code: String = a.code
	s.volley.flash("shard",p,p,0.39)
	if "F" in code:
		s.volley.flash("steam",p,p,0.49)
		zone(s,a,p,"fire",0.7,0.07,1.55)
	if "D" in code:
		zone(s,a,p,"bind",0.81,0.08,2.06)
	if "P" in code:
		zone(s,a,p,"gas",0.82,0.08,1.93)
	var nearby: Array = s._targets_in_range(p,1.16,"area")
	for v in nearby:
		if "P" in code:
			s._apply_poison(v)
		if "Y" in code:
			bolt(s,p,v,a.power*0.13)
			s.volley.flashes.back().ground = true
		v.frost = 4.0
		Talents.hold(v,"stasis" if "a" in code else "ice",0.88 if "a" in code else 0.35)
		s._damage(v,a.power*0.29)
	if not e.is_empty():
		Roles.shatter(s,e,a.power*0.13)

static func _wire(s,a: Dictionary,n: Dictionary) -> void:
	for e in s._targets_in_range(n.p,1.36,"area"):
		var q: Vector2 = s._e_pos(e)
		if n.hits.has(e.id) or q.distance_to(Geometry2D.get_closest_point_to_segment(q,n.p,n.end))>0.43:
			continue
		n.hits[e.id] = true
		n.left -= 1
		s.volley.flash("clamp",n.p,n.end,0.36)
		s.volley.flashes.back().contact = q
		for src in [a.origin,a.helpers[a.code.find("B",1)-1].pos]:
			s.volley.flash("breach",src,q,0.19)
			s.volley.flashes.back().hit_id = e.id
		if "Y" in a.code:
			bolt(s,n.p,e,a.power*0.19)
			Talents.hold(e,"shock",0.39)
		if "G" in a.code:
			ray(s,n.end,q,a.power*0.23)
			s._damage(e,a.power*0.23)
		if "R" in a.code:
			s.volley.launch(s,a.cell,e,n.p,a.power*0.25)
			if a.code.count("R")>1:
				s.volley.launch(s,a.cell,e,n.end,a.power*0.19)
		s._damage(e,a.power*0.57)
		if n.left==0:
			return

# A second weapon intercepts each shell in flight. Its payload is resolved
# only when the real shell lands, including if its original target died.
static func _battery(s,a: Dictionary) -> void:
	if a.age<a.next:
		return
	var code: String = a.code
	var target := victim(s,a,a.origin,s.tower_range(a.cell),s.target_priority(a.cell))
	if target.is_empty():
		return
	var q: Vector2 = s._e_pos(target)
	if a.style=="salvo":
		var donor: Dictionary = a.helpers[a.beat%code.count("R")]
		s.volley.launch(s,a.cell,target,donor.pos,a.power*0.32)
		var shell: Dictionary = s.volley.running.back()
		shell.life = 0.49
		shell.recipe = code
		shell.gun = a.origin
		shell.armed = false
		shell.lens = a.helpers.back().pos
		donor.ref.flash = 0.3
		a.next += 0.43 if code.count("R")==1 else 0.29
	else:
		# A temporary mirror above the road bends the optical path. Enemies on
		# either segment are hit once, even when the beam doubles back.
		var turn := -1.0 if a.progress>=2.0 else 1.0
		var focus := road(s,a,turn*(0.43+a.beat*0.42))+Vector2(0,-0.84)
		if a.beat==0:
			a.last = focus
		else:
			a.last = a.p
		a.p = focus
		pass_charge(s,a,focus)
		var damage: float = a.power*0.24
		var end: Vector2 = q
		s.volley.flash("facet",focus,q,0.22)
		s.volley.flashes.back().hit_id = target.id
		for e in s.enemies:
			if e.hp<=0:
				continue
			var x: Vector2 = s._e_pos(e)
			if x.distance_to(Geometry2D.get_closest_point_to_segment(x,a.origin,focus))>0.36 and x.distance_to(Geometry2D.get_closest_point_to_segment(x,focus,end))>0.36:
				continue
			if "C" in code:
				e.curse = 2.0
				e.debt = e.get("debt",0.0)+damage*0.28
				e.doom = 0.41
			if "I" in code:
				Talents.hold(e,"ice",0.22)
				e.frost = 3.0
			if "p" in code and not a.seen.has(e.id):
				e.progress = maxf(0,e.progress-2.0)
				s.volley.flash("return",x,s._e_pos(e),0.38)
				a.seen[e.id] = true
			s._damage(e,damage)
		if "F" in code:
			zone(s,a,q,"fire",0.75,0.083,1.72)
		if "R" in code:
			s.volley.flash("breach",a.helpers.back().pos,focus,0.18)
			s.volley.launch(s,a.cell,target,focus,a.power*0.15)
			if code.count("R")>1:
				s.volley.launch(s,a.cell,target,a.helpers[1].pos,a.power*0.15)
		a.next += 0.32 if "h" in code else 0.44
	a.beat += 1

static func intercept(s,a: Dictionary,u: float) -> void:
	if not a.armed and u>=0.32:
		a.armed = true
		s.volley.flash("breach",a.gun,a.p,0.15)
		s.volley.flashes.back().carrier_end = a
		if "G" in a.recipe:
			ray(s,a.lens,a.p,a.power*0.54,0.22)
			s.volley.flashes.back().carrier_end = a
		if "Y" in a.recipe:
			s.volley.flash("current",a.lens,a.p,0.2)
			s.volley.flashes.back().carrier_end = a
	if u<1:
		return
	var other: Array = s._targets_in_range(a.p,1.94,"area")
	for e in other.slice(0,3):
		var q: Vector2 = s._e_pos(e)
		if "G" in a.recipe:
			ray(s,a.p,q,a.power*0.45)
		elif "Y" in a.recipe:
			bolt(s,a.p,e,a.power*0.20)
			Talents.hold(e,"shock",0.25)
		else:
			s.volley.flash("breach",a.p,q,0.17)
		s._damage(e,a.power*0.45)
