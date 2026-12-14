extends SceneTree
## S4 · «Корневая заводь» (root_bend) — проверка новой карты через РЕАЛЬНУЮ Sim.
##
## Проверяется только публичный контракт:
##   * каталог maps.gd: id, имя, linear, нейтральный tuning, карта стоит последней,
##     прежние id/геометрия/баланс старых карт не изменились (у `labyrinth`
##     восстановлены пропущенные клетки (9,2) и (1,4), остальное — как было);
##   * маршрут: все клетки в сетке 15×7, без повторов, шаг ровно 1 клетка НА ВСЕХ
##     старых картах тоже (никаких легаси-разрывов), один вход и один выход;
##   * новая геометрия root_bend: ВЕРТИКАЛЬНАЯ шпилька (спуск по x=6, разворот под
##     островком в (7,5), подъём по x=8), островок — столбец (7,1)…(7,4) между
##     полосами, длинный горизонтальный выход по y=6 (15 клеток) под портал;
##   * места: клетки маршрута строить нельзя, островок и свободное поле — можно,
##     вне сетки — нельзя;
##   * пара соседних башен на островке: КАЖДАЯ из двух башен по отдельности
##     реально бьёт по ОБЕИМ полосам шпильки (двойной охват, по падению hp врага);
##   * портал: preview/постройка на длинном нижнем выходе, endpoints, фактический
##     перенос врага назад по маршруту в живой волне;
##   * первая волна проходится без читов (только build() + step());
##   * checkpoint() → JSON → restore() восстанавливает карту, башни, связь и портал.
##
## Запуск из корня проекта:
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/root_bend_test.gd

const Sim := preload("res://scripts/sim.gd")
const Maps := preload("res://scripts/m2/maps.gd")

const MAP_ID: String = "root_bend"
const MAP_NAME: String = "Корневая заводь"
const W: int = 15
const H: int = 7
const DT: float = 1.0 / 60.0
## Потолок шагов на одну проверку волны (60 с модельного времени).
const MAX_TICKS: int = 3600

## Пара соседних башен на островке: островок — столбец x=7 между полосами x=6 и x=8.
const PAIR_A: Vector2i = Vector2i(7, 1)
const PAIR_B: Vector2i = Vector2i(7, 2)
## Спуск шпильки (левая полоса) и подъём (правая полоса) — как их видит игрок.
const LANE_DOWN: Array = [
	Vector2i(6, 1), Vector2i(6, 2), Vector2i(6, 3), Vector2i(6, 4), Vector2i(6, 5),
]
const LANE_UP: Array = [
	Vector2i(8, 5), Vector2i(8, 4), Vector2i(8, 3), Vector2i(8, 2), Vector2i(8, 1),
]
const TURN_CELL: Vector2i = Vector2i(7, 5)
## Клетка портала над длинным нижним выходом (y=6): перенос по всей полосе.
const PORTAL_CELL: Vector2i = Vector2i(10, 5)
const PORTAL_ENTRY: int = 34
const PORTAL_EXIT: int = 28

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
	await test_catalog()
	test_old_maps_unchanged()
	test_route_geometry()
	test_legal_places()
	await test_pair_covers_both_lanes()
	await test_portal_transfers_enemy()
	await test_first_wave_without_cheats()
	test_checkpoint_restore()
	print("root_bend_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


# ---------------------------------------------------------------- catalog
func test_catalog() -> void:
	ok(Maps.has(MAP_ID), "каталог знает id %s" % MAP_ID)
	var m: Dictionary = Maps.find(MAP_ID)
	ok(String(m.get("name", "")) == MAP_NAME, "имя карты «%s»" % MAP_NAME)
	ok(String(m.get("kind", "")) == "linear", "карта линейная")
	ok(not m.has("branches") and not m.has("merge"), "у линейной карты нет ветвей/слияния")
	var ids: Array = Maps.ids()
	ok(String(ids[ids.size() - 1]) == MAP_ID, "новая карта добавлена в КОНЕЦ каталога")
	ok(ids.size() == 5, "в каталоге 5 карт (got %d)" % ids.size())
	var t: Dictionary = Maps.tuning(MAP_ID)
	ok(float(t["hp"]) == 1.0 and float(t["speed"]) == 1.0 and float(t["timer"]) == 1.0 and float(t["income"]) == 1.0,
		"нейтральный tuning новой карты (баланс не сдвинут): %s" % str(t))
	var st: Dictionary = Maps.stats(MAP_ID)
	ok(int(st["branches"]) == 1, "stats: одна ветвь")
	ok(int(st["cells"]) >= 30, "stats: длинный маршрут (%d клеток)" % int(st["cells"]))
	ok(int(st["turns"]) >= 4, "stats: маршрут имеет разворот (%d поворотов)" % int(st["turns"]))
	# Точное описание описывает ровно ту геометрию, которую проверяет тест.
	var desc: String = String(m.get("description", ""))
	for piece in ["ВНИЗ", "x=6", "x=8", "(7,5)", "(7,1)…(7,4)", "(7,1)", "(7,2)", "15 клеток"]:
		ok(desc.contains(String(piece)), "описание карты называет «%s» (есть)" % piece)
	var preview: String = String(m.get("preview", ""))
	ok(preview.contains("нижней полосой"), "preview говорит про нижнюю полосу выхода (%s)" % preview)


# ---------------------------------------------------------------- old maps
func test_old_maps_unchanged() -> void:
	ok(Maps.DEFAULT_ID == "origin", "прежний id по умолчанию не изменён")
	var order: Array = ["origin", "serpentine", "fork", "labyrinth"]
	for i in range(order.size()):
		ok(String(Maps.ids()[i]) == String(order[i]), "порядок старых карт: место %d — %s" % [i, order[i]])
	# Прежняя геометрия (точные размеры маршрутов). У labyrinth 33 клетки были
	# результатом двух пропущенных клеток — теперь маршрут непрерывен и их 35.
	var expected_cells: Dictionary = {"origin": 15, "serpentine": 31, "labyrinth": 35}
	for id in expected_cells:
		var route: Array = Maps.routes(id)[0]
		ok(route.size() == int(expected_cells[id]), "старая карта %s: %d клеток (got %d)"
			% [id, int(expected_cells[id]), route.size()])
		# Один шаг Манхэттена требуется на ВСЕХ картах, включая labyrinth: исключений нет.
		var err: String = _route_error(route)
		ok(err == "", "старая карта %s: маршрут корректен и непрерывен (%s)" % [id, err])
	# labyrinth: восстановлены РОВНО пропущенные клетки (9,2) и (1,4), остальные
	# клетки и их порядок — прежние (полная сверка, чтобы не поймать «сдвиг полос»).
	var lab_expected: Array = [
		Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1),
		Vector2i(5, 1), Vector2i(6, 1), Vector2i(7, 1), Vector2i(8, 1), Vector2i(9, 1),
		Vector2i(9, 2), Vector2i(9, 3),
		Vector2i(8, 3), Vector2i(7, 3), Vector2i(6, 3), Vector2i(5, 3), Vector2i(4, 3),
		Vector2i(3, 3), Vector2i(2, 3), Vector2i(1, 3),
		Vector2i(1, 4), Vector2i(1, 5),
		Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5), Vector2i(5, 5), Vector2i(6, 5),
		Vector2i(7, 5), Vector2i(8, 5), Vector2i(9, 5), Vector2i(10, 5), Vector2i(11, 5),
		Vector2i(12, 5), Vector2i(13, 5), Vector2i(14, 5),
	]
	var lab: Array = Maps.routes("labyrinth")[0]
	ok(lab == lab_expected, "labyrinth: восстановлены (9,2) и (1,4), прочая геометрия клетка в клетку прежняя")
	ok(lab.has(Vector2i(9, 2)) and lab.has(Vector2i(1, 4)), "labyrinth: обе недостающие клетки на месте")
	# Легаси-коридор origin: ровно ряд 3 слева направо.
	var origin: Array = Maps.routes("origin")[0]
	var origin_ok: bool = true
	for i in range(origin.size()):
		if (origin[i] as Vector2i) != Vector2i(i, 3):
			origin_ok = false
	ok(origin_ok, "origin остался прямой линией (0..14, y=3)")
	var fork_arms: Array = Maps.routes("fork")
	# S4: геометрия fork выпрямлена (обходной рукав идёт через (1,2) и (7,2), без
	# прыжков через клетку) — рукава стали 8/12 клеток; прежние числа 8/10
	# фиксировали рваную дорогу. Остальные старые карты не менялись.
	ok(fork_arms.size() == 2 and (fork_arms[0] as Array).size() == 8 and (fork_arms[1] as Array).size() == 12,
		"fork: те же два рукава 8/12")
	ok((Maps.resolve("fork").get("merge", []) as Array).size() == 8, "fork: тот же выход из 8 клеток")
	for id in order:
		var s := Sim.new()
		ok(s.new_game(String(id)), "старая карта %s запускается" % id)
		ok(s.path.size() == Maps.route_for(Maps.resolve(String(id)), 0).size(), "старая карта %s: path = маршрут (включая слияние)" % id)
		ok(s.phase == "prep" and s.integrity == Sim.MAX_INTEGRITY, "старая карта %s: чистый старт" % id)


# ---------------------------------------------------------------- geometry
## "" when the route is a legal walk inside the grid with no repeats and every
## move is exactly one orthogonal cell. Strict for ALL maps: no exceptions.
func _route_error(route: Array) -> String:
	if route.size() < 2:
		return "меньше двух клеток"
	var seen: Dictionary = {}
	for i in range(route.size()):
		var c = route[i]
		if not (c is Vector2i):
			return "клетка %d не Vector2i" % i
		var v: Vector2i = c
		if v.x < 0 or v.y < 0 or v.x >= W or v.y >= H:
			return "клетка %d вне сетки %dx%d: %s" % [i, W, H, str(v)]
		if seen.has(v):
			return "повтор клетки %s (индекс %d)" % [str(v), i]
		seen[v] = true
		if i > 0:
			var d: Vector2i = v - (route[i - 1] as Vector2i)
			if absi(d.x) + absi(d.y) != 1:
				return "шаг между %d и %d не равен 1: %s" % [i - 1, i, str(d)]
	return ""


## Индексы клеток маршрута (для проверок «какая полоса»).
func _indices_of(route: Array, cells: Array) -> Array:
	var out: Array = []
	for c in cells:
		out.append(route.find(c))
	return out


## Самая длинная серия подряд идущих клеток с одинаковым шагом — отрезок,
## пригодный под портал (прямой, без поворотов).
func _best_straight_run(route: Array) -> Dictionary:
	var best: int = 1
	var best_start: int = 0
	var run: int = 1
	for i in range(2, route.size()):
		var step: Vector2i = (route[i] as Vector2i) - (route[i - 1] as Vector2i)
		var prev: Vector2i = (route[i - 1] as Vector2i) - (route[i - 2] as Vector2i)
		if step == prev:
			run += 1
		else:
			run = 2
		if run > best:
			best = run
			best_start = i - run + 1
	return {"len": best, "start": best_start}


func test_route_geometry() -> void:
	var m: Dictionary = Maps.find(MAP_ID)
	ok(not m.is_empty(), "карта найдена для проверки маршрута")
	var route: Array = Maps.routes(MAP_ID)[0]
	ok(_route_error(route) == "", "маршрут легален: %s" % _route_error(route))
	var size: int = route.size()
	ok(size == Maps.stats(MAP_ID)["cells"], "stats.cells совпадает с длиной маршрута")
	# Один вход — один выход.
	var first: Vector2i = route[0]
	var last: Vector2i = route[size - 1]
	ok(first == Vector2i(0, 1), "вход в левом верхнем углу верхней полосы: %s" % str(first))
	ok(last == Vector2i(0, 6), "выход в левом нижнем углу длинной нижней полосы: %s" % str(last))
	# Верхний заход в шпильку: первые 7 клеток — прямая верхняя полоса y=1, x=0..6.
	# (Эта же полоса держит анкеры портала (3,0) -> entry=6/exit=0, см. portal_restore_test.)
	var top_ok: bool = true
	for x in range(7):
		if route[x] != Vector2i(x, 1):
			top_ok = false
	ok(top_ok, "верхняя полоса перед шпилькой: (0,1)…(6,1) подряд")
	# ВЕРТИКАЛЬНАЯ шпилька: спуск по x=6 сверху вниз.
	var down_idx: Array = _indices_of(route, LANE_DOWN)
	ok(down_idx == [6, 7, 8, 9, 10], "левая полоса шпильки — спуск x=6, индексы 6..10 (got %s)" % str(down_idx))
	var down_vertical: bool = true
	for i in range(1, LANE_DOWN.size()):
		var a: Vector2i = LANE_DOWN[i - 1]
		var b: Vector2i = LANE_DOWN[i]
		if a.x != b.x or b.y - a.y != 1:
			down_vertical = false
	ok(down_vertical, "спуск идёт строго вниз по одному столбцу (y растёт, x постоянный)")
	ok(route[route.find(TURN_CELL) - 1] == Vector2i(6, 5) and route[route.find(TURN_CELL) + 1] == Vector2i(8, 5),
		"разворот (7,5) соединяет нижние клетки обеих полос — шпилька замкнута снизу")
	# Подъём по x=8 снизу вверх.
	var up_idx: Array = _indices_of(route, LANE_UP)
	ok(up_idx == [12, 13, 14, 15, 16], "правая полоса шпильки — подъём x=8, индексы 12..16 (got %s)" % str(up_idx))
	var up_vertical: bool = true
	for i in range(1, LANE_UP.size()):
		var a: Vector2i = LANE_UP[i - 1]
		var b: Vector2i = LANE_UP[i]
		if a.x != b.x or b.y - a.y != -1:
			up_vertical = false
	ok(up_vertical, "подъём идёт строго вверх по одному столбцу (y убывает, x постоянный)")
	ok(route[route.find(LANE_UP[LANE_UP.size() - 1]) + 1] == Vector2i(9, 1),
		"после подъёма маршрут снова уходит по верхней полосе вправо")
	# Островок: столбец x=7, y=1..4 — зажат между полосами шпильки с двух сторон.
	var island_ok: bool = true
	for y in range(1, 5):
		var c: Vector2i = Vector2i(7, y)
		if route.has(c) or not route.has(c + Vector2i(-1, 0)) or not route.has(c + Vector2i(1, 0)):
			island_ok = false
	ok(island_ok, "островок (7,1)…(7,4) не на маршруте и зажат полосами x=6 и x=8")
	ok(not route.has(PAIR_A) and not route.has(PAIR_B), "клетки пары не лежат на маршруте")
	ok(absi(PAIR_A.x - PAIR_B.x) + absi(PAIR_A.y - PAIR_B.y) == 1,
		"башни пары стоят в соседних клетках: %s / %s" % [str(PAIR_A), str(PAIR_B)])
	# Длинный ГОРИЗОНТАЛЬНЫЙ выход: прямая нижняя полоса y=6 от (14,6) до (0,6).
	var bottom: Array = []
	for c in route:
		if (c as Vector2i).y == 6:
			bottom.append(c)
	ok(bottom.size() == 15, "нижняя полоса выхода — 15 клеток (got %d)" % bottom.size())
	var bottom_straight: bool = true
	for i in range(1, bottom.size()):
		if (bottom[i] as Vector2i) - (bottom[i - 1] as Vector2i) != Vector2i(-1, 0):
			bottom_straight = false
	ok(bottom_straight, "нижняя полоса идёт строго горизонтально и доводит до выхода")
	var need: int = 2 * Sim.PORTAL_DISTANCE + 1
	var best: Dictionary = _best_straight_run(route)
	ok(int(best["len"]) >= need, "самый длинный прямой участок %d клеток >= %d (под портал)" % [int(best["len"]), need])
	ok(int(best["start"]) >= size - 15, "лучший прямой участок — нижняя полоса к выходу (start %d)" % int(best["start"]))
	# Геометрия не дублирует labyrinth: у старой карты нет вертикального участка
	# из 4+ клеток, у новой — две вертикальные полосы по 5 клеток.
	var lab: Array = Maps.routes("labyrinth")[0]
	var lab_longest_vertical: int = _longest_vertical(lab)
	var own_longest_vertical: int = _longest_vertical(route)
	ok(own_longest_vertical >= 5, "новая карта имеет вертикальную полосу из %d клеток" % own_longest_vertical)
	ok(lab_longest_vertical <= 3, "labyrinth длиннее 3 вертикальных клеток подряд не имеет (%d)" % lab_longest_vertical)


## Самая длинная серия вертикальных шагов подряд (длина в клетках).
func _longest_vertical(route: Array) -> int:
	var best: int = 1
	var run: int = 1
	for i in range(1, route.size()):
		var d: Vector2i = (route[i] as Vector2i) - (route[i - 1] as Vector2i)
		if d.x == 0:
			run += 1
		else:
			run = 1
		best = maxi(best, run)
	return best


func test_legal_places() -> void:
	var s := Sim.new()
	ok(s.new_game(MAP_ID), "новая карта запускается через new_game()")
	ok(s.map_id == MAP_ID, "sim.map_id = %s" % s.map_id)
	ok(s.map_name() == MAP_NAME, "sim.map_name() = «%s»" % MAP_NAME)
	ok(s.path.size() == Maps.routes(MAP_ID)[0].size(), "path совпадает с маршрутом каталога")
	ok(s.phase == "prep" and s.integrity == Sim.MAX_INTEGRITY and s.material == Sim.START_MATERIAL,
		"старт в подготовке с полным бюджетом (%d) и целостностью (%d)" % [s.material, s.integrity])
	var route_hit: int = 0
	for c in s.path:
		if s.buildable(c):
			route_hit += 1
	ok(route_hit == 0, "ни одну клетку маршрута строить нельзя")
	ok(not s.buildable(Vector2i(W, 0)) and not s.buildable(Vector2i(-1, 0)) and not s.buildable(Vector2i(0, H)),
		"вне сетки строить нельзя")
	var free_cells: Array = [PAIR_A, PAIR_B, Vector2i(5, 2), Vector2i(9, 2), Vector2i(0, 0)]
	var free_ok: int = 0
	for c in free_cells:
		if s.buildable(c):
			free_ok += 1
	ok(free_ok == free_cells.size(), "островок и свободное поле доступны для строительства (%d/%d)"
		% [free_ok, free_cells.size()])
	ok(s.build(PAIR_A, "tentacles"), "башня на островке строится: %s" % s.last_error)
	ok(s.build(PAIR_B, "tentacles"), "вторая башня пары строится: %s" % s.last_error)
	ok(not s.buildable(PAIR_A), "занятая клетка больше не доступна")
	ok(s.build_error(PAIR_A, "turret") != "", "повторная постройка на занятой клетке отклоняется")


# ---------------------------------------------------------------- island pair
## Двойной охват: КАЖДАЯ башня пары по отдельности наносит урон и на спуске (полоса
## x=6), и на подъёме (полоса x=8) — значит островок простреливает обе полосы
## шпильки, и две башни перекрывают обе полосы дважды.
func test_pair_covers_both_lanes() -> void:
	for cell in [PAIR_A, PAIR_B]:
		var s := Sim.new()
		var tag: String = "полосы %s" % str(cell)
		ok(s.new_game(MAP_ID), "%s: карта запускается" % tag)
		ok(s.build(cell, "tentacles"), "%s: башня на островке построена: %s" % [tag, s.last_error])
		var rng: float = s.tower_range(cell)
		var down_idx: Array = _indices_of(s.path, LANE_DOWN)
		var up_idx: Array = _indices_of(s.path, LANE_UP)
		var down_min: float = 99.0
		var up_min: float = 99.0
		var centre: Vector2 = Vector2(cell) + Vector2(0.5, 0.5)
		for i in range(s.path.size()):
			var v: Vector2i = s.path[i]
			var d: float = (Vector2(v) + Vector2(0.5, 0.5)).distance_to(centre)
			if down_idx.has(i):
				down_min = minf(down_min, d)
			elif up_idx.has(i):
				up_min = minf(up_min, d)
		ok(down_min <= rng, "%s: радиус %0.2f достаёт спуск (%.2f)" % [tag, rng, down_min])
		ok(up_min <= rng, "%s: радиус %0.2f достаёт подъём (%.2f)" % [tag, rng, up_min])
		ok(s.start_wave(), "%s: волна запускается" % tag)
		var down_hits: int = 0
		var up_hits: int = 0
		var last_hp: Dictionary = {}
		var ticks: int = 0
		while ticks < MAX_TICKS and (s.waves_in_flight() or not s.enemies.is_empty()):
			s.step(DT)
			ticks += 1
			for e in s.enemies:
				var eid: int = int(e["id"])
				var hp: float = float(e["hp"])
				if last_hp.has(eid) and hp < float(last_hp[eid]) - 0.001:
					var idx: int = int(floor(float(e["progress"])))
					if down_idx.has(idx):
						down_hits += 1
					elif up_idx.has(idx):
						up_hits += 1
				last_hp[eid] = hp
		ok(down_hits > 0, "%s: урон на спуске шпильки (%d попаданий)" % [tag, down_hits])
		ok(up_hits > 0, "%s: урон на подъёме шпильки (%d попаданий)" % [tag, up_hits])


# ---------------------------------------------------------------- portal
func test_portal_transfers_enemy() -> void:
	var s := Sim.new()
	ok(s.new_game(MAP_ID), "портал: карта запускается")
	var pv: Dictionary = s.portal_preview(PORTAL_CELL)
	ok(String(pv["error"]) == "", "портал: preview без ошибки (%s)" % String(pv["error"]))
	ok(int(pv["entry"]) == PORTAL_ENTRY and int(pv["exit"]) == PORTAL_EXIT,
		"портал на длинном выходе: анкеры entry=%d/exit=%d (got %s)" % [PORTAL_ENTRY, PORTAL_EXIT, str(pv)])
	ok(s.build(PORTAL_CELL, "portal"), "портал строится: %s" % s.last_error)
	var ep: Dictionary = s.portal_endpoints(PORTAL_CELL)
	ok(String(ep["error"]) == "" and int(ep["entry"]) == int(pv["entry"]) and int(ep["exit"]) == int(pv["exit"]),
		"портал: endpoints совпадают с preview")
	ok(s.start_wave(), "портал: волна запускается")
	var transferred: int = 0
	var min_prog_after: float = 99.0
	var ticks: int = 0
	var seen_done: Dictionary = {}
	while ticks < MAX_TICKS and transferred == 0:
		s.step(DT)
		ticks += 1
		for e in s.enemies:
			var eid: int = int(e["id"])
			if bool(e.get("portal_used", false)) and not seen_done.has(eid):
				seen_done[eid] = true
				transferred += 1
				min_prog_after = minf(min_prog_after, float(e["progress"]))
	ok(transferred > 0, "портал: врага реально перенесло назад за %d шагов" % ticks)
	ok(min_prog_after <= float(PORTAL_EXIT) + 0.001, "портал: после переноса прогресс равен выходу (%0.2f <= %0.2f)"
		% [min_prog_after, float(PORTAL_EXIT)])


# ---------------------------------------------------------------- wave 1
## Первая волна без читов: только build() и step(). Никаких прямых записей в поля.
func test_first_wave_without_cheats() -> void:
	var s := Sim.new()
	ok(s.new_game(MAP_ID), "волна 1: карта запускается")
	var plan: Array = [
		[PAIR_A, "tentacles"],
		[PAIR_B, "tentacles"],
		[Vector2i(5, 2), "turret"],
		[Vector2i(9, 2), "turret"],
		[Vector2i(5, 4), "turret"],
	]
	var built: int = 0
	for p in plan:
		if s.build(p[0], p[1]):
			built += 1
	ok(built >= 4, "волна 1: закупка обороны принята (%d из %d)" % [built, plan.size()])
	ok(s.start_wave(), "волна 1: запуск без читов: %s" % s.last_error)
	var ticks: int = 0
	while ticks < MAX_TICKS and (s.waves_in_flight() or not s.enemies.is_empty()):
		s.step(DT)
		ticks += 1
		# Материал от убийств снова вкладывается в оборону (только build()).
		if ticks % 30 == 0:
			for p in plan:
				if s.material >= 40 and s.build_error(p[0], p[1]) == "":
					s.build(p[0], p[1])
	ok(not s.waves_in_flight() and s.enemies.is_empty(), "волна 1: доска очищена за %d шагов" % ticks)
	ok(s.phase != "loss", "волна 1: поражения нет (phase=%s)" % s.phase)
	ok(s.integrity == Sim.MAX_INTEGRITY, "волна 1: ни одного прорыва (%d/%d)" % [s.integrity, Sim.MAX_INTEGRITY])
	ok(s.wave == 2, "волна 1: указатель перешёл на 2 (got %d)" % s.wave)


# ---------------------------------------------------------------- save
func test_checkpoint_restore() -> void:
	var s := Sim.new()
	ok(s.new_game(MAP_ID), "сейв: карта запускается")
	ok(s.build(PAIR_A, "turret"), "сейв: носитель построен: %s" % s.last_error)
	ok(s.build(PAIR_B, "poison"), "сейв: модификатор построен: %s" % s.last_error)
	ok(s.attach(PAIR_B, PAIR_A), "сейв: связь модификатор→носитель принята: %s" % s.last_error)
	var data: Dictionary = s.checkpoint()
	ok(not data.is_empty() and String(data.get("map", "")) == MAP_ID, "сейв: checkpoint содержит карту")
	var json: String = JSON.stringify(data)
	var parsed = JSON.parse_string(json)
	ok(parsed is Dictionary, "сейв: JSON разбирается")
	var r := Sim.new()
	ok(r.restore(parsed as Dictionary), "сейв: restore принят: %s" % r.last_error)
	ok(r.map_id == MAP_ID, "сейв: карта восстановлена (%s)" % r.map_id)
	ok(r.path.size() == s.path.size() and r.path[0] == s.path[0] and r.path[r.path.size() - 1] == s.path[s.path.size() - 1],
		"сейв: маршрут восстановлен")
	ok(r.towers.size() == 2, "сейв: обе постройки на месте (got %d)" % r.towers.size())
	ok(r.towers.has(PAIR_A) and String(r.towers[PAIR_A]["id"]) == "turret", "сейв: носитель на островке")
	ok(r.towers.has(PAIR_B) and String(r.towers[PAIR_B]["id"]) == "poison", "сейв: модификатор на островке")
	var link_ok: bool = r.towers.has(PAIR_A) and r.towers.has(PAIR_B) \
		and (r.towers[PAIR_A]["mods"] as Array).has(PAIR_B) \
		and (r.towers[PAIR_B]["host"] as Vector2i) == PAIR_A
	ok(link_ok, "сейв: связь модификатор→носитель восстановлена")
	ok(not r.buildable(PAIR_A), "сейв: занятая клетка недоступна")
	# Портал после восстановления карты строится на своём прямом участке и даёт
	# те же анкеры: карта и связи пережили JSON, правило портала работает.
	ok(r.build(PORTAL_CELL, "portal"), "сейв: портал строится на восстановленной карте: %s" % r.last_error)
	var ep: Dictionary = r.portal_endpoints(PORTAL_CELL)
	ok(String(ep["error"]) == "" and int(ep["entry"]) == PORTAL_ENTRY and int(ep["exit"]) == PORTAL_EXIT,
		"сейв: портал после восстановления даёт прежние анкеры entry=%d/exit=%d (%s)"
		% [PORTAL_ENTRY, PORTAL_EXIT, str(ep)])
	ok(r.buildable(Vector2i(0, 0)), "сейв: свободная клетка осталась доступной")
