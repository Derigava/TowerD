extends RefCounted

static func _connect_expedition_ui(game) -> void:
	if game.hud == null:
		return
	if game.hud.has_signal("expedition_requested") and not game.hud.expedition_requested.is_connected(game._open_expedition_menu):
		game.hud.expedition_requested.connect(game._open_expedition_menu)
	if game.hud.has_signal("normal_game_requested") and not game.hud.normal_game_requested.is_connected(game._normal_game_from_menu):
		game.hud.normal_game_requested.connect(game._normal_game_from_menu)
	var overlay = game.hud.get("_expedition_overlay")
	if overlay == null:
		return
	if not overlay.start_requested.is_connected(game._expedition_start):
		overlay.start_requested.connect(game._expedition_start)
	if not overlay.continue_requested.is_connected(game._expedition_continue):
		overlay.continue_requested.connect(game._expedition_continue)
	if not overlay.route_requested.is_connected(game._expedition_choose_route):
		overlay.route_requested.connect(game._expedition_choose_route)
	if not overlay.menu_requested.is_connected(game._expedition_to_menu):
		overlay.menu_requested.connect(game._expedition_to_menu)
	if not overlay.result_acknowledged.is_connected(game._expedition_acknowledge_result):
		overlay.result_acknowledged.connect(game._expedition_acknowledge_result)
	if not overlay.offer_chosen.is_connected(game._expedition_offer_chosen):
		overlay.offer_chosen.connect(game._expedition_offer_chosen)
	if not overlay.offer_skipped.is_connected(game._expedition_offer_skipped):
		overlay.offer_skipped.connect(game._expedition_offer_skipped)
	if not overlay.mirror_acknowledged.is_connected(game._expedition_mirror_acknowledged):
		overlay.mirror_acknowledged.connect(game._expedition_mirror_acknowledged)
	if not overlay.gift_chosen.is_connected(game._expedition_gift_chosen):
		overlay.gift_chosen.connect(game._expedition_gift_chosen)
	if not overlay.gift_skipped.is_connected(game._expedition_gift_skipped):
		overlay.gift_skipped.connect(game._expedition_gift_skipped)
	if game.hud.has_signal("axis_changed") and not game.hud.axis_changed.is_connected(game._expedition_axis_changed):
		game.hud.axis_changed.connect(game._expedition_axis_changed)
	if game.hud.has_signal("axis_cleared") and not game.hud.axis_cleared.is_connected(game._expedition_axis_cleared):
		game.hud.axis_cleared.connect(game._expedition_axis_cleared)
	if game.hud.has_signal("supply_use_requested") and not game.hud.supply_use_requested.is_connected(game._expedition_use_supply):
		game.hud.supply_use_requested.connect(game._expedition_use_supply)

# ---------------------------------------------------------------- expeditions
## A separate run/store and a separate Sim. The normal Sim stays alive untouched;
## all normal autosaves and records are disabled while _expedition_mode is true.
static func _expedition_physics(game, delta: float) -> void:
	if game._expedition_awaiting_commit:
		game._expedition_commit_retry = maxf(0.0, game._expedition_commit_retry - delta)
		if game._expedition_commit_retry <= 0.0:
			_try_commit_expedition_result(game)
		return
	if game.sim == null or game.expedition_store == null or game.expedition_store.run == null:
		return
	if game.sim.phase == "win" or game.sim.phase == "loss":
		_handle_expedition_terminal(game)
		return
	if game.sim.phase == "active" and not game.sim.paused:
		for substep in range(game.sim.speed):
			if game.sim.phase != "active" or (game.sim.phase == "win" or game.sim.phase == "loss"):
				break
			game._battle_step(delta)
	if game.sim.phase == "win" or game.sim.phase == "loss":
		_handle_expedition_terminal(game)
	else:
		game._sync_expedition_progress(false)

static func _sync_expedition_progress(game, force: bool) -> void:
	if game.expedition_store == null or game.expedition_store.run == null:
		return
	var run = game.expedition_store.run
	if run.state != "battle" or game.sim == null or not game.sim.has_method("expedition_active") or not game.sim.expedition_active():
		return
	if game.sim.phase == "win" or game.sim.phase == "loss":
		_handle_expedition_terminal(game)
		return
	if game._expedition_awaiting_commit:
		return
	if not force and game._expedition_saved_rev == game.sim.revision:
		return
	var checkpoint: Dictionary = game.sim.checkpoint()
	if checkpoint.is_empty():
		return
	var started: bool = bool(game.sim.battle_context.get("started", false))
	if not run.capture_battle(checkpoint, started):
		game._notice("Экспедиция: " + String(run.last_error))
		return
	if game.expedition_store.save():
		game._expedition_saved_rev = game.sim.revision
	else:
		game._notice("Экспедиция: " + String(game.expedition_store.last_error))

static func _handle_expedition_terminal(game) -> void:
	if game._expedition_terminal_handled:
		return
	var run = game.expedition_store.run if game.expedition_store != null else null
	if run == null or run.state != "battle":
		return
	game._expedition_terminal_handled = true
	var won: bool = game.sim.phase == "win"
	if not run.finish_battle(won, int(game.sim.integrity)):
		game._notice("Экспедиция: " + String(run.last_error))
		return
	if run.state == "result":
		game._expedition_awaiting_commit = true
		game._expedition_commit_retry = 0.0
		_try_commit_expedition_result(game)
		return
	if not game.expedition_store.save():
		game._notice("Экспедиция: " + String(game.expedition_store.last_error))
		return
	_show_expedition_store_screen(game)

static func _try_commit_expedition_result(game) -> void:
	if game.expedition_store == null:
		return
	if game.expedition_store.commit_result():
		game._expedition_awaiting_commit = false
		game._expedition_commit_retry = 0.0
		_show_expedition_store_screen(game)
	else:
		game._expedition_commit_retry = 2.0
		game._notice("Экспедиция: " + String(game.expedition_store.last_error))

static func _show_expedition_store_screen(game) -> void:
	if game.hud == null or game.expedition_store == null or game.expedition_store.run == null:
		return
	var overlay = game.hud.get("_expedition_overlay")
	if overlay == null:
		return
	var run = game.expedition_store.run
	if run.offer_active():
		overlay.open_supply(game.expedition_store)
		return
	if game.expedition_store.profile.get("pending_scene") != null and run.state == "result":
		overlay.open_mirror(game.expedition_store)
		return
	var state: String = run.state
	if state == "result" or state == "lost":
		overlay.open_result(game.expedition_store)
	else:
		overlay.open_route(game.expedition_store)

static func _open_expedition_menu(game) -> void:
	if game.expedition_store == null:
		game._notice("Сохранение экспедиций недоступно")
		return
	var overlay = game.hud.get("_expedition_overlay") if game.hud != null else null
	if overlay == null:
		return
	if game._expedition_mode and game._expedition_sim != null and game._expedition_sim.phase == "active":
		game._expedition_sim.paused = true
	if game.expedition_store.is_blocked():
		overlay.open_setup(game.expedition_store)
		overlay.show_message("Сохранение экспедиции не прочитано: " + String(game.expedition_store.last_error))
		game._notice("Прогресс экспедиции не прочитан; файл не изменяется до восстановления.")
		return
	var run = game.expedition_store.run
	if run != null and run.offer_active():
		overlay.open_supply(game.expedition_store)
		return
	if game.expedition_store.profile.get("pending_scene") != null and run != null and run.state == "result":
		overlay.open_mirror(game.expedition_store)
		return
	if run != null and run.state in ["prepare", "battle", "route"]:
		overlay.open_setup(game.expedition_store, true)
	else:
		overlay.open_setup(game.expedition_store)

static func _next_expedition_id(game) -> String:
	game._expedition_run_seq += 1
	return "run-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), game._expedition_run_seq]

static func _expedition_seed(game) -> int:
	return int(Time.get_ticks_usec() & 0x7fffffff)

static func _expedition_start(game, factions: Array, vows: Array) -> void:
	if game.expedition_store == null or game.expedition_store.is_blocked():
		game._notice("Сохранение экспедиций недоступно")
		return
	var replace_confirmed: bool = game.expedition_store.run != null and game.expedition_store.run.state in ["prepare", "battle", "route"]
	var mirror_enabled_on_start: bool = false
	var overlay = game.hud.get("_expedition_overlay") if game.hud != null else null
	if overlay != null:
		mirror_enabled_on_start = bool(overlay.selected_mirror)
	if game._expedition_mode and game._expedition_sim != null:
		game._expedition_sim.paused = true
	if not game.expedition_store.new_run(
		_next_expedition_id(game),
		_expedition_seed(game),
		factions,
		vows,
		game.Sim.FACTIONS,
		game.Sim.ATTACKERS,
		game.Sim.TYPES,
		mirror_enabled_on_start,
		replace_confirmed
	):
		game._notice("Экспедиция: " + String(game.expedition_store.last_error))
		return
	if game.hud != null and overlay != null:
		overlay.open_supply(game.expedition_store)

static func _begin_expedition_battle(game) -> void:
	if game.expedition_store == null or game.expedition_store.run == null:
		return
	var run = game.expedition_store.run
	if run.state != "prepare":
		_show_expedition_store_screen(game)
		return
	var context: Dictionary = run.open_battle()
	if context.is_empty():
		game._notice("Экспедиция: " + String(run.last_error))
		return
	var field = game.Sim.new()
	if not field.new_expedition(String(context["map"]), context):
		game._notice("Экспедиция: " + String(field.last_error))
		return
	if run.has_supply("time_tear"):
		field.enable_battle_history()
	if not run.capture_battle(field.checkpoint(), false):
		game._notice("Экспедиция: " + String(run.last_error))
		return
	if not game.expedition_store.save():
		game._notice("Экспедиция: " + String(game.expedition_store.last_error))
		return
	game._attach_expedition_sim(field)

static func _expedition_choose_route(game, map_id: String) -> void:
	if game.expedition_store == null or game.expedition_store.run == null:
		return
	var run = game.expedition_store.run
	if not run.choose_route(map_id):
		game._notice("Экспедиция: " + String(run.last_error))
		return
	if not game.expedition_store.save():
		game._notice("Экспедиция: " + String(game.expedition_store.last_error))
		return
	_begin_expedition_battle(game)

static func _expedition_offer_chosen(game, supply_id: String, replace_slot: int) -> void:
	if game.expedition_store == null or game.expedition_store.run == null:
		return
	var run = game.expedition_store.run
	if not run.resolve_offer(supply_id, replace_slot):
		game._notice("Экспедиция: " + String(run.last_error))
		return
	if not game.expedition_store.save():
		game._notice("Экспедиция: " + String(game.expedition_store.last_error))
		return
	_show_expedition_store_screen(game)

static func _expedition_offer_skipped(game) -> void:
	if game.expedition_store == null or game.expedition_store.run == null:
		return
	var run = game.expedition_store.run
	if not run.resolve_offer("", -1):
		game._notice("Экспедиция: " + String(run.last_error))
		return
	if not game.expedition_store.save():
		game._notice("Экспедиция: " + String(game.expedition_store.last_error))
		return
	_show_expedition_store_screen(game)

static func _expedition_mirror_acknowledged(game) -> void:
	if game.expedition_store == null or game.expedition_store.is_blocked():
		return
	if not game.expedition_store.acknowledge_mirror_scene():
		game._notice("Экспедиция: " + String(game.expedition_store.last_error))
		return
	_show_expedition_store_screen(game)

static func _expedition_gift_chosen(game, supply_id: String) -> void:
	if game.expedition_store == null or game.expedition_store.is_blocked():
		return
	if not game.expedition_store.set_next_supply(supply_id):
		game._notice("Экспедиция: " + String(game.expedition_store.last_error))
		return
	_rebuild_expedition_overlay(game)

static func _expedition_gift_skipped(game) -> void:
	if game.expedition_store == null or game.expedition_store.is_blocked():
		return
	if not game.expedition_store.clear_next_supply():
		game._notice("Экспедиция: " + String(game.expedition_store.last_error))
		return
	_rebuild_expedition_overlay(game)

static func _rebuild_expedition_overlay(game) -> void:
	if game.hud == null or game.expedition_store == null or game.expedition_store.run == null:
		return
	var overlay = game.hud.get("_expedition_overlay")
	if overlay == null or not overlay.visible:
		return
	match String(overlay.screen):
		"result":
			overlay.open_result(game.expedition_store)
		"setup":
			overlay.open_setup(game.expedition_store, true)
		"route":
			overlay.open_route(game.expedition_store)
		"supply":
			overlay.open_supply(game.expedition_store)
		"mirror":
			overlay.open_mirror(game.expedition_store)

static func _expedition_axis_changed(game, a: Vector2, b: Vector2) -> void:
	if game.expedition_store == null or game.expedition_store.run == null or game.expedition_store.run.state != "battle":
		return
	var run = game.expedition_store.run
	if game._expedition_mode and game.sim != null and game.sim.has_method("mirror_axis_data"):
		if not game.sim.set_mirror_axis(a, b):
			game._notice("Экспедиция: " + String(game.sim.last_error))
			return
	if not run.set_axis(a.x, a.y, b.x, b.y):
		game._notice("Экспедиция: " + String(run.last_error))
		return
	if game.sim != null and game.sim.has_method("expedition_active") and game.sim.expedition_active():
		run.capture_battle(game.sim.checkpoint(), bool(game.sim.battle_context.get("started", false)))
		game._expedition_saved_rev = game.sim.revision
	if not game.expedition_store.save():
		game._notice("Экспедиция: " + String(game.expedition_store.last_error))

static func _expedition_axis_cleared(game) -> void:
	if game.expedition_store == null or game.expedition_store.run == null or game.expedition_store.run.state != "battle":
		return
	var run = game.expedition_store.run
	if game._expedition_mode and game.sim != null and game.sim.has_method("clear_mirror_axis"):
		if not game.sim.clear_mirror_axis():
			game._notice("Экспедиция: " + String(game.sim.last_error))
			return
	if not run.clear_axis():
		game._notice("Экспедиция: " + String(run.last_error))
		return
	if game.sim != null and game.sim.has_method("expedition_active") and game.sim.expedition_active():
		run.capture_battle(game.sim.checkpoint(), bool(game.sim.battle_context.get("started", false)))
		game._expedition_saved_rev = game.sim.revision
	if not game.expedition_store.save():
		game._notice("Экспедиция: " + String(game.expedition_store.last_error))

static func _expedition_use_supply(game, uid: String, target: Dictionary) -> void:
	if game.expedition_store == null or game.expedition_store.run == null or not game._expedition_mode:
		return
	var run = game.expedition_store.run
	if run.state != "battle":
		game._notice("Припас можно применить только в бою")
		return
	var index: int = run.find_supply(uid)
	if index < 0:
		game._notice("Экземпляр припаса не найден")
		return
	var item_id: String = String((run.bag[index] as Dictionary).get("id", ""))
	var applied: bool = false
	match item_id:
		"last_argument":
			var cval = target.get("cell", game.Sim.SENTINEL)
			var cell: Vector2i = cval if cval is Vector2i else game.Sim.SENTINEL
			applied = game.sim.use_last_argument(cell, target.get("target", {}))
		"second_tree":
			applied = game.sim.plant_second_tree(target.get("point", {}))
		"giant_ashes":
			applied = game.sim.use_giant_ashes(int(target.get("wave", -1)))
		"twin_coin":
			var sval = target.get("source", game.Sim.SENTINEL)
			var source: Vector2i = sval if sval is Vector2i else game.Sim.SENTINEL
			applied = game.sim.use_twin_coin(uid, source, target.get("positions", []))
		"time_tear":
			applied = game.sim.use_time_tear()
		_:
			applied = false
	if not applied:
		game._notice("Припас: " + (String(game.sim.last_error) if String(game.sim.last_error) != "" else "действие недоступно"))
		if game.hud != null:
			game.hud.refresh()
		return
	if not run.consume_supply(uid):
		game._notice("Экспедиция: " + String(run.last_error))
		return
	if not run.has_supply("time_tear") and game.sim.has_method("disable_battle_history"):
		game.sim.disable_battle_history()
	if not run.capture_battle(game.sim.checkpoint(), bool(game.sim.battle_context.get("started", false))):
		game._notice("Экспедиция: " + String(run.last_error))
	else:
		game._expedition_saved_rev = game.sim.revision
	if not game.expedition_store.save():
		game._notice("Экспедиция: " + String(game.expedition_store.last_error))
	else:
		var title: String = String(game.ExpeditionCatalog.supply(item_id).get("title", item_id))
		game._notice("Припас использован: " + title)
	if game.hud != null:
		game.hud.refresh()

static func _expedition_continue(game) -> void:
	if game.expedition_store == null or game.expedition_store.is_blocked():
		game._notice("Сохранение экспедиций недоступно")
		return
	var run = game.expedition_store.run
	if run == null:
		_open_expedition_menu(game)
		return
	if run.offer_active():
		if game.hud != null and game.hud.get("_expedition_overlay") != null:
			game.hud._expedition_overlay.open_supply(game.expedition_store)
		return
	if game.expedition_store.profile.get("pending_scene") != null and run.state == "result":
		if game.hud != null and game.hud.get("_expedition_overlay") != null:
			game.hud._expedition_overlay.open_mirror(game.expedition_store)
		return
	# If the live field belongs to this battle, resume it without rolling back to
	# its saved baseline.
	if game._expedition_mode and game._expedition_sim != null and run.state == "battle" and game.sim == game._expedition_sim:
		if game.sim.phase != "win" and game.sim.phase != "loss":
			game.sim.paused = false
			if game.hud != null and game.hud.get("_expedition_overlay") != null:
				game.hud.get("_expedition_overlay").close()
			if game.hud != null:
				game.hud._menu_overlay.close()
			return
	if run.state == "prepare":
		_begin_expedition_battle(game)
		return
	if run.state == "route":
		_show_expedition_store_screen(game)
		return
	if run.state == "result" or run.state == "lost":
		_show_expedition_store_screen(game)
		return
	if run.state == "battle":
		_resume_expedition_battle(game)

static func _resume_expedition_battle(game) -> void:
	var run = game.expedition_store.run
	if run == null or run.state != "battle" or not (run.battle is Dictionary):
		return
	var context: Dictionary = run.battle
	var field = game.Sim.new()
	var checkpoint = context.get("checkpoint", {})
	if checkpoint is Dictionary and not (checkpoint as Dictionary).is_empty():
		if not field.restore(checkpoint):
			if not field.new_expedition(String(context.get("map", "")), context):
				game._notice("Экспедиция: " + String(field.last_error))
				return
	else:
		if not field.new_expedition(String(context.get("map", "")), context):
			game._notice("Экспедиция: " + String(field.last_error))
			return
	if run.has_supply("time_tear"):
		field.enable_battle_history()
	game._attach_expedition_sim(field)

static func _attach_expedition_sim(game, field) -> void:
	if not game._expedition_mode:
		# Preserve the ordinary campaign/endless save before swapping the HUD's Sim.
		if game._save_allowed() and game.sim.revision != game.saved_revision and game.sim.phase in ["active", "prep"]:
			game.flush_checkpoint()
		game._store.wait_idle()
		game._writing = false
		if game._normal_sim == null:
			game._normal_sim = game.sim
	game._expedition_mode = true
	game._expedition_sim = field
	game.sim = field
	game._expedition_saved_rev = field.revision
	game._expedition_terminal_handled = false
	game._expedition_awaiting_commit = false
	game._expedition_commit_retry = 0.0
	if game.hud != null:
		game.hud.expedition_session = true
		game.hud.expedition_store = game.expedition_store
		if game.hud.get("_menu_overlay") != null:
			game.hud._menu_overlay.close()
		if game.hud.get("_expedition_overlay") != null:
			game.hud._expedition_overlay.close()
		game.hud.bind(game.sim)
		game.hud._clear_selection()
		game.hud._reset_view()
		game.hud.refresh()

static func _restore_normal_sim(game) -> void:
	if not game._expedition_mode:
		return
	game._sync_expedition_progress(true)
	if game._expedition_awaiting_commit:
		_try_commit_expedition_result(game)
	if game._expedition_sim != null:
		game._expedition_sim.paused = true
	game._expedition_mode = false
	game._expedition_sim = null
	game.sim = game._normal_sim
	if game.sim == null:
		game.sim = game.Sim.new()
		game._normal_sim = game.sim
	if game.hud != null:
		game.hud.expedition_session = false
		if game.hud.get("_expedition_overlay") != null:
			game.hud._expedition_overlay.close()
		game.hud.bind(game.sim)
		game.hud._clear_selection()
		game.hud._reset_view()
		game.hud.refresh()

static func _expedition_to_menu(game) -> void:
	if game._expedition_mode:
		_restore_normal_sim(game)
	if game.hud == null:
		return
	# "В главное меню" can be pressed from the setup screen before a run is
	# started (when no expedition Sim is attached). The expedition overlay must
	# still be closed, otherwise its full-screen backdrop stays over the menu.
	var expedition_overlay = game.hud.get("_expedition_overlay")
	if expedition_overlay != null:
		expedition_overlay.close()
	var menu_overlay = game.hud.get("_menu_overlay")
	if menu_overlay == null:
		return
	if game.sim != null and String(game.sim.phase) == "active" and not bool(game.sim.paused):
		game.sim.paused = true
	menu_overlay.can_continue = game._normal_has_save
	menu_overlay.bind(game.sim, game.hud._settings_store)
	menu_overlay.open("menu")

static func _expedition_acknowledge_result(game) -> void:
	if game.expedition_store == null or game.expedition_store.is_blocked():
		return
	if game.expedition_store.profile.get("pending_scene") != null:
		if not game.expedition_store.acknowledge_mirror_scene():
			game._notice("Экспедиция: " + String(game.expedition_store.last_error))

static func _normal_game_from_menu(game, map_id: String, game_mode: String) -> void:
	if not game._expedition_mode:
		return
	_restore_normal_sim(game)
	if game.hud != null:
		if game.hud.get("_expedition_overlay") != null:
			game.hud._expedition_overlay.close()
		game.hud._menu_new_game(map_id, game_mode)
