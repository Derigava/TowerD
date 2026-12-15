extends RefCounted
const Road := preload("res://scripts/weather/road.gd")
const Currents := preload("res://scripts/weather/currents.gd")
var road := Road.new()
var currents := Currents.new()
var elapsed := 0.0

func begin(s,id: String) -> void:
	road.bind(s)
	road.seed(id)

func clear_battle(s) -> void:
	elapsed = 0.0
	currents.clear(s)

func snapshot() -> Dictionary:
	return {"sites":road.sites.values().duplicate(true),"growth":road.growth,"raids":currents.raids}

func restore(s,data: Variant) -> void:
	if not data is Dictionary: return
	road.bind(s)
	road.restore(data.get("sites",[]))
	if data.get("raids") is float or data.get("raids") is int: currents.raids = clampi(int(data.raids),0,8)
	if data.get("growth") is float or data.get("growth") is int: road.growth = clampf(data.growth,0,6)

func spawn(s,e: Dictionary,index: int) -> void:
	if "gold" not in s.memory.known: return
	if index%5==2 and not e.has("warden"):
		e.thief = true
		e.adaptation = "gold"
	if currents.raids>0 and index==1:
		currents.raids -= 1
		child(s,e,"gold",0)

func child(s,e: Dictionary,id: String,step: float) -> void:
	var v: Dictionary = s.Chaos._incubator_child(e,s._fresh_id)
	v.merge({"fn2":"","born":true,"adaptation":id,"slow":0.0,"poison":0.0,
		"speed_base":e.get("speed_base",1.0),"progress":step},true)
	s._register_child_route(e,v)
	if id=="loop" and "frost" in s.memory.known:
		s.Talents.hold(v,"ice",1.4)
	s.enemies.append(v)
	s.volley.flash("return" if id=="loop" else "flare",s._e_pos(e),s._e_pos(v),0.35)

func death(s,e: Dictionary) -> void:
	currents.recover(s,e)
	if e.has("born"): return
	var known: Array = s.memory.known
	var z := road.under(e,true)
	if "roots" in known and z.has("root"): road.grow(z)
	if "venom" in known and (e.get("poison",0)>0 or e.get("toxin_kill",false)):
		z.gas = 5.0
		var exit := road.exit_site(z) if z.has("root") else {}
		if not exit.is_empty(): exit.gas = 5.0
	if "fire" in known and (e.get("burn",0)>0 or e.get("fire_kill",false)):
		z.ash = int(z.get("ash",0))+1
		if z.has("root"): road.ignite(z)
		if "frost" in known or cold(e):
			z.erase("ash")
			z.glass = 1
		elif z.ash>=3:
			z.erase("ash")
			child(s,e,"fire",z.step)

func cold(e: Dictionary) -> bool:
	return e.get("frost",0)>0 or e.get("holds",{}).has("ice")

func shatter(s,e: Dictionary) -> void:
	var z := road.under(e)
	if not z.erase("glass"): return
	var p: Vector2 = s._e_pos(e)
	s.volley.flash("shard",p,p,0.35)
	for other in s._targets_in_range(p,1.55,"area"):
		if other.id!=e.id: s._damage(other,4.0+0.12*e.max_hp)

func echo(e: Dictionary,step: float) -> void:
	if e.has("born") or e.has("past"): return
	e.past = step
	e.echo_in = 1.6
	e.adaptation = "loop"

func tick(s,dt: float) -> void:
	elapsed += dt
	if elapsed<0.099999: return
	var delta := elapsed
	elapsed = 0.0
	road.bind(s)
	var known: Array = s.memory.known
	road.tick(delta,known)
	currents.tick(s,road,delta)
	var echoes := []
	var line := []
	for e in s.enemies:
		if e.hp<=0: continue
		if e.has("echo_in"):
			e.echo_in -= delta
			if e.echo_in<=0:
				e.erase("echo_in")
				echoes.append(e)
		var z := road.under(e)
		if not z.is_empty(): contact(s,e,z,known)
		else: e.erase("last_site")
		if "charge" in known and e.get("charge",0)>0: currents.conduct(s,e)
		if "frost" in known: line.append(e)
	for e in echoes:
		if e.hp>0: child(s,e,"loop",e.past)
	if not line.is_empty(): queue_ice(s,line)

func contact(s,e: Dictionary,z: Dictionary,known: Array) -> void:
	var first: bool = e.get("last_site",-1)!=z.step
	e.last_site = z.step
	if z.has("ice") and not z.has("cool"):
		z.cool = 4.0
		e.adaptation = "frost"
		s.Talents.hold(e,"ice",1.25)
	if z.has("ash") and cold(e):
		z.erase("ash")
		z.glass = 1
	if z.has("ember") or z.has("flame"): e.burn = maxf(e.get("burn",0),1.5)
	if z.has("gas"):
		if e.get("burn",0)>0 and "fire" in known:
			z.erase("gas")
			var p: Vector2 = s._e_pos(e)
			s.volley.flash("flare",p,p,0.38)
			for v in s._targets_in_range(p,1.6,"area"): s._damage(v,5+0.18*e.max_hp)
		elif first:
			s._apply_poison(e)
			if not e.has("inhaled"):
				e.inhaled = true
				e.rush = 0.85
			e.adaptation = "venom"
	if z.has("ion"): e.charge = maxf(e.get("charge",0),2.0)
	if z.has("prism"):
		e.prismatic = true
		e.adaptation = "beam"
	if z.has("rift") and e.get("frozen",0)<=0 and first and not e.has("past") and not e.has("born") and not e.has("warden"):
		echo(e,e.progress)
		e.progress = maxf(0,e.progress-1.5)
		s.volley.flash("return",road.point(s,z),s._e_pos(e),0.34)
		return
	if not z.has("root"): return
	if e.get("burn",0)>0:
		road.ignite(z)
	elif first and not e.has("burrowed") and not e.has("warden") and e.get("frozen",0)<=0:
		var exit := road.exit_site(z)
		if exit.is_empty(): return
		# One chance per traveller. A continuous thicket must not roll again
		# at every cell until the entire column has skipped the defence.
		e.burrowed = true
		z.visits = int(z.get("visits",0))+1
		if int(z.visits)%3!=0: return
		e.adaptation = "roots"
		s.Talents.hold(e,"emerge",0.45)
		s.volley.flash("burrow",s._e_pos(e),road.point(s,exit),0.45)
		s.volley.flashes.back().merge({"arm":z.arm,"entry":e.progress,"exit":exit.step})
		e.progress = float(exit.step)

# Sort once per weather pulse. A packed queue shortens the leader's freeze.
func queue_ice(s,line: Array) -> void:
	line.sort_custom(func(a,b): return a.progress>b.progress)
	var fronts := {}
	for e in line:
		var arm: int = e.get("arm",0)
		e.erase("barrier")
		if e.get("frozen",0)>0 and cold(e):
			fronts[arm] = e
			continue
		if fronts.has(arm) and fronts[arm].progress-e.progress<1.4:
			var front: Dictionary = fronts[arm]
			e.barrier = maxf(e.progress,front.progress-0.2)
			if front.progress-e.progress<0.38:
				e.queued = true
				front.frozen = maxf(0,front.frozen-0.06)
		elif e.erase("queued"):
			e.rush = 0.9
			s.volley.flash("shard",s._e_pos(e),s._e_pos(e),0.22)
