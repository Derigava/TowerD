extends SceneTree
## S4 · «Разлом» (fork): дорога «одна клетка за шаг» в ДАННЫХ, а не в превью.
##
## Контракт, который фиксируем (до правки геометрии он красный):
##   * `Maps.route_for()` для КАЖДОГО рукава КАЖДОЙ карты каталога — это
##     непрерывная прогулка по сетке 15×7: шаг Манхэттена ровно 1, все клетки в
##     сетке, без повторов. Никаких исключений и «легаси-разрывов»: разрешённых
##     разрывов НЕТ ни на одной карте, поэтому любой разрыв (в том числе на
##     исторической `labyrinth`) валит тест.
##   * у fork-карты один вход и один выход: оба рукава стартуют в одной клетке и
##     сходятся в одной, конец совпадает с концом общего хвоста;
##   * Sim не разрешает постройку ни на одном рукаве, ни на общем хвосте, и
##     по-прежнему разрешает постройку на свободных клетках;
##   * сохранение легальных башен переживает checkpoint() → JSON → restore();
##   * сейв с башней НА ДОРОГЕ (в том числе на клетке, которая стала дорогой
##     после этой правки) отвергается атомарно: ни удаления, ни переноса башни,
##     ни любой другой мутации Sim.
##
## Запуск из корня проекта:
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/fork_continuity_test.gd

const Sim := preload("res://scripts/sim.gd")
const Maps := preload("res://scripts/m2/maps.gd")

const FORK_ID: String = "fork"
## Свободные соседние клетки на fork-карте: носитель и модификатор для сейва.
const TOWER_HOST: Vector2i = Vector2i(4, 2)
const TOWER_MOD: Vector2i = Vector2i(5, 2)

var _pass: int = 0
var _fail: int = 0


func _initialize() -> void:
	call_deferred("_run")


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func _run() -> void:
	var fork_map: Dictionary = Maps.find(FORK_ID)
	var a0: Array = Maps.route_for(fork_map, 0)
	var a1: Array = Maps.route_for(fork_map, 1)
	print("fork facts: arm0=%d arm1=%d merge=%d route0=%d route1=%d road_cells=%d free=%d" % [
		(Maps.routes(FORK_ID)[0] as Array).size(), (Maps.routes(FORK_ID)[1] as Array).size(),
		(fork_map.get("merge", []) as Array).size(), a0.size(), a1.size(),
		_road_cells(FORK_ID).size(), Sim.WIDTH * Sim.HEIGHT - _road_cells(FORK_ID).size()])
	test_every_route_is_continuous()
	test_fork_has_one_entrance_one_exit()
	test_sim_blocks_the_whole_road()
	test_sim_allows_free_cells()
	test_legal_save_roundtrip()
	test_road_tower_save_is_rejected_atomically()
	print("fork_continuity_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


# ---------------------------------------------------------------- helpers
## Клетки всех маршрутов карты (рукава + общий хвост, как их видит Sim).
func _road_cells(id: String) -> Dictionary:
	var out: Dictionary = {}
	var m: Dictionary = Maps.find(id)
	for arm in range(Maps.routes(id).size()):
		for c in Maps.route_for(m, arm):
			out[c] = true
	return out


## Проверяет одну дорогу. Любой шаг != 1 — разрыв, и он ВАЛИТ контракт: список
## разрывов обязан быть пустым на каждой карте без исключений.
func _scan_route(route: Array, id: String, arm: int, hops_out: Array) -> void:
	var tag: String = "%s/рукав %d" % [id, arm]
	ok(route.size() >= 2, "%s: в маршруте минимум 2 клетки (%d)" % [tag, route.size()])
	var seen: Dictionary = {}
	for i in range(route.size()):
		if not (route[i] is Vector2i):
			ok(false, "%s: клетка %d не Vector2i" % [tag, i])
			return
		var v: Vector2i = route[i]
		ok(v.x >= 0 and v.y >= 0 and v.x < Sim.WIDTH and v.y < Sim.HEIGHT,
			"%s: клетка %d в сетке %dx%d (%s)" % [tag, i, Sim.WIDTH, Sim.HEIGHT, str(v)])
		ok(not seen.has(v), "%s: клетка %s не повторяется (индекс %d)" % [tag, str(v), i])
		seen[v] = true
		if i == 0:
			continue
		var p: Vector2i = route[i - 1]
		var step: int = absi(v.x - p.x) + absi(v.y - p.y)
		if step != 1:
			hops_out.append("(%d,%d)->(%d,%d)" % [p.x, p.y, v.x, v.y])
		ok(step == 1, "%s: переход %d -> %s непрерывен, шаг Манхэттена 1 (got %d)"
			% [tag, i - 1, str(v), step])


## Снимок состояния Sim одной строкой: отказ restore() не должен менять НИЧЕГО.
func _fingerprint(s) -> String:
	var cells: Array = []
	for c in s.towers:
		cells.append("%d,%d=%s" % [c.x, c.y, String(s.towers[c]["id"])])
	cells.sort()
	var route: Array = []
	for c in s.path:
		route.append("%d,%d" % [c.x, c.y])
	return "map=%s|wave=%d|material=%d|integrity=%d|revision=%d|phase=%s|towers=%s|path=%s" % [
		s.map_id, s.wave, s.material, s.integrity, s.revision, s.phase,
		",".join(cells), ",".join(route)]


# ---------------------------------------------------------------- geometry
func test_every_route_is_continuous() -> void:
	for id in Maps.ids():
		var map_id: String = String(id)
		var m: Dictionary = Maps.find(map_id)
		var arms: Array = Maps.routes(map_id)
		ok(not arms.is_empty(), "%s: в каталоге есть хотя бы один маршрут" % map_id)
		var hops: Array = []
		for arm in range(arms.size()):
			_scan_route(Maps.route_for(m, arm), map_id, arm, hops)
		hops.sort()
		ok(hops.is_empty(), "%s: дорога непрерывна, разрывов нет (найдено %s)" % [map_id, str(hops)])


func test_fork_has_one_entrance_one_exit() -> void:
	var m: Dictionary = Maps.find(FORK_ID)
	ok(not m.is_empty(), "fork: карта найдена в каталоге")
	var arms: Array = Maps.routes(FORK_ID)
	ok(arms.size() == 2, "fork: ровно два рукава (%d)" % arms.size())
	var a0: Array = Maps.route_for(m, 0)
	var a1: Array = Maps.route_for(m, 1)
	ok(a0.size() >= 2 and a1.size() >= 2, "fork: оба маршрута непустые")
	if a0.size() < 2 or a1.size() < 2:
		return
	ok(a0[0] == a1[0], "fork: оба рукава выходят из одного входа (%s / %s)" % [str(a0[0]), str(a1[0])])
	ok(a0[a0.size() - 1] == a1[a1.size() - 1],
		"fork: оба рукава сходятся в одном выходе (%s / %s)" % [str(a0[a0.size() - 1]), str(a1[a1.size() - 1])])
	var merge: Array = m.get("merge", [])
	ok(not merge.is_empty() and a0[a0.size() - 1] == merge[merge.size() - 1],
		"fork: выход совпадает с концом общего хвоста")
	ok(a0[0] == (m.get("branches", []) as Array)[0][0], "fork: вход = первая клетка каталога")
	ok(a0 != a1, "fork: рукава — разные маршруты, а не копия одного")
	# Хвост проходится ровно один раз: ни одна клетка не встречается в маршруте дважды.
	var tail_seen: Dictionary = {}
	for i in range(1, a0.size()):
		tail_seen[a0[i]] = true
	ok(tail_seen.size() == a0.size() - 1, "fork: общий хвост не пересекается сам с собой")


# ---------------------------------------------------------------- build rules
func test_sim_blocks_the_whole_road() -> void:
	var s := Sim.new()
	ok(s.new_game(FORK_ID), "Sim: fork-карта запускается: %s" % s.last_error)
	ok(s.path.size() == Maps.route_for(Maps.find(FORK_ID), 0).size(),
		"Sim: path = маршрут рукава 0 (%d / %d)" % [s.path.size(), Maps.route_for(Maps.find(FORK_ID), 0).size()])
	var road: Dictionary = _road_cells(FORK_ID)
	var open_cells: Array = []
	for c in road:
		if s.buildable(c) or s.build_error(c, "turret") == "":
			open_cells.append(str(c))
	ok(open_cells.is_empty(),
		"Sim: ни на одном рукаве и ни на общем хвосте строить нельзя (доступны: %s)" % str(open_cells))
	ok(not s.build(road.keys()[0], "turret"), "Sim: build() на дороге отвергнут")
	ok(s.last_error != "", "Sim: build() на дороге объясняет отказ (%s)" % s.last_error)


func test_sim_allows_free_cells() -> void:
	var s := Sim.new()
	ok(s.new_game(FORK_ID), "Sim: fork-карта запускается")
	var road: Dictionary = _road_cells(FORK_ID)
	var free_total: int = 0
	var blocked: Array = []
	for y in range(Sim.HEIGHT):
		for x in range(Sim.WIDTH):
			var c := Vector2i(x, y)
			if road.has(c):
				continue
			free_total += 1
			if not s.buildable(c):
				blocked.append(str(c))
	ok(free_total > 20, "fork: свободных клеток достаточно для обороны (%d)" % free_total)
	ok(blocked.is_empty(), "fork: все свободные клетки доступны (%s)" % str(blocked))
	ok(s.build(TOWER_HOST, "turret"), "fork: башня на свободной клетке строится: %s" % s.last_error)


# ---------------------------------------------------------------- save / restore
func test_legal_save_roundtrip() -> void:
	var s := Sim.new()
	ok(s.new_game(FORK_ID), "сейв: fork-карта запускается")
	ok(s.build(TOWER_HOST, "turret"), "сейв: носитель построен: %s" % s.last_error)
	ok(s.build(TOWER_MOD, "poison"), "сейв: модификатор построен: %s" % s.last_error)
	s.attach(TOWER_MOD, TOWER_HOST)
	var data: Dictionary = s.checkpoint()
	ok(not data.is_empty() and String(data.get("map", "")) == FORK_ID, "сейв: checkpoint знает карту")
	var parsed = JSON.parse_string(JSON.stringify(data))
	ok(parsed is Dictionary, "сейв: JSON разбирается")
	var r := Sim.new()
	ok(r.restore(parsed), "сейв: restore принят: %s" % r.last_error)
	ok(r.map_id == FORK_ID, "сейв: карта восстановлена (%s)" % r.map_id)
	ok(r.path.size() == s.path.size() and r.path[0] == s.path[0]
		and r.path[r.path.size() - 1] == s.path[s.path.size() - 1], "сейв: маршрут восстановлен")
	ok(r.towers.size() == s.towers.size(), "сейв: обе постройки на месте (%d / %d)" % [r.towers.size(), s.towers.size()])
	for c in s.towers:
		ok(r.towers.has(c) and String(r.towers[c]["id"]) == String(s.towers[c]["id"]),
			"сейв: башня на %s восстановлена" % str(c))
		ok(r.towers.has(c) and (r.towers[c]["host"] as Vector2i) == (s.towers[c]["host"] as Vector2i)
			and (r.towers[c]["mods"] as Array).size() == (s.towers[c]["mods"] as Array).size(),
			"сейв: связи башни на %s восстановлены" % str(c))
	ok(r.material == s.material and r.wave == s.wave, "сейв: материал и волна как были")


func test_road_tower_save_is_rejected_atomically() -> void:
	var s := Sim.new()
	ok(s.new_game(FORK_ID), "ошибочный сейв: fork-карта запускается")
	ok(s.build(TOWER_HOST, "turret"), "ошибочный сейв: легальная башня для базы состояния: %s" % s.last_error)
	var fp: String = _fingerprint(s)
	# Клетки дороги: короткий рукав, обходной рукав, общий хвост и ДВЕ клетки, которые
	# стали дорогой после выпрямления обходного рукава — именно такой «старый сейв»
	# мог держать башню на месте будущей дороги.
	var bad_cells: Array = [
		Vector2i(3, 3),    # короткий рукав (рукав 0)
		Vector2i(4, 1),    # обходной рукав (рукав 1)
		Vector2i(10, 3),   # общий хвост
		Vector2i(1, 2),    # новое колено обходного рукава
		Vector2i(7, 2),    # второе новое колено обходного рукава
	]
	for cell in bad_cells:
		var data: Dictionary = s.checkpoint().duplicate(true)
		(data["towers"] as Array).append({"x": cell.x, "y": cell.y, "id": "turret", "level": 1})
		var accepted: bool = s.restore(data)
		ok(not accepted, "ошибочный сейв: башня на дороге %s не принята" % str(cell))
		ok(String(s.last_error) == "Повреждённое сохранение",
			"ошибочный сейв %s: причина отказа (%s)" % [str(cell), s.last_error])
		ok(_fingerprint(s) == fp,
			"ошибочный сейв %s: состояние Sim не изменилось (башня не удалена и не перенесена)" % str(cell))
		ok(s.towers.has(TOWER_HOST) and String(s.towers[TOWER_HOST]["id"]) == "turret",
			"ошибочный сейв %s: прежняя башня на месте" % str(cell))
