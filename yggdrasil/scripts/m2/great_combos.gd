extends RefCounted
const Talents := preload("res://scripts/m2/talents.gd")
const Roles := preload("res://scripts/m2/roles.gd")

# The second turret sets the long axis. A crossing can spend only one
# edge per enemy at a vertex, even when two edges touch it at once.
static func field(a: Dictionary) -> void:
	var axis: Vector2 = a.origin.direction_to(a.helpers.back().pos)
	var across := axis.orthogonal()
	var corners := [axis*1.35,across*0.78,-axis*1.35,-across*0.78]
	for i in 4:
		a.nodes.append({"p":a.first+corners[i],"end":a.first+corners[(i+1)%4],
			"age":0.0,"hits":a.seen,"left":3})
	a.beat = 4

# Draw along the route, never across the gap between two arms.
static func gravity(s,a: Dictionary,dt: float) -> void:
	var collapse: bool = a.age>=a.life-0.16
	for e in s.enemies:
		if e.hp<=0 or absf(e.progress-a.progress)>a.r or s.route_of(e)!=a.route: continue
		if collapse:
			if a.seen.has(e.id): continue
			a.seen[e.id] = true
			var p: Vector2 = s._e_pos(e)
			e.progress = maxf(0,e.progress-1.35)
			s.volley.flash("return",p,s._e_pos(e),0.36)
		else:
			e.progress = move_toward(e.progress,a.progress,dt*1.85)
			Talents.hold(e,"void",0.1)

# Condense one discharge from the bodies actually touched by the front.
static func capacitor(s,a: Dictionary,p: Vector2) -> void:
	for e in s._targets_in_range(p,0.85,"area"):
		if a.seen.has(e.id): continue
		a.seen[e.id] = true
		s.volley.flash("current",s._e_pos(e),a.helpers.back().pos,0.21)
	if a.next<a.life or a.seen.is_empty(): return
	var targets: Array = s._targets_in_range(a.first,a.r+1.0,"single",s.TARGET_PRIORITY_MAX_HP)
	if targets.is_empty(): return
	var target: Dictionary = targets[0]
	s.volley.flash("current",a.helpers.back().pos,s._e_pos(target),0.42)
	s._damage(target,a.power*(0.52+0.21*mini(6,a.seen.size())))

# The first foreign status is distilled only once. It is paid for with
# the next production tick, and only if there is a recipient.
static func sample(s,a: Dictionary,pack: Array) -> void:
	if a.has("sampled"): return
	var lab: Dictionary = a.helpers[0].ref
	for e in pack:
		for kind in ["burn","frost","curse"]:
			if e.get(kind,0)<=0: continue
			lab.stone = {"kind":kind,"pos":a.p,"radius":a.r}
			a.sampled = true
			s.volley.flash("gold",s._e_pos(e),a.helpers[0].pos,0.36)
			return

static func distill(s,cell: Vector2i,lab: Dictionary) -> bool:
	var stone: Dictionary = lab.stone
	lab.erase("stone")
	var used := false
	for e in s._targets_in_range(stone.pos,stone.radius,"area"):
		if e.get("poison",0)<=0 or e.get(stone.kind,0)>0: continue
		match stone.kind:
			"burn": Roles.kindle(s,e)
			"frost":
				e.frost = 3.0
				Talents.hold(e,"ice",0.45)
			"curse":
				e.curse = 3.0
				e.doom = 0.78
		used = true
		s.volley.flash("gold",s._center(cell),s._e_pos(e),0.32)
	return used

static func harvest(s,m: Dictionary) -> void:
	if m.get("graft","")!="DSm": return
	s.memory.reactions.pay(s,1)
	s.volley.flash("gold",m.pos,s._center(m.cell),0.35)
