extends RefCounted
## A foot needs a single lookup. Each static bed registers in every cell
## reached by its interaction radius, including both sides of tile seams.
var _cells := {}
const EMPTY := []

func clear() -> void:
	_cells.clear()

func register(point: Vector2, reach: float, index: int) -> void:
	var lo := Vector2i((point - Vector2.ONE * reach).floor())
	var hi := Vector2i((point + Vector2.ONE * reach).floor())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			_cells.get_or_add(Vector2i(x,y), []).append(index)

func near(foot: Vector2) -> Array:
	return _cells.get(Vector2i(foot.floor()), EMPTY)
