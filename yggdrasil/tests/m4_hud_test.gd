extends SceneTree
## Headless harness for the M4 mobile UX gates (scripts/hud.gd, GDD §3.2 / §11).
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m4_hud_test.gd
##
## Covers the M4 HUD contract:
##   * limited board zoom (mouse wheel / touch pinch) and panning (drag), with
##     the HUD stationary — only the board view moves;
##   * selection taps and pan/pinch gestures never conflict (tap-slop);
##   * view reset returns to the fitted, centred board;
##   * at any zoom/pan the on-screen cell under a point matches the drawn cell
##     (round-trip through the real scripts/sim.gd, not a mock);
##   * the board is clipped to its viewport band between the KPI bars, so a
##     zoomed/panned board never escapes into the HUD;
##   * a neutral-mode tap on an enemy reveals its type + live statuses and does
##     not interfere with building;
##   * a touch-readable wave preview line exists (text, not a hover tooltip);
##   * layout at 16:9 and wide screens keeps the modals from overlapping.
##


const Hud := preload("res://scripts/hud.gd")
const Sim := preload("res://scripts/sim.gd")

var _pass: int = 0
var _fail: int = 0
var _tmp_idx: int = 0
var _tmp_paths: Array = []

func _initialize() -> void:
	call_deferred("_run")

func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)

func eq(a, b, msg: String) -> void:
	ok(a == b, "%s (got %s, want %s)" % [msg, str(a), str(b)])

func _tmp_settings() -> String:
	var p := "res://tests/.tmp_m4_hud_%d.cfg" % _tmp_idx
	_tmp_idx += 1
	_tmp_paths.append(p)
	DirAccess.remove_absolute(p)
	return p

## HUD inside a Control of an explicit size so window sizes are deterministic.
func _mk_hud_sized(s, w: float, h: float) -> Control:
	var holder := Control.new()
	holder.size = Vector2(w, h)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var hud: Control = Hud.new()
	hud.settings_path = _tmp_settings()
	holder.add_child(hud)
	hud.bind(s)
	hud._relayout()
	return hud

func _run() -> void:
	test_zoom_and_pan_limits()
	test_hud_stationary_under_view_change()
	test_reset_view()
	test_backdrop_follows_board_view()
	test_cell_coordinate_roundtrip()
	test_tap_vs_drag_no_conflict()
	test_pinch_zoom_vs_tap()
	test_wheel_zoom_at_pointer()
	test_board_clipped_to_viewport()
	test_enemy_inspection_neutral()
	test_enemy_inspection_does_not_block_building()
	test_enemy_inspection_statuses()
	test_enemy_panel_closed_on_modal()
	test_wave_preview_is_visible_text()
	test_layout_16_9_and_wide()
	test_m2_attack_shot_feedback()
	for p in _tmp_paths:
		DirAccess.remove_absolute(p)
	print("m4_hud_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- helpers
func _fresh(material: int = 100000) -> Object:
	var s = Sim.new()
	s.material = material
	return s

func _mouse_button(index: int, pressed: bool, at: Vector2) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = index
	e.pressed = pressed
	e.position = at
	if pressed:
		e.button_mask = _mask_for(index)
	return e

func _mask_for(index: int) -> int:
	match index:
		MOUSE_BUTTON_LEFT: return MOUSE_BUTTON_MASK_LEFT
		MOUSE_BUTTON_RIGHT: return MOUSE_BUTTON_MASK_RIGHT
		MOUSE_BUTTON_MIDDLE: return MOUSE_BUTTON_MASK_MIDDLE
	return 0

func _mouse_motion(at: Vector2, rel: Vector2, held: int = 0) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.relative = rel
	e.button_mask = held
	return e

func _touch(index: int, pressed: bool, at: Vector2) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.pressed = pressed
	e.position = at
	return e

func _touch_drag(index: int, at: Vector2, rel: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = at
	e.relative = rel
	return e

## Drive a full single-finger pan via emulated mouse events (as on device with
## pointing/emulate_mouse_from_touch=true): press -> several motions -> release.
func _drag_pan(hud: Control, from: Vector2, to: Vector2) -> void:
	hud._gui_input(_mouse_button(MOUSE_BUTTON_LEFT, true, from))
	var steps := 6
	for i in range(1, steps + 1):
		hud._gui_input(_mouse_motion(from.lerp(to, float(i) / steps), (to - from) / float(steps), MOUSE_BUTTON_MASK_LEFT))
	hud._gui_input(_mouse_button(MOUSE_BUTTON_LEFT, false, to))

# ---------------------------------------------------------------- view
func test_zoom_and_pan_limits() -> void:
	var s = _fresh()
	var hud = _mk_hud_sized(s, 1152, 648)
	eq(hud._view_zoom, 1.0, "default zoom is the fitted view")
	eq(hud._view_pan, Vector2.ZERO, "default view is not panned")
	# zoom in very hard: capped
	for i in range(40):
		hud._zoom_at(Vector2(576, 300), Hud.ZOOM_STEP)
	ok(hud._view_zoom <= Hud.ZOOM_MAX + 0.001, "zoom is capped at the max")
	ok(hud._cell > hud._base_cell, "zooming in enlarges the cells")
	# zoom out hard: never below the fitted view (bounded by the map)
	for i in range(60):
		hud._zoom_at(Vector2(576, 300), 1.0 / Hud.ZOOM_STEP)
	ok(hud._view_zoom >= Hud.ZOOM_MIN - 0.001, "zoom is floored at the fitted view")
	eq(hud._view_zoom, 1.0, "cannot zoom out past the fitted view")
	# at fit there is nothing to pan to: the board stays centred
	hud._pan_by(Vector2(400, 300))
	eq(hud._view_pan, Vector2.ZERO, "no pan is possible at the fitted view")

func test_hud_stationary_under_view_change() -> void:
	var s = _fresh()
	var hud = _mk_hud_sized(s, 1600, 720)
	var before := {
		"pause": hud._btn_pause.position,
		"wave": hud._btn_wave.position,
		"reset": hud._btn_reset.position,
		"tab0": hud._faction_tabs[0].position,
		"wpreview": hud._lbl_wave_preview.position,
	}
	hud._zoom_at(Vector2(800, 360), 2.0)
	hud._pan_by(Vector2(-140, 60))
	eq(hud._btn_pause.position, before["pause"], "pause button is stationary")
	eq(hud._btn_wave.position, before["wave"], "wave button is stationary")
	eq(hud._btn_reset.position, before["reset"], "reset button is stationary")
	eq(hud._faction_tabs[0].position, before["tab0"], "faction tabs are stationary")
	eq(hud._lbl_wave_preview.position, before["wpreview"], "wave preview line is stationary")

func test_reset_view() -> void:
	var s = _fresh()
	var hud = _mk_hud_sized(s, 1152, 648)
	var origin: Vector2 = hud._base_origin
	hud._zoom_at(Vector2(300, 300), 2.2)
	hud._pan_by(Vector2(-200, 120))
	ok(hud._view_zoom > 1.0 and hud._view_pan != Vector2.ZERO, "view changed before reset")
	hud._reset_view()
	eq(hud._view_zoom, 1.0, "view reset restores the fitted zoom")
	eq(hud._view_pan, Vector2.ZERO, "view reset clears the pan")
	eq(hud._origin, origin, "view reset restores the centred origin")
	eq(hud._cell, hud._base_cell, "view reset restores the base cell size")

func _backdrop_rect(hud: Control) -> Rect2:
	# The fallback keeps this regression executable on the old implementation:
	# its fixed band must fail the zoom/pan assertions below, not crash the suite.
	return hud._board_backdrop_rect() if hud.has_method("_board_backdrop_rect") else hud._board_viewport()


func _near_vec(a: Vector2, b: Vector2, msg: String, tolerance: float = 0.01) -> void:
	ok(a.distance_to(b) <= tolerance, "%s (got %s, want %s)" % [msg, str(a), str(b)])


func test_backdrop_follows_board_view() -> void:
	for sz in [Vector2(1152, 648), Vector2(960, 540), Vector2(2400, 1080)]:
		var tag := "%dx%d" % [int(sz.x), int(sz.y)]
		var hud = _mk_hud_sized(_fresh(), sz.x, sz.y)
		var band: Rect2 = hud._board_viewport()
		_near_vec(_backdrop_rect(hud).position, band.position, "%s: backdrop fit position" % tag)
		_near_vec(_backdrop_rect(hud).size, band.size, "%s: backdrop fit size" % tag)

		# One point is expressed in BOTH the fitted illustration and the board's
		# world coordinates. It must remain common after every camera transform.
		var uv := Vector2(0.37, 0.63)
		var base_point := band.position + band.size * uv
		var world: Vector2 = (base_point - hud._base_origin) / hud._base_cell
		var pivot := band.get_center()
		var pivot_world: Vector2 = (pivot - hud._origin) / hud._cell
		hud._zoom_at(pivot, 1.8)
		_near_vec(hud._w2s(pivot_world), pivot, "%s: zoom keeps the world pivot fixed" % tag)
		var zoomed := _backdrop_rect(hud)
		_near_vec(zoomed.position + zoomed.size * uv, hud._w2s(world),
			"%s: backdrop and board share a point after zoom" % tag)
		_near_vec(zoomed.size, band.size * (hud._cell / hud._base_cell),
			"%s: backdrop uses the board zoom scale" % tag)

		var before_pan := zoomed.position
		var origin_before_pan: Vector2 = hud._origin
		hud._pan_by(Vector2(37, -19))
		var panned := _backdrop_rect(hud)
		ok((hud._origin as Vector2).distance_to(origin_before_pan) > 0.1,
			"%s: the test pan actually moves the board" % tag)
		_near_vec(panned.position - before_pan, hud._origin - origin_before_pan,
			"%s: backdrop pan equals board pan" % tag)
		_near_vec(panned.position + panned.size * uv, hud._w2s(world),
			"%s: backdrop and board share a point after pan" % tag)

		hud._reset_view()
		_near_vec(_backdrop_rect(hud).position, band.position, "%s: reset restores backdrop position" % tag)
		_near_vec(_backdrop_rect(hud).size, band.size, "%s: reset restores backdrop size" % tag)

		# A resize replaces the fitted base, not the camera contract. Even while
		# zoomed, the illustration and board must still register the same world point.
		hud._zoom_at(band.get_center(), 1.8)
		var resized_size := Vector2(960, 540) if sz != Vector2(960, 540) else Vector2(1152, 648)
		(hud.get_parent() as Control).size = resized_size
		hud._relayout()
		var resized_band: Rect2 = hud._board_viewport()
		var resize_world := Vector2(7.5, 3.5)
		var resized_fit_point: Vector2 = hud._base_origin + resize_world * hud._base_cell
		var resized_uv := (resized_fit_point - resized_band.position) / resized_band.size
		var resized := _backdrop_rect(hud)
		_near_vec(resized.position + resized.size * resized_uv, hud._w2s(resize_world),
			"%s: backdrop and board stay registered after zoomed resize" % tag)
		hud._reset_view()
		_near_vec(_backdrop_rect(hud).position, resized_band.position, "%s: resized reset position" % tag)
		_near_vec(_backdrop_rect(hud).size, resized_band.size, "%s: resized reset size" % tag)
		hud.get_parent().queue_free()


func test_cell_coordinate_roundtrip() -> void:
	var s = _fresh()
	var hud = _mk_hud_sized(s, 1152, 648)
	var views := [
		{"z": 1.0, "pan": Vector2.ZERO},
		{"z": 1.6, "pan": Vector2.ZERO},
		{"z": 2.4, "pan": Vector2(-180, -40)},
		{"z": 3.0, "pan": Vector2(220, 90)},
	]
	var cells := [Vector2i(0, 0), Vector2i(7, 2), Vector2i(14, 6), Vector2i(3, 5)]
	for v in views:
		hud._view_zoom = float(v["z"])
		hud._view_pan = v["pan"]
		hud._clamp_view()
		hud._update_action_panel()
		for c in cells:
			var p: Vector2 = hud._cell_center(c)
			eq(hud._pos_to_cell(p), c, "screen->cell round-trip at z=%.1f for %s" % [float(v["z"]), str(c)])
		# what is drawn as a tower cell is exactly what a tap on its centre hits
		hud._view_zoom = 1.0
		hud._view_pan = Vector2.ZERO
		hud._clamp_view()

func test_tap_vs_drag_no_conflict() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud_sized(s, 1152, 648)
	# zoom in so panning is possible, then a drag must pan and NOT select/build
	hud._zoom_at(Vector2(576, 300), 2.0)
	var pan0: Vector2 = hud._view_pan
	hud._build_type = ""
	_drag_pan(hud, Vector2(500, 300), Vector2(300, 300))
	ok(hud._view_pan != pan0, "a drag pans the board")
	eq(hud._selected, Vector2i(-1, -1), "a drag does not select a cell")
	# a plain click (no movement) at a buildable cell centre builds there
	hud._on_palette("turret")
	var cell := Vector2i(0, 0)
	hud._gui_input(_mouse_button(MOUSE_BUTTON_LEFT, true, hud._cell_center(cell)))
	hud._gui_input(_mouse_button(MOUSE_BUTTON_LEFT, false, hud._cell_center(cell)))
	ok(s.towers.has(cell), "a tap (press+release, no move) builds the tower")

func test_pinch_zoom_vs_tap() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud_sized(s, 1152, 648)
	var z0: float = hud._view_zoom
	# two-finger pinch apart -> zoom in
	hud._gui_input(_touch(0, true, Vector2(500, 300)))
	hud._gui_input(_touch(1, true, Vector2(600, 300)))
	hud._gui_input(_touch_drag(0, Vector2(450, 300), Vector2(-50, 0)))
	hud._gui_input(_touch_drag(1, Vector2(650, 300), Vector2(50, 0)))
	ok(hud._view_zoom > z0, "a two-finger pinch apart zooms the board in")
	# releasing the pinch must NOT register as a tap on the board
	hud._gui_input(_touch(0, false, Vector2(450, 300)))
	hud._gui_input(_touch(1, false, Vector2(650, 300)))
	eq(hud._selected, Vector2i(-1, -1), "a pinch does not select a cell")
	eq(s.towers.size(), 0, "a pinch does not build anything")

func test_wheel_zoom_at_pointer() -> void:
	var s = _fresh()
	var hud = _mk_hud_sized(s, 1152, 648)
	var z0: float = hud._view_zoom
	hud._gui_input(_mouse_button(MOUSE_BUTTON_WHEEL_UP, true, Vector2(800, 300)))
	ok(hud._view_zoom > z0, "mouse wheel up zooms in")
	var z1: float = hud._view_zoom
	hud._gui_input(_mouse_button(MOUSE_BUTTON_WHEEL_DOWN, true, Vector2(800, 300)))
	ok(hud._view_zoom < z1, "mouse wheel down zooms out")

func test_board_clipped_to_viewport() -> void:
	# The board is drawn beneath the opaque KPI bars, inside one viewport band:
	# zoomed or panned, it always covers that band and never leaves the window.
	var sizes := [Vector2(1152, 648), Vector2(2400, 1080), Vector2(1024, 480)]
	for sz in sizes:
		var tag := "%dx%d" % [int(sz.x), int(sz.y)]
		var s = _fresh()
		var hud = _mk_hud_sized(s, sz.x, sz.y)
		var vp: Rect2 = hud._board_viewport()
		eq(vp.position.y, Hud.TOPBAR_H + Hud.WAVE_STRIP_H, "board band starts below the bars in %s" % tag)
		ok(vp.end.y <= sz.y - Hud.PALETTE_H + 0.5, "board band ends above the palette in %s" % tag)
		hud._zoom_at(Vector2(sz.x * 0.5, sz.y * 0.5), 3.0)
		for pan in [Vector2(-100000, -100000), Vector2(100000, 100000), Vector2(0, 0)]:
			hud._view_pan = pan
			hud._clamp_view()
			ok(hud._board.position.x <= vp.position.x + 0.5, "zoomed board covers band left edge in %s" % tag)
			ok(hud._board.end.x >= vp.end.x - 0.5, "zoomed board covers band right edge in %s" % tag)
			ok(hud._board.position.y <= vp.position.y + 0.5, "zoomed board covers band top in %s" % tag)
			ok(hud._board.end.y >= vp.end.y - 0.5, "zoomed board covers band bottom in %s" % tag)
			var backdrop := _backdrop_rect(hud)
			ok(backdrop.position.x <= vp.position.x + 0.5, "backdrop covers band left edge in %s" % tag)
			ok(backdrop.end.x >= vp.end.x - 0.5, "backdrop covers band right edge in %s" % tag)
			ok(backdrop.position.y <= vp.position.y + 0.5, "backdrop covers band top in %s" % tag)
			ok(backdrop.end.y >= vp.end.y - 0.5, "backdrop covers band bottom in %s" % tag)

# ---------------------------------------------------------------- enemies
func _spawn_one_enemy(s) -> Dictionary:
	s.start_wave()
	# advance until the first enemy exists
	for i in range(120):
		s.step(1.0 / 60.0)
		if not s.enemies.is_empty():
			break
	return s.enemies[0] if not s.enemies.is_empty() else {}

func test_enemy_inspection_neutral() -> void:
	var s = _fresh()
	var hud = _mk_hud_sized(s, 1152, 648)
	var e := _spawn_one_enemy(s)
	ok(not e.is_empty(), "a wave produced an enemy")
	var at: Vector2 = hud._w2s(s.enemy_pos(float(e["progress"])))
	hud._handle_tap(at)
	eq(hud._enemy_panel.visible, true, "neutral tap on an enemy opens the info panel")
	ok(hud._lbl_enemy.text.find(hud._chaos_name(String(e["kind"]))) != -1, "panel names the enemy type")

func test_enemy_inspection_does_not_block_building() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud_sized(s, 1152, 648)
	var e := _spawn_one_enemy(s)
	var at: Vector2 = hud._w2s(s.enemy_pos(float(e["progress"])))
	# selecting a build type and tapping a free cell still builds (neutral inspect off)
	hud._on_palette("turret")
	hud._handle_tap(at)                       # a path cell -> build rejected, no inspect
	eq(hud._enemy_panel.visible, false, "build mode does not open the enemy panel")
	var cell := Vector2i(0, 0)
	hud._handle_tap(hud._cell_center(cell))
	ok(s.towers.has(cell), "building still works while a wave is running")
	eq(hud._enemy_panel.visible, false, "building a tower does not open the enemy panel")

func test_enemy_inspection_statuses() -> void:
	var s = _fresh()
	var hud = _mk_hud_sized(s, 1152, 648)
	var e := _spawn_one_enemy(s)
	e["poison"] = 2.0
	e["slow"] = 0.35
	var at: Vector2 = hud._w2s(s.enemy_pos(float(e["progress"])))
	hud._handle_tap(at)
	var t: String = hud._lbl_enemy.text
	ok(t.find("отравление") != -1, "panel shows the poison status")
	ok(t.find("замедление") != -1, "panel shows the slow status")

func test_enemy_panel_closed_on_modal() -> void:
	var s = _fresh()
	var hud = _mk_hud_sized(s, 1152, 648)
	var e := _spawn_one_enemy(s)
	hud._handle_tap(hud._w2s(s.enemy_pos(float(e["progress"]))))
	eq(hud._enemy_panel.visible, true, "enemy panel is open")
	s.phase = "active"
	hud._ask_reset()
	eq(hud._enemy_panel.visible, false, "an active modal closes the enemy panel")

# ---------------------------------------------------------------- wave preview
func test_wave_preview_is_visible_text() -> void:
	var s = _fresh(1000)
	var hud = _mk_hud_sized(s, 1152, 648)
	hud.refresh()
	eq(hud._lbl_wave_preview.visible, true, "the wave preview line is visible (not a hover tooltip)")
	eq(hud._lbl_wave_preview.text, s.wave_preview(), "the wave preview shows the sim's own text")
	# and it lives between the two KPI bars, inside the window
	var p: Vector2 = hud._lbl_wave_preview.position
	ok(p.y >= Hud.TOPBAR_H - 0.5, "wave preview sits below the top bar")
	ok(p.y + hud._lbl_wave_preview.size.y <= hud._W - Hud.PALETTE_H + 0.5, "wave preview sits above the palette")

# ---------------------------------------------------------------- layout
func _within(c: Control, W: float, H: float, tol: float = 0.5) -> bool:
	return c.position.x >= -tol and c.position.y >= -tol \
		and c.position.x + c.size.x <= W + tol and c.position.y + c.size.y <= H + tol

func test_layout_16_9_and_wide() -> void:
	var sizes := [Vector2(1152, 648), Vector2(2400, 1080), Vector2(1024, 480), Vector2(800, 600)]
	for sz in sizes:
		var tag := "%dx%d" % [int(sz.x), int(sz.y)]
		var s = _fresh()
		var hud = _mk_hud_sized(s, sz.x, sz.y)
		for b in [hud._btn_pause, hud._btn_speed, hud._btn_wave, hud._btn_reset]:
			ok(_within(b, sz.x, sz.y), "topbar/view button within %s" % tag)
		for d in hud._palette:
			ok(_within(d["button"], sz.x, sz.y), "tower button within %s" % tag)
		for tb in hud._faction_tabs:
			ok(_within(tb, sz.x, sz.y), "faction tab within %s" % tag)
		ok(hud._palette.back().button.get_rect().end.x >= sz.x-Hud.PAD-1, "caption row keeps room for the title in %s" % tag)
		ok(hud._cell >= 8.0, "board cell sane in %s" % tag)
		# the victory screen and the reset confirmation never show together
		s.phase = "win"
		hud.refresh()
		hud._ask_reset()
		ok(not (hud._end_panel.visible and hud._confirm_panel.visible), "no modal overlap in %s" % tag)
		ok(hud._confirm_panel.visible, "confirmation shown in %s" % tag)

func test_m2_attack_shot_feedback() -> void:
	var s = _fresh()
	var hud = _mk_hud_sized(s, 1152, 648)
	# presentation-only: M2 attack types get distinct, recognisable shot colours
	var cols := {}
	for kind in ["turret", "laser", "poison", "rocket", "fire", "cold", "electric", "roots", "seeds", "curse"]:
		cols[kind] = hud._shot_color(kind)
	ok(cols["fire"] != cols["electric"], "fire and electric shots read differently")
	ok(cols["cold"] != cols["rocket"], "cold and rocket shots read differently")
	ok(cols["poison"] == Hud.C_OK, "poison keeps its success-green shot colour")
