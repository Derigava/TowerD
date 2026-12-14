extends SceneTree
## S4 · Сквозной поток: главное меню → выбор карты → первый бой на root_bend.
##
## Тест идёт ЧЕРЕЗ НАСТОЯЩИЙ HUD (scripts/hud.gd) и настоящие кнопки меню
## (MenuOverlay, которую HUD создаёт сам). Ничего не подменяется: нажатия —
## это pressed.emit() на реальных Button, состояние читается из реальной Sim.
##
## Контракт, который проверяется:
##   * кнопка «Меню» HUD открывает меню, «Новая игра» ведёт на экран карт;
##   * в списке есть строка root_bend (каталог, без фиксированного числа карт);
##   * выбор карты меняет подсветку и предпросмотр (имя, вход/выход, сложность,
##     клетки) и НЕ трогает текущую игру: ни карты, ни ревизии, ни башен;
##   * выбор режима «Кампания» не сбрасывает матч и строго взаимоисключающ;
##   * «Старт» применяет карту и режим ровно один раз (Sim.map_id/mode), повторное
##     нажатие не даёт второго сигнала;
##   * «Назад» отменяет выбор в меню без старта и без сброса;
##   * после старта на root_bend строятся башни (только build()) и первая волна
##     проходится без читов; JSON-сохранение восстанавливает карту, режим и башни.
##
## Запуск из корня репозитория:
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil \
##       -s tests/map_flow_test.gd

const Sim := preload("res://scripts/sim.gd")
const Hud := preload("res://scripts/hud.gd")
const Maps := preload("res://scripts/m2/maps.gd")

const W: int = 1152
const H: int = 648
const DT: float = 1.0 / 60.0
const MAX_TICKS: int = 3600
const MAP_ID: String = "root_bend"
const MAP_NAME: String = "Корневая заводь"
## Пара башен на островке — столбец x=7 между вертикальными полосами шпильки
## (x=6 — спуск, x=8 — подъём); те же клетки, что в root_bend_test.
const ISLAND_A: Vector2i = Vector2i(7, 1)
const ISLAND_B: Vector2i = Vector2i(7, 2)

var _pass: int = 0
var _fail: int = 0
var _hud = null
var _sim = null
var _holder: Control = null
var _emitted: Array = []


func _initialize() -> void:
	call_deferred("_run")


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func _run() -> void:
	await test_menu_leads_to_picker()
	await test_pick_map_and_mode_do_not_reset()
	await test_start_applies_map_and_mode_once()
	await test_first_wave_and_json_restore()
	await test_cancel_and_double_presses()
	_teardown()
	await process_frame
	print("map_flow_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


# ---------------------------------------------------------------- harness
## Настоящий HUD в контейнере целевого размера: overlay — обычный ребёнок HUD,
## поэтому весь путь идёт через hud._menu_overlay и его кнопки.
func _fresh() -> void:
	_teardown()
	await process_frame
	_emitted = []
	(root as Window).size = Vector2i(W, H)
	_holder = Control.new()
	_holder.size = Vector2(W, H)
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_holder)
	var hud: Control = Hud.new()
	_holder.add_child(hud)
	_hud = hud
	_sim = Sim.new()
	_hud.bind(_sim)
	_hud._relayout()
	await process_frame
	await process_frame
	if _hud._menu_overlay != null:
		_hud._menu_overlay.new_game_requested.connect(
			func(mid, mode) -> void: _emitted.append([String(mid), String(mode)]))


func _teardown() -> void:
	if _hud != null and is_instance_valid(_hud):
		_hud.queue_free()
	_hud = null
	_sim = null
	if _holder != null and is_instance_valid(_holder):
		_holder.queue_free()
	_holder = null


func _overlay():
	return _hud._menu_overlay


func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text:
		return node
	for c in node.get_children():
		var found := _find_button(c, text)
		if found != null:
			return found
	return null


## Нажатие настоящей кнопки меню по подписи (кнопки экрана меню не сохранены
## в полях overlay — ищем по тексту, как это делает игрок глазами).
func _press_menu_button(text: String) -> bool:
	var btn := _find_button(_overlay()._root, text)
	if btn == null:
		ok(false, "в меню есть кнопка «%s»" % text)
		return false
	btn.pressed.emit()
	return true


func _open_picker() -> bool:
	_hud._btn_menu.pressed.emit()
	await process_frame
	if not _overlay().is_open():
		ok(false, "кнопка «Меню» HUD открывает оверлей")
		return false
	if not _press_menu_button("Новая игра"):
		return false
	await process_frame
	await process_frame
	if _overlay()._screen != "maps":
		ok(false, "«Новая игра» открывает экран карт (got %s)" % _overlay()._screen)
		return false
	return true


func _pick_map(id: String) -> bool:
	var rows: Dictionary = _overlay()._map_buttons
	if not rows.has(id):
		ok(false, "в списке карт есть строка %s" % id)
		return false
	(rows[id] as Button).pressed.emit()
	return true


func _pick_mode(mode: String) -> bool:
	var btns: Dictionary = _overlay()._mode_buttons
	if not btns.has(mode):
		ok(false, "в пикере есть кнопка режима %s" % mode)
		return false
	(btns[mode] as Button).pressed.emit()
	return true


func _state() -> Dictionary:
	return {
		"map": String(_sim.map_id),
		"mode": String(_sim.mode),
		"revision": int(_sim.revision),
		"materials": int(_sim.material),
		"towers": _sim.towers.size(),
		"integrity": int(_sim.integrity),
		"wave": int(_sim.wave),
	}


## Стартовая клетка под башню на текущей карте — по публичному build_error().
func _first_buildable(id: String) -> Vector2i:
	for y in range(0, 20):
		for x in range(0, 30):
			var c := Vector2i(x, y)
			if _sim.build_error(c, id) == "":
				return c
	return Vector2i(-1, -1)


# ---------------------------------------------------------------- tests
func test_menu_leads_to_picker() -> void:
	await _fresh()
	if not await _open_picker():
		return
	ok(_overlay().is_open(), "экран карт открыт")
	var ids: Array = Maps.ids()
	var rows: Dictionary = _overlay()._map_buttons
	ok(rows.size() == ids.size(), "строка на каждую карту каталога (%d vs %d)" % [rows.size(), ids.size()])
	ok(rows.has(MAP_ID), "root_bend присутствует в списке карт")
	ok(_overlay()._btn_start != null, "есть явная кнопка «Старт»")
	ok(_overlay()._btn_back != null, "есть кнопка «Назад»")
	ok(_overlay()._preview != null, "есть предпросмотр маршрута")


func test_pick_map_and_mode_do_not_reset() -> void:
	await _fresh()
	# живая игра до меню: одна башня уже построена, поэтому сброс был бы заметен
	var cell := _first_buildable("turret")
	ok(cell.x >= 0 and _sim.build(cell, "turret"), "до меню строится башня на стартовой карте: %s" % _sim.last_error)
	if not await _open_picker():
		return
	var before := _state()
	ok(before["towers"] == 1, "до выбора карты на карте одна башня")

	if not _pick_map(MAP_ID):
		return
	await process_frame
	await process_frame
	var after := _state()
	ok(_emitted.is_empty(), "выбор карты не стартует игру (сигналов: %d)" % _emitted.size())
	ok(after["map"] == before["map"], "выбор карты не меняет карту до «Старт» (%s)" % after["map"])
	ok(after["revision"] == before["revision"], "выбор карты не двигает ревизию (%d)" % after["revision"])
	ok(after["materials"] == before["materials"], "выбор карты не сбрасывает материал")
	ok(after["towers"] == before["towers"], "выбор карты не сносит башни (%d)" % after["towers"])
	ok(after["integrity"] == before["integrity"], "выбор карты не восстанавливает целостность")

	# предпросмотр переключился на root_bend
	ok(_overlay()._selected_map == MAP_ID, "выбрана строка root_bend (%s)" % _overlay()._selected_map)
	ok(String(_overlay()._preview.map_id) == MAP_ID, "предпросмотр загрузил root_bend (%s)" % _overlay()._preview.map_id)
	ok(_overlay()._preview_title.text == MAP_NAME, "заголовок предпросмотра — «%s» (%s)" % [MAP_NAME, _overlay()._preview_title.text])
	ok(_overlay()._preview.start_cell() == Vector2i(0, 1), "вход предпросмотра (%s)" % str(_overlay()._preview.start_cell()))
	ok(_overlay()._preview.end_cell() == Vector2i(0, 6), "выход предпросмотра (%s)" % str(_overlay()._preview.end_cell()))
	ok(_overlay()._preview_meta.text.contains("42"), "в предпросмотре число клеток (%s)" % _overlay()._preview_meta.text)
	ok(_overlay()._preview_route.text.contains("вход (0,1)"), "в предпросмотре маршрут (%s)" % _overlay()._preview_route.text)

	# режим: кампания выбирается, матч не сбрасывается
	if not _pick_mode("campaign"):
		return
	await process_frame
	after = _state()
	ok(_overlay()._mode == "campaign", "выбран режим кампании (%s)" % _overlay()._mode)
	ok(_count_pressed(_overlay()._mode_buttons) == 1, "ровно один режим нажат")
	ok(after["mode"] == before["mode"] and after["revision"] == before["revision"],
		"выбор режима не сбрасывает игру (mode=%s rev=%d)" % [after["mode"], after["revision"]])
	ok(_emitted.is_empty(), "выбор режима не стартует игру")

	# переключение строк туда-обратно: выбор не сбрасывается, сигналов нет
	_pick_map("origin")
	await process_frame
	ok(_overlay()._selected_map == "origin" and String(_overlay()._preview.map_id) == "origin",
		"другая карта переключает предпросмотр")
	_pick_map(MAP_ID)
	await process_frame
	ok(_overlay()._selected_map == MAP_ID, "возврат на root_bend сохраняет выбор (%s)" % _overlay()._selected_map)
	ok(String(_overlay()._preview.map_id) == MAP_ID, "предпросмотр снова root_bend")
	ok(_emitted.is_empty(), "переключение строк не стартует игру")
	ok(_state()["map"] == before["map"], "игра всё ещё на прежней карте до «Старт»")


func _count_pressed(btns: Dictionary) -> int:
	var n := 0
	for k in btns:
		if (btns[k] as Button).button_pressed:
			n += 1
	return n


func test_start_applies_map_and_mode_once() -> void:
	await _fresh()
	var before := _state()
	if not await _open_picker():
		return
	if not _pick_map(MAP_ID):
		return
	await process_frame
	if not _pick_mode("campaign"):
		return
	await process_frame
	var start: Button = _overlay()._btn_start
	# двойное нажатие подряд: второй сигнал должен быть отброшен guard'ом
	start.pressed.emit()
	start.pressed.emit()
	await process_frame
	await process_frame
	ok(_emitted.size() == 1, "«Старт» даёт ровно один сигнал (got %d)" % _emitted.size())
	if _emitted.size() == 1:
		ok(_emitted[0][0] == MAP_ID, "сигнал несёт карту root_bend (%s)" % _emitted[0][0])
		ok(_emitted[0][1] == "campaign", "сигнал несёт режим кампании (%s)" % _emitted[0][1])
	ok(not _overlay().is_open(), "после «Старт» экран закрыт")
	ok(String(_sim.map_id) == MAP_ID, "Sim.map_id = root_bend (%s)" % _sim.map_id)
	ok(String(_sim.mode) == "campaign", "Sim.mode = campaign (%s)" % _sim.mode)
	ok(String(_sim.phase) == "prep", "матч в подготовке (%s)" % _sim.phase)
	ok(int(_sim.wave) == 1, "волна 1 (%d)" % _sim.wave)
	ok(int(_sim.revision) == before["revision"] + 1,
		"новая игра применилась один раз (rev %d → %d)" % [before["revision"], _sim.revision])
	ok(_sim.path.size() == Maps.routes(MAP_ID)[0].size(), "маршрут root_bend в симуляции (%d)" % _sim.path.size())
	ok(_sim.towers.is_empty(), "новая игра очистила прежние башни")

	# повторное нажатие уже скрытой кнопки ничего не запускает
	start.pressed.emit()
	await process_frame
	ok(_emitted.size() == 1, "повторное нажатие скрытого «Старт» игнорируется (got %d)" % _emitted.size())


func test_first_wave_and_json_restore() -> void:
	await _fresh()
	if not await _open_picker():
		return
	if not _pick_map(MAP_ID):
		return
	await process_frame
	if not _pick_mode("campaign"):
		return
	await process_frame
	_overlay()._btn_start.pressed.emit()
	await process_frame
	await process_frame
	ok(String(_sim.map_id) == MAP_ID and String(_sim.mode) == "campaign",
		"бой идёт на root_bend в кампании (%s/%s)" % [_sim.map_id, _sim.mode])

	var plan: Array = [
		[ISLAND_A, "tentacles"],
		[ISLAND_B, "tentacles"],
		[Vector2i(5, 2), "turret"],
		[Vector2i(9, 2), "turret"],
		[Vector2i(5, 4), "turret"],
	]
	var built := 0
	for p in plan:
		if _sim.build(p[0], p[1]):
			built += 1
	# Стартового материала (100) хватает на 4 из 5 клеток плана — пятая докупается
	# из дохода волны ниже, ровно как в root_bend_test.
	ok(built >= 4, "оборона построена на root_bend (%d из %d)" % [built, plan.size()])
	ok(_sim.towers.size() == built, "все башни на карте (%d)" % _sim.towers.size())

	# волну запускает настоящая кнопка HUD
	_hud._btn_wave.pressed.emit()
	await process_frame
	ok(_sim.waves_in_flight(), "волна 1 запущена кнопкой HUD (%s)" % _sim.last_error)
	_hud._btn_wave.pressed.emit()
	await process_frame
	ok(_sim.active_wave_numbers().size() == 1,
		"повторное нажатие не запускает вторую волну (%s)" % str(_sim.active_wave_numbers()))

	var ticks := 0
	while ticks < MAX_TICKS and (_sim.waves_in_flight() or not _sim.enemies.is_empty()):
		_sim.step(DT)
		ticks += 1
		if ticks % 30 == 0:
			for p in plan:
				if _sim.material >= 40 and _sim.build_error(p[0], p[1]) == "":
					_sim.build(p[0], p[1])
	ok(not _sim.waves_in_flight() and _sim.enemies.is_empty(), "волна 1 завершилась за %d шагов" % ticks)
	ok(String(_sim.phase) != "loss", "поражения нет (%s)" % _sim.phase)
	ok(int(_sim.integrity) == Sim.MAX_INTEGRITY,
		"ни одного прорыва (%d/%d)" % [_sim.integrity, Sim.MAX_INTEGRITY])
	ok(int(_sim.wave) == 2, "указатель перешёл на волну 2 (%d)" % _sim.wave)

	# JSON-сохранение: checkpoint → JSON → restore в чистую Sim
	var data: Dictionary = _sim.checkpoint()
	ok(not data.is_empty(), "checkpoint после первой волны не пуст")
	if data.is_empty():
		return
	ok(String(data.get("map", "")) == MAP_ID, "checkpoint помнит карту (%s)" % data.get("map", ""))
	ok(String(data.get("mode", "")) == "campaign", "checkpoint помнит режим (%s)" % data.get("mode", ""))
	var json := JSON.stringify(data)
	var parsed = JSON.parse_string(json)
	ok(parsed is Dictionary, "JSON сохранения разбирается")
	if not (parsed is Dictionary):
		return
	var restored := Sim.new()
	ok(restored.restore(parsed as Dictionary), "restore принят: %s" % restored.last_error)
	ok(String(restored.map_id) == MAP_ID, "восстановлена карта root_bend (%s)" % restored.map_id)
	ok(String(restored.mode) == "campaign", "восстановлен режим кампании (%s)" % restored.mode)
	ok(int(restored.wave) == int(_sim.wave), "восстановлена волна (%d)" % restored.wave)
	ok(restored.towers.size() == _sim.towers.size(), "восстановлены башни (%d)" % restored.towers.size())
	ok(restored.path.size() == _sim.path.size(), "восстановлен маршрут (%d)" % restored.path.size())
	var same: bool = restored.path.size() == _sim.path.size()
	if same:
		for i in range(_sim.path.size()):
			if restored.path[i] != _sim.path[i]:
				same = false
				break
	ok(same, "маршрут после JSON совпадает попиксельно")
	var towers_ok: bool = restored.towers.size() == _sim.towers.size()
	for cell in _sim.towers:
		if not restored.towers.has(cell) or String(restored.towers[cell]["id"]) != String(_sim.towers[cell]["id"]):
			towers_ok = false
	ok(towers_ok, "набор башен и их типы совпадают после JSON")


func test_cancel_and_double_presses() -> void:
	await _fresh()
	var before := _state()
	if not await _open_picker():
		return
	# двойное нажатие по строке карты — не старт
	_pick_map("labyrinth")
	_pick_map("labyrinth")
	await process_frame
	ok(_emitted.is_empty(), "двойное нажатие по строке не стартует (%d)" % _emitted.size())
	ok(_overlay()._selected_map == "labyrinth", "строка labyrinth выбрана")
	var start: Button = _overlay()._btn_start
	ok(start != null, "кнопка «Старт» доступна")
	var back: Button = _overlay()._btn_back
	ok(back != null, "кнопка «Назад» доступна")
	if back == null:
		return
	back.pressed.emit()
	await process_frame
	await process_frame
	ok(_overlay().is_open(), "«Назад» оставляет оверлей открытым")
	ok(_overlay()._screen == "menu", "«Назад» возвращает в меню (%s)" % _overlay()._screen)
	ok(_emitted.is_empty(), "«Назад» не стартует игру (%d)" % _emitted.size())
	var after := _state()
	ok(after["map"] == before["map"] and after["revision"] == before["revision"],
		"отмена не меняет игру (map=%s rev=%d)" % [after["map"], after["revision"]])
	# после отмены «Старт» со старого экрана не должен сработать
	if start != null:
		start.pressed.emit()
		await process_frame
		ok(_emitted.is_empty(), "«Старт» на закрытом экране карт ничего не запускает (%d)" % _emitted.size())
	ok(_state()["map"] == before["map"], "игра осталась на прежней карте после отмены")
