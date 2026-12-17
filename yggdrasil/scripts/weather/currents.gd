extends RefCounted
## In-flight transfers only. Checkpoints rewind active battles to their start.
var coins := []
var raids := 0
var relays := {}
var ground := {}
var rays := {}
var arcs := {}
const STORM_TIME := 2.4
const CHAIN_DISTANCE := 2.15

func income(s,arm: int,step: float,amount: int) -> void:
	if amount<=0: return
	if "gold" not in s.memory.known or s.active_waves.is_empty():
		s.material += amount
		return
	var moving := ceili(amount/3.0)
	s.material += amount-moving
	for coin in coins:
		if coin.arm==arm and absf(coin.step-step)<0.45:
			coin.amount += moving
			return
	coins.append({"arm":arm,"step":step,"amount":moving})

func remove_tower(cell: Vector2i) -> void:
	relays.erase(cell)
	arcs.erase(cell)
	ground.erase(cell)
	rays.erase(cell)

func clear(s) -> void:
	for coin in coins: s.material += coin.amount
	coins.clear()
	relays.clear()
	arcs.clear()
	ground.clear()
	rays.clear()

func tick(s,road,dt: float) -> void:
	for c in ground.keys():
		ground[c] -= dt
		if ground[c]<=0: ground.erase(c)
	for c in relays.keys():
		relays[c] -= dt
		if relays[c]>0: continue
		relays.erase(c)
		arcs.erase(c)
		if not s.towers.has(c): continue
		if s.towers[c].id=="electric":
			s.revision+=1
			continue
		var chain := [c]
		if s.towers[c].id=="laser" and "beam" in s.memory.known:
			var linked: Array = s.lasers.line(s,c)
			if not linked.is_empty(): chain = linked
		var seen := {}
		for cell in chain:
			var p: Vector2 = s._center(cell)
			s.volley.flash("current",s._center(c),p,0.25)
			for v in s._targets_in_range(p,2.25,"area"):
				if seen.has(v.id): continue
				seen[v.id] = true
				s.volley.flash("current",p,s._e_pos(v),0.22)
				s._damage(v,6.0+v.max_hp*0.08)
				recover(s,v)
	for c in rays.keys():
		rays[c] -= dt
		if rays[c]<=0: rays.erase(c)
	if coins.is_empty(): return
	var thieves := []
	for e in s.enemies:
		if e.hp>0 and (e.has("thief") or e.kind=="parasite" or e.get("fn2")=="parasite"):
			thieves.append(e)
	for i in range(coins.size()-1,-1,-1):
		var coin: Dictionary = coins[i]
		var start: float = coin.step
		coin.step += dt*6.0
		for e in thieves:
			if e.get("arm",0)!=coin.arm or e.progress<start-0.45 or e.progress>coin.step+0.45: continue
			e.loot = int(e.get("loot",0))+coin.amount
			e.rush=maxf(e.get("rush",0),1.1)
			if "beam" in s.memory.known: e.prismatic=true
			if "fire" in s.memory.known and e.get("burn",0)>0:
				e.cinder=2.2
				e.burn=0.0
			s.volley.flash("siphon",s._e_pos(e),s._e_pos(e),0.25)
			e.adaptation = "gold"
			coin.amount = 0
			break
		if coin.amount==0 or coin.step>=road.routes[coin.arm].size()-1:
			s.material += coin.amount
			coins.remove_at(i)

func recover(s,e: Dictionary) -> void:
	if not e.has("loot"): return
	s.material += int(e.loot)
	e.erase("loot")
	s.volley.flash("siphon",s._e_pos(e),s._e_pos(e),0.35)

# A carrier discharges once. Nearby electric towers form a return path.
func conduct(s,e: Dictionary,source := Vector2i(-1,-1)) -> void:
	if e.has("grounded"): return
	var p: Vector2 = s._e_pos(e)
	var cells: Array = s._sorted_cells()
	var cell := source
	if source.x>=0:
		if ground.has(source) or not s.connected_tower(source): return
	else:
		cell = _nearest(s,cells,p,3.0,true)
		if cell.x<0: cell = _nearest(s,cells,p,2.5,false)
	if cell.x<0: return
	e.grounded=true
	e.adaptation="charge"
	var electric: bool=s.towers[cell].id=="electric"
	var jumps := 3 if electric else 1
	if electric:
		e.charge=0.0
		e.discharged=true
		e.rush=maxf(e.get("rush",0),0.65)
		s.revision+=1
	var road=s.memory.world.road
	var z: Dictionary=road.under(e,true)
	if "fire" in s.memory.known and (e.get("burn",0)>0 or z.has("flame") or z.has("ember")):
		e.burn=0.0
		z.plasma=3.5
		s.volley.flash("flare",p,p,0.45)
	if "frost" in s.memory.known and (z.has("ice") or e.get("holds",{}).has("ice")):
		thaw(s,e)
		z.thaw=3.0
		if electric: jumps+=1
	if "roots" in s.memory.known and z.has("root"):
		for delta in [-1,1]:
			var other: Dictionary=road.at(z.arm,z.step+delta)
			if other.has("root"): other.live_root=3.0
	for i in jumps:
		if cell.x<0: break
		ground[cell]=5.0 if electric else 4.0
		relays[cell]=STORM_TIME if electric else 0.7
		arcs[cell]=p
		var next: Vector2=s._center(cell)
		s.volley.flash("current",p,next,0.42)
		p=next
		if i+1<jumps: cell=_nearest(s,cells,p,CHAIN_DISTANCE,true)

func _nearest(s,cells: Array,p: Vector2,radius: float,electric: bool) -> Vector2i:
	var best := radius*radius
	var cell := Vector2i(-1,-1)
	for c in cells:
		if ground.has(c) or not s.connected_tower(c): continue
		var id: String=s.towers[c].id
		if id not in s.ATTACKERS or (id=="electric")!=electric: continue
		var dist := p.distance_squared_to(s._center(c))
		if dist>=best: continue
		best=dist
		cell=c
	return cell

func thaw(s,e: Dictionary) -> void:
	# Other sources of immobilisation keep their own clocks.
	if e.get("holds",{}).erase("ice"):
		e.frozen=e.holds.values().max() if not e.holds.is_empty() else 0.0
		s.volley.flash("shard",s._e_pos(e),s._e_pos(e),0.3)
	e.frost=0.0
	e.rush=maxf(e.get("rush",0),0.9)

func refract(s,road,c: Vector2i,e: Dictionary,heat: float) -> float:
	var z: Dictionary = road.under(e)
	var glass := z.has("glass")
	if not glass and ("beam" not in s.memory.known or e.has("exposed") or (not e.has("prismatic") and not s.lasers.active.has(c))): return heat
	var p: Vector2 = s._e_pos(e)
	var extra: bool = glass and "beam" in s.memory.known
	var range_limit := 5.5 if extra else 2.15
	var dst := {}
	var far := -1.0
	for v in s._targets_in_range(p,range_limit,"area"):
		if v.id==e.id: continue
		var d := p.distance_squared_to(s._e_pos(v))
		if d>far:
			far = d
			dst = v
	if not dst.is_empty():
		# Glass vanishes on this hit. Use a fixed pulse independent of frame time.
		var pulse: float = s.lasers.power.get(c,heat)*0.25
		s._damage(dst,pulse if glass else heat*0.6)
		if not rays.has(c):
			rays[c] = 0.18
			s.volley.Living.ray(s,p,s._e_pos(dst),s.lasers.power.get(c,heat))
	if glass: return heat
	# A concentrated beam burns a trail for the next travellers. Breaking
	# line of sight before the crystal saturates prevents the reflection.
	e.glare=e.get("glare",0.0)+heat/maxf(1.0,s.lasers.power.get(c,heat))
	if e.glare>=0.55 and not e.has("mirrored"):
		e.mirrored=true
		e.rush=0.85
		s._ramp.erase(c)
		if s.lasers.active.has(c): s.lasers.active[c].age=0.0
		var site: Dictionary=road.under(e,true)
		site.mirror=3.0
		if "loop" in s.memory.known: echo_light(s,e)
		s.volley.flash("shard",p,s._center(c),0.38)
	return heat*(0.18 if e.has("mirrored") else 0.55)

func echo_light(s,e: Dictionary) -> void:
	if not e.has("loop_echo_in"): return
	e.loop_echo_in=minf(e.loop_echo_in,0.2)
	s.volley.flash("return",s._e_pos(e),s._e_pos(e),0.25)
