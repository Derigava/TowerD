extends RefCounted

# ---------------------------------------------------------------- attach/detach
static func attach_error(sim, mod_cell: Vector2i, host_cell: Vector2i) -> String:
	if not sim.ExpeditionRules.allows_attach(sim.battle_context):
		return "Разобщение: подключение модификаторов запрещено"
	if not sim.towers.has(mod_cell) or not sim.towers.has(host_cell):
		return "Башня не найдена"
	if sim.towers[mod_cell].has("bound") or sim.towers[host_cell].has("bound"): return "Проклятие оков"
	var mid: String = sim.towers[mod_cell]["id"]
	var hid: String = sim.towers[host_cell]["id"]
	if not sim.MODIFIERS.has(mid):
		return "Этот тип атаки не поддерживает эффект"
	if mod_cell == host_cell:
		return "Нельзя подключить к себе"
	if not sim.ATTACKERS.has(hid):
		return "Носитель не поддерживает модификаторы"
	if not sim._link_adjacent(mod_cell, host_cell):
		return "Носитель слишком далеко"
	if sim.towers[mod_cell]["host"] == host_cell:
		return ""
	return ""

static func attach(sim, mod_cell: Vector2i, host_cell: Vector2i) -> bool:
	sim.last_error = ""
	var err: String = attach_error(sim, mod_cell, host_cell)
	if err != "":
		sim.last_error = err
		return false
	var old_host: Vector2i = sim.towers[mod_cell]["host"]
	if sim.towers.get(old_host,{}).has("bound"):
		sim.last_error="Проклятие оков"
		return false
	if old_host != host_cell:
		if sim.towers.has(old_host):
			(sim.towers[old_host]["mods"] as Array).erase(mod_cell)
		sim.towers[mod_cell]["host"] = host_cell
		(sim.towers[host_cell]["mods"] as Array).append(mod_cell)
		sim.revision += 1
	# A successful MANUAL link clears a previous auto-opt-out: the player chose this
	# host explicitly, so auto-connect may serve the modifier again if it is freed.
	sim._no_auto.erase(mod_cell)
	return true

static func detach(sim, mod_cell: Vector2i) -> bool:
	sim.last_error = ""
	if not sim.towers.has(mod_cell):
		sim.last_error = "Башня не найдена"
		return false
	var host: Vector2i = sim.towers[mod_cell]["host"]
	if sim.towers[mod_cell].has("bound") or sim.towers.get(host,{}).has("bound"):
		sim.last_error="Проклятие оков"
		return false
	if host == sim.SENTINEL:
		sim.last_error = "Нет подключения"
		return false
	if sim.towers.has(host):
		(sim.towers[host]["mods"] as Array).erase(mod_cell)
	sim.towers[mod_cell]["host"] = sim.SENTINEL
	# An explicit detach is a manual opt-out: auto-connect must never silently
	# re-link this modifier (persisted in the save).
	sim._no_auto[mod_cell] = true
	sim.revision += 1
	return true

# ---------------------------------------------------------------- auto-connect (1.1)
## One host per modifier, no limit on the host's neighbours.
## Building a host last gathers all eligible neighbours without stealing
## existing assignments or reversing explicit detach decisions.
static func _auto_connect(sim, cell: Vector2i) -> int:
	if not sim.ExpeditionRules.allows_attach(sim.battle_context):
		return 0 # Own attacks, laser chains and automatic combos remain untouched.
	if not sim.towers.has(cell):
		return 0
	var id: String = String(sim.towers[cell]["id"])
	var made: int = 0
	# Direction 1: this tower is a free modifier.
	if sim.MODIFIERS.has(id) and (sim.towers[cell]["host"] as Vector2i) == sim.SENTINEL and not sim._no_auto.has(cell):
		var host: Vector2i = _nearest_auto_host(sim, cell)
		if host != sim.SENTINEL and attach(sim, cell, host):
			made += 1
	# Direction 2: this tower is a PURE host; adopt every eligible free neighbour.
	# A dual-role tower (fire/electric) is a modifier first: adopting a neighbour
	# would create a mutual host<->modifier cycle between two such towers, and the
	# restore path only ever runs direction 1. Keep build and restore symmetric.
	if sim.ATTACKERS.has(id) and not sim.MODIFIERS.has(id):
		for m in sim._sorted_cells():
			if sim._link_adjacent(m,cell) and sim.MODIFIERS.has(sim.towers[m].id) and sim.towers[m].host==sim.SENTINEL and not sim._no_auto.has(m) and attach(sim, m,cell):
				made += 1
	return made

## Nearest compatible adjacent host by squared distance, ties by (y,x).
static func _nearest_auto_host(sim, mod_cell: Vector2i) -> Vector2i:
	if not sim.towers.has(mod_cell):
		return sim.SENTINEL
	var mid: String = String(sim.towers[mod_cell]["id"])
	var best = sim.SENTINEL
	for c in sim.towers:
		if sim.towers[c].has("bound") or not sim._link_adjacent(mod_cell,c):
			continue
		if not sim.ATTACKERS.has(String(sim.towers[c]["id"])):
			continue
		# Never create a cycle: a dual-role tower that is ALREADY a modifier of
		# someone else must not also become this modifier's host (A->B and B->A).
		if sim.MODIFIERS.has(String(sim.towers[c]["id"])) and (sim.towers[c]["host"] as Vector2i) != sim.SENTINEL:
			continue
		if _is_better_candidate(sim, sim.SENTINEL, best, c, mod_cell):
			best = c
	return best

## Deterministic candidate ordering: smallest squared distance, then (y, then x).
## `origin` is the anchor cell the candidate is measured from. A sentinel `best`
## (unset) loses to any real candidate.
static func _is_better_candidate(sim, _unused: Vector2i, best: Vector2i, cand: Vector2i, origin: Vector2i) -> bool:
	if best == sim.SENTINEL and not (cand.x == sim.SENTINEL.x and cand.y == sim.SENTINEL.y):
		return true
	var db = sim._center(best).distance_squared_to(sim._center(origin))
	var dc = sim._center(cand).distance_squared_to(sim._center(origin))
	if dc != db:
		return dc < db
	if cand.y != best.y:
		return cand.y < best.y
	return cand.x < best.x

# ---------------------------------------------------------------- portal API
static func portal_distance(sim) -> int:
	return sim.Maps.resolve(sim.map_id).get("portal_distance",sim.PORTAL_DISTANCE)

## World-space flight path ordered from entrance back to exit. Return a copy
## to keep HUD animation changes out of the simulation cache.
static func _gate_view(sim, gate: Dictionary, gates: Array) -> Dictionary:
	var traces: Array[PackedVector2Array] = []
	for arm in gates:
		if arm.cell==gate.cell and not traces.has(arm.points):
			traces.append(arm.points.duplicate())
	return {"entry":gate.entry,"exit":gate.exit,"error":"","arm":gate.arm,
		"points":gate.points.duplicate(),"traces":traces}

static func portal_preview(sim, cell: Vector2i) -> Dictionary:
	sim._ensure_portals()
	var plan: Dictionary
	if sim._preview_cache.has(cell):
		plan = sim._preview_cache[cell]
	else:
		plan = sim._portal_candidate_for(cell)
		if cell.x < sim.Placement.TAG:
			sim._preview_cache[cell] = plan
	if plan.has("error"):
		return {"entry":-1,"exit":-1,"error":plan.error}
	return _gate_view(sim, plan.gates[0],plan.gates)

static func portal_endpoints(sim, cell: Vector2i) -> Dictionary:
	sim._ensure_portals()
	for gate in sim._portals:
		if gate.cell==cell:
			return _gate_view(sim, gate,sim._portals)
	return {"entry":-1,"exit":-1,"error":"Портал не построен"}

# ---------------------------------------------------------------- recipe API
## The 3 valid members of «Корни-сборщики» led by `leader` (empty when invalid).
static func recipe_cells(sim, leader: Vector2i) -> Array[Vector2i]:
	if sim.towers.has(leader) and String(sim.towers[leader]["id"]) == sim.Board.RESONANCE_LEADER:
		return sim.Board.recipe_resonance_laser_cells(sim.towers, leader)
	return sim.Board.recipe_cells(sim.towers, leader)

## True when `cell` belongs to an activated recipe whose members are still valid.
static func recipe_active(sim, cell: Vector2i) -> bool:
	for leader in sim._recipe_active:
		var members := _locked_members(sim, leader)
		if members.has(cell) and members.all(sim.connected_tower):
			return true
	return false

## Toggle the recipe led by `leader`. Returns the new active state; on failure the
## state is unchanged, returns false and sets last_error. Dispatches by leader type.
static func toggle_recipe(sim, leader: Vector2i) -> bool:
	sim.last_error = ""
	if sim._recipe_active.has(leader):
		sim._recipe_active.erase(leader)
		sim._recipe_locks.erase(leader)
		sim.revision += 1
		return false
	var cells: Array[Vector2i] = recipe_cells(sim, leader)
	if cells.size() < 3:
		sim.last_error = "Рецепт недоступен"
		return false
	sim._recipe_active[leader] = true
	sim._recipe_locks[leader] = cells.duplicate()
	sim.revision += 1
	return true

static func _locked_members(sim, leader: Vector2i) -> Array:
	if not sim._recipe_locks.has(leader):
		return []
	var locked: Array = sim._recipe_locks[leader]
	# Validate the PINNED members on their own merits (type/level/adjacency), not
	# against the deterministic canonical pick — a later level-III member must not
	# falsely invalidate an already-activated recipe (F2). Dispatch by leader type.
	var valid: bool
	if sim.towers.has(leader) and String(sim.towers[leader]["id"]) == sim.Board.RESONANCE_LEADER:
		valid = sim.Board.recipe_resonance_laser_valid(sim.towers, leader, locked)
	else:
		valid = sim.Board.recipe_valid(sim.towers, leader, locked)
	return locked if valid else []

# ---------------------------------------------------------------- target priority
## The current targeting mode of a tower (default TARGET_PRIORITY_NEAREST).
static func target_priority(sim, cell: Vector2i) -> int:
	if not sim.towers.has(cell):
		return sim.TARGET_PRIORITY_NEAREST
	return clampi(int(sim.towers[cell].get("priority", sim.TARGET_PRIORITY_NEAREST)), 0, 3)

## Change a tower's targeting mode. Returns false (and sets last_error) when the
## cell is empty or the mode is out of the four-mode range.
static func set_target_priority(sim, cell: Vector2i, mode: int) -> bool:
	sim.last_error = ""
	if not sim.towers.has(cell):
		sim.last_error = "Башня не найдена"
		return false
	if not (mode is int) or mode < 0 or mode >= sim.TARGET_PRIORITIES.size():
		sim.last_error = "Неизвестный приоритет"
		return false
	if target_priority(sim, cell) == mode:
		return true
	sim.towers[cell]["priority"] = mode
	sim.revision += 1
	return true

## Dispatch recipe validation by leader type (roots-collectors vs resonance laser).
static func _recipe_valid_for(sim, leader: Vector2i, members: Array) -> bool:
	if sim.towers.has(leader) and String(sim.towers[leader]["id"]) == sim.Board.RESONANCE_LEADER:
		return sim.Board.recipe_resonance_laser_valid(sim.towers, leader, members)
	return sim.Board.recipe_valid(sim.towers, leader, members)
