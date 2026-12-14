extends SceneTree
## Stage-2 real route: five genuine Sim battles, eight waves each, no supplies.
## Both fork branches are covered by two complete runs:
##   nature (single faction):      origin -> serpentine -> fork -> labyrinth -> root_bend
##   nature+cult+chrono (mixed):   origin -> root_bend  -> fork -> serpentine -> root_bend
## Every battle uses only public build/upgrade/start_wave/cast_roots/step through
## the real Game controller, including its separate expedition save.

const GameScene = preload("res://scenes/game.tscn")
const Sim = preload("res://scripts/sim.gd")
const Placement = preload("res://scripts/m2/placement.gd")
const StoreModel = preload("res://scripts/expedition/store.gd")
const DT := 1.0 / 60.0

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
	var p: String = "res://tests/.tmp_expedition_route_%s.json" % label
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

func _score_cell(s, cell: Vector2i, route_cells: Array) -> float:
	var p: Vector2 = Placement.point(cell)
	var score := 0.0
	for rc in route_cells:
		var d: float = p.distance_to(Placement.point(rc))
		if d < 0.1:
			return -1.0
		score += maxf(0.0, 3.0 - d)
		if d <= 2.5:
			score += 1.5
	return score

func _best_cell(s, id: String, route_cells: Array) -> Vector2i:
	var best := Vector2i(-9999, -9999)
	var best_score := -INF
	for y in range(7):
		for x in range(15):
			for oy in [0.0, 0.25, 0.75]:
				for ox in [0.0, 0.25, 0.75]:
					var key: Vector2i = Placement.key(Vector2(x + 0.5 + ox, y + 0.5 + oy))
					if s.build_error(key, id) != "":
						continue
					var score: float = _score_cell(s, key, route_cells)
					if score > best_score:
						best_score = score
						best = key
	return best

func _buy(s, order: Array, route_cells: Array) -> void:
	for id_value in order:
		var id: String = String(id_value)
		if int(s.material) < int(Sim.TYPES[id]["cost"]):
			continue
		var count := 0
		for t in s.towers.values():
			if String(t["id"]) == id:
				count += 1
		if count >= 10:
			continue
		var cell := _best_cell(s, id, route_cells)
		if cell.x > -9000:
			s.build(cell, id)
	var guard := 0
	while guard < 80:
		guard += 1
		var pick := Vector2i(-9999, -9999)
		var best_cost := 1 << 30
		for c in s.towers:
			var tracks: Dictionary = s.upgrade_tracks(c)
			if not tracks.has("damage"):
				continue
			var cost := int(tracks["damage"]["cost"])
			if cost < 0 or cost > int(s.material):
				continue
			if cost < best_cost:
				best_cost = cost
				pick = c
		if pick.x < -9000 or not s.upgrade_stat(pick, "damage"):
			break

func _play_route(game, factions: Array, order: Array, choice_one: String, choice_two: String, collected: Dictionary, label: String) -> void:
	var expected_maps: Array = ["origin", choice_one, "fork", choice_two, "root_bend"]
	ok(game.expedition_store.run != null and game.expedition_store.run.state == "battle", "%s: run opens battle" % label)
	for stage in range(5):
		var run = game.expedition_store.run
		ok(run != null and run.stage == stage and run.state == "battle", "%s stage %d: battle state" % [label, stage])
		ok(game.sim.map_id == String(expected_maps[stage]), "%s stage %d: map %s" % [label, stage, String(expected_maps[stage])])
		collected["maps"].append(String(game.sim.map_id))
		var route_cells: Array = game.sim.route_cells().keys()
		var saw_warden := false
		for wave_num in range(1, 9):
			_buy(game.sim, order, route_cells)
			ok(game.sim.start_wave(), "%s stage %d wave %d starts" % [label, stage, wave_num])
			ok(int(game.sim.active_wave_numbers()[0]) == wave_num, "%s stage %d launches exact wave %d" % [label, stage, wave_num])
			var ticks := 0
			while ticks < 7200 and (game.sim.waves_in_flight() or not game.sim.enemies.is_empty()):
				for e in game.sim.enemies:
					if e.has("warden"):
						saw_warden = true
				if not game.sim.roots_spent:
					for e in game.sim.enemies:
						if float(e.get("progress", 0.0)) >= 8.0 or (e.has("warden") and float(e.get("windup", 99.0)) <= 0.6):
							game.sim.cast_roots()
							break
				game._physics_process(DT)
				ticks += 1
				if game.expedition_store.run.state != "battle":
					break
			ok(ticks < 7200, "%s stage %d wave %d finishes without timeout" % [label, stage, wave_num])
			if game.expedition_store.run.state == "lost" or game.sim.phase == "loss":
				ok(false, "%s stage %d wave %d unexpected loss (integrity %d)" % [label, stage, wave_num, int(game.sim.integrity)])
				return
		ok(bool(game.expedition_store.run.completed[stage]), "%s stage %d recorded completion" % [label, stage])
		ok(int(game.expedition_store.run.integrity) == int(game.sim.integrity), "%s stage %d carries health" % [label, stage])
		ok(game.expedition_store.run.integrity > 0, "%s stage %d survives with positive integrity" % [label, stage])
		if stage == 4:
			ok(saw_warden, "%s final battle contains the real warden" % label)
		else:
			ok(not saw_warden, "%s stage %d has no warden" % [label, stage])
		ok(not game.sim.can_start() and not game.sim.start_wave(), "%s stage %d refuses wave 9" % [label, stage])
		# Same health saved on disk after every transition.
		var check_store = StoreModel.new(game.expedition_path)
		ok(not check_store.is_blocked() and check_store.run != null, "%s stage %d reloads separate save" % [label, stage])
		ok(int(check_store.run.integrity) == int(game.expedition_store.run.integrity), "%s stage %d persisted health" % [label, stage])
		ok(FileAccess.get_file_as_string(game.save_path) == String(collected["normal_before"]), "%s stage %d normal checkpoint unchanged" % [label, stage])
		ok(game.records.best_wave("campaign") == int(collected["campaign_best"]) and game.records.best_wave("endless") == int(collected["endless_best"]), "%s stage %d normal records unchanged" % [label, stage])
		if stage < 4:
			ok(game.expedition_store.run.offer_active() and game.hud._expedition_overlay.screen == "supply", "%s stage %d offers supply after battle" % [label, stage])
			game._expedition_offer_skipped()
			ok(game.expedition_store.run.bag.is_empty(), "%s stage %d remains item-free route" % [label, stage])
			ok(game.hud._expedition_overlay.visible and game.hud._expedition_overlay.screen == "route", "%s stage %d shows route/camp screen" % [label, stage])
			if stage == 0 or stage == 2:
				var choice: String = choice_one if stage == 0 else choice_two
				ok(game.expedition_store.run.state == "route" and game.expedition_store.run.options().has(choice), "%s stage %d offers fork choice %s" % [label, stage, choice])
				game._expedition_choose_route(choice)
			else:
				ok(game.expedition_store.run.state == "prepare", "%s stage %d advances to next prepared field" % [label, stage])
				game._expedition_continue()
	ok(game.expedition_store.run.state == "result" and game.expedition_store.run.is_complete(), "%s: complete five-battle result" % label)
	ok(game.expedition_store.profile.get("last_award_run") == game.expedition_store.run.id, "%s: result committed once" % label)
	ok(game.hud._expedition_overlay.visible and game.hud._expedition_overlay.screen == "result", "%s: result screen visible" % label)
	ok(game.expedition_store.profile.get("won_vows", []).is_empty() and game.expedition_store.profile.get("unlocked", []).is_empty(), "%s: no-vow run grants no marks or mirror" % label)
	game._expedition_acknowledge_result()

func _run() -> void:
	(root as Window).size = Vector2i(1152, 648)
	var normal_path := _temp("normal")
	var exp_path := _temp("exp")
	var game = GameScene.instantiate()
	game.name = "ExpeditionRouteGame"
	game.save_path = normal_path
	game.expedition_path = exp_path
	root.add_child(game)
	await process_frame
	ok(game.sim.build(Vector2i(0, 2), "turret"), "normal campaign tower built before route")
	ok(game.flush_checkpoint(), "normal checkpoint saved before route")
	var collected: Dictionary = {
		"normal_before": FileAccess.get_file_as_string(normal_path),
		"campaign_best": game.records.best_wave("campaign"),
		"endless_best": game.records.best_wave("endless"),
		"maps": [],
	}
	var nature_order := ["roots", "seeds", "roots", "collector", "roots", "roots", "seeds", "roots"]
	game._expedition_start(["nature"], [])
	ok(game.expedition_store.run.offer_active() and game.hud._expedition_overlay.screen == "supply", "single-faction run starts with supply offer")
	game._expedition_offer_skipped()
	ok(game.expedition_store.run.bag.is_empty(), "single-faction route starts without supplies")
	game._expedition_continue()
	ok(game._expedition_mode, "single-faction route field opens")
	_play_route(game, ["nature"], nature_order, "serpentine", "labyrinth", collected, "nature")
	# Second complete route with mixed factions and the other fork choices.
	var mixed_order := ["tentacles", "slow", "tentacles", "roots", "tentacles", "roots", "tentacles", "tentacles"]
	game._expedition_start(["nature", "cult", "chrono"], [])
	ok(game.expedition_store.run.offer_active() and game.expedition_store.run.start["factions"] == ["nature", "cult", "chrono"], "mixed-faction run starts with supply offer")
	game._expedition_offer_skipped()
	ok(game.expedition_store.run.bag.is_empty(), "mixed-faction route starts without supplies")
	game._expedition_continue()
	ok(game._expedition_mode, "mixed-faction route field opens")
	_play_route(game, ["nature", "cult", "chrono"], mixed_order, "root_bend", "serpentine", collected, "mixed")
	ok(collected["maps"] == ["origin", "serpentine", "fork", "labyrinth", "root_bend", "origin", "root_bend", "fork", "serpentine", "root_bend"], "both real routes visited expected maps and both forks")
	# Restore normal menu and verify the old campaign is byte-for-byte intact.
	game._expedition_to_menu()
	ok(not game._expedition_mode and game.sim.towers.has(Vector2i(0, 2)) and not game.sim.expedition_active(), "route returns to original campaign state")
	ok(FileAccess.get_file_as_string(normal_path) == String(collected["normal_before"]), "route leaves normal checkpoint byte-identical")
	ok(game.records.best_wave("campaign") == int(collected["campaign_best"]) and game.records.best_wave("endless") == int(collected["endless_best"]), "route leaves normal records unchanged")
	root.remove_child(game)
	game.free()
	_cleanup_all()
	print("expedition_route_test: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)
