extends RefCounted
class_name ExpeditionProjections
## Mirror reflection geometry and derived projection lookup. Images are never
## towers: only a valid free placement point is returned for links/combos.

const Placement = preload("res://scripts/m2/placement.gd")
const SENTINEL := Vector2i(-1, -1)

static func reflect(a: Vector2, b: Vector2, point: Vector2) -> Vector2:
	var axis: Vector2 = b - a
	if axis.length_squared() <= 0.000001:
		return point
	var u: Vector2 = axis.normalized()
	return a + 2.0 * u * (point - a).dot(u) - (point - a)

static func project_cell(a: Vector2, b: Vector2, source: Vector2i, board: Vector2i, road: Array, occupied: Dictionary) -> Vector2i:
	if not occupied.has(source) or a.distance_squared_to(b) <= 0.000001:
		return SENTINEL
	var reflected: Vector2 = reflect(a, b, Placement.point(source))
	if reflected.x < 0.0 or reflected.y < 0.0 or reflected.x > float(board.x) or reflected.y > float(board.y):
		return SENTINEL
	var key: Vector2i = Placement.key(reflected)
	if key == source:
		return SENTINEL
	if not Placement.clear_at(key, board, road, occupied):
		return SENTINEL
	return key
