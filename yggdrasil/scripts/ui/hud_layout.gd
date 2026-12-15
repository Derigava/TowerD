extends RefCounted

static func _build_palette(hud) -> void:
	for b in hud._faction_tabs:
		(b as Button).queue_free()
	hud._faction_tabs.clear()
	hud._factions = hud._catalog_factions()
	if hud._active_faction >= hud._factions.size():
		hud._active_faction = 0
	for i in range(hud._factions.size()):
		var tb = Button.new()
		tb.text = String(hud._factions[i]["name"])
		tb.toggle_mode = true
		tb.mouse_filter = Control.MOUSE_FILTER_STOP
		tb.add_theme_stylebox_override("normal", hud.WorldTheme.tab_style(false, false))
		tb.add_theme_stylebox_override("hover", hud.WorldTheme.tab_style(false, true))
		tb.add_theme_stylebox_override("pressed", hud.WorldTheme.tab_style(true, false))
		tb.add_theme_stylebox_override("hover_pressed", hud.WorldTheme.tab_style(true, false))
		tb.add_theme_stylebox_override("focus", hud.WorldTheme.button_styles()["focus"])
		# S7 calm navigation: idle tabs are ink on the navy band (one dim
		# baseline), the active one alone wears the lit carved rail.
		tb.add_theme_color_override("font_color", hud.C_MUTED.lightened(0.30))
		tb.add_theme_color_override("font_hover_color", hud.C_PAPER)
		tb.add_theme_color_override("font_pressed_color", hud.C_TURQ)
		tb.add_theme_font_size_override("font_size", 13)
		tb.pressed.connect(hud._select_faction.bind(i))
		hud.add_child(tb)
		hud._faction_tabs.append(tb)
	# The active faction must LOOK active from the first frame: the caption
	# already names it, so the tab plate has to agree with the caption.
	for i in range(hud._faction_tabs.size()):
		if i == hud._active_faction:
			(hud._faction_tabs[i] as Button).button_pressed = true
	_rebuild_tower_buttons(hud)

static func _select_faction(hud, idx: int) -> void:
	if idx < 0 or idx >= hud._factions.size():
		return
	hud._active_faction = idx
	for i in range(hud._faction_tabs.size()):
		(hud._faction_tabs[i] as Button).button_pressed = (i == idx)
	_rebuild_tower_buttons(hud)
	_relayout(hud)
	hud.queue_redraw()

static func _rebuild_tower_buttons(hud) -> void:
	hud._reset_palette_drag()
	for d in hud._palette:
		(d["button"] as Button).queue_free()
	hud._palette.clear()
	if not hud._ok() or hud._factions.is_empty():
		return
	var types = hud._types()
	var ids: Array = hud._factions[hud._active_faction]["ids"]
	for id in ids:
		var sid = String(id)
		var info: Dictionary = types.get(sid, {})
		var b = Button.new()
		b.tooltip_text = String(info.get("description", ""))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(150, hud.TOWER_BTN_H)
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		# S6 card family: a gold hairline when buyable, a turquoise double line
		# when chosen, a silent dim plate when it is not affordable.
		b.add_theme_stylebox_override("normal", hud.WorldTheme.card_style(false, true))
		b.add_theme_stylebox_override("hover", hud.WorldTheme.card_style(false, true, true))
		b.add_theme_stylebox_override("pressed", hud.WorldTheme.card_style(true, true))
		b.add_theme_stylebox_override("hover_pressed", hud.WorldTheme.card_style(true, true))
		b.add_theme_stylebox_override("disabled", hud.WorldTheme.card_style(false, false))
		b.add_theme_stylebox_override("focus", hud.WorldTheme.button_styles()["focus"])
		var engraving = TextureRect.new()
		engraving.name = "Etching"
		engraving.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		engraving.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		engraving.texture = hud.Spells.texture("tower/"+sid)
		engraving.mouse_filter = Control.MOUSE_FILTER_IGNORE
		engraving.modulate = Color(1,0.88,0.65,0.46)
		var gl = Label.new()
		gl.text = hud._type_glyph(sid)
		hud._ovf(gl, hud._font_head, 22, hud._role_color(sid))
		gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		gl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(gl)
		# Настоящая иконка вместо буквы — только для трёх карт Легиона и только
		# когда текстура действительно прочиталась: иначе остаётся глиф.
		var icon: TextureRect = null
		var icon_path = String(hud.SHOP_ICONS.get(sid, ""))
		if icon_path != "":
			var tex = hud._shop_icon(icon_path)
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
		hud._ovf(nl, hud._font_body, 16, hud.C_PAPER)
		nl.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.07, 0.95))
		nl.add_theme_constant_override("outline_size", 0)
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(nl)
		var cl = Label.new()
		cl.text = "%d материи" % int(info.get("cost", 0))
		hud._ovf(cl, hud._font_mono, 13, hud.C_MATTER)
		# a dark contour keeps the gold price readable on the carved tile
		cl.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.07, 0.95))
		cl.add_theme_constant_override("outline_size", 3)
		cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(cl)
		b.pressed.connect(hud._on_palette.bind(sid))
		b.gui_input.connect(hud._on_palette_gui.bind(sid, b))
		hud.add_child(b)
		hud._palette.append({"id": sid, "button": b, "name_label": nl, "cost_label": cl, "glyph": gl, "icon": icon})

# ==========================================================================
# layout
# ==========================================================================
static func _relayout(hud) -> void:
	# The viewport (or a sized Control parent) is the authority, so early calls
	# (set_notice, dialogs, action panel) never land at (0,0) or off-screen.
	var target = hud.get_viewport_rect().size
	var par = hud.get_parent()
	if par is Control and (par as Control).size.x > 1.0:
		target = (par as Control).size
	hud._W = target.x
	hud._H = target.y
	if abs(hud.size.x - hud._W) > 0.5 or abs(hud.size.y - hud._H) > 0.5:
		hud.size = Vector2(hud._W, hud._H)
	hud.position = Vector2.ZERO
	var W = hud._W
	var H = hud._H
	_sync_board_size(hud)

	# The fitted base view lives in the board band between the two KPI bars;
	# _clamp_view() then applies the user's bounded zoom/pan on top of it.
	var vp = _board_viewport(hud)
	var avail_w = vp.size.x - 2.0 * hud.PAD
	var avail_h = vp.size.y - 2.0 * hud.PAD
	hud._base_cell = max(floor(min(avail_w / float(hud._bw), avail_h / float(hud._bh))), 8.0)
	var base_board = Vector2(hud._base_cell * hud._bw, hud._base_cell * hud._bh)
	hud._base_origin = vp.position + (vp.size - base_board) * 0.5
	_clamp_view(hud)

	hud._place_topbar(W)
	hud._place_wave_strip(W)
	hud._place_palette(W, H)
	hud._place_overlays(W, H)
	hud.queue_redraw()

static func _place_wave_strip(hud, W: float) -> void:
	# leave room on the left for the enemy glyph drawn in the strip
	var extra = 0.0
	if hud._btn_bag != null and hud._btn_bag.visible:
		extra += 86.0
	if hud._btn_mirror_axis != null and hud._btn_mirror_axis.visible:
		extra += 86.0
	hud._epoch_slots = hud.WeatherArt.count(hud)
	var marks: float = hud._epoch_slots*hud.WeatherArt.SLOT
	extra += marks
	hud._lbl_wave_preview.position = Vector2(hud.PAD + 30.0 + marks, hud.TOPBAR_H)
	hud._lbl_wave_preview.size = Vector2(maxf(10.0, W - 2.0 * hud.PAD - 266.0 - extra), hud.WAVE_STRIP_H)
	hud._btn_auto.position = Vector2(W - hud.PAD - 110, hud.TOPBAR_H + 2)
	hud._btn_roots.position = hud._btn_auto.position - Vector2(118, 0)
	var next_x: float = hud._btn_roots.position.x - 6.0
	if hud._btn_bag != null and hud._btn_bag.visible:
		hud._btn_bag.size = Vector2(80, 34)
		hud._btn_bag.position = Vector2(next_x - 80.0, hud.TOPBAR_H + 2)
		next_x -= 86.0
	if hud._btn_mirror_axis != null and hud._btn_mirror_axis.visible:
		hud._btn_mirror_axis.size = Vector2(80, 34)
		hud._btn_mirror_axis.position = Vector2(next_x - 80.0, hud.TOPBAR_H + 2)
		next_x -= 86.0

static func _place_topbar(hud, W: float) -> void:
	# right-aligned control buttons; reserve their band before the stat blocks
	var bh = 36.0
	var by = (hud.TOPBAR_H - bh) / 2.0
	var specs = [
		[hud._btn_wave, 118.0], [hud._btn_speed, 48.0], [hud._btn_pause, 88.0 if W < 900 else 110.0], [hud._btn_mode, 106.0], [hud._btn_reset, 78.0], [hud._btn_menu, 72.0],
	]
	var gap = 5.0 if W < 1024 else 10.0
	var btn_total = gap * float(specs.size() - 1)
	for s in specs:
		btn_total += float(s[1])
	var buttons_left: float = W - hud.PAD - btn_total
	var x = W - hud.PAD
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
	var mark_right = hud.PAD + 56.0          # S7: reserved band for the crest emblem
	var room = maxf(0.0, buttons_left - 10.0 - mark_right)
	var mat_w = hud._stat_block_w(_widest_mat_lines(hud))
	var wave_w = hud._stat_block_w(_widest_wave_lines(hud))
	var show_wave = room >= mat_w + hud.STAT_GAP + wave_w
	var title_w = _title_w(hud)

	# The wordmark is a luxury: it only keeps its place when both blocks still
	# fit beside it at full size. Otherwise health/material/wave win the width.
	var with_title = room - title_w - 10.0
	var show_title = title_w > 0.0 and with_title >= mat_w + hud.STAT_GAP + wave_w
	hud._lbl_title.visible = show_title
	var chips_left = mark_right
	if show_title:
		hud._lbl_title.position = Vector2(mark_right, 0.0)
		hud._lbl_title.size = Vector2(title_w + 2.0, hud.TOPBAR_H)
		chips_left = mark_right + title_w + 10.0

	# Two blocks side by side; the wave block degrades to hidden only when the
	# band is too narrow for both (below 960×540), never by silently clipping.
	var span = maxf(0.0, buttons_left - 10.0 - chips_left)
	hud._lbl_mat.position = Vector2(chips_left + hud.STAT_PAD, hud.STAT_Y)
	hud._lbl_mat.size = Vector2(maxf(24.0, mat_w - 2.0 * hud.STAT_PAD), hud.STAT_H)
	if show_wave:
		hud._lbl_wave.position = Vector2(chips_left + mat_w + hud.STAT_GAP + hud.STAT_PAD, hud.STAT_Y)
		hud._lbl_wave.size = Vector2(maxf(24.0, wave_w - 2.0 * hud.STAT_PAD), hud.STAT_H)
		hud._lbl_wave.visible = true
	else:
		# tight band: health/resource line takes the remainder, wave chip hides
		hud._lbl_mat.size = Vector2(maxf(24.0, span - 2.0 * hud.STAT_PAD), hud.STAT_H)
		hud._lbl_wave.visible = false

## Width the topbar wordmark needs at its own font and size (0 when absent).
static func _title_w(hud) -> float:
	if hud._lbl_title == null or hud._font_head == null:
		return 0.0
	var fs: int = hud._lbl_title.get_theme_font_size("font_size")
	return hud._font_head.get_string_size(hud._lbl_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x

## Width one stat block needs, chip plate included.
static func _stat_block_w(hud, lines: Array) -> float:
	var w = 0.0
	for line in lines:
		w = maxf(w, hud._font_mono.get_string_size(String(line), HORIZONTAL_ALIGNMENT_LEFT, -1, hud.STAT_FONT).x)
	return w + 2.0 * hud.STAT_PAD

## Widest material/integrity pair the bar must survive: 5-digit material (the
## documented cap) and the maximum integrity twice.
static func _widest_mat_lines(hud) -> Array:
	var cap = maxi(1, int(hud._sim_const("MAX_INTEGRITY", 20)))
	var digits = maxi(2, str(cap).length())
	var big = "9".repeat(digits)
	return ["МАТЕРИЯ " + "0".repeat(5), "ЦЕЛОСТНОСТЬ %s/%s" % [big, big]]

## Widest wave/phase pair: the campaign goal and the longest phase caption.
static func _widest_wave_lines(hud) -> Array:
	var goal = maxi(1, int(hud._sim_const("CAMPAIGN_WAVES", 50)))
	var wave = "ВОЛНА %d/%d" % [goal, goal]
	var phase = ""
	for ph in ["prep", "active", "win", "loss"]:
		var t = hud._phase_label(ph)
		if t.length() > phase.length():
			phase = t
	return [wave, phase]

static func _place_palette(hud, W: float, H: float) -> void:
	var y0 = H - hud.PALETTE_H
	var span = W-2*hud.PAD
	var n = hud._faction_tabs.size()
	if n>0:
		var tw = (span - (n-1)*4)/n
		for i in n:
			var tb: Button = hud._faction_tabs[i]
			tb.text = "Стихии" if tw < 150 and hud._factions[i]["name"] == "Элементалисты" else hud._factions[i]["name"]
			tb.add_theme_font_size_override("font_size",13 if tw<125 else 15)
			tb.position = Vector2(hud.PAD+i*(tw+4),y0+9)
			tb.size = Vector2(tw,32)
	if hud._palette.is_empty():
		return
	var m = hud._palette.size()
	var gapp = 10.0
	var bw = floorf((span-gapp*(m-1))/m)
	var x = hud.PAD
	var by = y0+49.0
	for d in hud._palette:
		var b: Button = d["button"]
		if d == hud._palette.back():
			bw = W-hud.PAD-x
		b.size = Vector2(bw, hud.TOWER_BTN_H)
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
			ic.size = Vector2(hud.SHOP_ICON_PX, hud.SHOP_ICON_PX)
			ic.position = Vector2(hud.PAD, (hud.TOWER_BTN_H - hud.SHOP_ICON_PX) * 0.5)
			var tx: float = hud.PAD + hud.SHOP_ICON_PX + 8.0
			var tw: float = maxf(24.0, bw - tx - hud.PAD)
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			nl.size = Vector2(tw, hud.TOWER_BTN_H * 0.40)
			nl.position = Vector2(tx, hud.TOWER_BTN_H * 0.14)
			cl.size = Vector2(tw, hud.TOWER_BTN_H * 0.30)
			cl.position = Vector2(tx, hud.TOWER_BTN_H * 0.56)
			gl.visible = false
		else:
			gl.visible = true
			gl.size = Vector2(bw, hud.TOWER_BTN_H * 0.40)
			gl.position = Vector2(0, 0)
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			nl.size = Vector2(bw, hud.TOWER_BTN_H * 0.32)
			nl.position = Vector2(0, hud.TOWER_BTN_H * 0.38)
			cl.size = Vector2(bw, hud.TOWER_BTN_H * 0.28)
			cl.position = Vector2(0, hud.TOWER_BTN_H * 0.70)
		x += bw + gapp

static func _place_overlays(hud, W: float, H: float) -> void:
	if hud._confirm_panel and hud._confirm_panel.visible:
		hud._center(hud._confirm_panel, W, H)
	if hud._end_panel and hud._end_panel.visible:
		hud._center(hud._end_panel, W, H)
	if hud._notice_panel and hud._notice_panel.visible:
		hud._notice_panel.reset_size()
		hud._notice_panel.position = Vector2((W - hud._notice_panel.size.x) / 2.0, hud.TOPBAR_H + hud.WAVE_STRIP_H + 8.0)
	hud._position_action_panel()
	if hud._desc_panel and hud._desc_panel.visible:
		hud._position_palette_desc()

static func _center(hud, node: Control, W: float, H: float) -> void:
	node.reset_size()
	node.position = Vector2((W - node.size.x) / 2.0, (H - node.size.y) / 2.0)

static func _sync_board_size(hud) -> void:
	if hud._ok():
		hud._bw = int(hud.sim.WIDTH)
		hud._bh = int(hud.sim.HEIGHT)

# ==========================================================================
# board view (M4 §3.2): bounded zoom / pan / reset
# ==========================================================================
## The band the board may occupy: below the KPI bars, above the build palette.
## The board is clipped to this band (drawn under the opaque bars), so a
## zoomed/panned board never intrudes on the fixed HUD.
static func _board_viewport(hud) -> Rect2:
	return Rect2(0, hud.TOPBAR_H + hud.WAVE_STRIP_H, hud._W, maxf(0.0, hud._H - hud.TOPBAR_H - hud.WAVE_STRIP_H - hud.PALETTE_H))

## Recompute _cell/_origin/_board from the fitted base + the user's zoom/pan,
## clamping the board so it always covers the band when zoomed and stays centred
## when it fits (camera bounded by the map, §3.2).
static func _fit_inspector_view(hud) -> void:
	if hud.is_inside_tree() and is_equal_approx(hud._view_zoom,1.0):
		_clamp_view(hud)
		hud.queue_redraw()

static func _clamp_view(hud) -> void:
	var vp = _board_viewport(hud)
	hud._cell = maxf(8.0, hud._base_cell * hud._view_zoom)
	if hud._action_panel and hud._action_panel.visible and not hud._panel_dragged and is_equal_approx(hud._view_zoom,1.0):
		# Leave room for the painted canopy and portal beyond the last cell.
		var margin = hud._base_cell*0.62
		vp.position.x += margin
		vp.size.x -= hud._action_panel.size.x+hud.PAD+2*margin
		hud._cell = clampf((vp.size.x-2*hud.PAD)/maxi(1,hud._bw),8.0,hud._cell)
	var bs = Vector2(hud._cell * hud._bw, hud._cell * hud._bh)
	var o = hud._base_origin + hud._view_pan
	if bs.x <= vp.size.x:
		o.x = vp.position.x + (vp.size.x - bs.x) * 0.5
	else:
		o.x = clampf(o.x, vp.end.x - bs.x, vp.position.x)
	if bs.y <= vp.size.y:
		o.y = vp.position.y + (vp.size.y - bs.y) * 0.5
	else:
		o.y = clampf(o.y, vp.end.y - bs.y, vp.position.y)
	hud._origin = o
	hud._view_pan = hud._origin - hud._base_origin
	hud._board = Rect2(hud._origin, bs)

## Zoom about a screen pivot, keeping the world point under it fixed.
static func _zoom_at(hud, pivot: Vector2, factor: float) -> void:
	var world = (pivot - hud._origin) / maxf(1.0, hud._cell)
	var nz: float = clampf(hud._view_zoom * factor, hud.ZOOM_MIN, hud.ZOOM_MAX)
	if is_equal_approx(nz, hud._view_zoom):
		return
	hud._view_zoom = nz
	hud._cell = maxf(8.0, hud._base_cell * hud._view_zoom)
	hud._origin = pivot - world * hud._cell
	hud._view_pan = hud._origin - hud._base_origin
	_clamp_view(hud)
	hud.queue_redraw()

static func _pan_by(hud, delta: Vector2) -> void:
	hud._view_pan += -delta if hud._settings_store.get_bool("controls", "invert_pan") else delta
	_clamp_view(hud)
	hud.queue_redraw()

## Reset the camera to the fitted, centred view (button / empty-space action).
static func _reset_view(hud) -> void:
	hud._view_zoom = 1.0
	hud._view_pan = Vector2.ZERO
	_clamp_view(hud)
	position_action_panel_and_enemy(hud)
	hud.queue_redraw()

static func position_action_panel_and_enemy(hud) -> void:
	if hud._action_panel and hud._action_panel.visible:
		hud._position_action_panel()
	_update_enemy_panel(hud)

# ==========================================================================
# coordinate helpers
# ==========================================================================
static func _cell_center(hud, c: Vector2i) -> Vector2:
	return hud._origin + hud.Placement.point(c) * hud._cell

static func _w2s(hud, v: Vector2) -> Vector2:
	return hud._origin + v * hud._cell

static func _pos_to_cell(hud, p: Vector2) -> Vector2i:
	var world = (p - hud._origin) / hud._cell
	if not hud._ok() or not hud.sim.has_method("route_cells"):
		return Vector2i(world.floor())
	var key = hud.Placement.key(world)
	var best = hud.Placement.RADIUS
	for c in hud.sim.towers:
		var delta = world - hud.Placement.point(c)
		var dist = delta.length()
		if hud._build_type == "" and not hud._drag_on:
			dist = minf(dist,(delta+Vector2(0,0.48*hud.Placement.ART_SCALE)).length())
		if dist < best:
			best = dist
			key = c
	return key

static func _in_board(hud, c: Vector2i) -> bool:
	return Rect2(0,0,hud._bw,hud._bh).has_point(hud.Placement.point(c))

static func _tower_at(hud, c: Vector2i) -> Dictionary:
	if not hud._ok():
		return {}
	return hud.sim.towers.get(c, {})

# ==========================================================================
# enemy inspection (M4 §11.1): tap an enemy in neutral mode for type + statuses
# ==========================================================================
## The enemy nearest the screen point `p`, within a touch-friendly radius.
static func _enemy_at(hud, p: Vector2) -> Dictionary:
	if not hud._ok():
		return {}
	var best: Dictionary = {}
	var best_d: float = maxf(24.0, hud._cell * 0.6)
	for e in hud.sim.enemies:
		var ep = hud._w2s(hud._enemy_draw_pos(e))
		var d = ep.distance_to(p)
		if d <= best_d:
			best_d = d
			best = e
	return best

static func _find_enemy(hud, id: int) -> Dictionary:
	if not hud._ok() or id < 0:
		return {}
	for e in hud.sim.enemies:
		if int(e.get("id", -1)) == id:
			return e
	return {}

## Show the info panel for `e`, keeping its live id so statuses stay current.
static func _inspect_enemy(hud, e: Dictionary) -> void:
	hud._enemy_id = int(e.get("id", -1))
	hud._selected = Vector2i(-1, -1)
	if hud._action_panel:
		hud._action_panel.visible = false
	_update_enemy_panel(hud)
	hud.queue_redraw()

static func _update_enemy_panel(hud) -> void:
	if not hud._enemy_panel:
		return
	var e = hud._find_enemy(hud._enemy_id)
	if e.is_empty() or hud._active_modal() != hud.MODAL_NONE:
		hud._enemy_panel.visible = false
		return
	hud._lbl_enemy.text = hud._enemy_text(e)
	hud._enemy_panel.visible = true
	hud._position_enemy_panel(e)

static func _position_enemy_panel(hud, e: Dictionary) -> void:
	hud._enemy_panel.reset_size()
	var p = hud._w2s(hud._enemy_draw_pos(e))
	var pw = hud._enemy_panel.size.x
	var ph = hud._enemy_panel.size.y
	var x = p.x + hud._cell * 0.6
	if x + pw > hud._W - hud.PAD:
		x = p.x - pw - hud._cell * 0.6
	x = clampf(x, hud.PAD, maxf(hud.PAD, hud._W - pw - hud.PAD))
	var vp = _board_viewport(hud)
	var y = clampf(p.y - ph * 0.5, vp.position.y + 2.0, hud._H - hud.PALETTE_H - ph - 2.0)
	hud._enemy_panel.position = Vector2(x, y)
