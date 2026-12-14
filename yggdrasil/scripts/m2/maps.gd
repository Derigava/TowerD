extends RefCounted
## M2/M6 map catalog. Pure data + pure static helpers — no engine nodes, no sim
## dependency, so the sim, the HUD and the tests can all read the same routes.
##
## Every map has ONE spawn (path[0]) and ONE destination (path[last]); a route is
## the ordered list of grid cells an enemy walks, exactly as `sim.path` is used
## today (linear motion along a given route — the base concept never changes).
## A map may be a `linear` corridor or a `fork` (see `spawn_plan`), but a fork has
## ONE entrance cell and ONE exit cell: the branches share the entrance and merge
## back into the shared tail, so there is still exactly one spawn and one goal.
##
## Layout of the legacy map (`origin`) is byte-for-byte the route scripts/sim.gd
## built before maps existed (row 3, x = 0..14, left to right), so a 1.0/1.1 save
## remains a valid checkpoint of it.

const DEFAULT_ID: String = "origin"

const MAPS: Array = [
	{
		"id": "origin",
		"name": "Пролом",
		"preview": "Прямой коридор через весь лес: одна линия, весь урон должен прийтись на неё.",
		"description": "Базовая карта. Ровная линия из 15 клеток: свободные зоны сверху и снизу, обзор всего маршрута за один экран, строительство вплотную к пути. Хорошо для знакомства с башнями и связями.",
		"kind": "linear",
		"difficulty": "Начальная",
		"path": [Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3),
			Vector2i(5, 3), Vector2i(6, 3), Vector2i(7, 3), Vector2i(8, 3), Vector2i(9, 3),
			Vector2i(10, 3), Vector2i(11, 3), Vector2i(12, 3), Vector2i(13, 3), Vector2i(14, 3)],
		"tuning": {"hp": 1.0, "speed": 1.0, "timer": 1.0, "income": 1.0},
	},
	{
		"id": "serpentine",
		"portal_distance": 2,
		"name": "Скрученный тракт",
		"preview": "Змейка с шестью поворотами. Петля вернёт врага на четыре клетки вдоль пути.",
		"description": "Маршрут петляет по карте и трижды проходит вплотную к самому себе. Одна башня в узком «кармане» достаёт сразу до трёх участков пути — радиус и связи решают больше, чем урон.",
		"kind": "linear",
		"difficulty": "Средняя",
		"path": [
			Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(3, 2),
			Vector2i(3, 3), Vector2i(2, 3), Vector2i(1, 3), Vector2i(1, 4), Vector2i(1, 5),
			Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5), Vector2i(5, 5), Vector2i(5, 4),
			Vector2i(5, 3), Vector2i(5, 2), Vector2i(5, 1), Vector2i(6, 1), Vector2i(7, 1),
			Vector2i(8, 1), Vector2i(9, 1), Vector2i(9, 2), Vector2i(9, 3), Vector2i(9, 4),
			Vector2i(9, 5), Vector2i(10, 5), Vector2i(11, 5), Vector2i(12, 5), Vector2i(13, 5),
			Vector2i(14, 5),
		],
		"tuning": {"hp": 0.95, "speed": 1.0, "timer": 1.0, "income": 1.0},
	},
	{
		"id": "fork",
		"name": "Разлом",
		"preview": "Один вход, развилка на два рукава и слияние перед выходом.",
		"description": "Из разлома противники выходят по двум ветвям: короткой прямой и длинной обходной. Каждый враг выбирает рукав по своей функции (см. «Правила развилки»); оба потока сходятся в общий выход, где имеет смысл держать общую оборону.",
		"kind": "fork",
		"difficulty": "Средняя",
		# Оба рукава — непрерывные прогулки по сетке (шаг ровно одна клетка): обходной
		# рукав поднимается на верхнюю полосу через (1,2) и возвращается вниз через
		# (7,2), иначе враг «перепрыгивает» клетку и дорога рвётся в рендере.
		"branches": [
			[Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3),
				Vector2i(5, 3), Vector2i(6, 3), Vector2i(7, 3)],
			[Vector2i(0, 3), Vector2i(1, 3), Vector2i(1, 2), Vector2i(1, 1), Vector2i(2, 1),
				Vector2i(3, 1), Vector2i(4, 1), Vector2i(5, 1), Vector2i(6, 1), Vector2i(7, 1),
				Vector2i(7, 2), Vector2i(7, 3)],
		],
		"merge": [Vector2i(7, 3), Vector2i(8, 3), Vector2i(9, 3), Vector2i(10, 3), Vector2i(11, 3),
			Vector2i(12, 3), Vector2i(13, 3), Vector2i(14, 3)],
		"tuning": {"hp": 0.69, "speed": 1.0, "timer": 0.9, "income": 1.05},
	},
	{
		"id": "labyrinth",
		"name": "Тени извилин",
		"preview": "Извилистая карта: четыре поворота, свободные зоны тремя островами.",
		"description": "Длинный змеевидный маршрут делит поле на три острова застройки. Башни на стыке островов перекрывают два участка пути, но отрезаны от остального поля — связи и рецепты приходится собирать компактно.",
		"kind": "linear",
		"difficulty": "Сложная",
		"path": [
			Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1),
			Vector2i(5, 1), Vector2i(6, 1), Vector2i(7, 1), Vector2i(8, 1), Vector2i(9, 1),
			Vector2i(9, 2), Vector2i(9, 3),
			Vector2i(8, 3), Vector2i(7, 3), Vector2i(6, 3), Vector2i(5, 3), Vector2i(4, 3),
			Vector2i(3, 3), Vector2i(2, 3), Vector2i(1, 3),
			Vector2i(1, 4), Vector2i(1, 5),
			Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5), Vector2i(5, 5), Vector2i(6, 5),
			Vector2i(7, 5), Vector2i(8, 5), Vector2i(9, 5), Vector2i(10, 5), Vector2i(11, 5),
			Vector2i(12, 5), Vector2i(13, 5), Vector2i(14, 5),
		],
		"tuning": {"hp": 0.88, "speed": 1.0, "timer": 1.1, "income": 1.0},
	},
	{
		"id": "root_bend",
		"name": "Корневая заводь",
		"preview": "Дорога ныряет вниз по левой полосе, разворачивается под островком, поднимается по правой и уходит длинной нижней полосой.",
		"description": "Вертикальная шпилька: маршрут идёт по верхней полосе, уходит ВНИЗ по левой полосе шпильки (x=6), разворачивается под островком в (7,5) и поднимается по правой полосе (x=8) обратно наверх, после чего уходит вправо, спускается по правому краю и выходит на длинную нижнюю полосу из 15 клеток, которая тянется через всё поле к Иггдрасилю. Островок между полосами шпильки — клетки (7,1)…(7,4): пара соседних башен на (7,1) и (7,2) простреливает обе полосы сразу, поэтому здесь радиус и связи важнее чистого урона. «Временная петля» возвращает врага на шесть клеток и на прямой, и на повороте.",
		"kind": "linear",
		"difficulty": "Средняя",
		# Геометрия отличается от старых карт по форме, а не сдвигом полос: шпилька
		# вертикальная (спуск слева, подъём справа), островок — столбец из двух
		# соседних клеток между полосами, выход — одна длинная нижняя полоса.
		"path": [
			# верхняя полоса слева направо
			Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1),
			Vector2i(5, 1), Vector2i(6, 1),
			# левая полоса шпильки — спуск сверху вниз
			Vector2i(6, 2), Vector2i(6, 3), Vector2i(6, 4), Vector2i(6, 5),
			# разворот под островком
			Vector2i(7, 5),
			# правая полоса шпильки — подъём снизу вверх
			Vector2i(8, 5), Vector2i(8, 4), Vector2i(8, 3), Vector2i(8, 2), Vector2i(8, 1),
			# верхняя полоса справа от шпильки и правый край
			Vector2i(9, 1), Vector2i(10, 1), Vector2i(11, 1), Vector2i(12, 1),
			Vector2i(13, 1), Vector2i(14, 1),
			Vector2i(14, 2), Vector2i(14, 3), Vector2i(14, 4), Vector2i(14, 5), Vector2i(14, 6),
			# длинный горизонтальный выход под портал (15 клеток)
			Vector2i(13, 6), Vector2i(12, 6), Vector2i(11, 6), Vector2i(10, 6),
			Vector2i(9, 6), Vector2i(8, 6), Vector2i(7, 6), Vector2i(6, 6),
			Vector2i(5, 6), Vector2i(4, 6), Vector2i(3, 6), Vector2i(2, 6),
			Vector2i(1, 6), Vector2i(0, 6),
		],
		"tuning": {"hp": 1.0, "speed": 1.0, "timer": 1.0, "income": 1.0},
	},
]

# ---------------------------------------------------------------- fork rules
## How an enemy picks its branch at a `fork` map. The default is a deterministic
## function of the enemy's OWN kind, so a wave shows both arms and the choice is
## reproducible in tests and saves:
##   * `incubator` / `healer` (support)    -> `offense` arm (the short one)
##   * `split` / `merge` / `parasite`     -> `defense` arm (the long one)
##   * everything else (incl. plain)      -> alternates by spawn index
## Both arms leave from the SAME entrance cell and rejoin the SAME merge cell, so
## this never creates a second spawn or a second destination.
const FORK_RULE: String = "kind"
const FORK_OFFENSE_KINDS: Array = ["incubator", "healer", "agitator"]
const FORK_DEFENSE_KINDS: Array = ["split", "merge", "parasite", "conductor"]

# ---------------------------------------------------------------- helpers
static func ids() -> Array:
	var out: Array = []
	for m in MAPS:
		out.append(String(m["id"]))
	return out

static func has(id: String) -> bool:
	return not find(id).is_empty()

static func find(id: String) -> Dictionary:
	for m in MAPS:
		if String(m["id"]) == id:
			return m
	return {}

## The catalog entry for any save that predates maps / carries an unknown id.
static func resolve(id: String) -> Dictionary:
	var m := find(id)
	return m if not m.is_empty() else find(DEFAULT_ID)

static func is_fork(id: String) -> bool:
	return String(resolve(id).get("kind", "linear")) == "fork"

## Every route (arm) of the map. A linear map has exactly one.
static func routes(id: String) -> Array:
	var m := resolve(id)
	if is_fork(id):
		var out: Array = []
		for arm in m.get("branches", []):
			out.append(arm)
		return out
	return [m.get("path", [])]

## The branch an enemy takes. `arm` is 0 for the first (offense) branch and 1 for
## the second (defense) one. Only meaningful on a fork map.
static func branch_for(kind: String, spawn_index: int) -> int:
	if FORK_OFFENSE_KINDS.has(kind):
		return 0
	if FORK_DEFENSE_KINDS.has(kind):
		return 1
	return spawn_index % 2

## The full route a fork enemy walks: entrance -> its arm -> merge tail. The arm
## is reported without its first cell (the shared entrance) and its last cell
## (the shared merge point) so no cell is walked twice.
static func route_for(m: Dictionary, arm: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var branches: Array = m.get("branches", [])
	if branches.is_empty():
		for c in m.get("path", []):
			out.append(c)
		return out
	var idx: int = clampi(arm, 0, branches.size() - 1)
	var b: Array = branches[idx]
	for i in range(b.size()):
		out.append(b[i])
	var merge: Array = m.get("merge", [])
	for i in range(1, merge.size()):
		out.append(merge[i])
	return out

## Human-readable branch name (for the map screen and the enemy readout).
static func branch_name(arm: int) -> String:
	return "короткий рукав" if arm == 0 else "обходной рукав"

static func fork_rule_text() -> String:
	return "Враг выбирает рукав по своей функции: поддержка (%s) — короткий, делящиеся и распределяющие (%s) — обходной, обычные враги чередуются. Оба рукава выходят из одного разлома и сходятся в одном выходе." % [
		", ".join(PackedStringArray(FORK_OFFENSE_KINDS)),
		", ".join(PackedStringArray(FORK_DEFENSE_KINDS))]

## Route statistics for the map-selection screen (all deterministic).
static func stats(id: String) -> Dictionary:
	var m := resolve(id)
	var route: Array = m.get("path", []) if not is_fork(id) else []
	if is_fork(id):
		# the two arms are reported separately; the stats describe the long arm
		var arms: Array = m.get("branches", [])
		var long_arm: Array = []
		for a in arms:
			if a.size() > long_arm.size():
				long_arm = a
		var total: Array = long_arm.duplicate()
		var merge: Array = m.get("merge", [])
		for i in range(1, merge.size()):
			total.append(merge[i])
		route = total
	var cells: int = route.size()
	var turns: int = 0
	for i in range(1, route.size() - 1):
		var a: Vector2i = route[i] - route[i - 1]
		var b: Vector2i = route[i + 1] - route[i]
		if a != b:
			turns += 1
	var free: int = 0
	var w: int = 15
	var h: int = 7
	for y in range(h):
		for x in range(w):
			var hit: bool = false
			for arm in (m.get("branches", []) if is_fork(id) else [m.get("path", [])]):
				if (arm as Array).has(Vector2i(x, y)):
					hit = true
					break
			if not hit and is_fork(id) and (m.get("merge", []) as Array).has(Vector2i(x, y)):
				hit = true
			if not hit:
				free += 1
	return {
		"cells": cells,
		"turns": turns,
		"free_cells": free,
		"branches": 2 if is_fork(id) else 1,
		"difficulty": String(m.get("difficulty", "")),
		"kind": String(m.get("kind", "linear")),
		"rules": fork_rule_text() if is_fork(id) else "",
	}

static func tuning(id: String) -> Dictionary:
	var t: Dictionary = resolve(id).get("tuning", {})
	return {
		"hp": float(t.get("hp", 1.0)),
		"speed": float(t.get("speed", 1.0)),
		"timer": float(t.get("timer", 1.0)),
		"income": float(t.get("income", 1.0)),
	}
