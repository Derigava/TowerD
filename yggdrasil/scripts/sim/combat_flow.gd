extends RefCounted
# generated module: combat.gd

# ---------------------------------------------------------------- simulation step
static func step(_simr, dt: float) -> void:
	if _simr.phase != "active" or dt <= 0.0:
		return
	# Debounce only within one simulation tick, not until the next purchase.
	_simr._start_rev = -1
	_simr._ep_cache.clear()
	_simr._tick_prep(dt)
	_simr._update_spawns(dt)
	_simr.Chaos.tick(_simr.enemies, dt, _simr.enemy_position, _simr._fresh_id, _simr._register_child_route, _simr._release_route)
	_simr._update_slow()
	if _simr.mode == _simr.MODE_CAMPAIGN or _simr.expedition_active() or _simr.memory.hunting:
		_simr.Wardens.tick(_simr.enemies, dt, _simr.roots_left > 0.0)
	_simr._update_enemies(dt)
	_simr.roots_left = maxf(0.0, _simr.roots_left - dt)
	if _simr.phase != "active":
		return
	_simr.volley.tick(_simr,dt)
	_simr._fx.tick(_simr, dt)
	_simr._update_towers(dt)
	_simr._update_shots(dt)
	_simr._check_wave_end()
	if _simr.history != null:
		_simr.history.observe(_simr, dt)


static func _update_slow(_simr) -> void:
	_simr.March.update_slow(_simr)

static func _drop_second_tree_hold(_simr, enemy_id: int) -> void:
	_simr.March.drop_second_tree_hold(_simr, enemy_id)

static func _update_enemies(_simr, dt: float) -> void:
	_simr.March.update_enemies(_simr, dt)

static func _route_len(_simr, e: Dictionary) -> int:
	return _simr.March.route_len(_simr, e)

static func _release_route(_simr, e: Dictionary) -> void:
	_simr.March.release_route(_simr, e)


## Resolve one death: chaos settle (split children, parasite penalty) + auras.
static func _settle_kill(_simr, e: Dictionary) -> void:
	_simr.March.settle_kill(_simr, e)

static func try_combo(_simr, cell: Vector2i, e: Dictionary) -> bool:
	if not _simr.towers.has(cell):
		return false
	var t: Dictionary = _simr.towers[cell]
	t.aim = _simr._e_pos(e)
	if t.get("skill_cd",0)>0 or t.get("combo_cd",0)>0 or t.has("salvo"):
		return false
	if t.get("skill_rev",-1)==_simr.revision:
		if not t.learned:
			return false
	elif not _simr.special_ready(cell):
		return false
	# The solo skill and the combination share a trigger. A supporting tower
	# contributes its unlocked talent, but does not need a simultaneous shot.
	if t.id=="rocket" and t.get("satellites",1)<=0:
		return false
	_simr.Talents.activate(_simr,cell,e)
	return _simr._fire_group(cell,e)

static func _fire_group(_simr, cell: Vector2i, e: Dictionary) -> bool:
	var fired = _simr.Combos.fire(_simr,cell,e)
	if fired and _simr.adaptive(): _simr.memory.combo(_simr.enemies)
	return fired

static func _update_towers(_simr, dt: float) -> void:
	_simr.Combat.update_towers(_simr, dt)

static func _beam_power(_simr, cell: Vector2i, dmg: float, heat: float) -> float:
	var ramp: float = _simr.BASE_ATTACK.laser.ramp / _simr._cd_mult(_simr._track_level(cell,"rate"))
	return dmg+ramp*minf(heat,_simr.LASER_RAMP_CAP)

static func _targets_in_range(_simr, origin: Vector2, radius: float, kind: String, priority: int) -> Array:
	var result: Array = []
	var best: Variant = null
	var single = kind=="single"
	for e in _simr.enemies:
		if e.hp<=0 or origin.distance_squared_to(_simr._e_pos(e))>radius*radius:
			continue
		if not single:
			result.append(e)
		elif best==null or _simr._priority_better(e,best,priority):
			best = e
	if best!=null: result.append(best)
	return result


## Deterministic target comparison for the four priority modes. Returns true when
## `a` should be chosen over `b`. Equal primary parameter falls back to the stable
## enemy id (smallest wins), so a target never jitters between equal candidates.
static func _priority_better(_simr, a: Dictionary, b: Dictionary, priority: int) -> bool:
	match priority:
		_simr.TARGET_PRIORITY_FIRST:
			return int(a["id"]) < int(b["id"])
		_simr.TARGET_PRIORITY_MIN_HP:
			if is_equal_approx(float(a["hp"]), float(b["hp"])):
				return int(a["id"]) < int(b["id"])
			return float(a["hp"]) < float(b["hp"])
		_simr.TARGET_PRIORITY_MAX_HP:
			if is_equal_approx(float(a["hp"]), float(b["hp"])):
				return int(a["id"]) < int(b["id"])
			return float(a["hp"]) > float(b["hp"])
		_:
			# Arms can differ in length. Normalize only when comparing the
			# two arms, preserving the original single-route tie breaker.
			var progress_a = float(a["progress"])
			var progress_b = float(b["progress"])
			if a.get("arm",0)!=b.get("arm",0):
				progress_a -= _simr._route_len(a)
				progress_b -= _simr._route_len(b)
			if is_equal_approx(progress_a,progress_b):
				return int(a["id"]) < int(b["id"])
			return progress_a>progress_b

static func _update_shots(_simr, dt: float) -> void:
	var kept: Array = []
	for s in _simr.shots:
		s["ttl"] = float(s["ttl"]) - dt
		if s["ttl"] > 0.0:
			kept.append(s)
	_simr.shots = kept


## Append one render event to the public `sim.shots` staging array.
## `from`/`to` are world (grid) units, `kind` is one of the M1 ids, an M2 attacker
## id (rocket/curse/fire/cold/electric/roots/seeds), `portal` (from = entry, to =
## exit of the temporal-loop transfer) or `recipe_roots` (a mine that sprouted a
## roots zone). `radius` (optional) describes an area effect. The array is
## FIFO-capped at MAX_SHOTS so the event stream stays bounded under any load.
static func _emit_shot(_simr, from: Vector2, to: Vector2, kind: String, radius: float) -> void:
	if _simr.shots.size() >= _simr.MAX_SHOTS:
		_simr.shots.pop_front()
	var ev: Dictionary = {"from": from, "to": to, "kind": kind, "ttl": _simr.SHOT_TTL}
	if radius > 0.0:
		ev["radius"] = radius
	_simr.shots.append(ev)


# ---------------------------------------------------------------- helpers
static func _damage(_simr, e: Dictionary, amount: float) -> void:
	# Routed through chaos so a conductor distributes damage (sum preserved).
	if e.get("curse",0)>0 and e.get("doom",0)>0 and e.hp>0:
		e.debt = float(e.get("debt",0))+minf(amount,e.hp)*0.46
	_simr.Chaos.hurt(e, amount, _simr.enemies, Callable(_simr, "enemy_position"))

static func _apply_poison(_simr, e: Dictionary) -> void:
	e["poison"] = minf(float(e.get("poison", 0.0)) + _simr.POISON_TIME, _simr.POISON_MAX)

static func _has_mod(_simr, cell: Vector2i, id: String) -> bool:
	if _simr.lasers.active.has(cell) and _simr.lasers.active[cell].mods.has(id):
		return true
	if not _simr.towers.has(cell):
		return false
	for m in _simr.towers[cell]["mods"]:
		if _simr.towers.has(m) and _simr.towers[m]["id"] == id:
			return true
	return false


# --- portal cache -----------------------------------------------------------
static func _ensure_portals(_simr) -> void:
	if _simr._portal_rev == _simr.revision:
		return
	_simr._portal_rev = _simr.revision
	_simr._preview_cache.clear()
	_simr._rebuild_portals()

static func _portal_routes(_simr, primary: Array, layout: Dictionary) -> Array:
	var routes = [primary]
	for arm in range(1,layout.get("branches",[]).size()):
		routes.append(_simr.Maps.route_for(layout,arm))
	return routes

static func _rebuild_portals(_simr) -> void:
	_simr._portals = []
	var routes = _simr._portal_routes(_simr.path,_simr.Maps.resolve(_simr.map_id))
	for cell in _simr._sorted_cells():
		if _simr.towers[cell].id!="portal":
			continue
		var plan = _simr.Board.portal_plan(routes,cell,_simr._portals,_simr.portal_distance(),_simr.towers[cell].get("anchor",{}))
		if not plan.has("error"):
			_simr._portals.append_array(plan.gates)

static func _portal_candidate_for(_simr, cell: Vector2i) -> Dictionary:
	_simr._ensure_portals()
	return _simr.Board.portal_plan(_simr._portal_routes(_simr.path,_simr.Maps.resolve(_simr.map_id)),cell,_simr._portals,_simr.portal_distance())
