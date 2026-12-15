extends RefCounted
# generated module: linking.gd

# ---------------------------------------------------------------- attach/detach
static func attach_error(_simr, mod_cell: Vector2i, host_cell: Vector2i) -> String:
	if not _simr.ExpeditionRules.allows_attach(_simr.battle_context):
		return "Разобщение: подключение модификаторов запрещено"
	if not _simr.towers.has(mod_cell) or not _simr.towers.has(host_cell):
		return "Башня не найдена"
	var mid: String = _simr.towers[mod_cell]["id"]
	var hid: String = _simr.towers[host_cell]["id"]
	if not _simr.MODIFIERS.has(mid):
		return "Этот тип атаки не поддерживает эффект"
	if mod_cell == host_cell:
		return "Нельзя подключить к себе"
	if not _simr.ATTACKERS.has(hid):
		return "Носитель не поддерживает модификаторы"
	if not _simr._link_adjacent(mod_cell, host_cell):
		return "Носитель слишком далеко"
	if _simr.towers[mod_cell]["host"] == host_cell:
		return ""
	return ""

static func attach(_simr, mod_cell: Vector2i, host_cell: Vector2i) -> bool:
	_simr.last_error = ""
	var err: String = _simr.attach_error(mod_cell, host_cell)
	if err != "":
		_simr.last_error = err
		return false
	var old_host: Vector2i = _simr.towers[mod_cell]["host"]
	if old_host != host_cell:
		if _simr.towers.has(old_host):
			(_simr.towers[old_host]["mods"] as Array).erase(mod_cell)
		_simr.towers[mod_cell]["host"] = host_cell
		(_simr.towers[host_cell]["mods"] as Array).append(mod_cell)
		_simr.revision += 1
	# A successful MANUAL link clears a previous auto-opt-out: the player chose this
	# host explicitly, so auto-connect may serve the modifier again if it is freed.
	_simr._no_auto.erase(mod_cell)
	return true

static func detach(_simr, mod_cell: Vector2i) -> bool:
	_simr.last_error = ""
	if not _simr.towers.has(mod_cell):
		_simr.last_error = "Башня не найдена"
		return false
	var host: Vector2i = _simr.towers[mod_cell]["host"]
	if host == _simr.SENTINEL:
		_simr.last_error = "Нет подключения"
		return false
	if _simr.towers.has(host):
		(_simr.towers[host]["mods"] as Array).erase(mod_cell)
	_simr.towers[mod_cell]["host"] = _simr.SENTINEL
	# An explicit detach is a manual opt-out: auto-connect must never silently
	# re-link this modifier (persisted in the save).
	_simr._no_auto[mod_cell] = true
	_simr.revision += 1
	return true


# ---------------------------------------------------------------- auto-connect (1.1)
## One host per modifier, no limit on the host's neighbours.
## Building a host last gathers all eligible neighbours without stealing
## existing assignments or reversing explicit detach decisions.
static func _auto_connect(_simr, cell: Vector2i) -> int:
	if not _simr.ExpeditionRules.allows_attach(_simr.battle_context):
		return 0 # Own attacks, laser chains and automatic combos remain untouched.
	if not _simr.towers.has(cell):
		return 0
	var id: String = String(_simr.towers[cell]["id"])
	var made: int = 0
	# Direction 1: this tower is a free modifier.
	if _simr.MODIFIERS.has(id) and (_simr.towers[cell]["host"] as Vector2i) == _simr.SENTINEL and not _simr._no_auto.has(cell):
		var host: Vector2i = _simr._nearest_auto_host(cell)
		if host != _simr.SENTINEL and _simr.attach(cell, host):
			made += 1
	# Direction 2: this tower is a PURE host; adopt every eligible free neighbour.
	# A dual-role tower (fire/electric) is a modifier first: adopting a neighbour
	# would create a mutual host<->modifier cycle between two such towers, and the
	# restore path only ever runs direction 1. Keep build and restore symmetric.
	if _simr.ATTACKERS.has(id) and not _simr.MODIFIERS.has(id):
		for m in _simr._sorted_cells():
			if _simr._link_adjacent(m,cell) and _simr.MODIFIERS.has(_simr.towers[m].id) and _simr.towers[m].host==_simr.SENTINEL and not _simr._no_auto.has(m) and _simr.attach(m,cell):
				made += 1
	return made


## Nearest compatible adjacent host by squared distance, ties by (y,x).
static func _nearest_auto_host(_simr, mod_cell: Vector2i) -> Vector2i:
	if not _simr.towers.has(mod_cell):
		return _simr.SENTINEL
	var mid: String = String(_simr.towers[mod_cell]["id"])
	var best = _simr.SENTINEL
	for c in _simr.towers:
		if not _simr._link_adjacent(mod_cell,c):
			continue
		if not _simr.ATTACKERS.has(String(_simr.towers[c]["id"])):
			continue
		# Never create a cycle: a dual-role tower that is ALREADY a modifier of
		# someone else must not also become this modifier's host (A->B and B->A).
		if _simr.MODIFIERS.has(String(_simr.towers[c]["id"])) and (_simr.towers[c]["host"] as Vector2i) != _simr.SENTINEL:
			continue
		if _simr._is_better_candidate(_simr.SENTINEL, best, c, mod_cell):
			best = c
	return best


## Deterministic candidate ordering: smallest squared distance, then (y, then x).
## `origin` is the anchor cell the candidate is measured from. A sentinel `best`
## (unset) loses to any real candidate.
static func _is_better_candidate(_simr, _unused: Vector2i, best: Vector2i, cand: Vector2i, origin: Vector2i) -> bool:
	if best == _simr.SENTINEL and not (cand.x == _simr.SENTINEL.x and cand.y == _simr.SENTINEL.y):
		return true
	var db = _simr._center(best).distance_squared_to(_simr._center(origin))
	var dc = _simr._center(cand).distance_squared_to(_simr._center(origin))
	if dc != db:
		return dc < db
	if cand.y != best.y:
		return cand.y < best.y
	return cand.x < best.x


# ---------------------------------------------------------------- portal API
static func portal_distance(_simr) -> int:
	return _simr.Maps.resolve(_simr.map_id).get("portal_distance",_simr.PORTAL_DISTANCE)


## World-space flight path ordered from entrance back to exit. Return a copy
## to keep HUD animation changes out of the simulation cache.
static func _gate_view(_simr, gate: Dictionary, gates: Array) -> Dictionary:
	var traces: Array[PackedVector2Array] = []
	for arm in gates:
		if arm.cell==gate.cell and not traces.has(arm.points):
			traces.append(arm.points.duplicate())
	return {"entry":gate.entry,"exit":gate.exit,"error":"","arm":gate.arm,
		"points":gate.points.duplicate(),"traces":traces}

static func portal_preview(_simr, cell: Vector2i) -> Dictionary:
	_simr._ensure_portals()
	var plan: Dictionary
	if _simr._preview_cache.has(cell):
		plan = _simr._preview_cache[cell]
	else:
		plan = _simr._portal_candidate_for(cell)
		if cell.x < _simr.Placement.TAG:
			_simr._preview_cache[cell] = plan
	if plan.has("error"):
		return {"entry":-1,"exit":-1,"error":plan.error}
	return _simr._gate_view(plan.gates[0],plan.gates)

static func portal_endpoints(_simr, cell: Vector2i) -> Dictionary:
	_simr._ensure_portals()
	for gate in _simr._portals:
		if gate.cell==cell:
			return _simr._gate_view(gate,_simr._portals)
	return {"entry":-1,"exit":-1,"error":"Портал не построен"}


# ---------------------------------------------------------------- recipe API
## The 3 valid members of «Корни-сборщики» led by `leader` (empty when invalid).
static func recipe_cells(_simr, leader: Vector2i) -> Array[Vector2i]:
	if _simr.towers.has(leader) and String(_simr.towers[leader]["id"]) == _simr.Board.RESONANCE_LEADER:
		return _simr.Board.recipe_resonance_laser_cells(_simr.towers, leader)
	return _simr.Board.recipe_cells(_simr.towers, leader)


## True when `cell` belongs to an activated recipe whose members are still valid.
static func recipe_active(_simr, cell: Vector2i) -> bool:
	for leader in _simr._recipe_active:
		if _simr._locked_members(leader).has(cell):
			return true
	return false


## Toggle the recipe led by `leader`. Returns the new active state; on failure the
## state is unchanged, returns false and sets last_error. Dispatches by leader type.
static func toggle_recipe(_simr, leader: Vector2i) -> bool:
	_simr.last_error = ""
	if _simr._recipe_active.has(leader):
		_simr._recipe_active.erase(leader)
		_simr._recipe_locks.erase(leader)
		_simr.revision += 1
		return false
	var cells: Array[Vector2i] = _simr.recipe_cells(leader)
	if cells.size() < 3:
		_simr.last_error = "Рецепт недоступен"
		return false
	_simr._recipe_active[leader] = true
	_simr._recipe_locks[leader] = cells.duplicate()
	_simr.revision += 1
	return true

static func _locked_members(_simr, leader: Vector2i) -> Array:
	if not _simr._recipe_locks.has(leader):
		return []
	var locked: Array = _simr._recipe_locks[leader]
	# Validate the PINNED members on their own merits (type/level/adjacency), not
	# against the deterministic canonical pick — a later level-III member must not
	# falsely invalidate an already-activated recipe (F2). Dispatch by leader type.
	var valid: bool
	if _simr.towers.has(leader) and String(_simr.towers[leader]["id"]) == _simr.Board.RESONANCE_LEADER:
		valid = _simr.Board.recipe_resonance_laser_valid(_simr.towers, leader, locked)
	else:
		valid = _simr.Board.recipe_valid(_simr.towers, leader, locked)
	return locked if valid else []


# ---------------------------------------------------------------- target priority
## The current targeting mode of a tower (default TARGET_PRIORITY_NEAREST).
static func target_priority(_simr, cell: Vector2i) -> int:
	if not _simr.towers.has(cell):
		return _simr.TARGET_PRIORITY_NEAREST
	return clampi(int(_simr.towers[cell].get("priority", _simr.TARGET_PRIORITY_NEAREST)), 0, 3)


## Change a tower's targeting mode. Returns false (and sets last_error) when the
## cell is empty or the mode is out of the four-mode range.
static func set_target_priority(_simr, cell: Vector2i, mode: int) -> bool:
	_simr.last_error = ""
	if not _simr.towers.has(cell):
		_simr.last_error = "Башня не найдена"
		return false
	if not (mode is int) or mode < 0 or mode >= _simr.TARGET_PRIORITIES.size():
		_simr.last_error = "Неизвестный приоритет"
		return false
	if _simr.target_priority(cell) == mode:
		return true
	_simr.towers[cell]["priority"] = mode
	_simr.revision += 1
	return true


## Dispatch recipe validation by leader type (roots-collectors vs resonance laser).
static func _recipe_valid_for(_simr, leader: Vector2i, members: Array) -> bool:
	if _simr.towers.has(leader) and String(_simr.towers[leader]["id"]) == _simr.Board.RESONANCE_LEADER:
		return _simr.Board.recipe_resonance_laser_valid(_simr.towers, leader, members)
	return _simr.Board.recipe_valid(_simr.towers, leader, members)

