extends Control
## Main-menu / map-select / settings overlay (sprint Phase A §4 «Меню», §«Настройки»).
##
## A full-rect Control the HUD owns and shows/hides. It presents three screens:
##   * menu    — Продолжить / Новая игра / Выбор карты / Настройки / Выход
##   * maps    — map selection from the Maps catalog + mode (campaign/endless)
##   * settings— rows built from SettingsStore.rows(), applied immediately
##
## It never mutates the sim directly: it emits signals the HUD routes through the
## public sim API (new_game, mode, reset). Audio changes call AudioEngine.apply_settings.
## Pause on open is the HUD's concern (the overlay is inert on its own).

signal continue_requested
signal new_game_requested(map_id: String, game_mode: String)
signal exit_requested
signal closed
signal onboarding_requested
signal expedition_requested

const Kit := preload("res://scripts/ui/ui_kit.gd")
const Painted := preload("res://scripts/ui/painted_ui.gd")
const Grove := preload("res://scripts/ui/grove_ui.gd")
const SettingsStore := preload("res://scripts/ui/settings_store.gd")
const L10n := preload("res://scripts/ui/l10n.gd")
const MapPreview := preload("res://scripts/ui/map_preview.gd")

const MAPS_PANEL_MAX := Vector2(900.0, 560.0)
const VIEW_MARGIN := 20.0

var _sim = null
var _settings = null
var _screen := "menu"
var _branch := 0
var _relic := 0
var can_continue := true
var _embers := preload("res://scripts/ui/embers.gd").new()
var _mode := "campaign"          ## pending campaign/endless choice for a new game

var _root: VBoxContainer
var _landscape := TextureRect.new()
var _cover: TextureRect = null     ## full-bleed grove illustration (menu only)
var _scrim: TextureRect = null     ## soft veil over the LEFT forest, tree stays lit
# maps screen (S4): catalog-driven rows, separate selection and explicit actions
var _map_buttons: Dictionary = {}   ## map id -> Button row
var _mode_buttons: Dictionary = {}  ## "endless"/"campaign" -> Button
var _selected_map: String = ""
var _preview = null
var _preview_title: Label = null
var _preview_meta: Label = null
var _preview_hint = null
var _preview_route = null
var _map_list: ScrollContainer = null
var _btn_start: Button = null
var _btn_back: Button = null

func _init() -> void:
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
	if _screen != "menu":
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


## The map screen is a two-column panel (catalog list + route preview) that has to
## stay inside the window at both reference resolutions.
func _maps_panel_size() -> Vector2:
	var vp := _viewport_size()
	return Vector2(
		minf(MAPS_PANEL_MAX.x, maxf(320.0, vp.x - VIEW_MARGIN * 2.0)),
		minf(MAPS_PANEL_MAX.y, maxf(280.0, vp.y - VIEW_MARGIN * 2.0)))


## Title screen = illustration; picker and settings = clean board behind.
func _apply_cover() -> void:
	var on := _screen == "menu" and _cover != null and _cover.texture != null
	_landscape.visible = not on
	_embers.visible = on and _screen == "menu" and (_settings == null or _settings.get_int("graphics", "effects_level") > 0)
	if _cover != null:
		_cover.visible = on
	if _scrim != null:
		_scrim.visible = on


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
		"branches":
			_branches(vb)
		"enemies","combos":
			_journal_page(vb)
		"maps":
			_build_maps(vb)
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
	var btn_continue := Kit.button("Продолжить игру", Vector2(0, 44), true)
	btn_continue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grove_button(btn_continue, true)
	btn_continue.pressed.connect(func() -> void: continue_requested.emit())
	btn_continue.visible = can_continue
	vb.add_child(btn_continue)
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
	var book := Kit.button("Шесть ветвей",Vector2(0,40))
	book.pressed.connect(open.bind("branches"))
	vb.add_child(book)
	var archive := HBoxContainer.new()
	archive.add_theme_constant_override("separation",8)
	vb.add_child(archive)
	for key in ["enemies","combos"]:
		var page := Kit.button("Противники" if key=="enemies" else "Комбо",Vector2(0,40))
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.pressed.connect(open.bind(key))
		archive.add_child(page)
	var utility := HBoxContainer.new()
	utility.add_theme_constant_override("separation",8)
	vb.add_child(utility)
	var btn_settings := Kit.button("Настройки", Vector2(0, 40))
	btn_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_settings.pressed.connect(func() -> void: open("settings"))
	utility.add_child(btn_settings)
	var btn_onboarding := Kit.button("Обучение", Vector2(0, 40))
	btn_onboarding.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_onboarding.pressed.connect(func() -> void: onboarding_requested.emit())
	utility.add_child(btn_onboarding)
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
	


# ----------------------------------------------------------------- maps
## Compact, adaptive picker: a scrollable catalog list on the left, a readable
## route preview on the right, then the mode switch and explicit Старт/Назад.
## Rows come from the catalog only — no fixed map count — and picking a row only
## changes the selection + preview; a match starts on «Старт» alone.
func _build_maps(vb: VBoxContainer) -> void:
	var Maps = _maps_module()
	var ids: Array = Maps.ids() if Maps != null else []
	_title(vb, "Выбор карты")

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(body)

	# --- left: catalog list, scrollable so a long catalog is never clipped
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(250, 0)
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	left.add_child(Kit.label("Карты (%d)" % ids.size(), Kit.font_body(), 13, Kit.C_MUTED, false))
	_map_list = ScrollContainer.new()
	_map_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_map_list.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_map_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_map_list)
	var list_vb := VBoxContainer.new()
	list_vb.add_theme_constant_override("separation", 6)
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_list.add_child(list_vb)
	var group := ButtonGroup.new()
	for mid in ids:
		var id := String(mid)
		var m: Dictionary = Maps.find(id)
		var map_name: String = _l10n("map.name." + id, String(m.get("name", id)))
		# Fork maps are an isolated experimental possibility (sprint §2.1): clearly
		# labelled, never the default, so a branching route cannot leak into main play.
		var experimental: bool = String(m.get("kind", "linear")) == "fork"
		var btn := Kit.button(map_name + (" · развилка" if experimental else ""), Vector2(0, 36))
		btn.toggle_mode = true
		btn.button_group = group
		btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.tooltip_text = String(m.get("preview", ""))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_stylebox_override("pressed", Kit.WorldTheme.tab_style(true, false))
		btn.pressed.connect(func(sel = id) -> void: select_map(String(sel)))
		list_vb.add_child(btn)
		_map_buttons[id] = btn

	# --- right: route preview built straight from Maps.routes()
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	_preview_title = Kit.label("", Kit.font_head(), 32 if _screen=="menu" else 20, Kit.C_GOLD, false)
	right.add_child(_preview_title)
	# Secondary text: brighter than C_MUTED and one step larger — the dark muted
	# 11 px line merged with the schema at 960x540.
	_preview_meta = Kit.label("", Kit.font_body(), 13, Kit.C_PAPER, false)
	right.add_child(_preview_meta)
	_preview = MapPreview.new()
	_preview.animate = _settings == null or _settings.get_int("graphics", "effects_level") > 0
	right.add_child(_preview)
	_preview_hint = _wrapped(Kit.font_body(), 13, Kit.C_PAPER, 38.0)
	right.add_child(_preview_hint)
	_preview_route = _wrapped(Kit.font_mono(), 12, Kit.C_MUTED.lightened(0.35), 34.0)
	right.add_child(_preview_route)

	# --- mode choice (sprint §2.2): strictly one of the two
	vb.add_child(Kit.hrule(0))
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	vb.add_child(mode_row)
	mode_row.add_child(Kit.label("Кампания · 50 волн", Kit.font_body(), 13, Kit.C_PAPER, false))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_row.add_child(spacer)
	for pair in [["endless", "Бесконечный"], ["campaign", "Кампания"]]:
		var mode_id := String(pair[0])
		# Selection lives only in button_pressed/pressed, never in the persistent
		# normal style: otherwise the initially selected mode stays gold forever.
		var mb := Kit.button(String(pair[1]), Vector2(150, 36), false)
		mb.toggle_mode = true
		mb.button_pressed = _mode == mode_id
		mb.add_theme_stylebox_override("pressed", Kit.WorldTheme.tab_style(true, false))
		mb.pressed.connect(func(sel = mode_id) -> void: _set_mode(String(sel)))
		mode_row.add_child(mb)
		_mode_buttons[mode_id] = mb

	# --- explicit actions: a match starts only here, «Назад» cancels
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	vb.add_child(actions)
	_btn_start = Kit.button("Старт", Vector2(0, 44), true)
	_grove_button(_btn_start,true)
	_btn_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_start.pressed.connect(_start)
	actions.add_child(_btn_start)
	_btn_back = Kit.button("Назад", Vector2(0, 44))
	_btn_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_back.pressed.connect(func() -> void: open("menu"))
	actions.add_child(_btn_back)

	# Initial selection: keeps the current choice across a resize/rebuild, falls
	# back to the catalog default. Selection only highlights a row and fills the
	# preview — it never starts a match.
	var keep := _selected_map
	_selected_map = ""
	if not ids.is_empty():
		var first := String(Maps.DEFAULT_ID) if ids.has(String(Maps.DEFAULT_ID)) else String(ids[0])
		if keep != "" and _map_buttons.has(keep):
			first = keep
		select_map(first)
	else:
		_preview.load_map("")
		_update_preview_text()


## Highlight one catalog map and re-render the preview. Never emits new_game.
func select_map(id: String) -> void:
	if not _map_buttons.has(id):
		return
	_selected_map = id
	for key in _map_buttons:
		(_map_buttons[key] as Button).button_pressed = String(key) == id
	if _preview != null:
		_preview.load_map(id)
	_update_preview_text()


## Mode switch. Campaign and endless are strictly mutually exclusive: both
## buttons are re-stated from the single `_mode` source of truth.
func _set_mode(mode: String) -> void:
	if mode != "endless" and mode != "campaign":
		return
	_mode = mode
	for key in _mode_buttons:
		(_mode_buttons[key] as Button).button_pressed = String(key) == mode
	_update_preview_text()


## Explicit start: exactly one signal per press, and only while the picker is open.
func _start() -> void:
	if not visible or _selected_map == "" or not _map_buttons.has(_selected_map):
		return
	var map_id := _selected_map
	var mode := _mode
	close()
	new_game_requested.emit(map_id, mode)


func _update_preview_text() -> void:
	if _preview == null or _preview_title == null:
		return
	var Maps = _maps_module()
	if _selected_map == "" or not _preview.is_loaded():
		_preview_title.text = "Нет карт в каталоге"
		_preview_meta.text = ""
		_preview_hint.text = "Каталог карт пуст — выбирать нечего."
		_preview_route.text = ""
		return
	var id := _selected_map
	var st: Dictionary = Maps.stats(id) if Maps != null else {}
	_preview_title.text = _l10n("map.name." + id, _preview.map_name())
	var meta: Array = []
	var diff := String(st.get("difficulty", ""))
	if diff != "":
		meta.append(diff)
	if _preview.is_fork():
		meta.append("развилка, %d рукава" % _preview.arm_count())
	else:
		meta.append("один маршрут")
	var cells := int(st.get("cells", 0))
	if cells > 0:
		meta.append("%d клеток" % cells)
	_preview_meta.text = " · ".join(PackedStringArray(meta))
	_preview_hint.text = _l10n("map.preview." + id, _preview.hint())
	var entry: Vector2i = _preview.start_cell()
	var exit: Vector2i = _preview.end_cell()
	if _preview.is_fork():
		var parts: Array = []
		var lengths: Array = _preview.arm_lengths()
		for i in range(lengths.size()):
			var arm_name := String(Maps.branch_name(i)) if Maps != null else "рукав %d" % (i + 1)
			parts.append("%s %d кл." % [arm_name, int(lengths[i])])
		_preview_route.text = "вход (%d,%d) → выход (%d,%d)\n%s · общий хвост %d кл." % [
			entry.x, entry.y, exit.x, exit.y,
			", ".join(PackedStringArray(parts)), _preview.merge_cells().size()]
	else:
		_preview_route.text = "вход (%d,%d) → выход (%d,%d) · %d клеток" % [
			entry.x, entry.y, exit.x, exit.y, int(st.get("cells", 0))]


func _maps_module():
	if _sim != null and _sim.has_method("get"):
		var sc = _sim.get_script()
		if sc != null:
			var map = (sc.get_script_constant_map() as Dictionary).get("Maps", null)
			if map != null:
				return map
	# fall back to the module by path
	var p := "res://scripts/m2/maps.gd"
	if ResourceLoader.exists(p):
		return load(p)
	return null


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
		{"audio": ["master", "music", "sfx", "ui_sounds"], "controls": ["zoom_step", "invert_pan"]},
		{"graphics": ["show_grid", "show_fps"], "effects": ["shot_effects", "range_hint"], "interface": ["show_wave_strip", "notices"]},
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
	var btn_back := Kit.button("Назад", Vector2(320, 40))
	btn_back.pressed.connect(func() -> void: open("menu"))
	vb.add_child(btn_back)


func _setting_row(col: VBoxContainer, section: String, key: String) -> void:
	var spec: Dictionary = SettingsStore.SPEC[section][key]
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 38
	col.add_child(row)
	var caption := Kit.label(spec.label, Kit.font_body(), 14, Kit.C_PAPER, false)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.tooltip_text = spec.help
	row.add_child(caption)
	if spec.type == "bool":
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


func _cycle_option(sec: String, key: String) -> void:
	if _settings == null:
		return
	var sp: Dictionary = _settings.SPEC.get(sec, {}).get(key, {})
	var opts: Array = sp.get("options", [])
	var cur: int = _settings.get_int(sec, key)
	if opts.size() > 0:
		_settings.apply(sec, key, (cur + 1) % opts.size())
	_after_apply()
	_rebuild()


## Push audio settings into the AudioEngine autoload after any change (Phase D).
func _after_apply() -> void:
	var eng = get_node_or_null("/root/AudioEngine")
	if eng != null and eng.has_method("apply_settings") and _settings != null:
		eng.apply_settings(_settings)

const CodexArt := preload("res://scripts/ui/spell_art.gd")
const Bestiary := preload("res://scripts/ui/bestiary.gd")
const Towers := preload("res://scripts/ui/tower_parts.gd")
const Combos := preload("res://scripts/m2/combos.gd")
const Wardens := preload("res://scripts/m2/wardens.gd")
var journal := preload("res://scripts/discoveries.gd").new()
var enemy_data := []
var sprites := preload("res://scripts/ui/sprite_renderer.gd").new()


func _page_icon(tex: Texture2D, width: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = tex
	icon.custom_minimum_size = Vector2(width,width)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return icon

func _journal_page(vb: VBoxContainer) -> void:
	var recipes := _screen == "combos"
	_title(vb,"Комбо" if recipes else "Противники")
	var sc := ScrollContainer.new()
	var stride := 146 if recipes else 118
	sc.custom_minimum_size.y = maxi(1,floori(minf(_viewport_size().y-180,480)/stride))*stride-8
	sc.get_v_scroll_bar().custom_minimum_size.x = 12
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",8)
	sc.add_child(list)
	var entries := []
	if recipes:
		for code in Combos.TABLE:
			if journal.combos.has(code):
				var data: Array = Combos.TABLE[code]
				entries.append([code,("Великое · " if code in Combos.GREAT else "")+data[0],preload("res://scripts/ui/combo_notes.gd").TEXT[code],data])
	else:
		for foe in enemy_data:
			if journal.enemies.has(foe[0]):
				entries.append(foe)
		for wave in Wardens.NAMES:
			var title: String = Wardens.NAMES[wave]
			if journal.enemies.has(title):
				entries.append([title,title,Wardens.describe(wave)])
	if entries.is_empty():
		var note := Kit.label("Здесь появятся сочетания, которые сработали в бою.\nОткройте особые способности соседних башен." if recipes else "Здесь появятся противники, которых вы встретите на пути к Древу.",Kit.font_body(),17,Kit.C_PAPER)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		note.custom_minimum_size.y = sc.custom_minimum_size.y
		list.add_child(note)
	for entry in entries:
		var panel := PanelContainer.new()
		panel.custom_minimum_size.y = stride-8
		panel.add_theme_stylebox_override("panel",Kit.WorldTheme.surface(Color("33281f"),Color("745631"),Vector2(15,10)))
		list.add_child(panel)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",15)
		panel.add_child(row)
		var key: String = entry[0]
		if recipes:
			row.add_child(_page_icon(CodexArt.texture("combo/"+key),62))
		elif Bestiary.portrait(key)!=null:
			row.add_child(_page_icon(Bestiary.portrait(key),84))
		else:
			var form := "large" if key in Wardens.NAMES.values() else ("small" if key in ["normal","split","parasite"] else "medium")
			var frame := sprites.enemy_walk_frame(form,0.2,"s")
			if frame.has("texture"):
				var atlas := AtlasTexture.new()
				atlas.atlas = frame.texture
				var crop := preload("res://scripts/ui/actor_art.gd").enemy_content(form).grow(9).intersection(Rect2(0,0,256,256))
				atlas.region = Rect2(frame.src.position+crop.position,crop.size)
				var portrait := _page_icon(atlas,76)
				portrait.modulate = Color(1.4,1.32,1.18)
				if form=="large":
					portrait.modulate = Color(1.8,1.28,0.48)
				row.add_child(portrait)
				if form!="large":
					portrait.draw.connect(_portrait_mark.bind(portrait,key))
		var body := VBoxContainer.new()
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(body)
		body.add_child(Kit.label(entry[1],Kit.font_head(),18,Kit.C_GOLD))
		body.add_child(Kit.label(entry[2],Kit.font_body(),15,Kit.C_PAPER))
		var tale := Lore.combo(key) if recipes else Lore.foe(key)
		body.add_child(Kit.label(tale,Kit.font_body(),14,Kit.C_MUTED.lightened(0.14)))
		if recipes:
			var items := HBoxContainer.new()
			body.add_child(items)
			for i in key.length():
				var id: String = Combos.TYPES[key[i]]
				var icon := _page_icon(Towers.part(id),34)
				icon.tooltip_text = _sim.TYPES[id].name
				icon.mouse_filter = Control.MOUSE_FILTER_STOP
				items.add_child(icon)
				if i==0:
					var lead := Kit.label("ведущая",Kit.font_body(),13,Kit.C_GOLD,false)
					lead.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
					items.add_child(lead)
				if i+1<key.length():
					items.add_child(Kit.label(" + ",Kit.font_body(),16,Kit.C_GOLD,false))
			var stats := VBoxContainer.new()
			stats.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_child(stats)
			stats.add_child(Kit.label("Сила %d"%entry[3][3],Kit.font_mono(),13,Kit.C_GOLD,false))
			stats.add_child(Kit.label("%.1f с"%entry[3][1],Kit.font_mono(),13,Kit.C_MUTED,false))
	var back_button := Kit.button("Назад",Vector2(0,40))
	back_button.pressed.connect(back)
	vb.add_child(back_button)

func _portrait_mark(icon: TextureRect, kind: String) -> void:
	var center := icon.size-Vector2(13,13)
	icon.draw_circle(center,12,Color("23170e"))
	icon.draw_circle(center,12,Kit.C_GOLD,false,1,true)
	preload("res://scripts/ui/actor_art.gd").chaos_marker(icon,center,6,kind,Kit.C_PAPER)


const Lore := preload("res://scripts/ui/chronicle.gd")
const Talents := preload("res://scripts/m2/talents.gd")
const Model := preload("res://scripts/ui/chronicle_model.gd")
const Scenes := preload("res://assets/animation/chronicle.png")
const Catalog := preload("res://scripts/sim.gd")

func _turn_page(branch: int, relic: int) -> void:
	_branch = branch
	_relic = relic
	_rebuild()


func _branches(vb: VBoxContainer) -> void:
	_title(vb,"Шесть ветвей")
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(tabs)
	var names := Catalog.FACTIONS.keys()
	for i in names.size():
		var page := Kit.button(names[i],Vector2(0,34),i==_branch)
		page.add_theme_font_size_override("font_size",14 if _viewport_size().x<860 else 16)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.pressed.connect(_turn_page.bind(i,0))
		tabs.add_child(page)

	var family: String = names[_branch]
	var group: Array = Catalog.FACTIONS[family]
	var id: String = group[_relic]
	var small := _viewport_size().y < 595 or _viewport_size().x<875
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = clampf(_viewport_size().y-205,162,432)
	scroll.get_v_scroll_bar().custom_minimum_size.x = 10
	vb.add_child(scroll)
	var spread := HBoxContainer.new()
	spread.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread.add_theme_constant_override("separation",20)
	scroll.add_child(spread)
	var illustration := VBoxContainer.new()
	illustration.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	illustration.size_flags_stretch_ratio = 0.92
	illustration.add_theme_constant_override("separation",10)
	spread.add_child(illustration)
	var art := AtlasTexture.new()
	art.atlas = Scenes
	var region := Scenes.get_size()/Vector2(2,3)
	art.region = Rect2(Vector2(_branch%2,floori(_branch/2.0))*region,region).grow(-3)
	art.filter_clip = true
	var image := TextureRect.new()
	image.texture = art
	image.custom_minimum_size.y = 153 if small else 202
	image.size_flags_vertical = Control.SIZE_EXPAND_FILL
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	illustration.add_child(image)
	illustration.add_child(Kit.label(family,Kit.font_head(),20,Kit.C_GOLD))
	illustration.add_child(Kit.label(Lore.faction(family),Kit.font_body(),15 if small else 17,Kit.C_PAPER))

	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation",6 if small else 9)
	spread.add_child(page)
	var row := HBoxContainer.new()
	page.add_child(row)
	for i in group.size():
		var item := Kit.button("",Vector2(0,42),_relic==i)
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.icon = Towers.part(group[i])
		item.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		item.expand_icon = true
		item.tooltip_text = Catalog.TYPES[group[i]].name
		item.pressed.connect(_turn_page.bind(_branch,i))
		row.add_child(item)
	var model := Model.new(id,_settings==null or _settings.get_int("graphics","effects_level")>0)
	model.custom_minimum_size.y = 64 if small else 112
	model.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(model)
	var nameplate := Kit.label(Catalog.TYPES[id].name,Kit.font_head(),21,Kit.C_GOLD)
	nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(nameplate)
	var entry: Array = Talents.DATA[id]
	page.add_child(Kit.label("%s   ·   %s" % [entry[0],Talents.hint(id)],Kit.font_body(),15 if small else 16,Kit.C_GOLD))
	page.add_child(Kit.label(entry[3],Kit.font_body(),15 if small else 16,Kit.C_PAPER))
	page.add_child(Kit.hrule(0))
	page.add_child(Kit.label(Lore.story(id),Kit.font_body(),15 if small else 17,Kit.C_PAPER))
	var leave := Kit.button("Назад",Vector2(0,40))
	leave.pressed.connect(back)
	vb.add_child(leave)
