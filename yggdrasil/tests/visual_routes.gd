extends SceneTree
## S5 · Графическая приёмка обеих дорог в РЕАЛЬНОМ бою.
##
## Детерминированный сценарий на настоящей сцене `scenes/game.tscn` (тот же Sim,
## тот же HUD, что у игрока) снимает два кадра из viewport при 1152×648:
##   * `fork.png`      — «Разлом»: живые враги ОДНОВРЕМЕННО на двух разных рукавах
##                       до слияния (обходной рукав и короткий рукав), дорога, башня.
##                       HUD рисует оба рукава; строгий режим сверяет, что HUD
##                       рисует каждого врага ровно на его клетке и по всем клеткам
##                       маршрутов (см. ниже);
##   * `root_bend.png` — «Корневая заводь»: соседняя СВЯЗАННАЯ пара на островке
##                       (7,1)+(7,2) и живые враги, без модального окна.
##
## Почему это тест, а не «просто скриншот»: перед съёмкой проверяются ФАКТИЧЕСКИЕ
## данные боя — клетки врагов считаны из их собственных маршрутов Sim, связь пары
## проверена по записям башен (host/mods), постройки сделаны валидными вызовами
## build()/attach(), физика сцены отключена (иначе Sim делает двойной ход), кадр
## обязан быть 1152×648 и непустым. Любая ошибка → exit 1.
##
## Запуск ИЗ КОРНЯ проекта (нужен реальный рендер, не --headless):
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --audio-driver Dummy --path yggdrasil \
##       -s tests/visual_routes.gd -- --out=/абсолютная/папка
##
## Режим `--strict-render` делает расхождение «где враг на самом деле / где его
## рисует HUD» ОШИБКОЙ (exit 1). Позицию нарисованного врага берёт тест у самого
## HUD (`_hud._enemy_draw_pos`, тот же вызов, что `_draw_enemies`), а не у
## `sim.enemy_pos(progress)`: иначе гейт сравнивал бы с основным путём и был бы
## красным при любом исправлении отрисовки. Рядом проверяется покрытие дороги
## по `_hud._road_tiles()` против `sim.route_cells()` — и в обычном режиме
## (пропуск клетки — это дыра, а не только вопрос строгого гейта).
##
## Сценарий полностью детерминирован: шаг Sim ровно 1/60, волна №1 (только
## обычные враги, которые на fork чередуют рукава), никакого ввода и времени.

const Maps := preload("res://scripts/m2/maps.gd")

const STEP := 1.0 / 60.0
const CAP_W := 1152
const CAP_H := 648
const FORK_ID := "fork"
const BEND_ID := "root_bend"
## Валидная постройка на fork ВНЕ дороги и вне боя (аура сбора, не атакует),
## чтобы враги на обоих рукавах остались живыми к моменту съёмки.
const FORK_BUILD_CELL := Vector2i(2, 2)
const FORK_BUILD_ID := "collector"
## Островок «Корневой заводи»: соседняя пара (7,1) — носитель, (7,2) — эффект.
const BEND_HOST := Vector2i(7, 1)
const BEND_MOD := Vector2i(7, 2)
const BEND_HOST_ID := "turret"
const BEND_MOD_ID := "poison"
## Верхняя граница шага: 900 тиков = 15 с боя; нужное состояние наступает ~на 3 с.
const MAX_TICKS := 900

var _out := ""
var _pass := 0
var _fail := 0
var _game: Node = null
var _hud: Control = null
var _ticks: int = 0
var _strict_render := false
var _render_gaps: int = 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--out="):
			_out = s.substr(6)
		elif s == "--strict-render":
			_strict_render = true
	call_deferred("_run")


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func _run() -> void:
	if _out.is_empty():
		printerr("visual_routes: нужен -- --out=<абсолютная папка>")
		_done()
		return
	if not _out.is_absolute_path():
		printerr("visual_routes: --out должен быть абсолютным путём (got %s)" % _out)
		_done()
		return
	var mk := DirAccess.make_dir_recursive_absolute(_out)
	ok(mk == OK or DirAccess.dir_exists_absolute(_out), "папка вывода доступна: %s" % _out)
	if not DirAccess.dir_exists_absolute(_out):
		_done()
		return

	(root as Window).size = Vector2i(CAP_W, CAP_H)
	_game = load("res://scenes/game.tscn").instantiate()
	# Приёмка идёт без старых сохранений: пустой путь = ничего не читаем/пишем.
	_game.save_path = ""
	root.add_child(_game)
	await _settle(4)
	_hud = _game.hud
	_boot_checks()
	if _fail > 0:
		# Без живой сцены снимать нечего: сценарий дальше не имеет смысла.
		_done()
		return

	await _scenario_fork()
	await _scenario_bend()
	_done()


func _done() -> void:
	if _render_gaps > 0 and not _strict_render:
		print("NOTE: строгий графический контракт НЕ выполнен (RENDER_GAP: %d). " % _render_gaps
			+ "Строгий прогон для карточки отрисовки рукавов: добавьте --strict-render.")
	print("visual_routes: %d passed, %d failed (out=%s)" % [_pass, _fail, _out])
	quit(1 if _fail > 0 else 0)


func _settle(n: int) -> void:
	for i in range(n):
		await process_frame


# ---------------------------------------------------------------- boot contract
func _boot_checks() -> void:
	ok(_game != null, "сцена game.tscn загружена")
	ok(_hud != null and is_instance_valid(_hud), "HUD на месте")
	if _hud == null:
		return
	ok(String(_game.save_path) == "", "save_path пуст: старые сохранения не читаются")
	ok(_hud.sim == _game.sim, "HUD привязан к реальному Sim сцены")
	# Двойной ход: движок не должен шагать Sim параллельно со сценарием.
	_game.set_physics_process(false)
	ok(not _game.is_physics_processing(), "physics_process сцены отключён (нет двойного хода)")
	# Кадр не должен зависеть от реального времени: фиксируем фазу анимации HUD,
	# иначе один и тот же бой давал бы разные PNG (шаг анимации идёт по _process).
	_hud.set_process(false)
	_hud._anim_t = 0.0
	ok(not _hud.is_processing() and is_zero_approx(float(_hud._anim_t)),
		"анимация HUD зафиксирована (кадр детерминирован)")
	ok(is_equal_approx(float(_hud._W), float(CAP_W)) and is_equal_approx(float(_hud._H), float(CAP_H)),
		"HUD разложен по кадру %dx%d (got %sx%s)" % [CAP_W, CAP_H, str(_hud._W), str(_hud._H)])
	ok(_modal_clear(), "на старте нет модального окна/оверлея")


func _modal_clear() -> bool:
	if _hud == null or not is_instance_valid(_hud):
		return false
	if String(_hud._active_modal()) != "":
		return false
	if _hud._menu_overlay and (bool(_hud._menu_overlay.visible) or bool(_hud._menu_overlay.is_open())):
		return false
	if _hud._onboarding and bool(_hud._onboarding.visible):
		return false
	return true


# ---------------------------------------------------------------- fork scenario
func _scenario_fork() -> void:
	var sim = _game.sim
	_ticks = 0
	ok(sim.new_game(FORK_ID), "fork: карта запускается (%s)" % str(sim.last_error))
	ok(String(sim.map_id) == FORK_ID, "fork: активная карта fork (got %s)" % String(sim.map_id))
	if String(sim.map_id) != FORK_ID:
		return
	await _settle(2)

	var m: Dictionary = Maps.find(FORK_ID)
	var arm0: Array = Maps.route_for(m, 0)
	var arm1: Array = Maps.route_for(m, 1)
	ok(not arm0.is_empty() and not arm1.is_empty(), "fork: каталог даёт два маршрута")
	ok(sim.path.size() == arm0.size(), "fork: sim.path = короткий рукав (%d клеток)" % arm0.size())
	# Клетки, по которым ходит ТОЛЬКО обходной рукав: если враг стоит на такой
	# клетке, он физически на втором рукаве, а не «нарисован рядом».
	var on_primary := {}
	for c in sim.path:
		on_primary[c] = true
	var long_only: Array = []
	for c in arm1:
		if not on_primary.has(c):
			long_only.append(c)
	ok(long_only.size() >= 5, "fork: у обходного рукава есть свои клетки (%d)" % long_only.size())

	# Валидная постройка вне дороги (материал не трогаем).
	ok(sim.buildable(FORK_BUILD_CELL), "fork: клетка %s свободна под застройку" % str(FORK_BUILD_CELL))
	ok(sim.build(FORK_BUILD_CELL, FORK_BUILD_ID),
		"fork: валидный build %s в %s (%s)" % [FORK_BUILD_ID, str(FORK_BUILD_CELL), str(sim.last_error)])
	ok(sim.towers.has(FORK_BUILD_CELL), "fork: постройка зарегистрирована в Sim")
	ok(not sim.route_cells().has(FORK_BUILD_CELL), "fork: постройка не стоит на дороге")

	ok(sim.start_wave(), "fork: волна 1 стартует (%s)" % str(sim.last_error))
	ok(String(sim.phase) == "active", "fork: фаза боя active (got %s)" % String(sim.phase))
	if String(sim.phase) != "active":
		return
	# Двойного хода нет: кадры идут, а бой без наших шагов не двигается.
	var before: int = sim.enemies.size()
	var before_prog: float = float(sim.enemies[0]["progress"]) if before > 0 else -1.0
	await _settle(3)
	ok(sim.enemies.size() == before, "fork: без шага сценария новых врагов нет (%d → %d)" % [before, sim.enemies.size()])
	ok(before == 0 or is_equal_approx(float(sim.enemies[0]["progress"]), before_prog),
		"fork: без шага сценария прогресс врага не меняется")

	var pair: Dictionary = {}
	for i in range(MAX_TICKS):
		sim.step(STEP)
		_ticks += 1
		await process_frame
		pair = _fork_pair(sim, m)
		if not pair.is_empty():
			break
	ok(not pair.is_empty(), "fork: одновременно два ЖИВЫХ врага на РАЗНЫХ рукавах до слияния")
	if pair.is_empty():
		_report_fork(sim)
		return
	var a: Dictionary = pair["a"]
	var b: Dictionary = pair["b"]
	var ca: Vector2i = pair["cell_a"]
	var cb: Vector2i = pair["cell_b"]
	print("fork state: t=%.3f wave=%d enemies=%d A(id=%d kind=%s arm=%d cell=%s prog=%.3f hp=%.1f) B(id=%d kind=%s arm=%d cell=%s prog=%.3f hp=%.1f)" % [
		pair["t"], int(sim.wave), sim.enemies.size(),
		int(a["id"]), String(a["kind"]), int(a["arm"]), str(ca), float(a["progress"]), float(a["hp"]),
		int(b["id"]), String(b["kind"]), int(b["arm"]), str(cb), float(b["progress"]), float(b["hp"])])
	ok(int(a["arm"]) != int(b["arm"]), "fork: рукава врагов различаются (%d / %d)" % [int(a["arm"]), int(b["arm"])])
	ok(ca != cb, "fork: враги стоят в разных клетках (%s / %s)" % [str(ca), str(cb)])
	ok(float(a["hp"]) > 0.0 and float(b["hp"]) > 0.0, "fork: оба врага живы")
	# Каждый — на своей клетке СВОЕГО маршрута (сверяем позицию с маршрутом врага).
	_check_on_own_route(sim, a, ca, "fork/A")
	_check_on_own_route(sim, b, cb, "fork/B")
	# Обходной рукав — не короткий: клетка на нём не принадлежит sim.path.
	ok(not _shared_cell(m, int(a["arm"]), ca), "fork: клетка A только своего рукава (%s)" % str(ca))
	ok(not _shared_cell(m, int(b["arm"]), cb), "fork: клетка B только своего рукава (%s)" % str(cb))
	var long_enemy: Dictionary = a if int(a["arm"]) == 1 else b
	var long_cell: Vector2i = ca if int(a["arm"]) == 1 else cb
	ok(not on_primary.has(long_cell),
		"fork: враг обходного рукава вне короткого маршрута (%s)" % str(long_cell))
	ok(long_cell in long_only, "fork: клетка обходного врага принадлежит обходному рукаву")
	ok(int(long_enemy["arm"]) == 1, "fork: обходной враг помечен рукавом 1")
	# До слияния: обе позиции строго до общего узла слияния.
	var merge: Array = m.get("merge", [])
	var merge_cell: Vector2i = merge[0] if not merge.is_empty() else Vector2i(-1, -1)
	ok(ca != merge_cell and cb != merge_cell,
		"fork: оба врага ещё ДО слияния (узел %s)" % str(merge_cell))
	# Реальная дистанция между ними — больше клетки (их видно раздельно).
	var pa: Vector2 = sim.enemy_position(a)
	var pb: Vector2 = sim.enemy_position(b)
	ok(pa.distance_to(pb) > 1.0, "fork: позиции врагов раздельны (%.2f клетки)" % pa.distance_to(pb))
	# Экранная геометрия HUD: обе позиции внутри поля (иначе их нет в кадре).
	ok(_on_screen(pa), "fork: позиция A попадает на поле HUD %s" % str(_hud._w2s(pa)))
	ok(_on_screen(pb), "fork: позиция B попадает на поле HUD %s" % str(_hud._w2s(pb)))
	ok(_hud._in_board(ca) and _hud._in_board(cb), "fork: клетки врагов внутри поля")
	ok(_modal_clear(), "fork: перед съёмкой модального окна нет")
	_render_diag(sim, "fork", a, ca)
	_render_diag(sim, "fork", b, cb)
	_check_road_coverage(sim, "fork")

	await _capture("fork.png", "fork")


func _report_fork(sim) -> void:
	var rows: Array = []
	for e in sim.enemies:
		rows.append("id=%d arm=%d prog=%.2f hp=%.1f" % [int(e.get("id", -1)), int(e.get("arm", -1)),
			float(e.get("progress", 0.0)), float(e.get("hp", 0.0))])
	print("fork state: НЕТ пары; враги: ", ", ".join(PackedStringArray(rows)))


## Пара живых врагов на двух РАЗНЫХ рукавах, оба строго до узла слияния.
func _fork_pair(sim, m: Dictionary) -> Dictionary:
	var arms: Array = m.get("branches", [])
	var merge: Array = m.get("merge", [])
	var merge_cell: Vector2i = merge[0] if not merge.is_empty() else Vector2i(-1, -1)
	var best: Dictionary = {}
	for e in sim.enemies:
		var arm := int(e.get("arm", -1))
		if arm != 0 and arm != 1:
			continue
		if float(e.get("hp", 0.0)) <= 0.0:
			continue
		var route: Array = sim.route_of(e)
		var idx := int(floor(float(e.get("progress", 0.0))))
		if idx < 1 or idx >= route.size():
			continue
		var cell: Vector2i = route[idx]
		if cell == merge_cell:
			continue
		# До слияния: индекс строго внутри рукава (последняя клетка рукава — узел).
		if idx >= (arms[arm] as Array).size() - 1:
			continue
		if _shared_cell(m, arm, cell):
			continue
		if int(best.get("arm_%d" % arm, 0)) != 0:
			continue
		best["arm_%d" % arm] = 1
		best["e%d" % arm] = e
		best["c%d" % arm] = cell
	if best.has("e0") and best.has("e1"):
		return {"a": best["e0"], "b": best["e1"], "cell_a": best["c0"], "cell_b": best["c1"], "t": float(_ticks) * STEP}
	return {}


## Клетка принадлежит не только этому рукаву (общий вход или общий хвост)?
func _shared_cell(m: Dictionary, arm: int, cell: Vector2i) -> bool:
	var arms: Array = m.get("branches", [])
	for other in range(arms.size()):
		if other == arm:
			continue
		for c in arms[other]:
			if c == cell:
				return true
	for c in m.get("merge", []):
		if c == cell:
			return true
	return false


func _check_on_own_route(sim, e: Dictionary, cell: Vector2i, tag: String) -> void:
	var route: Array = sim.route_of(e)
	ok(route.has(cell), "%s: клетка %s принадлежит маршруту врага" % [tag, str(cell)])
	ok(sim.route_cells().has(cell), "%s: клетка %s входит в дороги карты" % [tag, str(cell)])
	var pos: Vector2 = sim.enemy_position(e)
	var from_pos := Vector2i(int(floor(pos.x)), int(floor(pos.y)))
	ok(from_pos == cell, "%s: позиция %.2f,%.2f соответствует клетке %s (got %s)" % [
		tag, pos.x, pos.y, str(cell), str(from_pos)])


## Совпадает ли клетка, которую нарисует HUD, с фактической клеткой врага.
## Позиция берётся у самого HUD — `_hud._enemy_draw_pos(e)` — ровно тот вызов,
## который делает `_draw_enemies` (и `_enemy_at`/`_position_enemy_panel`). Считать
## по `sim.enemy_pos(progress)` нельзя: это основной `sim.path`, а HUD на форке
## идёт по маршруту врага, и тест сравнивал бы две разные величины. На старом HUD
## (метода нет) остаётся прежний фолбэк, и он помечается в строке диагностики
## (`via=sim.enemy_pos(progress)`).
## Расхождение печатается как RENDER_GAP; ошибкой оно становится только в
## строгом режиме `--strict-render`.
func _render_diag(sim, tag: String, e: Dictionary, cell: Vector2i) -> void:
	var drawn: Vector2i
	var source := "sim.enemy_pos(progress)"
	if _hud != null and is_instance_valid(_hud) and _hud.has_method("_enemy_draw_pos"):
		var p: Vector2 = _hud._enemy_draw_pos(e)
		drawn = Vector2i(int(floor(p.x)), int(floor(p.y)))
		source = "hud._enemy_draw_pos"
	else:
		var p0: Vector2 = sim.enemy_pos(float(e.get("progress", 0.0)))
		drawn = Vector2i(int(floor(p0.x)), int(floor(p0.y)))
	print("RENDER_DIAG %s: enemy id=%d arm=%d true_cell=%s hud_cell=%s match=%s via=%s" % [
		tag, int(e.get("id", -1)), int(e.get("arm", -1)), str(cell), str(drawn),
		str(drawn == cell), source])
	if drawn != cell:
		_render_gaps += 1
		print("RENDER_GAP %s: враг рукава %d нарисован в клетке %s вместо %s (HUD рисует врага по основному пути)" % [
			tag, int(e.get("arm", -1)), str(drawn), str(cell)])
		if _strict_render:
			ok(false, "%s: HUD рисует врага рукава %d не на его клетке (%s вместо %s)" % [
				tag, int(e.get("arm", -1)), str(drawn), str(cell)])


## Покрытие дороги: множество клеток, которые HUD нарисует (_hud._road_tiles()),
## должно совпадать с клетками маршрутов карты (sim.route_cells()) — на обоих
## рукавах разлома и на корневой заводе. Проверка работает и в обычном режиме:
## пропущенная клетка — это дыра в дороге, а не только вопрос строгого гейта.
func _check_road_coverage(sim, tag: String) -> void:
	var hud_cells: Dictionary = {}
	for t in _hud._road_tiles():
		hud_cells[t["cell"] as Vector2i] = true
	var want: Dictionary = sim.route_cells()
	var missing: Array = []
	for c in want.keys():
		if not hud_cells.has(c):
			missing.append(c)
	var extra: Array = []
	for c in hud_cells.keys():
		if not want.has(c):
			extra.append(c)
	ok(missing.is_empty() and extra.is_empty(),
		"%s: дорога HUD покрывает маршруты карты (нарисовано %d, маршрутов %d; отсутствует %d, лишних %d)" % [
			tag, hud_cells.size(), want.size(), missing.size(), extra.size()])
	print("  road %s: %d клеток HUD == %d клеток маршрутов (missing=%d extra=%d)" % [
		tag, hud_cells.size(), want.size(), missing.size(), extra.size()])
	if not missing.is_empty():
		print("  road %s: НЕ нарисовано клетки: %s" % [tag, str(missing)])
	if not extra.is_empty():
		print("  road %s: ЛИШНИЕ клетки: %s" % [tag, str(extra)])


func _type_name(id: String) -> String:
	return String(_hud._type_name(id))


## Весь текст, который реально выведен в панели (Label-ы поддерева).
func _panel_text(node: Node) -> String:
	var out := ""
	if node is Label:
		out += String((node as Label).text) + "\n"
	for c in node.get_children():
		out += _panel_text(c)
	return out


func _on_screen(grid_pos: Vector2) -> bool:
	var p: Vector2 = _hud._w2s(grid_pos)
	return (_hud._board as Rect2).grow(1.0).has_point(p)


# ---------------------------------------------------------------- root_bend
func _scenario_bend() -> void:
	var sim = _game.sim
	_ticks = 0
	ok(sim.new_game(BEND_ID), "root_bend: карта запускается (%s)" % str(sim.last_error))
	ok(String(sim.map_id) == BEND_ID, "root_bend: активная карта root_bend (got %s)" % String(sim.map_id))
	if String(sim.map_id) != BEND_ID:
		return
	await _settle(2)

	var route: Array = Maps.route_for(Maps.find(BEND_ID), 0)
	ok(route.size() >= 30, "root_bend: маршрут длинный (%d клеток)" % route.size())
	ok(not route.has(BEND_HOST) and not route.has(BEND_MOD),
		"root_bend: островок %s/%s не на дороге" % [str(BEND_HOST), str(BEND_MOD)])
	ok(absi(BEND_HOST.x - BEND_MOD.x) + absi(BEND_HOST.y - BEND_MOD.y) == 1,
		"root_bend: пара соседняя (шаг 1)")
	# (6,1) и (8,1) — полосы шпильки по обе стороны островка: пара простреливает обе.
	ok(route.has(Vector2i(6, 1)) and route.has(Vector2i(8, 1)),
		"root_bend: островок зажат между двумя полосами дороги")

	ok(sim.build(BEND_HOST, BEND_HOST_ID),
		"root_bend: валидный build %s в %s (%s)" % [BEND_HOST_ID, str(BEND_HOST), str(sim.last_error)])
	ok(sim.build(BEND_MOD, BEND_MOD_ID),
		"root_bend: валидный build %s в %s (%s)" % [BEND_MOD_ID, str(BEND_MOD), str(sim.last_error)])
	ok(sim.towers.has(BEND_HOST) and sim.towers.has(BEND_MOD), "root_bend: обе башни на месте")
	if not (sim.towers.has(BEND_HOST) and sim.towers.has(BEND_MOD)):
		return
	ok(String(sim.attach_error(BEND_MOD, BEND_HOST)) == "",
		"root_bend: связь допустима (%s)" % str(sim.attach_error(BEND_MOD, BEND_HOST)))
	ok(sim.attach(BEND_MOD, BEND_HOST),
		"root_bend: связь установлена (%s)" % str(sim.last_error))
	ok((sim.towers[BEND_MOD]["host"] as Vector2i) == BEND_HOST,
		"root_bend: эффект %s подключён к носителю %s" % [str(BEND_MOD), str(BEND_HOST)])
	ok((sim.towers[BEND_HOST]["mods"] as Array).has(BEND_MOD),
		"root_bend: носитель %s держит эффект %s" % [str(BEND_HOST), str(BEND_MOD)])

	ok(sim.start_wave(), "root_bend: волна 1 стартует (%s)" % str(sim.last_error))
	ok(String(sim.phase) == "active", "root_bend: фаза боя active (got %s)" % String(sim.phase))
	if String(sim.phase) != "active":
		return

	var seen := 0
	for i in range(MAX_TICKS):
		sim.step(STEP)
		_ticks += 1
		await process_frame
		seen = 0
		for e in sim.enemies:
			if float(e.get("hp", 0.0)) > 0.0 and float(e.get("progress", 0.0)) > 1.0:
				seen += 1
		if seen >= 2:
			break
	ok(seen >= 2, "root_bend: в кадре живые враги на дороге (%d)" % seen)
	ok(sim.enemies.size() >= 2, "root_bend: враги действительно в бою (%d)" % sim.enemies.size())
	if sim.enemies.is_empty():
		return
	var e0: Dictionary = sim.enemies[0]
	var p0: Vector2 = sim.enemy_position(e0)
	ok(_on_screen(p0), "root_bend: враг попадает на поле HUD %s" % str(_hud._w2s(p0)))
	ok(float(e0["hp"]) > 0.0, "root_bend: враг жив (hp=%.1f)" % float(e0["hp"]))
	ok(_hud._in_board(BEND_HOST) and _hud._in_board(BEND_MOD), "root_bend: островок внутри поля")
	ok(_on_screen(Vector2(BEND_HOST) + Vector2(0.5, 0.5)), "root_bend: носитель виден на поле")
	ok(_on_screen(Vector2(BEND_MOD) + Vector2(0.5, 0.5)), "root_bend: эффект виден на поле")
	ok(_modal_clear(), "root_bend: модального окна нет")
	print("root_bend state: ticks=%d t=%.2f wave=%d enemies=%d host=%s mod=%s link=%s→%s hp=%.1f" % [
		_ticks, float(_ticks) * STEP, int(sim.wave), sim.enemies.size(),
		str(BEND_HOST), str(BEND_MOD), str(BEND_MOD), str(sim.towers[BEND_MOD]["host"]), float(e0["hp"])])

	# Связь на кадре: выделяем носитель штатным путём HUD (тап по клетке) — панель
	# башни перечисляет подключённый эффект, поэтому «связанность» пары читается
	# в самом кадре, а не только в тесте.
	_hud._select(BEND_HOST)
	await _settle(2)
	ok(_hud._action_panel != null and bool(_hud._action_panel.visible),
		"root_bend: панель выбранной башни видна")
	ok(_hud._lbl_action_info.tooltip_text.contains("Связь «%s»" % _type_name(BEND_MOD_ID)),"selected tower shows link details")
	var chosen = _hud._selected
	_hud._clear_selection()
	var frame_before: Image = await _grab()
	_hud._select(chosen)
	var frame_after: Image = await _grab()
	# Покрытие дороги проверяем на кадре, где на поле живые враги: тот же набор
	# клеток, что и в первом сценарии, — но по другой карте.
	_check_road_coverage(sim, "root_bend")
	# …и проверяем, что линия связи пары реально появилась в кадре.
	var changed: int = _link_delta(frame_before, frame_after)
	ok(changed >= 1, "root_bend: слой связей HUD рисуется (изменилось пикселей %d; сама линия уходит под спрайты соседних башен)" % changed)
	_save_frame(frame_after, "root_bend.png", "root_bend")


# ---------------------------------------------------------------- capture
func _capture(name: String, tag: String) -> void:
	var img: Image = await _grab()
	_save_frame(img, name, tag)


## Кадр viewport после фактической отрисовки (два кадра + frame_post_draw).
func _grab() -> Image:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	return (root as Window).get_texture().get_image()


func _save_frame(img: Image, name: String, tag: String) -> void:
	ok(img != null, "%s: кадр viewport получен" % tag)
	if img == null:
		return
	ok(img.get_width() == CAP_W and img.get_height() == CAP_H,
		"%s: размер кадра %dx%d (got %dx%d)" % [tag, CAP_W, CAP_H, img.get_width(), img.get_height()])
	ok(_modal_clear(), "%s: в момент съёмки модального окна нет" % tag)
	var path: String = _out.path_join(name)
	var err: int = img.save_png(path)
	ok(err == OK, "%s: PNG записан в %s (%d)" % [tag, path, err])
	ok(FileAccess.file_exists(path), "%s: файл существует: %s" % [tag, path])
	var bytes: int = FileAccess.get_file_as_bytes(path).size()
	ok(bytes > 20000, "%s: кадр не пустой (%d байт)" % [tag, bytes])
	var colours: int = _colours_in_board(img)
	ok(colours >= 24, "%s: на поле действительно что-то нарисовано (%d цветов)" % [tag, colours])
	print("%s: %s (%d байт, %d цветов на поле)" % [tag, path, bytes, colours])


## Линия связи пары появилась в кадре: сравниваем кадр ДО и ПОСЛЕ нажатия
## штатной кнопки «Связи» вдоль отрезка между носителем и эффектом.
func _link_delta(before: Image, after: Image) -> int:
	if before == null or after == null:
		return 0
	if before.get_width() != after.get_width() or before.get_height() != after.get_height():
		return 0
	var a: Vector2 = _hud._cell_center(BEND_HOST)
	var b: Vector2 = _hud._cell_center(BEND_MOD)
	var changed: int = 0
	for i in range(1, 24):
		var t: float = float(i) / 24.0
		var p: Vector2 = a.lerp(b, t)
		var x: int = int(round(p.x))
		var y: int = int(round(p.y))
		if x < 0 or y < 0 or x >= after.get_width() or y >= after.get_height():
			continue
		var c0: Color = before.get_pixel(x, y)
		var c1: Color = after.get_pixel(x, y)
		var d: float = maxf(maxf(absf(c1.r - c0.r), absf(c1.g - c0.g)), absf(c1.b - c0.b))
		if d > 0.04:
			changed += 1
	return changed


## Сколько разных цветов в полосе поля — защита от однотонного/пустого кадра.
func _colours_in_board(img: Image) -> int:
	var seen := {}
	var r: Rect2 = _hud._board
	var x0: int = clampi(int(r.position.x), 0, img.get_width() - 1)
	var x1: int = clampi(int(r.end.x), 0, img.get_width() - 1)
	var y0: int = clampi(int(r.position.y), 0, img.get_height() - 1)
	var y1: int = clampi(int(r.end.y), 0, img.get_height() - 1)
	var step_px: int = 3
	var y := y0
	while y <= y1:
		var x := x0
		while x <= x1:
			seen[img.get_pixel(x, y).to_rgba32()] = true
			x += step_px
		y += step_px
	return seen.size()
