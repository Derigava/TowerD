extends RefCounted
const Geo := preload("res://scripts/m2/placement.gd")

static func enemy_pos(sim, progress: float) -> Vector2:
	var hit: Variant = sim._ep_cache.get(progress)
	if hit != null:
		return hit
	var n: int = sim.path.size()
	if n == 0:
		return Vector2.ZERO
	if progress <= 0.0:
		var p0: Vector2 = Geo.point(sim.path[0])
		sim._ep_cache[progress] = p0
		return p0
	if progress >= float(n - 1):
		var pn: Vector2 = Geo.point(sim.path[n - 1])
		sim._ep_cache[progress] = pn
		return pn
	var i: int = int(floor(progress))
	var f: float = progress - float(i)
	var pos: Vector2 = Geo.point(sim.path[i]).lerp(Geo.point(sim.path[i + 1]), f)
	sim._ep_cache[progress] = pos
	return pos

## Position of a specific enemy: fork enemies walk their own arm (see _routes),
## so the route lookup is per enemy while the maths stays exactly the same.
static func enemy_position(sim, e: Dictionary) -> Vector2:
	var prog := float(e.get("progress", 0.0))
	var rid: Variant = e.get("route_id", -1)
	var eid := int(e.get("id", -1))
	if eid >= 0:
		var cached: Variant = sim._e_pos_cache.get(eid)
		if cached != null and float(cached[0]) == prog and cached[1] == rid:
			return cached[2]
	var r = sim._routes.get(int(rid), null) if rid != null else null
	var pos: Vector2
	if r is Array and (r as Array).size() >= 2:
		pos = _pos_on_route(sim, r, prog)
	else:
		pos = enemy_pos(sim, prog)
	if eid >= 0:
		sim._e_pos_cache[eid] = [prog, rid, pos]
	return pos

static func _pos_on_route(sim, route: Array, progress: float) -> Vector2:
	var n: int = route.size()
	if n == 0:
		return Vector2.ZERO
	if progress <= 0.0:
		return Geo.point(route[0])
	if progress >= float(n - 1):
		return Geo.point(route[n - 1])
	var i: int = int(floor(progress))
	var f: float = progress - float(i)
	return Geo.point(route[i]).lerp(Geo.point(route[i + 1]), f)

## The route an enemy actually follows (its arm, or the map route).
static func route_of(sim, e: Dictionary) -> Array:
	var r = sim._routes.get(int(e.get("route_id", -1)), null)
	if r is Array and not (r as Array).is_empty():
		return r
	return sim.path

## Every cell of the map's route(s): path cells plus, on a fork map, both arms
## and the merge tail. Building is forbidden on all of them.
static func route_cells(sim) -> Dictionary:
	var out: Dictionary = {}
	for c in sim.path:
		out[c] = true
	for c in sim._extra_route_cells:
		out[c] = true
	return out

## Recompute the non-primary route cells of the active map (fork arms + tail).
static func _refresh_extra_routes(sim) -> void:
	sim.road_strokes = sim._road_geometry(sim.path,sim.Maps.resolve(sim.map_id))
	sim._extra_route_cells = {}
	if not sim.Maps.is_fork(sim.map_id):
		return
	var m: Dictionary = sim.Maps.resolve(sim.map_id)
	var primary: Dictionary = {}
	for c in sim.path:
		primary[c] = true
	for arm in m.get("branches", []):
		for c in arm:
			if not primary.has(c):
				sim._extra_route_cells[c] = true
	for c in m.get("merge", []):
		if not primary.has(c):
			sim._extra_route_cells[c] = true

static func _sorted_cells(sim) -> Array:
	return _sorted_keys(sim, sim.towers)

static func _sorted_keys(sim, d: Dictionary) -> Array:
	var keys: Array = d.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y == b.y:
			return a.x < b.x
		return a.y < b.y)
	return keys

static func _in_bounds(sim, cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < sim.WIDTH and cell.y < sim.HEIGHT

## JSON decodes integers as floats, so accept both representations but never
## silently truncate fractions, infinities or values outside the int64 range.
static func _is_num(sim, v: Variant) -> bool:
	if v is int:
		return true
	return v is float and is_finite(v) and floor(v) == v and v >= -9223372036854775808.0 and v < 9223372036854775808.0

static func _cell_valid(sim, cell: Vector2i) -> bool:
	return _in_bounds(sim, cell) and not sim.path.has(cell) and not sim._extra_route_cells.has(cell)

# --- portal cache -----------------------------------------------------------
static func _ensure_portals(sim) -> void:
	if sim._portal_rev == sim.revision:
		return
	sim._portal_rev = sim.revision
	sim._preview_cache.clear()
	_rebuild_portals(sim)

static func _portal_routes(sim, primary: Array, layout: Dictionary) -> Array:
	var routes = [primary]
	for arm in range(1,layout.get("branches",[]).size()):
		routes.append(sim.Maps.route_for(layout,arm))
	return routes

static func _rebuild_portals(sim) -> void:
	sim._portals = []
	var routes = _portal_routes(sim, sim.path,sim.Maps.resolve(sim.map_id))
	for cell in sim._sorted_cells():
		if sim.towers[cell].id!="portal" or sim.towers[cell].has("bound"):
			continue
		var plan = sim.Board.portal_plan(routes,cell,sim._portals,sim.portal_distance(),sim.towers[cell].get("anchor",{}))
		if not plan.has("error"):
			sim._portals.append_array(plan.gates)

static func _portal_candidate_for(sim, cell: Vector2i) -> Dictionary:
	_ensure_portals(sim)
	return sim.Board.portal_plan(_portal_routes(sim, sim.path,sim.Maps.resolve(sim.map_id)),cell,sim._portals,sim.portal_distance())
