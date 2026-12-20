extends SceneTree
## M6 menu + settings overlay (sprint Phase A §4). Verifies the overlay builds its
## three screens, that SettingsStore rows drive working controls, and that the HUD
## hosts the overlay and routes new-game through the public sim API.

const Sim := preload("res://scripts/sim.gd")
const Hud := preload("res://scripts/hud.gd")
const MenuOverlay := preload("res://scripts/ui/menu_overlay.gd")
const SettingsStore := preload("res://scripts/ui/settings_store.gd")

var _pass: int = 0
var _fail: int = 0

func _initialize() -> void:
	call_deferred("_run")


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func _run() -> void:
	(root as Window).size = Vector2i(1152, 648)
	test_overlay_builds_screens()
	test_settings_rows_apply()
	await test_hud_hosts_menu()
	_cleanup()

	print("m6_menu_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


## The overlay is a standalone Control that builds menu/maps/settings without a sim.
func test_overlay_builds_screens() -> void:
	var o := MenuOverlay.new()
	var store := SettingsStore.new("res://tests/.tmp_menu_settings.cfg")
	o.bind(null, store)
	for screen in ["menu", "maps", "settings"]:
		o.open(screen)
		if screen == "menu":
			var buttons := o._root.find_children("*","Button",true,false)
			ok(not buttons.is_empty() and buttons.all(func(b): return b.text not in ["Экспедиции","Expeditions"]), "release menu hides expeditions")
		ok(o.is_open(), "%s screen opens" % screen)
		ok(o._root.get_child_count() > 0, "%s screen has content" % screen)
	o.close()
	ok(not o.is_open(), "close hides the overlay")
	# verify it survived (free the node tree cleanly)
	o.queue_free()


## Settings rows are driven by SettingsStore; applying a bool changes the value.
func test_settings_rows_apply() -> void:
	var store := SettingsStore.new("res://tests/.tmp_menu_settings.cfg")
	var rows: Array = store.rows()
	ok(rows.size() >= 15, "settings expose a full spec (%d rows)" % rows.size())
	var groups: Dictionary = {}
	for r in rows:
		groups[String(r["section"])] = true
	ok(groups.has("audio"), "audio settings section present")
	ok(groups.has("graphics"), "graphics settings section present")
	# applying a change persists through the store API
	var before: bool = store.get_bool("graphics", "show_grid")
	ok(store.apply("graphics", "show_grid", not before), "apply flips show_grid")
	ok(store.get_bool("graphics", "show_grid") == (not before), "applied value reads back")
	store.apply("graphics", "show_grid", before)  # restore


## The HUD hosts the menu overlay and the menu button routes a new game through sim.
func test_hud_hosts_menu() -> void:
	(root as Window).size = Vector2i(1152, 648)
	var s := Sim.new()
	var holder := Control.new()
	holder.size = Vector2(1152, 648)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var hud: Control = Hud.new()
	holder.add_child(hud)
	hud.bind(s)
	hud._relayout()
	await process_frame
	ok(hud._menu_overlay != null, "HUD creates the menu overlay")
	ok(hud._btn_menu != null, "HUD has a menu button")
	# new-game routing through the overlay's signal reaches sim.new_game
	hud._menu_new_game("serpentine", Sim.MODE_CAMPAIGN)
	ok(s.map_id == "serpentine", "menu new-game switched map (got %s)" % s.map_id)
	ok(s.mode == Sim.MODE_CAMPAIGN, "menu new-game set campaign mode")
	hud._btn_wave.pressed.emit()
	ok(s.active_wave_numbers() == [1], "HUD starts the first wave")
	for tick in range(2400):
		s.step(1.0 / 60.0)
		if not s.waves_in_flight():
			break
	hud.refresh()
	ok(not s.waves_in_flight() and not hud._btn_wave.disabled, "second wave is reachable")
	ok(hud._lbl_mat.text.contains("2/50"), "campaign displays the true goal")
	var bank := s.material
	hud._btn_wave.pressed.emit()
	ok(s.active_wave_numbers() == [2], "HUD starts the second wave")
	var resumed := Sim.new()
	ok(resumed.restore(s.checkpoint()) and resumed.wave == 2 and resumed.material == bank,
		"active wave two rolls back to its own budget, not the first wave")
	s.step(1.0 / 60.0)
	hud.refresh()
	var before := s.material
	hud._btn_wave.pressed.emit()
	ok(s.active_wave_numbers() == [2, 3] and s.material == before + Sim.OVERLAP_BONUS,
		"a live enemy unlocks a paid overlap through the HUD")
	hud.queue_free()
	holder.queue_free()


func _cleanup() -> void:
	var p := "res://tests/.tmp_menu_settings.cfg"
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
