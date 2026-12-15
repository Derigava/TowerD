extends RefCounted

static func expedition_field(h) -> bool:
	return h._ok() and h.sim.has_method("expedition_active") and bool(h.sim.expedition_active())

static func supply_title(h, id: String) -> String:
	return String(h.ExpeditionCatalog.supply(id).get("title", id))

static func supply_slots(h) -> Array:
	if h.expedition_store == null or h.expedition_store.run == null:
		return []
	return h.expedition_store.run.bag

static func freeze_for_supply(h) -> void:
	if h._supply_mode == "" and h._ok():
		h._supply_was_paused = bool(h.sim.paused)
		h.sim.paused = true

static func cancel_supply_mode(h, restore_pause: bool = true) -> void:
	var had_mode: bool = h._supply_mode != ""
	h._supply_mode = ""
	h._supply_uid = ""
	h._supply_id = ""
	h._supply_cell = Vector2i(-1, -1)
	h._supply_point = {}
	h._supply_wave = -1
	h._supply_coin_source = Vector2i(-1, -1)
	h._supply_coin_positions = []
	h._supply_message = ""
	if had_mode and restore_pause and h._ok() and h.sim.has_method("expedition_active") and bool(h.sim.expedition_active()):
		h.sim.paused = h._supply_was_paused

static func toggle_bag(h) -> void:
	if not h._expedition_field():
		return
	if h._supply_mode != "":
		h._cancel_supply_mode(true)
		h._bag_open = false
	else:
		h._bag_open = not h._bag_open
	h._refresh_supply_ui()
	h.queue_redraw()

static func begin_supply(h, uid: String) -> void:
	if not h._expedition_field() or h.expedition_store == null or h.expedition_store.run == null:
		return
	var run = h.expedition_store.run
	if run.state != "battle":
		h.set_notice("Припас можно применить только в бою")
		return
	var index: int = run.find_supply(uid)
	if index < 0:
		h.set_notice("Экземпляр припаса не найден")
		return
	h._cancel_supply_mode(true)
	var item_id: String = String((run.bag[index] as Dictionary).get("id", ""))
	h._supply_uid = uid
	h._supply_id = item_id
	h._bag_open = true
	h._freeze_for_supply()
	match item_id:
		"last_argument":
			h._supply_mode = "last_argument_cell"
			h._supply_message = "Выберите свою атакующую башню на поле."
		"second_tree":
			h._supply_mode = "second_tree"
			h._supply_message = "Коснитесь линии движения внутри поля. Затем подтвердите посадку."
		"giant_ashes":
			h._supply_mode = "giant_ashes"
			h._supply_wave = -1
			h._supply_message = "Выберите активную волну с двумя и более живыми врагами."
			for src in h.sim.giant_ashes_sources():
				if int(src.get("count", 0)) >= 2:
					h._supply_wave = int(src.get("wave", -1))
					break
		"twin_coin":
			var source: Vector2i = h.sim.twin_coin_source(uid)
			if String(h.sim.last_error) != "" or source == Vector2i(-1, -1):
				h._supply_mode = "twin_coin_blocked"
				h._supply_coin_source = Vector2i(-1, -1)
				h._supply_message = String(h.sim.last_error) if String(h.sim.last_error) != "" else "Нет подходящей башни."
			else:
				h._supply_mode = "twin_coin_positions"
				h._supply_coin_source = source
				h._supply_coin_positions = []
				h._supply_message = "Источник: %s. Поставьте три копии (0/3); касание метки убирает её." % h._type_name(String(h.sim.towers[source].get("id", "")))
		"time_tear":
			h._supply_mode = "time_tear"
			h._supply_message = "Отмотать боевое состояние назад."
		_:
			h._supply_mode = ""
	h.set_notice(h._supply_message)
	h._refresh_supply_ui()
	h.queue_redraw()

static func select_ashes_wave(h, wave_no: int) -> void:
	if h._supply_mode != "giant_ashes":
		return
	var error: String = String(h.sim.giant_ashes_error(wave_no))
	if error != "":
		h._supply_message = error
	else:
		h._supply_wave = wave_no
		var count: int = 0
		for e in h.sim.enemies:
			if int(e.get("wave", -1)) == wave_no and float(e.get("hp", 0.0)) > 0.0:
				count += 1
		h._supply_message = "Волна %d: %d тел будут объединены. Подтвердите применение." % [wave_no, count]
	h.set_notice(h._supply_message)
	h._refresh_supply_ui()
	h.queue_redraw()

static func supply_can_confirm(h) -> bool:
	match h._supply_mode:
		"last_argument_target":
			return not h._supply_point.is_empty() and String(h.sim.last_argument_preview(h._supply_cell, h._supply_point).get("error", "x")) == ""
		"second_tree":
			return not h._supply_point.is_empty() and String(h.sim.second_tree_preview(h._supply_point).get("error", "x")) == ""
		"giant_ashes":
			return h._supply_wave >= 0 and String(h.sim.giant_ashes_error(h._supply_wave)) == ""
		"twin_coin_positions":
			return h._supply_coin_positions.size() == 3 and h._supply_coin_source != Vector2i(-1, -1) and String(h.sim.twin_coin_error(h._supply_coin_source, h._supply_coin_positions)) == ""
		"time_tear":
			return bool((h.sim.time_tear_info() as Dictionary).get("available", false))
	return false

static func confirm_supply(h) -> void:
	if not h._expedition_field() or h._supply_uid == "" or not h._supply_can_confirm():
		return
	var target: Dictionary = {}
	match h._supply_mode:
		"last_argument_target":
			target = {"cell": h._supply_cell, "target": h._supply_point.duplicate(true)}
		"second_tree":
			target = {"point": h._supply_point.duplicate(true)}
		"giant_ashes":
			target = {"wave": h._supply_wave}
		"twin_coin_positions":
			target = {"source": h._supply_coin_source, "positions": h._supply_coin_positions.duplicate()}
		"time_tear":
			target = {}
		_:
			return
	h.supply_use_requested.emit(h._supply_uid, target)

static func handle_supply_tap(h, p: Vector2) -> void:
	if not h._expedition_field() or not h._board_viewport().has_point(p):
		return
	var world: Vector2 = (p - h._origin) / h._cell
	var cell: Vector2i = h._pos_to_cell(p)
	match h._supply_mode:
		"last_argument_cell":
			var t: Dictionary = h._tower_at(cell)
			if t.is_empty():
				h._supply_message = "Коснитесь построенной атакующей башни."
			elif not h.sim.ATTACKERS.has(String(t.get("id", ""))):
				h._supply_message = "Эта башня не наносит урон и не подходит для залпа."
			else:
				h._supply_cell = cell
				h._supply_point = {}
				h._supply_mode = "last_argument_target"
				h._supply_message = "Выберите точку дороги в радиусе башни."
		"last_argument_target":
			var route: Dictionary = h.sim.supply_route_point(world)
			if not bool(route.get("valid", false)):
				h._supply_point = {}
				h._supply_message = String(route.get("error", "Нужна точка дороги"))
			else:
				var preview: Dictionary = h.sim.last_argument_preview(h._supply_cell, route)
				if not bool(preview.get("valid", false)):
					h._supply_point = {}
					h._supply_message = String(preview.get("error", "Цель недоступна"))
				else:
					h._supply_point = route
					h._supply_message = "Продать за %d · Последний залп %d по %d врагам. Подтвердите." % [int(preview.get("sell_value", 0)), int(preview.get("budget", 0)), int(preview.get("enemies", 0))]
		"second_tree":
			var route: Dictionary = h.sim.supply_route_point(world)
			var preview: Dictionary = h.sim.second_tree_preview(route)
			if not bool(preview.get("valid", false)):
				h._supply_point = {}
				h._supply_message = String(preview.get("error", "Нужна точка на маршруте"))
			else:
				h._supply_point = route
				h._supply_message = "Семя второго Древа: рост на 8 секунд. Подтвердите посадку."
		"twin_coin_positions":
			if h._supply_coin_source == Vector2i(-1, -1):
				h._supply_message = "Башня-исходник не выбрана."
			elif h._supply_coin_positions.has(cell):
				h._supply_coin_positions.erase(cell)
				h._supply_message = "Метка убрана. Расставьте три копии (%d/3)." % h._supply_coin_positions.size()
			elif h._supply_coin_positions.size() >= 3:
				h._supply_message = "Все три метки поставлены. Коснитесь метки, чтобы передвинуть её."
			else:
				var candidate: Array = h._supply_coin_positions.duplicate()
				candidate.append(cell)
				var error: String = String(h.sim.twin_coin_error(h._supply_coin_source, candidate))
				if error != "":
					h._supply_message = error
				else:
					h._supply_coin_positions = candidate
					h._supply_message = "Копии расставлены (%d/3)." % h._supply_coin_positions.size()
		_:
			pass
	h.set_notice(h._supply_message)
	h._refresh_supply_ui()
	h.queue_redraw()

static func toggle_axis_mode(h) -> void:
	if not h._expedition_field() or not bool(h.sim.mirror_enabled):
		return
	if bool(h.sim.battle_context.get("started", false)):
		h.set_notice("Ось фиксируется после старта первой волны")
		return
	if h._axis_mode:
		h._axis_mode = false
		h._axis_pending_a = null
		h.set_notice("Установка оси отменена")
	else:
		h._cancel_supply_mode(true)
		h._axis_mode = true
		h._axis_pending_a = null
		h.set_notice("Ось: коснитесь первой точки на поле")
	h._refresh_supply_ui()
	h.queue_redraw()

static func handle_axis_tap(h, p: Vector2) -> void:
	if not h._board_viewport().has_point(p):
		return
	var world: Vector2 = (p - h._origin) / h._cell
	if world.x < 0.0 or world.y < 0.0 or world.x > float(h._bw) or world.y > float(h._bh):
		return
	if h._axis_pending_a == null:
		h._axis_pending_a = world
		h.set_notice("Ось: коснитесь второй точки на поле")
	else:
		var a: Vector2 = h._axis_pending_a
		if h.sim.set_mirror_axis(a, world):
			h.axis_changed.emit(a, world)
			h._axis_mode = false
			h._axis_pending_a = null
			h.set_notice("Ось Зеркала установлена")
		else:
			h.set_notice(String(h.sim.last_error) if String(h.sim.last_error) != "" else "Ось не установлена")
			h._axis_pending_a = null
	h._refresh_supply_ui()
	h.queue_redraw()

static func clear_mirror_axis_ui(h) -> void:
	if not h._expedition_field() or not bool(h.sim.mirror_enabled):
		return
	if bool(h.sim.battle_context.get("started", false)):
		h.set_notice("Ось фиксируется после старта первой волны")
		return
	if not h.sim.clear_mirror_axis():
		h.set_notice(String(h.sim.last_error))
		return
	h.axis_cleared.emit()
	h._axis_mode = false
	h._axis_pending_a = null
	h.set_notice("Ось убрана; отражения погашены")
	h._refresh_supply_ui()
	h.queue_redraw()

static func clear_bag_box(h) -> void:
	if h._bag_box == null:
		return
	for c in h._bag_box.get_children():
		h._bag_box.remove_child(c)
		c.queue_free()

static func rebuild_bag_panel(h) -> void:
	h._clear_bag_box()
	if h._bag_box == null or not h._expedition_field():
		if h._bag_panel != null:
			h._bag_panel.visible = false
		return
	var title_text := "Сумка экспедиции"
	if h._supply_id != "":
		title_text = h._supply_title(h._supply_id)
	var title = h.ComboKit.label(title_text, h._font_head, 17, h.C_GOLD, false)
	h._bag_box.add_child(title)
	if h._supply_mode != "":
		var msg = h.ComboKit.label(h._supply_message, h._font_body, 13, h.C_PAPER, true)
		msg.custom_minimum_size = Vector2(330, 0)
		h._bag_box.add_child(msg)
		if h._supply_mode == "giant_ashes":
			for src in h.sim.giant_ashes_sources():
				var wave_no: int = int(src.get("wave", -1))
				var count: int = int(src.get("count", 0))
				var wb = h.ComboKit.button("Волна %d · тел %d" % [wave_no, count], Vector2(0, 34))
				wb.disabled = count < 2
				wb.pressed.connect(h._select_ashes_wave.bind(wave_no))
				h._bag_box.add_child(wb)
		if h._supply_mode == "time_tear":
			var info: Dictionary = h.sim.time_tear_info()
			var eta = h.ComboKit.label("Доступно: %.1f с · возврат на %.1f с" % [float(info.get("available_seconds", 0.0)), float(info.get("seconds", 0.0))], h._font_body, 13, h.C_MUTED, true)
			h._bag_box.add_child(eta)
		if h._supply_can_confirm():
			var confirm = h.ComboKit.button("Подтвердить", Vector2(0, 38), true)
			confirm.pressed.connect(h._confirm_supply)
			h._bag_box.add_child(confirm)
		var cancel = h.ComboKit.button("Отмена", Vector2(0, 34))
		cancel.pressed.connect(func() -> void:
			h._cancel_supply_mode(true)
			h.set_notice("Действие припаса отменено")
			h._refresh_supply_ui()
			h.queue_redraw())
		h._bag_box.add_child(cancel)
	if h._supply_mode == "":
		var bag: Array = h._supply_slots()
		if bag.is_empty():
			h._bag_box.add_child(h.ComboKit.label("Сумка пуста", h._font_body, 13, h.C_MUTED, true))
		for item_value in bag:
			var item: Dictionary = item_value
			var item_id: String = String(item.get("id", ""))
			var b = h.ComboKit.button(h._supply_title(item_id), Vector2(0, 38))
			b.icon = load("res://assets/expedition/small/%s.png" % item_id)
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 28)
			b.pressed.connect(h._begin_supply.bind(String(item.get("uid", ""))))
			h._bag_box.add_child(b)
			var desc = h.ComboKit.label(String(h.ExpeditionCatalog.supply(item_id).get("desc", "")), h._font_body, 11, h.C_MUTED, true)
			desc.custom_minimum_size = Vector2(330, 0)
			h._bag_box.add_child(desc)
		if h._expedition_field() and bool(h.sim.mirror_enabled) and not bool(h.sim.battle_context.get("started", false)):
			if h.sim.mirror_axis_set:
				var clear_axis = h.ComboKit.button("Убрать ось Зеркала", Vector2(0, 34))
				clear_axis.pressed.connect(h._clear_mirror_axis_ui)
				h._bag_box.add_child(clear_axis)
			else:
				h._bag_box.add_child(h.ComboKit.label("Ось Зеркала не задана (отражения выключены).", h._font_body, 12, h.C_MUTED, true))
	if h._axis_mode:
		var hint = h.ComboKit.label("Ось: %s" % ("выберите вторую точку" if h._axis_pending_a != null else "коснитесь первой точки"), h._font_body, 13, h.C_GOLD, true)
		h._bag_box.add_child(hint)
		var acancel = h.ComboKit.button("Отменить ось", Vector2(0, 34))
		acancel.pressed.connect(h._toggle_axis_mode)
		h._bag_box.add_child(acancel)
	var close = h.ComboKit.button("Закрыть", Vector2(0, 34))
	close.pressed.connect(func() -> void:
		h._cancel_supply_mode(true)
		h._bag_open = false
		h._refresh_supply_ui()
		h.queue_redraw())
	h._bag_box.add_child(close)
	for node in h._bag_box.find_children("*", "Button", true, false):
		if node is Button:
			(node as Button).focus_mode = Control.FOCUS_ALL

static func refresh_supply_ui(h) -> void:
	if h._btn_bag == null:
		return
	var field: bool = h._expedition_field()
	var old_bag_visible: bool = h._btn_bag.visible
	var old_axis_visible: bool = h._btn_mirror_axis.visible
	h._btn_bag.visible = field and h.expedition_store != null
	if field:
		var bag: Array = h._supply_slots()
		h._btn_bag.text = "Сумка %d/2" % bag.size()
		var started: bool = bool(h.sim.battle_context.get("started", false))
		h._btn_mirror_axis.visible = bool(h.sim.mirror_enabled) and not started
		h._btn_mirror_axis.text = "Ось ✓" if bool(h.sim.mirror_axis_set) else "Ось"
	else:
		h._btn_mirror_axis.visible = false
	if old_bag_visible != h._btn_bag.visible or old_axis_visible != h._btn_mirror_axis.visible:
		h._place_wave_strip(h._W)
	if not field:
		h._bag_panel.visible = false
		if h._supply_mode != "" or h._axis_mode:
			h._supply_mode = ""
			h._axis_mode = false
		return
	if h._supply_mode != "":
		if h.expedition_store == null or h.expedition_store.run == null or h.expedition_store.run.state != "battle" or h.expedition_store.run.find_supply(h._supply_uid) < 0:
			h._cancel_supply_mode(true)
			h._bag_open = false
	if h._axis_mode and h.expedition_store != null and h.expedition_store.run != null and bool(h.sim.battle_context.get("started", false)):
		h._axis_mode = false
		h._axis_pending_a = null
	var visible_panel: bool = h._bag_open or h._supply_mode != "" or h._axis_mode
	h._bag_panel.visible = visible_panel
	if not visible_panel:
		return
	var sig: String = "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		str(h._bag_open), h._supply_mode, h._supply_uid, h._supply_id, str(h._supply_cell),
		str(h._supply_wave), str(h._supply_coin_source), str(h._supply_coin_positions), h._supply_message, str(h._axis_mode)
	]
	for item_value in h._supply_slots():
		var item: Dictionary = item_value
		sig += "|" + String(item.get("uid", "")) + ":" + String(item.get("id", ""))
	sig += "|" + str(bool(h.sim.mirror_axis_set)) + "|" + str(h._axis_pending_a)
	if sig != h._bag_sig:
		h._bag_sig = sig
		h._rebuild_bag_panel()
	h._bag_panel.reset_size()
	var px: float = maxf(h.PAD, h._W - h._bag_panel.size.x - h.PAD)
	var py: float = h.TOPBAR_H + h.WAVE_STRIP_H + 8.0
	h._bag_panel.position = Vector2(px, py)
	h._bag_panel.size = h._bag_panel.get_combined_minimum_size()
