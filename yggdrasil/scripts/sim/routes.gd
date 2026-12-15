extends RefCounted
# generated module: routes.gd

static func enemy_pos(_simr, progress: float) -> Vector2:
	var hit: Variant = _simr._ep_cache.get(progress)
	if hit != null:
		return hit
	var n: int = _simr.path.size()
	if n == 0:
		return Vector2.ZERO
	if progress <= 0.0:
		var p0: Vector2 = _simr._center(_simr.path[0])
		_simr._ep_cache[progress] = p0
		return p0
	if progress >= float(n - 1):
		var pn: Vector2 = _simr._center(_simr.path[n - 1])
		_simr._ep_cache[progress] = pn
		return pn
	var i: int = int(floor(progress))
	var f: float = progress - float(i)
	var pos: Vector2 = _simr._center(_simr.path[i]).lerp(_simr._center(_simr.path[i + 1]), f)
	_simr._ep_cache[progress] = pos
	return pos


## Position of a specific enemy: fork enemies walk their own arm (see _routes),
## so the route lookup is per enemy while the maths stays exactly the same.
static func enemy_position(_simr, e: Dictionary) -> Vector2:
	var r = _simr._routes.get(int(e.get("route_id", -1)), null)
	if r is Array and (r as Array).size() >= 2:
		return _simr._pos_on_route(r, float(e.get("progress", 0.0)))
	return _simr.enemy_pos(float(e.get("progress", 0.0)))


## Callable-free helper the M2 modules use: prefers the per-enemy position.
static func _e_pos(_simr, e: Dictionary) -> Vector2:
	return _simr.enemy_position(e)

static func _pos_on_route(_simr, route: Array, progress: float) -> Vector2:
	var n: int = route.size()
	if n == 0:
		return Vector2.ZERO
	if progress <= 0.0:
		return _simr._center(route[0])
	if progress >= float(n - 1):
		return _simr._center(route[n - 1])
	var i: int = int(floor(progress))
	var f: float = progress - float(i)
	return _simr._center(route[i]).lerp(_simr._center(route[i + 1]), f)


## The route an enemy actually follows (its arm, or the map route).
static func route_of(_simr, e: Dictionary) -> Array:
	var r = _simr._routes.get(int(e.get("route_id", -1)), null)
	if r is Array and not (r as Array).is_empty():
		return r
	return _simr.path


## Every cell of the map's route(s): path cells plus, on a fork map, both arms
## and the merge tail. Building is forbidden on all of them.
static func route_cells(_simr) -> Dictionary:
	var out: Dictionary = {}
	for c in _simr.path:
		out[c] = true
	for c in _simr._extra_route_cells:
		out[c] = true
	return out


## Recompute the non-primary route cells of the active map (fork arms + tail).
static func _refresh_extra_routes(_simr) -> void:
	_simr.road_strokes = _simr._road_geometry(_simr.path,_simr.Maps.resolve(_simr.map_id))
	_simr._extra_route_cells = {}
	if not _simr.Maps.is_fork(_simr.map_id):
		return
	var m: Dictionary = _simr.Maps.resolve(_simr.map_id)
	var primary: Dictionary = {}
	for c in _simr.path:
		primary[c] = true
	for arm in m.get("branches", []):
		for c in arm:
			if not primary.has(c):
				_simr._extra_route_cells[c] = true
	for c in m.get("merge", []):
		if not primary.has(c):
			_simr._extra_route_cells[c] = true


static func _sorted_cells(_simr) -> Array:
	return _simr._sorted_keys(_simr.towers)

static func _sorted_keys(_simr, d: Dictionary) -> Array:
	var keys: Array = d.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y == b.y:
			return a.x < b.x
		return a.y < b.y)
	return keys

static func _center(_simr, cell: Vector2i) -> Vector2:
	return _simr.Placement.point(cell)

static func _adjacent(_simr, a: Vector2i, b: Vector2i) -> bool:
	return _simr.Placement.near(a,b)

static func _in_bounds(_simr, cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _simr.WIDTH and cell.y < _simr.HEIGHT


## JSON decodes integers as floats, so accept both representations but never
## silently truncate fractions, infinities or values outside the int64 range.
static func _is_num(_simr, v: Variant) -> bool:
	if v is int:
		return true
	return v is float and is_finite(v) and floor(v) == v and v >= -9223372036854775808.0 and v < 9223372036854775808.0

static func _cell_valid(_simr, cell: Vector2i) -> bool:
	return _simr._in_bounds(cell) and not _simr.path.has(cell) and not _simr._extra_route_cells.has(cell)

