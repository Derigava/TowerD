extends Control
## Expedition preparation, route and result screens.
##
## This Control only presents ExpeditionStore state and emits player commands.
## Battle outcomes and awards never come from these buttons: Game drives the real
## Sim and commits its terminal result through the expedition model.

signal start_requested(factions: Array, vows: Array)
signal continue_requested
signal route_requested(map_id: String)
signal menu_requested
signal result_acknowledged
signal offer_chosen(supply_id: String, replace_slot: int)
signal offer_skipped
signal mirror_acknowledged
signal gift_chosen(supply_id: String)
signal gift_skipped

const Kit := preload("res://scripts/ui/ui_kit.gd")
const SupplyCatalog := preload("res://scripts/expedition/catalog.gd")
const Catalog := preload("res://scripts/expedition/catalog.gd")
const Run := preload("res://scripts/expedition/run.gd")
const Maps := preload("res://scripts/m2/maps.gd")
const Sim := preload("res://scripts/sim.gd")

var screen := ""
var _store = null
var _root: VBoxContainer = null
var _selected_factions: Array = []
var _selected_vows: Array = []
var _focused_vow := ""
var _confirm_replace := false
var _status := ""
var _blocked_reason := ""
var _faction_buttons: Dictionary = {}
var _vow_buttons: Dictionary = {}
var _status_label: Label = null
var _start_button: Button = null
var _continue_button: Button = null
var selected_mirror: bool = false
var _pending_offer_id: String = ""
var _selected_offer_id: String = ""

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	z_index = 60

func _ready() -> void:
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_resized):
		vp.size_changed.connect(_on_resized)

func is_open() -> bool:
	return visible

func close() -> void:
	visible = false
	_confirm_replace = false

func open_setup(store, preserve: bool = false) -> void:
	_store = store
	screen = "setup"
	_confirm_replace = false
	if not preserve:
		_selected_factions = []
		_selected_vows = []
		_focused_vow = ""
		selected_mirror = false
	_status = ""
	_blocked_reason = ""
	_pending_offer_id = ""
	_selected_offer_id = ""
	_open()

func open_route(store) -> void:
	_store = store
	screen = "route"
	_confirm_replace = false
	_status = ""
	_blocked_reason = ""
	_open()

func open_supply(store) -> void:
	_store = store
	screen = "supply"
	_confirm_replace = false
	_status = ""
	_blocked_reason = ""
	_pending_offer_id = ""
	_selected_offer_id = ""
	_open()

func open_mirror(store) -> void:
	_store = store
	screen = "mirror"
	_confirm_replace = false
	_status = ""
	_blocked_reason = ""
	_open()

func open_result(store) -> void:
	_store = store
	screen = "result"
	_confirm_replace = false
	_status = ""
	_blocked_reason = ""
	_open()

func show_message(text: String) -> void:
	_blocked_reason = text
	if visible:
		_rebuild()

func back() -> void:
	if _confirm_replace:
		_confirm_replace = false
		_rebuild()
		return
	menu_requested.emit()

func _open() -> void:
	visible = true
	_rebuild()
	if is_inside_tree():
		move_to_front()

func _on_resized() -> void:
	if visible:
		_rebuild()

func _clear() -> void:
	if _root != null and is_instance_valid(_root):
		remove_child(_root)
		_root.queue_free()
	_root = null
	_faction_buttons.clear()
	_vow_buttons.clear()
	_status_label = null
	_start_button = null
	_continue_button = null

func _safe_insets(viewport_size: Vector2) -> Dictionary:
	var out := {"left": 0.0, "right": 0.0, "top": 0.0, "bottom": 0.0}
	if not OS.has_feature("mobile"):
		return out
	var win_size := DisplayServer.window_get_size()
	if win_size.x <= 0 or win_size.y <= 0:
		return out
	var safe := DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return out
	var sx: float = viewport_size.x / float(win_size.x)
	var sy: float = viewport_size.y / float(win_size.y)
	out["left"] = maxf(0.0, float(safe.position.x) * sx)
	out["top"] = maxf(0.0, float(safe.position.y) * sy)
	out["right"] = maxf(0.0, float(win_size.x - safe.end.x) * sx)
	out["bottom"] = maxf(0.0, float(win_size.y - safe.end.y) * sy)
	return out

func _rebuild() -> void:
	_clear()
	var viewport_size := size if size.x >= 2.0 and size.y >= 2.0 else (get_viewport_rect().size if is_inside_tree() else Vector2(1152, 648))
	if viewport_size.x < 2.0 or viewport_size.y < 2.0:
		viewport_size = Vector2(1152, 648)
	var inset := _safe_insets(viewport_size)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.025, 0.055, 0.047, 0.97)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	# The backdrop is replaced together with the logical root on the next rebuild.
	_root = VBoxContainer.new()
	_root.name = "ExpeditionRoot"
	_root.add_theme_constant_override("separation", 10)
	var left_margin: float = 24.0 + float(inset["left"])
	var right_margin: float = 24.0 + float(inset["right"])
	var top_margin: float = 20.0 + float(inset["top"])
	var bottom_margin: float = 20.0 + float(inset["bottom"])
	_root.position = Vector2(left_margin, top_margin)
	_root.size = Vector2(maxf(280.0, viewport_size.x - left_margin - right_margin),
		maxf(300.0, viewport_size.y - top_margin - bottom_margin))
	add_child(_root)
	# Keep exactly one full-screen backdrop behind the newly allocated root.
	for child in get_children():
		if child is ColorRect and child != backdrop:
			child.queue_free()
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Kit.panel_style(false, 560.0))
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(scroll)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	if _confirm_replace:
		_build_replace_confirmation(content)
	elif screen == "route":
		_build_route(content)
	elif screen == "supply":
		_build_supply(content)
	elif screen == "mirror":
		_build_mirror(content)
	elif screen == "result":
		_build_result(content)
	else:
		_build_setup(content)
	for node in _root.find_children("*", "Button", true, false):
		if node is Button:
			(node as Button).focus_mode = Control.FOCUS_ALL

func _heading(parent: VBoxContainer, text: String, subtitle: String = "") -> void:
	var title := Kit.label(text, Kit.font_head(), 27, Kit.C_GOLD, false)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(title)
	if subtitle != "":
		var sub := Kit.label(subtitle, Kit.font_body(), 14, Kit.C_MUTED, true)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		parent.add_child(sub)
	parent.add_child(Kit.hrule(0))

func _build_setup(parent: VBoxContainer) -> void:
	_heading(parent, "ЭКСПЕДИЦИИ", "Пять полей · восемь волн на каждом · один набор обещаний")
	if _store != null and _store.run != null and _store.run.state in ["prepare", "battle", "route"]:
		_continue_button = Kit.button("Продолжить текущий поход", Vector2(0, 42), true)
		_continue_button.pressed.connect(func() -> void: continue_requested.emit())
		parent.add_child(_continue_button)
		parent.add_child(Kit.label("Новый поход заменит текущий только после отдельного подтверждения.", Kit.font_body(), 13, Kit.C_MUTED))
	var narrow_layout: bool = size.x < 900.0
	var columns: BoxContainer = HBoxContainer.new() if not narrow_layout else VBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(columns)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 300
	left.add_theme_constant_override("separation", 7)
	columns.add_child(left)
	left.add_child(Kit.label("Фракции · %d/3" % _selected_factions.size(), Kit.font_head(), 18, Kit.C_GOLD, false))
	for entry in Catalog.factions():
		var id := String(entry[0])
		var tower_id := String(entry[2])
		var tower_name := String((Sim.TYPES.get(tower_id, {}) as Dictionary).get("name", tower_id))
		var button := Kit.button("%s · %s" % [String(entry[1]), tower_name], Vector2(0, 42))
		button.toggle_mode = true
		button.button_pressed = _selected_factions.has(id)
		button.pressed.connect(_toggle_faction.bind(id))
		left.add_child(button)
		_faction_buttons[id] = button
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	columns.add_child(right)
	var vow_head := HBoxContainer.new()
	right.add_child(vow_head)
	var vow_title := Kit.label("Вериги · %d/9" % _selected_vows.size(), Kit.font_head(), 18, Kit.C_GOLD, false)
	vow_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vow_head.add_child(vow_title)
	var all := Kit.button("Снять все" if _selected_vows.size() == 9 else "Взять все", Vector2(130, 34))
	all.pressed.connect(_toggle_all_vows)
	vow_head.add_child(all)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(grid)
	for vow in Catalog.vows():
		var id := String(vow["id"])
		var tile := VBoxContainer.new()
		tile.custom_minimum_size = Vector2(180, 68)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(tile)
		var button := Kit.button(String(vow["title"]), Vector2(0, 40))
		button.toggle_mode = true
		button.button_pressed = _selected_vows.has(id)
		button.icon = load("res://assets/expedition/vows/%s.svg" % id)
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 26)
		button.pressed.connect(_toggle_vow.bind(id))
		tile.add_child(button)
		_vow_buttons[id] = button
		var marks := HBoxContainer.new()
		marks.alignment = BoxContainer.ALIGNMENT_END
		marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(marks)
		# Selection and past victory are independent layers, including both at once.
		if _selected_vows.has(id):
			var chosen := TextureRect.new()
			chosen.texture = load("res://assets/expedition/vows/chosen.svg")
			chosen.custom_minimum_size = Vector2(22, 22)
			chosen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			chosen.mouse_filter = Control.MOUSE_FILTER_IGNORE
			marks.add_child(chosen)
		if _store != null and (_store.profile.get("won_vows", []) as Array).has(id):
			var won := TextureRect.new()
			won.texture = load("res://assets/expedition/vows/won.svg")
			won.custom_minimum_size = Vector2(22, 22)
			won.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			won.mouse_filter = Control.MOUSE_FILTER_IGNORE
			marks.add_child(won)
		button.tooltip_text = _vow_accessibility(vow)
	parent.add_child(Kit.label("Маршрут: Пролом → Скрученный тракт или Корневая заводь → Разлом → Тени извилин или Скрученный тракт → Корневая заводь. Финальный страж: Гончая мглы.", Kit.font_body(), 12, Kit.C_MUTED))
	var gift_id: String = ""
	if _store != null and _store.profile.get("next_supply") != null:
		gift_id = String(_store.profile["next_supply"])
	if gift_id != "":
		var gift_row := HBoxContainer.new()
		gift_row.add_theme_constant_override("separation", 8)
		parent.add_child(gift_row)
		var gift_title: String = String(SupplyCatalog.supply(gift_id).get("title", gift_id))
		var gift_label := Kit.label("Дорожный подарок: %s" % gift_title, Kit.font_body(), 14, Kit.C_MATTER)
		gift_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gift_row.add_child(gift_label)
		var drop_gift := Kit.button("Без подарка", Vector2(140, 34))
		drop_gift.pressed.connect(func() -> void: gift_skipped.emit())
		gift_row.add_child(drop_gift)
		if not SupplyCatalog.supply_allowed(gift_id, _selected_vows):
			var alt_row := HFlowContainer.new()
			parent.add_child(alt_row)
			for sid in SupplyCatalog.supply_ids():
				if SupplyCatalog.supply_allowed(String(sid), _selected_vows):
					var pick := Kit.button(String(SupplyCatalog.supply(String(sid)).get("title", sid)), Vector2(0, 34))
					pick.pressed.connect(func() -> void: gift_chosen.emit(String(sid)))
					alt_row.add_child(pick)
	var legend: Dictionary = SupplyCatalog.legend()
	if _store != null and (_store.profile.get("unlocked", []) as Array).has(String(legend.get("id", "blind_mirror"))):
		var mirror_btn := Kit.button("Зеркало в поход: %s" % ("вкл" if selected_mirror else "выкл"), Vector2(0, 36))
		mirror_btn.toggle_mode = true
		mirror_btn.button_pressed = selected_mirror
		mirror_btn.pressed.connect(func() -> void:
			selected_mirror = not selected_mirror
			_rebuild())
		parent.add_child(mirror_btn)
		parent.add_child(Kit.label("Ось на каждом поле ставится до первой волны; отражения участвуют в связях и комбо, но не стреляют.", Kit.font_body(), 13, Kit.C_MUTED))
	var detail := _focused_vow
	if detail == "" and not _selected_vows.is_empty():
		detail = String(_selected_vows.back())
	var description := "Выберите до трёх фракций и любые вериги. После старта условия не меняются."
	for vow in Catalog.vows():
		if String(vow["id"]) == detail:
			description = "%s: %s" % [String(vow["title"]), String(vow["desc"])]
	parent.add_child(Kit.label(description, Kit.font_body(), 14, Kit.C_PAPER))
	var mirror_text := "Победи со всеми 9 веригами за один поход · %s" % String(legend.get("title", "Зеркало"))
	if _store != null and (_store.profile.get("unlocked", []) as Array).has(String(legend.get("id", "blind_mirror"))):
		mirror_text += " · Получено"
	parent.add_child(Kit.label(mirror_text, Kit.font_body(), 14, Kit.C_MATTER))
	_status_label = Kit.label(_validation_text(), Kit.font_body(), 14, Kit.C_ENEMY)
	parent.add_child(_status_label)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	parent.add_child(actions)
	var back_button := Kit.button("В главное меню", Vector2(0, 42))
	back_button.pressed.connect(func() -> void: menu_requested.emit())
	actions.add_child(back_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	_start_button = Kit.button("В путь", Vector2(180, 44), true)
	_start_button.disabled = _validation_text() != ""
	_start_button.pressed.connect(_request_start)
	actions.add_child(_start_button)

func _vow_accessibility(vow: Dictionary) -> String:
	var id := String(vow["id"])
	var states: Array[String] = []
	if _selected_vows.has(id):
		states.append("взята")
	if _store != null and (_store.profile.get("won_vows", []) as Array).has(id):
		states.append("пройдена")
	return "%s. %s %s" % [String(vow["title"]), String(vow["desc"]), ", ".join(states)]

func _toggle_faction(id: String) -> void:
	_status = ""
	if _selected_factions.has(id):
		_selected_factions.erase(id)
	elif _selected_factions.size() < 3:
		_selected_factions.append(id)
	else:
		_status = "Можно выбрать не более трёх фракций."
	_rebuild()

func _toggle_vow(id: String) -> void:
	_status = ""
	_focused_vow = id
	if _selected_vows.has(id):
		_selected_vows.erase(id)
	else:
		_selected_vows.append(id)
	_rebuild()

func _toggle_all_vows() -> void:
	var was_full := _selected_vows.size() == Catalog.vows().size()
	_selected_vows.clear()
	if not was_full:
		for vow in Catalog.vows():
			_selected_vows.append(String(vow["id"]))
	_rebuild()

func _validation_text() -> String:
	if _blocked_reason != "":
		return _blocked_reason
	if _status != "":
		return _status
	if _selected_factions.is_empty():
		return "Выберите 1–3 фракции."
	if _selected_factions.size() > 3:
		return "Не более трёх фракций."
	if _selected_vows.has("loyalty") and _selected_factions.size() != 1:
		return "Обет верности: оставьте ровно одну фракцию."
	if _selected_factions == ["chrono"]:
		return "Хроно: нужна фракция с атакующей башней."
	if _store != null and _store.profile.get("next_supply") != null:
		var gift_id: String = String(_store.profile["next_supply"])
		if not SupplyCatalog.supply_allowed(gift_id, _selected_vows):
			var titles: Array[String] = []
			for excluded in SupplyCatalog.supply(gift_id).get("exclude", []):
				titles.append(String(Catalog.vow(String(excluded)).get("title", excluded)))
			return "Дорожный подарок несовместим с веригой «%s»: выберите другой или откажитесь." % (", ".join(titles) if not titles.is_empty() else "выбранной")
	return ""

func _request_start() -> void:
	if _validation_text() != "":
		return
	if _store != null and _store.run != null and _store.run.state in ["prepare", "battle", "route"]:
		_confirm_replace = true
		_rebuild()
		return
	start_requested.emit(_selected_factions.duplicate(), _selected_vows.duplicate())

func _build_replace_confirmation(parent: VBoxContainer) -> void:
	_heading(parent, "ЗАМЕНИТЬ ПОХОД?", "Текущий маршрут будет закрыт без победных отметок. Обычная кампания не изменится.")
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var cancel := Kit.button("Вернуться", Vector2(180, 44))
	cancel.pressed.connect(func() -> void:
		_confirm_replace = false
		_rebuild())
	row.add_child(cancel)
	var confirm := Kit.button("Подтвердить замену", Vector2(230, 44), true)
	confirm.pressed.connect(func() -> void:
		_confirm_replace = false
		start_requested.emit(_selected_factions.duplicate(), _selected_vows.duplicate()))
	row.add_child(confirm)

func _build_route(parent: VBoxContainer) -> void:
	if _store == null or _store.run == null:
		return
	var run = _store.run
	_heading(parent, "МАРШРУТ · %d/5" % mini(run.stage + 1, 5), "Целостность %d · вериги зафиксированы: %d" % [run.integrity, (run.start.get("vows", []) as Array).size()])
	var maps: Array = run.path
	var names: Array[String] = []
	for i in range(maps.size()):
		names.append("%d. %s%s" % [i + 1, _map_name(String(maps[i])), " ✓" if i < run.completed.size() else ""])
	parent.add_child(Kit.label(" → ".join(names), Kit.font_body(), 15, Kit.C_PAPER))
	parent.add_child(Kit.label("Выбранные обещания: " + _vow_names(run.start.get("vows", [])), Kit.font_body(), 13, Kit.C_MUTED))
	if run.state == "route":
		parent.add_child(Kit.label("Выберите следующее поле. Выбор сохраняется до открытия боя.", Kit.font_body(), 15, Kit.C_GOLD))
		var choices := HBoxContainer.new()
		choices.add_theme_constant_override("separation", 12)
		parent.add_child(choices)
		for map_id in run.options():
			var button := Kit.button(_map_name(String(map_id)), Vector2(250, 76), true)
			button.icon = load("res://assets/expedition/route/fork.svg")
			button.expand_icon = true
			button.pressed.connect(func() -> void: route_requested.emit(String(map_id)))
			choices.add_child(button)
	elif run.state == "prepare":
		var next := Kit.button("К полю: " + _map_name(run.current_map()), Vector2(0, 52), true)
		next.pressed.connect(func() -> void: continue_requested.emit())
		parent.add_child(next)
	var actions := HBoxContainer.new()
	parent.add_child(actions)
	var menu := Kit.button("Сохранить и выйти в меню", Vector2(0, 42))
	menu.pressed.connect(func() -> void: menu_requested.emit())
	actions.add_child(menu)
	var new := Kit.button("Новый поход", Vector2(0, 42))
	new.pressed.connect(func() -> void: open_setup(_store))
	actions.add_child(new)

func _supply_title(id: String) -> String:
	return String(SupplyCatalog.supply(id).get("title", id))

func _supply_icon(id: String, size_px: float = 130.0) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = load("res://assets/expedition/relics/%s.png" % id)
	icon.custom_minimum_size = Vector2(size_px, size_px)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon

func _build_supply(parent: VBoxContainer) -> void:
	if _store == null or _store.run == null:
		return
	var run = _store.run
	_heading(parent, "СНАБЖЕНИЕ", "Предложение сохранено до выбора · сумка %d/2" % run.bag.size())
	if not run.offer_active():
		parent.add_child(Kit.label("Предложение уже обработано.", Kit.font_body(), 15, Kit.C_PAPER))
		return
	var offered: Array = run.offer_ids()
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 12)
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(cards)
	var card_width: float = 210.0 if size.x < 900.0 else (250.0 if size.x < 1100.0 else 300.0)
	for sid_value in offered:
		var sid: String = String(sid_value)
		var card := VBoxContainer.new()
		card.custom_minimum_size = Vector2(card_width, 0)
		card.add_theme_constant_override("separation", 4)
		cards.add_child(card)
		var info: Dictionary = SupplyCatalog.supply(sid)
		var choose := Kit.button(_supply_title(sid), Vector2(0, 40), _selected_offer_id == sid)
		choose.toggle_mode = true
		choose.button_pressed = _selected_offer_id == sid
		choose.pressed.connect(func() -> void:
			_selected_offer_id = sid
			_rebuild())
		card.add_child(choose)
		card.add_child(_supply_icon(sid, 110.0))
		var desc_label := Kit.label(String(info.get("desc", "")), Kit.font_body(), 13, Kit.C_MUTED)
		desc_label.custom_minimum_size.y = 44
		card.add_child(desc_label)
	var detail := "Выберите один припас в дорогу или пройдите мимо."
	if _selected_offer_id != "":
		detail = "%s: %s" % [_supply_title(_selected_offer_id), String(SupplyCatalog.supply(_selected_offer_id).get("desc", ""))]
	parent.add_child(Kit.label(detail, Kit.font_body(), 14, Kit.C_PAPER))
	var bag_row := HBoxContainer.new()
	bag_row.add_theme_constant_override("separation", 12)
	parent.add_child(bag_row)
	bag_row.add_child(Kit.label("Сумка:", Kit.font_body(), 14, Kit.C_GOLD))
	if run.bag.is_empty():
		bag_row.add_child(Kit.label("пусто", Kit.font_body(), 14, Kit.C_MUTED))
	for item_value in run.bag:
		var item: Dictionary = item_value
		var item_box := HBoxContainer.new()
		item_box.add_theme_constant_override("separation", 6)
		item_box.add_child(_supply_icon(String(item["id"]), 44.0))
		item_box.add_child(Kit.label(_supply_title(String(item["id"])), Kit.font_body(), 14, Kit.C_PAPER))
		bag_row.add_child(item_box)
	if _selected_offer_id != "":
		if run.bag_full():
			parent.add_child(Kit.label("Сумка заполнена. Выберите, что выложить, или пройдите мимо. Старый припас остаётся до подтверждения.", Kit.font_body(), 14, Kit.C_GOLD))
			var replace_row := HBoxContainer.new()
			replace_row.add_theme_constant_override("separation", 8)
			parent.add_child(replace_row)
			for i in range(run.bag.size()):
				var old_id: String = String((run.bag[i] as Dictionary)["id"])
				var replace_btn := Kit.button("Заменить: %s" % _supply_title(old_id), Vector2(0, 40))
				replace_btn.pressed.connect(func() -> void: offer_chosen.emit(_selected_offer_id, i))
				replace_row.add_child(replace_btn)
		else:
			var take := Kit.button("Взять: %s" % _supply_title(_selected_offer_id), Vector2(0, 44), true)
			take.pressed.connect(func() -> void: offer_chosen.emit(_selected_offer_id, -1))
			parent.add_child(take)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	parent.add_child(actions)
	var skip := Kit.button("Пройти мимо", Vector2(0, 44))
	skip.pressed.connect(func() -> void: offer_skipped.emit())
	actions.add_child(skip)
	var new_run := Kit.button("Новый поход", Vector2(0, 44))
	new_run.pressed.connect(func() -> void: open_setup(_store))
	actions.add_child(new_run)

func _build_mirror(parent: VBoxContainer) -> void:
	_heading(parent, "ЗЕРКАЛО СЛЕПОГО БОГА", "Первая и единственная легендарная реликвия")
	var art := CenterContainer.new()
	parent.add_child(art)
	var stack := Control.new()
	stack.custom_minimum_size = Vector2(320, 250)
	art.add_child(stack)
	var crown := TextureRect.new()
	crown.texture = load("res://assets/expedition/scenes/crown.svg")
	crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crown.modulate = Color(1, 1, 1, 0.7)
	crown.position = Vector2(0, 0)
	crown.size = Vector2(320, 250)
	crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(crown)
	var relic := _supply_icon("blind_mirror", 220.0)
	relic.position = Vector2(50, 14)
	relic.size = Vector2(220, 220)
	stack.add_child(relic)
	var legend: Dictionary = SupplyCatalog.legend()
	parent.add_child(Kit.label("«%s»" % String(legend.get("lore", "")), Kit.font_head(), 18, Kit.C_PAPER))
	parent.add_child(Kit.label(String(legend.get("desc", "")), Kit.font_body(), 15, Kit.C_MUTED))
	parent.add_child(Kit.label("Право на реликвию уже записано. Снаряжение остаётся добровольным; сцену можно пропустить.", Kit.font_body(), 14, Kit.C_MATTER))
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(actions)
	var go := Kit.button("Продолжить", Vector2(220, 44), true)
	go.pressed.connect(func() -> void: mirror_acknowledged.emit())
	actions.add_child(go)

func _build_result(parent: VBoxContainer) -> void:
	if _store == null or _store.run == null:
		return
	var run = _store.run
	var won: bool = String(run.state) == "result"
	_heading(parent, "ПОХОД ЗАВЕРШЁН" if won else "ПОХОД ОКОНЧЕН", "Подтверждено боёв: %d/5 · целостность %d" % [run.completed.size(), run.integrity])
	parent.add_child(Kit.label("Пройденные вериги отмечены только после полной победы. Эта попытка не изменила рекорды кампании и бесконечного режима.", Kit.font_body(), 15, Kit.C_PAPER))
	var unlocked: Array = _store.profile.get("unlocked", [])
	if unlocked.has("blind_mirror"):
		var mirror := _supply_icon("blind_mirror", 110.0)
		parent.add_child(mirror)
		parent.add_child(Kit.label("Зеркало слепого бога записано в профиле экспедиций.", Kit.font_head(), 18, Kit.C_MATTER))
	if won:
		parent.add_child(Kit.label("Дорожный подарок в следующий поход (один припас, живёт один поход):", Kit.font_body(), 14, Kit.C_PAPER))
		var chosen: String = ""
		if _store.profile.get("next_supply") != null:
			chosen = String(_store.profile["next_supply"])
		if chosen != "":
			parent.add_child(Kit.label("Выбран: %s" % _supply_title(chosen), Kit.font_body(), 14, Kit.C_MATTER))
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		parent.add_child(grid)
		for sid_value in SupplyCatalog.supply_ids():
			var sid: String = String(sid_value)
			var pick := Kit.button(_supply_title(sid), Vector2(220, 40), chosen == sid)
			pick.button_pressed = chosen == sid
			pick.toggle_mode = true
			pick.icon = load("res://assets/expedition/small/%s.png" % sid)
			pick.expand_icon = true
			pick.add_theme_constant_override("icon_max_width", 28)
			pick.pressed.connect(func() -> void: gift_chosen.emit(sid))
			grid.add_child(pick)
		var none := Kit.button("Без подарка", Vector2(180, 36))
		none.pressed.connect(func() -> void: gift_skipped.emit())
		parent.add_child(none)
		if chosen != "":
			parent.add_child(Kit.label("Подарок будет учтён до фиксации нового похода; при несовместимости с веригами его можно заменить или отклонить.", Kit.font_body(), 13, Kit.C_MUTED))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	parent.add_child(actions)
	var menu := Kit.button("В главное меню", Vector2(0, 44), true)
	menu.pressed.connect(func() -> void:
		result_acknowledged.emit()
		menu_requested.emit())
	actions.add_child(menu)
	var again := Kit.button("Новый поход", Vector2(0, 44))
	again.pressed.connect(func() -> void:
		result_acknowledged.emit()
		open_setup(_store))
	actions.add_child(again)

func _map_name(id: String) -> String:
	return String(Maps.resolve(id).get("name", id))

func _vow_names(ids: Array) -> String:
	if ids.is_empty():
		return "нет"
	var names: Array[String] = []
	for vow in Catalog.vows():
		if ids.has(String(vow["id"])):
			names.append(String(vow["title"]))
	return ", ".join(names)
