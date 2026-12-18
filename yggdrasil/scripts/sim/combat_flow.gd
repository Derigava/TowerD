extends RefCounted

# ---------------------------------------------------------------- simulation step
static func step(sim, dt: float, probe = null) -> void:
	if sim.phase != "active" or dt <= 0.0:
		return
	# Debounce only within one simulation tick, not until the next purchase.
	sim._start_rev = -1
	sim._ep_cache.clear()
	sim._tick_prep(dt)
	if not sim.expedition_active(): sim.memory.reactions.tick(sim,dt)
	sim._update_spawns(dt)
	if probe != null: probe.stage("spawn")
	sim.Chaos.tick(sim.enemies, dt, sim.enemy_position, sim._fresh_id, sim._register_child_route, sim._release_route)
	if probe != null: probe.stage("chaos")
	sim._update_slow()
	if sim.mode == sim.MODE_CAMPAIGN or sim.expedition_active() or sim.memory.hunting:
		sim.Wardens.tick(sim.enemies, dt, false)
	if not sim.memory.known.is_empty(): sim.memory.world.tick(sim,dt)
	sim._update_enemies(dt)
	if probe != null: probe.stage("march")
	if sim.phase != "active":
		return
	sim.volley.tick(sim,dt)
	if probe != null: probe.stage("volley")
	sim._fx.tick(sim, dt)
	if probe != null: probe.stage("effects")
	sim._update_towers(dt)
	if probe != null: probe.stage("towers")
	_update_shots(sim, dt)
	sim._check_wave_end()
	if sim.history != null:
		sim.history.observe(sim, dt)
static func try_combo(sim, cell: Vector2i, e: Dictionary) -> bool:
	if not sim.towers.has(cell) or sim.memory.world.currents.relays.has(cell):
		return false
	var t: Dictionary = sim.towers[cell]
	if t.has("bound"): return false
	t.aim = sim._e_pos(e)
	if t.get("skill_cd",0)>0 or t.get("combo_cd",0)>0 or t.has("salvo"):
		return false
	if t.get("skill_rev",-1)==sim.revision:
		if not t.learned:
			return false
	elif not sim.special_ready(cell):
		return false
	# The solo skill and the combination share a trigger. A supporting tower
	# contributes its unlocked talent, but does not need a simultaneous shot.
	if t.id=="rocket" and t.get("satellites",1)<=0:
		return false
	sim.Talents.activate(sim,cell,e)
	return sim._fire_group(cell,e)

static func _fire_group(sim, cell: Vector2i, e: Dictionary) -> bool:
	return sim.Combos.fire(sim,cell,e)

static func _beam_power(sim, cell: Vector2i, dmg: float, heat: float) -> float:
	var ramp: float = sim.BASE_ATTACK.laser.ramp / sim._cd_mult(sim._track_level(cell,"rate"))
	return dmg+ramp*minf(heat,sim.LASER_RAMP_CAP)

static func _targets_in_range(sim, origin: Vector2, radius: float, kind: String, priority: int) -> Array:
	var result: Array = []
	var best: Variant = null
	var single := kind=="single"
	var radius_sq := radius*radius
	# Progress is a shared key only when all bodies walk the primary path.
	var epos_cache: Dictionary = sim._e_pos_cache
	for e in sim.enemies:
		if e.hp<=0: continue
		var eid := int(e.get("id", -1))
		var prog := float(e.get("progress", 0.0))
		var rid: Variant = e.get("route_id", -1)
		var rec: Variant = epos_cache.get(eid) if eid >= 0 else null
		var point: Vector2
		if rec != null and float(rec[0]) == prog and rec[1] == rid:
			point = rec[2]
		else:
			point = sim._e_pos(e)
		var dx := origin.x - point.x
		var dy := origin.y - point.y
		if dx * dx + dy * dy > radius_sq:
			continue
		if not single:
			result.append(e)
		elif best==null or _priority_better(sim, e,best,priority):
			best = e
	if best!=null: result.append(best)
	return result

## Deterministic target comparison for the four priority modes. Returns true when
## `a` should be chosen over `b`. Equal primary parameter falls back to the stable
## enemy id (smallest wins), so a target never jitters between equal candidates.
static func _priority_better(sim, a: Dictionary, b: Dictionary, priority: int) -> bool:
	match priority:
		sim.TARGET_PRIORITY_FIRST:
			return int(a["id"]) < int(b["id"])
		sim.TARGET_PRIORITY_MIN_HP:
			if is_equal_approx(float(a["hp"]), float(b["hp"])):
				return int(a["id"]) < int(b["id"])
			return float(a["hp"]) < float(b["hp"])
		sim.TARGET_PRIORITY_MAX_HP:
			if is_equal_approx(float(a["hp"]), float(b["hp"])):
				return int(a["id"]) < int(b["id"])
			return float(a["hp"]) > float(b["hp"])
		_:
			# Arms can differ in length. Normalize only when comparing the
			# two arms, preserving the original single-route tie breaker.
			var progress_a = float(a["progress"])
			var progress_b = float(b["progress"])
			if a.get("arm",0)!=b.get("arm",0):
				progress_a -= sim._route_len(a)
				progress_b -= sim._route_len(b)
			if is_equal_approx(progress_a,progress_b):
				return int(a["id"]) < int(b["id"])
			return progress_a>progress_b

static func _update_shots(sim, dt: float) -> void:
	var kept: Array = []
	for s in sim.shots:
		s["ttl"] = float(s["ttl"]) - dt
		if s["ttl"] > 0.0:
			kept.append(s)
	sim.shots = kept

## Append one render event to the public `sim.shots` staging array.
## `from`/`to` are world (grid) units, `kind` is one of the M1 ids, an M2 attacker
## id (rocket/curse/fire/cold/electric/roots/seeds), `portal` (from = entry, to =
## exit of the temporal-loop transfer) or `recipe_roots` (a mine that sprouted a
## roots zone). `radius` (optional) describes an area effect. The array is
## FIFO-capped at MAX_SHOTS so the event stream stays bounded under any load.
static func _emit_shot(sim, from: Vector2, to: Vector2, kind: String, radius: float) -> void:
	if sim.shots.size() >= sim.MAX_SHOTS:
		sim.shots.pop_front()
	var ev: Dictionary = {"from": from, "to": to, "kind": kind, "ttl": sim.SHOT_TTL}
	if radius > 0.0:
		ev["radius"] = radius
	sim.shots.append(ev)

# ---------------------------------------------------------------- helpers
static func _damage(sim, e: Dictionary, amount: float) -> void:
	if amount <= 0.0:
		return
	if e.get("curse", 0) > 0 and e.get("doom", 0) > 0 and e.hp > 0:
		e.debt = float(e.get("debt", 0)) + minf(amount, e.hp) * 0.46
	# Только Проводник распределяет урон; остальным не нужен Callable и обход.
	var kind = e.get("kind", "normal")
	if kind != "conductor" and e.get("fn2", "") != "conductor":
		e["hp"] = float(e.get("hp", 0.0)) - amount
		return
	sim.Chaos.hurt(e, amount, sim.enemies, Callable(sim, "enemy_position"))

static func _apply_poison(sim, e: Dictionary) -> void:
	if e.has("filter"): return
	e["poison"] = minf(float(e.get("poison", 0.0)) + sim.POISON_TIME, sim.POISON_MAX)

static func _has_mod(sim, cell: Vector2i, id: String) -> bool:
	if not sim.connected_tower(cell): return false
	if sim.lasers.active.has(cell) and sim.lasers.active[cell].mods.has(id):
		return true
	if not sim.towers.has(cell):
		return false
	for m in sim.towers[cell]["mods"]:
		if sim.connected_tower(m) and sim.towers[m]["id"] == id:
			return true
	return false
