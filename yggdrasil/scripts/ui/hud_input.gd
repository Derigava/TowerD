extends RefCounted
# generated module: hud_input.gd

# ==========================================================================
# input
# ==========================================================================
static func notification_cb(_hudr, what: int) -> void:
	if what == _hudr.NOTIFICATION_APPLICATION_FOCUS_OUT or what == _hudr.NOTIFICATION_APPLICATION_PAUSED:
		_hudr._reset_board_gesture()
		_hudr._reset_palette_drag()
		_hudr._panel_drag_active = false
		if _hudr._supply_mode != "":
			_hudr._cancel_supply_mode(true)
			_hudr.set_notice("Выбор припаса отменён")
		_hudr._axis_mode = false
		_hudr._axis_pending_a = null

static func _reset_board_gesture(_hudr) -> void:
	_hudr._drag_active = false
	_hudr._drag_moved = false
	_hudr._touches.clear()
	_hudr._pinch_active = false
	_hudr._pinch_dist = -1.0

static func _camera_locked(_hudr) -> bool:
	return _hudr._pal_drag_pressed or _hudr._drag_on or _hudr._supply_mode != "" or _hudr._axis_mode or _hudr._bag_open

static func gui_input_cb(_hudr, event: InputEvent) -> void:
	if _hudr._pal_drag_pressed:
		return  # A second finger must not start a pan, pinch or board tap.
	if event is InputEventMouseButton:
		_hudr._on_mouse_button(event)
		return
	if event is InputEventMouseMotion:
		_hudr._on_mouse_motion(event)
		return
	if event is InputEventScreenTouch:
		_hudr._on_screen_touch(event)
		return
	if event is InputEventScreenDrag:
		_hudr._on_screen_drag(event)
		return



## Mouse + emulated touch (pointing/emulate_mouse_from_touch=true): a press
## that does not travel beyond TAP_SLOP is a tap; further travel pans the board.
static func _on_mouse_button(_hudr, e: InputEventMouseButton) -> void:
	if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
		if not _hudr._camera_locked():
			_hudr._zoom_at(e.position, _hudr._settings_store.get_float("controls", "zoom_step"))
		return
	if e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
		if not _hudr._camera_locked():
			_hudr._zoom_at(e.position, 1.0 / _hudr._settings_store.get_float("controls", "zoom_step"))
		return
	if _hudr._pinch_active:
		return   # two fingers own the view; ignore the emulated mouse stream
	if e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_hudr._suppress_tap = false
			_hudr._drag_active = true
			_hudr._drag_button = e.button_index
			_hudr._drag_moved = false
			_hudr._drag_start = e.position
			_hudr._pointer = e.position
		else:
			var was_left: bool = _hudr._drag_active and _hudr._drag_button == MOUSE_BUTTON_LEFT
			_hudr._drag_active = false
			if was_left and not e.canceled and not _hudr._drag_moved and not _hudr._suppress_tap:
				_hudr._handle_tap(e.position)
		return
	if e.button_index == MOUSE_BUTTON_MIDDLE or e.button_index == MOUSE_BUTTON_RIGHT:
		if e.pressed:
			_hudr._drag_active = true
			_hudr._drag_button = e.button_index
			_hudr._drag_moved = false
			_hudr._drag_start = e.position
		else:
			_hudr._drag_active = false

static func _on_mouse_motion(_hudr, e: InputEventMouseMotion) -> void:
	_hudr._pointer = e.position
	_hudr._update_hover(e.position)
	if _hudr._pinch_active:
		return
	if _hudr._drag_active:
		if not _hudr._drag_moved and e.position.distance_to(_hudr._drag_start) <= _hudr.TAP_SLOP:
			return
		_hudr._drag_moved = true
		if _hudr._camera_locked():
			return
		if _hudr._board_viewport().has_point(_hudr._drag_start):
			_hudr._pan_by(e.relative)

static func _on_screen_touch(_hudr, e: InputEventScreenTouch) -> void:
	if _hudr._camera_locked():
		_hudr._touches.erase(e.index)
		if _hudr._touches.size() < 2:
			_hudr._pinch_active = false
			_hudr._pinch_dist = -1.0
		return
	if e.pressed and not e.canceled:
		if not _hudr._board_viewport().has_point(e.position):
			return
		_hudr._touches[e.index] = e.position
		if _hudr._touches.size() >= 2:
			_hudr._pinch_active = true
			_hudr._pinch_dist = _hudr._two_dist()
			_hudr._drag_active = false
			_hudr._suppress_tap = true
	else:
		_hudr._touches.erase(e.index)
		if _hudr._touches.size() < 2:
			_hudr._pinch_active = false
			_hudr._pinch_dist = -1.0



## Touch drags: a single finger is delivered through the emulated mouse stream
## (panning), so only a two-finger pinch is handled here — this keeps a device
## from panning twice for one finger and keeps pinch and tap from fighting.
static func _on_screen_drag(_hudr, e: InputEventScreenDrag) -> void:
	if _hudr._camera_locked():
		return
	if _hudr._touches.has(e.index):
		_hudr._touches[e.index] = e.position
	if _hudr._touches.size() < 2:
		return
	var d = _hudr._two_dist()
	if _hudr._pinch_dist > 0.0 and d > 0.0:
		_hudr._zoom_at(_hudr._two_mid(), d / _hudr._pinch_dist)
	_hudr._pinch_dist = d
	_hudr._pinch_active = true

static func _two_dist(_hudr) -> float:
	var keys: Array = _hudr._touches.keys()
	if keys.size() < 2:
		return -1.0
	return (_hudr._touches[keys[0]] as Vector2).distance_to(_hudr._touches[keys[1]] as Vector2)

static func _two_mid(_hudr) -> Vector2:
	var keys: Array = _hudr._touches.keys()
	if keys.size() < 2:
		return _hudr._pointer
	return ((_hudr._touches[keys[0]] as Vector2) + (_hudr._touches[keys[1]] as Vector2)) * 0.5

static func _update_hover(_hudr, p: Vector2) -> void:
	var c = _hudr._pos_to_cell(p)
	if c != _hudr._hover:
		_hudr._hover = c
		# live link feedback while choosing a host
		if _hudr._attach_src.x >= 0 and _hudr._in_board(c):
			var err = String(_hudr.sim.attach_error(_hudr._attach_src, c))
			if err == "" and _hudr._tower_at(c).size() > 0:
				_hudr.set_notice("Соединение возможно — нажмите на башню-носитель")
		_hudr.queue_redraw()

static func _handle_tap(_hudr, p: Vector2) -> void:
	var m = _hudr._active_modal()
	if m == _hudr.MODAL_PAUSE and _hudr._mobile and _hudr._board_viewport().has_point(p):
		_hudr._toggle_pause()
		return
	if m != _hudr.MODAL_NONE:
		# confirm / end / pause own the input; their own Buttons handle clicks
		return
	if _hudr._bag_panel != null and _hudr._bag_panel.visible and _hudr._bag_panel.get_rect().has_point(p):
		return
	if _hudr._axis_mode:
		_hudr._handle_axis_tap(p)
		return
	if _hudr._supply_mode != "":
		_hudr._handle_supply_tap(p)
		return
	if _hudr._lbl_wave_preview.visible and _hudr._lbl_wave_preview.get_rect().has_point(p):
		_hudr.set_notice(_hudr._forecast_detail)
		return
	var c = _hudr._pos_to_cell(p)
	if _hudr._attach_src.x >= 0:
		if _hudr._in_board(c):
			_hudr._confirm_attach(c)
		return
	if _hudr._in_board(c) and _hudr._tower_at(c).size() > 0:
		_hudr._select(c)
		return
	if _hudr._build_type != "":
		if _hudr._in_board(c):
			_hudr._do_build(c)
		return
	# neutral mode: a tap on an enemy shows its type + statuses; it never blocks
	# building (that branch is handled above while a build type is selected).
	var e = _hudr._enemy_at(p)
	if not e.is_empty():
		_hudr._inspect_enemy(e)
		return
	_hudr._clear_selection()



# ==========================================================================
# actions (all via sim API)
# ==========================================================================
static func _on_palette(_hudr, id: String) -> void:
	# A drag that ended over the board also fires this button's `pressed`
	# signal; swallow it so a single gesture never buys twice (1.0.1).
	if _hudr._suppress_palette_tap:
		_hudr._suppress_palette_tap = false
		return
	if _hudr._build_type == id:
		_hudr._build_type = ""
		_hudr._hide_palette_desc()
	else:
		_hudr._build_type = id
		if _hudr._mobile:
			_hudr._hover = Vector2i(-1,-1)
		_hudr._clear_selection()
		_hudr._show_palette_desc(id)
		if _hudr._ok():
			var info: Dictionary = _hudr._types().get(id, {})
			_hudr.set_notice("Выбрано: %s (%d материи). Перетащите на поле или выберите свободное место." % [String(info.get("name", id)), int(info.get("cost", 0))])
	_hudr.queue_redraw()



# ==========================================================================
# 1.0.1 — palette pre-purchase description (touch, not hover)
# ==========================================================================
static func _describe(_hudr, id: String) -> String:
	var types = _hudr._types()
	var info: Dictionary = types.get(id, {})
	var lines: Array[String] = []
	lines.append("%s · %d материи" % [String(info.get("name", id)), int(info.get("cost", 0))])
	var role = _hudr._role_of(id)
	if role != "":
		lines.append("Роль: %s" % role)
	var desc = String(info.get("description", ""))
	if desc != "":
		lines.append(desc)
	if _hudr.Talents.DATA.has(id):
		lines.append("%s · %s" % [_hudr.Talents.DATA[id][0],_hudr.Talents.hint(id)])
	else:
		lines.append("Перетащите на поле или выберите свободное место.")
	return "\n".join(lines)

static func _show_palette_desc(_hudr, id: String) -> void:
	if not _hudr._desc_panel or not _hudr._lbl_desc:
		return
	var txt = _hudr._describe(id)
	if _hudr._lbl_desc.text != txt:
		_hudr._lbl_desc.text = txt
		_hudr._desc_panel.reset_size()
	_hudr._desc_panel.visible = _hudr._active_modal() == _hudr.MODAL_NONE
	_hudr._position_palette_desc()

static func _hide_palette_desc(_hudr) -> void:
	if _hudr._desc_panel:
		_hudr._desc_panel.visible = false



## Place the description just above the palette bar, inside the board band and
## clear of the top bar (so it never runs under a fixed element).
static func _position_palette_desc(_hudr) -> void:
	if not _hudr._desc_panel or not _hudr._desc_panel.visible:
		return
	_hudr._desc_panel.reset_size()
	var pw = _hudr._desc_panel.size.x
	var ph = _hudr._desc_panel.size.y
	var x: float = clampf(_hudr.PAD, _hudr.PAD, maxf(_hudr.PAD, _hudr._W - pw - _hudr.PAD))
	var y: float = _hudr._H - _hudr.PALETTE_H - ph - 8.0
	var band_top = _hudr.TOPBAR_H + _hudr.WAVE_STRIP_H
	y = clampf(y, band_top + _hudr.PAD, maxf(band_top + _hudr.PAD, _hudr._H - _hudr.PALETTE_H - ph - 4.0))
	_hudr._desc_panel.position = Vector2(x, y)

static func _do_build(_hudr, c: Vector2i, id: String) -> void:
	if not _hudr._ok():
		return
	# `id` lets a drag & drop place a specific type without disturbing the
	# current palette selection (1.0.1); a plain tap passes nothing.
	var bid = id if id != "" else _hudr._build_type
	if bid == "":
		return
	var ok: bool = _hudr.sim.build(c, bid)
	if ok:
		_hudr.set_notice("Построено: %s" % _hudr._type_name(bid))
		_hudr._sfx("tower_build")
		# Touch has no resting pointer. Clear the floating preview after
		# success, but keep the selection on a rejected spot for retry.
		if _hudr._mobile and id.is_empty():
			_hudr._build_type = ""
			_hudr._hover = Vector2i(-1,-1)
			_hudr._hide_palette_desc()
	else:
		_hudr.set_notice(_hudr._build_message(c, bid))
		_hudr._sfx("ui_error")
	_hudr.refresh()

static func _build_message(_hudr, c: Vector2i, id: String) -> String:
	# New sim exposes build_error(cell,id); M1 sim only has last_error.
	if _hudr.sim.has_method("build_error"):
		var e = String(_hudr.sim.build_error(c, id))
		if e != "":
			return e
	var le = String(_hudr.sim.last_error)
	return le if le != "" else "Нельзя построить здесь"



# ==========================================================================
# 1.0.1 — real drag & drop: palette -> board
# ==========================================================================
## Palette buttons forward their input here. A press that travels past TAP_SLOP
## starts a drag (never a board pan — the button owns the gesture), a release
## over a valid cell builds once, and every ending path clears the drag state so
## no incomplete gesture is ever left dangling.
static func _on_palette_gui(_hudr, ev: InputEvent, sid: String, btn: Button) -> void:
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
	if _hudr._pal_drag_pressed and _hudr._pal_touch_index != index:
		btn.accept_event()
		return
	if touch:
		btn.accept_event()
	if btn.disabled or _hudr._palette_blocked() or ev.is_canceled():
		_hudr._reset_palette_drag()
		btn.accept_event()
		return
	var p = _hudr._pal_gui_pos(btn, ev.position)
	if motion:
		if _hudr._pal_drag_pressed:
			_hudr._move_palette_drag(p, sid)
			if _hudr._drag_on:
				btn.accept_event()
	elif ev.pressed:
		_hudr._reset_board_gesture()
		_hudr._pal_drag_pressed = true
		_hudr._pal_touch_index = index
		_hudr._suppress_palette_tap = false
		_hudr._pdrag_start = p
		_hudr._drag_pos = p
	elif _hudr._pal_drag_pressed:
		_hudr._move_palette_drag(p, sid)  # a quick swipe may only deliver press and release
		if _hudr._drag_on:
			_hudr._end_palette_drag()
			btn.accept_event()
		else:
			_hudr._reset_palette_drag()
			if touch and btn.get_rect().has_point(p):
				_hudr._on_palette(sid)

static func _palette_blocked(_hudr) -> bool:
	return _hudr._active_modal() != _hudr.MODAL_NONE or _hudr._menu_overlay.visible or _hudr._onboarding.visible or (_hudr._expedition_overlay != null and _hudr._expedition_overlay.visible) or _hudr._bag_open or _hudr._supply_mode != "" or _hudr._axis_mode

static func _reset_palette_drag(_hudr) -> void:
	_hudr._pal_drag_pressed = false
	_hudr._pal_touch_index = -1
	_hudr._drag_on = false
	_hudr._drag_type = ""
	_hudr._drag_cell = Vector2i(-1, -1)
	_hudr.queue_redraw()

static func _move_palette_drag(_hudr, p: Vector2, sid: String) -> void:
	_hudr._drag_pos = p
	_hudr._pointer = p
	if not _hudr._drag_on and p.distance_to(_hudr._pdrag_start) > _hudr.TAP_SLOP:
		_hudr._drag_on = true
		_hudr._drag_type = sid
		_hudr._build_type = ""
		_hudr._hide_palette_desc()
		# Closing an inspector at fit would move and rescale the field
		# underneath the finger. Leave it open for this one-shot gesture.
		if not _hudr._action_panel.visible or not is_equal_approx(_hudr._view_zoom, 1.0):
			_hudr._clear_selection()
		_hudr.set_notice("Перетащите «%s» на свободное место" % _hudr._type_name(sid))
	if _hudr._drag_on:
		var covered = _hudr._action_panel.visible and _hudr._action_panel.get_rect().has_point(p)
		_hudr._drag_cell = _hudr._pos_to_cell(p) if not covered and _hudr._board_viewport().has_point(p) else Vector2i(-1, -1)
		_hudr.queue_redraw()



## Map a palette button's LOCAL event position into HUD space (the button owns
## the pointer while pressed, so its local coords stay valid off its rect).
static func _pal_gui_pos(_hudr, btn: Button, local: Vector2) -> Vector2:
	return btn.get_global_position() + local - _hudr.get_global_position()



## Finish a drag: build on a free cell, select an occupied one, otherwise cancel.
static func _end_palette_drag(_hudr) -> void:
	var dropped = _hudr._drag_type
	var cell = _hudr._drag_cell
	var on_board = _hudr._in_board(cell) and dropped != ""
	# Only the real mouse can trigger Button.pressed at the end of a drag.
	_hudr._suppress_palette_tap = _hudr._pal_touch_index < 0
	_hudr._reset_palette_drag()
	if not on_board:
		_hudr.set_notice("Перетаскивание отменено")
		_hudr.queue_redraw()
		return
	if _hudr._ok() and _hudr._tower_at(cell).size() > 0:
		_hudr._select(cell)
		return
	_hudr._do_build(cell, dropped)
	_hudr.queue_redraw()

static func _select(_hudr, c: Vector2i) -> void:
	_hudr._selected = c
	_hudr._build_type = ""
	_hudr._enemy_id = -1
	_hudr._panel_dragged = false      # a fresh selection starts at the auto position
	_hudr._panel_drag_active = false
	if _hudr._enemy_panel:
		_hudr._enemy_panel.visible = false
	_hudr._update_action_panel()
	_hudr.queue_redraw()

static func _clear_selection(_hudr) -> void:
	_hudr._selected = Vector2i(-1, -1)
	_hudr._attach_src = Vector2i(-1, -1)
	_hudr._enemy_id = -1
	_hudr._panel_dragged = false
	_hudr._panel_drag_active = false
	if _hudr._action_panel:
		_hudr._action_panel.visible = false
	if _hudr._enemy_panel:
		_hudr._enemy_panel.visible = false
	_hudr.queue_redraw()
