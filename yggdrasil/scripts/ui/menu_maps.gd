extends RefCounted

## The map screen is a two-column panel (catalog list + route preview) that has to
## stay inside the window at both reference resolutions.
static func _maps_panel_size(menu) -> Vector2:
	var vp = menu._viewport_size()
	return Vector2(
		minf(menu.MAPS_PANEL_MAX.x, maxf(320.0, vp.x - menu.VIEW_MARGIN * 2.0)),
		minf(menu.MAPS_PANEL_MAX.y, maxf(280.0, vp.y - menu.VIEW_MARGIN * 2.0)))

## Title screen = illustration; picker and settings = clean board behind.
static func _apply_cover(menu) -> void:
	var on = menu._screen == "menu" and menu._cover != null and menu._cover.texture != null
	menu._landscape.visible = not on
	menu._embers.visible = on and menu._screen == "menu" and (menu._settings == null or menu._settings.get_int("graphics", "effects_level") > 0)
	if menu._cover != null:
		menu._cover.visible = on
	if menu._scrim != null:
		menu._scrim.visible = on

# ----------------------------------------------------------------- maps
## Compact, adaptive picker: a scrollable catalog list on the left, a readable
## route preview on the right, then the mode switch and explicit Старт/Назад.
## Rows come from the catalog only — no fixed map count — and picking a row only
## changes the selection + preview; a match starts on «Старт» alone.
static func _build_maps(menu, vb: VBoxContainer) -> void:
	var Maps = _maps_module(menu)
	var ids: Array = Maps.ids() if Maps != null else []
	menu._title(vb, "Выбор карты")

	var body = HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(body)

	# --- left: catalog list, scrollable so a long catalog is never clipped
	var left = VBoxContainer.new()
	left.custom_minimum_size = Vector2(250, 0)
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	left.add_child(menu.Kit.label(menu.tr("Карты (%d)") % ids.size(), menu.Kit.font_body(), 13, menu.Kit.C_MUTED, false))
	menu._map_list = ScrollContainer.new()
	menu._map_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	menu._map_list.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	menu._map_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(menu._map_list)
	var list_vb = VBoxContainer.new()
	list_vb.add_theme_constant_override("separation", 6)
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu._map_list.add_child(list_vb)
	var group = ButtonGroup.new()
	for mid in ids:
		var id = String(mid)
		var m: Dictionary = Maps.find(id)
		var map_name: String = menu._l10n("map.name." + id, String(m.get("name", id)))
		# Fork maps are an isolated experimental possibility (sprint §2.1): clearly
		# labelled, never the default, so a branching route cannot leak into main play.
		var experimental: bool = String(m.get("kind", "linear")) == "fork"
		var btn = menu.Kit.button(map_name + (menu.tr(" · развилка") if experimental else ""), Vector2(0, 36))
		btn.toggle_mode = true
		btn.button_group = group
		btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.tooltip_text = String(m.get("preview", ""))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_stylebox_override("pressed", menu.Kit.WorldTheme.tab_style(true, false))
		btn.pressed.connect(func(sel = id) -> void: menu.select_map(String(sel)))
		list_vb.add_child(btn)
		menu._map_buttons[id] = btn

	# --- right: route preview built straight from Maps.routes()
	var right = VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	menu._preview_title = menu.Kit.label("", menu.Kit.font_head(), 32 if menu._screen=="menu" else 20, menu.Kit.C_GOLD, false)
	right.add_child(menu._preview_title)
	# Secondary text: brighter than C_MUTED and one step larger — the dark muted
	# 11 px line merged with the schema at 960x540.
	menu._preview_meta = menu.Kit.label("", menu.Kit.font_body(), 13, menu.Kit.C_PAPER, false)
	right.add_child(menu._preview_meta)
	menu._preview = menu.MapPreview.new()
	menu._preview.animate = menu._settings == null or menu._settings.get_int("graphics", "effects_level") > 0
	right.add_child(menu._preview)
	menu._preview_hint = menu._wrapped(menu.Kit.font_body(), 13, menu.Kit.C_PAPER, 38.0)
	right.add_child(menu._preview_hint)
	menu._preview_route = menu._wrapped(menu.Kit.font_mono(), 12, menu.Kit.C_MUTED.lightened(0.35), 34.0)
	right.add_child(menu._preview_route)

	# --- mode choice (sprint §2.2): strictly one of the two
	vb.add_child(menu.Kit.hrule(0))
	var mode_row = HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	vb.add_child(mode_row)
	mode_row.add_child(menu.Kit.label("Кампания · 50 волн", menu.Kit.font_body(), 13, menu.Kit.C_PAPER, false))
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_row.add_child(spacer)
	for pair in [["endless", "Бесконечный"], ["campaign", "Кампания"]]:
		var mode_id = String(pair[0])
		# Selection lives only in button_pressed/pressed, never in the persistent
		# normal style: otherwise the initially selected mode stays gold forever.
		var mb = menu.Kit.button(String(pair[1]), Vector2(150, 36), false)
		mb.toggle_mode = true
		mb.button_pressed = menu._mode == mode_id
		mb.add_theme_stylebox_override("pressed", menu.Kit.WorldTheme.tab_style(true, false))
		mb.pressed.connect(func(sel = mode_id) -> void: menu._set_mode(String(sel)))
		mode_row.add_child(mb)
		menu._mode_buttons[mode_id] = mb

	# --- explicit actions: a match starts only here, «Назад» cancels
	var actions = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	vb.add_child(actions)
	menu._btn_start = menu.Kit.button("Старт", Vector2(0, 44), true)
	menu._grove_button(menu._btn_start,true)
	menu._btn_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu._btn_start.pressed.connect(menu._start)
	actions.add_child(menu._btn_start)
	menu._btn_back = menu.Kit.button("Назад", Vector2(0, 44))
	menu._btn_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu._btn_back.pressed.connect(func() -> void: menu.open("menu"))
	actions.add_child(menu._btn_back)

	# Initial selection: keeps the current choice across a resize/rebuild, falls
	# back to the catalog default. Selection only highlights a row and fills the
	# preview — it never starts a match.
	var keep = menu._selected_map
	menu._selected_map = ""
	if not ids.is_empty():
		var first = String(Maps.DEFAULT_ID) if ids.has(String(Maps.DEFAULT_ID)) else String(ids[0])
		if keep != "" and menu._map_buttons.has(keep):
			first = keep
		menu.select_map(first)
	else:
		menu._preview.load_map("")
		_update_preview_text(menu)

## Highlight one catalog map and re-render the preview. Never emits new_game.
static func select_map(menu, id: String) -> void:
	if not menu._map_buttons.has(id):
		return
	menu._selected_map = id
	for key in menu._map_buttons:
		(menu._map_buttons[key] as Button).button_pressed = String(key) == id
	if menu._preview != null:
		menu._preview.load_map(id)
	_update_preview_text(menu)

## Mode switch. Campaign and endless are strictly mutually exclusive: both
## buttons are re-stated from the single `_mode` source of truth.
static func _set_mode(menu, mode: String) -> void:
	if mode != "endless" and mode != "campaign":
		return
	menu._mode = mode
	for key in menu._mode_buttons:
		(menu._mode_buttons[key] as Button).button_pressed = String(key) == mode
	_update_preview_text(menu)

## Explicit start: exactly one signal per press, and only while the picker is open.
static func _start(menu) -> void:
	if not menu.visible or menu._selected_map == "" or not menu._map_buttons.has(menu._selected_map):
		return
	var map_id = menu._selected_map
	var mode = menu._mode
	menu.close()
	menu.new_game_requested.emit(map_id, mode)

static func _update_preview_text(menu) -> void:
	if menu._preview == null or menu._preview_title == null:
		return
	var Maps = _maps_module(menu)
	if menu._selected_map == "" or not menu._preview.is_loaded():
		menu._preview_title.text = "Нет карт в каталоге"
		menu._preview_meta.text = ""
		menu._preview_hint.text = "Каталог карт пуст — выбирать нечего."
		menu._preview_route.text = ""
		return
	var id = menu._selected_map
	var st: Dictionary = Maps.stats(id) if Maps != null else {}
	menu._preview_title.text = menu._l10n("map.name." + id, menu._preview.map_name())
	var meta: Array = []
	var diff = String(st.get("difficulty", ""))
	if diff != "":
		meta.append(menu.tr(diff))
	if menu._preview.is_fork():
		meta.append(menu.tr("развилка, %d рукава") % menu._preview.arm_count())
	else:
		meta.append(menu.tr("один маршрут"))
	var cells = int(st.get("cells", 0))
	if cells > 0:
		meta.append(menu.tr("%d клеток") % cells)
	menu._preview_meta.text = " · ".join(PackedStringArray(meta))
	menu._preview_hint.text = menu._l10n("map.preview." + id, menu._preview.hint())
	var entry: Vector2i = menu._preview.start_cell()
	var exit: Vector2i = menu._preview.end_cell()
	if menu._preview.is_fork():
		var parts: Array = []
		var lengths: Array = menu._preview.arm_lengths()
		for i in range(lengths.size()):
			var arm_name = String(Maps.branch_name(i)) if Maps != null else "рукав %d" % (i + 1)
			parts.append(menu.tr("%s %d кл.") % [menu.tr(arm_name), int(lengths[i])])
		menu._preview_route.text = ("entrance (%d,%d) → exit (%d,%d)\n%s · shared stretch %d tiles" if TranslationServer.get_locale().begins_with("en") else "вход (%d,%d) → выход (%d,%d)\n%s · общий хвост %d кл.") % [
			entry.x, entry.y, exit.x, exit.y,
			", ".join(PackedStringArray(parts)), menu._preview.merge_cells().size()]
	else:
		menu._preview_route.text = menu.tr("вход (%d,%d) → выход (%d,%d) · %d клеток") % [
			entry.x, entry.y, exit.x, exit.y, int(st.get("cells", 0))]

static func _maps_module(menu):
	if menu._sim != null and menu._sim.has_method("get"):
		var sc = menu._sim.get_script()
		while sc != null:
			var map = (sc.get_script_constant_map() as Dictionary).get("Maps", null)
			if map != null:
				return map
			sc = sc.get_base_script()
	# fall back to the module by path
	var p = "res://scripts/m2/maps.gd"
	if ResourceLoader.exists(p):
		return load(p)
	return null
