extends RefCounted
## A cast is owned by the simulation. Only world coordinates and ages are
## exported to the renderer. Moving a body never changes its assigned road.
const Talents := preload("res://scripts/m2/talents.gd")
const Great := preload("res://scripts/m2/great_combos.gd")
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
		if not s.connected_tower(a.cell) or not s.connected_tower(h.cell) or not is_same(s.towers.get(h.cell),h.ref):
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
		s.memory.world.break_guard(s,e,a.code)
		match kind:
			"poison":
				s._apply_poison(e)
				e.venom = mini(3,int(e.get("venom",0))+1)
			"fire": Roles.kindle(s,e)
			"shock","ice","snare","stasis": Talents.hold(e,kind,0.46)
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
	if not s.connected_tower(a.cell) or not s.connected_tower(h.cell) or not is_same(s.towers.get(h.cell),h.ref):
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
		"front","hedge","storm":
			if a.code=="YYYG": Great.gravity(s,a,dt)
			_march(s,a)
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
			s.volley.flash("siphon",q,a.p,0.41)
			s._damage(peer,a.power*0.17)
			a.charge = minf(a.power*1.45,a.charge+a.power*0.15)
		s._damage(v,a.power*0.18)
	elif a.style=="spore":
		s._apply_poison(v)
		Roles.poison(s,v)
		a.charge = minf(3,a.charge+1)
		var others: Array = s._targets_in_range(a.p,a.r,"area")
		if code=="Pte": Great.sample(s,a,others)
		var next := Talents._echo_target(s,others,v.id,a.p,true)
		if not next.is_empty():
			s.volley.flash("venom",a.p,s._e_pos(next),0.28)
			s._apply_poison(next)
			s._damage(next,a.power*0.19)
		if "e" in code:
			zone(s,a,a.p,"gas",a.r*0.7,0.09,1.65)
		s._damage(v,a.power*0.13)

static func _squeeze(s,a: Dictionary,v: Dictionary) -> void:
	var code: String = a.code
	if "C" in code:
		v.curse = 2.0
		v.doom = 0.65
		v.debt = v.get("debt",0)+a.power*0.10
		a.charge += a.power*0.14
	if "P" in code:
		s._apply_poison(v)
		zone(s,a,a.p,"gas",0.76,0.1,1.45)
	for other in s._targets_in_range(a.p,a.r*0.81,"area"):
		if other.id!=v.id and Talents.same_route(s,other,v):
			other.progress = move_toward(other.progress,v.progress,0.55 if code=="TT" else 0.26)
			Talents.hold(other,"grasp",0.22)
		s._damage(other,a.power*0.19)

static func _finish_host(s,a: Dictionary,v: Dictionary) -> void:
	var code: String = a.code
	var p: Vector2 = a.p
	if a.style=="spore":
		if "F" in code:
			s.volley.flash("flare",p,p,0.45)
			zone(s,a,p,"fire",1.05,0.17,2.4)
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
		if "x" in code:
			for other in s._targets_in_range(p,a.r,"area").slice(0,4):
				if other.id!=v.id:
					s.volley.flash("siphon",p,s._e_pos(other),0.35)
					s._damage(other,due*0.40)
	if a.style=="grasp":
		burst(s,a,p,a.r*0.85,0.37,"grasp")

# The storm moves upstream as a conductor. Flame and roots leave independent
# hearths on the same arm. A short route folds the front back into the pack.
static func march_position(s,a: Dictionary,age: float) -> Vector2:
	var code: String = a.code
	var u := clampf((age-0.24)/(a.life-0.36),0,1)
	var reach := minf(4.0,1.7+a.r*0.85)
	var depth := minf(a.progress,reach)
	var off := -u*reach
	if off < -depth:
		off = -2*depth-off
	if "h" in code:
		off = -minf(a.progress,reach)*(1.0-absf(2*u-1))
	return a.first if code=="YYYG" else road(s,a,off)

static func _march(s,a: Dictionary) -> void:
	var code: String = a.code
	a.p = march_position(s,a,a.age)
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
			if code=="FIY": Great.capacitor(s,a,p)
			burst(s,a,p,0.84,0.15)
		"hedge":
			zone(s,a,p,"bind",0.73,0.07,2.14)
			burst(s,a,p,0.8,0.15,"snare")
			if first: _plant(s,a,p)
		"storm":
			_storm(s,a,p)
	a.last = p

static func _storm(s,a: Dictionary,p: Vector2) -> void:
	var code: String = a.code
	var nearby: Array = s._targets_in_range(p,a.r,"area")
	var src := p
	var remaining := 3 if code.count("Y")>1 else 2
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
		var charged: bool = e.get("charge",0)>0
		s.memory.world.break_guard(s,e,code)
		bolt(s,src,e,a.power*(0.22 if remaining==2 else 0.14))
		if code=="Yh" and charged and not a.seen.has(e.id):
			# Drain a charged target once to return a shot to the nearest ally.
			var ally := Vector2i(-1,-1)
			var best := 2.25
			for cell in s.towers:
				if cell==a.cell or s._cd.get(cell,0)<=0: continue
				if not s.connected_tower(cell) or not s.ATTACKERS.has(s.towers[cell].id): continue
				var d: float = q.distance_squared_to(s._center(cell))
				if d<best or (d==best and cell<ally):
					best = d
					ally = cell
			if ally.x>=0:
				a.seen[e.id] = true
				e.charge = 0.0
				s._cd[ally] = 0.0
				s.volley.flash("current",q,s._center(ally),0.24)
		if "G" in code and remaining==1:
			ray(s,a.helpers.back().pos,q,a.power*0.19)
			s._damage(e,a.power*0.19)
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
	if a.style=="bud":
		a.nodes.append({"p":seed.pos,"age":0.0,"left":1})
	seed.merge({"damage":maxf(seed.damage,a.power*0.34),"combo":true,"graft":a.code,
		"ttl":6.0,"arming":0.30},true)

# Seed payload is copied at planting time. It can wait for a later enemy,
# persists after the cast and never produces another generation of seeds.
static func germinate(s,m: Dictionary,e: Dictionary) -> void:
	var code: String = m.graft
	var a := {"cell":m.cell,"power":m.damage,"code":code}
	var p: Vector2 = m.pos
	if "F" in code:
		zone(s,a,p,"fire",1.04,0.37,2.35)
		s.volley.flash("flare",p,p,0.48)
		s.volley.flashes.back().combo_art = code
	if "D" in code:
		zone(s,a,p,"bind",0.89,0.23,2.1)
		burst(s,a,p,0.9,0.15,"snare")
	if "P" in code:
		zone(s,a,p,"gas",1.18,0.23,2.12)
		burst(s,a,p,1.18,0.09,"poison")
	if "p" in code:
		e.progress = maxf(0,e.progress-1.6)
		s.volley.flash("return",p,s._e_pos(e),0.37)
		s.volley.flashes.back().combo_art = code

static func _traps(s,a: Dictionary) -> void:
	var code: String = a.code
	if a.age>=a.next and a.beat<4:
		if code=="BRRGB":
			Great.field(a)
			return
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
	s.volley.flash("shard",p,p,0.39)
	s.volley.stasis.append({"p":p,"ttl":0.88})
	for v in s._targets_in_range(p,1.16,"area"):
		v.frost = 4.0
		Talents.hold(v,"stasis",0.88)
		s._damage(v,a.power*0.29)
	if not e.is_empty():
		Roles.shatter(s,e,a.power*0.13)

static func _wire(s,a: Dictionary,n: Dictionary) -> void:
	for e in s._targets_in_range(n.p.lerp(n.end,0.5),1.36,"area"):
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
			if "p" in code and not a.seen.has(e.id):
				e.progress = maxf(0,e.progress-2.0)
				s.volley.flash("return",x,s._e_pos(e),0.38)
				a.seen[e.id] = true
			s._damage(e,damage)
		if "F" in code:
			zone(s,a,q,"fire",0.75,0.083,1.72)
		a.next += 0.44
	a.beat += 1

static func intercept(s,a: Dictionary,u: float) -> void:
	if not a.armed and u>=0.32:
		a.armed = true
		s.volley.flash("breach",a.gun,a.p,0.15)
		s.volley.flashes.back().carrier_end = a
		if "G" in a.recipe:
			ray(s,a.lens,a.p,a.power*0.54,0.22)
			s.volley.flashes.back().carrier_end = a
	if u<1:
		return
	var other: Array = s._targets_in_range(a.p,1.94,"area")
	for e in other.slice(0,3):
		var q: Vector2 = s._e_pos(e)
		if "G" in a.recipe:
			ray(s,a.p,q,a.power*0.45)
		else:
			s.volley.flash("breach",a.p,q,0.17)
		s._damage(e,a.power*0.45)
