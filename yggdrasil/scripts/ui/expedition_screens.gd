extends RefCounted
# generated module: expedition_screens.gd

static func _heading(_ovr, parent: VBoxContainer, text: String, subtitle: String) -> void:
	var title = _ovr.Kit.label(text, _ovr.Kit.font_head(), 27, _ovr.Kit.C_GOLD, false)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(title)
	if subtitle != "":
		var sub = _ovr.Kit.label(subtitle, _ovr.Kit.font_body(), 14, _ovr.Kit.C_MUTED, true)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		parent.add_child(sub)
	parent.add_child(_ovr.Kit.hrule(0))

static func _build_setup(_ovr, parent: VBoxContainer) -> void:
	_ovr._heading(parent, "ЭКСПЕДИЦИИ", "Пять полей · восемь волн на каждом · один набор обещаний")
	if _ovr._store != null and _ovr._store.run != null and _ovr._store.run.state in ["prepare", "battle", "route"]:
		_ovr._continue_button = _ovr.Kit.button("Продолжить текущий поход", Vector2(0, 42), true)
		_ovr._continue_button.pressed.connect(func() -> void: _ovr.continue_requested.emit())
		parent.add_child(_ovr._continue_button)
		parent.add_child(_ovr.Kit.label("Новый поход заменит текущий только после отдельного подтверждения.", _ovr.Kit.font_body(), 13, _ovr.Kit.C_MUTED))
	var narrow_layout: bool = _ovr.size.x < 900.0
	var columns: BoxContainer = HBoxContainer.new() if not narrow_layout else VBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(columns)
	var left = VBoxContainer.new()
	left.custom_minimum_size.x = 300
	left.add_theme_constant_override("separation", 7)
	columns.add_child(left)
	left.add_child(_ovr.Kit.label("Фракции · %d/3" % _ovr._selected_factions.size(), _ovr.Kit.font_head(), 18, _ovr.Kit.C_GOLD, false))
	for entry in _ovr.Catalog.factions():
		var id = String(entry[0])
		var tower_id = String(entry[2])
		var tower_name = String((_ovr.Sim.TYPES.get(tower_id, {}) as Dictionary).get("name", tower_id))
		var button = _ovr.Kit.button("%s · %s" % [String(entry[1]), tower_name], Vector2(0, 42))
		button.toggle_mode = true
		button.button_pressed = _ovr._selected_factions.has(id)
		button.pressed.connect(_ovr._toggle_faction.bind(id))
		left.add_child(button)
		_ovr._faction_buttons[id] = button
	var right = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	columns.add_child(right)
	var vow_head = HBoxContainer.new()
	right.add_child(vow_head)
	var vow_title = _ovr.Kit.label("Вериги · %d/9" % _ovr._selected_vows.size(), _ovr.Kit.font_head(), 18, _ovr.Kit.C_GOLD, false)
	vow_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vow_head.add_child(vow_title)
	var all = _ovr.Kit.button("Снять все" if _ovr._selected_vows.size() == 9 else "Взять все", Vector2(130, 34))
	all.pressed.connect(_ovr._toggle_all_vows)
	vow_head.add_child(all)
	var grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(grid)
	for vow in _ovr.Catalog.vows():
		var id = String(vow["id"])
		var tile = VBoxContainer.new()
		tile.custom_minimum_size = Vector2(180, 68)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(tile)
		var button = _ovr.Kit.button(String(vow["title"]), Vector2(0, 40))
		button.toggle_mode = true
		button.button_pressed = _ovr._selected_vows.has(id)
		button.icon = load("res://assets/expedition/vows/%s.svg" % id)
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 26)
		button.pressed.connect(_ovr._toggle_vow.bind(id))
		tile.add_child(button)
		_ovr._vow_buttons[id] = button
		var marks = HBoxContainer.new()
		marks.alignment = BoxContainer.ALIGNMENT_END
		marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(marks)
		# Selection and past victory are independent layers, including both at once.
		if _ovr._selected_vows.has(id):
			var chosen = TextureRect.new()
			chosen.texture = load("res://assets/expedition/vows/chosen.svg")
			chosen.custom_minimum_size = Vector2(22, 22)
			chosen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			chosen.mouse_filter = Control.MOUSE_FILTER_IGNORE
			marks.add_child(chosen)
		if _ovr._store != null and (_ovr._store.profile.get("won_vows", []) as Array).has(id):
			var won = TextureRect.new()
			won.texture = load("res://assets/expedition/vows/won.svg")
			won.custom_minimum_size = Vector2(22, 22)
			won.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			won.mouse_filter = Control.MOUSE_FILTER_IGNORE
			marks.add_child(won)
		button.tooltip_text = _ovr._vow_accessibility(vow)
	parent.add_child(_ovr.Kit.label("Маршрут: Пролом → Скрученный тракт или Корневая заводь → Разлом → Тени извилин или Скрученный тракт → Корневая заводь. Финальный страж: Гончая мглы.", _ovr.Kit.font_body(), 12, _ovr.Kit.C_MUTED))
	var gift_id: String = ""
	if _ovr._store != null and _ovr._store.profile.get("next_supply") != null:
		gift_id = String(_ovr._store.profile["next_supply"])
	if gift_id != "":
		var gift_row = HBoxContainer.new()
		gift_row.add_theme_constant_override("separation", 8)
		parent.add_child(gift_row)
		var gift_title: String = String(_ovr.SupplyCatalog.supply(gift_id).get("title", gift_id))
		var gift_label = _ovr.Kit.label("Дорожный подарок: %s" % gift_title, _ovr.Kit.font_body(), 14, _ovr.Kit.C_MATTER)
		gift_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gift_row.add_child(gift_label)
		var drop_gift = _ovr.Kit.button("Без подарка", Vector2(140, 34))
		drop_gift.pressed.connect(func() -> void: _ovr.gift_skipped.emit())
		gift_row.add_child(drop_gift)
		if not _ovr.SupplyCatalog.supply_allowed(gift_id, _ovr._selected_vows):
			var alt_row = HFlowContainer.new()
			parent.add_child(alt_row)
			for sid in _ovr.SupplyCatalog.supply_ids():
				if _ovr.SupplyCatalog.supply_allowed(String(sid), _ovr._selected_vows):
					var pick = _ovr.Kit.button(String(_ovr.SupplyCatalog.supply(String(sid)).get("title", sid)), Vector2(0, 34))
					pick.pressed.connect(func() -> void: _ovr.gift_chosen.emit(String(sid)))
					alt_row.add_child(pick)
	var legend: Dictionary = _ovr.SupplyCatalog.legend()
	if _ovr._store != null and (_ovr._store.profile.get("unlocked", []) as Array).has(String(legend.get("id", "blind_mirror"))):
		var mirror_btn = _ovr.Kit.button("Зеркало в поход: %s" % ("вкл" if _ovr.selected_mirror else "выкл"), Vector2(0, 36))
		mirror_btn.toggle_mode = true
		mirror_btn.button_pressed = _ovr.selected_mirror
		mirror_btn.pressed.connect(func() -> void:
			_ovr.selected_mirror = not _ovr.selected_mirror
			_ovr._rebuild())
		parent.add_child(mirror_btn)
		parent.add_child(_ovr.Kit.label("Ось на каждом поле ставится до первой волны; отражения участвуют в связях и комбо, но не стреляют.", _ovr.Kit.font_body(), 13, _ovr.Kit.C_MUTED))
	var detail = _ovr._focused_vow
	if detail == "" and not _ovr._selected_vows.is_empty():
		detail = String(_ovr._selected_vows.back())
	var description = "Выберите до трёх фракций и любые вериги. После старта условия не меняются."
	for vow in _ovr.Catalog.vows():
		if String(vow["id"]) == detail:
			description = "%s: %s" % [String(vow["title"]), String(vow["desc"])]
	parent.add_child(_ovr.Kit.label(description, _ovr.Kit.font_body(), 14, _ovr.Kit.C_PAPER))
	var mirror_text = "Победи со всеми 9 веригами за один поход · %s" % String(legend.get("title", "Зеркало"))
	if _ovr._store != null and (_ovr._store.profile.get("unlocked", []) as Array).has(String(legend.get("id", "blind_mirror"))):
		mirror_text += " · Получено"
	parent.add_child(_ovr.Kit.label(mirror_text, _ovr.Kit.font_body(), 14, _ovr.Kit.C_MATTER))
	_ovr._status_label = _ovr.Kit.label(_ovr._validation_text(), _ovr.Kit.font_body(), 14, _ovr.Kit.C_ENEMY)
	parent.add_child(_ovr._status_label)
	var actions = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	parent.add_child(actions)
	var back_button = _ovr.Kit.button("В главное меню", Vector2(0, 42))
	back_button.pressed.connect(func() -> void: _ovr.menu_requested.emit())
	actions.add_child(back_button)
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	_ovr._start_button = _ovr.Kit.button("В путь", Vector2(180, 44), true)
	_ovr._start_button.disabled = _ovr._validation_text() != ""
	_ovr._start_button.pressed.connect(_ovr._request_start)
	actions.add_child(_ovr._start_button)

static func _build_replace_confirmation(_ovr, parent: VBoxContainer) -> void:
	_ovr._heading(parent, "ЗАМЕНИТЬ ПОХОД?", "Текущий маршрут будет закрыт без победных отметок. Обычная кампания не изменится.")
	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var cancel = _ovr.Kit.button("Вернуться", Vector2(180, 44))
	cancel.pressed.connect(func() -> void:
		_ovr._confirm_replace = false
		_ovr._rebuild())
	row.add_child(cancel)
	var confirm = _ovr.Kit.button("Подтвердить замену", Vector2(230, 44), true)
	confirm.pressed.connect(func() -> void:
		_ovr._confirm_replace = false
		_ovr.start_requested.emit(_ovr._selected_factions.duplicate(), _ovr._selected_vows.duplicate()))
	row.add_child(confirm)

static func _build_route(_ovr, parent: VBoxContainer) -> void:
	if _ovr._store == null or _ovr._store.run == null:
		return
	var run = _ovr._store.run
	_ovr._heading(parent, "МАРШРУТ · %d/5" % mini(run.stage + 1, 5), "Целостность %d · вериги зафиксированы: %d" % [run.integrity, (run.start.get("vows", []) as Array).size()])
	var maps: Array = run.path
	var names: Array[String] = []
	for i in range(maps.size()):
		names.append("%d. %s%s" % [i + 1, _ovr._map_name(String(maps[i])), " ✓" if i < run.completed.size() else ""])
	parent.add_child(_ovr.Kit.label(" → ".join(names), _ovr.Kit.font_body(), 15, _ovr.Kit.C_PAPER))
	parent.add_child(_ovr.Kit.label("Выбранные обещания: " + _ovr._vow_names(run.start.get("vows", [])), _ovr.Kit.font_body(), 13, _ovr.Kit.C_MUTED))
	if run.state == "route":
		parent.add_child(_ovr.Kit.label("Выберите следующее поле. Выбор сохраняется до открытия боя.", _ovr.Kit.font_body(), 15, _ovr.Kit.C_GOLD))
		var choices = HBoxContainer.new()
		choices.add_theme_constant_override("separation", 12)
		parent.add_child(choices)
		for map_id in run.options():
			var button = _ovr.Kit.button(_ovr._map_name(String(map_id)), Vector2(250, 76), true)
			button.icon = load("res://assets/expedition/route/fork.svg")
			button.expand_icon = true
			button.pressed.connect(func() -> void: _ovr.route_requested.emit(String(map_id)))
			choices.add_child(button)
	elif run.state == "prepare":
		var next = _ovr.Kit.button("К полю: " + _ovr._map_name(run.current_map()), Vector2(0, 52), true)
		next.pressed.connect(func() -> void: _ovr.continue_requested.emit())
		parent.add_child(next)
	var actions = HBoxContainer.new()
	parent.add_child(actions)
	var menu = _ovr.Kit.button("Сохранить и выйти в меню", Vector2(0, 42))
	menu.pressed.connect(func() -> void: _ovr.menu_requested.emit())
	actions.add_child(menu)
	var new = _ovr.Kit.button("Новый поход", Vector2(0, 42))
	new.pressed.connect(func() -> void: _ovr.open_setup(_ovr._store))
	actions.add_child(new)

static func _build_supply(_ovr, parent: VBoxContainer) -> void:
	if _ovr._store == null or _ovr._store.run == null:
		return
	var run = _ovr._store.run
	_ovr._heading(parent, "СНАБЖЕНИЕ", "Предложение сохранено до выбора · сумка %d/2" % run.bag.size())
	if not run.offer_active():
		parent.add_child(_ovr.Kit.label("Предложение уже обработано.", _ovr.Kit.font_body(), 15, _ovr.Kit.C_PAPER))
		return
	var offered: Array = run.offer_ids()
	var cards = HBoxContainer.new()
	cards.add_theme_constant_override("separation", 12)
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(cards)
	var card_width: float = 210.0 if _ovr.size.x < 900.0 else (250.0 if _ovr.size.x < 1100.0 else 300.0)
	for sid_value in offered:
		var sid: String = String(sid_value)
		var card = VBoxContainer.new()
		card.custom_minimum_size = Vector2(card_width, 0)
		card.add_theme_constant_override("separation", 4)
		cards.add_child(card)
		var info: Dictionary = _ovr.SupplyCatalog.supply(sid)
		var choose = _ovr.Kit.button(_ovr._supply_title(sid), Vector2(0, 40), _ovr._selected_offer_id == sid)
		choose.toggle_mode = true
		choose.button_pressed = _ovr._selected_offer_id == sid
		choose.pressed.connect(func() -> void:
			_ovr._selected_offer_id = sid
			_ovr._rebuild())
		card.add_child(choose)
		card.add_child(_ovr._supply_icon(sid, 110.0))
		var desc_label = _ovr.Kit.label(String(info.get("desc", "")), _ovr.Kit.font_body(), 13, _ovr.Kit.C_MUTED)
		desc_label.custom_minimum_size.y = 44
		card.add_child(desc_label)
	var detail = "Выберите один припас в дорогу или пройдите мимо."
	if _ovr._selected_offer_id != "":
		detail = "%s: %s" % [_ovr._supply_title(_ovr._selected_offer_id), String(_ovr.SupplyCatalog.supply(_ovr._selected_offer_id).get("desc", ""))]
	parent.add_child(_ovr.Kit.label(detail, _ovr.Kit.font_body(), 14, _ovr.Kit.C_PAPER))
	var bag_row = HBoxContainer.new()
	bag_row.add_theme_constant_override("separation", 12)
	parent.add_child(bag_row)
	bag_row.add_child(_ovr.Kit.label("Сумка:", _ovr.Kit.font_body(), 14, _ovr.Kit.C_GOLD))
	if run.bag.is_empty():
		bag_row.add_child(_ovr.Kit.label("пусто", _ovr.Kit.font_body(), 14, _ovr.Kit.C_MUTED))
	for item_value in run.bag:
		var item: Dictionary = item_value
		var item_box = HBoxContainer.new()
		item_box.add_theme_constant_override("separation", 6)
		item_box.add_child(_ovr._supply_icon(String(item["id"]), 44.0))
		item_box.add_child(_ovr.Kit.label(_ovr._supply_title(String(item["id"])), _ovr.Kit.font_body(), 14, _ovr.Kit.C_PAPER))
		bag_row.add_child(item_box)
	if _ovr._selected_offer_id != "":
		if run.bag_full():
			parent.add_child(_ovr.Kit.label("Сумка заполнена. Выберите, что выложить, или пройдите мимо. Старый припас остаётся до подтверждения.", _ovr.Kit.font_body(), 14, _ovr.Kit.C_GOLD))
			var replace_row = HBoxContainer.new()
			replace_row.add_theme_constant_override("separation", 8)
			parent.add_child(replace_row)
			for i in range(run.bag.size()):
				var old_id: String = String((run.bag[i] as Dictionary)["id"])
				var replace_btn = _ovr.Kit.button("Заменить: %s" % _ovr._supply_title(old_id), Vector2(0, 40))
				replace_btn.pressed.connect(func() -> void: _ovr.offer_chosen.emit(_ovr._selected_offer_id, i))
				replace_row.add_child(replace_btn)
		else:
			var take = _ovr.Kit.button("Взять: %s" % _ovr._supply_title(_ovr._selected_offer_id), Vector2(0, 44), true)
			take.pressed.connect(func() -> void: _ovr.offer_chosen.emit(_ovr._selected_offer_id, -1))
			parent.add_child(take)
	var actions = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	parent.add_child(actions)
	var skip = _ovr.Kit.button("Пройти мимо", Vector2(0, 44))
	skip.pressed.connect(func() -> void: _ovr.offer_skipped.emit())
	actions.add_child(skip)
	var new_run = _ovr.Kit.button("Новый поход", Vector2(0, 44))
	new_run.pressed.connect(func() -> void: _ovr.open_setup(_ovr._store))
	actions.add_child(new_run)

static func _build_mirror(_ovr, parent: VBoxContainer) -> void:
	_ovr._heading(parent, "ЗЕРКАЛО СЛЕПОГО БОГА", "Первая и единственная легендарная реликвия")
	var art = CenterContainer.new()
	parent.add_child(art)
	var stack = Control.new()
	stack.custom_minimum_size = Vector2(320, 250)
	art.add_child(stack)
	var crown = TextureRect.new()
	crown.texture = load("res://assets/expedition/scenes/crown.svg")
	crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crown.modulate = Color(1, 1, 1, 0.7)
	crown.position = Vector2(0, 0)
	crown.size = Vector2(320, 250)
	crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(crown)
	var relic = _ovr._supply_icon("blind_mirror", 220.0)
	relic.position = Vector2(50, 14)
	relic.size = Vector2(220, 220)
	stack.add_child(relic)
	var legend: Dictionary = _ovr.SupplyCatalog.legend()
	parent.add_child(_ovr.Kit.label("«%s»" % String(legend.get("lore", "")), _ovr.Kit.font_head(), 18, _ovr.Kit.C_PAPER))
	parent.add_child(_ovr.Kit.label(String(legend.get("desc", "")), _ovr.Kit.font_body(), 15, _ovr.Kit.C_MUTED))
	parent.add_child(_ovr.Kit.label("Право на реликвию уже записано. Снаряжение остаётся добровольным; сцену можно пропустить.", _ovr.Kit.font_body(), 14, _ovr.Kit.C_MATTER))
	var actions = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(actions)
	var go = _ovr.Kit.button("Продолжить", Vector2(220, 44), true)
	go.pressed.connect(func() -> void: _ovr.mirror_acknowledged.emit())
	actions.add_child(go)

static func _build_result(_ovr, parent: VBoxContainer) -> void:
	if _ovr._store == null or _ovr._store.run == null:
		return
	var run = _ovr._store.run
	var won: bool = String(run.state) == "result"
	_ovr._heading(parent, "ПОХОД ЗАВЕРШЁН" if won else "ПОХОД ОКОНЧЕН", "Подтверждено боёв: %d/5 · целостность %d" % [run.completed.size(), run.integrity])
	parent.add_child(_ovr.Kit.label("Пройденные вериги отмечены только после полной победы. Эта попытка не изменила рекорды кампании и бесконечного режима.", _ovr.Kit.font_body(), 15, _ovr.Kit.C_PAPER))
	var unlocked: Array = _ovr._store.profile.get("unlocked", [])
	if unlocked.has("blind_mirror"):
		var mirror = _ovr._supply_icon("blind_mirror", 110.0)
		parent.add_child(mirror)
		parent.add_child(_ovr.Kit.label("Зеркало слепого бога записано в профиле экспедиций.", _ovr.Kit.font_head(), 18, _ovr.Kit.C_MATTER))
	if won:
		parent.add_child(_ovr.Kit.label("Дорожный подарок в следующий поход (один припас, живёт один поход):", _ovr.Kit.font_body(), 14, _ovr.Kit.C_PAPER))
		var chosen: String = ""
		if _ovr._store.profile.get("next_supply") != null:
			chosen = String(_ovr._store.profile["next_supply"])
		if chosen != "":
			parent.add_child(_ovr.Kit.label("Выбран: %s" % _ovr._supply_title(chosen), _ovr.Kit.font_body(), 14, _ovr.Kit.C_MATTER))
		var grid = GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		parent.add_child(grid)
		for sid_value in _ovr.SupplyCatalog.supply_ids():
			var sid: String = String(sid_value)
			var pick = _ovr.Kit.button(_ovr._supply_title(sid), Vector2(220, 40), chosen == sid)
			pick.button_pressed = chosen == sid
			pick.toggle_mode = true
			pick.icon = load("res://assets/expedition/small/%s.png" % sid)
			pick.expand_icon = true
			pick.add_theme_constant_override("icon_max_width", 28)
			pick.pressed.connect(func() -> void: _ovr.gift_chosen.emit(sid))
			grid.add_child(pick)
		var none = _ovr.Kit.button("Без подарка", Vector2(180, 36))
		none.pressed.connect(func() -> void: _ovr.gift_skipped.emit())
		parent.add_child(none)
		if chosen != "":
			parent.add_child(_ovr.Kit.label("Подарок будет учтён до фиксации нового похода; при несовместимости с веригами его можно заменить или отклонить.", _ovr.Kit.font_body(), 13, _ovr.Kit.C_MUTED))
	var actions = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	parent.add_child(actions)
	var menu = _ovr.Kit.button("В главное меню", Vector2(0, 44), true)
	menu.pressed.connect(func() -> void:
		_ovr.result_acknowledged.emit()
		_ovr.menu_requested.emit())
	actions.add_child(menu)
	var again = _ovr.Kit.button("Новый поход", Vector2(0, 44))
	again.pressed.connect(func() -> void:
		_ovr.result_acknowledged.emit()
		_ovr.open_setup(_ovr._store))
	actions.add_child(again)
