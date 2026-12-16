extends RefCounted
## Mechanics of individual weapons. Secondary damage passes through Chaos.hurt,
## but never re-enters on_hit: reflections and shatters cannot feed themselves.
const Talents := preload("res://scripts/m2/talents.gd")

static func armour(e: Dictionary,portion: float) -> float:
	# A large body is worth specialising against even after a multi-wave merger.
	return minf(float(e.get("max_hp",0)),3000.0*float(e.get("merge_count",1)))*portion*(0.50 if e.has("warden") else 1.0)

static func repeated(s,e: Dictionary,id: String,power: float) -> float:
	if e.get("resonance","")!=id: return power
	e.beats=e.get("beats",0)+1
	if e.beats<3: return power
	if e.beats==3:
		s.volley.flash("shard",s._e_pos(e),s._e_pos(e),0.28)
		e.rush=1.4
	return power*0.20

static func turret(s,c: Vector2i,e: Dictionary,dmg: float) -> void:
	var t: Dictionary = s.towers[c]
	var p: Vector2 = s._e_pos(e)
	t.burst_count = (int(t.get("burst_count",0))+1)%3
	var power := dmg
	if t.burst_count==0:
		power = dmg*1.5+maxf(0.0,dmg-4.0)*2.2+armour(e,0.095)*smoothstep(4,8,dmg)
		s.volley.flash("breach",s._center(c),p,0.19)
	power=repeated(s,e,"turret",power)
	s._damage(e,power)
	s._fx.on_hit(s,c,e,power)
	if e.hp<0:
		var excess := -float(e.hp)
		var fresh: Array = s._targets_in_range(s._center(c),s.tower_range(c),"single",s.target_priority(c))
		if not fresh.is_empty():
			s._damage(fresh[0],excess)
			s._emit_shot(p,s._e_pos(fresh[0]),"turret")

static func laser(s,c: Vector2i,e: Dictionary,dt: float,dps: float,lock_time: float) -> void:
	var strength := smoothstep(0.15,1.4,lock_time)
	var output := dps*(1+strength*1.25)+minf(dps*4.5,armour(e,0.105))*strength
	s.lasers.power[c] = output
	var heat := output*dt
	if "beam" in s.memory.known or "fire" in s.memory.known:
		heat = s.memory.world.currents.refract(s,s.memory.world.road,c,e,heat)
	s._damage(e,heat)
	s._fx.on_hit(s,c,e,heat)
	if strength<=0:
		return
	var a: Vector2 = s.volley.mirrors.get(c,s._center(c))
	var p: Vector2 = s._e_pos(e)
	var dir := a.direction_to(p)
	var length: float = s.tower_range(c)
	var far := 0.0
	var end := p
	var pierced := PackedVector2Array()
	for other in s.enemies:
		if other.id==e.id or other.hp<=0:
			continue
		var q: Vector2 = s._e_pos(other)
		var along := dir.dot(q-a)
		if along<0 or along>length or absf(dir.cross(q-a))>0.39:
			continue
		s._damage(other,heat*0.67*strength)
		if pierced.size()<8:
			pierced.append(q)
		if along>far:
			far = along
			end = q
	if not pierced.is_empty():
		s.volley.beams[c] = [p,end if far>a.distance_to(p) else p,strength,output*0.67*strength,pierced]

static func poison(s,e: Dictionary) -> void:
	# Only direct cloud exposure concentrates venom. Reapplying a modifier
	# through a 60 Hz zone can extend poisoning but cannot create 60 doses.
	if e.has("filter"): return
	e.venom = mini(3,int(e.get("venom",0))+1)
	if e.venom==3:
		s._damage(e,armour(e,0.079))
		s.volley.flash("venom",s._e_pos(e),s._e_pos(e),0.28)

static func spread(s,e: Dictionary) -> void:
	if e.get("venom",0)<2 or e.get("poison",0)<=0:
		return
	var p: Vector2 = s._e_pos(e)
	var next := Talents._echo_target(s,s._targets_in_range(p,1.5,"area"),e.id,p)
	if not next.is_empty():
		s._apply_poison(next)
		next.venom = maxi(1,next.get("venom",0))
		s.volley.flash("venom",p,s._e_pos(next),0.29)

static func frost(s,cell: Vector2i,e: Dictionary,dmg: float) -> void:
	if "frost" in s.memory.known and not e.has("exposed"):
		if e.has("cracked") or e.has("melt"): return
		e.cold_hits=e.get("cold_hits",0)+1
		if e.cold_hits>=4:
			e.cracked=true
			e.fracture=0
			e.melt=2.0
			s.memory.world.road.under(e,true).thaw=2.0
			s.memory.world.currents.thaw(s,e)
			return
	e.fracture = int(e.get("fracture",0))+1
	if e.fracture<2:
		return
	e.fracture = 0
	Talents.hold(e,"ice",0.48)
	shatter(s,e,dmg*2.5)

static func shatter(s,e: Dictionary,power: float) -> void:
	var p: Vector2 = s._e_pos(e)
	var amount := power+armour(e,0.086)
	s._damage(e,amount)
	s.volley.flash("shard",p,p,0.30)
	var left := 3
	for other in s._targets_in_range(p,1.23,"area"):
		if other.id==e.id:
			continue
		s._damage(other,power*0.94)
		s.volley.flash("shard",p,s._e_pos(other),0.22)
		left -= 1
		if left==0:
			break

static func electric(s,e: Dictionary,dmg: float) -> void:
	var p: Vector2 = s._e_pos(e)
	var seen := {e.id:true}
	for hop in 3:
		var near: Array = s._targets_in_range(p,1.55,"area").filter(func(x): return not seen.has(x.id))
		var next := Talents._echo_target(s,near,-1,p,false,true)
		if next.is_empty():
			break
		var charged: bool = next.get("charge",0)>0
		var q: Vector2 = s._e_pos(next)
		s._damage(next,dmg*pow(0.79,hop+1)*(1.6 if charged else 1.0))
		next.charge = 0.0 if charged else 2.0
		seen[next.id] = true
		s.volley.flash("current",p,q,0.14)
		p = q

static func harvest_mine(s,e: Dictionary,mine: Dictionary) -> void:
	var p: Vector2 = mine.pos
	var point: Vector2 = s._e_pos(e)
	s.volley.flash("pod",p,point,0.32)
	for other in s._targets_in_range(p,1.0,"area"):
		if other.id!=e.id:
			s._damage(other,mine.damage*0.8)

static func kindle(s,e: Dictionary) -> void:
	# Rekindle after leaving a hearth, rather than gaining a separate burn
	# stack per animation frame. Toxic vapour briefly flares on first contact.
	if e.get("burn",0.0)<=0 and e.get("poison",0.0)>0:
		var p: Vector2 = s._e_pos(e)
		s.volley.flash("flare",p,p,0.32)
		for other in s._targets_in_range(p,0.78,"area"):
			s._damage(other,7.0+armour(other,0.016))
	e.burn = maxf(1.8,e.get("burn",0.0))

static func cash_out(s,e: Dictionary) -> void:
	var debt: float = e.get("debt",0.0)
	e.debt = 0.0
	e.doom = 0.0
	if debt<=0 or e.hp<=0:
		return
	var p: Vector2 = s._e_pos(e)
	s._damage(e,debt)
	s.volley.flash("debt",p,p,0.40)
	if e.hp>0 and e.hp<=armour(e,0.14):
		s._damage(e,e.hp)
