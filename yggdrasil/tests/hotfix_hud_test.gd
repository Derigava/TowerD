extends SceneTree
## 1.0.1 hotfix — HUD gameplay-readability + UX gates (scripts/hud.gd).
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/hotfix_hud_test.gd
##
## Covers the 1.0.1 UX contract (docs/hotfix-1.0.1.md):
##   * real palette -> board drag & drop driven through the NATIVE
##     Viewport.push_input pipeline (press on the tower button, move over a cell,
##     release), building exactly once with a readable reason when denied;
##   * an incomplete drag is cleaned up and a palette gesture never pans the map;
##   * tap-to-select still works (drag does not swallow it) and a tap on a palette
##     button shows the tower description BEFORE any purchase;
##   * the selected-tower panel moves by an explicit handle, keeps its position
##     across refresh() and is clamped inside the play band (never over the menu);
##   * portal guidance lists every allowed cell before placement and reports the
##     direction + reason for a refused cell; portal endpoints degrade safely when
##     the sim has no portal_endpoints();
##   * recipe guidance names the concrete missing towers/levels/adjacency with the
##     Seeds leader; manual modifiers advertise the next step;
##   * the shot/teleport/recipe event contract renders distinct, capped visuals and
##     long-lived zones/mines reuse safe cosmetic data.
##
## The behaviour runs against the real scripts/sim.gd the shipped HUD binds to.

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
	var p := "res://tests/.tmp_hotfix_hud_%d.cfg" % _tmp_idx
	_tmp_idx += 1
	_tmp_paths.append(p)
	DirAccess.remove_absolute(p)
	return p

func _mk_hud(s, w: float = 1152.0, h: float = 648.0) -> Control:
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
	# Native GUI picking in headless only routes to Controls when the root window
	# matches the project viewport (1152x648); the input tests stay within it and
	# larger layouts are exercised through a sized holder without input.
	(root as Window).size = Vector2i(1152, 648)
	test_palette_drag_drop_builds_via_push_input()
	test_palette_drag_drop_denied_shows_reason()
	test_palette_incomplete_drag_is_cleaned()
	test_palette_drag_does_not_pan_board()
	test_tap_select_still_works_and_shows_description()
	test_tap_build_after_select_still_works()
	await test_panel_handle_drag_moves_persists_and_clamps()
	await test_panel_position_resets_on_clear()
	test_description_before_purchase_content()
	test_portal_guidance_lists_allowed_and_reason()
	test_portal_endpoints_degrades_safely()
	test_portal_endpoints_for_built_loop()
	test_recipe_diagnosis_reports_missing()
	test_modifier_shows_next_step()
	test_shot_event_visuals_are_distinct_and_capped()
	test_zones_and_mines_use_cosmetic_data()
	test_layout_desc_panel_within_window()
	for p in _tmp_paths:
		DirAccess.remove_absolute(p)
	print("hotfix_hud_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- helpers
func _fresh(material: int = 100000) -> Object:
	var s = Sim.new()
	s.material = material
	return s

func _pal_button(hud, sid: String) -> Button:
	for d in hud._palette:
		if String(d["id"]) == sid:
			return d["button"]
	return null

func _push_press(at: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e)

func _push_release(at: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = false
	e.position = at
	root.push_input(e)

## Drive a full drag through the real Viewport input pipeline.
func _push_drag(from: Vector2, to: Vector2) -> void:
	_push_press(from)
	var steps := 8
	for i in range(1, steps + 1):
		var m := InputEventMouseMotion.new()
		m.position = from.lerp(to, float(i) / steps)
		m.relative = (to - from) / float(steps)
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(m)
	_push_release(to)

func _push_click(at: Vector2) -> void:
	_push_press(at)
	_push_release(at)

# ---------------------------------------------------------------- drag & drop
func test_palette_drag_drop_builds_via_push_input() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud(s)
	var btn: Button = _pal_button(hud, "turret")
	ok(btn != null, "turret palette button exists")
	var cell := Vector2i(0, 0)
	var start: Vector2 = btn.get_global_rect().get_center()
	var target: Vector2 = hud._cell_center(cell)
	_push_drag(start, target)
	ok(s.towers.has(cell), "drag from palette onto a free cell builds the tower (native push_input)")
	eq(s.towers.size(), 1, "the drop buys the tower exactly once")
	eq(int(s.material), 100000 - int(s.TYPES["turret"]["cost"]), "material is spent exactly once")
	eq(hud._drag_on, false, "the drag state is released after the drop")
	eq(hud._drag_type, "", "no leftover drag type after the drop")

func test_palette_drag_drop_denied_shows_reason() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud(s)
	var btn: Button = _pal_button(hud, "turret")
	var start: Vector2 = btn.get_global_rect().get_center()
	var path_cell: Vector2i = s.path[3]
	_push_drag(start, hud._cell_center(path_cell))
	eq(s.towers.size(), 0, "a drop onto the route builds nothing")
	ok(hud._notice != "", "a refused drop sets a readable notice")
	eq(hud._drag_on, false, "the refused drag is cleaned up")

func test_palette_incomplete_drag_is_cleaned() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud(s)
	var btn: Button = _pal_button(hud, "turret")
	var start: Vector2 = btn.get_global_rect().get_center()
	# release over the palette itself (never reaches the board band)
	_push_drag(start, start + Vector2(30, 4))
	eq(s.towers.size(), 0, "an incomplete drag builds nothing")
	eq(hud._drag_on, false, "the incomplete drag is cleared")
	eq(hud._drag_type, "", "no dangling drag source after an incomplete drag")

func test_palette_drag_does_not_pan_board() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud(s)
	hud._zoom_at(Vector2(576, 300), 2.0)   # make panning possible
	var pan0: Vector2 = hud._view_pan
	var btn: Button = _pal_button(hud, "turret")
	_push_drag(btn.get_global_rect().get_center(), hud._cell_center(Vector2i(1, 1)))
	eq(hud._view_pan, pan0, "a palette drag must not pan the map")

# ---------------------------------------------------------------- tap
func test_tap_select_still_works_and_shows_description() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud(s)
	var btn: Button = _pal_button(hud, "turret")
	_push_click(btn.get_global_rect().get_center())
	eq(hud._build_type, "turret", "a tap on the palette still selects the type")
	eq(s.towers.size(), 0, "selecting does not buy anything")
	eq(hud._desc_panel.visible, true, "the palette description panel is shown before purchase")

func test_tap_build_after_select_still_works() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud(s)
	hud._on_palette("turret")
	var cell := Vector2i(0, 0)
	# plain tap on the board through the native pipeline (press+release, no move)
	_push_click(hud._cell_center(cell))
	ok(s.towers.has(cell), "the existing tap-to-build path is preserved")

# ---------------------------------------------------------------- panel drag
func test_panel_handle_drag_moves_persists_and_clamps() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud(s)
	var cell := Vector2i(2, 2)
	s.build(cell, "turret")
	hud._select(cell)
	await process_frame   # let the panel's container sort before reading handle rects
	ok(hud._action_panel.visible, "selecting a tower opens the panel")
	eq(hud._panel_dragged, false, "the panel starts at its automatic position")
	var handle: Button = hud._panel_handle
	ok(handle != null, "the panel exposes an explicit drag handle")
	var h0: Vector2 = hud._action_panel.position
	_push_drag(handle.get_global_rect().get_center(), handle.get_global_rect().get_center() + Vector2(-260, -120))
	eq(hud._panel_dragged, true, "dragging the handle marks the panel as user-positioned")
	ok(hud._action_panel.position != h0, "dragging the handle moves the panel")
	var moved: Vector2 = hud._action_panel.position
	hud.refresh()   # a live update must not snap the panel back
	eq(hud._action_panel.position, moved, "the dragged position is kept across refresh()")
	# stays inside the play band (never over the top bar or the palette)
	ok(moved.y >= Hud.TOPBAR_H + Hud.WAVE_STRIP_H - 0.5, "the dragged panel stays below the top bar")
	ok(moved.y + hud._action_panel.size.y <= hud._H - Hud.PALETTE_H + 0.5, "the dragged panel stays above the palette")
	ok(moved.x >= -0.5 and moved.x + hud._action_panel.size.x <= hud._W + 0.5, "the dragged panel stays on screen")

func test_panel_position_resets_on_clear() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud(s)
	var cell := Vector2i(3, 2)
	s.build(cell, "turret")
	hud._select(cell)
	await process_frame
	var handle: Button = hud._panel_handle
	_push_drag(handle.get_global_rect().get_center(), handle.get_global_rect().get_center() + Vector2(60, 40))
	eq(hud._panel_dragged, true, "panel was dragged")
	hud._clear_selection()
	eq(hud._panel_dragged, false, "clearing the selection resets the manual panel position")

func test_description_before_purchase_content() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud(s)
	# tap an attacking palette button; the description must be readable pre-purchase
	hud._on_palette("turret")
	eq(hud._desc_panel.visible, true, "description panel visible on touch")
	var txt: String = hud._lbl_desc.text
	ok(txt.find(String(s.TYPES["turret"]["name"])) != -1, "description names the tower")
	ok(txt.find(String(s.TYPES["turret"]["description"])) != -1, "description carries the tower text")
	ok(txt.find("матери") != -1, "description states the cost")

# ---------------------------------------------------------------- portal
func test_portal_guidance_lists_allowed_and_reason() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud(s)
	hud._on_palette("portal")
	var allowed: Array = hud._portal_allowed_cells()
	ok(allowed.size() > 0, "portal guidance lists allowed cells before placement")
	var all_ok := true
	for c in allowed:
		if String(s.portal_preview(c).get("error", "x")) != "":
			all_ok = false
	ok(all_ok, "every listed portal cell is actually valid")
	# a route cell can never host a portal: the reason must be readable
	var reason: String = hud._portal_reason(s.path[3])
	ok(reason != "", "a refused portal cell reports a reason")

func test_portal_endpoints_degrades_safely() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud(s)
	# the baseline sim has no portal_endpoints(): the HUD must never crash
	var ep: Dictionary = hud._portal_endpoints(Vector2i(7, 2))
	ok(ep is Dictionary, "portal_endpoints() returns a Dictionary when the sim lacks the method")
	# a {entry,exit} answer is normalised into cells (the documented contract shape)
	var norm: Dictionary = hud._normalise_portal_anchor({"entry": 4, "exit": 1, "error": ""})
	ok((norm["entry_cell"] as Vector2i).x >= 0 and (norm["exit_cell"] as Vector2i).x >= 0, "entry/exit normalise to cells")
	var bad: Dictionary = hud._normalise_portal_anchor({"entry": -1, "exit": -1, "error": "нет"})
	eq(String(bad["error"]), "нет", "an error anchor keeps its reason")


func test_portal_endpoints_for_built_loop() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud(s)
	if not s.has_method("portal_endpoints"):
		ok(true, "sim has no portal_endpoints(); built-loop anchors degrade to none")
		return
	var cell := Vector2i(4, 2)   # beside route cell (4,3)
	ok(s.build(cell, "portal"), "portal built on a legal cell")
	var ep: Dictionary = hud._portal_endpoints(cell)
	eq(String(ep.get("error", "")), "", "a built loop reports no error")
	ok((ep["entry_cell"] as Vector2i).x >= 0 and (ep["exit_cell"] as Vector2i).x >= 0, "built-loop anchors resolve to cells")
	# a non-portal cell must report an error so no stale anchors are drawn
	var ep2: Dictionary = hud._portal_endpoints(Vector2i(0, 0))
	ok(String(ep2.get("error", "")) != "", "a non-portal cell reports an error")
	hud.refresh()   # drawing built-loop anchors must not crash

# ---------------------------------------------------------------- recipe
func test_recipe_diagnosis_reports_missing() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud(s)
	var leader := Vector2i(2, 2)
	s.build(leader, "seeds")
	s.upgrade(leader); s.upgrade(leader)
	s.build(Vector2i(3, 2), "roots")
	s.upgrade(Vector2i(3, 2)); s.upgrade(Vector2i(3, 2))
	var d: Dictionary = hud._recipe_diagnosis(leader)
	eq(bool(d["can_activate"]), false, "recipe without a Collector cannot activate")
	ok(String(d["text"]).find("Сборщик") != -1, "diagnosis names the missing Collector")
	ok(String(d["text"]).find("Семена") != -1, "diagnosis names the Seeds leader")
	# complete the trio (adjacent) -> activatable
	s.build(Vector2i(3, 1), "collector")
	s.upgrade(Vector2i(3, 1)); s.upgrade(Vector2i(3, 1))
	var d2: Dictionary = hud._recipe_diagnosis(leader)
	eq(bool(d2["can_activate"]), true, "the complete adjacent trio is activatable")

# ---------------------------------------------------------------- modifiers
func test_modifier_shows_next_step() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud(s)
	var cell := Vector2i(5, 2)
	s.build(cell, "poison")   # a modifier that is not attached yet
	hud._select(cell)
	ok(hud._action_panel.visible, "modifier panel shown")
	ok(hud._lbl_action_info.tooltip_text.find("Соединить") != -1, "an unattached modifier advertises the next step")

# ---------------------------------------------------------------- event VFX
func test_shot_event_visuals_are_distinct_and_capped() -> void:
	var hud = _mk_hud(_fresh())
	var kinds := ["rocket", "curse", "fire", "cold", "electric", "roots", "seeds", "portal", "recipe_roots"]
	var cols := {}
	var wids := {}
	for k in kinds:
		var v: Dictionary = hud._shot_visual({"kind": k, "from": Vector2.ZERO, "to": Vector2.ONE, "ttl": 0.05})
		cols[k] = v["color"]
		wids[k] = v["width"]
		ok(float(v["width"]) >= 1.0, "shot %s has a visible width" % k)
	# every kind must read differently from at least one other (no mono-colour)
	ok(cols["fire"] != cols["electric"], "fire and electric shots read differently")
	ok(cols["cold"] != cols["rocket"], "cold and rocket shots read differently")
	ok(cols["portal"] != cols["recipe_roots"], "a teleport reads differently from a recipe burst")
	# a declared splash radius is honoured for area events
	var r: Dictionary = hud._shot_visual({"kind": "fire", "from": Vector2.ZERO, "to": Vector2.ONE, "ttl": 0.05, "radius": 2.0})
	ok(float(r["radius"]) >= 2.0, "a shot radius is honoured for area events")
	# the drawn set is capped (bounded visual events)
	ok(Hud.MAX_SHOT_VFX > 0 and Hud.MAX_SHOT_VFX <= 128, "the number of drawn shot events is capped")

func test_zones_and_mines_use_cosmetic_data() -> void:
	var s = _fresh(100000)
	var hud = _mk_hud(s)
	# safe cosmetic data only: reuse the runtime lists without mutating them
	s._fx.zones.append({"pos": Vector2(3.5, 3.5), "radius": 1.3, "dps": 3.0, "ttl": 2.0, "cell": Vector2i(3, 2), "recipe": false})
	s._fx.zones.append({"pos": Vector2(4.5, 3.5), "radius": 1.8, "dps": 4.0, "ttl": 3.0, "cell": Vector2i(4, 2), "recipe": true})
	s._fx.mines.append({"pos": Vector2(6.5, 3.5), "ttl": 10.0, "damage": 12.0, "cell": Vector2i(6, 2)})
	var zv: Dictionary = hud._zone_visual(s._fx.zones[0])
	var zr: Dictionary = hud._zone_visual(s._fx.zones[1])
	ok(float(zv["radius"]) > 0.0, "a zone has a cosmetic radius")
	ok(zv["color"] != zr["color"], "a recipe zone reads differently from a plain zone")
	var mv: Dictionary = hud._mine_visual(s._fx.mines[0])
	ok(mv.has("color"), "a mine has cosmetic colour data")
	hud.queue_redraw()
	hud.refresh()   # drawing with live zones/mines must not crash
	eq(s._fx.zones.size(), 2, "cosmetic drawing never mutates the zone list")

# ---------------------------------------------------------------- layout
func test_layout_desc_panel_within_window() -> void:
	for sz in [Vector2(1152, 648), Vector2(2400, 1080), Vector2(1024, 480)]:
		var tag := "%dx%d" % [int(sz.x), int(sz.y)]
		var s = _fresh(100000)
		var hud = _mk_hud(s, sz.x, sz.y)
		hud._on_palette("rocket")
		eq(hud._desc_panel.visible, true, "description panel shown in %s" % tag)
		var d: PanelContainer = hud._desc_panel
		ok(d.position.x >= -0.5 and d.position.x + d.size.x <= sz.x + 0.5, "description panel within width in %s" % tag)
		ok(d.position.y >= Hud.TOPBAR_H + Hud.WAVE_STRIP_H - 0.5, "description panel clear of the bars in %s" % tag)
		ok(d.position.y + d.size.y <= sz.y - Hud.PALETTE_H + 0.5, "description panel above the palette in %s" % tag)
