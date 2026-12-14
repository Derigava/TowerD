extends SceneTree
## S4 · restore() должен валидировать порталы против КАРТЫ СОХРАНЕНИЯ, а не
## против маршрута текущего Sim (обычно origin).
##
## Сценарий бага: на root_bend строят портал в (3,0) (легален для этой карты,
## entry=6/exit=0), сейвят. Наивный restore() проверяет портал по path origin,
## где (3,0) далеко от маршрута, и отклоняет валидный сейв.
##
## Проверяется:
##   * сейв root_bend с порталом восстанавливается и портал сохраняется с теми
##     же анкерами entry=6/exit=0 (и маршрут/карта — root_bend);
##   * сейв origin с порталом по-прежнему восстанавливается;
##   * нелегальный портал в сейве всё ещё отклоняется (на своей карте);
##   * портал, легальный на origin, но нелегальный на root_bend, в сейве
##     root_bend отклоняется — то есть проверка идёт против сохраняемой карты,
##     а не «порты на origin всегда разрешены».
##
## Запуск из корня проекта:
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/portal_restore_test.gd

const Sim := preload("res://scripts/sim.gd")
const Maps := preload("res://scripts/m2/maps.gd")

## Прямой участок root_bend: (3,0) стоит у path[3], centre=3, distance=3.
const ROOT_PORTAL: Vector2i = Vector2i(3, 0)
const ROOT_ENTRY: int = 6
const ROOT_EXIT: int = 0
## Портал на origin над прямым участком (7,3): centre=7 -> entry=10/exit=4.
const ORIGIN_PORTAL: Vector2i = Vector2i(7, 2)
const ORIGIN_ENTRY: int = 10
const ORIGIN_EXIT: int = 4
## Портал в (10,3) слишком далеко от любого участка дороги на root_bend.
const ILLEGAL_ON_ROOT: Vector2i = Vector2i(10, 3)
const DT: float = 1.0 / 60.0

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
	test_restore_portal_on_non_origin_map()
	test_restore_portal_on_origin_map()
	test_restore_portal_every_map()
	test_restore_rejects_illegal_portal_on_its_map()
	test_restore_rejects_portal_legal_only_on_origin()
	print("portal_restore_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


## JSON round-trip, как в реальном сейве.
func _save_json(s: Sim) -> Dictionary:
	var data: Dictionary = s.checkpoint()
	var parsed = JSON.parse_string(JSON.stringify(data))
	ok(parsed is Dictionary, "сейв сериализуется в JSON")
	return parsed as Dictionary


## Собирает save и возвращает его после правки координат портала.
func _save_with_portal_moved(s: Sim, cell: Vector2i) -> Dictionary:
	var data: Dictionary = _save_json(s)
	var moved: bool = false
	for rec in data["towers"]:
		if rec["id"] == "portal":
			rec["x"] = cell.x
			rec["y"] = cell.y
			moved = true
	ok(moved, "в сейве есть портал")
	return data


# ---------------------------------------------------------------- main bug
func test_restore_portal_on_non_origin_map() -> void:
	var s := Sim.new()
	ok(s.new_game("root_bend"), "root_bend запускается")
	ok(s.build(ROOT_PORTAL, "portal"), "портал строится на root_bend: %s" % s.last_error)
	var ep: Dictionary = s.portal_endpoints(ROOT_PORTAL)
	ok(String(ep["error"]) == "" and int(ep["entry"]) == ROOT_ENTRY and int(ep["exit"]) == ROOT_EXIT,
		"портал на root_bend: entry=%d exit=%d" % [int(ep["entry"]), int(ep["exit"])])

	var r := Sim.new()
	ok(r.restore(_save_json(s)), "валидный сейв root_bend с порталом восстанавливается: %s" % r.last_error)
	ok(r.map_id == "root_bend", "восстановлена карта root_bend (got %s)" % r.map_id)
	ok(r.path.size() == s.path.size() and r.path == s.path, "восстановлен маршрут root_bend")
	ok(r.towers.has(ROOT_PORTAL) and String(r.towers[ROOT_PORTAL]["id"]) == "portal",
		"портал на месте после restore")
	ep = r.portal_endpoints(ROOT_PORTAL)
	ok(String(ep["error"]) == "" and int(ep["entry"]) == ROOT_ENTRY and int(ep["exit"]) == ROOT_EXIT,
		"портал после restore даёт прежние анкеры entry=%d/exit=%d (got %s)"
		% [ROOT_ENTRY, ROOT_EXIT, str(ep)])
	ok(not r.buildable(ROOT_PORTAL), "портал занял клетку после restore")

	# Портал после restore не просто лежит в save, а работает: волна и перенос.
	ok(r.start_wave(), "restore: волна запускается для проверки портала: %s" % r.last_error)
	var ticks: int = 0
	var transferred: bool = false
	while ticks < 900 and not transferred and r.phase == "active":
		r.step(DT)
		ticks += 1
		for e in r.enemies:
			if bool(e.get("portal_used", false)):
				transferred = true
				break
	ok(transferred, "restore: портал переносит врага (за %d шагов)" % ticks)


# ---------------------------------------------------------------- origin still ok
func test_restore_portal_on_origin_map() -> void:
	var s := Sim.new()
	ok(s.new_game("origin"), "origin запускается")
	ok(s.build(ORIGIN_PORTAL, "portal"), "портал строится на origin: %s" % s.last_error)
	var ep: Dictionary = s.portal_endpoints(ORIGIN_PORTAL)
	ok(String(ep["error"]) == "" and int(ep["entry"]) == ORIGIN_ENTRY and int(ep["exit"]) == ORIGIN_EXIT,
		"портал на origin: entry=%d exit=%d" % [int(ep["entry"]), int(ep["exit"])])

	var r := Sim.new()
	ok(r.restore(_save_json(s)), "сейв origin с порталом по-прежнему восстанавливается: %s" % r.last_error)
	ok(r.map_id == "origin", "восстановлена карта origin")
	ok(r.path.size() == s.path.size() and r.path == s.path, "восстановлен маршрут origin")
	ok(r.towers.has(ORIGIN_PORTAL) and String(r.towers[ORIGIN_PORTAL]["id"]) == "portal",
		"портал на origin на месте после restore")
	ep = r.portal_endpoints(ORIGIN_PORTAL)
	ok(String(ep["error"]) == "" and int(ep["entry"]) == ORIGIN_ENTRY and int(ep["exit"]) == ORIGIN_EXIT,
		"портал origin после restore: entry=%d exit=%d" % [int(ep["entry"]), int(ep["exit"])])


# ---------------------------------------------------------------- every map
## Порт-регрессия на всех картах: сейв с порталом, снятый на любой карте, должен
## восстанавливаться в свежий Sim (по умолчанию origin). Это ровно баг S4 в
## обобщённом виде — проверка идёт против маршрута сохраняемой карты.
func test_restore_portal_every_map() -> void:
	var tested: Array = []
	var skipped: Array = []
	for map_id in Maps.ids():
		var id: String = String(map_id)
		var s := Sim.new()
		ok(s.new_game(id), "%s: карта запускается" % id)
		var cell := Vector2i(-1, -1)
		for y in range(7):
			for x in range(15):
				if s.build_error(Vector2i(x, y), "portal") == "":
					cell = Vector2i(x, y)
					break
			if cell.x >= 0:
				break
		if cell.x < 0:
			skipped.append(id)
			continue
		tested.append(id)
		ok(s.build(cell, "portal"), "%s: портал строится (%s): %s" % [id, str(cell), s.last_error])
		var before: Dictionary = s.portal_endpoints(cell)
		var r := Sim.new()
		ok(r.restore(_save_json(s)), "%s: сейв с порталом восстанавливается: %s" % [id, r.last_error])
		ok(r.map_id == id, "%s: восстановлена карта %s (got %s)" % [id, id, r.map_id])
		var after: Dictionary = r.portal_endpoints(cell)
		ok(String(after["error"]) == "" and int(after["entry"]) == int(before["entry"]) and int(after["exit"]) == int(before["exit"]),
			"%s: анкеры портала после restore совпадают (%s -> %s)"
			% [id, str(before), str(after)])
	ok(tested.has("root_bend") and tested.has("origin"), "покрыты root_bend и origin")
	ok(skipped.is_empty(), "портал доступен на всех картах (%s)" % str(tested))
	if skipped.size() > 0:
		print("note: портал не легален на %s" % ", ".join(skipped))


# ---------------------------------------------------------------- illegal stays illegal
func test_restore_rejects_illegal_portal_on_its_map() -> void:
	var s := Sim.new()
	ok(s.new_game("root_bend"), "root_bend запускается")
	ok(s.build(ROOT_PORTAL, "portal"), "портал строится (затравка)")
	var data := _save_with_portal_moved(s, ILLEGAL_ON_ROOT)
	var r := Sim.new()
	ok(not r.restore(data), "нелегальный для root_bend портал в сейве отклоняется")
	ok(r.last_error == "Повреждённое сохранение", "ошибка — Повреждённое сохранение (got %s)" % r.last_error)
	# Отказ не должен оставлять полувосстановленное состояние.
	ok(r.map_id == "origin" and r.towers.is_empty(), "после отказа sim не изменён (map=%s, towers=%d)"
		% [r.map_id, r.towers.size()])


func test_restore_rejects_portal_legal_only_on_origin() -> void:
	# (3,4) легален на origin, но слишком далеко от дороги на root_bend.
	var s := Sim.new()
	ok(s.new_game("origin"), "origin запускается")
	ok(s.build(Vector2i(3,4), "portal"), "портал строится на origin: %s" % s.last_error)
	var data := _save_json(s)
	data["map"] = "root_bend"
	var r := Sim.new()
	ok(not r.restore(data), "портал, нелегальный на root_bend, отклоняется даже в сейве origin")
	ok(r.last_error == "Повреждённое сохранение", "ошибка — Повреждённое сохранение (got %s)" % r.last_error)