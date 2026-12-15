extends RefCounted
## In-flight transfers only. Checkpoints rewind active battles to their start.
var coins := []
var raids := 0
var relays := {}
var ground := {}
var rays := {}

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
	ground.erase(cell)
	rays.erase(cell)

func clear(s) -> void:
	for coin in coins: s.material += coin.amount
	coins.clear()
	relays.clear()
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
		if not s.towers.has(c): continue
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

func conduct(s,e: Dictionary) -> void:
	if e.has("grounded"): return
	var p: Vector2 = s._e_pos(e)
	var best := 2.5*2.5
	var cell := Vector2i(-1,-1)
	for c in s._sorted_cells():
		if ground.has(c) or s.towers[c].id not in s.ATTACKERS: continue
		var dist := p.distance_squared_to(s._center(c))
		if dist>=best: continue
		best = dist
		cell = c
	if cell.x<0: return
	e.grounded = true
	e.adaptation = "charge"
	ground[cell] = 4.0
	relays[cell] = 0.7
	s.volley.flash("current",p,s._center(cell),0.42)

func refract(s,road,c: Vector2i,e: Dictionary,heat: float) -> float:
	var z: Dictionary = road.under(e)
	var glass := z.has("glass")
	if not glass and not e.has("prismatic"): return heat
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
	return heat*0.67
