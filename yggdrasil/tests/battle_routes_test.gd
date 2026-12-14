extends SceneTree
## S5 · Контракт отрисовки дорог: оба рукава, повороты и Т-стыки (scripts/hud.gd).
##
## Что фиксирует тест (до правки он КРАСНЫЙ):
##   * дорога на экране строится из ВСЕХ реальных маршрутов карты (Maps.route_for
##     для каждого рукава + фактический Sim.path), а не только из основного
##     пути: набор нарисованных клеток совпадает с Sim.route_cells();
##   * одна проходимая клетка = ровно один проход/тайл (общий вход и дерево не
##     дублируются вторым рукавом);
##   * на fork ровно два Т-стыка — (1,3) и (7,3), у каждого ровно три луча;
##     на остальных картах Т-стыков нет; клеток с четырьмя лучами нет нигде;
##   * виды тайлов соответствуют топологии (прямая/поворот/Т), отвод Т-стыка
##     смотрит в третью сторону, а не в четвёртую (без лишних ответвлений);
##   * «соседство» не принимается за связь: на «Корневой заводи» ложные рёбра
##     (7,5)-(7,6), (6,5)-(6,6), (8,5)-(8,6) обязаны отсутствовать, и КАЖДОЕ
##     ребро обязано быть последовательной парой реального маршрута;
##   * HUD рисует врага на ЕГО рукаве: позиция для отрисовки (hud._enemy_draw_pos)
##     совпадает с Sim.enemy_position и не сваливается на основной путь;
##   * живой бой на fork: враги одновременно на двух рукавах, каждый нарисован
##     на своей клетке.
##
## Запуск из корня проекта:
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/battle_routes_test.gd

const Hud := preload("res://scripts/hud.gd")
const Sim := preload("res://scripts/sim.gd")
const Maps := preload("res://scripts/m2/maps.gd")
const RoadLayout := preload("res://scripts/ui/road_layout.gd")

const STEP := 1.0 / 60.0
const FORK_ID := "fork"
const BEND_ID := "root_bend"
## Т-стыки «Разлома»: обходной рукав отходит от общей дороги и возвращается в неё.
const FORK_T_JUNCTIONS: Array = [Vector2i(1, 3), Vector2i(7, 3)]
## Ложные рёбра «Корневой заводи»: полосы идут вплотную, но не соединены.
const BEND_FALSE_EDGES: Array = [
	[Vector2i(7, 5), Vector2i(7, 6)],
	[Vector2i(6, 5), Vector2i(6, 6)],
	[Vector2i(8, 5), Vector2i(8, 6)],
]

var _pass: int = 0
var _fail: int = 0
var _tmp_idx: int = 0
var _tmp_paths: Array = []
var _files: Array = []


func _initialize() -> void:
	call_deferred("_run")


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func _tmp_settings() -> String:
	var p := "res://tests/.tmp_battle_routes_%d.cfg" % _tmp_idx
	_tmp_idx += 1
	_tmp_paths.append(p)
	DirAccess.remove_absolute(p)
	return p


func _mk_sim(id: String):
	var s = Sim.new()
	_files.append(s)
	s.new_game(id)
	return s


func _mk_hud(s) -> Control:
	var holder := Control.new()
	holder.size = Vector2(1152.0, 648.0)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var hud: Control = Hud.new()
	hud.settings_path = _tmp_settings()
	holder.add_child(hud)
	hud.bind(s)
	hud._relayout()
	return hud


func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x)), int(floor(p.y)))


## Геометрия дороги, которой реально располагает HUD. Если HUD ещё не отдаёт
## её (старый _draw_path рисует только sim.path) — считаем легаси-вид и падаем.
func _hud_layout(hud, s) -> Dictionary:
	if hud != null and hud.has_method("_road_layout"):
		return hud._road_layout()
	ok(false, "HUD не отдаёт геометрию дороги (нет _road_layout): дорога строится только по sim.path")
	return RoadLayout.build([s.path])


func _route_list(s) -> Array:
	var routes: Array = []
	if not (s.path as Array).is_empty():
		routes.append(s.path)
	if Maps.is_fork(String(s.map_id)):
		var m: Dictionary = Maps.resolve(String(s.map_id))
		for arm in range((m.get("branches", []) as Array).size()):
			var r: Array = Maps.route_for(m, arm)
			var dup := false
			for known in routes:
				if known == r:
					dup = true
			if not dup:
				routes.append(r)
	return routes


## Множество рёбер, которые действительно есть в данных маршрутов.
func _route_edge_set(routes: Array) -> Dictionary:
	var out: Dictionary = {}
	for route in routes:
		var r: Array = route
		for i in range(1, r.size()):
			var a: Vector2i = r[i - 1]
			var b: Vector2i = r[i]
			var first: Vector2i = a if (a.x < b.x or (a.x == b.x and a.y < b.y)) else b
			var second: Vector2i = b if first == a else a
			out["%d,%d-%d,%d" % [first.x, first.y, second.x, second.y]] = true
	return out


func _key(a: Vector2i, b: Vector2i) -> String:
	var first: Vector2i = a if (a.x < b.x or (a.x == b.x and a.y < b.y)) else b
	var second: Vector2i = b if first == a else a
	return "%d,%d-%d,%d" % [first.x, first.y, second.x, second.y]


func _run() -> void:
	test_every_map_is_covered_by_the_drawn_road()
	test_one_tile_per_cell()
	test_turns_and_t_junctions()
	test_no_false_connections()
	test_enemy_is_drawn_on_its_own_arm()
	test_live_fork_wave()
	for p in _tmp_paths:
		DirAccess.remove_absolute(p)
	print("battle_routes_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


# ------------------------------------------------------------------ покрытие
## Дорога нарисована там, где Sim действительно запрещает строить: набор
## нарисованных клеток равен Sim.route_cells() на КАЖДОЙ карте каталога.
func test_every_map_is_covered_by_the_drawn_road() -> void:
	for id in Maps.ids():
		var s = _mk_sim(String(id))
		var hud := _mk_hud(s)
		var layout: Dictionary = _hud_layout(hud, s)
		var tiles: Array = RoadLayout.tiles(layout)
		var drawn: Dictionary = {}
		for t in tiles:
			drawn[t["cell"]] = true
		var road: Dictionary = s.route_cells()
		var missing: Array = []
		for c in road.keys():
			if not drawn.has(c):
				missing.append(c)
		var extra: Array = []
		for c in drawn.keys():
			if not road.has(c):
				extra.append(c)
		ok(drawn.size() == road.size(),
			"%s: нарисовано клеток %d, проходимых %d (нет: %s, лишние: %s)" % [
				String(id), drawn.size(), road.size(), str(missing), str(extra)])
		ok(missing.is_empty(), "%s: каждая проходимая клетка нарисована (нет: %s)" % [String(id), str(missing)])
		ok(extra.is_empty(), "%s: лишних (непроходимых) клеток дороги нет (%s)" % [String(id), str(extra)])
		ok((layout.get("gaps", []) as Array).is_empty(),
			"%s: в данных маршрутов нет разрывов (%s)" % [String(id), str(layout.get("gaps", []))])
		hud.queue_free()


## Один проход на клетку: общий вход и общее дерево не дублируются вторым рукавом.
func test_one_tile_per_cell() -> void:
	for id in Maps.ids():
		var s = _mk_sim(String(id))
		var hud := _mk_hud(s)
		var layout: Dictionary = _hud_layout(hud, s)
		var tiles: Array = RoadLayout.tiles(layout)
		var cells: Array = layout.get("cells", [])
		var unique: Dictionary = {}
		for c in cells:
			unique[c] = true
		ok(unique.size() == cells.size(),
			"%s: клетка рисуется один раз (%d уникальных из %d)" % [String(id), unique.size(), cells.size()])
		ok(unique.size() == tiles.size(),
			"%s: тайлов ровно по числу клеток (%d / %d)" % [String(id), tiles.size(), unique.size()])
		hud.queue_free()


# ------------------------------------------------------- повороты и Т-стыки
func test_turns_and_t_junctions() -> void:
	# --- «Разлом»: два Т-стыка, у каждого три луча и отвод в третью сторону.
	var f = _mk_sim(FORK_ID)
	var fhud := _mk_hud(f)
	var flayout: Dictionary = _hud_layout(fhud, f)
	var tiles: Array = RoadLayout.tiles(flayout)
	var kinds: Dictionary = {}
	for t in tiles:
		kinds[t["cell"]] = t
	var t_cells: Array = []
	for c in kinds.keys():
		if String((kinds[c] as Dictionary)["kind"]) == "t_junction":
			t_cells.append(c)
	ok(t_cells.size() == 2, "fork: ровно два Т-стыка (got %d: %s)" % [t_cells.size(), str(t_cells)])
	for c in FORK_T_JUNCTIONS:
		var t: Dictionary = kinds.get(c, {})
		ok(not t.is_empty(), "fork: клетка Т-стыка %s нарисована" % str(c))
		if t.is_empty():
			continue
		ok(String(t["kind"]) == "t_junction", "fork: %s — Т-стык (got %s)" % [str(c), String(t["kind"])])
		ok(int(t["degree"]) == 3, "fork: у Т-стыка %s три луча (got %d)" % [str(c), int(t["degree"])])
		var nb: Array = RoadLayout.neighbors(flayout, c)
		var expect: Array = []
		match c:
			Vector2i(1, 3):
				expect = [Vector2i(0, 3), Vector2i(2, 3), Vector2i(1, 2)]
			Vector2i(7, 3):
				expect = [Vector2i(6, 3), Vector2i(8, 3), Vector2i(7, 2)]
		ok(nb.size() == expect.size(), "fork: у %s три соседа (got %s)" % [str(c), str(nb)])
		for e in expect:
			ok(nb.has(e), "fork: %s соединён с %s" % [str(c), str(e)])
		ok((t["axis"] as Vector2i) == Vector2i(1, 0), "fork: сквозная ось Т %s — горизонтальная" % str(c))
		ok((t["stub"] as Vector2i) == Vector2i(0, -1), "fork: отвод Т %s смотрит вверх" % str(c))
		ok((t["stub"] as Vector2i) != -((t["axis"] as Vector2i)), "fork: отвод не совпадает со сквозной осью")

	# --- Т-стыков нет на картах без развилки; клеток с четырьмя лучами нет нигде.
	for id in Maps.ids():
		var s = _mk_sim(String(id))
		var hud := _mk_hud(s)
		var layout: Dictionary = _hud_layout(hud, s)
		var t_count := 0
		var cross := 0
		var bad: Array = []
		for t in RoadLayout.tiles(layout):
			var k := String(t["kind"])
			if k == "t_junction":
				t_count += 1
			if k == "cross_4":
				cross += 1
			if k == "" or not RoadLayout.KINDS.has(k):
				bad.append([t["cell"], k])
		if String(id) == FORK_ID:
			ok(t_count == 2, "fork: два Т-стыка по всей карте (got %d)" % t_count)
		else:
			ok(t_count == 0, "%s: Т-стыков нет (got %d)" % [String(id), t_count])
		ok(cross == 0, "%s: клеток с четырьмя лучами нет (got %d)" % [String(id), cross])
		ok(bad.is_empty(), "%s: у каждой клетки корректный вид тайла (%s)" % [String(id), str(bad)])
		hud.queue_free()

	# --- Известные повороты/прямые: вид тайла из фактической топологии.
	var s2 = _mk_sim(FORK_ID)
	var h2 := _mk_hud(s2)
	var l2: Dictionary = _hud_layout(h2, s2)
	var k2: Dictionary = {}
	for t in RoadLayout.tiles(l2):
		k2[t["cell"]] = String(t["kind"])
	var expect_fork := {
		Vector2i(0, 3): "horizontal",
		Vector2i(2, 3): "horizontal",
		Vector2i(14, 3): "horizontal",
		Vector2i(1, 2): "vertical",
		Vector2i(1, 1): "turn_SE",
		Vector2i(7, 1): "turn_SW",
		Vector2i(4, 1): "horizontal",
	}
	for c in expect_fork.keys():
		ok(String(k2.get(c, "")) == String(expect_fork[c]),
			"fork: тайл %s = %s (got %s)" % [str(c), String(expect_fork[c]), String(k2.get(c, ""))])
	h2.queue_free()

	var s3 = _mk_sim(BEND_ID)
	var h3 := _mk_hud(s3)
	var l3: Dictionary = _hud_layout(h3, s3)
	var k3: Dictionary = {}
	for t in RoadLayout.tiles(l3):
		k3[t["cell"]] = String(t["kind"])
	var expect_bend := {
		Vector2i(0, 1): "horizontal",
		Vector2i(6, 1): "turn_SW",
		Vector2i(6, 3): "vertical",
		Vector2i(6, 5): "turn_NE",
		Vector2i(7, 5): "horizontal",
		Vector2i(8, 5): "turn_NW",
		Vector2i(14, 6): "turn_NW",
		Vector2i(0, 6): "horizontal",
	}
	for c in expect_bend.keys():
		ok(String(k3.get(c, "")) == String(expect_bend[c]),
			"root_bend: тайл %s = %s (got %s)" % [str(c), String(expect_bend[c]), String(k3.get(c, ""))])
	h3.queue_free()


# ---------------------------------------------------- никаких ложных связей
func test_no_false_connections() -> void:
	for id in Maps.ids():
		var s = _mk_sim(String(id))
		var hud := _mk_hud(s)
		var layout: Dictionary = _hud_layout(hud, s)
		var real: Dictionary = _route_edge_set(_route_list(s))
		var drawn: Dictionary = layout.get("edges", {})
		var false_edges: Array = []
		for e in drawn.keys():
			if not real.has(e):
				false_edges.append(e)
		ok(false_edges.is_empty(),
			"%s: все нарисованные отрезки есть в реальных маршрутах (ложные: %s)" % [String(id), str(false_edges)])
		for c in (layout.get("cells", []) as Array):
			var nb: Array = RoadLayout.neighbors(layout, c)
			for n in nb:
				ok(drawn.has(_key(c as Vector2i, n as Vector2i)),
					"%s: связь %s-%s входит в набор отрезков" % [String(id), str(c), str(n)])
		if String(id) == BEND_ID:
			for pair in BEND_FALSE_EDGES:
				ok(not drawn.has(_key(pair[0], pair[1])),
					"root_bend: ложного соединения %s-%s нет (полосы параллельны, но не связаны)" % [str(pair[0]), str(pair[1])])
		hud.queue_free()


# ------------------------------------------------- враг рисуется на своём рукаве
func test_enemy_is_drawn_on_its_own_arm() -> void:
	var s = _mk_sim(FORK_ID)
	var hud := _mk_hud(s)
	ok(hud.has_method("_enemy_draw_pos"), "HUD отдаёт позицию отрисовки врага (_enemy_draw_pos)")
	ok(s.start_wave(), "fork: волна стартует для проверки рукава (%s)" % str(s.last_error))
	# Настоящий враг обходного рукава (маршрут врага задаёт Sim по его функции).
	var long_e: Dictionary = {}
	for i in range(400):
		s.step(STEP)
		for e in s.enemies:
			# Берём врага уже ПОСЛЕ расхождения рукавов: на общем входе оба
			# маршрута совпадают, и проверка «не по основному пути» бессмысленна.
			if int(e.get("arm", 0)) == 1 and float(e.get("hp", 0.0)) > 0.0 \
					and float(e.get("progress", 0.0)) > 2.0:
				long_e = e
				break
		if not long_e.is_empty():
			break
	ok(not long_e.is_empty(), "fork: в бою есть враг обходного рукава")
	if long_e.is_empty():
		hud.queue_free()
		return
	var arm1: Array = s.route_of(long_e)
	ok(arm1 != s.path, "fork: маршрут врага рукава 1 отличается от основного пути")
	var true_cell := _cell_of(s.enemy_position(long_e))
	ok(arm1.has(true_cell), "враг рукава 1 действительно на клетке своего рукава (got %s)" % str(true_cell))
	var drawn: Vector2 = s.enemy_pos(float(long_e.get("progress", 0.0)))
	if hud.has_method("_enemy_draw_pos"):
		drawn = hud._enemy_draw_pos(long_e)
	var cell := _cell_of(drawn)
	ok(cell == true_cell, "враг рукава 1 нарисован на своей клетке (true %s, drawn %s)" % [str(true_cell), str(cell)])
	ok(s.route_cells().has(cell), "клетка отрисовки рукава 1 — проходимая клетка карты (got %s)" % str(cell))
	ok(cell != _cell_of(s.enemy_pos(float(long_e.get("progress", 0.0)))),
		"враг рукава 1 НЕ рисуется по основному пути (main path cell %s, drawn %s)" % [
			str(_cell_of(s.enemy_pos(float(long_e.get("progress", 0.0))))), str(cell)])
	ok(drawn.is_equal_approx(s.enemy_position(long_e)),
		"позиция отрисовки совпадает с Sim.enemy_position (%s vs %s)" % [str(drawn), str(s.enemy_position(long_e))])
	hud.queue_free()


## Живой бой: обычные враги чередуют рукава, оба рисуются на своих клетках.
func test_live_fork_wave() -> void:
	var s = _mk_sim(FORK_ID)
	var hud := _mk_hud(s)
	ok(s.start_wave(), "fork: волна стартует (%s)" % str(s.last_error))
	var arms_seen: Dictionary = {}
	var sample: Dictionary = {}
	for i in range(600):
		s.step(STEP)
		arms_seen.clear()
		for e in s.enemies:
			if float(e.get("hp", 0.0)) <= 0.0 and float(e.get("progress", 0.0)) <= 0.0:
				continue
			var route: Array = s.route_of(e)
			var is_long: bool = route != s.path
			arms_seen[1 if is_long else 0] = true
			if is_long and sample.is_empty():
				sample = e.duplicate()
		if arms_seen.size() >= 2:
			break
	ok(arms_seen.has(0) and arms_seen.has(1), "fork: в бою одновременно враги двух рукавов")
	if sample.is_empty():
		sample = s.enemies[0].duplicate() if not s.enemies.is_empty() else {}
	if sample.is_empty():
		return
	var src := _cell_of(s.enemy_position(sample))
	var drawn := src
	if hud.has_method("_enemy_draw_pos"):
		drawn = _cell_of(hud._enemy_draw_pos(sample))
	ok(drawn == src, "fork: живой враг нарисован на своей клетке (true %s, drawn %s)" % [str(src), str(drawn)])
	ok(s.route_cells().has(drawn), "fork: нарисованная клетка живого врага принадлежит дорогам карты (%s)" % str(drawn))
	hud.queue_free()
