extends "res://scripts/ui/menu_overlay_base.gd"

var perf_hud: Control
var perf_status := ""
var book_page := 0
const MenuMaps := preload("res://scripts/ui/menu_maps.gd")
const MenuJournal := preload("res://scripts/ui/menu_journal.gd")

func _init() -> void:
	L10n.ensure_loaded()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	z_index = 40
	_build()

## Wire the sim + a SettingsStore. Safe to call repeatedly (rebuilds rows).
func bind(sim, settings) -> void:
	_sim = sim
	_settings = settings

func open(screen: String = "menu") -> void:
	_screen = screen
	visible = true
	# Input picking follows sibling order, not z_index: raise the overlay above
	# the shop bar that the HUD builds later, otherwise its invisible cards eat
	# the clicks aimed at «Старт» at the bottom of the picker.
	if is_inside_tree():
		move_to_front()
	_apply_cover()
	_rebuild()

func back() -> void:
	if _screen == "performance":
		open("settings")
	elif _screen in ["branches","enemies","combos","events","vows"]:
		open("glossary")
	elif _screen != "menu":
		open("menu")
	elif can_continue:
		continue_requested.emit()

func close() -> void:
	visible = false
	# The illustration belongs to the title screen only: once the camera returns
	# to the board (or the picker opens) no menu backdrop is left behind.
	if _cover != null:
		_cover.visible = false
	if _scrim != null:
		_scrim.visible = false
	closed.emit()

func is_open() -> bool:
	return visible

# ----------------------------------------------------------------- building
func _build() -> void:
	# Full-screen painted key art. No uniform dimming: the world tree on the
	# right must stay bright, so only the left forest is veiled for the menu.
	var tex: Texture2D = Painted.grove()
	_cover = TextureRect.new()
	_cover.texture = tex
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.visible = false
	_landscape.texture = Grove.texture(Grove.GLADE)
	_landscape.set_anchors_preset(Control.PRESET_FULL_RECT)
	_landscape.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_landscape.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_landscape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_landscape.modulate = Color(0.42, 0.54, 0.55)
	add_child(_landscape)
	add_child(_cover)
	add_child(_embers)
	# A feathered veil, not a rectangle: the left forest darkens under the menu
	# while the glowing tree on the right keeps every highlight (no seam).
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.30, 0.52, 0.62])
	grad.colors = PackedColorArray([Color(0.02, 0.06, 0.05, 0.66), Color(0.02, 0.06, 0.05, 0.52),
		Color(0.02, 0.06, 0.05, 0.18), Color(0.02, 0.06, 0.05, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 256
	gt.height = 8
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	_scrim = TextureRect.new()
	_scrim.texture = gt
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scrim.visible = false
	add_child(_scrim)
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 8)
	_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_root.custom_minimum_size = Vector2(360, 0)
	add_child(_root)

func _ready() -> void:
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)
	if not resized.is_connected(_on_viewport_resized):
		resized.connect(_on_viewport_resized)

## Re-fit the screen when the window (or the hosting rect) changes size —
## 1152x648 and 960x540 are the reference targets. The overlay is inert while
## hidden, so this only rebuilds an open screen.
func _on_viewport_resized() -> void:
	if visible:
		_rebuild()

func _viewport_size() -> Vector2:
	if size.x >= 2.0 and size.y >= 2.0:
		return size
	if is_inside_tree():
		var rect := get_viewport_rect().size
		if rect.x >= 2.0 and rect.y >= 2.0:
			return rect
		var w := get_window()
		if w != null:
			return Vector2(w.size)
	return Vector2(1152, 648)

func _rebuild() -> void:
	_apply_cover()
	# The menu, the picker and the settings reuse ONE root; an offset left by the
	# previous screen must never push the next panel below the window.
	_root.position = Vector2.ZERO
	for c in _root.get_children():
		_root.remove_child(c)
		c.queue_free()
	_map_buttons = {}
	_mode_buttons = {}
	_preview = null
	_preview_title = null
	_preview_meta = null
	_preview_hint = null
	_preview_route = null
	_map_list = null
	_btn_start = null
	_btn_back = null
	var panel_size := Vector2.ZERO
	var vp := _viewport_size()
	# The title screen lives on the LEFT THIRD so the painted tree keeps the
	# right two thirds; the picker keeps its own centred two-column size.
	var left_w: float = minf(360.0, maxf(272.0, vp.x / 3.0 - 36.0))
	if _screen == "maps":
		panel_size = _maps_panel_size()
		_root.custom_minimum_size = panel_size
	elif _screen == "branches":
		_root.custom_minimum_size = Vector2(minf(944,vp.x-32),0)
	elif _screen == "menu":
		_root.custom_minimum_size = Vector2(left_w, 0)
	else:
		_root.custom_minimum_size = Vector2(minf(780, vp.x - 32), 0)
	var panel := PanelContainer.new()
	if _screen == "menu":
		# Quiet dark backing under the title and the painted buttons: the carved
		# atlas plate was a giant hollow frame that swallowed the menu.
		panel.add_theme_stylebox_override("panel", Kit.WorldTheme.menu_backing_style())
		_root.add_theme_constant_override("separation", 10)
	else:
		panel.add_theme_stylebox_override("panel", Kit.panel_style(false, 420.0))
	if _screen == "maps":
		panel.custom_minimum_size = panel_size
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)
	_root.add_child(panel)
	match _screen:
		"glossary","events","vows":
			MenuJournal.book(self,vb)
		"branches":
			_branches(vb)
		"enemies","combos":
			_journal_page(vb)
		"maps":
			_build_maps(vb)
		"performance":
			_build_performance(vb)
		"settings":
			_build_settings(vb)
		_:
			_build_menu(vb)
	_root.reset_size()
	if _screen == "menu":
		_root.position = Vector2(26.0, maxf(16.0, (vp.y - _root.size.y) * 0.5))
		_root.size = Vector2(left_w, _root.size.y)
	else:
		# Every screen is centred from its MEASURED size, so the actions row can
		# never land below the viewport when the screen changes.
		var rs := _root.size
		_root.position = Vector2(maxf(12.0, (vp.x - rs.x) * 0.5),
			maxf(12.0, (vp.y - rs.y) * 0.5))
	if _scrim != null and _scrim.visible:
		# the gradient spans the whole screen; it fades out before the tree
		_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	if is_inside_tree():
		move_to_front()

## Screen heading: gold wordmark, then a thin gold incision — the same
## hierarchy the upgrade card uses (heading, hairline, content, main action).
func _title(vb: VBoxContainer, text: String) -> void:
	var l := Kit.label(text, Kit.font_head(), 32 if _screen=="menu" else 20, Kit.C_GOLD, false)
	# a dark contour keeps the gold wordmark off the painted branches underneath
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.04, 0.92))
	l.add_theme_constant_override("outline_size", 2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(l)
	if _screen != "menu":
		vb.add_child(Kit.hrule(0))
		return
	var sub := Kit.label("ХРАНИТЕЛЬ МИРОВОГО ДРЕВА", Kit.font_mono(), 12,
		Kit.C_MUTED.lightened(0.25), false)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)
	vb.add_child(Kit.hrule(0))

## A wrapping text block with a bounded height. RichTextLabel keeps a small
## minimum size (a plain autowrap Label reports the whole text as its minimum
## height and would stretch the panel past the window).
func _wrapped(font: Font, size_px: int, col: Color, min_h: float) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = false
	r.fit_content = false
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.add_theme_font_override("normal_font", font)
	r.add_theme_font_size_override("normal_font_size", size_px)
	r.add_theme_color_override("default_color", col)
	r.custom_minimum_size = Vector2(0, min_h)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return r

# ----------------------------------------------------------------- menu
## S7: the heraldic crest sits ABOVE the wordmark — the one large accent of the
## title screen, on the painted glade, not another framed plate.
func _crest(vb: VBoxContainer) -> void:
	var tex: Texture2D = Grove.texture(Grove.CREST)
	if tex == null:
		return
	var cr := TextureRect.new()
	cr.texture = tex
	cr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cr.custom_minimum_size = Vector2(0, 64)
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(cr)

## A menu button from the same console family: the main action is the lit carved
## rail, the rest are the painted scroll banners — no six identical frames.
func _grove_button(b: Button, primary: bool, height: float = 44.0) -> void:
	if b == null:
		return
	var styles := Kit.WorldTheme.call_styles(height) if primary else Kit.WorldTheme.button_styles()
	for state in styles:
		b.add_theme_stylebox_override(state,styles[state])
	for state in ["font_color","font_hover_color","font_pressed_color"]:
		b.add_theme_color_override(state,Kit.C_BG if primary else Kit.C_PAPER)
	b.add_theme_font_size_override("font_size",17 if primary else 16)

func _build_menu(vb: VBoxContainer) -> void:
	_crest(vb)
	_title(vb, "ИГГДРАСИЛЬ")
	if can_continue:
		var resume := Kit.button("Продолжить игру", Vector2(0,44),true)
		_grove_button(resume,true)
		resume.pressed.connect(func(): continue_requested.emit())
		vb.add_child(resume)
	var btn_new := Kit.button("Новая игра", Vector2(0, 44))
	btn_new.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_new.pressed.connect(func() -> void: open("maps"))
	_grove_button(btn_new, not can_continue)
	vb.add_child(btn_new)
	var expedition := Kit.button("Экспедиции", Vector2(0, 42))
	expedition.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	expedition.tooltip_text = "Отдельный поход: пять полей, выбор фракций и вериг"
	_grove_button(expedition, false)
	expedition.pressed.connect(func() -> void: expedition_requested.emit())
	vb.add_child(expedition)
	var book := Kit.button("Глоссарий",Vector2(0,42))
	book.pressed.connect(func(): open("glossary"))
	vb.add_child(book)
	var btn_settings := Kit.button("Настройки", Vector2(0, 40))
	btn_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_settings.pressed.connect(func() -> void: open("settings"))
	vb.add_child(btn_settings)
	var btn_exit := Kit.button("Выход", Vector2(0, 44))
	btn_exit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_exit.pressed.connect(func() -> void: exit_requested.emit())
	_grove_button(btn_exit, false)
	vb.add_child(btn_exit)
	if _viewport_size().y < 560:
		vb.add_theme_constant_override("separation",5)
		for node in vb.get_children():
			if node is Button or node is TextureRect:
				node.custom_minimum_size.y = 35
	if _viewport_size().y < 500:
		vb.add_theme_constant_override("separation",3)
		for node in vb.get_children():
			if node is Button or node is TextureRect:
				node.custom_minimum_size.y = 28

## Localised string with an in-code fallback (the sim's own Russian value).
func _l10n(key: String, fallback: String) -> String:
	var tr := L10n.t(key)
	if tr != key:
		return tr
	return fallback

# ----------------------------------------------------------------- settings
func _build_settings(vb: VBoxContainer) -> void:
	_title(vb, "Настройки")
	if _settings == null:
		_settings = SettingsStore.new()
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 30)
	vb.add_child(columns)
	var sections := [
		{"audio": ["master", "music", "sfx", "ambience", "interface", "ui_sounds"], "controls": ["zoom_step", "invert_pan"]},
		{"graphics": ["effects_level", "show_grid", "show_fps"], "effects": ["shot_effects", "range_hint"], "interface": ["notices"]},
	]
	for groups in sections:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 6)
		columns.add_child(col)
		for section in groups:
			col.add_child(Kit.label(SettingsStore.GROUP_LABELS[section].to_upper(), Kit.font_head(), 13, Kit.C_GOLD, false))
			for key in groups[section]:
				_setting_row(col, section, key)
	var actions := HBoxContainer.new()
	vb.add_child(actions)
	var tutorial := Kit.button("Повторить обучение",Vector2(0,40))
	tutorial.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tutorial.pressed.connect(func(): onboarding_requested.emit())
	actions.add_child(tutorial)
	if perf_hud != null:
		var perf := Kit.button("FPS • REC" if perf_hud._perf_log.recording else "Диагностика FPS", Vector2(0,40))
		perf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		perf.pressed.connect(func() -> void:
			perf_status = ""
			open("performance"))
		actions.add_child(perf)
	var btn_back := Kit.button("Назад", Vector2(0, 40))
	btn_back.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	btn_back.pressed.connect(func() -> void: open("menu"))
	actions.add_child(btn_back)

func _setting_row(col: VBoxContainer, section: String, key: String) -> void:
	var spec: Dictionary = SettingsStore.SPEC[section][key]
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 38
	col.add_child(row)
	var caption := Kit.label(spec.label, Kit.font_body(), 14, Kit.C_PAPER, false)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.tooltip_text = spec.help
	row.add_child(caption)
	if spec.has("options"):
		var options: Array = spec.options
		var quality := Kit.button(options[_settings.get_int(section,key)],Vector2(142,32))
		quality.pressed.connect(func() -> void:
			var next := (int(_settings.get_int(section,key)) + 1) % options.size()
			_settings.apply(section,key,next)
			quality.text = options[next])
		row.add_child(quality)
	elif spec.type == "bool":
		var cb := Kit.button("",Vector2(66,32))
		cb.toggle_mode = true
		cb.toggled.connect(func(on: bool): cb.text = "✓ Вкл" if on else "Выкл")
		cb.text = "Выкл"
		cb.button_pressed = _settings.get_bool(section, key)
		cb.pressed.connect(_apply_bool.bind(section, key))
		row.add_child(cb)
	else:
		var slider := HSlider.new()
		Kit.WorldTheme.tune_slider(slider)
		slider.custom_minimum_size.x = 118
		slider.min_value = spec.min
		slider.max_value = spec.max
		slider.step = spec.step
		slider.value = _settings.get_float(section, key)
		var number := Kit.label("%d%%" % roundi(100 * slider.value), Kit.font_mono(), 13, Kit.C_GOLD, false)
		number.custom_minimum_size.x = 40
		slider.value_changed.connect(func(v: float) -> void:
			number.text = "%d%%" % roundi(v * 100)
			_apply_num(section, key, v))
		row.add_child(slider)
		row.add_child(number)

func _apply_bool(sec: String, key: String) -> void:
	if _settings == null:
		return
	var cur: bool = _settings.get_bool(sec, key)
	_settings.apply(sec, key, not cur)
	_after_apply()

func _apply_num(sec: String, key: String, v: float) -> void:
	if _settings == null:
		return
	if String(_settings.SPEC.get(sec, {}).get(key, {}).get("type", "")) == "int":
		_settings.apply(sec, key, int(round(v)))
	else:
		_settings.apply(sec, key, v)
	_after_apply()

## Push audio settings into the AudioEngine autoload after any change (Phase D).
func _after_apply() -> void:
	var eng = get_node_or_null("/root/AudioEngine")
	if eng != null and eng.has_method("apply_settings") and _settings != null:
		eng.apply_settings(_settings)

# Stable entry points for scenes, callbacks and tests.
func _maps_panel_size() -> Vector2: return MenuMaps._maps_panel_size(self)
func _apply_cover() -> void: return MenuMaps._apply_cover(self)
func _build_maps(vb: VBoxContainer) -> void: return MenuMaps._build_maps(self, vb)
func select_map(id: String) -> void: return MenuMaps.select_map(self, id)
func _set_mode(mode: String) -> void: return MenuMaps._set_mode(self, mode)
func _start() -> void: return MenuMaps._start(self)
func _update_preview_text() -> void: return MenuMaps._update_preview_text(self)
func _maps_module(): return MenuMaps._maps_module(self)
func _page_icon(tex: Texture2D, width: int) -> TextureRect: return MenuJournal._page_icon(self, tex, width)
func _journal_page(vb: VBoxContainer) -> void: return MenuJournal._journal_page(self, vb)
func _portrait_mark(icon: TextureRect, kind: String) -> void: return MenuJournal._portrait_mark(self, icon, kind)
func _turn_page(branch: int, relic: int) -> void: return MenuJournal._turn_page(self, branch, relic)
func _branches(vb: VBoxContainer) -> void: return MenuJournal._branches(self, vb)

func _build_performance(vb: VBoxContainer) -> void:
	_title(vb, "Диагностика FPS")
	var recorder = perf_hud._perf_log
	var active: bool = recorder.recording
	vb.add_child(Kit.label("В логе есть модель телефона и замеры боя. Отправка только вручную.", Kit.font_body(), 16, Kit.C_PAPER, false))
	var hint := "REC • Вернитесь в бой для записи просадки" if active else "Новая запись заменит предыдущий лог."
	vb.add_child(Kit.label(hint, Kit.font_body(), 16, Kit.C_GOLD, false))
	var toggle := Kit.button("Остановить запись" if active else "Начать запись", Vector2(0,44))
	toggle.pressed.connect(func() -> void:
		perf_status = ""
		if recorder.recording:
			recorder.stop(perf_hud)
		else:
			recorder.start(perf_hud)
		open("performance"))
	vb.add_child(toggle)
	if not active and FileAccess.file_exists(recorder.PATH):
		var save := Kit.button("Сохранить в Загрузки", Vector2(0,44))
		save.pressed.connect(func() -> void:
			perf_status = recorder.export_log()
			if perf_status.is_empty():
				perf_status = "Не удалось сохранить. Попробуйте скопировать лог."
			open("performance"))
		vb.add_child(save)
		if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
			var copy := Kit.button("Скопировать лог или фрагмент с просадкой", Vector2(0,44))
			copy.pressed.connect(func() -> void:
				DisplayServer.clipboard_set(recorder.excerpt(FileAccess.get_file_as_string(recorder.PATH)))
				perf_status = "Скопировано в буфер обмена"
				open("performance"))
			vb.add_child(copy)
	if not perf_status.is_empty() or recorder.failed:
		vb.add_child(Kit.label(perf_status if not perf_status.is_empty() else "Ошибка записи. Проверьте свободное место.", Kit.font_body(), 16, Kit.C_GOLD, false))
	var btn := Kit.button("Назад", Vector2(0,40))
	btn.pressed.connect(back)
	vb.add_child(btn)
