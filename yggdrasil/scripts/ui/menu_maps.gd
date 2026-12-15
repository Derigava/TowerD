extends RefCounted
# generated module: menu_maps.gd

## The map screen is a two-column panel (catalog list + route preview) that has to
## stay inside the window at both reference resolutions.
static func _maps_panel_size(_menur) -> Vector2:
	var vp = _menur._viewport_size()
	return Vector2(
		minf(_menur.MAPS_PANEL_MAX.x, maxf(320.0, vp.x - _menur.VIEW_MARGIN * 2.0)),
		minf(_menur.MAPS_PANEL_MAX.y, maxf(280.0, vp.y - _menur.VIEW_MARGIN * 2.0)))



## Title screen = illustration; picker and settings = clean board behind.
static func _apply_cover(_menur) -> void:
	var on = _menur._screen == "menu" and _menur._cover != null and _menur._cover.texture != null
	_menur._landscape.visible = not on
	_menur._embers.visible = on and _menur._screen == "menu" and (_menur._settings == null or _menur._settings.get_int("graphics", "effects_level") > 0)
	if _menur._cover != null:
		_menur._cover.visible = on
	if _menur._scrim != null:
		_menur._scrim.visible = on

# ----------------------------------------------------------------- maps
## Compact, adaptive picker: a scrollable catalog list on the left, a readable
## route preview on the right, then the mode switch and explicit Старт/Назад.
## Rows come from the catalog only — no fixed map count — and picking a row only
## changes the selection + preview; a match starts on «Старт» alone.
static func _build_maps(_menur, vb: VBoxContainer) -> void:
	var Maps = _menur._maps_module()
	var ids: Array = Maps.ids() if Maps != null else []
	_menur._title(vb, "Выбор карты")

	var body = HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(body)

	# --- left: catalog list, scrollable so a long catalog is never clipped
	var left = VBoxContainer.new()
	left.custom_minimum_size = Vector2(250, 0)
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	left.add_child(_menur.Kit.label("Карты (%d)" % ids.size(), _menur.Kit.font_body(), 13, _menur.Kit.C_MUTED, false))
	_menur._map_list = ScrollContainer.new()
	_menur._map_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_menur._map_list.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_menur._map_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_menur._map_list)
	var list_vb = VBoxContainer.new()
	list_vb.add_theme_constant_override("separation", 6)
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menur._map_list.add_child(list_vb)
	var group = ButtonGroup.new()
	for mid in ids:
		var id = String(mid)
		var m: Dictionary = Maps.find(id)
		var map_name: String = _menur._l10n("map.name." + id, String(m.get("name", id)))
		# Fork maps are an isolated experimental possibility (sprint §2.1): clearly
		# labelled, never the default, so a branching route cannot leak into main play.
		var experimental: bool = String(m.get("kind", "linear")) == "fork"
		var btn = _menur.Kit.button(map_name + (" · развилка" if experimental else ""), Vector2(0, 36))
		btn.toggle_mode = true
		btn.button_group = group
		btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.tooltip_text = String(m.get("preview", ""))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_stylebox_override("pressed", _menur.Kit.WorldTheme.tab_style(true, false))
		btn.pressed.connect(func(sel = id) -> void: _menur.select_map(String(sel)))
		list_vb.add_child(btn)
		_menur._map_buttons[id] = btn

	# --- right: route preview built straight from Maps.routes()
	var right = VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	_menur._preview_title = _menur.Kit.label("", _menur.Kit.font_head(), 32 if _menur._screen=="menu" else 20, _menur.Kit.C_GOLD, false)
	right.add_child(_menur._preview_title)
	# Secondary text: brighter than C_MUTED and one step larger — the dark muted
	# 11 px line merged with the schema at 960x540.
	_menur._preview_meta = _menur.Kit.label("", _menur.Kit.font_body(), 13, _menur.Kit.C_PAPER, false)
	right.add_child(_menur._preview_meta)
	_menur._preview = _menur.MapPreview.new()
	_menur._preview.animate = _menur._settings == null or _menur._settings.get_int("graphics", "effects_level") > 0
	right.add_child(_menur._preview)
	_menur._preview_hint = _menur._wrapped(_menur.Kit.font_body(), 13, _menur.Kit.C_PAPER, 38.0)
	right.add_child(_menur._preview_hint)
	_menur._preview_route = _menur._wrapped(_menur.Kit.font_mono(), 12, _menur.Kit.C_MUTED.lightened(0.35), 34.0)
	right.add_child(_menur._preview_route)

	# --- mode choice (sprint §2.2): strictly one of the two
	vb.add_child(_menur.Kit.hrule(0))
	var mode_row = HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	vb.add_child(mode_row)
	mode_row.add_child(_menur.Kit.label("Кампания · 50 волн", _menur.Kit.font_body(), 13, _menur.Kit.C_PAPER, false))
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_row.add_child(spacer)
	for pair in [["endless", "Бесконечный"], ["campaign", "Кампания"]]:
		var mode_id = String(pair[0])
		# Selection lives only in button_pressed/pressed, never in the persistent
		# normal style: otherwise the initially selected mode stays gold forever.
		var mb = _menur.Kit.button(String(pair[1]), Vector2(150, 36), false)
		mb.toggle_mode = true
		mb.button_pressed = _menur._mode == mode_id
		mb.add_theme_stylebox_override("pressed", _menur.Kit.WorldTheme.tab_style(true, false))
		mb.pressed.connect(func(sel = mode_id) -> void: _menur._set_mode(String(sel)))
		mode_row.add_child(mb)
		_menur._mode_buttons[mode_id] = mb

	# --- explicit actions: a match starts only here, «Назад» cancels
	var actions = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	vb.add_child(actions)
	_menur._btn_start = _menur.Kit.button("Старт", Vector2(0, 44), true)
	_menur._grove_button(_menur._btn_start,true)
	_menur._btn_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menur._btn_start.pressed.connect(_menur._start)
	actions.add_child(_menur._btn_start)
	_menur._btn_back = _menur.Kit.button("Назад", Vector2(0, 44))
	_menur._btn_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menur._btn_back.pressed.connect(func() -> void: _menur.open("menu"))
	actions.add_child(_menur._btn_back)

	# Initial selection: keeps the current choice across a resize/rebuild, falls
	# back to the catalog default. Selection only highlights a row and fills the
	# preview — it never starts a match.
	var keep = _menur._selected_map
	_menur._selected_map = ""
	if not ids.is_empty():
		var first = String(Maps.DEFAULT_ID) if ids.has(String(Maps.DEFAULT_ID)) else String(ids[0])
		if keep != "" and _menur._map_buttons.has(keep):
			first = keep
		_menur.select_map(first)
	else:
		_menur._preview.load_map("")
		_menur._update_preview_text()



## Highlight one catalog map and re-render the preview. Never emits new_game.
static func select_map(_menur, id: String) -> void:
	if not _menur._map_buttons.has(id):
		return
	_menur._selected_map = id
	for key in _menur._map_buttons:
		(_menur._map_buttons[key] as Button).button_pressed = String(key) == id
	if _menur._preview != null:
		_menur._preview.load_map(id)
	_menur._update_preview_text()



## Mode switch. Campaign and endless are strictly mutually exclusive: both
## buttons are re-stated from the single `_mode` source of truth.
static func _set_mode(_menur, mode: String) -> void:
	if mode != "endless" and mode != "campaign":
		return
	_menur._mode = mode
	for key in _menur._mode_buttons:
		(_menur._mode_buttons[key] as Button).button_pressed = String(key) == mode
	_menur._update_preview_text()



## Explicit start: exactly one signal per press, and only while the picker is open.
static func _start(_menur) -> void:
	if not _menur.visible or _menur._selected_map == "" or not _menur._map_buttons.has(_menur._selected_map):
		return
	var map_id = _menur._selected_map
	var mode = _menur._mode
	_menur.close()
	_menur.new_game_requested.emit(map_id, mode)

static func _update_preview_text(_menur) -> void:
	if _menur._preview == null or _menur._preview_title == null:
		return
	var Maps = _menur._maps_module()
	if _menur._selected_map == "" or not _menur._preview.is_loaded():
		_menur._preview_title.text = "Нет карт в каталоге"
		_menur._preview_meta.text = ""
		_menur._preview_hint.text = "Каталог карт пуст — выбирать нечего."
		_menur._preview_route.text = ""
		return
	var id = _menur._selected_map
	var st: Dictionary = Maps.stats(id) if Maps != null else {}
	_menur._preview_title.text = _menur._l10n("map.name." + id, _menur._preview.map_name())
	var meta: Array = []
	var diff = String(st.get("difficulty", ""))
	if diff != "":
		meta.append(diff)
	if _menur._preview.is_fork():
		meta.append("развилка, %d рукава" % _menur._preview.arm_count())
	else:
		meta.append("один маршрут")
	var cells = int(st.get("cells", 0))
	if cells > 0:
		meta.append("%d клеток" % cells)
	_menur._preview_meta.text = " · ".join(PackedStringArray(meta))
	_menur._preview_hint.text = _menur._l10n("map.preview." + id, _menur._preview.hint())
	var entry: Vector2i = _menur._preview.start_cell()
	var exit: Vector2i = _menur._preview.end_cell()
	if _menur._preview.is_fork():
		var parts: Array = []
		var lengths: Array = _menur._preview.arm_lengths()
		for i in range(lengths.size()):
			var arm_name = String(Maps.branch_name(i)) if Maps != null else "рукав %d" % (i + 1)
			parts.append("%s %d кл." % [arm_name, int(lengths[i])])
		_menur._preview_route.text = "вход (%d,%d) → выход (%d,%d)\n%s · общий хвост %d кл." % [
			entry.x, entry.y, exit.x, exit.y,
			", ".join(PackedStringArray(parts)), _menur._preview.merge_cells().size()]
	else:
		_menur._preview_route.text = "вход (%d,%d) → выход (%d,%d) · %d клеток" % [
			entry.x, entry.y, exit.x, exit.y, int(st.get("cells", 0))]

static func _maps_module(_menur):
	if _menur._sim != null and _menur._sim.has_method("get"):
		var sc = _menur._sim.get_script()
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


