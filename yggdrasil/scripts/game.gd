extends "res://scripts/game_base.gd"

const GameExpedition := preload("res://scripts/game_expedition.gd")
var _hud_refresh_tick: int = -1

func _ready() -> void:
	# Стенд замера запускается из экспортированной игры отдельным профилем.
	var bench_mode := "--battle-benchmark" in OS.get_cmdline_user_args()
	# Test and packaging smoke runs must not write to the player's save.
	if "--smoke" in OS.get_cmdline_user_args():
		save_path = ""
		expedition_path = ""
	if bench_mode:
		save_path = "user://bench_checkpoint.json"
		expedition_path = "user://bench_expedition.json"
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
	var has_save: bool = saved_revision >= 0 and sim.phase not in ["win","loss"]
	_normal_has_save = has_save
	if get_tree().current_scene == self and not save_path.is_empty():
		get_node("/root/AudioEngine").start_score()
		if not has_save:
			saved_revision = sim.revision
		hud._menu_overlay.can_continue = has_save
		if not bench_mode:
			hud._menu_overlay.open("menu")
	if invalid:
		# Keep the damaged/unknown file exactly as it is; only an explicit new
		# game may replace it.
		_save_blocked = true
		saved_revision = sim.revision
		_notice("Сохранение не прочитано. Файл оставлен без изменений до начала игры.")
	if "--smoke" in OS.get_cmdline_user_args():
		print("YGGDRASIL_READY")
	if bench_mode and ResourceLoader.exists("res://tests/perf/battle_benchmark.gd"):
		var runner := Node.new()
		runner.name = "BattleBenchmark"
		runner.set_script(load("res://tests/perf/battle_benchmark.gd"))
		get_tree().root.add_child.call_deferred(runner)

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
	if is_node_ready() and what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_RESUMED]:
		hud._perf_log.marker(hud, "suspend" if what == NOTIFICATION_APPLICATION_PAUSED else "resume")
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

func _battle_step(delta: float) -> void:
	if hud != null and hud._perf_log.recording:
		hud._perf_log.step(sim, delta)
	else:
		sim.step(delta)

func _physics_process(delta: float) -> void:
	if _expedition_mode:
		_expedition_physics(delta)
		return
	if sim.phase == "active" and not sim.paused:
		for substep in range(sim.speed):
			if sim.phase != "active" or sim.paused:
				break
			_battle_step(delta)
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
		get_node("/root/AudioEngine").mix_battle(sim,hud._menu_overlay.visible,_delta)
	if hud != null and hud.has_method("refresh"):
		# Текст и доступность меняются только с новым состоянием симуляции;
		# непрерывная анимация идёт в HUD._process и не требует refresh каждый кадр.
		var tick := Engine.get_physics_frames()
		if tick != _hud_refresh_tick or sim.paused:
			_hud_refresh_tick = tick
			var started := Time.get_ticks_usec() if hud._perf_log.recording else 0
			hud.refresh()
			if started:
				hud._perf_log.refresh_elapsed(started)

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
	return Schema.encode(data)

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
	var state := Schema.decode(save_path,text)
	if state.is_empty() or not sim.restore(state):
		return false
	saved_revision = sim.revision
	_writing_revision = saved_revision
	_normal_has_save = true
	return true

# Stable entry points for scenes, callbacks and tests.
func _connect_expedition_ui() -> void: return GameExpedition._connect_expedition_ui(self)
func _expedition_physics(delta: float) -> void: return GameExpedition._expedition_physics(self, delta)
func _sync_expedition_progress(force: bool) -> void: return GameExpedition._sync_expedition_progress(self, force)
func _handle_expedition_terminal() -> void: return GameExpedition._handle_expedition_terminal(self)
func _try_commit_expedition_result() -> void: return GameExpedition._try_commit_expedition_result(self)
func _show_expedition_store_screen() -> void: return GameExpedition._show_expedition_store_screen(self)
func _open_expedition_menu() -> void: return GameExpedition._open_expedition_menu(self)
func _next_expedition_id() -> String: return GameExpedition._next_expedition_id(self)
func _expedition_seed() -> int: return GameExpedition._expedition_seed(self)
func _expedition_start(factions: Array, vows: Array) -> void: return GameExpedition._expedition_start(self, factions, vows)
func _begin_expedition_battle() -> void: return GameExpedition._begin_expedition_battle(self)
func _expedition_choose_route(map_id: String) -> void: return GameExpedition._expedition_choose_route(self, map_id)
func _expedition_offer_chosen(supply_id: String, replace_slot: int) -> void: return GameExpedition._expedition_offer_chosen(self, supply_id, replace_slot)
func _expedition_offer_skipped() -> void: return GameExpedition._expedition_offer_skipped(self)
func _expedition_mirror_acknowledged() -> void: return GameExpedition._expedition_mirror_acknowledged(self)
func _expedition_gift_chosen(supply_id: String) -> void: return GameExpedition._expedition_gift_chosen(self, supply_id)
func _expedition_gift_skipped() -> void: return GameExpedition._expedition_gift_skipped(self)
func _rebuild_expedition_overlay() -> void: return GameExpedition._rebuild_expedition_overlay(self)
func _expedition_axis_changed(a: Vector2, b: Vector2) -> void: return GameExpedition._expedition_axis_changed(self, a, b)
func _expedition_axis_cleared() -> void: return GameExpedition._expedition_axis_cleared(self)
func _expedition_use_supply(uid: String, target: Dictionary) -> void: return GameExpedition._expedition_use_supply(self, uid, target)
func _expedition_continue() -> void: return GameExpedition._expedition_continue(self)
func _resume_expedition_battle() -> void: return GameExpedition._resume_expedition_battle(self)
func _attach_expedition_sim(field) -> void: return GameExpedition._attach_expedition_sim(self, field)
func _restore_normal_sim() -> void: return GameExpedition._restore_normal_sim(self)
func _expedition_to_menu() -> void: return GameExpedition._expedition_to_menu(self)
func _expedition_acknowledge_result() -> void: return GameExpedition._expedition_acknowledge_result(self)
func _normal_game_from_menu(map_id: String, game_mode: String) -> void: return GameExpedition._normal_game_from_menu(self, map_id, game_mode)
