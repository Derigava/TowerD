extends RefCounted
## M2 board geometry, portal movement rule and recipe validation (GDD §6-7, m2.md).
## Pure static helpers: no engine nodes, no instance state, no sim dependency.

const Placement = preload("res://scripts/m2/placement.gd")
const MAX_LEVEL: int = 3
const RECIPE_LEADER: String = "seeds"
const RECIPE_ROOTS: String = "roots"
const RECIPE_COLLECTOR: String = "collector"

# «Резонансный лазер» (GDD §6.2, sprint §6.7): laser (leader) + portal + electric,
# all level III, adjacency-connected through the member-only graph.
const RESONANCE_LEADER: String = "laser"
const RESONANCE_PORTAL: String = "portal"
const RESONANCE_ELECTRIC: String = "electric"

# Error text (Russian) shared by the geometry validator.
const ERR_EMPTY_PATH: String = "Пустой маршрут"
const ERR_BAD_DISTANCE: String = "Некорректное расстояние портала"
const ERR_OUT_OF_RANGE: String = "Портал выходит за пределы маршрута"
const ERR_CELL_ON_PATH: String = "Поставьте петлю рядом с дорогой"
const ERR_CELL_FAR: String = "Подвиньте петлю ближе к дороге"
const ERR_DISCONNECTED: String = "Маршрут петли разорван"
const ERR_OVERLAP: String = "Этот участок уже занят другой петлёй"


## Single-path contract used by scripted scenarios.
static func portal_candidate(path: Array[Vector2i], cell: Vector2i, occupied: Array, distance: int = 3) -> Dictionary:
	var plan := portal_plan([path],cell,occupied,distance)
	if plan.has("error"):
		return plan
	var gate: Dictionary = plan.gates[0]
	return {"entry":gate.entry, "exit":gate.exit}


## Pick the closest legal point on a walk. A bend changes direction but costs
## exactly one step, just like any other path edge. Near the two ends slide
## the entire window, preserving the requested rollback distance.
static func portal_plan(routes: Array, cell: Vector2i, occupied: Array, distance: int,
		pin: Dictionary = {}, legacy: bool = false) -> Dictionary:
	if routes.is_empty() or routes[0].is_empty():
		return {"error":ERR_EMPTY_PATH}
	if distance < 1:
		return {"error":ERR_BAD_DISTANCE}
	var candidates := []
	var reason := ERR_CELL_FAR
	var pos := Placement.point(cell)
	for arm in routes.size():
		var route: Array = routes[arm]
		if route.has(cell):
			return {"error":ERR_CELL_ON_PATH}
		if arm != pin.get("arm",arm):
			continue
		if route.size() <= distance*2:
			reason = ERR_OUT_OF_RANGE
			continue
		for i in route.size():
			if i != pin.get("center",i):
				continue
			var gap := pos.distance_squared_to(Placement.point(route[i]))
			var adjacent := _orthogonal(cell,route[i])
			# On the convex side of a corner the closest point is the vertex
			# itself. Include the outside diagonal within one cell each way.
			if not adjacent:
				if gap>2.0 or i==0 or i+1==route.size() or route[i]-route[i-1]==route[i+1]-route[i]:
					continue
			var gate := _portal_window(route,i,arm,distance,cell)
			if gate.is_empty():
				reason = ERR_DISCONNECTED
				continue
			# Pre-2.0 saves had only the tower position. Their old first
			# valid straight window must win over newly legal alternatives.
			var rank := gap
			if legacy and arm==0 and adjacent and gate.exit==i-distance and _straight(route,gate.exit,gate.entry):
				rank = -1.0
			candidates.append({"rank":rank, "gate":gate})
	candidates.sort_custom(func(a,b):
		if a.rank!=b.rank:
			return a.rank<b.rank
		if a.gate.arm!=b.gate.arm:
			return a.gate.arm<b.gate.arm
		return a.gate.center<b.gate.center)
	for option in candidates:
		var chosen: Dictionary = option.gate
		var gates := [chosen]
		# At a shared anchor, each arm uses its own progress indices. Only
		# share the loop if both walks cross the actual physical entrance.
		for arm in routes.size():
			if arm==chosen.arm:
				continue
			var other: Array = routes[arm]
			var center := other.find(routes[chosen.arm][chosen.center])
			if center<0 or other.size()<=distance*2:
				continue
			var alt := _portal_window(other,center,arm,distance,cell)
			if not alt.is_empty() and alt.points[0]==chosen.points[0]:
				gates.append(alt)
		if not _conflicts(gates,occupied):
			return {"gates":gates,"pin":{"arm":chosen.arm,"center":chosen.center}}
		reason = ERR_OVERLAP
	return {"error":reason}


static func _portal_window(route: Array, center: int, arm: int, distance: int, cell: Vector2i) -> Dictionary:
	var lo := clampi(center-distance,0,route.size()-1-distance*2)
	var hi := lo+distance*2
	var points := PackedVector2Array()
	for i in range(hi,lo-1,-1):
		if i<hi:
			var step: Vector2i = route[i]-route[i+1]
			if absi(step.x)+absi(step.y)!=1:
				return {}
		var p := Placement.point(route[i])
		if points.has(p):
			return {}
		points.append(p)
	return {"cell":cell,"arm":arm,"center":center,"exit":lo,"entry":hi,"points":points}


static func _straight(route: Array, lo: int, hi: int) -> bool:
	var step: Vector2i = route[lo+1]-route[lo]
	for i in range(lo+1,hi):
		if route[i+1]-route[i]!=step:
			return false
	return true


static func _conflicts(gates: Array, occupied: Array) -> bool:
	for gate in gates:
		for other in occupied:
			if not (other is Dictionary) or not other.has("entry") or not other.has("exit"):
				continue
			if other.has("points"):
				# Shared stretches of a fork may have different indices.
				for point in gate.points:
					if other.points.has(point):
						return true
			elif gate.arm==other.get("arm",0) and gate.exit<=maxi(other.entry,other.exit) and gate.entry>=mini(other.entry,other.exit):
				return true
	return false


## Advance an enemy to `next_progress`, applying one portal if its entry cell is
## crossed this step. Chooses the earliest (smallest) crossed entry first, sets
## `portal_used` so the enemy teleports at most once ever, and leaves every other
## field untouched. Returns the resulting path progress.
static func advance_with_portals(enemy: Dictionary, next_progress: float, portals: Array) -> float:
	if bool(enemy.get("portal_used", false)):
		enemy["progress"] = next_progress
		return next_progress
	var cur: float = float(enemy.get("progress", 0.0))
	var best_entry: float = INF
	var best_exit: float = 0.0
	var found: bool = false
	for p in portals:
		if not (p is Dictionary) or not p.has("entry") or not p.has("exit"):
			continue
		if p.get("arm",0)!=enemy.get("arm",0):
			continue
		var entry: float = float(p["entry"])
		# Segment crossing: catches a jump past the entry cell in one tick.
		if cur < entry and entry <= next_progress and entry < best_entry:
			best_entry = entry
			best_exit = float(p["exit"])
			found = true
	if found:
		enemy["portal_used"] = true
		# Report the anchors that actually fired so the caller can render the
		# transfer (sim emits a `portal` event). Absent when no transfer happened.
		enemy["portal_from"] = best_entry
		enemy["portal_to"] = best_exit
		enemy["progress"] = best_exit
		return best_exit
	enemy["progress"] = next_progress
	return next_progress


## Advanced temporal-loop re-admission (GDD §7.2.п6, sprint §6.6). Replaces the
## lifetime `portal_used` ban with a bounded re-admission rule:
##   * an enemy may be re-teleported only after advancing `TD_REENTRY_CELLS` NEW
##     route cells since its last teleport (tracked as `td_progress`);
##   * `TD_MAX_TELEPORTS` caps the total number of transfers per enemy;
##   * `TD_REENTRY_CELLS > 2 * distance` (max rollback) so a single portal can
##     never chain the same enemy in a tight loop.
## Works on the SAME per-enemy fields (`td_count`, `td_progress`) so it coexists
## with the default lifetime rule and is opt-in (sim passes a non-zero flag).
const TD_REENTRY_CELLS: int = 8
const TD_MAX_TELEPORTS: int = 3

static func advance_with_portals_reenter(enemy: Dictionary, next_progress: float, portals: Array) -> float:
	var count: int = int(enemy.get("td_count", 0))
	if count >= TD_MAX_TELEPORTS:
		enemy["progress"] = next_progress
		return next_progress
	# Re-admission gate: must have walked TD_REENTRY_CELLS new cells since the last
	# teleport (the exit). Absent td_progress means "never teleported yet".
	if enemy.has("td_progress"):
		var walked: float = float(enemy.get("progress", 0.0)) - float(enemy["td_progress"])
		if walked < float(TD_REENTRY_CELLS):
			enemy["progress"] = next_progress
			return next_progress
	var cur: float = float(enemy.get("progress", 0.0))
	var best_entry: float = INF
	var best_exit: float = 0.0
	var found: bool = false
	for p in portals:
		if not (p is Dictionary) or not p.has("entry") or not p.has("exit"):
			continue
		if p.get("arm",0)!=enemy.get("arm",0):
			continue
		var entry: float = float(p["entry"])
		if cur < entry and entry <= next_progress and entry < best_entry:
			best_entry = entry
			best_exit = float(p["exit"])
			found = true
	if found:
		enemy["td_count"] = count + 1
		enemy["td_progress"] = best_exit
		enemy["portal_used"] = true
		enemy["portal_from"] = best_entry
		enemy["portal_to"] = best_exit
		enemy["progress"] = best_exit
		return best_exit
	enemy["progress"] = next_progress
	return next_progress


## Validate the "Корни-сборщики" recipe: leader is `seeds`, plus a `roots` and a
## `collector`, all at level III. The three members must be connected through the
## 8-direction neighbourhood graph *of the members themselves* — an arbitrary
## bridge tower (e.g. a turret) does NOT connect them (GDD §6.3). This keeps the
## cluster local. Members need not touch the leader directly (a member chain may
## bridge them). Deterministic: the lowest cells in (y, then x) order are chosen
## among valid candidates. Returns [leader, roots, collector] on success,
## otherwise an empty Array[Vector2i].
static func recipe_cells(towers: Dictionary, leader: Vector2i) -> Array[Vector2i]:
	var empty: Array[Vector2i] = []
	if not towers.has(leader):
		return empty
	var lrec: Dictionary = towers[leader]
	if String(lrec.get("id", "")) != RECIPE_LEADER or int(lrec.get("level", 0)) < MAX_LEVEL:
		return empty
	var component: Array = _member_component(towers, leader)
	var roots_cells: Array[Vector2i] = []
	var collector_cells: Array[Vector2i] = []
	for cell in component:
		var rec: Dictionary = towers[cell]
		if int(rec.get("level", 0)) < MAX_LEVEL:
			continue
		var id: String = String(rec.get("id", ""))
		if id == RECIPE_ROOTS:
			roots_cells.append(cell)
		elif id == RECIPE_COLLECTOR:
			collector_cells.append(cell)
	if roots_cells.is_empty() or collector_cells.is_empty():
		return empty
	_sort_cells(roots_cells)
	_sort_cells(collector_cells)
	var result: Array[Vector2i] = [leader, roots_cells[0], collector_cells[0]]
	return result


## Validate a SPECIFIC, already-chosen recipe triple (e.g. a pinned/locked set or
## one restored from a save), independently of `recipe_cells`' deterministic pick.
## Checks each cell on its own merits: present, correct role, level III, and all
## three mutually reachable through the member-only adjacency graph. This keeps a
## locked recipe valid even when a later level-III member would change the
## canonical selection. `members` is [leader, roots, collector] (order-agnostic).
static func recipe_valid(towers: Dictionary, leader: Vector2i, members: Array) -> bool:
	if members.size() != 3:
		return false
	if not towers.has(leader):
		return false
	var lrec: Dictionary = towers[leader]
	if String(lrec.get("id", "")) != RECIPE_LEADER or int(lrec.get("level", 0)) < MAX_LEVEL:
		return false
	var seen: Dictionary = {}
	var seeds_n: int = 0
	var roots_n: int = 0
	var collector_n: int = 0
	for cell in members:
		if not (cell is Vector2i):
			return false
		if seen.has(cell):
			return false
		seen[cell] = true
		if not towers.has(cell):
			return false
		var rec: Dictionary = towers[cell]
		if int(rec.get("level", 0)) < MAX_LEVEL:
			return false
		var id: String = String(rec.get("id", ""))
		if id == RECIPE_LEADER:
			seeds_n += 1
		elif id == RECIPE_ROOTS:
			roots_n += 1
		elif id == RECIPE_COLLECTOR:
			collector_n += 1
		else:
			return false
	if not seen.has(leader):
		return false
	if seeds_n != 1 or roots_n != 1 or collector_n != 1:
		return false
	var component: Array = _member_component(towers, leader)
	for cell in members:
		if not component.has(cell):
			return false
	return true


# ---------------------------------------------------------------- helpers
## Connected component of `start` using ONLY valid recipe members as nodes, so
## non-member towers cannot bridge the recipe (locality).
static func _member_component(towers: Dictionary, start: Vector2i) -> Array:
	var seen: Dictionary = {start: true}
	var queue: Array = [start]
	var out: Array = []
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		out.append(cur)
		for nb in towers:
			if seen.has(nb) or not Placement.near(cur,nb):
				continue
			if not _is_member(towers[nb]):
				continue
			seen[nb] = true
			queue.append(nb)
	return out

static func _is_member(rec: Dictionary) -> bool:
	if int(rec.get("level", 0)) < MAX_LEVEL:
		return false
	var id: String = String(rec.get("id", ""))
	return id == RECIPE_LEADER or id == RECIPE_ROOTS or id == RECIPE_COLLECTOR

# ---------------------------------------------------------------- «Резонансный лазер»
## Validate the resonance-laser recipe: leader is `laser`, plus a `portal` and an
## `electric`, all level III, connected through the member-only adjacency graph
## (same locality rule as «Корни-сборщики»). Returns [laser, portal, electric] on
## success, otherwise an empty Array[Vector2i]. Deterministic member pick.
static func recipe_resonance_laser_cells(towers: Dictionary, leader: Vector2i) -> Array[Vector2i]:
	var empty: Array[Vector2i] = []
	if not towers.has(leader):
		return empty
	var lrec: Dictionary = towers[leader]
	if String(lrec.get("id", "")) != RESONANCE_LEADER or int(lrec.get("level", 0)) < MAX_LEVEL:
		return empty
	var component: Array = _resonance_component(towers, leader)
	var portal_cells: Array[Vector2i] = []
	var electric_cells: Array[Vector2i] = []
	for cell in component:
		var rec: Dictionary = towers[cell]
		if int(rec.get("level", 0)) < MAX_LEVEL:
			continue
		var id: String = String(rec.get("id", ""))
		if id == RESONANCE_PORTAL:
			portal_cells.append(cell)
		elif id == RESONANCE_ELECTRIC:
			electric_cells.append(cell)
	if portal_cells.is_empty() or electric_cells.is_empty():
		return empty
	_sort_cells(portal_cells)
	_sort_cells(electric_cells)
	return [leader, portal_cells[0], electric_cells[0]]

## Validate a SPECIFIC, already-chosen resonance triple (for pinned/locked sets).
static func recipe_resonance_laser_valid(towers: Dictionary, leader: Vector2i, members: Array) -> bool:
	if members.size() != 3:
		return false
	if not towers.has(leader):
		return false
	var lrec: Dictionary = towers[leader]
	if String(lrec.get("id", "")) != RESONANCE_LEADER or int(lrec.get("level", 0)) < MAX_LEVEL:
		return false
	var seen: Dictionary = {}
	var laser_n: int = 0
	var portal_n: int = 0
	var electric_n: int = 0
	for cell in members:
		if not (cell is Vector2i):
			return false
		if seen.has(cell):
			return false
		seen[cell] = true
		if not towers.has(cell):
			return false
		var rec: Dictionary = towers[cell]
		if int(rec.get("level", 0)) < MAX_LEVEL:
			return false
		var id: String = String(rec.get("id", ""))
		if id == RESONANCE_LEADER:
			laser_n += 1
		elif id == RESONANCE_PORTAL:
			portal_n += 1
		elif id == RESONANCE_ELECTRIC:
			electric_n += 1
		else:
			return false
	if not seen.has(leader):
		return false
	if laser_n != 1 or portal_n != 1 or electric_n != 1:
		return false
	var component: Array = _resonance_component(towers, leader)
	for cell in members:
		if not component.has(cell):
			return false
	return true

## Connected component of `start` using ONLY resonance members as nodes.
static func _resonance_component(towers: Dictionary, start: Vector2i) -> Array:
	var seen: Dictionary = {start: true}
	var queue: Array = [start]
	var out: Array = []
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		out.append(cur)
		for nb in towers:
			if seen.has(nb) or not Placement.near(cur,nb):
				continue
			if not _is_resonance_member(towers[nb]):
				continue
			seen[nb] = true
			queue.append(nb)
	return out

static func _is_resonance_member(rec: Dictionary) -> bool:
	if int(rec.get("level", 0)) < MAX_LEVEL:
		return false
	var id: String = String(rec.get("id", ""))
	return id == RESONANCE_LEADER or id == RESONANCE_PORTAL or id == RESONANCE_ELECTRIC

static func _sort_cells(cells: Array[Vector2i]) -> void:
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y == b.y:
			return a.x < b.x
		return a.y < b.y)

static func _orthogonal(a: Vector2i, b: Vector2i) -> bool:
	# The path cell owns half a step either way along its side, including free placement.
	var delta := (Placement.point(a)-Placement.point(b)).abs()
	return minf(delta.x,delta.y) <= 0.5 and maxf(delta.x,delta.y) <= 1.35
