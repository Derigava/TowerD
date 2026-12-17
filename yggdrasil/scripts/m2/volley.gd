extends RefCounted
const Crossing := preload("res://scripts/m2/crossing.gd")
const Living := preload("res://scripts/m2/living_combo.gd")
const Talents := preload("res://scripts/m2/talents.gd")
const Placement := preload("res://scripts/m2/placement.gd")
var running := []
var stasis := []
var flashes := []
var beams := {}
var mirrors := {}

func clear() -> void:
	running.clear()
	stasis.clear()
	flashes.clear()
	beams.clear()
	mirrors.clear()

func flash(kind: String,a: Vector2,b: Vector2,life: float) -> void:
	if flashes.size()>=80:
		flashes.pop_front()
	flashes.append({"kind":kind,"from":a,"to":b,"life":life,"ttl":life})

func tick(s,dt: float) -> void:
	beams.clear()
	mirrors.clear()
	for i in range(flashes.size()-1,-1,-1):
		flashes[i].ttl -= dt
		if flashes[i].ttl<=0:
			flashes.remove_at(i)
	for i in range(stasis.size()-1,-1,-1):
		stasis[i].ttl -= dt
		if stasis[i].ttl<=0: stasis.remove_at(i)
	for i in range(running.size()-1,-1,-1):
		var action: Dictionary = running[i]
		if action.mode=="orbit" and (action.tower.has("bound") or action.tower.has("discord") or action.helpers.any(func(member): return member.ref.has("bound") or member.ref.has("discord"))):
			running.remove_at(i)
			continue
		if action.mode=="shell" and not stasis.is_empty() and _frozen(action.p): continue
		action.age += dt
		var previous_flash = flashes.back() if not flashes.is_empty() else null
		if action.mode=="shell":
			_shell(s,action)
		elif action.mode=="orbit":
			_orbit(s,action)
		elif is_same(s.towers.get(action.cell),action.tower) and Living.together(s,action):
			if action.has("gate"):
				Crossing.contact(s,action,dt)
			else:
				Living.step(s,action,dt)
				Living.watches(s,action,dt)
			if action.style=="mirror" and action.beat>0 and action.age<action.life:
				mirrors[action.cell] = action.p
		else:
			running.remove_at(i)
			continue
		# Preserve the recipe on each impact, even after its caster expires.
		for j in range(flashes.size()-1,-1,-1):
			if is_same(flashes[j],previous_flash): break
			flashes[j].combo_art = action.get("code",action.get("recipe",""))
		if action.age>=action.life:
			running.remove_at(i)

func _frozen(p: Vector2) -> bool:
	for field in stasis:
		if p.distance_squared_to(field.p)<=1.16*1.16: return true
	return false

func launch(s,c: Vector2i,target: Dictionary,start: Vector2,power: float) -> void:
	var p: Vector2 = s._e_pos(target)
	running.append({"mode":"shell","cell":c,"age":0.0,"life":0.24,"target":target.id,
		"start":start,"p":start,"angle":start.angle_to_point(p),"aim":p,"power":power})

func _track(s,a: Dictionary,retarget: bool) -> void:
	var closest := INF
	var victim := {}
	for e in s.enemies:
		if e.hp<=0:
			continue
		if e.id==a.target or a.target in e.get("merged_ids",[]):
			victim = e
			break
		if retarget:
			var d: float = s._e_pos(e).distance_squared_to(a.aim)
			if d<closest and d<9.0:
				victim = e
				closest = d
	if not victim.is_empty():
		a.target = victim.id
		a.aim = s._e_pos(victim)

func _shell(s,a: Dictionary) -> void:
	_track(s,a,false)
	var u := minf(1,a.age/a.life)
	var prev: Vector2 = a.p
	a.p = a.start.lerp(a.aim,u)+Vector2.UP*(0.93 if a.has("recipe") else 0.33)*sin(PI*u)
	a.angle = prev.angle_to_point(a.p)
	if a.has("recipe"):
		Living.intercept(s,a,u)
	if u>=1.0:
		for e in s._targets_in_range(a.p,0.95,"area"):
			s._damage(e,a.power)
		flash("rocket_boom",a.p,a.p,0.32)
		flash("flare",a.p,a.p,0.24)

# A different part of the attack is carried by each kind of initiator.
# Data = title, rest, effect, power, radius. Snapshot the cast before tower
# sales. An autonomous projectile can finish after launch; a crew needs its lead.
func begin(s,group: Dictionary,data: Array,target: Dictionary) -> float:
	var code: String = group.code
	var c: Vector2i = group.members[0]
	var t: Dictionary = s.towers[c]
	var origin: Vector2 = s._center(c)
	var point: Vector2 = s._e_pos(target)
	var rank := 0.0
	for member in group.members:
		var tracks: Dictionary = s.towers[member].get("track",{})
		for stat in tracks:
			rank += maxf(0.0,float(tracks[stat])-1.0)
	var power := float(data[3])*(1.0+minf(0.62,rank/group.members.size()*0.038))
	var a := {"mode":"sequence","code":code,"cell":c,"tower":t,"effect":data[2],
		"origin":origin,"aim":point,"target":target.id,"first":point,"p":origin,
		"age":0.0,"next":0.32,"life":1.5,"beat":0,"power":power,"r":float(data[4]),
		"route":s.route_of(target),"progress":float(target.progress),"helpers":[]}
	var positions: Array = group.get("positions", group.members)
	for i in range(1,group.members.size()):
		var helper: Vector2i = group.members[i]
		var helper_pos: Vector2i = positions[i] if i < positions.size() else helper
		a.helpers.append({"pos":s._center(helper_pos),"cell":helper,"position":helper_pos,
			"mirrored":helper_pos != helper,"ref":s.towers[helper],"letter":code[i]})
	running.append(a)
	if group.has("gate"):
		Living.start(a)
		a.gate = group.gate
		a.style = "gate"
		a.p = a.gate.point
		a.duration = {"BB":3.9,"TT":1.88,"GF":2.4}[code]
		a.life = float(data[1])
		return 0.0
	if code[0]=="R":
		# Remove one specific satellite. Its path starts at the same socket at
		# which the renderer showed it on the preceding frame.
		var slot := maxi(0,t.satellites-1)
		t.satellites = slot
		t.salvo = slot
		if slot==0:
			t.erase("salvo")
		var offset := Talents.orbit(t,slot)
		a.mode = "orbit"
		a.ring = floori(slot/3.0)
		a.phase = t.get("spin",0.0)*(1-0.17*a.ring)+TAU*(slot%3)/3.0+1.04*a.ring
		a.p = origin+offset
		a.angle = Vector2(-sin(a.phase),cos(a.phase)*0.52).angle()
		a.life = 2.86 if "G" in code else 1.94
		a.next = 0.55
		a.tail = PackedVector2Array([a.p])
		a.prism = "G" in code
		a.lens = a.helpers[code.find("G")-1] if a.prism else {}
		return 0.0
	Living.start(a)
	return power*0.36

func _orbit(s,a: Dictionary) -> void:
	var t: float = a.age
	_track(s,a,true)
	var prev: Vector2 = a.p
	var wind := smoothstep(0.12,0.54,t)
	var turn: float = float(a.phase)+minf(0.32,t)*(3.6-0.612*a.ring)+maxf(0,t-0.32)*(1.76 if a.prism else 2.43)
	var radius := lerpf((0.62+0.24*a.ring)*Placement.ART_SCALE,1.08,wind)
	var lift := lerpf((0.47+0.10*a.ring)*Placement.ART_SCALE,0.93,wind)
	var path: Vector2 = a.origin+Vector2(cos(turn)*radius,sin(turn)*radius*0.52-lift)
	var dive := smoothstep(a.life-0.48,a.life,t)
	a.p = path.lerp(a.aim,dive)+Vector2.UP*sin(PI*dive)*0.55
	if prev.distance_squared_to(a.p)>0.000001:
		a.angle = prev.angle_to_point(a.p)
	if a.tail[-1].distance_squared_to(a.p)>0.002:
		a.tail.append(a.p)
		if a.tail.size()>11:
			a.tail.remove_at(0)
	if a.prism and t<0.53:
		var lens: Dictionary = a.lens
		if s.connected_tower(lens.cell) and is_same(s.towers.get(lens.cell),lens.ref):
			lens.ref.aim = a.p
			lens.ref.flash = 0.29
	if t>=a.next and dive<=0:
		a.next += 0.43 if a.prism else 0.37
		var list: Array = s._targets_in_range(a.origin,maxf(3.25,a.origin.distance_to(a.aim)+0.3),"single",s.TARGET_PRIORITY_MAX_HP)
		if not list.is_empty():
			var e: Dictionary = list[0]
			s.memory.world.break_guard(s,e,a.code)
			var q: Vector2 = s._e_pos(e)
			if a.prism:
				flash("ray",a.p,q,0.26)
				flashes.back().carrier = a
				var damage: float = a.power*0.29+minf(0.023*e.max_hp,a.power*0.30)
				flashes.back().power = damage/0.26
				s._damage(e,damage)
			if "Y" in a.code:
				flash("current",a.p,q,0.21)
				flashes.back().carrier = a
				Talents.hold(e,"shock",0.25)
				s._damage(e,a.power*0.17)
			if "B" in a.code:
				flash("breach",a.p,q,0.18)
				flashes.back().carrier = a
				s._damage(e,a.power*0.14)
	if t<a.life:
		return
	flash("rocket_boom",a.p,a.p,0.36)
	flash("nova",a.p,a.p,0.49)
	for e in s._targets_in_range(a.p,a.r,"area"):
		s.memory.world.break_guard(s,e,a.code)
		s._damage(e,a.power*(1.32 if a.prism else 1.06))
		if a.effect=="stun":
			Talents.hold(e,"shock",0.9)
	if a.effect in ["fire","gas"]:
		s._fx._add_zone(a.p,a.r,a.power*0.23,3.0,a.cell)
		s._fx.zones.back().merge({"combo":true,"effect":a.effect})
	s._emit_shot(a.p,a.p,"nova")
	s.shots.back().ttl = 0.23
