extends SceneTree
## Map-select screen (S4): compact adaptive picker with a route preview.
##
## Contract this test locks down (red before the implementation):
##   * the map list is built from the catalog only — no fixed map count;
##   * picking a map changes the selection and the preview, it NEVER starts a match;
##   * an explicit «Старт» emits new_game_requested exactly once (map, mode);
##   * «Назад» cancels back to the menu without emitting anything;
##   * campaign / endless are strictly mutually exclusive;
##   * the preview carries the name, a short hint, the entrance and the exit cell
##     and BOTH fork arms straight from Maps.routes();
##   * the whole screen fits 1152x648 and 960x540 without clipping;
##   * the legend is readable: >= 14 px design text (~12 px on a 960x540 canvas),
##     >= 16 px between items, a text
##     colour clearly above the panel background and NO item clipped at 960x540
##     (it wraps into rows instead);
##   * the secondary preview text (meta / hint / route) is >= 13/13/12 px and
##     brighter than the brand muted colour.
##
## Run (headless):
##   XDG_DATA_HOME=$(mktemp -d) tools/godot.sh --headless --path yggdrasil -s tests/map_picker_test.gd
## Screenshot (graphical Godot only, rendered by the engine — no desktop capture):
##   tools/godot.sh --path yggdrasil -s tests/map_picker_test.gd -- --capture=/abs/menu_maps.png
##   --capture-map=<catalog id> picks the map in the shot (default: fork).

const Sim := preload("res://scripts/sim.gd")
const Kit := preload("res://scripts/ui/ui_kit.gd")
const Hud := preload("res://scripts/hud.gd")
const MenuOverlay := preload("res://scripts/ui/menu_overlay.gd")
const MapPreview := preload("res://scripts/ui/map_preview.gd")
const Maps := preload("res://scripts/m2/maps.gd")
const SettingsStore := preload("res://scripts/ui/settings_store.gd")

const CFG := "res://tests/.tmp_map_picker.cfg"

var _pass: int = 0
var _fail: int = 0
var _emitted: Array = []
var _overlay = null
var _holder: Control = null

func _initialize() -> void:
	call_deferred("_run")


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func _run() -> void:
	var capture := _capture_arg()
	await test_catalog_screen(Vector2i(1152, 648))
	await test_catalog_screen(Vector2i(960, 540))
	await test_selection_does_not_start()
	await test_single_start()
	await test_cancel()
	await test_modes_exclusive()
	await test_preview_switch()
	await test_legend_readability()
	await test_secondary_text_readable()
	_cleanup_overlay()

	if capture != "" and DisplayServer.get_name() != "headless":
		await _shoot(capture, _capture_map())
	else:
		_cleanup()

	print("map_picker_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


# ----------------------------------------------------------------- harness
func _capture_arg() -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--capture="):
			return String(a).substr("--capture=".length())
	return ""


## Optional `--capture-size=960x540`; the capture defaults to 1152x648.
func _capture_size() -> Vector2i:
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--capture-size="):
			var parts := s.substr("--capture-size=".length()).split("x")
			if parts.size() == 2:
				return Vector2i(maxi(320, int(parts[0])), maxi(240, int(parts[1])))
	return Vector2i(1152, 648)


## Optional `--capture-map=<catalog id>`; defaults to the fork map. An unknown id
## falls back to the default instead of producing a misleading shot.
func _capture_map() -> String:
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--capture-map="):
			var want := s.substr("--capture-map=".length())
			return want if Maps.ids().has(want) else "fork"
	return "fork"


func _lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


func _tooltip(o) -> bool:
	return o.has_method("_set_mode") and o.has_method("select_map")


func _open(size: Vector2i) -> void:
	_cleanup_overlay()
	_emitted.clear()
	# The overlay is a full-rect child of its host, so a sized holder reproduces
	# both reference resolutions without depending on a real window (headless).
	var vp := root as Window
	vp.size = size
	_holder = Control.new()
	_holder.size = Vector2(size)
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_holder)
	_overlay = MenuOverlay.new()
	_holder.add_child(_overlay)
	await process_frame
	if not _tooltip(_overlay):
		ok(false, "overlay exposes select_map()/_set_mode() for the picker")
		return
	_overlay.bind(null, SettingsStore.new(CFG))
	_overlay.new_game_requested.connect(func(mid, mode) -> void: _emitted.append([String(mid), String(mode)]))
	_overlay.open("maps")
	await process_frame
	await process_frame


func _cleanup_overlay() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = null
	if _holder != null and is_instance_valid(_holder):
		_holder.queue_free()
	_holder = null


func _cleanup() -> void:
	_cleanup_overlay()
	var p := "res://tests/.tmp_map_picker.cfg"
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _inside(ctrl: Control, size: Vector2i) -> bool:
	var r := ctrl.get_global_rect()
	return r.position.x >= -1.0 and r.position.y >= -1.0 \
		and r.position.x + r.size.x <= float(size.x) + 1.0 \
		and r.position.y + r.size.y <= float(size.y) + 1.0


# ----------------------------------------------------------------- tests
## Catalog-driven list, preview present, everything inside the window.
func test_catalog_screen(size: Vector2i) -> void:
	await _open(size)
	if not _tooltip(_overlay):
		return
	var ids: Array = Maps.ids()
	var buttons: Dictionary = _overlay._map_buttons
	ok(buttons.size() == ids.size(), "%dx%d: one picker row per catalog map (%d vs %d)" % [
		size.x, size.y, buttons.size(), ids.size()])
	var complete := true
	for id in ids:
		if not buttons.has(String(id)):
			complete = false
	ok(complete, "%dx%d: every catalog id has a row" % [size.x, size.y])

	ok(_overlay._map_list != null, "%dx%d: the list lives in a scroll container" % [size.x, size.y])
	if _overlay._map_list != null:
		ok(_overlay._map_list.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED,
			"%dx%d: a long catalog stays reachable by scrolling" % [size.x, size.y])
		for id in ids:
			var b: Control = buttons.get(String(id), null)
			if b != null:
				ok(_overlay._map_list.is_ancestor_of(b),
					"%dx%d: row %s is inside the scroll list" % [size.x, size.y, id])

	ok(_inside(_overlay._root, size), "%dx%d: the panel fits the viewport" % [size.x, size.y])
	if _overlay._map_list != null:
		ok(_inside(_overlay._map_list, size), "%dx%d: the scroll list fits the viewport" % [size.x, size.y])
	if _overlay._btn_start != null:
		ok(_inside(_overlay._btn_start, size), "%dx%d: the Start button is on screen" % [size.x, size.y])
	else:
		ok(false, "%dx%d: explicit Start button exists" % [size.x, size.y])

	var pv = _overlay._preview
	ok(pv != null and pv is MapPreview, "%dx%d: the route preview is present" % [size.x, size.y])
	if pv != null:
		ok(_inside(pv, size), "%dx%d: the preview fits the viewport" % [size.x, size.y])
		ok(pv.size.x >= 240.0 and pv.size.y >= 120.0,
			"%dx%d: the preview is readable (%s)" % [size.x, size.y, str(pv.size)])


func test_selection_does_not_start() -> void:
	await _open(Vector2i(1152, 648))
	if not _tooltip(_overlay):
		return
	var btn: Button = _overlay._map_buttons.get("serpentine", null)
	ok(btn != null, "serpentine row exists")
	if btn == null:
		return
	btn.pressed.emit()
	await process_frame
	ok(_emitted.is_empty(), "picking a map does not start a match (emitted %s)" % str(_emitted))
	ok(_overlay._selected_map == "serpentine", "picking a map selects it (got %s)" % _overlay._selected_map)
	ok(_overlay.is_open(), "picking a map keeps the screen open")
	ok(String(_overlay._preview.map_id) == "serpentine", "the preview follows the selection")


func test_single_start() -> void:
	await _open(Vector2i(1152, 648))
	if not _tooltip(_overlay):
		return
	_overlay.select_map("fork")
	_overlay._btn_start.pressed.emit()
	_overlay._btn_start.pressed.emit()
	await process_frame
	ok(_emitted.size() == 1, "Start emits exactly one new_game_requested (got %d)" % _emitted.size())
	if _emitted.size() == 1:
		ok(_emitted[0][0] == "fork", "Start sends the selected map (got %s)" % _emitted[0][0])
		ok(_emitted[0][1] == _overlay._mode, "Start sends the selected mode")
	ok(not _overlay.is_open(), "Start closes the picker")
	# reopening must not replay the previous choice
	_overlay.open("maps")
	await process_frame
	ok(_emitted.size() == 1, "reopening the picker emits nothing")


func test_cancel() -> void:
	await _open(Vector2i(1152, 648))
	if not _tooltip(_overlay):
		return
	_overlay.select_map("labyrinth")
	var back: Button = _overlay._btn_back
	ok(back != null, "explicit Back button exists")
	if back == null:
		return
	back.pressed.emit()
	await process_frame
	ok(_emitted.is_empty(), "Back cancels without starting (emitted %s)" % str(_emitted))
	ok(_overlay.is_open(), "Back returns to the menu, the overlay stays open")
	ok(_overlay._screen == "menu", "Back shows the main menu (got %s)" % _overlay._screen)


func test_modes_exclusive() -> void:
	await _open(Vector2i(1152, 648))
	if not _tooltip(_overlay):
		return
	var mb: Dictionary = _overlay._mode_buttons
	ok(mb.has("endless") and mb.has("campaign"), "both mode buttons exist")
	if not (mb.has("endless") and mb.has("campaign")):
		return
	# Drive the same signal as a real tap. Checking only button_pressed used to
	# miss the gold accent permanently baked into campaign's normal style.
	for mode in ["campaign", "endless", "campaign", "endless"]:
		(mb[mode] as Button).pressed.emit()
		await process_frame
		ok(_overlay._mode == mode, "%s mode is selected through pressed" % mode)
		ok(_count_pressed(mb) == 1, "%s: exactly one mode is pressed (%d)" % [mode, _count_pressed(mb)])
		for key in mb:
			ok((mb[key] as Button).button_pressed == (key == mode),
				"%s: %s has the correct logical state" % [mode, key])
		_check_mode_visual(mb, mode, mode)
	(mb["endless"] as Button).pressed.emit()
	await process_frame
	ok(_count_pressed(mb) == 1, "re-picking the same mode keeps the pair exclusive")
	_check_mode_visual(mb, "endless", "re-pick")

	# Reopening and a real host resize both rebuild the buttons from `_mode`.
	_overlay.open("maps")
	await process_frame
	mb = _overlay._mode_buttons
	ok(_overlay._mode == "endless", "reopening preserves the pending mode")
	_check_mode_visual(mb, "endless", "reopen")
	(root as Window).size = Vector2i(960, 540)
	_holder.size = Vector2(960, 540)
	await process_frame
	await process_frame
	await process_frame
	mb = _overlay._mode_buttons
	_check_mode_visual(mb, "endless", "resize/rebuild")

	_overlay._btn_start.pressed.emit()
	_overlay._btn_start.pressed.emit()
	await process_frame
	ok(_emitted.size() == 1, "mode selection + Start emits exactly once (got %d)" % _emitted.size())
	if _emitted.size() == 1:
		ok(_emitted[0][1] == "endless", "Start sends the actually selected endless mode")


func _same_style(a: StyleBox, b: StyleBox) -> bool:
	if a is StyleBoxTexture and b is StyleBoxTexture:
		return (a as StyleBoxTexture).texture == (b as StyleBoxTexture).texture \
			and (a as StyleBoxTexture).modulate_color == (b as StyleBoxTexture).modulate_color
	if a is StyleBoxFlat and b is StyleBoxFlat:
		return (a as StyleBoxFlat).bg_color == (b as StyleBoxFlat).bg_color \
			and (a as StyleBoxFlat).border_color == (b as StyleBoxFlat).border_color
	return a == b


func _check_mode_visual(mb: Dictionary, selected: String, context: String) -> void:
	var neutral: StyleBox = Kit.WorldTheme.button_styles(false)["normal"]
	var active: StyleBox = Kit.WorldTheme.tab_style(true, false)
	var highlighted := 0
	for key in mb:
		var b := mb[key] as Button
		var normal := b.get_theme_stylebox("normal")
		var pressed := b.get_theme_stylebox("pressed")
		ok(_same_style(normal, neutral), "%s: %s normal style is neutral" % [context, key])
		ok(_same_style(pressed, active), "%s: %s pressed style owns the selection accent" % [context, key])
		var shown := pressed if b.button_pressed else normal
		if not _same_style(shown, neutral):
			highlighted += 1
	ok(highlighted == 1 and (mb[selected] as Button).button_pressed,
		"%s: exactly one visibly highlighted mode (%d)" % [context, highlighted])


func _count_pressed(mb: Dictionary) -> int:
	var n := 0
	for k in mb:
		if (mb[k] as Button).button_pressed:
			n += 1
	return n


func test_preview_switch() -> void:
	await _open(Vector2i(1152, 648))
	if not _tooltip(_overlay):
		return
	var pv = _overlay._preview
	_overlay.select_map("origin")
	await process_frame
	var linear: Array = Maps.routes("origin")
	ok(pv.arm_count() == linear.size(), "linear preview shows every catalog route (%d)" % pv.arm_count())
	ok(pv.start_cell() == (linear[0] as Array)[0], "linear preview starts at the route head")
	ok(pv.end_cell() == (linear[0] as Array)[(linear[0] as Array).size() - 1],
		"linear preview ends at the route tail")
	ok(pv.map_name() == String(Maps.find("origin")["name"]), "preview shows the catalog name")
	ok(pv.hint() != "", "preview carries a short hint")
	ok(not pv.is_fork(), "origin is not a fork")

	_overlay.select_map("fork")
	await process_frame
	var arms: Array = Maps.routes("fork")
	ok(arms.size() == 2, "fork preview exposes both arms from Maps.routes (%d)" % arms.size())
	ok(pv.arm_count() == 2, "preview counts both fork arms (%d)" % pv.arm_count())
	ok(pv.is_fork(), "preview knows the map is a fork")
	if arms.size() == 2:
		var a0: Array = arms[0]
		var a1: Array = arms[1]
		ok(pv.start_cell() == a0[0] and a0[0] == a1[0],
			"both arms share one entrance cell (%s)" % str(pv.start_cell()))
		ok(a0[a0.size() - 1] == a1[a1.size() - 1],
			"both arms rejoin at one merge cell")
		ok(pv.end_cell() == (Maps.find("fork")["merge"] as Array)[
			(Maps.find("fork")["merge"] as Array).size() - 1],
			"fork preview ends at the shared exit (%s)" % str(pv.end_cell()))
		var lens: Array = pv.arm_lengths()
		ok(lens.size() == 2 and int(lens[0]) == a0.size() and int(lens[1]) == a1.size(),
			"preview reports both arm lengths (%s)" % str(lens))
	ok(pv.merge_cells().size() > 0, "preview exposes the shared merge tail")
	ok(pv.hint() != "", "fork preview carries a short hint")
	# switching back must fully restore the linear preview, not blend the two
	_overlay.select_map("origin")
	await process_frame
	ok(pv.arm_count() == 1 and not pv.is_fork(), "switching back restores the linear preview")
	ok(pv.merge_cells().is_empty(), "linear preview has no merge tail")


## The legend must be READABLE at the tight reference resolution: bigger text,
## real spacing between the entries, and nothing clipped — items wrap instead of
## the old silent `break`. Pure presentation, so the check reads the preview's own
## legend contract (no pixels needed, works headless).
func test_legend_readability() -> void:
	for res in [Vector2i(1152, 648), Vector2i(960, 540)]:
		await _open(res)
		if not _tooltip(_overlay):
			return
		var pv = _overlay._preview
		if pv == null:
			ok(false, "%dx%d: preview present for the legend check" % [res.x, res.y])
			continue
		if not (pv.has_method("legend_measure") and pv.has_method("legend_entries")
				and pv.has_method("legend_font_size")):
			ok(false, "%dx%d: preview exposes the legend contract (legend_font_size/legend_entries/legend_measure)" % [res.x, res.y])
			continue
		ok(pv.legend_font_size() >= 14,
			"%dx%d: legend text is at least 14 design px (got %d)" % [res.x, res.y, pv.legend_font_size()])
		var width := maxf(120.0, float(pv.size.x) - 16.0)
		var gap := float(pv.legend_measure(width).get("gap", 0.0))
		ok(gap >= 16.0, "%dx%d: legend items are spaced at least 16 px (got %s)" % [res.x, res.y, str(gap)])
		for id in Maps.ids():
			_overlay.select_map(String(id))
			await process_frame
			var m: Dictionary = pv.legend_measure(width)
			ok(bool(m.get("fits", false)),
				"%dx%d: %s legend is not clipped (%s)" % [res.x, res.y, id, str(m)])
			ok(int(m.get("rows", 0)) >= 1,
				"%dx%d: %s legend lays out at least one row (%d)" % [res.x, res.y, id, int(m.get("rows", 0))])
			ok(float(m.get("height", 0.0)) <= float(pv.size.y) - 40.0,
				"%dx%d: %s legend leaves room for the schema (%s of %s)" % [
					res.x, res.y, id, str(m.get("height", 0.0)), str(pv.size.y)])
			var labels: Array = []
			for it in pv.legend_entries():
				labels.append(String((it as Array)[0]))
			ok(labels.has("вход") and labels.has("выход"),
				"%dx%d: %s legend names the entrance and the exit" % [res.x, res.y, id])
			var text_col: Color = m.get("text_color", Kit.C_MUTED)
			ok(_lum(text_col) - _lum(Kit.C_BG.darkened(0.25)) >= 0.5,
				"%dx%d: %s legend text stands out from the schema (%s)" % [res.x, res.y, id, str(text_col)])
		_overlay.select_map("fork")
		await process_frame
		var fork_labels: Array = []
		for it in pv.legend_entries():
			fork_labels.append(String((it as Array)[0]))
		ok(fork_labels.has("слияние"), "%dx%d: fork legend names the merge tail" % [res.x, res.y])
		ok(fork_labels.size() >= 5, "%dx%d: fork legend lists the arms too (%d)" % [res.x, res.y, fork_labels.size()])
		ok(int(pv.legend_measure(width).get("rows", 0)) <= 3,
			"%dx%d: fork legend stays compact (max 3 rows)" % [res.x, res.y])


## Secondary text on the picker (meta line, hint, route readout) has to be legible
## next to the coloured markers: bigger than before and brighter than C_MUTED.
func test_secondary_text_readable() -> void:
	await _open(Vector2i(960, 540))
	if not _tooltip(_overlay):
		return
	var meta = _overlay._preview_meta
	var hint = _overlay._preview_hint
	var route = _overlay._preview_route
	if meta == null or hint == null or route == null:
		ok(false, "preview text labels exist")
		return
	ok(meta.get_theme_font_size("font_size") >= 13,
		"meta line is at least 13 px (got %d)" % meta.get_theme_font_size("font_size"))
	ok(_lum(meta.get_theme_color("font_color")) > _lum(Kit.C_MUTED),
		"meta line is brighter than C_MUTED (%s)" % str(meta.get_theme_color("font_color")))
	ok(hint.get_theme_font_size("normal_font_size") >= 13,
		"hint is at least 13 px (got %d)" % hint.get_theme_font_size("normal_font_size"))
	ok(_lum(hint.get_theme_color("default_color")) > _lum(Kit.C_MUTED),
		"hint is brighter than C_MUTED (%s)" % str(hint.get_theme_color("default_color")))
	ok(route.get_theme_font_size("normal_font_size") >= 12,
		"route readout is at least 12 px (got %d)" % route.get_theme_font_size("normal_font_size"))
	ok(_lum(route.get_theme_color("default_color")) > _lum(Kit.C_MUTED),
		"route readout is brighter than C_MUTED (%s)" % str(route.get_theme_color("default_color")))
	# the whole column still fits the 960x540 panel after the growth
	ok(_inside(_overlay._root, Vector2i(960, 540)), "the bigger text still fits 960x540")


## Graphical run: engine-rendered screenshot after the frame is drawn. The
## overlay is laid out at the design resolution and the window is then set to the
## requested capture size, so the engine applies the same canvas stretch a real
## 960x540 window would — the shot reflects what the player actually sees.
func _shoot(path: String, map_id: String) -> void:
	_cleanup_overlay()
	_emitted.clear()
	(root as Window).size = Vector2i(1152, 648)
	await process_frame
	# Host the overlay directly in the scene root (full-rect), so it lays out at
	# the project design resolution and the engine scales the canvas into the
	# requested window size exactly like a real 960x540 game window.
	_overlay = MenuOverlay.new()
	root.add_child(_overlay)
	_overlay.bind(null, SettingsStore.new(CFG))
	_overlay.new_game_requested.connect(func(mid, mode) -> void: _emitted.append([String(mid), String(mode)]))
	_overlay.open("maps")
	await process_frame
	await process_frame
	_overlay.select_map(map_id)
	await process_frame
	ok(_overlay._selected_map == map_id, "capture shows the requested map %s" % map_id)
	(root as Window).size = _capture_size()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = (root as Window).get_texture().get_image()
	var err := img.save_png(path) if img != null else FAILED
	ok(err == OK, "capture written to %s" % path)
	_cleanup()
