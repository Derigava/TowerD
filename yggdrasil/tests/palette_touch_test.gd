extends SceneTree
## Feed the real Godot input queue, including its emulated mouse events.
## XDG_DATA_HOME=$(mktemp -d) ../tools/godot.sh --headless --script tests/palette_touch_test.gd

const Hud := preload("res://scripts/hud.gd")
const Sim := preload("res://scripts/sim.gd")
const CELL := Vector2i(5, 2)
var hud := Hud.new()
var sim := Sim.new()
var card: Vector2
var target: Vector2
var errors := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		printerr("FAIL: ", message)
		errors += 1

func touch(index: int, pressed: bool, at: Vector2, canceled := false) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.pressed = pressed
	e.position = at
	e.canceled = canceled
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func move_finger(index: int, at: Vector2, to: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = to
	e.relative = to - at
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func setup(zoom: float, inspector := false) -> void:
	sim.new_game("origin", "campaign")
	sim.material = 1000
	hud._clear_selection()
	hud._reset_view()
	hud._zoom_at(hud._board_viewport().get_center(), zoom)
	if inspector:
		check(sim.build(Vector2i(2, 2), "turret"), "prepare inspected tower")
		hud._select(Vector2i(2, 2))
	hud.refresh()
	card = hud._palette[0].button.get_global_rect().get_center()
	target = hud._cell_center(CELL)
	check(sim.buildable(CELL) and hud._board_viewport().has_point(target), "visible free target")

func check_idle() -> void:
	check(not hud._pal_drag_pressed and not hud._drag_on and hud._drag_type.is_empty(), "no palette gesture")
	check(not hud._drag_active and not hud._pinch_active and hud._touches.is_empty(), "no camera gesture")

func test_drag(zoom: float, inspector: bool, field_first: bool) -> void:
	setup(zoom, inspector)
	var before := hud._board
	var balance := sim.material
	var count := sim.towers.size()
	var other := Vector2(600, 340)
	var owner := 1 if field_first else 0
	if field_first:
		touch(0, true, other)
	touch(owner, true, card)
	move_finger(owner, card, card.lerp(target, 0.5))
	hud.refresh()
	if not field_first:
		touch(1, true, other)
	move_finger(1-owner, other, other + Vector2(40, 20))
	move_finger(owner, card.lerp(target, 0.5), target)
	check(hud._board == before, "card drag cannot pan/resize the board")
	check(hud._drag_on and hud._drag_cell == CELL, "only the owning finger moves the preview")
	touch(owner, false, target)
	touch(1-owner, false, other + Vector2(40, 20))
	check(hud._board == before, "release keeps the board fixed")
	check(sim.towers.size() == count+1 and sim.towers.has(CELL), "one tower at the original target")
	check(sim.material == balance - sim.TYPES.turret.cost, "one payment")
	check(hud._build_type.is_empty() and not hud._desc_panel.visible, "drag never toggles selection")
	check_idle()

func test_cancel() -> void:
	setup(2.0)
	for p in [target, card + Vector2(30, 0), Vector2(560, 25), Vector2(-18, 150)]:
		touch(0, true, card)
		move_finger(0, card, p)
		touch(0, false, p, p == target)
		check_idle()
		check(sim.towers.is_empty() and sim.material == 1000, "cancellation or hidden drop at %s costs nothing" % p)
		setup(2.0)
	var before := hud._board
	touch(0, true, card)
	move_finger(0, card, target)
	hud.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check_idle()
	touch(0, false, target)
	check(sim.towers.is_empty() and hud._board == before, "late release after focus loss has no effect")
	check_idle()

func test_competing_cards() -> void:
	setup(2.0)
	var second: Vector2 = hud._palette[1].button.get_global_rect().get_center()
	touch(0, true, card)
	touch(1, true, second)
	move_finger(0, card, target)
	move_finger(1, second, target + Vector2(75, 0))
	touch(1, false, target + Vector2(75, 0))
	check(hud._drag_cell == CELL and sim.towers.is_empty(), "second card cannot steal or finish drag")
	touch(0, false, target)
	check(sim.towers.size() == 1 and sim.towers.get(CELL, {}).get("id") == "turret", "only first card built")
	check_idle()

func test_raw_touch() -> void:
	setup(2.0)
	var emulate := Input.is_emulating_mouse_from_touch()
	Input.set_emulate_mouse_from_touch(false)
	touch(4, true, card)
	touch(4, false, target)
	Input.set_emulate_mouse_from_touch(emulate)
	check(sim.towers.size() == 1 and sim.towers.has(CELL), "quick swipe without mouse or motion events")
	check_idle()

func test_tap_and_camera() -> void:
	setup(2.0)
	touch(0, true, card)
	move_finger(0, card, card + Vector2(4, 0))
	touch(0, false, card + Vector2(4, 0))
	check(hud._build_type == "turret" and hud._desc_panel.visible and sim.towers.is_empty(), "tap selects once")
	touch(0, true, target)
	touch(0, false, target)
	check(sim.towers.has(CELL) and hud._build_type.is_empty(), "next tap places once")
	var before := hud._board
	touch(0, true, target)
	move_finger(0, target, target + Vector2(30, 20))
	touch(0, false, target + Vector2(30, 20))
	check(hud._board != before, "subsequent board drag still pans")
	touch(0, true, Vector2(400, 300))
	touch(1, true, Vector2(600, 300))
	move_finger(1, Vector2(600, 300), Vector2(650, 300))
	touch(1, false, Vector2(650, 300))
	touch(0, false, Vector2(400, 300))
	check(hud._view_zoom > 2.0 and sim.towers.size() == 1, "pinch still zooms without buying")
	check_idle()

func _run() -> void:
	root.size = Vector2i(1152, 648)
	root.add_child(hud)
	hud._mobile = true
	hud.bind(sim)
	await process_frame
	test_drag(1.0, true, false)
	test_drag(2.0, false, true)
	test_drag(2.0, false, false)
	test_cancel()
	test_competing_cards()
	test_raw_touch()
	test_tap_and_camera()
	print("palette_touch_test: ", errors, " errors")
	quit(int(errors > 0))
