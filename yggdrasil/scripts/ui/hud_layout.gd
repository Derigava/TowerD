extends RefCounted
# generated module: hud_layout.gd

static func _build_palette(_hudr) -> void:
	for b in _hudr._faction_tabs:
		(b as Button).queue_free()
	_hudr._faction_tabs.clear()
	_hudr._factions = _hudr._catalog_factions()
	if _hudr._active_faction >= _hudr._factions.size():
		_hudr._active_faction = 0
	for i in range(_hudr._factions.size()):
		var tb = Button.new()
		tb.text = String(_hudr._factions[i]["name"])
		tb.toggle_mode = true
		tb.mouse_filter = Control.MOUSE_FILTER_STOP
		tb.add_theme_stylebox_override("normal", _hudr.WorldTheme.tab_style(false, false))
		tb.add_theme_stylebox_override("hover", _hudr.WorldTheme.tab_style(false, true))
		tb.add_theme_stylebox_override("pressed", _hudr.WorldTheme.tab_style(true, false))
		tb.add_theme_stylebox_override("hover_pressed", _hudr.WorldTheme.tab_style(true, false))
		tb.add_theme_stylebox_override("focus", _hudr.WorldTheme.button_styles()["focus"])
		# S7 calm navigation: idle tabs are ink on the navy band (one dim
		# baseline), the active one alone wears the lit carved rail.
		tb.add_theme_color_override("font_color", _hudr.C_MUTED.lightened(0.30))
		tb.add_theme_color_override("font_hover_color", _hudr.C_PAPER)
		tb.add_theme_color_override("font_pressed_color", _hudr.C_TURQ)
		tb.add_theme_font_size_override("font_size", 13)
		tb.pressed.connect(_hudr._select_faction.bind(i))
		_hudr.add_child(tb)
		_hudr._faction_tabs.append(tb)
	# The active faction must LOOK active from the first frame: the caption
	# already names it, so the tab plate has to agree with the caption.
	for i in range(_hudr._faction_tabs.size()):
		if i == _hudr._active_faction:
			(_hudr._faction_tabs[i] as Button).button_pressed = true
	_hudr._rebuild_tower_buttons()

static func _select_faction(_hudr, idx: int) -> void:
	if idx < 0 or idx >= _hudr._factions.size():
		return
	_hudr._active_faction = idx
	for i in range(_hudr._faction_tabs.size()):
		(_hudr._faction_tabs[i] as Button).button_pressed = (i == idx)
	_hudr._rebuild_tower_buttons()
	_hudr._relayout()
	_hudr.queue_redraw()

static func _rebuild_tower_buttons(_hudr) -> void:
	_hudr._reset_palette_drag()
	for d in _hudr._palette:
		(d["button"] as Button).queue_free()
	_hudr._palette.clear()
	if not _hudr._ok() or _hudr._factions.is_empty():
		return
	var types = _hudr._types()
	var ids: Array = _hudr._factions[_hudr._active_faction]["ids"]
	for id in ids:
		var sid = String(id)
		var info: Dictionary = types.get(sid, {})
		var b = Button.new()
		b.tooltip_text = String(info.get("description", ""))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(150, _hudr.TOWER_BTN_H)
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		# S6 card family: a gold hairline when buyable, a turquoise double line
		# when chosen, a silent dim plate when it is not affordable.
		b.add_theme_stylebox_override("normal", _hudr.WorldTheme.card_style(false, true))
		b.add_theme_stylebox_override("hover", _hudr.WorldTheme.card_style(false, true, true))
		b.add_theme_stylebox_override("pressed", _hudr.WorldTheme.card_style(true, true))
		b.add_theme_stylebox_override("hover_pressed", _hudr.WorldTheme.card_style(true, true))
		b.add_theme_stylebox_override("disabled", _hudr.WorldTheme.card_style(false, false))
		b.add_theme_stylebox_override("focus", _hudr.WorldTheme.button_styles()["focus"])
		var engraving = TextureRect.new()
		engraving.name = "Etching"
		engraving.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		engraving.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		engraving.texture = _hudr.Spells.texture("tower/"+sid)
		engraving.mouse_filter = Control.MOUSE_FILTER_IGNORE
		engraving.modulate = Color(1,0.88,0.65,0.46)
		var gl = Label.new()
		gl.text = _hudr._type_glyph(sid)
		_hudr._ovf(gl, _hudr._font_head, 22, _hudr._role_color(sid))
		gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		gl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(gl)
		# Настоящая иконка вместо буквы — только для трёх карт Легиона и только
		# когда текстура действительно прочиталась: иначе остаётся глиф.
		var icon: TextureRect = null
		var icon_path = String(_hudr.SHOP_ICONS.get(sid, ""))
		if icon_path != "":
			var tex = _hudr._shop_icon(icon_path)
			if tex != null:
				icon = TextureRect.new()
				icon.texture = tex
				icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				icon.mouse_filter = Control.MOUSE_FILTER_IGNORE   # клик и drag остаются у кнопки
				b.add_child(icon)
				gl.visible = false                                # глиф живёт как fallback
		b.add_child(engraving)
		var nl = Label.new()
		nl.text = String(info.get("name", sid))
		_hudr._ovf(nl, _hudr._font_body, 16, _hudr.C_PAPER)
		nl.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.07, 0.95))
		nl.add_theme_constant_override("outline_size", 0)
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(nl)
		var cl = Label.new()
		cl.text = "%d материи" % int(info.get("cost", 0))
		_hudr._ovf(cl, _hudr._font_mono, 13, _hudr.C_MATTER)
		# a dark contour keeps the gold price readable on the carved tile
		cl.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.07, 0.95))
		cl.add_theme_constant_override("outline_size", 3)
		cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(cl)
		b.pressed.connect(_hudr._on_palette.bind(sid))
		b.gui_input.connect(_hudr._on_palette_gui.bind(sid, b))
		_hudr.add_child(b)
		_hudr._palette.append({"id": sid, "button": b, "name_label": nl, "cost_label": cl, "glyph": gl, "icon": icon})



# ==========================================================================
# layout
# ==========================================================================
static func _relayout(_hudr) -> void:
	# The viewport (or a sized Control parent) is the authority, so early calls
	# (set_notice, dialogs, action panel) never land at (0,0) or off-screen.
	var target = _hudr.get_viewport_rect().size
	var par = _hudr.get_parent()
	if par is Control and (par as Control).size.x > 1.0:
		target = (par as Control).size
	_hudr._W = target.x
	_hudr._H = target.y
	if abs(_hudr.size.x - _hudr._W) > 0.5 or abs(_hudr.size.y - _hudr._H) > 0.5:
		_hudr.size = Vector2(_hudr._W, _hudr._H)
	_hudr.position = Vector2.ZERO
	var W = _hudr._W
	var H = _hudr._H
	_hudr._sync_board_size()

	# The fitted base view lives in the board band between the two KPI bars;
	# _clamp_view() then applies the user's bounded zoom/pan on top of it.
	var vp = _hudr._board_viewport()
	var avail_w = vp.size.x - 2.0 * _hudr.PAD
	var avail_h = vp.size.y - 2.0 * _hudr.PAD
	_hudr._base_cell = max(floor(min(avail_w / float(_hudr._bw), avail_h / float(_hudr._bh))), 8.0)
	var base_board = Vector2(_hudr._base_cell * _hudr._bw, _hudr._base_cell * _hudr._bh)
	_hudr._base_origin = vp.position + (vp.size - base_board) * 0.5
	_hudr._clamp_view()

	_hudr._place_topbar(W)
	_hudr._place_wave_strip(W)
	_hudr._place_palette(W, H)
	_hudr._place_overlays(W, H)
	_hudr.queue_redraw()

static func _place_wave_strip(_hudr, W: float) -> void:
	# leave room on the left for the enemy glyph drawn in the strip
	var extra = 0.0
	if _hudr._btn_bag != null and _hudr._btn_bag.visible:
		extra += 86.0
	if _hudr._btn_mirror_axis != null and _hudr._btn_mirror_axis.visible:
		extra += 86.0
	_hudr._lbl_wave_preview.position = Vector2(_hudr.PAD + 30.0, _hudr.TOPBAR_H)
	_hudr._lbl_wave_preview.size = Vector2(maxf(10.0, W - 2.0 * _hudr.PAD - 266.0 - extra), _hudr.WAVE_STRIP_H)
	_hudr._btn_auto.position = Vector2(W - _hudr.PAD - 110, _hudr.TOPBAR_H + 2)
	_hudr._btn_roots.position = _hudr._btn_auto.position - Vector2(118, 0)
	var next_x: float = _hudr._btn_roots.position.x - 6.0
	if _hudr._btn_bag != null and _hudr._btn_bag.visible:
		_hudr._btn_bag.size = Vector2(80, 34)
		_hudr._btn_bag.position = Vector2(next_x - 80.0, _hudr.TOPBAR_H + 2)
		next_x -= 86.0
	if _hudr._btn_mirror_axis != null and _hudr._btn_mirror_axis.visible:
		_hudr._btn_mirror_axis.size = Vector2(80, 34)
		_hudr._btn_mirror_axis.position = Vector2(next_x - 80.0, _hudr.TOPBAR_H + 2)
		next_x -= 86.0

static func _place_topbar(_hudr, W: float) -> void:
	# right-aligned control buttons; reserve their band before the stat blocks
	var bh = 36.0
	var by = (_hudr.TOPBAR_H - bh) / 2.0
	var specs = [
		[_hudr._btn_wave, 118.0], [_hudr._btn_speed, 48.0], [_hudr._btn_pause, 88.0 if W < 900 else 110.0], [_hudr._btn_mode, 106.0], [_hudr._btn_reset, 78.0], [_hudr._btn_menu, 72.0],
	]
	var gap = 5.0 if W < 1024 else 10.0
	var btn_total = gap * float(specs.size() - 1)
	for s in specs:
		btn_total += float(s[1])
	var buttons_left: float = W - _hudr.PAD - btn_total
	var x = W - _hudr.PAD
	for s in specs:
		var b: Button = s[0]
		var w: float = s[1]
		b.size = Vector2(w, bh)
		b.position = Vector2(x - w, by)
		x -= w + gap

	# --- stat blocks (two lines each; see the STAT_* contract above) ----------
	# Blocks are sized from the WIDEST text they can ever hold (five-digit
	# material, the highest integrity, the campaign goal, the longest phase
	# word), so live numbers can never clip a line between relayouts.
	var mark_right = _hudr.PAD + 56.0          # S7: reserved band for the crest emblem
	var room = maxf(0.0, buttons_left - 10.0 - mark_right)
	var mat_w = _hudr._stat_block_w(_hudr._widest_mat_lines())
	var wave_w = _hudr._stat_block_w(_hudr._widest_wave_lines())
	var show_wave = room >= mat_w + _hudr.STAT_GAP + wave_w
	var title_w = _hudr._title_w()

	# The wordmark is a luxury: it only keeps its place when both blocks still
	# fit beside it at full size. Otherwise health/material/wave win the width.
	var with_title = room - title_w - 10.0
	var show_title = title_w > 0.0 and with_title >= mat_w + _hudr.STAT_GAP + wave_w
	_hudr._lbl_title.visible = show_title
	var chips_left = mark_right
	if show_title:
		_hudr._lbl_title.position = Vector2(mark_right, 0.0)
		_hudr._lbl_title.size = Vector2(title_w + 2.0, _hudr.TOPBAR_H)
		chips_left = mark_right + title_w + 10.0

	# Two blocks side by side; the wave block degrades to hidden only when the
	# band is too narrow for both (below 960×540), never by silently clipping.
	var span = maxf(0.0, buttons_left - 10.0 - chips_left)
	_hudr._lbl_mat.position = Vector2(chips_left + _hudr.STAT_PAD, _hudr.STAT_Y)
	_hudr._lbl_mat.size = Vector2(maxf(24.0, mat_w - 2.0 * _hudr.STAT_PAD), _hudr.STAT_H)
	if show_wave:
		_hudr._lbl_wave.position = Vector2(chips_left + mat_w + _hudr.STAT_GAP + _hudr.STAT_PAD, _hudr.STAT_Y)
		_hudr._lbl_wave.size = Vector2(maxf(24.0, wave_w - 2.0 * _hudr.STAT_PAD), _hudr.STAT_H)
		_hudr._lbl_wave.visible = true
	else:
		# tight band: health/resource line takes the remainder, wave chip hides
		_hudr._lbl_mat.size = Vector2(maxf(24.0, span - 2.0 * _hudr.STAT_PAD), _hudr.STAT_H)
		_hudr._lbl_wave.visible = false



## Width the topbar wordmark needs at its own font and size (0 when absent).
static func _title_w(_hudr) -> float:
	if _hudr._lbl_title == null or _hudr._font_head == null:
		return 0.0
	var fs: int = _hudr._lbl_title.get_theme_font_size("font_size")
	return _hudr._font_head.get_string_size(_hudr._lbl_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x



## Width one stat block needs, chip plate included.
static func _stat_block_w(_hudr, lines: Array) -> float:
	var w = 0.0
	for line in lines:
		w = maxf(w, _hudr._font_mono.get_string_size(String(line), HORIZONTAL_ALIGNMENT_LEFT, -1, _hudr.STAT_FONT).x)
	return w + 2.0 * _hudr.STAT_PAD



## Widest material/integrity pair the bar must survive: 5-digit material (the
## documented cap) and the maximum integrity twice.
static func _widest_mat_lines(_hudr) -> Array:
	var cap = maxi(1, int(_hudr._sim_const("MAX_INTEGRITY", 20)))
	var digits = maxi(2, str(cap).length())
	var big = "9".repeat(digits)
	return ["МАТЕРИЯ " + "0".repeat(5), "ЦЕЛОСТНОСТЬ %s/%s" % [big, big]]



## Widest wave/phase pair: the campaign goal and the longest phase caption.
static func _widest_wave_lines(_hudr) -> Array:
	var goal = maxi(1, int(_hudr._sim_const("CAMPAIGN_WAVES", 50)))
	var wave = "ВОЛНА %d/%d" % [goal, goal]
	var phase = ""
	for ph in ["prep", "active", "win", "loss"]:
		var t = _hudr._phase_label(ph)
		if t.length() > phase.length():
			phase = t
	return [wave, phase]

static func _place_palette(_hudr, W: float, H: float) -> void:
	var y0 = H - _hudr.PALETTE_H
	var span = W-2*_hudr.PAD
	var n = _hudr._faction_tabs.size()
	if n>0:
		var tw = (span - (n-1)*4)/n
		for i in n:
			var tb: Button = _hudr._faction_tabs[i]
			tb.text = "Стихии" if tw < 150 and _hudr._factions[i]["name"] == "Элементалисты" else _hudr._factions[i]["name"]
			tb.add_theme_font_size_override("font_size",13 if tw<125 else 15)
			tb.position = Vector2(_hudr.PAD+i*(tw+4),y0+9)
			tb.size = Vector2(tw,32)
	if _hudr._palette.is_empty():
		return
	var m = _hudr._palette.size()
	var gapp = 10.0
	var bw = floorf((span-gapp*(m-1))/m)
	var x = _hudr.PAD
	var by = y0+49.0
	for d in _hudr._palette:
		var b: Button = d["button"]
		if d == _hudr._palette.back():
			bw = W-_hudr.PAD-x
		b.size = Vector2(bw, _hudr.TOWER_BTN_H)
		b.position = Vector2(x, by)
		var seal = b.get_node("Etching") as TextureRect
		seal.visible = bw>=290 and d.icon!=null
		seal.position = Vector2(bw-71,4)
		seal.size = Vector2(60,60)
		var gl: Label = d["glyph"]
		var nl: Label = d["name_label"]
		var cl: Label = d["cost_label"]
		var ic: TextureRect = d.get("icon", null)
		if ic != null:
			# Карта с иконкой: картинка 40×40 слева по центру по вертикали,
			# название и цена — колонкой справа, ни одна пара не пересекается
			# (высота карты 66 px: иконка 13..53, текст 9..36 и 37..57).
			ic.visible = true
			ic.size = Vector2(_hudr.SHOP_ICON_PX, _hudr.SHOP_ICON_PX)
			ic.position = Vector2(_hudr.PAD, (_hudr.TOWER_BTN_H - _hudr.SHOP_ICON_PX) * 0.5)
			var tx: float = _hudr.PAD + _hudr.SHOP_ICON_PX + 8.0
			var tw: float = maxf(24.0, bw - tx - _hudr.PAD)
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			nl.size = Vector2(tw, _hudr.TOWER_BTN_H * 0.40)
			nl.position = Vector2(tx, _hudr.TOWER_BTN_H * 0.14)
			cl.size = Vector2(tw, _hudr.TOWER_BTN_H * 0.30)
			cl.position = Vector2(tx, _hudr.TOWER_BTN_H * 0.56)
			gl.visible = false
		else:
			gl.visible = true
			gl.size = Vector2(bw, _hudr.TOWER_BTN_H * 0.40)
			gl.position = Vector2(0, 0)
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			nl.size = Vector2(bw, _hudr.TOWER_BTN_H * 0.32)
			nl.position = Vector2(0, _hudr.TOWER_BTN_H * 0.38)
			cl.size = Vector2(bw, _hudr.TOWER_BTN_H * 0.28)
			cl.position = Vector2(0, _hudr.TOWER_BTN_H * 0.70)
		x += bw + gapp

static func _place_overlays(_hudr, W: float, H: float) -> void:
	if _hudr._confirm_panel and _hudr._confirm_panel.visible:
		_hudr._center(_hudr._confirm_panel, W, H)
	if _hudr._end_panel and _hudr._end_panel.visible:
		_hudr._center(_hudr._end_panel, W, H)
	if _hudr._notice_panel and _hudr._notice_panel.visible:
		_hudr._notice_panel.reset_size()
		_hudr._notice_panel.position = Vector2((W - _hudr._notice_panel.size.x) / 2.0, _hudr.TOPBAR_H + _hudr.WAVE_STRIP_H + 8.0)
	_hudr._position_action_panel()
	if _hudr._desc_panel and _hudr._desc_panel.visible:
		_hudr._position_palette_desc()

static func _center(_hudr, node: Control, W: float, H: float) -> void:
	node.reset_size()
	node.position = Vector2((W - node.size.x) / 2.0, (H - node.size.y) / 2.0)

static func _sync_board_size(_hudr) -> void:
	if _hudr._ok():
		_hudr._bw = int(_hudr.sim.WIDTH)
		_hudr._bh = int(_hudr.sim.HEIGHT)



# ==========================================================================
# board view (M4 §3.2): bounded zoom / pan / reset
# ==========================================================================
## The band the board may occupy: below the KPI bars, above the build palette.
## The board is clipped to this band (drawn under the opaque bars), so a
## zoomed/panned board never intrudes on the fixed HUD.
static func _board_viewport(_hudr) -> Rect2:
	return Rect2(0, _hudr.TOPBAR_H + _hudr.WAVE_STRIP_H, _hudr._W, maxf(0.0, _hudr._H - _hudr.TOPBAR_H - _hudr.WAVE_STRIP_H - _hudr.PALETTE_H))



## Recompute _cell/_origin/_board from the fitted base + the user's zoom/pan,
## clamping the board so it always covers the band when zoomed and stays centred
## when it fits (camera bounded by the map, §3.2).
static func _fit_inspector_view(_hudr) -> void:
	if _hudr.is_inside_tree() and is_equal_approx(_hudr._view_zoom,1.0):
		_hudr._clamp_view()
		_hudr.queue_redraw()

static func _clamp_view(_hudr) -> void:
	var vp = _hudr._board_viewport()
	_hudr._cell = maxf(8.0, _hudr._base_cell * _hudr._view_zoom)
	if _hudr._action_panel and _hudr._action_panel.visible and not _hudr._panel_dragged and is_equal_approx(_hudr._view_zoom,1.0):
		# Leave room for the painted canopy and portal beyond the last cell.
		var margin = _hudr._base_cell*0.62
		vp.position.x += margin
		vp.size.x -= _hudr._action_panel.size.x+_hudr.PAD+2*margin
		_hudr._cell = clampf((vp.size.x-2*_hudr.PAD)/maxi(1,_hudr._bw),8.0,_hudr._cell)
	var bs = Vector2(_hudr._cell * _hudr._bw, _hudr._cell * _hudr._bh)
	var o = _hudr._base_origin + _hudr._view_pan
	if bs.x <= vp.size.x:
		o.x = vp.position.x + (vp.size.x - bs.x) * 0.5
	else:
		o.x = clampf(o.x, vp.end.x - bs.x, vp.position.x)
	if bs.y <= vp.size.y:
		o.y = vp.position.y + (vp.size.y - bs.y) * 0.5
	else:
		o.y = clampf(o.y, vp.end.y - bs.y, vp.position.y)
	_hudr._origin = o
	_hudr._view_pan = _hudr._origin - _hudr._base_origin
	_hudr._board = Rect2(_hudr._origin, bs)



## Zoom about a screen pivot, keeping the world point under it fixed.
static func _zoom_at(_hudr, pivot: Vector2, factor: float) -> void:
	var world = (pivot - _hudr._origin) / maxf(1.0, _hudr._cell)
	var nz: float = clampf(_hudr._view_zoom * factor, _hudr.ZOOM_MIN, _hudr.ZOOM_MAX)
	if is_equal_approx(nz, _hudr._view_zoom):
		return
	_hudr._view_zoom = nz
	_hudr._cell = maxf(8.0, _hudr._base_cell * _hudr._view_zoom)
	_hudr._origin = pivot - world * _hudr._cell
	_hudr._view_pan = _hudr._origin - _hudr._base_origin
	_hudr._clamp_view()
	_hudr.queue_redraw()

static func _pan_by(_hudr, delta: Vector2) -> void:
	_hudr._view_pan += -delta if _hudr._settings_store.get_bool("controls", "invert_pan") else delta
	_hudr._clamp_view()
	_hudr.queue_redraw()



## Reset the camera to the fitted, centred view (button / empty-space action).
static func _reset_view(_hudr) -> void:
	_hudr._view_zoom = 1.0
	_hudr._view_pan = Vector2.ZERO
	_hudr._clamp_view()
	_hudr.position_action_panel_and_enemy()
	_hudr.queue_redraw()

static func position_action_panel_and_enemy(_hudr) -> void:
	if _hudr._action_panel and _hudr._action_panel.visible:
		_hudr._position_action_panel()
	_hudr._update_enemy_panel()



# ==========================================================================
# coordinate helpers
# ==========================================================================
static func _cell_center(_hudr, c: Vector2i) -> Vector2:
	return _hudr._origin + _hudr.Placement.point(c) * _hudr._cell

static func _w2s(_hudr, v: Vector2) -> Vector2:
	return _hudr._origin + v * _hudr._cell

static func _pos_to_cell(_hudr, p: Vector2) -> Vector2i:
	var world = (p - _hudr._origin) / _hudr._cell
	if not _hudr._ok() or not _hudr.sim.has_method("route_cells"):
		return Vector2i(world.floor())
	var key = _hudr.Placement.key(world)
	var best = _hudr.Placement.RADIUS
	for c in _hudr.sim.towers:
		var delta = world - _hudr.Placement.point(c)
		var dist = delta.length()
		if _hudr._build_type == "" and not _hudr._drag_on:
			dist = minf(dist,(delta+Vector2(0,0.48*_hudr.Placement.ART_SCALE)).length())
		if dist < best:
			best = dist
			key = c
	return key

static func _in_board(_hudr, c: Vector2i) -> bool:
	return Rect2(0,0,_hudr._bw,_hudr._bh).has_point(_hudr.Placement.point(c))

static func _tower_at(_hudr, c: Vector2i) -> Dictionary:
	if not _hudr._ok():
		return {}
	return _hudr.sim.towers.get(c, {})



# ==========================================================================
# enemy inspection (M4 §11.1): tap an enemy in neutral mode for type + statuses
# ==========================================================================
## The enemy nearest the screen point `p`, within a touch-friendly radius.
static func _enemy_at(_hudr, p: Vector2) -> Dictionary:
	if not _hudr._ok():
		return {}
	var best: Dictionary = {}
	var best_d: float = maxf(24.0, _hudr._cell * 0.6)
	for e in _hudr.sim.enemies:
		var ep = _hudr._w2s(_hudr._enemy_draw_pos(e))
		var d = ep.distance_to(p)
		if d <= best_d:
			best_d = d
			best = e
	return best

static func _find_enemy(_hudr, id: int) -> Dictionary:
	if not _hudr._ok() or id < 0:
		return {}
	for e in _hudr.sim.enemies:
		if int(e.get("id", -1)) == id:
			return e
	return {}

## Show the info panel for `e`, keeping its live id so statuses stay current.
static func _inspect_enemy(_hudr, e: Dictionary) -> void:
	_hudr._enemy_id = int(e.get("id", -1))
	_hudr._selected = Vector2i(-1, -1)
	if _hudr._action_panel:
		_hudr._action_panel.visible = false
	_hudr._update_enemy_panel()
	_hudr.queue_redraw()

static func _update_enemy_panel(_hudr) -> void:
	if not _hudr._enemy_panel:
		return
	var e = _hudr._find_enemy(_hudr._enemy_id)
	if e.is_empty() or _hudr._active_modal() != _hudr.MODAL_NONE:
		_hudr._enemy_panel.visible = false
		return
	_hudr._lbl_enemy.text = _hudr._enemy_text(e)
	_hudr._enemy_panel.visible = true
	_hudr._position_enemy_panel(e)

static func _position_enemy_panel(_hudr, e: Dictionary) -> void:
	_hudr._enemy_panel.reset_size()
	var p = _hudr._w2s(_hudr._enemy_draw_pos(e))
	var pw = _hudr._enemy_panel.size.x
	var ph = _hudr._enemy_panel.size.y
	var x = p.x + _hudr._cell * 0.6
	if x + pw > _hudr._W - _hudr.PAD:
		x = p.x - pw - _hudr._cell * 0.6
	x = clampf(x, _hudr.PAD, maxf(_hudr.PAD, _hudr._W - pw - _hudr.PAD))
	var vp = _hudr._board_viewport()
	var y = clampf(p.y - ph * 0.5, vp.position.y + 2.0, _hudr._H - _hudr.PALETTE_H - ph - 2.0)
	_hudr._enemy_panel.position = Vector2(x, y)


