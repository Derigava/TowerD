extends SceneTree
## Headless harness for the M3 HUD gates (scripts/hud.gd, §17.3 stage 9).
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m3_hud_test.gd
##
## Covers the M3 HUD contract:
##   * one modal owns input/drawing at a time (confirm > end > legend > pause),
##     so the reset confirmation can never render behind the victory overlay;
##   * cancel from the confirmation returns to the result / pause screen;
##   * board input is blocked by an active modal;
##   * persistent reduced-effects mode (ConfigFile) that never touches the sim;
##   * bottom-tab / action layout stays inside the window at 16:9 and wide phones.
##
## The behaviour is driven through the real scripts/sim.gd (the M1/M2 baseline
## the shipped HUD binds to), not a mock.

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

## A fresh per-HUD settings path so tests never read or write the player's real
## res://tests/.tmp_hud_settings.cfg.
func _tmp_settings() -> String:
	var p := "res://tests/.tmp_m3_hud_%d.cfg" % _tmp_idx
	_tmp_idx += 1
	_tmp_paths.append(p)
	DirAccess.remove_absolute(p)
	return p

func _mk_hud(s) -> Control:
	var hud: Control = Hud.new()
	hud.settings_path = _tmp_settings()
	root.add_child(hud)
	hud.bind(s)
	return hud

## HUD inside a Control of an explicit size (the HUD takes its rect from a sized
## Control parent), so window sizes below 16:9 can be exercised deterministically.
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
	test_modal_priority()
	test_end_reset_no_overlap_win()
	test_end_reset_no_overlap_loss()
	test_cancel_returns_to_result()
	test_cancel_returns_to_pause()
	test_pause_blocks_board_input()
	test_reset_confirm_emits_signal()
	test_legend_modal_and_dismiss()
	test_reduced_effects_persistence()
	test_reduced_effects_leaves_sim_untouched()
	test_layout_16_9_and_wide_phone()
	for p in _tmp_paths:
		DirAccess.remove_absolute(p)
	print("m3_hud_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- helpers
func _fresh(material: int = 100000) -> Object:
	var s = Sim.new()
	s.material = material
	return s

# ---------------------------------------------------------------- modal priority
func test_modal_priority() -> void:
	var s = _fresh()
	var hud = _mk_hud(s)
	eq(hud._active_modal(), Hud.MODAL_NONE, "idle HUD has no modal")
	s.phase = "active"
	s.paused = true
	hud.refresh()
	eq(hud._active_modal(), Hud.MODAL_PAUSE, "pause is the modal when nothing higher")
	# end-of-game outranks pause + legend
	s.paused = false
	s.phase = "win"
	hud.refresh()
	eq(hud._active_modal(), Hud.MODAL_END, "end screen outranks pause and legend")
	# confirmation outranks everything
	hud._ask_reset()
	eq(hud._active_modal(), Hud.MODAL_CONFIRM, "reset confirmation is the top modal")

func test_end_reset_no_overlap_win() -> void:
	var s = _fresh()
	var hud = _mk_hud(s)
	s.phase = "win"
	hud.refresh()
	eq(hud._end_panel.visible, true, "victory panel shown on win")
	eq(hud._lbl_end.text, "ПОБЕДА", "victory caption")
	# opening the reset confirmation must NOT leave the victory panel visible
	hud._ask_reset()
	eq(hud._confirm_panel.visible, true, "confirmation panel shown")
	eq(hud._end_panel.visible, false, "victory panel hidden behind confirmation (regression)")
	ok(not (hud._confirm_panel.visible and hud._end_panel.visible), "no overlapping end/confirm windows")

func test_end_reset_no_overlap_loss() -> void:
	var s = _fresh()
	var hud = _mk_hud(s)
	s.phase = "loss"
	hud.refresh()
	eq(hud._lbl_end.text, "ПОРАЖЕНИЕ", "defeat caption")
	hud._ask_reset()
	eq(hud._end_panel.visible, false, "defeat panel hidden behind confirmation")
	ok(not (hud._confirm_panel.visible and hud._end_panel.visible), "no overlapping defeat/confirm windows")

func test_cancel_returns_to_result() -> void:
	var s = _fresh()
	var hud = _mk_hud(s)
	s.phase = "win"
	hud.refresh()
	hud._ask_reset()
	hud._hide_confirm()   # "Отмена"
	eq(hud._confirm_panel.visible, false, "confirmation dismissed on cancel")
	eq(hud._end_panel.visible, true, "cancel returns to the result screen")
	eq(hud._active_modal(), Hud.MODAL_END, "result screen regains the modal")

func test_cancel_returns_to_pause() -> void:
	var s = _fresh()
	var hud = _mk_hud(s)
	s.phase = "active"
	s.paused = true
	hud.refresh()
	eq(hud._active_modal(), Hud.MODAL_PAUSE, "paused screen is the modal")
	hud._ask_reset()
	eq(hud._active_modal(), Hud.MODAL_CONFIRM, "confirmation supersedes pause")
	hud._hide_confirm()
	eq(hud._confirm_panel.visible, false, "confirmation dismissed")
	eq(hud._active_modal(), Hud.MODAL_PAUSE, "cancel returns to the pause screen")

# ---------------------------------------------------------------- input ownership
func test_pause_blocks_board_input() -> void:
	var s = _fresh(1000)
	var hud = _mk_hud(s)
	s.phase = "active"
	s.paused = true
	hud.refresh()
	hud._build_type = "turret"
	var cell := Vector2i(0, 0)
	hud._handle_tap(hud._cell_center(cell))
	eq(s.towers.has(cell), false, "pause modal blocks a board tap")
	# unpause: the same tap now builds (input returns to the board)
	s.paused = false
	hud.refresh()
	hud._handle_tap(hud._cell_center(cell))
	eq(s.towers.has(cell), true, "board accepts input once the modal is gone")

func test_reset_confirm_emits_signal() -> void:
	var s = _fresh(1000)
	var hud = _mk_hud(s)
	s.phase = "win"
	hud.refresh()
	var fired := [false]
	hud.reset_requested.connect(func(): fired[0] = true)
	var before: int = s.towers.size()
	hud._ask_reset()
	hud._do_reset_confirm()
	ok(fired[0], "confirmation emits reset_requested")
	eq(hud._confirm_panel.visible, false, "confirmation closes after a confirmed reset")
	eq(s.towers.size(), before, "the HUD never mutates the sim itself (reset is the game's job)")

func test_legend_modal_and_dismiss() -> void:
	var s = _fresh()
	var hud = _mk_hud(s)
	s.phase = "active"
	hud._open_menu()
	hud._menu_overlay.open("enemies")
	ok(s.paused and hud._menu_overlay.visible,"journal pauses active game")
	hud._menu_overlay.back()
	eq(hud._menu_overlay._screen,"glossary","back to contents")
	hud._menu_overlay.back()
	eq(hud._menu_overlay._screen,"menu","back to menu")
	hud._menu_continue()
	ok(not s.paused,"return to battle")

# ---------------------------------------------------------------- reduced effects
func test_reduced_effects_persistence() -> void:
	var s = _fresh()
	var hud = _mk_hud(s)   # isolated settings path, file absent on entry
	eq(hud.reduced_effects(), false, "reduced effects off by default")
	hud.set_reduced_effects(true)
	ok(FileAccess.file_exists(hud.settings_path), "effects setting is persisted to a ConfigFile")
	# a fresh look at the same file must restore the value
	hud._reduced_effects = false
	hud._load_settings()
	eq(hud.reduced_effects(), true, "reduced effects reload from disk")
	hud.set_reduced_effects(false)
	eq(hud.reduced_effects(),false,"settings restore full effects")

func test_reduced_effects_leaves_sim_untouched() -> void:
	var s = _fresh(1000)
	var hud = _mk_hud(s)
	s.build(Vector2i(0, 0), "turret")
	var before: Dictionary = s.checkpoint()
	var towers_before: int = s.towers.size()
	hud.set_reduced_effects(true)
	hud.refresh()
	var after: Dictionary = s.checkpoint()
	eq(s.towers.size(), towers_before, "reduced effects adds/removes no towers")
	eq(JSON.stringify(after), JSON.stringify(before), "reduced effects leaves sim state identical")

# ---------------------------------------------------------------- layout
func _within(c: Control, W: float, H: float, tol: float = 0.5) -> bool:
	return c.position.x >= -tol and c.position.y >= -tol \
		and c.position.x + c.size.x <= W + tol and c.position.y + c.size.y <= H + tol

func _h_gap(a: Control, b: Control) -> bool:
	return a.position.x + a.size.x <= b.position.x + 1.0

func test_layout_16_9_and_wide_phone() -> void:
	# 16:9 reference, a wide phone (~21:9), and a tall narrow fallback.
	var sizes := [
		Vector2(1152, 648),   # 16:9
		Vector2(2400, 1080),  # very wide (super-ultrawide / tablet)
		Vector2(1024, 480),   # wide phone (21.3:9 landscape)
		Vector2(960, 432),    # extreme wide phone
		Vector2(800, 600),    # narrow fallback
	]
	for sz in sizes:
		var W: float = sz.x
		var H: float = sz.y
		var tag := "%dx%d" % [int(W), int(H)]
		var s = _fresh()
		var hud = _mk_hud_sized(s, W, H)
		# every bottom-bar tab and mode toggle fits inside the window
		for tb in hud._faction_tabs:
			ok(_within(tb, W, H), "faction tab within %s" % tag)
		for d in hud._palette:
			ok(_within(d["button"], W, H), "tower button within %s" % tag)
		for b in [hud._btn_speed, hud._btn_wave, hud._btn_reset]:
			ok(_within(b, W, H), "topbar button within %s" % tag)
		# bottom tabs don't overlap each other
		for i in range(hud._faction_tabs.size() - 1):
			ok(_h_gap(hud._faction_tabs[i], hud._faction_tabs[i + 1]), "faction tabs ordered in %s" % tag)
		var last: Button = hud._palette.back().button
		ok(absf(last.get_rect().end.x-W+Hud.PAD)<1,"shop fills the dock")
		# the topbar stat chips never run under the right-aligned buttons
		var btn_left := 1.0e9
		for b in [hud._btn_speed, hud._btn_wave, hud._btn_menu]:
			btn_left = minf(btn_left, b.position.x)
		ok(hud._lbl_mat.position.x + hud._lbl_mat.size.x <= btn_left + 0.5, "material chip clear of buttons in %s" % tag)
		if hud._lbl_wave.visible:
			ok(hud._lbl_wave.position.x + hud._lbl_wave.size.x <= btn_left + 0.5, "wave chip clear of buttons in %s" % tag)
		# the board is actually laid out (not collapsed) and sits on screen
		ok(hud._cell >= 8.0, "board cell sane in %s" % tag)
		ok(hud._board.position.y >= Hud.TOPBAR_H - 0.5, "board starts below the topbar in %s" % tag)
		ok(hud._board.end.y <= H + 0.5, "board ends above the palette in %s" % tag)
