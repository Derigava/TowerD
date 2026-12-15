extends RefCounted
# generated module: game_expedition.gd

static func _connect_expedition_ui(_gamer) -> void:
	if _gamer.hud == null:
		return
	if _gamer.hud.has_signal("expedition_requested") and not _gamer.hud.expedition_requested.is_connected(_gamer._open_expedition_menu):
		_gamer.hud.expedition_requested.connect(_gamer._open_expedition_menu)
	if _gamer.hud.has_signal("normal_game_requested") and not _gamer.hud.normal_game_requested.is_connected(_gamer._normal_game_from_menu):
		_gamer.hud.normal_game_requested.connect(_gamer._normal_game_from_menu)
	var overlay = _gamer.hud.get("_expedition_overlay")
	if overlay == null:
		return
	if not overlay.start_requested.is_connected(_gamer._expedition_start):
		overlay.start_requested.connect(_gamer._expedition_start)
	if not overlay.continue_requested.is_connected(_gamer._expedition_continue):
		overlay.continue_requested.connect(_gamer._expedition_continue)
	if not overlay.route_requested.is_connected(_gamer._expedition_choose_route):
		overlay.route_requested.connect(_gamer._expedition_choose_route)
	if not overlay.menu_requested.is_connected(_gamer._expedition_to_menu):
		overlay.menu_requested.connect(_gamer._expedition_to_menu)
	if not overlay.result_acknowledged.is_connected(_gamer._expedition_acknowledge_result):
		overlay.result_acknowledged.connect(_gamer._expedition_acknowledge_result)
	if not overlay.offer_chosen.is_connected(_gamer._expedition_offer_chosen):
		overlay.offer_chosen.connect(_gamer._expedition_offer_chosen)
	if not overlay.offer_skipped.is_connected(_gamer._expedition_offer_skipped):
		overlay.offer_skipped.connect(_gamer._expedition_offer_skipped)
	if not overlay.mirror_acknowledged.is_connected(_gamer._expedition_mirror_acknowledged):
		overlay.mirror_acknowledged.connect(_gamer._expedition_mirror_acknowledged)
	if not overlay.gift_chosen.is_connected(_gamer._expedition_gift_chosen):
		overlay.gift_chosen.connect(_gamer._expedition_gift_chosen)
	if not overlay.gift_skipped.is_connected(_gamer._expedition_gift_skipped):
		overlay.gift_skipped.connect(_gamer._expedition_gift_skipped)
	if _gamer.hud.has_signal("axis_changed") and not _gamer.hud.axis_changed.is_connected(_gamer._expedition_axis_changed):
		_gamer.hud.axis_changed.connect(_gamer._expedition_axis_changed)
	if _gamer.hud.has_signal("axis_cleared") and not _gamer.hud.axis_cleared.is_connected(_gamer._expedition_axis_cleared):
		_gamer.hud.axis_cleared.connect(_gamer._expedition_axis_cleared)
	if _gamer.hud.has_signal("supply_use_requested") and not _gamer.hud.supply_use_requested.is_connected(_gamer._expedition_use_supply):
		_gamer.hud.supply_use_requested.connect(_gamer._expedition_use_supply)

# ---------------------------------------------------------------- expeditions
## A separate run/store and a separate Sim. The normal Sim stays alive untouched;
## all normal autosaves and records are disabled while _expedition_mode is true.
static func _expedition_physics(_gamer, delta: float) -> void:
	if _gamer._expedition_awaiting_commit:
		_gamer._expedition_commit_retry = maxf(0.0, _gamer._expedition_commit_retry - delta)
		if _gamer._expedition_commit_retry <= 0.0:
			_gamer._try_commit_expedition_result()
		return
	if _gamer.sim == null or _gamer.expedition_store == null or _gamer.expedition_store.run == null:
		return
	if _gamer.sim.phase == "win" or _gamer.sim.phase == "loss":
		_gamer._handle_expedition_terminal()
		return
	if _gamer.sim.phase == "active" and not _gamer.sim.paused:
		for substep in range(_gamer.sim.speed):
			if _gamer.sim.phase != "active" or (_gamer.sim.phase == "win" or _gamer.sim.phase == "loss"):
				break
			_gamer.sim.step(delta)
	if _gamer.sim.phase == "win" or _gamer.sim.phase == "loss":
		_gamer._handle_expedition_terminal()
	else:
		_gamer._sync_expedition_progress(false)

static func _sync_expedition_progress(_gamer, force: bool) -> void:
	if _gamer.expedition_store == null or _gamer.expedition_store.run == null:
		return
	var run = _gamer.expedition_store.run
	if run.state != "battle" or _gamer.sim == null or not _gamer.sim.has_method("expedition_active") or not _gamer.sim.expedition_active():
		return
	if _gamer.sim.phase == "win" or _gamer.sim.phase == "loss":
		_gamer._handle_expedition_terminal()
		return
	if _gamer._expedition_awaiting_commit:
		return
	if not force and _gamer._expedition_saved_rev == _gamer.sim.revision:
		return
	var checkpoint: Dictionary = _gamer.sim.checkpoint()
	if checkpoint.is_empty():
		return
	var started: bool = bool(_gamer.sim.battle_context.get("started", false))
	if not run.capture_battle(checkpoint, started):
		_gamer._notice("Экспедиция: " + String(run.last_error))
		return
	if _gamer.expedition_store.save():
		_gamer._expedition_saved_rev = _gamer.sim.revision
	else:
		_gamer._notice("Экспедиция: " + String(_gamer.expedition_store.last_error))

static func _handle_expedition_terminal(_gamer) -> void:
	if _gamer._expedition_terminal_handled:
		return
	var run = _gamer.expedition_store.run if _gamer.expedition_store != null else null
	if run == null or run.state != "battle":
		return
	_gamer._expedition_terminal_handled = true
	var won: bool = _gamer.sim.phase == "win"
	if not run.finish_battle(won, int(_gamer.sim.integrity)):
		_gamer._notice("Экспедиция: " + String(run.last_error))
		return
	if run.state == "result":
		_gamer._expedition_awaiting_commit = true
		_gamer._expedition_commit_retry = 0.0
		_gamer._try_commit_expedition_result()
		return
	if not _gamer.expedition_store.save():
		_gamer._notice("Экспедиция: " + String(_gamer.expedition_store.last_error))
		return
	_gamer._show_expedition_store_screen()

static func _try_commit_expedition_result(_gamer) -> void:
	if _gamer.expedition_store == null:
		return
	if _gamer.expedition_store.commit_result():
		_gamer._expedition_awaiting_commit = false
		_gamer._expedition_commit_retry = 0.0
		_gamer._show_expedition_store_screen()
	else:
		_gamer._expedition_commit_retry = 2.0
		_gamer._notice("Экспедиция: " + String(_gamer.expedition_store.last_error))

static func _show_expedition_store_screen(_gamer) -> void:
	if _gamer.hud == null or _gamer.expedition_store == null or _gamer.expedition_store.run == null:
		return
	var overlay = _gamer.hud.get("_expedition_overlay")
	if overlay == null:
		return
	var run = _gamer.expedition_store.run
	if run.offer_active():
		overlay.open_supply(_gamer.expedition_store)
		return
	if _gamer.expedition_store.profile.get("pending_scene") != null and run.state == "result":
		overlay.open_mirror(_gamer.expedition_store)
		return
	var state: String = run.state
	if state == "result" or state == "lost":
		overlay.open_result(_gamer.expedition_store)
	else:
		overlay.open_route(_gamer.expedition_store)

static func _open_expedition_menu(_gamer) -> void:
	if _gamer.expedition_store == null:
		_gamer._notice("Сохранение экспедиций недоступно")
		return
	var overlay = _gamer.hud.get("_expedition_overlay") if _gamer.hud != null else null
	if overlay == null:
		return
	if _gamer._expedition_mode and _gamer._expedition_sim != null and _gamer._expedition_sim.phase == "active":
		_gamer._expedition_sim.paused = true
	if _gamer.expedition_store.is_blocked():
		overlay.open_setup(_gamer.expedition_store)
		overlay.show_message("Сохранение экспедиции не прочитано: " + String(_gamer.expedition_store.last_error))
		_gamer._notice("Прогресс экспедиции не прочитан; файл не изменяется до восстановления.")
		return
	var run = _gamer.expedition_store.run
	if run != null and run.offer_active():
		overlay.open_supply(_gamer.expedition_store)
		return
	if _gamer.expedition_store.profile.get("pending_scene") != null and run != null and run.state == "result":
		overlay.open_mirror(_gamer.expedition_store)
		return
	if run != null and run.state in ["prepare", "battle", "route"]:
		overlay.open_setup(_gamer.expedition_store, true)
	else:
		overlay.open_setup(_gamer.expedition_store)

static func _next_expedition_id(_gamer) -> String:
	_gamer._expedition_run_seq += 1
	return "run-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), _gamer._expedition_run_seq]

static func _expedition_seed(_gamer) -> int:
	return int(Time.get_ticks_usec() & 0x7fffffff)

static func _expedition_start(_gamer, factions: Array, vows: Array) -> void:
	if _gamer.expedition_store == null or _gamer.expedition_store.is_blocked():
		_gamer._notice("Сохранение экспедиций недоступно")
		return
	var replace_confirmed: bool = _gamer.expedition_store.run != null and _gamer.expedition_store.run.state in ["prepare", "battle", "route"]
	var mirror_enabled_on_start: bool = false
	var overlay = _gamer.hud.get("_expedition_overlay") if _gamer.hud != null else null
	if overlay != null:
		mirror_enabled_on_start = bool(overlay.selected_mirror)
	if _gamer._expedition_mode and _gamer._expedition_sim != null:
		_gamer._expedition_sim.paused = true
	if not _gamer.expedition_store.new_run(
		_gamer._next_expedition_id(),
		_gamer._expedition_seed(),
		factions,
		vows,
		_gamer.Sim.FACTIONS,
		_gamer.Sim.ATTACKERS,
		_gamer.Sim.TYPES,
		mirror_enabled_on_start,
		replace_confirmed
	):
		_gamer._notice("Экспедиция: " + String(_gamer.expedition_store.last_error))
		return
	if _gamer.hud != null and overlay != null:
		overlay.open_supply(_gamer.expedition_store)

static func _begin_expedition_battle(_gamer) -> void:
	if _gamer.expedition_store == null or _gamer.expedition_store.run == null:
		return
	var run = _gamer.expedition_store.run
	if run.state != "prepare":
		_gamer._show_expedition_store_screen()
		return
	var context: Dictionary = run.open_battle()
	if context.is_empty():
		_gamer._notice("Экспедиция: " + String(run.last_error))
		return
	var field = _gamer.Sim.new()
	if not field.new_expedition(String(context["map"]), context):
		_gamer._notice("Экспедиция: " + String(field.last_error))
		return
	if run.has_supply("time_tear"):
		field.enable_battle_history()
	if not run.capture_battle(field.checkpoint(), false):
		_gamer._notice("Экспедиция: " + String(run.last_error))
		return
	if not _gamer.expedition_store.save():
		_gamer._notice("Экспедиция: " + String(_gamer.expedition_store.last_error))
		return
	_gamer._attach_expedition_sim(field)

static func _expedition_choose_route(_gamer, map_id: String) -> void:
	if _gamer.expedition_store == null or _gamer.expedition_store.run == null:
		return
	var run = _gamer.expedition_store.run
	if not run.choose_route(map_id):
		_gamer._notice("Экспедиция: " + String(run.last_error))
		return
	if not _gamer.expedition_store.save():
		_gamer._notice("Экспедиция: " + String(_gamer.expedition_store.last_error))
		return
	_gamer._begin_expedition_battle()

static func _expedition_offer_chosen(_gamer, supply_id: String, replace_slot: int) -> void:
	if _gamer.expedition_store == null or _gamer.expedition_store.run == null:
		return
	var run = _gamer.expedition_store.run
	if not run.resolve_offer(supply_id, replace_slot):
		_gamer._notice("Экспедиция: " + String(run.last_error))
		return
	if not _gamer.expedition_store.save():
		_gamer._notice("Экспедиция: " + String(_gamer.expedition_store.last_error))
		return
	_gamer._show_expedition_store_screen()

static func _expedition_offer_skipped(_gamer) -> void:
	if _gamer.expedition_store == null or _gamer.expedition_store.run == null:
		return
	var run = _gamer.expedition_store.run
	if not run.resolve_offer("", -1):
		_gamer._notice("Экспедиция: " + String(run.last_error))
		return
	if not _gamer.expedition_store.save():
		_gamer._notice("Экспедиция: " + String(_gamer.expedition_store.last_error))
		return
	_gamer._show_expedition_store_screen()

static func _expedition_mirror_acknowledged(_gamer) -> void:
	if _gamer.expedition_store == null or _gamer.expedition_store.is_blocked():
		return
	if not _gamer.expedition_store.acknowledge_mirror_scene():
		_gamer._notice("Экспедиция: " + String(_gamer.expedition_store.last_error))
		return
	_gamer._show_expedition_store_screen()

static func _expedition_gift_chosen(_gamer, supply_id: String) -> void:
	if _gamer.expedition_store == null or _gamer.expedition_store.is_blocked():
		return
	if not _gamer.expedition_store.set_next_supply(supply_id):
		_gamer._notice("Экспедиция: " + String(_gamer.expedition_store.last_error))
		return
	_gamer._rebuild_expedition_overlay()

static func _expedition_gift_skipped(_gamer) -> void:
	if _gamer.expedition_store == null or _gamer.expedition_store.is_blocked():
		return
	if not _gamer.expedition_store.clear_next_supply():
		_gamer._notice("Экспедиция: " + String(_gamer.expedition_store.last_error))
		return
	_gamer._rebuild_expedition_overlay()

static func _rebuild_expedition_overlay(_gamer) -> void:
	if _gamer.hud == null or _gamer.expedition_store == null or _gamer.expedition_store.run == null:
		return
	var overlay = _gamer.hud.get("_expedition_overlay")
	if overlay == null or not overlay.visible:
		return
	match String(overlay.screen):
		"result":
			overlay.open_result(_gamer.expedition_store)
		"setup":
			overlay.open_setup(_gamer.expedition_store, true)
		"route":
			overlay.open_route(_gamer.expedition_store)
		"supply":
			overlay.open_supply(_gamer.expedition_store)
		"mirror":
			overlay.open_mirror(_gamer.expedition_store)

static func _expedition_axis_changed(_gamer, a: Vector2, b: Vector2) -> void:
	if _gamer.expedition_store == null or _gamer.expedition_store.run == null or _gamer.expedition_store.run.state != "battle":
		return
	var run = _gamer.expedition_store.run
	if _gamer._expedition_mode and _gamer.sim != null and _gamer.sim.has_method("mirror_axis_data"):
		if not _gamer.sim.set_mirror_axis(a, b):
			_gamer._notice("Экспедиция: " + String(_gamer.sim.last_error))
			return
	if not run.set_axis(a.x, a.y, b.x, b.y):
		_gamer._notice("Экспедиция: " + String(run.last_error))
		return
	if _gamer.sim != null and _gamer.sim.has_method("expedition_active") and _gamer.sim.expedition_active():
		run.capture_battle(_gamer.sim.checkpoint(), bool(_gamer.sim.battle_context.get("started", false)))
		_gamer._expedition_saved_rev = _gamer.sim.revision
	if not _gamer.expedition_store.save():
		_gamer._notice("Экспедиция: " + String(_gamer.expedition_store.last_error))

static func _expedition_axis_cleared(_gamer) -> void:
	if _gamer.expedition_store == null or _gamer.expedition_store.run == null or _gamer.expedition_store.run.state != "battle":
		return
	var run = _gamer.expedition_store.run
	if _gamer._expedition_mode and _gamer.sim != null and _gamer.sim.has_method("clear_mirror_axis"):
		if not _gamer.sim.clear_mirror_axis():
			_gamer._notice("Экспедиция: " + String(_gamer.sim.last_error))
			return
	if not run.clear_axis():
		_gamer._notice("Экспедиция: " + String(run.last_error))
		return
	if _gamer.sim != null and _gamer.sim.has_method("expedition_active") and _gamer.sim.expedition_active():
		run.capture_battle(_gamer.sim.checkpoint(), bool(_gamer.sim.battle_context.get("started", false)))
		_gamer._expedition_saved_rev = _gamer.sim.revision
	if not _gamer.expedition_store.save():
		_gamer._notice("Экспедиция: " + String(_gamer.expedition_store.last_error))

static func _expedition_use_supply(_gamer, uid: String, target: Dictionary) -> void:
	if _gamer.expedition_store == null or _gamer.expedition_store.run == null or not _gamer._expedition_mode:
		return
	var run = _gamer.expedition_store.run
	if run.state != "battle":
		_gamer._notice("Припас можно применить только в бою")
		return
	var index: int = run.find_supply(uid)
	if index < 0:
		_gamer._notice("Экземпляр припаса не найден")
		return
	var item_id: String = String((run.bag[index] as Dictionary).get("id", ""))
	var applied: bool = false
	match item_id:
		"last_argument":
			var cval = target.get("cell", _gamer.Sim.SENTINEL)
			var cell: Vector2i = cval if cval is Vector2i else _gamer.Sim.SENTINEL
			applied = _gamer.sim.use_last_argument(cell, target.get("target", {}))
		"second_tree":
			applied = _gamer.sim.plant_second_tree(target.get("point", {}))
		"giant_ashes":
			applied = _gamer.sim.use_giant_ashes(int(target.get("wave", -1)))
		"twin_coin":
			var sval = target.get("source", _gamer.Sim.SENTINEL)
			var source: Vector2i = sval if sval is Vector2i else _gamer.Sim.SENTINEL
			applied = _gamer.sim.use_twin_coin(uid, source, target.get("positions", []))
		"time_tear":
			applied = _gamer.sim.use_time_tear()
		_:
			applied = false
	if not applied:
		_gamer._notice("Припас: " + (String(_gamer.sim.last_error) if String(_gamer.sim.last_error) != "" else "действие недоступно"))
		if _gamer.hud != null:
			_gamer.hud.refresh()
		return
	if not run.consume_supply(uid):
		_gamer._notice("Экспедиция: " + String(run.last_error))
		return
	if not run.has_supply("time_tear") and _gamer.sim.has_method("disable_battle_history"):
		_gamer.sim.disable_battle_history()
	if not run.capture_battle(_gamer.sim.checkpoint(), bool(_gamer.sim.battle_context.get("started", false))):
		_gamer._notice("Экспедиция: " + String(run.last_error))
	else:
		_gamer._expedition_saved_rev = _gamer.sim.revision
	if not _gamer.expedition_store.save():
		_gamer._notice("Экспедиция: " + String(_gamer.expedition_store.last_error))
	else:
		var title: String = String(_gamer.ExpeditionCatalog.supply(item_id).get("title", item_id))
		_gamer._notice("Припас использован: " + title)
	if _gamer.hud != null:
		_gamer.hud.refresh()

static func _expedition_continue(_gamer) -> void:
	if _gamer.expedition_store == null or _gamer.expedition_store.is_blocked():
		_gamer._notice("Сохранение экспедиций недоступно")
		return
	var run = _gamer.expedition_store.run
	if run == null:
		_gamer._open_expedition_menu()
		return
	if run.offer_active():
		if _gamer.hud != null and _gamer.hud.get("_expedition_overlay") != null:
			_gamer.hud._expedition_overlay.open_supply(_gamer.expedition_store)
		return
	if _gamer.expedition_store.profile.get("pending_scene") != null and run.state == "result":
		if _gamer.hud != null and _gamer.hud.get("_expedition_overlay") != null:
			_gamer.hud._expedition_overlay.open_mirror(_gamer.expedition_store)
		return
	# If the live field belongs to this battle, resume it without rolling back to
	# its saved baseline.
	if _gamer._expedition_mode and _gamer._expedition_sim != null and run.state == "battle" and _gamer.sim == _gamer._expedition_sim:
		if _gamer.sim.phase != "win" and _gamer.sim.phase != "loss":
			_gamer.sim.paused = false
			if _gamer.hud != null and _gamer.hud.get("_expedition_overlay") != null:
				_gamer.hud.get("_expedition_overlay").close()
			if _gamer.hud != null:
				_gamer.hud._menu_overlay.close()
			return
	if run.state == "prepare":
		_gamer._begin_expedition_battle()
		return
	if run.state == "route":
		_gamer._show_expedition_store_screen()
		return
	if run.state == "result" or run.state == "lost":
		_gamer._show_expedition_store_screen()
		return
	if run.state == "battle":
		_gamer._resume_expedition_battle()

static func _resume_expedition_battle(_gamer) -> void:
	var run = _gamer.expedition_store.run
	if run == null or run.state != "battle" or not (run.battle is Dictionary):
		return
	var context: Dictionary = run.battle
	var field = _gamer.Sim.new()
	var checkpoint = context.get("checkpoint", {})
	if checkpoint is Dictionary and not (checkpoint as Dictionary).is_empty():
		if not field.restore(checkpoint):
			if not field.new_expedition(String(context.get("map", "")), context):
				_gamer._notice("Экспедиция: " + String(field.last_error))
				return
	else:
		if not field.new_expedition(String(context.get("map", "")), context):
			_gamer._notice("Экспедиция: " + String(field.last_error))
			return
	if run.has_supply("time_tear"):
		field.enable_battle_history()
	_gamer._attach_expedition_sim(field)

static func _attach_expedition_sim(_gamer, field) -> void:
	if not _gamer._expedition_mode:
		# Preserve the ordinary campaign/endless save before swapping the HUD's Sim.
		if _gamer._save_allowed() and _gamer.sim.revision != _gamer.saved_revision and _gamer.sim.phase in ["active", "prep"]:
			_gamer.flush_checkpoint()
		_gamer._store.wait_idle()
		_gamer._writing = false
		if _gamer._normal_sim == null:
			_gamer._normal_sim = _gamer.sim
	_gamer._expedition_mode = true
	_gamer._expedition_sim = field
	_gamer.sim = field
	_gamer._expedition_saved_rev = field.revision
	_gamer._expedition_terminal_handled = false
	_gamer._expedition_awaiting_commit = false
	_gamer._expedition_commit_retry = 0.0
	if _gamer.hud != null:
		_gamer.hud.expedition_session = true
		_gamer.hud.expedition_store = _gamer.expedition_store
		if _gamer.hud.get("_menu_overlay") != null:
			_gamer.hud._menu_overlay.close()
		if _gamer.hud.get("_expedition_overlay") != null:
			_gamer.hud._expedition_overlay.close()
		_gamer.hud.bind(_gamer.sim)
		_gamer.hud._clear_selection()
		_gamer.hud._reset_view()
		_gamer.hud.refresh()

static func _restore_normal_sim(_gamer) -> void:
	if not _gamer._expedition_mode:
		return
	_gamer._sync_expedition_progress(true)
	if _gamer._expedition_awaiting_commit:
		_gamer._try_commit_expedition_result()
	if _gamer._expedition_sim != null:
		_gamer._expedition_sim.paused = true
	_gamer._expedition_mode = false
	_gamer._expedition_sim = null
	_gamer.sim = _gamer._normal_sim
	if _gamer.sim == null:
		_gamer.sim = _gamer.Sim.new()
		_gamer._normal_sim = _gamer.sim
	if _gamer.hud != null:
		_gamer.hud.expedition_session = false
		if _gamer.hud.get("_expedition_overlay") != null:
			_gamer.hud._expedition_overlay.close()
		_gamer.hud.bind(_gamer.sim)
		_gamer.hud._clear_selection()
		_gamer.hud._reset_view()
		_gamer.hud.refresh()

static func _expedition_to_menu(_gamer) -> void:
	_gamer._restore_normal_sim()
	if _gamer.hud != null and _gamer.hud.get("_menu_overlay") != null:
		_gamer.hud._menu_overlay.can_continue = _gamer._normal_has_save
		_gamer.hud._menu_overlay.open("menu")

static func _expedition_acknowledge_result(_gamer) -> void:
	if _gamer.expedition_store == null or _gamer.expedition_store.is_blocked():
		return
	if _gamer.expedition_store.profile.get("pending_scene") != null:
		if not _gamer.expedition_store.acknowledge_mirror_scene():
			_gamer._notice("Экспедиция: " + String(_gamer.expedition_store.last_error))

static func _normal_game_from_menu(_gamer, map_id: String, game_mode: String) -> void:
	if not _gamer._expedition_mode:
		return
	_gamer._restore_normal_sim()
	if _gamer.hud != null:
		if _gamer.hud.get("_expedition_overlay") != null:
			_gamer.hud._expedition_overlay.close()
		_gamer.hud._menu_new_game(map_id, game_mode)
