extends RefCounted

# ==========================================================================
# input
# ==========================================================================
static func notification_cb(hud, what: int) -> void:
	if what == hud.NOTIFICATION_APPLICATION_FOCUS_OUT or what == hud.NOTIFICATION_APPLICATION_PAUSED:
		_reset_board_gesture(hud)
		_reset_palette_drag(hud)
		hud._panel_drag_active = false
		if hud._supply_mode != "":
			hud._cancel_supply_mode(true)
			hud.set_notice("Выбор припаса отменён")
		hud._axis_mode = false
		hud._axis_pending_a = null

static func _reset_board_gesture(hud) -> void:
	hud._drag_active = false
	hud._drag_moved = false
	hud._touches.clear()
	hud._pinch_active = false
	hud._pinch_dist = -1.0

static func _camera_locked(hud) -> bool:
	return hud._pal_drag_pressed or hud._drag_on or hud._supply_mode != "" or hud._axis_mode or hud._bag_open

static func gui_input_cb(hud, event: InputEvent) -> void:
	if hud._pal_drag_pressed:
		return  # A second finger must not start a pan, pinch or board tap.
	if event is InputEventMouseButton:
		hud._on_mouse_button(event)
		return
	if event is InputEventMouseMotion:
		hud._on_mouse_motion(event)
		return
	if event is InputEventScreenTouch:
		hud._on_screen_touch(event)
		return
	if event is InputEventScreenDrag:
		hud._on_screen_drag(event)
		return

## Mouse + emulated touch (pointing/emulate_mouse_from_touch=true): a press
## that does not travel beyond TAP_SLOP is a tap; further travel pans the board.
static func _on_mouse_button(hud, e: InputEventMouseButton) -> void:
	if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
		if not _camera_locked(hud):
			hud._zoom_at(e.position, hud._settings_store.get_float("controls", "zoom_step"))
		return
	if e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
		if not _camera_locked(hud):
			hud._zoom_at(e.position, 1.0 / hud._settings_store.get_float("controls", "zoom_step"))
		return
	if hud._pinch_active:
		return   # two fingers own the view; ignore the emulated mouse stream
	if e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			hud._suppress_tap = false
			hud._drag_active = true
			hud._drag_button = e.button_index
			hud._drag_moved = false
			hud._drag_start = e.position
			hud._pointer = e.position
		else:
			var was_left: bool = hud._drag_active and hud._drag_button == MOUSE_BUTTON_LEFT
			hud._drag_active = false
			if was_left and not e.canceled and not hud._drag_moved and not hud._suppress_tap:
				hud._handle_tap(e.position)
		return
	if e.button_index == MOUSE_BUTTON_MIDDLE or e.button_index == MOUSE_BUTTON_RIGHT:
		if e.pressed:
			hud._drag_active = true
			hud._drag_button = e.button_index
			hud._drag_moved = false
			hud._drag_start = e.position
		else:
			hud._drag_active = false

static func _on_mouse_motion(hud, e: InputEventMouseMotion) -> void:
	hud._pointer = e.position
	hud._update_hover(e.position)
	if hud._pinch_active:
		return
	if hud._drag_active:
		if not hud._drag_moved and e.position.distance_to(hud._drag_start) <= hud.TAP_SLOP:
			return
		hud._drag_moved = true
		if _camera_locked(hud):
			return
		if hud._board_viewport().has_point(hud._drag_start):
			hud._pan_by(e.relative)

static func _on_screen_touch(hud, e: InputEventScreenTouch) -> void:
	if _camera_locked(hud):
		hud._touches.erase(e.index)
		if hud._touches.size() < 2:
			hud._pinch_active = false
			hud._pinch_dist = -1.0
		return
	if e.pressed and not e.canceled:
		if not hud._board_viewport().has_point(e.position):
			return
		hud._touches[e.index] = e.position
		if hud._touches.size() >= 2:
			hud._pinch_active = true
			hud._pinch_dist = _two_dist(hud)
			hud._drag_active = false
			hud._suppress_tap = true
	else:
		hud._touches.erase(e.index)
		if hud._touches.size() < 2:
			hud._pinch_active = false
			hud._pinch_dist = -1.0

## Touch drags: a single finger is delivered through the emulated mouse stream
## (panning), so only a two-finger pinch is handled here — this keeps a device
## from panning twice for one finger and keeps pinch and tap from fighting.
static func _on_screen_drag(hud, e: InputEventScreenDrag) -> void:
	if _camera_locked(hud):
		return
	if hud._touches.has(e.index):
		hud._touches[e.index] = e.position
	if hud._touches.size() < 2:
		return
	var d = _two_dist(hud)
	if hud._pinch_dist > 0.0 and d > 0.0:
		hud._zoom_at(_two_mid(hud), d / hud._pinch_dist)
	hud._pinch_dist = d
	hud._pinch_active = true

static func _two_dist(hud) -> float:
	var keys: Array = hud._touches.keys()
	if keys.size() < 2:
		return -1.0
	return (hud._touches[keys[0]] as Vector2).distance_to(hud._touches[keys[1]] as Vector2)

static func _two_mid(hud) -> Vector2:
	var keys: Array = hud._touches.keys()
	if keys.size() < 2:
		return hud._pointer
	return ((hud._touches[keys[0]] as Vector2) + (hud._touches[keys[1]] as Vector2)) * 0.5

static func _update_hover(hud, p: Vector2) -> void:
	var c = hud._pos_to_cell(p)
	if c != hud._hover:
		hud._hover = c
		# live link feedback while choosing a host
		if hud._attach_src.x >= 0 and hud._in_board(c):
			var err = String(hud.sim.attach_error(hud._attach_src, c))
			if err == "" and hud._tower_at(c).size() > 0:
				hud.set_notice("Соединение возможно — нажмите на башню-носитель")
		hud.queue_redraw()

static func _handle_tap(hud, p: Vector2) -> void:
	var m = hud._active_modal()
	if m == hud.MODAL_PAUSE and hud._mobile and hud._board_viewport().has_point(p):
		hud._toggle_pause()
		return
	if m != hud.MODAL_NONE:
		# confirm / end / pause own the input; their own Buttons handle clicks
		return
	if hud._bag_panel != null and hud._bag_panel.visible and hud._bag_panel.get_rect().has_point(p):
		return
	if hud._axis_mode:
		hud._handle_axis_tap(p)
		return
	if hud._supply_mode != "":
		hud._handle_supply_tap(p)
		return
	if hud.WeatherArt.inspect_epoch(hud,p): return
	if hud._lbl_wave_preview.visible and hud._lbl_wave_preview.get_rect().has_point(p):
		hud.set_notice(hud._forecast_detail)
		return
	var c = hud._pos_to_cell(p)
	if hud._attach_src.x >= 0:
		if hud._in_board(c):
			hud._confirm_attach(c)
		return
	if hud._in_board(c) and hud._tower_at(c).size() > 0:
		hud._select(c)
		return
	if hud._build_type != "":
		if hud._in_board(c):
			hud._do_build(c)
		return
	# neutral mode: a tap on an enemy shows its type + statuses; it never blocks
	# building (that branch is handled above while a build type is selected).
	var e = hud._enemy_at(p)
	if not e.is_empty():
		hud._inspect_enemy(e)
		return
	_clear_selection(hud)

# ==========================================================================
# actions (all via sim API)
# ==========================================================================
static func _on_palette(hud, id: String) -> void:
	# A drag that ended over the board also fires this button's `pressed`
	# signal; swallow it so a single gesture never buys twice (1.0.1).
	if hud._suppress_palette_tap:
		hud._suppress_palette_tap = false
		return
	if hud._build_type == id:
		hud._build_type = ""
		_hide_palette_desc(hud)
	else:
		hud._build_type = id
		if hud._mobile:
			hud._hover = Vector2i(-1,-1)
		_clear_selection(hud)
		hud._show_palette_desc(id)
		if hud._ok():
			var info: Dictionary = hud._types().get(id, {})
			hud.set_notice("Выбрано: %s (%d материи). Перетащите на поле или выберите свободное место." % [String(info.get("name", id)), int(info.get("cost", 0))])
	hud.queue_redraw()

# ==========================================================================
# 1.0.1 — palette pre-purchase description (touch, not hover)
# ==========================================================================
static func _describe(hud, id: String) -> String:
	var types = hud._types()
	var info: Dictionary = types.get(id, {})
	var lines: Array[String] = []
	lines.append("%s · %d материи" % [String(info.get("name", id)), int(info.get("cost", 0))])
	var role = hud._role_of(id)
	if role != "":
		lines.append("Роль: %s" % role)
	var desc = String(info.get("description", ""))
	if desc != "":
		lines.append(desc)
	if hud.Talents.DATA.has(id):
		lines.append("%s · %s" % [hud.Talents.DATA[id][0],hud.Talents.hint(id)])
	else:
		lines.append("Перетащите на поле или выберите свободное место.")
	return "\n".join(lines)

static func _show_palette_desc(hud, id: String) -> void:
	if not hud._desc_panel or not hud._lbl_desc:
		return
	var txt = hud._describe(id)
	if hud._lbl_desc.text != txt:
		hud._lbl_desc.text = txt
		hud._desc_panel.reset_size()
	hud._desc_panel.visible = hud._active_modal() == hud.MODAL_NONE
	_position_palette_desc(hud)

static func _hide_palette_desc(hud) -> void:
	if hud._desc_panel:
		hud._desc_panel.visible = false

## Place the description just above the palette bar, inside the board band and
## clear of the top bar (so it never runs under a fixed element).
static func _position_palette_desc(hud) -> void:
	if not hud._desc_panel or not hud._desc_panel.visible:
		return
	hud._desc_panel.reset_size()
	var pw = hud._desc_panel.size.x
	var ph = hud._desc_panel.size.y
	var x: float = clampf(hud.PAD, hud.PAD, maxf(hud.PAD, hud._W - pw - hud.PAD))
	var y: float = hud._H - hud.PALETTE_H - ph - 8.0
	var band_top = hud.TOPBAR_H + hud.WAVE_STRIP_H
	y = clampf(y, band_top + hud.PAD, maxf(band_top + hud.PAD, hud._H - hud.PALETTE_H - ph - 4.0))
	hud._desc_panel.position = Vector2(x, y)

static func _do_build(hud, c: Vector2i, id: String) -> void:
	if not hud._ok():
		return
	# `id` lets a drag & drop place a specific type without disturbing the
	# current palette selection (1.0.1); a plain tap passes nothing.
	var bid = id if id != "" else hud._build_type
	if bid == "":
		return
	var ok: bool = hud.sim.build(c, bid)
	if ok:
		hud.set_notice("Построено: %s" % hud._type_name(bid))
		hud._sfx("tower_build")
		# Touch has no resting pointer. Clear the floating preview after
		# success, but keep the selection on a rejected spot for retry.
		if hud._mobile and id.is_empty():
			hud._build_type = ""
			hud._hover = Vector2i(-1,-1)
			_hide_palette_desc(hud)
	else:
		hud.set_notice(hud._build_message(c, bid))
		hud._sfx("ui_error")
	hud.refresh()

static func _build_message(hud, c: Vector2i, id: String) -> String:
	# New sim exposes build_error(cell,id); M1 sim only has last_error.
	if hud.sim.has_method("build_error"):
		var e = String(hud.sim.build_error(c, id))
		if e != "":
			return e
	var le = String(hud.sim.last_error)
	return le if le != "" else "Нельзя построить здесь"

# ==========================================================================
# 1.0.1 — real drag & drop: palette -> board
# ==========================================================================
## Palette buttons forward their input here. A press that travels past TAP_SLOP
## starts a drag (never a board pan — the button owns the gesture), a release
## over a valid cell builds once, and every ending path clears the drag state so
## no incomplete gesture is ever left dangling.
static func _on_palette_gui(hud, ev: InputEvent, sid: String, btn: Button) -> void:
	# Godot sends an emulated mouse event *before* the first finger's event,
	# but none for other fingers. Use the captured touch stream for every card.
	var touch = ev is InputEventScreenTouch or ev is InputEventScreenDrag
	if ev is InputEventMouse and ev.device == InputEvent.DEVICE_ID_EMULATION:
		btn.accept_event()
		return
	var motion = ev is InputEventScreenDrag or ev is InputEventMouseMotion
	if not motion and not touch and not (ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	var index: int = ev.index if touch else -1
	if hud._pal_drag_pressed and hud._pal_touch_index != index:
		btn.accept_event()
		return
	if touch:
		btn.accept_event()
	if btn.disabled or _palette_blocked(hud) or ev.is_canceled():
		_reset_palette_drag(hud)
		btn.accept_event()
		return
	var p = hud._pal_gui_pos(btn, ev.position)
	if motion:
		if hud._pal_drag_pressed:
			hud._move_palette_drag(p, sid)
			if hud._drag_on:
				btn.accept_event()
	elif ev.pressed:
		_reset_board_gesture(hud)
		hud._pal_drag_pressed = true
		hud._pal_touch_index = index
		hud._suppress_palette_tap = false
		hud._pdrag_start = p
		hud._drag_pos = p
	elif hud._pal_drag_pressed:
		hud._move_palette_drag(p, sid)  # a quick swipe may only deliver press and release
		if hud._drag_on:
			_end_palette_drag(hud)
			btn.accept_event()
		else:
			_reset_palette_drag(hud)
			if touch and btn.get_rect().has_point(p):
				hud._on_palette(sid)

static func _palette_blocked(hud) -> bool:
	return hud._active_modal() != hud.MODAL_NONE or hud._menu_overlay.visible or hud._onboarding.visible or (hud._expedition_overlay != null and hud._expedition_overlay.visible) or hud._bag_open or hud._supply_mode != "" or hud._axis_mode

static func _reset_palette_drag(hud) -> void:
	hud._pal_drag_pressed = false
	hud._pal_touch_index = -1
	hud._drag_on = false
	hud._drag_type = ""
	hud._drag_cell = Vector2i(-1, -1)
	hud.queue_redraw()

static func _move_palette_drag(hud, p: Vector2, sid: String) -> void:
	hud._drag_pos = p
	hud._pointer = p
	if not hud._drag_on and p.distance_to(hud._pdrag_start) > hud.TAP_SLOP:
		hud._drag_on = true
		hud._drag_type = sid
		hud._build_type = ""
		_hide_palette_desc(hud)
		# Closing an inspector at fit would move and rescale the field
		# underneath the finger. Leave it open for this one-shot gesture.
		if not hud._action_panel.visible or not is_equal_approx(hud._view_zoom, 1.0):
			_clear_selection(hud)
		hud.set_notice("Перетащите «%s» на свободное место" % hud._type_name(sid))
	if hud._drag_on:
		var covered = hud._action_panel.visible and hud._action_panel.get_rect().has_point(p)
		hud._drag_cell = hud._pos_to_cell(p) if not covered and hud._board_viewport().has_point(p) else Vector2i(-1, -1)
		hud.queue_redraw()

## Map a palette button's LOCAL event position into HUD space (the button owns
## the pointer while pressed, so its local coords stay valid off its rect).
static func _pal_gui_pos(hud, btn: Button, local: Vector2) -> Vector2:
	return btn.get_global_position() + local - hud.get_global_position()

## Finish a drag: build on a free cell, select an occupied one, otherwise cancel.
static func _end_palette_drag(hud) -> void:
	var dropped = hud._drag_type
	var cell = hud._drag_cell
	var on_board = hud._in_board(cell) and dropped != ""
	# Only the real mouse can trigger Button.pressed at the end of a drag.
	hud._suppress_palette_tap = hud._pal_touch_index < 0
	_reset_palette_drag(hud)
	if not on_board:
		hud.set_notice("Перетаскивание отменено")
		hud.queue_redraw()
		return
	if hud._ok() and hud._tower_at(cell).size() > 0:
		hud._select(cell)
		return
	hud._do_build(cell, dropped)
	hud.queue_redraw()

static func _select(hud, c: Vector2i) -> void:
	hud._selected = c
	hud._build_type = ""
	hud._enemy_id = -1
	hud._panel_dragged = false      # a fresh selection starts at the auto position
	hud._panel_drag_active = false
	if hud._enemy_panel:
		hud._enemy_panel.visible = false
	hud._update_action_panel()
	hud.queue_redraw()

static func _clear_selection(hud) -> void:
	hud._selected = Vector2i(-1, -1)
	hud._attach_src = Vector2i(-1, -1)
	hud._enemy_id = -1
	hud._panel_dragged = false
	hud._panel_drag_active = false
	if hud._action_panel:
		hud._action_panel.visible = false
	if hud._enemy_panel:
		hud._enemy_panel.visible = false
	hud.queue_redraw()
