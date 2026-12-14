extends RefCounted
## Yggdrasil — геометрия нарисованной дороги (S5).
##
## Источник истины — РЕАЛЬНЫЕ упорядоченные маршруты: путь активной карты
## (Sim.path / Maps.route_for) и каждый рукав развилки. Из них строится набор
## отрезков, поэтому:
##   * одна проходимая клетка = ровно один тайл (общий вход и дерево не
##     дублируются вторым рукавом);
##   * поворот и Т-стык считаются по фактическим связям клетки, а не по
##     соседству клеток в наборе — иначе параллельные соседние участки
##     склеиваются ложным проходом (например (7,5)-(7,6) на «Корневой заводи»,
##     где столбец шпильки идёт вплотную к нижней полосе);
##   * разрыв данных (шаг больше одной клетки) не превращается в «телепорт»:
##     такое ребро отбрасывается и попадает в `gaps`, чтобы тест это увидел.
##
## Модуль чистый (без текстуры и без Sim): принимает маршруты, отдаёт клетки,
## связи и вид тайла. Рисует HUD.

## Полоса дороги внутри тайла 256×256: строки 77..177 → 0.398 ширины клетки,
## отступ полосы от края клетки 77/256. Нужны, чтобы Т-стык дорисовывался
## отводом ровно той же ширины (своего спрайта «Т» в ассетах нет, а полный
## cross_4 добавил бы четвёртое, несуществующее ответвление).
const BAND: float = 0.398
const ROAD_EDGE: float = 0.301

const STRAIGHT: Array = ["horizontal", "vertical"]
const TURNS: Array = ["turn_NE", "turn_NW", "turn_SE", "turn_SW"]
const KINDS: Array = ["horizontal", "vertical", "turn_NE", "turn_NW", "turn_SE", "turn_SW", "t_junction", "cross_4"]


## Build the road graph from ordered routes (each an Array[Vector2i]).
## Returns {links: {cell: {neighbor: true}}, cells: Array[Vector2i] (first-seen
## order), edges: {"ax,ay-bx,by": true}, gaps: [[a, b], ...], entrance, exit}.
static func build(routes: Array) -> Dictionary:
	var links: Dictionary = {}
	var order: Array[Vector2i] = []
	var edges: Dictionary = {}
	var gaps: Array = []
	var entrance := Vector2i.ZERO
	var exit := Vector2i.ZERO
	var have_route := false
	for raw in routes:
		if not (raw is Array):
			continue
		var route: Array = raw
		if route.is_empty():
			continue
		if not have_route:
			entrance = route[0] as Vector2i
			exit = route[route.size() - 1] as Vector2i
			have_route = true
		for i in range(route.size()):
			var cell: Vector2i = route[i] as Vector2i
			if not links.has(cell):
				links[cell] = {}
				order.append(cell)
		for i in range(1, route.size()):
			var a: Vector2i = route[i - 1] as Vector2i
			var b: Vector2i = route[i] as Vector2i
			var d := b - a
			if absi(d.x) + absi(d.y) != 1:
				gaps.append([a, b])
				continue
			(links[a] as Dictionary)[b] = true
			(links[b] as Dictionary)[a] = true
			edges[_edge_key(a, b)] = true
	return {
		"links": links,
		"cells": order,
		"edges": edges,
		"gaps": gaps,
		"entrance": entrance,
		"exit": exit,
		"has_route": have_route,
	}


## One tile per road cell, in first-seen order.
## Each tile: {cell, kind, stub, axis, degree}. `kind` "" means the cell had no
## connection at all (should not happen with a real route).
static func tiles(layout: Dictionary) -> Array:
	var out: Array = []
	for c in layout.get("cells", []):
		var cell: Vector2i = c as Vector2i
		var nb := neighbors(layout, cell)
		var info := kind_for(cell, nb)
		out.append({
			"cell": cell,
			"kind": String(info["kind"]),
			"stub": info["stub"],
			"axis": info["axis"],
			"degree": nb.size(),
		})
	return out


## Connected neighbors of a cell, in a deterministic order (x, then y).
static func neighbors(layout: Dictionary, cell: Vector2i) -> Array:
	var links: Dictionary = layout.get("links", {})
	var d: Dictionary = links.get(cell, {})
	var nb: Array = d.keys()
	nb.sort_custom(func(a, b):
		var ca: Vector2i = a as Vector2i
		var cb: Vector2i = b as Vector2i
		if ca.x != cb.x:
			return ca.x < cb.x
		return ca.y < cb.y)
	return nb


## Tile kind from the cell's connected neighbors:
##   0 -> "" (isolated)        1 -> end cap (straight along its only arm)
##   2 -> straight or turn     3 -> T-junction (through axis + stub)
##   4 -> cross (full cross_4 sprite is actually correct here)
static func kind_for(cell: Vector2i, nb: Array) -> Dictionary:
	var dirs: Array = []
	for n in nb:
		dirs.append((n as Vector2i) - cell)
	match dirs.size():
		0:
			return {"kind": "", "stub": Vector2i.ZERO, "axis": Vector2i.ZERO}
		1:
			return _straight(dirs[0] as Vector2i)
		2:
			var a: Vector2i = dirs[0] as Vector2i
			var b: Vector2i = dirs[1] as Vector2i
			if a == -b:
				return _straight(a)
			return _turn(a, b)
		3:
			for i in range(3):
				for j in range(i + 1, 3):
					var a: Vector2i = dirs[i] as Vector2i
					var b: Vector2i = dirs[j] as Vector2i
					if a == -b:
						var stub: Vector2i = dirs[3 - i - j] as Vector2i
						# Ось — направление, а не знак: нормализуем к «положительному».
						var axis: Vector2i = a if (a.x + a.y) > 0 else -a
						return {"kind": "t_junction", "stub": stub, "axis": axis}
			# Невозможно геометрически на сетке (три луча без пары), но данные
			# защищаем: рисуем как Т без отвода, чтобы не появилось лишнего луча.
			return {"kind": "t_junction", "stub": Vector2i.ZERO, "axis": dirs[0] as Vector2i}
		_:
			return {"kind": "cross_4", "stub": Vector2i.ZERO, "axis": Vector2i.ZERO}


static func _straight(dir: Vector2i) -> Dictionary:
	if dir == Vector2i.ZERO:
		return {"kind": "", "stub": Vector2i.ZERO, "axis": Vector2i.ZERO}
	return {"kind": "horizontal" if dir.x != 0 else "vertical", "stub": Vector2i.ZERO, "axis": dir}


## Turn kind from the two OUTWARD sides of the cell (same naming as
## scripts/ui/sprite_renderer.gd: NE = arms north + east).
static func _turn(a: Vector2i, b: Vector2i) -> Dictionary:
	var n: bool = a == Vector2i(0, -1) or b == Vector2i(0, -1)
	var s: bool = a == Vector2i(0, 1) or b == Vector2i(0, 1)
	var e: bool = a == Vector2i(1, 0) or b == Vector2i(1, 0)
	var w: bool = a == Vector2i(-1, 0) or b == Vector2i(-1, 0)
	var kind := ""
	if n and e:
		kind = "turn_NE"
	elif n and w:
		kind = "turn_NW"
	elif s and e:
		kind = "turn_SE"
	elif s and w:
		kind = "turn_SW"
	return {"kind": kind, "stub": Vector2i.ZERO, "axis": a}


static func _edge_key(a: Vector2i, b: Vector2i) -> String:
	# Неориентированное ребро: общий участок двух рукавов даёт один отрезок.
	var first: Vector2i = a
	var second: Vector2i = b
	if a.x > b.x or (a.x == b.x and a.y > b.y):
		first = b
		second = a
	return "%d,%d-%d,%d" % [first.x, first.y, second.x, second.y]


# Paths in board units through the painted tiles. A turn has two short
# straight ends and a quarter circle of radius 0.30, not a sharp elbow.
static func strokes(layout: Dictionary) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for tile in tiles(layout):
		var p := Vector2(tile.cell)+Vector2.ONE*0.5
		var axis := Vector2(tile.axis)
		if tile.kind.begins_with("turn_"):
			var nb := neighbors(layout,tile.cell)
			var a := Vector2(nb[0]-tile.cell)
			var b := Vector2(nb[1]-tile.cell)
			var line := PackedVector2Array([p+a*0.5])
			for i in 9:
				var u := i*PI/16
				line.append(p+0.30*(a*(1.0-sin(u))+b*(1.0-cos(u))))
			line.append(p+b*0.5)
			out.append(line)
		elif tile.kind=="cross_4":
			for d in [Vector2.RIGHT,Vector2.DOWN]:
				out.append(PackedVector2Array([p-d*0.5,p+d*0.5]))
		else:
			out.append(PackedVector2Array([p-axis*0.5,p+axis*0.5]))
			if tile.kind=="t_junction":
				out.append(PackedVector2Array([p,p+Vector2(tile.stub)*0.5]))
	return out
