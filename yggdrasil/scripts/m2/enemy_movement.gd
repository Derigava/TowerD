extends RefCounted

const Pressure := preload("res://scripts/m2/campaign_pressure.gd")

static func update_slow(s) -> void:
	for e in s.enemies:
		e["slow"] = 0.0
	for cell in s.towers:
		if s.towers[cell]["id"] != "slow" or s.towers[cell].has("bound"):
			continue
		var radius: float = s.tower_range(cell)
		var strength: float = minf(s.SLOW_STRENGTH * s._slow_mult(s._track_level(cell, "damage")), s.SLOW_MAX)
		var origin: Vector2 = s._center(cell)
		for e in s.enemies:
			if origin.distance_to(s._e_pos(e)) <= radius:
				e["slow"] = maxf(e["slow"], strength)

static func drop_second_tree_hold(s, enemy_id: int) -> void:
	for tree in s._second_trees:
		(tree["held"] as Array).erase(enemy_id)
		(tree["warden_time"] as Dictionary).erase(enemy_id)

static func cleanup_second_tree_holds(s) -> void:
	var live: Dictionary = {}
	for e in s.enemies:
		live[int(e.get("id", -1))] = true
	for tree in s._second_trees:
		var held: Array = tree["held"]
		for i in range(held.size() - 1, -1, -1):
			if not live.has(int(held[i])):
				held.remove_at(i)
		var wt: Dictionary = tree["warden_time"]
		for key in wt.keys():
			if not live.has(int(key)):
				wt.erase(key)

static func update_second_trees(s, dt: float) -> void:
	if s._second_trees.is_empty():
		return
	for i in range(s._second_trees.size() - 1, -1, -1):
		var tree: Dictionary = s._second_trees[i]
		tree["ttl"] = float(tree["ttl"]) - dt
		if float(tree["ttl"]) > 0.0:
			continue
		var held: Array = (tree["held"] as Array).duplicate()
		for index in range(held.size()):
			var eid: int = int(held[index])
			for e in s.enemies:
				if int(e.get("id", -1)) == eid and float(e.get("hp", 0.0)) > 0.0:
					e["progress"] = float(tree["progress"])
					e["tree_release_wait"] = maxf(float(e.get("tree_release_wait", 0.0)), 0.11 * float(index))
					break
		s._second_trees.remove_at(i)

static func holding_tree(s, enemy_id: int) -> Dictionary:
	for tree in s._second_trees:
		if (tree["held"] as Array).has(enemy_id):
			return tree
	return {}

static func update_enemies(s, dt: float) -> void:
	s._ensure_portals()
	cleanup_second_tree_holds(s)
	update_second_trees(s, dt)
	var dead: Array = []
	var survivors: Array = []
	for e in s.enemies:
		if e.get("rush",0)>0: e.rush = maxf(0,e.rush-dt)
		if float(e.get("poison", 0.0)) > 0.0:
			var dose := float(e.get("venom",0))
			var toxin = s.POISON_DPS+minf(s.Roles.armour(e,0.029),float(e.hp)*0.046)*dose
			if e.hp>0 and e.hp<=toxin*minf(dt,e.poison): e.toxin_kill = true
			e.hp -= toxin*minf(dt,e.poison)
			e.poison = maxf(0,e.poison-dt)
			if e.poison<=0:
				e.erase("venom")
		if float(e["hp"]) <= 0.0:
			dead.append(e)
			continue
		var base_speed: float = float(e.get("speed_base", 1.0))
		if e.get("beats",0)>=3:
			base_speed *= 1.0+minf(1.7,0.18*(e.beats-2))*smoothstep(21,36,e.get("wave",0))
		if (float(e.get("surge", 0)) > 0 or e.get("rush",0)>0) and e.slow<=0:
			base_speed *= 1.85
		if e.has("bounty_time"):
			e.bounty_time = maxf(0,e.bounty_time-dt)
		if e.has("holds"):
			s.Talents.advance_holds(e,dt)
		var frozen := float(e.get("frozen", 0))
		if frozen > 0:
			e.frozen = maxf(0, frozen - dt)
		var eid: int = int(e.get("id", -1))
		var holding: Dictionary = holding_tree(s, eid)
		if not holding.is_empty():
			if bool(e.has("warden")):
				var wt: Dictionary = holding["warden_time"]
				wt[eid] = float(wt.get(eid, 0.0)) + dt
				if float(wt[eid]) >= 2.0:
					(holding["held"] as Array).erase(eid)
					(holding["warden_done"] as Dictionary)[eid] = true
					holding = {}
				else:
					e["progress"] = float(holding["progress"])
					survivors.append(e)
					continue
			else:
				e["progress"] = float(holding["progress"])
				survivors.append(e)
				continue
		if e.has("tree_release_wait"):
			var wait: float = float(e["tree_release_wait"]) - dt
			if wait > 0.0:
				e["tree_release_wait"] = wait
				survivors.append(e)
				continue
			e.erase("tree_release_wait")
		var move_dt = maxf(0.0, dt - frozen)
		if move_dt<dt or e.has("strain"):
			var rules = s.memory.reactions
			var held: float = dt-move_dt
			var resistance := Pressure.strength(s, int(e.get("wave",0)))
			var strain := clampf(e.get("strain",0.0)+held*(1.0+resistance)- (2.0-resistance)*move_dt,0,rules.GRACE+4)
			if strain>0: e.strain=strain
			else: e.erase("strain")
			move_dt+=held*(rules.SLIP+0.24*resistance)*clampf((strain-rules.GRACE)/4,0,1)
		var next: float = float(e["progress"]) + base_speed * (1.0 - float(e["slow"])) * float(e.get("speed_mult", 1.0)) * move_dt
		if e.has("barrier"): next = minf(next,e.barrier)
		if e.has("anchored"):
			e.progress=next
		elif s.portal_reentry:
			next = s.Board.advance_with_portals_reenter(e, next, s._portals)
		else:
			next = s.Board.advance_with_portals(e, next, s._portals)
		var teleported: bool = e.has("portal_from")
		# An actual temporal-loop transfer stamps the crossed anchors on the enemy;
		# emit one `portal` event (entry -> exit, world units) so the loop is visible
		# in battle, not only in the build preview.
		if teleported:
			if s.adaptive():
				s.memory.sample(e.get("wave",0)).loop += 1
				if "loop" in s.memory.known: s.memory.world.echo(e,e.portal_from)
			drop_second_tree_hold(s, eid)
			for gate in s._portals:
				if gate.entry!=e.portal_from or gate.get("arm",0)!=e.get("arm",0):
					continue
				var trace: PackedVector2Array = gate.get("points",PackedVector2Array())
				if trace.is_empty():
					# Scripted simulations may supply only entry/exit indices.
					trace = PackedVector2Array([s.enemy_pos(gate.entry),s.enemy_pos(gate.exit)])
				s._emit_shot(trace[0],trace[-1],"portal")
				s.shots.back().merge({"points":trace.duplicate(),"cell":gate.cell,"arm":gate.get("arm",0)})
				if s.special_ready(gate.cell) and s.towers[gate.cell].get("skill_cd",0)<=0:
					s.Talents.hold(e,"echo",0.9)
					s.towers[gate.cell].skill_cd = s.Talents.DATA.portal[2]
					s.Talents.pulse(s,gate.cell,trace[-1],0.95)
				break
			e.erase("portal_from")
			e.erase("portal_to")
		if not teleported and not s._second_trees.is_empty():
			var cur_progress: float = float(e.get("progress", 0.0))
			for tree in s._second_trees:
				if int(tree.get("arm", 0)) != int(e.get("arm", 0)):
					continue
				var tp: float = float(tree.get("progress", 0.0))
				if cur_progress <= tp + 0.0001 and next >= tp - 0.0001:
					if bool(e.has("warden")) and (tree["warden_done"] as Dictionary).has(eid):
						continue
					if not (tree["held"] as Array).has(eid):
						(tree["held"] as Array).append(eid)
					e["progress"] = tp
					next = tp
					break
		if next >= float(route_len(s, e) - 1):
			if e.has("loot"): s.memory.world.currents.raids = mini(8,s.memory.world.currents.raids+1)
			if e.has("shaman"):
				s.shaman_due = s._last_started+1
				if s.mode==s.MODE_CAMPAIGN and s.shaman_due>s.CAMPAIGN_WAVES:
					release_chains(s)
			if s.integrity > 0:
				s.leaks += 1
				s.last_breach = "colossus" if e.has("colossus") else ("warden" if e.has("warden") else str(e.get("kind","normal")))
			s.integrity -= 10 if e.has("colossus") else s.LEAK_DAMAGE * (2 if e.has("warden") else 1)
			release_route(s, e)
			drop_second_tree_hold(s, eid)
			continue
		survivors.append(e)
	s.enemies = survivors
	for e in dead:
		settle_kill(s, e)
	cleanup_second_tree_holds(s)
	if s.integrity <= 0:
		s.integrity = 0
		s.phase = "loss"
		s.revision += 1

static func route_len(s, e: Dictionary) -> int:
	var r = s._routes.get(int(e.get("route_id", -1)), null)
	return (r as Array).size() if r is Array else s.path.size()

static func release_route(s, e: Dictionary) -> void:
	s._e_pos_cache.erase(int(e.get("id",-1)))
	s._routes.erase(int(e.get("route_id", -1)))

static func release_chains(s) -> void:
	for t in s.towers.values():
		if t.has("bound"):
			t.erase("bound")
			t.unsealed=0.6
	s.memory.reactions.seals.clear()
	s.shaman_due = 0
	s.truce = s._last_started+4
	s.revision+=1

static func settle_kill(s, e: Dictionary) -> void:
	if e.has("shaman"): release_chains(s)
	if s.adaptive(): s.memory.record(e)
	s.Roles.spread(s,e)
	var pay_key: String = String(e.get("pay_key", "runtime:%d" % int(e.get("id", -1))))
	var already_paid: bool = s._paid_spawns.has(pay_key)
	if not already_paid:
		s._paid_spawns[pay_key] = true
		for merged_key in e.get("merged_pay_keys", []):
			s._paid_spawns[String(merged_key)] = true
		if e.get("bounty_time",0) > 0:
			s.memory.reactions.pay(s,int(e.bounty),e.wave)
		if e.has("warden"):
			s.integrity = mini(s.integrity_cap(), s.integrity + s.warden_recovery())
	var base: int = s.Chaos.settle_death(e, s.enemies, s._fresh_id, s._register_child_route)
	if not already_paid and not e.has("born"):
		for w in s.active_waves:
			if w.wave==e.wave and w.cfg.has("phases"):
				w.kills=w.get("kills",0)+1
				break
		var income: float = float(s._map_tuning.get("income", 1.0))
		var reward := maxi(0, int(round(float(base) * income)))
		s.memory.reactions.pay(s,s._fx.bonus_reward(s,e),e.get("wave",-1),e.get("arm",0),e.progress)
		if "gold" in s.memory.known:
			s.memory.world.currents.income(s,e.get("arm",0),e.progress,reward)
		else: s.material += reward
	if not s.memory.known.is_empty(): s.memory.world.death(s,e)
	release_route(s, e)
