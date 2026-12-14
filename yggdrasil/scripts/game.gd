extends Node

const Sim = preload("res://scripts/sim.gd")
const CheckpointStore = preload("res://scripts/checkpoint_store.gd")
const RecordStore = preload("res://scripts/record_store.gd")
const ExpeditionStore = preload("res://scripts/expedition/store.gd")
const ExpeditionCatalog = preload("res://scripts/expedition/catalog.gd")

const SAVE_FORMAT := 1

var sim = Sim.new()
var save_path := "user://checkpoint-v1.json"
## Expeditions use their own file/profile and never touch checkpoint-v1/records.
var expedition_path := ExpeditionStore.PATH
var expedition_store = null
## Local best-wave records (sprint §2.3) — a separate store from the run checkpoint
## so they survive reset/new game, with NO unlocks or inter-run currency.
var records = RecordStore.new()
## Save file used by the headless test harnesses. `user://` is not always
## writable (a sandboxed or read-only user directory), so every suite writes its
## checkpoint into the project directory instead and cleans it up afterwards.
const TEST_SAVE_PATH := "res://tests/.tmp_checkpoint_test.json"
var saved_revision := -1
var save_retry := 0.0
var _store = CheckpointStore.new()
var _save_blocked := false   ## damaged/unknown on-disk state: never auto-overwrite
var _writing := false        ## a background write is in flight
var _writing_revision := -1  ## revision captured when that write started
var _normal_sim = null       ## suspended campaign/endless Sim while in expedition
var _expedition_sim = null   ## active expedition field
var _expedition_mode := false
var _expedition_saved_rev := -1
var _expedition_terminal_handled := false
var _expedition_awaiting_commit := false
var _expedition_commit_retry := 0.0
var _expedition_run_seq := 0
var _normal_has_save := false
@onready var hud = $HUD

func _ready() -> void:
	# Test and packaging smoke runs must not write to the player's save.
	if "--smoke" in OS.get_cmdline_user_args():
		save_path = ""
		expedition_path = ""
	_normal_sim = sim
	var invalid := false
	if not save_path.is_empty():
		# A *.tmp left by a crash is an unfinished write, never a checkpoint.
		CheckpointStore.discard_temp(save_path)
		if FileAccess.file_exists(save_path):
			invalid = not load_checkpoint()
	if hud != null and hud.get_script() != null and hud.has_method("bind"):
		if not save_path.is_empty():
			hud.journal = preload("res://scripts/discoveries.gd").new("user://discoveries.cfg")
		hud.bind(sim)
	if hud != null and hud.has_signal("reset_requested"):
		hud.connect("reset_requested", _reset_match)
	if hud != null and hud.has_signal("match_started"):
		hud.match_started.connect(_commit_new_match)
	if not expedition_path.is_empty():
		expedition_store = ExpeditionStore.new(expedition_path)
	if hud != null:
		hud.expedition_store = expedition_store
	_connect_expedition_ui()
	var has_save := saved_revision >= 0
	_normal_has_save = has_save
	if get_tree().current_scene == self and not save_path.is_empty():
		get_node("/root/AudioEngine").start_score()
		if not has_save:
			saved_revision = sim.revision
		hud._menu_overlay.can_continue = has_save
		hud._menu_overlay.open("menu")
	if invalid:
		# Keep the damaged/unknown file exactly as it is; only an explicit new
		# game may replace it.
		_save_blocked = true
		saved_revision = sim.revision
		_notice("Сохранение не прочитано. Файл оставлен без изменений до начала игры.")
	if "--smoke" in OS.get_cmdline_user_args():
		print("YGGDRASIL_READY")

func _connect_expedition_ui() -> void:
	if hud == null:
		return
	if hud.has_signal("expedition_requested") and not hud.expedition_requested.is_connected(_open_expedition_menu):
		hud.expedition_requested.connect(_open_expedition_menu)
	if hud.has_signal("normal_game_requested") and not hud.normal_game_requested.is_connected(_normal_game_from_menu):
		hud.normal_game_requested.connect(_normal_game_from_menu)
	var overlay = hud.get("_expedition_overlay")
	if overlay == null:
		return
	if not overlay.start_requested.is_connected(_expedition_start):
		overlay.start_requested.connect(_expedition_start)
	if not overlay.continue_requested.is_connected(_expedition_continue):
		overlay.continue_requested.connect(_expedition_continue)
	if not overlay.route_requested.is_connected(_expedition_choose_route):
		overlay.route_requested.connect(_expedition_choose_route)
	if not overlay.menu_requested.is_connected(_expedition_to_menu):
		overlay.menu_requested.connect(_expedition_to_menu)
	if not overlay.result_acknowledged.is_connected(_expedition_acknowledge_result):
		overlay.result_acknowledged.connect(_expedition_acknowledge_result)
	if not overlay.offer_chosen.is_connected(_expedition_offer_chosen):
		overlay.offer_chosen.connect(_expedition_offer_chosen)
	if not overlay.offer_skipped.is_connected(_expedition_offer_skipped):
		overlay.offer_skipped.connect(_expedition_offer_skipped)
	if not overlay.mirror_acknowledged.is_connected(_expedition_mirror_acknowledged):
		overlay.mirror_acknowledged.connect(_expedition_mirror_acknowledged)
	if not overlay.gift_chosen.is_connected(_expedition_gift_chosen):
		overlay.gift_chosen.connect(_expedition_gift_chosen)
	if not overlay.gift_skipped.is_connected(_expedition_gift_skipped):
		overlay.gift_skipped.connect(_expedition_gift_skipped)
	if hud.has_signal("axis_changed") and not hud.axis_changed.is_connected(_expedition_axis_changed):
		hud.axis_changed.connect(_expedition_axis_changed)
	if hud.has_signal("axis_cleared") and not hud.axis_cleared.is_connected(_expedition_axis_cleared):
		hud.axis_cleared.connect(_expedition_axis_cleared)
	if hud.has_signal("supply_use_requested") and not hud.supply_use_requested.is_connected(_expedition_use_supply):
		hud.supply_use_requested.connect(_expedition_use_supply)

func _commit_new_match() -> void:
	if _expedition_mode:
		return
	_save_blocked = false
	saved_revision = -1
	if not save_path.is_empty() and not flush_checkpoint():
		_notice("Не удалось записать новую партию.")
	else:
		_normal_has_save = not save_path.is_empty()

func _exit_tree() -> void:
	if has_node("/root/AudioEngine"):
		get_node("/root/AudioEngine").stop_score()
	if _expedition_mode:
		_sync_expedition_progress(true)
	elif _save_allowed() and sim.revision != saved_revision and sim.phase in ["active", "prep"]:
		flush_checkpoint()
	_store.stop()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _store != null:
			_store.stop()
		return
	if what == NOTIFICATION_APPLICATION_PAUSED and is_node_ready():
		if _expedition_mode:
			if sim.phase == "active":
				sim.paused = true
			_sync_expedition_progress(true)
			return
		if sim.phase == "active":
			sim.paused = true
		if _save_allowed() and sim.revision != saved_revision:
			flush_checkpoint()

func _physics_process(delta: float) -> void:
	if _expedition_mode:
		_expedition_physics(delta)
		return
	if sim.phase == "active" and not sim.paused:
		for substep in range(sim.speed):
			if sim.phase != "active":
				break
			sim.step(delta)
	_poll_background_save()
	save_retry = maxf(0.0, save_retry - delta)
	if not _save_allowed() or sim.revision == saved_revision or _writing or save_retry > 0.0:
		return
	if sim.phase == "win" or sim.phase == "loss":
		saved_revision = sim.revision
		# A finished run folds its best wave into the persistent local record
		# (sprint §2.3). The sim already tracks best_wave; record it once here.
		if sim.best_wave > 0 and records != null:
			records.record(sim.mode, sim.best_wave)
		return
	_request_background_save()

func _process(_delta: float) -> void:
	if get_tree().current_scene == self:
		get_node("/root/AudioEngine").mix_battle(sim.phase == "active" and not sim.paused and sim.waves_in_flight(), _delta)
	if hud != null and hud.has_method("refresh"):
		hud.refresh()

func _reset_match() -> void:
	if _expedition_mode:
		_notice("Сброс обычной партии недоступен во время экспедиции")
		return
	_store.wait_idle()
	_writing = false
	sim.new_game(sim.map_id, sim.mode)
	# An explicit new game is the user action that may replace damaged state.
	_save_blocked = false
	saved_revision = -1
	if not save_path.is_empty() and not flush_checkpoint():
		_notice("Новая игра начата, но контрольная точка не записана.")
	else:
		_normal_has_save = true

# ---------------------------------------------------------------- expeditions
## A separate run/store and a separate Sim. The normal Sim stays alive untouched;
## all normal autosaves and records are disabled while _expedition_mode is true.
func _expedition_physics(delta: float) -> void:
	if _expedition_awaiting_commit:
		_expedition_commit_retry = maxf(0.0, _expedition_commit_retry - delta)
		if _expedition_commit_retry <= 0.0:
			_try_commit_expedition_result()
		return
	if sim == null or expedition_store == null or expedition_store.run == null:
		return
	if sim.phase == "win" or sim.phase == "loss":
		_handle_expedition_terminal()
		return
	if sim.phase == "active" and not sim.paused:
		for substep in range(sim.speed):
			if sim.phase != "active" or (sim.phase == "win" or sim.phase == "loss"):
				break
			sim.step(delta)
	if sim.phase == "win" or sim.phase == "loss":
		_handle_expedition_terminal()
	else:
		_sync_expedition_progress(false)

func _sync_expedition_progress(force: bool) -> void:
	if expedition_store == null or expedition_store.run == null:
		return
	var run = expedition_store.run
	if run.state != "battle" or sim == null or not sim.has_method("expedition_active") or not sim.expedition_active():
		return
	if sim.phase == "win" or sim.phase == "loss":
		_handle_expedition_terminal()
		return
	if _expedition_awaiting_commit:
		return
	if not force and _expedition_saved_rev == sim.revision:
		return
	var checkpoint: Dictionary = sim.checkpoint()
	if checkpoint.is_empty():
		return
	var started: bool = bool(sim.battle_context.get("started", false))
	if not run.capture_battle(checkpoint, started):
		_notice("Экспедиция: " + String(run.last_error))
		return
	if expedition_store.save():
		_expedition_saved_rev = sim.revision
	else:
		_notice("Экспедиция: " + String(expedition_store.last_error))

func _handle_expedition_terminal() -> void:
	if _expedition_terminal_handled:
		return
	var run = expedition_store.run if expedition_store != null else null
	if run == null or run.state != "battle":
		return
	_expedition_terminal_handled = true
	var won: bool = sim.phase == "win"
	if not run.finish_battle(won, int(sim.integrity)):
		_notice("Экспедиция: " + String(run.last_error))
		return
	if run.state == "result":
		_expedition_awaiting_commit = true
		_expedition_commit_retry = 0.0
		_try_commit_expedition_result()
		return
	if not expedition_store.save():
		_notice("Экспедиция: " + String(expedition_store.last_error))
		return
	_show_expedition_store_screen()

func _try_commit_expedition_result() -> void:
	if expedition_store == null:
		return
	if expedition_store.commit_result():
		_expedition_awaiting_commit = false
		_expedition_commit_retry = 0.0
		_show_expedition_store_screen()
	else:
		_expedition_commit_retry = 2.0
		_notice("Экспедиция: " + String(expedition_store.last_error))

func _show_expedition_store_screen() -> void:
	if hud == null or expedition_store == null or expedition_store.run == null:
		return
	var overlay = hud.get("_expedition_overlay")
	if overlay == null:
		return
	var run = expedition_store.run
	if run.offer_active():
		overlay.open_supply(expedition_store)
		return
	if expedition_store.profile.get("pending_scene") != null and run.state == "result":
		overlay.open_mirror(expedition_store)
		return
	var state: String = run.state
	if state == "result" or state == "lost":
		overlay.open_result(expedition_store)
	else:
		overlay.open_route(expedition_store)

func _open_expedition_menu() -> void:
	if expedition_store == null:
		_notice("Сохранение экспедиций недоступно")
		return
	var overlay = hud.get("_expedition_overlay") if hud != null else null
	if overlay == null:
		return
	if _expedition_mode and _expedition_sim != null and _expedition_sim.phase == "active":
		_expedition_sim.paused = true
	if expedition_store.is_blocked():
		overlay.open_setup(expedition_store)
		overlay.show_message("Сохранение экспедиции не прочитано: " + String(expedition_store.last_error))
		_notice("Прогресс экспедиции не прочитан; файл не изменяется до восстановления.")
		return
	var run = expedition_store.run
	if run != null and run.offer_active():
		overlay.open_supply(expedition_store)
		return
	if expedition_store.profile.get("pending_scene") != null and run != null and run.state == "result":
		overlay.open_mirror(expedition_store)
		return
	if run != null and run.state in ["prepare", "battle", "route"]:
		overlay.open_setup(expedition_store, true)
	else:
		overlay.open_setup(expedition_store)

func _next_expedition_id() -> String:
	_expedition_run_seq += 1
	return "run-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), _expedition_run_seq]

func _expedition_seed() -> int:
	return int(Time.get_ticks_usec() & 0x7fffffff)

func _expedition_start(factions: Array, vows: Array) -> void:
	if expedition_store == null or expedition_store.is_blocked():
		_notice("Сохранение экспедиций недоступно")
		return
	var replace_confirmed: bool = expedition_store.run != null and expedition_store.run.state in ["prepare", "battle", "route"]
	var mirror_enabled_on_start: bool = false
	var overlay = hud.get("_expedition_overlay") if hud != null else null
	if overlay != null:
		mirror_enabled_on_start = bool(overlay.selected_mirror)
	if _expedition_mode and _expedition_sim != null:
		_expedition_sim.paused = true
	if not expedition_store.new_run(
		_next_expedition_id(),
		_expedition_seed(),
		factions,
		vows,
		Sim.FACTIONS,
		Sim.ATTACKERS,
		Sim.TYPES,
		mirror_enabled_on_start,
		replace_confirmed
	):
		_notice("Экспедиция: " + String(expedition_store.last_error))
		return
	if hud != null and overlay != null:
		overlay.open_supply(expedition_store)

func _begin_expedition_battle() -> void:
	if expedition_store == null or expedition_store.run == null:
		return
	var run = expedition_store.run
	if run.state != "prepare":
		_show_expedition_store_screen()
		return
	var context: Dictionary = run.open_battle()
	if context.is_empty():
		_notice("Экспедиция: " + String(run.last_error))
		return
	var field = Sim.new()
	if not field.new_expedition(String(context["map"]), context):
		_notice("Экспедиция: " + String(field.last_error))
		return
	if run.has_supply("time_tear"):
		field.enable_battle_history()
	if not run.capture_battle(field.checkpoint(), false):
		_notice("Экспедиция: " + String(run.last_error))
		return
	if not expedition_store.save():
		_notice("Экспедиция: " + String(expedition_store.last_error))
		return
	_attach_expedition_sim(field)

func _expedition_choose_route(map_id: String) -> void:
	if expedition_store == null or expedition_store.run == null:
		return
	var run = expedition_store.run
	if not run.choose_route(map_id):
		_notice("Экспедиция: " + String(run.last_error))
		return
	if not expedition_store.save():
		_notice("Экспедиция: " + String(expedition_store.last_error))
		return
	_begin_expedition_battle()

func _expedition_offer_chosen(supply_id: String, replace_slot: int) -> void:
	if expedition_store == null or expedition_store.run == null:
		return
	var run = expedition_store.run
	if not run.resolve_offer(supply_id, replace_slot):
		_notice("Экспедиция: " + String(run.last_error))
		return
	if not expedition_store.save():
		_notice("Экспедиция: " + String(expedition_store.last_error))
		return
	_show_expedition_store_screen()

func _expedition_offer_skipped() -> void:
	if expedition_store == null or expedition_store.run == null:
		return
	var run = expedition_store.run
	if not run.resolve_offer("", -1):
		_notice("Экспедиция: " + String(run.last_error))
		return
	if not expedition_store.save():
		_notice("Экспедиция: " + String(expedition_store.last_error))
		return
	_show_expedition_store_screen()

func _expedition_mirror_acknowledged() -> void:
	if expedition_store == null or expedition_store.is_blocked():
		return
	if not expedition_store.acknowledge_mirror_scene():
		_notice("Экспедиция: " + String(expedition_store.last_error))
		return
	_show_expedition_store_screen()

func _expedition_gift_chosen(supply_id: String) -> void:
	if expedition_store == null or expedition_store.is_blocked():
		return
	if not expedition_store.set_next_supply(supply_id):
		_notice("Экспедиция: " + String(expedition_store.last_error))
		return
	_rebuild_expedition_overlay()

func _expedition_gift_skipped() -> void:
	if expedition_store == null or expedition_store.is_blocked():
		return
	if not expedition_store.clear_next_supply():
		_notice("Экспедиция: " + String(expedition_store.last_error))
		return
	_rebuild_expedition_overlay()

func _rebuild_expedition_overlay() -> void:
	if hud == null or expedition_store == null or expedition_store.run == null:
		return
	var overlay = hud.get("_expedition_overlay")
	if overlay == null or not overlay.visible:
		return
	match String(overlay.screen):
		"result":
			overlay.open_result(expedition_store)
		"setup":
			overlay.open_setup(expedition_store, true)
		"route":
			overlay.open_route(expedition_store)
		"supply":
			overlay.open_supply(expedition_store)
		"mirror":
			overlay.open_mirror(expedition_store)

func _expedition_axis_changed(a: Vector2, b: Vector2) -> void:
	if expedition_store == null or expedition_store.run == null or expedition_store.run.state != "battle":
		return
	var run = expedition_store.run
	if _expedition_mode and sim != null and sim.has_method("mirror_axis_data"):
		if not sim.set_mirror_axis(a, b):
			_notice("Экспедиция: " + String(sim.last_error))
			return
	if not run.set_axis(a.x, a.y, b.x, b.y):
		_notice("Экспедиция: " + String(run.last_error))
		return
	if sim != null and sim.has_method("expedition_active") and sim.expedition_active():
		run.capture_battle(sim.checkpoint(), bool(sim.battle_context.get("started", false)))
		_expedition_saved_rev = sim.revision
	if not expedition_store.save():
		_notice("Экспедиция: " + String(expedition_store.last_error))

func _expedition_axis_cleared() -> void:
	if expedition_store == null or expedition_store.run == null or expedition_store.run.state != "battle":
		return
	var run = expedition_store.run
	if _expedition_mode and sim != null and sim.has_method("clear_mirror_axis"):
		if not sim.clear_mirror_axis():
			_notice("Экспедиция: " + String(sim.last_error))
			return
	if not run.clear_axis():
		_notice("Экспедиция: " + String(run.last_error))
		return
	if sim != null and sim.has_method("expedition_active") and sim.expedition_active():
		run.capture_battle(sim.checkpoint(), bool(sim.battle_context.get("started", false)))
		_expedition_saved_rev = sim.revision
	if not expedition_store.save():
		_notice("Экспедиция: " + String(expedition_store.last_error))

func _expedition_use_supply(uid: String, target: Dictionary) -> void:
	if expedition_store == null or expedition_store.run == null or not _expedition_mode:
		return
	var run = expedition_store.run
	if run.state != "battle":
		_notice("Припас можно применить только в бою")
		return
	var index: int = run.find_supply(uid)
	if index < 0:
		_notice("Экземпляр припаса не найден")
		return
	var item_id: String = String((run.bag[index] as Dictionary).get("id", ""))
	var applied: bool = false
	match item_id:
		"last_argument":
			var cval = target.get("cell", Sim.SENTINEL)
			var cell: Vector2i = cval if cval is Vector2i else Sim.SENTINEL
			applied = sim.use_last_argument(cell, target.get("target", {}))
		"second_tree":
			applied = sim.plant_second_tree(target.get("point", {}))
		"giant_ashes":
			applied = sim.use_giant_ashes(int(target.get("wave", -1)))
		"twin_coin":
			var sval = target.get("source", Sim.SENTINEL)
			var source: Vector2i = sval if sval is Vector2i else Sim.SENTINEL
			applied = sim.use_twin_coin(uid, source, target.get("positions", []))
		"time_tear":
			applied = sim.use_time_tear()
		_:
			applied = false
	if not applied:
		_notice("Припас: " + (String(sim.last_error) if String(sim.last_error) != "" else "действие недоступно"))
		if hud != null:
			hud.refresh()
		return
	if not run.consume_supply(uid):
		_notice("Экспедиция: " + String(run.last_error))
		return
	if not run.has_supply("time_tear") and sim.has_method("disable_battle_history"):
		sim.disable_battle_history()
	if not run.capture_battle(sim.checkpoint(), bool(sim.battle_context.get("started", false))):
		_notice("Экспедиция: " + String(run.last_error))
	else:
		_expedition_saved_rev = sim.revision
	if not expedition_store.save():
		_notice("Экспедиция: " + String(expedition_store.last_error))
	else:
		var title: String = String(ExpeditionCatalog.supply(item_id).get("title", item_id))
		_notice("Припас использован: " + title)
	if hud != null:
		hud.refresh()

func _expedition_continue() -> void:
	if expedition_store == null or expedition_store.is_blocked():
		_notice("Сохранение экспедиций недоступно")
		return
	var run = expedition_store.run
	if run == null:
		_open_expedition_menu()
		return
	if run.offer_active():
		if hud != null and hud.get("_expedition_overlay") != null:
			hud._expedition_overlay.open_supply(expedition_store)
		return
	if expedition_store.profile.get("pending_scene") != null and run.state == "result":
		if hud != null and hud.get("_expedition_overlay") != null:
			hud._expedition_overlay.open_mirror(expedition_store)
		return
	# If the live field belongs to this battle, resume it without rolling back to
	# its saved baseline.
	if _expedition_mode and _expedition_sim != null and run.state == "battle" and sim == _expedition_sim:
		if sim.phase != "win" and sim.phase != "loss":
			sim.paused = false
			if hud != null and hud.get("_expedition_overlay") != null:
				hud.get("_expedition_overlay").close()
			if hud != null:
				hud._menu_overlay.close()
			return
	if run.state == "prepare":
		_begin_expedition_battle()
		return
	if run.state == "route":
		_show_expedition_store_screen()
		return
	if run.state == "result" or run.state == "lost":
		_show_expedition_store_screen()
		return
	if run.state == "battle":
		_resume_expedition_battle()

func _resume_expedition_battle() -> void:
	var run = expedition_store.run
	if run == null or run.state != "battle" or not (run.battle is Dictionary):
		return
	var context: Dictionary = run.battle
	var field = Sim.new()
	var checkpoint = context.get("checkpoint", {})
	if checkpoint is Dictionary and not (checkpoint as Dictionary).is_empty():
		if not field.restore(checkpoint):
			if not field.new_expedition(String(context.get("map", "")), context):
				_notice("Экспедиция: " + String(field.last_error))
				return
	else:
		if not field.new_expedition(String(context.get("map", "")), context):
			_notice("Экспедиция: " + String(field.last_error))
			return
	if run.has_supply("time_tear"):
		field.enable_battle_history()
	_attach_expedition_sim(field)

func _attach_expedition_sim(field) -> void:
	if not _expedition_mode:
		# Preserve the ordinary campaign/endless save before swapping the HUD's Sim.
		if _save_allowed() and sim.revision != saved_revision and sim.phase in ["active", "prep"]:
			flush_checkpoint()
		_store.wait_idle()
		_writing = false
		if _normal_sim == null:
			_normal_sim = sim
	_expedition_mode = true
	_expedition_sim = field
	sim = field
	_expedition_saved_rev = field.revision
	_expedition_terminal_handled = false
	_expedition_awaiting_commit = false
	_expedition_commit_retry = 0.0
	if hud != null:
		hud.expedition_session = true
		hud.expedition_store = expedition_store
		if hud.get("_menu_overlay") != null:
			hud._menu_overlay.close()
		if hud.get("_expedition_overlay") != null:
			hud._expedition_overlay.close()
		hud.bind(sim)
		hud._clear_selection()
		hud._reset_view()
		hud.refresh()

func _restore_normal_sim() -> void:
	if not _expedition_mode:
		return
	_sync_expedition_progress(true)
	if _expedition_awaiting_commit:
		_try_commit_expedition_result()
	if _expedition_sim != null:
		_expedition_sim.paused = true
	_expedition_mode = false
	_expedition_sim = null
	sim = _normal_sim
	if sim == null:
		sim = Sim.new()
		_normal_sim = sim
	if hud != null:
		hud.expedition_session = false
		if hud.get("_expedition_overlay") != null:
			hud._expedition_overlay.close()
		hud.bind(sim)
		hud._clear_selection()
		hud._reset_view()
		hud.refresh()

func _expedition_to_menu() -> void:
	_restore_normal_sim()
	if hud != null and hud.get("_menu_overlay") != null:
		hud._menu_overlay.can_continue = _normal_has_save
		hud._menu_overlay.open("menu")

func _expedition_acknowledge_result() -> void:
	if expedition_store == null or expedition_store.is_blocked():
		return
	if expedition_store.profile.get("pending_scene") != null:
		if not expedition_store.acknowledge_mirror_scene():
			_notice("Экспедиция: " + String(expedition_store.last_error))

func _normal_game_from_menu(map_id: String, game_mode: String) -> void:
	if not _expedition_mode:
		return
	_restore_normal_sim()
	if hud != null:
		if hud.get("_expedition_overlay") != null:
			hud._expedition_overlay.close()
		hud._menu_new_game(map_id, game_mode)

func _notice(text: String) -> void:
	if hud != null and hud.has_method("set_notice"):
		hud.set_notice(text)

## True while a background write is running (kept public for tests/diagnostics).
func is_saving() -> bool:
	return _writing

func _save_allowed() -> bool:
	return not _expedition_mode and not save_path.is_empty() and not _save_blocked

## Serialize the versioned shell. Empty when there is nothing to persist.
func _payload() -> String:
	var data: Dictionary = sim.checkpoint()
	if data.is_empty():
		return ""
	return JSON.stringify({"format": SAVE_FORMAT, "state": data})

func _request_background_save() -> void:
	var payload := _payload()
	if payload.is_empty():
		save_retry = 2.0
		_notice("Не удалось сохранить прогресс; предыдущее сохранение не заменено.")
		return
	_writing = true
	_writing_revision = sim.revision
	_store.request(save_path, payload)

func _poll_background_save() -> void:
	if not _writing:
		return
	var result: int = _store.take_result()
	if result == CheckpointStore.RESULT_NONE:
		return
	_writing = false
	if result == CheckpointStore.RESULT_OK:
		saved_revision = _writing_revision
	else:
		save_retry = 2.0
		_notice("Не удалось сохранить прогресс; предыдущее сохранение не заменено.")

## Blocking, crash-safe flush: tests, app pause and explicit reset use this so
## the file is durable before the caller proceeds.
func flush_checkpoint() -> bool:
	if not _save_allowed():
		return false
	var payload := _payload()
	if payload.is_empty():
		return false
	# Drain any background write so it cannot race this one on the temp path.
	_store.wait_idle()
	_writing = false
	if not CheckpointStore.write_sync(save_path, payload):
		return false
	saved_revision = sim.revision
	_writing_revision = saved_revision
	_normal_has_save = true
	return true

func load_checkpoint() -> bool:
	if save_path.is_empty() or not FileAccess.file_exists(save_path):
		return false
	var text := FileAccess.get_file_as_string(save_path)
	if text.is_empty():
		return false
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return false
	var shell: Dictionary = parsed
	if not shell.has("state") or not (shell["state"] is Dictionary):
		return false
	if not shell.has("format") or not (shell["format"] is int or shell["format"] is float):
		return false
	if int(shell["format"]) != SAVE_FORMAT:
		return false
	if not sim.restore(shell["state"]):
		return false
	saved_revision = sim.revision
	_writing_revision = saved_revision
	_normal_has_save = true
	return true
