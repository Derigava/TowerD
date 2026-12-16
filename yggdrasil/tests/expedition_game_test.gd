extends SceneTree
## Integration: separate expedition save, UI preparation filter, continue and
## return to the unchanged normal campaign/endless state.

const GameScene = preload("res://scenes/game.tscn")
const Sim = preload("res://scripts/sim.gd")
const Catalog = preload("res://scripts/expedition/catalog.gd")

var _passed := 0
var _failed := 0
var _paths: Array = []

func _initialize() -> void:
	call_deferred("_run")

func ok(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + message)

func _temp(label: String) -> String:
	var p: String = "res://tests/.tmp_expedition_game_%s.json" % label
	_paths.append(p)
	_cleanup(p)
	return p

func _cleanup(path: String) -> void:
	for suffix in ["", ".tmp", ".bak", ".bak.tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)

func _cleanup_all() -> void:
	for p in _paths:
		_cleanup(String(p))

func _new_game(normal_path: String, exp_path: String, name: String):
	var game = GameScene.instantiate()
	game.name = name
	game.save_path = normal_path
	game.expedition_path = exp_path
	root.add_child(game)
	return game

func _drop(game) -> void:
	root.remove_child(game)
	game.free()

func _run() -> void:
	(root as Window).size = Vector2i(1152, 648)
	var normal_path := _temp("normal")
	var exp_path := _temp("exp")
	var game = _new_game(normal_path, exp_path, "ExpeditionGameA")
	await process_frame
	# Seed a normal game and durably save it.
	ok(game.sim.build(Vector2i(0, 2), "turret"), "normal campaign build")
	ok(game.flush_checkpoint(), "normal checkpoint flushed")
	var normal_before: String = FileAccess.get_file_as_string(normal_path)
	var campaign_best: int = game.records.best_wave("campaign")
	var endless_best: int = game.records.best_wave("endless")
	ok(game.save_path != game.expedition_path, "files are separate paths")

	# Open preparation screen through the real menu route.
	game._open_expedition_menu()
	var overlay = game.hud._expedition_overlay
	ok(overlay != null and overlay.visible, "expedition preparation opens")
	ok(overlay._faction_buttons.size() == 6, "six faction buttons built")
	ok(overlay._vow_buttons.size() == 9, "nine vow buttons built")
	ok(not overlay._start_button.disabled == false, "no pre-selected factions disables start")
	overlay._toggle_faction("chrono")
	ok(overlay._validation_text().contains("Хроно"), "single Chrono explained in UI")
	overlay._toggle_faction("legion")
	ok(overlay._validation_text() == "", "Chrono plus attacker faction allowed")
	overlay._toggle_vow("loyalty")
	ok(overlay._validation_text().contains("Обет"), "loyalty rejects two factions")
	overlay._toggle_faction("chrono")
	ok(overlay._validation_text() == "", "loyalty accepts one faction")
	# Reset to a real valid multi-faction start.
	overlay._toggle_all_vows()
	ok(overlay._selected_vows.size() == 9, "take-all selects nine vows")
	overlay._toggle_all_vows()
	ok(overlay._selected_vows.is_empty(), "clear-all removes nine vows")
	overlay._selected_factions = ["legion", "nature"]
	overlay._selected_vows = ["scarcity", "solitude", "isolation", "oblivion"]
	game._expedition_start(overlay._selected_factions.duplicate(), overlay._selected_vows.duplicate())
	ok(FileAccess.file_exists(exp_path), "separate expedition save exists")
	ok(FileAccess.get_file_as_string(normal_path) == normal_before, "normal checkpoint untouched by expedition start")
	ok(game.records.best_wave("campaign") == campaign_best and game.records.best_wave("endless") == endless_best, "normal records untouched")
	ok(game.expedition_store.run != null and game.expedition_store.run.offer_active(), "new run records first supply offer before field")
	ok(overlay.visible and overlay.screen == "supply", "supply offer screen shown before first battle")
	var offer_ids: Array = game.expedition_store.run.offer_ids()
	ok(offer_ids.size() == 3, "three supply cards offered")
	game._expedition_offer_chosen(String(offer_ids[0]), -1)
	ok(game.expedition_store.run.bag.size() == 1 and not game.expedition_store.run.offer_active(), "chosen supply stored in bag")
	ok(overlay.screen == "route", "after supply resolution route/prep screen opens")
	game._expedition_continue()
	ok(game._expedition_mode, "expedition session active")
	ok(game.sim.expedition_active(), "expedition Sim uses explicit battle context")
	ok(game.hud.expedition_session, "HUD switched to expedition session")
	ok(game.expedition_store.run != null and game.expedition_store.run.state == "battle", "new run opened first battle")
	ok(game.expedition_store.run.start["vows"] == ["scarcity", "solitude", "isolation", "oblivion"], "start vows fixed")
	ok(game.sim.material == 70, "Scarcity applies once at fresh field")
	# Shop filter in the real HUD: union of Legion + Nature, no foreign towers.
	var visible_ids: Array = []
	for faction in game.hud._factions:
		visible_ids.append_array(faction["ids"])
	ok(visible_ids.has("turret") and visible_ids.has("roots") and not visible_ids.has("poison"), "HUD shop filtered to chosen factions")
	ok(game.hud._btn_mode.text == "Экспедиция" and game.hud._btn_mode.disabled, "HUD mode locked to expedition")
	ok(game.hud._btn_reset.disabled, "normal reset disabled in expedition")
	# Active run replacement requires explicit confirmation before emitting start.
	var emitted := [0]
	overlay.start_requested.connect(func(_f, _v) -> void: emitted[0] += 1)
	var before_error: String = ""
	if not game.expedition_store.new_run("blocked-replace", 1, ["legion"], [], Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES, false, false):
		before_error = game.expedition_store.last_error
	ok(before_error.contains("подтвержд"), "store refuses active replacement without confirmation")
	overlay.open_setup(game.expedition_store, true)
	overlay._selected_factions = ["legion"]
	overlay._selected_vows = []
	overlay._request_start()
	ok(emitted[0] == 0 and overlay._confirm_replace, "UI shows confirmation instead of replacing active run")
	# Build in the real field and let controller persist checkpoint.
	var free_cell := Vector2i(2, 2)
	ok(game.sim.build_error(free_cell, "turret") == "", "allowed tower can be placed")
	ok(game.sim.build(free_cell, "turret"), "tower built in expedition")
	game._physics_process(1.0 / 60.0)
	var exp_saved: String = FileAccess.get_file_as_string(exp_path)
	ok(exp_saved.contains("\"checkpoint\""), "field checkpoint persisted in expedition save")
	ok(FileAccess.get_file_as_string(normal_path) == normal_before, "normal checkpoint still untouched after field change")

	# Reload everything: normal state stays intact, expedition continues.
	_drop(game)
	var game2 = _new_game(normal_path, exp_path, "ExpeditionGameB")
	await process_frame
	ok(game2.sim.towers.has(Vector2i(0, 2)) and not game2.sim.expedition_active(), "reloaded normal campaign state preserved")
	ok(not game2._expedition_mode, "fresh controller starts in normal mode")
	game2._open_expedition_menu()
	ok(game2.hud._expedition_overlay._continue_button != null, "continue button offered for active run")
	game2._expedition_continue()
	ok(game2._expedition_mode, "continue restores expedition session")
	ok(game2.sim.expedition_active() and game2.sim.towers.has(free_cell), "battle checkpoint restored with tower")
	ok(game2.expedition_store.run.state == "battle" and game2.expedition_store.run.start["vows"].size() == 4, "run start vows and state restored")
	# Return to old campaign: normal state and checkpoint remain byte-identical.
	game2._expedition_to_menu()
	ok(not game2._expedition_mode and game2.hud.expedition_session == false, "returned to normal session")
	ok(game2.sim.towers.has(Vector2i(0, 2)) and not game2.sim.expedition_active(), "old campaign in memory unchanged")
	ok(FileAccess.get_file_as_string(normal_path) == normal_before, "old campaign checkpoint byte-identical after return")
	ok(game2.hud._menu_overlay.visible and game2.hud._menu_overlay.can_continue, "normal menu reopened with continuation")
	# Real loss path: expedition ends without touching normal records or save.
	game2._expedition_start(["legion"], ["fragility"])
	ok(game2.expedition_store.run.offer_active() and game2.expedition_store.run.start["factions"] == ["legion"], "new run with explicit replacement starts")
	game2._expedition_offer_skipped()
	ok(game2.hud._expedition_overlay.screen == "route", "skipped offer reaches route screen")
	game2._expedition_continue()
	ok(game2._expedition_mode, "expedition field opens after offer")
	ok(game2.sim.integrity == 1 and game2.sim.integrity_cap() == 1, "Fragility field starts at one life")
	ok(game2.sim.start_wave(), "wave starts on fragile field")
	for i in range(1200):
		game2._physics_process(1.0 / 60.0)
		if game2.expedition_store.run.state == "lost":
			break
	ok(game2.expedition_store.run.state == "lost", "real leak ends expedition run")
	ok(game2.hud._expedition_overlay.visible and game2.hud._expedition_overlay.screen == "result", "result screen opens after loss")
	ok(game2.expedition_store.profile["won_vows"].is_empty() and game2.expedition_store.profile["unlocked"].is_empty(), "loss grants no marks or mirror")
	ok(FileAccess.get_file_as_string(normal_path) == normal_before, "normal checkpoint untouched after expedition loss")
	ok(game2.records.best_wave("campaign") == campaign_best and game2.records.best_wave("endless") == endless_best, "expedition loss creates no campaign/endless record")
	_drop(game2)
	# "В главное меню" from the setup screen before a run is active must close
	# the expedition overlay instead of leaving it over the main menu.
	var game3 = _new_game(_temp("normal3"), _temp("exp3"), "ExpeditionGameC")
	await process_frame
	game3._open_expedition_menu()
	var overlay3 = game3.hud._expedition_overlay
	ok(overlay3.visible and overlay3.screen == "setup", "setup screen opens from fresh menu")
	var back_button: Button = null
	for node in overlay3.find_children("*", "Button", true, false):
		if node is Button and String((node as Button).text).contains("В главное меню"):
			back_button = node as Button
			break
	ok(back_button != null, "setup offers return to main menu")
	if back_button != null:
		back_button.pressed.emit()
		await process_frame
	ok(not overlay3.visible, "returning from setup closes expedition overlay")
	ok(game3.hud._menu_overlay.visible and game3.hud._menu_overlay._screen == "menu", "main menu is visible after leaving expedition setup")
	_drop(game3)
	_cleanup_all()
	print("expedition_game_test: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)
