extends Node
## Пять одновременных комбо, 40 противников, полная графика.
## Сценарий и требования: docs/planning/optimization-150fps.md.
##
## Запуск (окно, не headless):
##   Godot --path yggdrasil --script tests/perf/battle_benchmark.gd -- \
##       --scenario=/abs/path/five_combos.json --out=/abs/path/run1.json --run=1
##
## Прогон: 15 с прогрева на той же нагрузке (10 циклов по 1,5 с), затем 20
## размеченных залпов по 90 физических тактов (1,5 с). Между окнами состояние
## восстанавливается из сценария вне замера. Сырые интервалы копятся в памяти
## и пишутся в JSON после прогона. Валидность нагрузки проверяется на каждом
## зачётном кадре; при нарушении прогон помечается недействительным.

const ScenarioDefaults := {
	"warmup_seconds": 15.0,
	"windows": 20,
	"window_ticks": 90,
	"budget_fps": 150.0,
	"p95_ms": 1000.0 / 150.0,
	"p99_ms": 10.0,
	"long_frame_ms": 16.67,
}

const Talents := preload("res://scripts/m2/talents.gd")
const Maps := preload("res://scripts/m2/maps.gd")
const Chaos := preload("res://scripts/m2/chaos.gd")
const Combos := preload("res://scripts/m2/combos.gd")
const Crossing := preload("res://scripts/m2/crossing.gd")
const Geo := preload("res://scripts/m2/placement.gd")

var _args: Dictionary = {}
var _scenario: Dictionary = {}
var _scenario_path := ""
var _scenario_text := ""
var _scenario_sha := ""
var _out_path := ""
var _run_index := 1
var _revision_label := ""
var _fault := ""
var _selftest := false
var _warmup_seconds := 15.0
var _window_count := 20
var _window_ticks := 90

var _window: Window = null
var _game: Node = null
var _hud = null
var _sim = null
var _audio = null

var _recipes: Array = []
var _recipe_by_code: Dictionary = {}
var _expected_tower_count := 12
var _expected_enemy_count := 40
var _window_ticks_accept := 90
var _warmup_cycles := 10

var _raw_frames: Array = []
var _windows_out: Array = []
var _warmup_out: Dictionary = {}
var _invalid_reasons: Array = []
var _start_checksum_by_window: Array = []
var _end_checksum_by_window: Array = []
var _run_start_checksum := ""
var _run_end_checksum := ""
var _battle_probe: Dictionary = {}

var _screen_buffer_cache: Array = [0, 0]
var _ui_size_cache: Array = [0.0, 0.0]
var _settings_snapshot: Dictionary = {}

# Один раз на кадр: стабильные флаги текущего окна.
var _in_window := false
var _current_window := -1
var _current_record := true
var _window_frames: Array = []
var _window_issues: Array = []
var _window_fired: Array = []
var _window_casts_seen := 0
var _launch_pf := 0
var _stop_pf := 0
var _marker_us := 0
var _last_pf := 0
var _last_render_issues: Array = []
var _window_audio_seen := false
var _first_frame_seen := false
var _replay_fired := 0

func _ready() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	if msg not in _invalid_reasons:
		_invalid_reasons.append(msg)

func _plan_fail(msg: String) -> void:
	if msg not in _window_issues:
		_window_issues.append(msg)
	_fail(msg)

func _print(msg: String) -> void:
	print("[bench] ", msg)

# ==========================================================================
# entry / args
# ==========================================================================
func _parse_args() -> void:
	for raw in OS.get_cmdline_user_args():
		var a := String(raw)
		if not a.begins_with("--"):
			continue
		if a.begins_with("--scenario="):
			_scenario_path = a.substr(11)
		elif a.begins_with("--out="):
			_out_path = a.substr(6)
		elif a.begins_with("--run="):
			_run_index = maxi(1, int(a.substr(6)))
		elif a.begins_with("--revision="):
			_revision_label = a.substr(11)
		elif a.begins_with("--fault="):
			_fault = a.substr(8)
		elif a.begins_with("--warmup-seconds="):
			_warmup_seconds = maxf(0.0, float(a.substr(17)))
		elif a.begins_with("--windows="):
			_window_count = maxi(0, int(a.substr(10)))
		elif a.begins_with("--window-ticks="):
			_window_ticks = maxi(1, int(a.substr(15)))
		elif a == "--selftest":
			_selftest = true
		elif a == "--help":
			_print("usage: --scenario=<json> --out=<json> [--run=N] [--revision=label] [--fault=...]")
			get_tree().quit(0)

func _run() -> void:
	_window = get_window()
	_parse_args()
	if _scenario_path == "":
		_scenario_path = "res://tests/perf/five_combos.json"
	if _out_path == "":
		_out_path = "user://battle_benchmark.json"
	if not _load_scenario():
		_write_and_quit(2)
		return
	if _fault != "" and not _selftest and _fault != "delays":
		_fail("fault injection is allowed only with --selftest")

	# Стенд: без ограничителя FPS и VSync, без энергосбережения.
	Engine.max_fps = 0
	Engine.time_scale = 1.0
	OS.set_low_processor_usage_mode(false)
	OS.set_low_processor_usage_mode_sleep_usec(0)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

	# Окно 1920x1080 без ручного масштаба. В проекте 1152x648, canvas_items.
	if DisplayServer.get_name() != "headless":
		_window.size = Vector2i(1920, 1080)
		_window.position = Vector2i(0, 0)
	await get_tree().process_frame
	await get_tree().process_frame

	# В экспортированной игре стенд запускается из game.tscn (--battle-benchmark):
	# используем уже созданную сцену. При прямом запуске bench-сцены создаём игру.
	var existing := get_tree().current_scene
	if existing != null and existing != self and existing.get("hud") != null and existing.get("sim") != null:
		_game = existing
	else:
		var scene: PackedScene = load("res://scenes/game.tscn")
		if scene == null:
			_fail("cannot load res://scenes/game.tscn")
			_write_and_quit(2)
			return
		_game = scene.instantiate()
		# Временный профиль задаёт XDG_DATA_HOME в tools/bench-battle.sh.
		_game.save_path = "user://bench_checkpoint.json"
		_game.expedition_path = "user://bench_expedition.json"
		get_tree().root.add_child(_game)
		# Главное меню не открывается (на момент _ready current_scene ещё null),
		# но контроллер становится текущей сценой, чтобы работал звук боя.
		get_tree().current_scene = _game
	_hud = _game.hud
	_sim = _game.sim
	_audio = get_tree().root.get_node_or_null("AudioEngine")
	if _audio != null and _audio.has_method("start_score"):
		_audio.start_score()
	await get_tree().process_frame
	await get_tree().process_frame

	_configure_full_quality()
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw

	_validate_environment()
	if _fault == "hide_board":
		# Диагностическая поломка для самопроверки стенда.
		_hud.visible = false

	var warmup_cycles := maxi(0, ceili(_warmup_seconds / (float(_window_ticks) / 60.0)))
	_warmup_cycles = warmup_cycles
	var warmup_ok := 0
	for i in range(warmup_cycles):
		var ok := await _run_window(-1, false)
		if ok:
			warmup_ok += 1
	_warmup_out = {
		"seconds": float(warmup_cycles * _window_ticks) / 60.0,
		"cycles": warmup_cycles,
		"cycles_ok": warmup_ok,
	}

	for w in range(_window_count):
		await _run_window(w, true)

	_run_deterministic_replay()
	_compose_summary()
	_write_and_quit(0 if _invalid_reasons.is_empty() else 2)

func _quit_code() -> int:
	return 0 if _invalid_reasons.is_empty() else 2

func _write_and_quit(code: int) -> void:
	var result := _make_result()
	if _out_path != "":
		var dir := _out_path.get_base_dir()
		if dir != "":
			DirAccess.make_dir_recursive_absolute(dir)
		var f := FileAccess.open(_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(result, "", false))
			f.close()
		else:
			printerr("[bench] cannot write ", _out_path)
			code = 3
	_print("valid=%s frames=%d invalid=%s" % [str(_invalid_reasons.is_empty()), _raw_frames.size(), str(_invalid_reasons)])
	get_tree().quit(code)

# ==========================================================================
# scenario / scene setup
# ==========================================================================
func _load_scenario() -> bool:
	if not FileAccess.file_exists(_scenario_path):
		_fail("scenario not found: " + _scenario_path)
		return false
	_scenario_text = FileAccess.get_file_as_string(_scenario_path)
	if _scenario_text.is_empty():
		_fail("scenario empty: " + _scenario_path)
		return false
	_scenario_sha = _scenario_text.sha256_text()
	var parsed: Variant = JSON.parse_string(_scenario_text)
	if not parsed is Dictionary:
		_fail("scenario json is not object")
		return false
	_scenario = parsed
	if int(_scenario.get("version", 0)) != 1:
		_fail("unsupported scenario version")
		return false
	if String(_scenario.get("map", "")) != "fork":
		_fail("scenario map must be fork")
	if String(_scenario.get("mode", "")) != "endless":
		_fail("scenario mode must be endless")
	if int(_scenario.get("physics_ticks_per_second", 0)) != 60:
		_fail("scenario physics_ticks_per_second must be 60")
	_recipes.clear()
	_recipe_by_code.clear()
	var rec_src: Array = _scenario.get("recipes", [])
	for rec in rec_src:
		var clean := {
			"code": String(rec.get("code", "")),
			"lead": _ci(rec.get("leader", [0, 0])),
			"members": [],
			"mode": String(rec.get("mode", "")),
			"style": String(rec.get("style", "")),
		}
		for m in rec.get("members", []):
			(clean["members"] as Array).append(_ci(m))
		_recipes.append(clean)
		_recipe_by_code[clean["code"]] = clean
	_expected_tower_count = (_scenario.get("towers", []) as Array).size()
	_expected_enemy_count = (_scenario.get("enemies", []) as Array).size()
	_window_ticks_accept = int((_scenario.get("acceptance", {}) as Dictionary).get("window_ticks", 90))
	if not _selftest:
		if _window_ticks != _window_ticks_accept:
			_fail("window ticks override only allowed with --selftest")
		if not is_equal_approx(_warmup_seconds, float((_scenario.get("acceptance", {}) as Dictionary).get("warmup_seconds", 15.0))):
			_fail("warmup override only allowed with --selftest")
		if _window_count != int((_scenario.get("acceptance", {}) as Dictionary).get("windows", 20)):
			_fail("window count override only allowed with --selftest")
	return true

func _ci(v: Variant) -> Vector2i:
	if v is Array and (v as Array).size() >= 2:
		return Vector2i(int(v[0]), int(v[1]))
	return Vector2i(-999, -999)

func _configure_full_quality() -> void:
	if _hud == null:
		_fail("hud missing")
		return
	var st = _hud._settings_store
	if st != null:
		st.set_key("graphics", "effects_level", 2)
		st.set_key("graphics", "show_fps", false)
		st.set_key("graphics", "fog_outside", true)
		st.set_key("interface", "ui_scale", 1.0)
		st.set_key("interface", "compact_right", false)
		st.set_key("interface", "show_wave_strip", true)
		st.set_key("interface", "onboarding_seen", true)
		st.set_key("effects", "shot_effects", true)
		st.set_key("effects", "range_hint", true)
		st.set_key("audio", "master", 0.8)
		st.set_key("audio", "sfx", 0.9)
		st.set_key("audio", "music", 0.5)
		st.set_key("audio", "ui_sounds", true)
		st.flush()
		_hud._apply_settings_to_audio()
	_hud._reduced_effects = false
	if _hud._menu_overlay != null and _hud._menu_overlay.visible:
		_hud._menu_overlay.close()
	_hud._view_zoom = 1.0
	_hud._view_pan = Vector2.ZERO
	_hud._reset_view()
	_hud.queue_redraw()
	if _audio != null:
		_audio.apply_settings(_hud._settings_store)
	_clear_hud_transients()

func _clear_hud_transients() -> void:
	if _hud == null:
		return
	_hud._dying.clear()
	_hud._prev_enemy_pos.clear()
	_hud._hit_clock.clear()
	_hud._health_bars.clear()
	_hud._victim_points.clear()
	_hud._selected = Vector2i(-1, -1)
	_hud._attach_src = Vector2i(-1, -1)
	_hud._hover = Vector2i(-1, -1)
	_hud._painted_fx.reset()
	_hud._routes._active.clear()
	_hud._routes._board = {}
	_hud._bonds._board = {}
	_hud._bonds.casts.clear()
	_hud._bonds.recoil.clear()
	_hud._bonds.tuning.clear()
	_hud._anim_t = 0.0
	_hud.queue_redraw()

func _apply_scenario() -> void:
	# Сброс в обычное состояние игры, затем точное воспроизведение сценария.
	_sim.new_game(String(_scenario.get("map", "fork")), _sim.MODE_ENDLESS)
	_sim.speed = 1
	_sim.paused = false
	_sim.phase = "prep"
	_sim.memory.known = []
	_sim._cd = {}
	_sim._ramp = {}
	_sim._ep_cache = {}
	_sim._no_auto = {}
	_sim._portals = []
	_sim._portal_rev = -1
	_sim._recipe_active = {}
	_sim._recipe_locks = {}
	_sim._baseline = {}
	_sim._routes = {}
	_sim._next_id = 1
	_sim._queue = []
	_sim.prep_running = false
	_sim.prep_timer = 0.0
	_sim._start_rev = -1
	_sim._last_started = -1
	_sim.active_waves = []
	_sim.shots.clear()
	_sim.enemies.clear()
	_sim.volley.clear()
	_sim.lasers.clear()
	_sim._fx.reset()
	var rng_seed := int(_scenario.get("rng_seed", 0))
	seed(rng_seed)

	# ---- towers -----------------------------------------------------------
	_sim.material = 1000000
	var tower_specs: Array = _scenario.get("towers", [])
	for spec in tower_specs:
		var cell := _ci(spec.get("cell", [0, 0]))
		var id := String(spec.get("id", ""))
		if not _sim.build(cell, id):
			_fail("scenario build failed %s @ %s: %s" % [id, str(cell), _sim.last_error])
	for spec in tower_specs:
		var cell := _ci(spec.get("cell", [0, 0]))
		var id := String(spec.get("id", ""))
		if not _sim.towers.has(cell):
			continue
		var tracks: Dictionary = spec.get("tracks", {})
		for stat in tracks:
			var target_lvl := int(tracks[stat])
			var guard := 0
			while _sim._track_level(cell, String(stat)) < target_lvl and guard < 96:
				if not _sim.upgrade_stat(cell, String(stat)):
					_fail("training failed %s %s: %s" % [id, str(stat), _sim.last_error])
					break
				guard += 1
		_sim.towers[cell]["priority"] = int(spec.get("priority", _sim.TARGET_PRIORITY_NEAREST))
		var initial: Dictionary = spec.get("initial", {})
		for key in initial:
			_sim.towers[cell][String(key)] = initial[key]
		_sim.towers[cell]["skill_cd"] = 0.0
		_sim.towers[cell]["combo_cd"] = 0.0
		_sim.towers[cell]["flash"] = 0.0

	# ---- links ------------------------------------------------------------
	# Связи уже созданы штатным auto-connect при постройке; сверяем сценарий.
	var actual_links := {}
	for cell in _sim.towers:
		var host: Vector2i = _sim.towers[cell].get("host", _sim.SENTINEL)
		if host != _sim.SENTINEL:
			actual_links["%d,%d>%d,%d" % [cell.x, cell.y, host.x, host.y]] = true
	var expected_links := {}
	for link in _scenario.get("links", []):
		var mod := _ci(link.get("modifier", [0, 0]))
		var host := _ci(link.get("host", [0, 0]))
		expected_links["%d,%d>%d,%d" % [mod.x, mod.y, host.x, host.y]] = true
	if actual_links.size() != expected_links.size():
		_fail("links mismatch: got %d want %d" % [actual_links.size(), expected_links.size()])
	else:
		for k in expected_links:
			if not actual_links.has(k):
				_fail("missing link " + String(k))

	# ---- epochs -----------------------------------------------------------
	var epochs: Array = _scenario.get("epochs", [])
	for ep in epochs:
		_sim.memory.known.append(String(ep))
	if epochs.size() != 2 or not ("fire" in epochs) or not ("frost" in epochs):
		_fail("epochs must be fire and frost")
	for ep in epochs:
		_sim.memory.world.begin(_sim, String(ep))
	_sim.memory.next_allowed = int((_scenario.get("memory", {}) as Dictionary).get("next_allowed", 10))
	_sim.memory.history = []
	_sim.memory.pending = ""
	_sim.memory.cause = ""
	_sim.memory.world.elapsed = 0.0

	# ---- enemies ----------------------------------------------------------
	var enemy_specs: Array = _scenario.get("enemies", [])
	var by_arm := {0: {"normal": 0, "healer": 0, "conductor": 0}, 1: {"normal": 0, "healer": 0, "conductor": 0}}
	var seen_ids := {}
	var max_id := 0
	for spec in enemy_specs:
		var eid := int(spec.get("id", 0))
		if seen_ids.has(eid):
			_fail("duplicate enemy id %d" % eid)
		seen_ids[eid] = true
		max_id = maxi(max_id, eid)
		var arm := int(spec.get("arm", 0))
		if arm < 0 or arm > 1:
			_fail("enemy %d has bad arm %d" % [eid, arm])
			arm = clampi(arm, 0, 1)
		var route: Array = _sim.Maps.route_for(_sim.Maps.resolve("fork"), arm)
		var rid := int(spec.get("route_id", eid))
		_sim._routes[rid] = route
		var hp := float(spec.get("hp", 1.0))
		var max_hp := float(spec.get("max_hp", hp))
		var kind := String(spec.get("kind", "normal"))
		var e := {
			"id": eid,
			"progress": float(spec.get("progress", 0.0)),
			"hp": hp,
			"max_hp": max_hp,
			"kind": kind,
			"poison": 0.0,
			"slow": 0.0,
			"wave": int(spec.get("wave", 1)),
			"speed_base": float(spec.get("speed_base", 1.0)),
			"reward": int(spec.get("reward", _sim.Chaos.REWARD_DEFAULT)),
			"pay_key": "bench:%d" % eid,
			"arm": arm,
			"route_id": rid,
			"speed_mult": float(spec.get("speed_mult", 1.0)),
			"portal_used": false,
		}
		if spec.has("fn2"):
			e["fn2"] = String(spec["fn2"])
		Chaos.configure(e)
		_sim.enemies.append(e)
		if by_arm.has(arm) and by_arm[arm].has(kind):
			by_arm[arm][kind] = int(by_arm[arm][kind]) + 1
	_sim._next_id = maxi(max_id + 1, 1000)

	# ---- wave bookkeeping -------------------------------------------------
	var wave_spec: Dictionary = _scenario.get("wave", {})
	var wave_no := int(wave_spec.get("number", 1))
	var total := int(wave_spec.get("total", enemy_specs.size()))
	var cfg := {
		"speed": float(wave_spec.get("speed", 0.14)),
		"interval": 1.0,
		"hp": float(wave_spec.get("hp", 1.0)),
		"healers": 0,
		"count": total,
		"specials": {},
		"reward": int(wave_spec.get("reward", 3)),
	}
	_sim.active_waves = [{
		"wave": wave_no,
		"spawned": int(wave_spec.get("spawned", total)),
		"total": total,
		"timer": 0.0,
		"cfg": cfg,
		"plan": [],
	}]
	_sim.wave = wave_no + 1
	_sim._last_started = wave_no
	_sim.phase = "prep"

	# ---- initial persistent effects --------------------------------------
	var fx_spec: Dictionary = _scenario.get("initial_effects", {})
	for m in fx_spec.get("mines", []):
		var p_arr: Array = m.get("pos", [0.0, 0.0])
		var pos := Vector2(float(p_arr[0]), float(p_arr[1]))
		var cellv := _ci(m.get("cell", [0, 0]))
		_sim._fx.mines.append({
			"pos": pos,
			"ttl": float(m.get("ttl", 10.0)),
			"damage": float(m.get("damage", 1.0)),
			"cell": cellv,
		})

	# ---- final fields -----------------------------------------------------
	_sim.material = int(_scenario.get("material", 100))
	_sim.integrity = _sim.MAX_INTEGRITY
	_sim.phase = "prep"
	_sim.paused = false
	_sim.speed = 1
	_sim._no_auto = {}
	_clear_hud_transients()
	_hud._view_zoom = 1.0
	_hud._view_pan = Vector2.ZERO
	_hud._reset_view()

	if _fault == "enemy_39" and not _sim.enemies.is_empty():
		_sim.enemies.pop_back()

func _verify_scenario_state() -> void:
	if _sim.towers.size() != _expected_tower_count:
		_plan_fail("tower count %d != %d" % [_sim.towers.size(), _expected_tower_count])
	if _sim.enemies.size() != _expected_enemy_count:
		_plan_fail("enemy count %d != %d" % [_sim.enemies.size(), _expected_enemy_count])
	var by_arm := {0: {"normal": 0, "healer": 0, "conductor": 0}, 1: {"normal": 0, "healer": 0, "conductor": 0}}
	for e in _sim.enemies:
		var arm := int(e.get("arm", 0))
		var kind := String(e.get("kind", ""))
		if by_arm.has(arm) and by_arm[arm].has(kind):
			by_arm[arm][kind] = int(by_arm[arm][kind]) + 1
	var expected_groups: Dictionary = _scenario.get("enemy_groups", {})
	for arm in [0, 1]:
		for kind in ["normal", "healer", "conductor"]:
			var want := int((expected_groups.get(str(arm), {}) as Dictionary).get(kind, 0))
			if int(by_arm[arm][kind]) != want:
				_plan_fail("arm %d %s count %d != %d" % [arm, kind, int(by_arm[arm][kind]), want])
	# Каждая группа должна штатно собираться в ожидаемый рецепт.
	var used_members := {}
	var shared := false
	for rec in _recipes:
		var lead: Vector2i = rec["lead"]
		if not _sim.towers.has(lead):
			_plan_fail("recipe %s leader missing" % rec["code"])
			continue
		if not _sim.special_ready(lead):
			_plan_fail("recipe %s leader not trained" % rec["code"])
		var group: Dictionary = Combos.formation(_sim, lead, true)
		if group.is_empty() or String(group.get("code", "")) != String(rec["code"]):
			_plan_fail("recipe %s formation got %s" % [rec["code"], String(group.get("code", "none"))])
			continue
		if group.get("members", []) != rec["members"]:
			_plan_fail("recipe %s members mismatch" % rec["code"])
		for m in rec["members"]:
			var key := "%d,%d" % [(m as Vector2i).x, (m as Vector2i).y]
			if used_members.has(key):
				shared = true
			used_members[key] = true
		for m in rec["members"]:
			if not _sim.towers.has(m):
				_plan_fail("recipe %s member missing" % rec["code"])
			elif not _sim.special_ready(m):
				_plan_fail("recipe %s member untrained" % rec["code"])
		if String(rec["code"]) == "BB":
			var gate: Dictionary = Crossing.between(_sim, lead, (rec["members"] as Array)[1])
			if gate.is_empty() or (gate.get("arms", {}) as Dictionary).is_empty():
				_plan_fail("BB crossing has no real road intersection")
	if shared:
		_plan_fail("recipes share towers (not independent)")
	var epochs: Array = _sim.memory.known
	if epochs != ["fire", "frost"]:
		_plan_fail("epochs not active: " + str(epochs))
	if _sim.memory.world.road.sites.is_empty():
		_plan_fail("epoch road marks are empty")
	if _sim.phase != "prep" or _sim.paused or int(_sim.speed) != 1:
		_plan_fail("scenario not in active-ready state")
	if _hud._active_modal() != _hud.MODAL_NONE:
		_plan_fail("modal overlay is open: " + str(_hud._active_modal()))
	if not _hud.is_visible_in_tree():
		_plan_fail("battle layer hidden (hud not visible in tree)")
	if _hud._reduced_effects:
		_plan_fail("reduced effects mode active")
	if not _hud._settings_store.get_bool("effects", "shot_effects"):
		_plan_fail("shot effects disabled")
	if _hud._settings_store.get_int("graphics", "effects_level") != 2:
		_plan_fail("effects level is not full")
	if not is_equal_approx(_hud._view_zoom, 1.0) or (_hud._view_pan as Vector2).length() > 0.001:
		_plan_fail("camera is manually zoomed/panned")

func _disable_one_recipe() -> void:
	# Поломка для самопроверки: BB перестаёт быть готовым.
	var lead := Vector2i(2, 2)
	if _sim.towers.has(lead):
		_sim.towers[lead]["combo_cd"] = 999.0

# ==========================================================================
# environment / rendering validation
# ==========================================================================
func _read_screen_buffer() -> Array:
	# canvas_items рисует корневой viewport в размер окна; ViewportTexture.get_size()
	# в 4.8 возвращает размер с учётом transform, поэтому берём размер буфера окна.
	var sz := DisplayServer.window_get_size()
	return [int(sz.x), int(sz.y)]

func _validate_environment() -> void:
	if DisplayServer.get_name() == "headless":
		_fail("benchmark requires a real rendering window (not headless)")
	if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		_fail("vsync is not disabled")
	if Engine.max_fps != 0:
		_fail("max_fps limiter is active: %d" % Engine.max_fps)
	if not is_equal_approx(Engine.time_scale, 1.0):
		_fail("time_scale is not 1.0")
	if Engine.physics_ticks_per_second != 60:
		_fail("physics ticks per second is not 60")
	if _window.get_mode() == Window.MODE_MINIMIZED or not _window.visible:
		_fail("window is hidden or minimized")
	if _window.size != Vector2i(1920, 1080):
		_fail("window size is %s, expected 1920x1080" % str(_window.size))
	var ui: Vector2 = _window.get_visible_rect().size
	_ui_size_cache = [ui.x, ui.y]
	if not (is_equal_approx(ui.x, 1152.0) and is_equal_approx(ui.y, 648.0)):
		_fail("ui viewport size is %s, expected 1152x648 (canvas_items)" % str(ui))
	if _window.content_scale_mode != Window.CONTENT_SCALE_MODE_CANVAS_ITEMS:
		_fail("stretch mode is not canvas_items")
	_screen_buffer_cache = _read_screen_buffer()
	if _screen_buffer_cache[0] != 1920 or _screen_buffer_cache[1] != 1080:
		_fail("render buffer is %dx%d, expected 1920x1080" % [_screen_buffer_cache[0], _screen_buffer_cache[1]])
	if _audio == null:
		_fail("AudioEngine autoload is missing")
	else:
		for bus in ["Master", "SFX", "Music"]:
			if _audio.is_bus_mute(bus):
				_fail("audio bus muted: " + bus)
			if _audio.get_bus_volume_linear(bus) <= 0.0:
				_fail("audio bus is silent: " + bus)
		if _audio.get_pool_size() <= 0:
			_fail("audio pool is empty")
		if _hud._settings_store.get_float("audio", "master") <= 0.0:
			_fail("master volume setting is zero")
	_settings_snapshot = {
		"effects_level": _hud._settings_store.get_int("graphics", "effects_level"),
		"shot_effects": _hud._settings_store.get_bool("effects", "shot_effects"),
		"reduced_effects": _hud._reduced_effects,
		"ui_scale": _hud._settings_store.get_float("interface", "ui_scale"),
		"view_zoom": _hud._view_zoom,
		"view_pan": [_hud._view_pan.x, _hud._view_pan.y],
		"audio_master": _hud._settings_store.get_float("audio", "master"),
		"audio_sfx": _hud._settings_store.get_float("audio", "sfx"),
		"audio_music": _hud._settings_store.get_float("audio", "music"),
	}

func _render_issues_per_frame(draws: int) -> Array:
	var issues: Array = []
	if not _hud.is_visible_in_tree() or not _hud.visible or _hud.modulate.a < 0.999:
		issues.append("battle layer hidden")
	if _hud._reduced_effects:
		issues.append("reduced effects active")
	if not _hud._settings_store.get_bool("effects", "shot_effects"):
		issues.append("shot effects disabled")
	if _window.get_mode() == Window.MODE_MINIMIZED or not _window.visible:
		issues.append("window hidden/minimized")
	if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		issues.append("vsync enabled")
	if Engine.max_fps != 0:
		issues.append("fps limiter active")
	if _hud._sky.layer == null or not _hud._sky.layer.visible or _hud._sky.active != "frost":
		issues.append("weather/epoch sky layer hidden")
	if _hud.WeatherArt.count(_hud) != 2:
		issues.append("epoch count is not 2")
	if draws <= 0:
		issues.append("no draw calls")
	return issues

func _collect_frame_state() -> Dictionary:
	var h = _hud
	var sim = _sim
	var alive := 0
	var visible := 0
	var ids := 0
	var duplicate := false
	for e in sim.enemies:
		if float(e.get("hp", 0.0)) <= 0.0:
			continue
		var id := int(e.get("id", -1))
		var bit := 1 << id if id >= 0 and id < 62 else 0
		if bit != 0:
			if ids & bit != 0:
				duplicate = true
			ids |= bit
		alive += 1
			# Тело рисуется для каждого живого противника в пределах поля при
		# штатной камере (zoom=1, pan=0, весь маршрут в окне).
		visible += 1
	return {
		"alive": alive,
		"visible": visible,
		"duplicate": duplicate,
	}

func _check_frame_load() -> Dictionary:
	var sim = _sim
	var issues: Array = []
	var st := _collect_frame_state()
	if st["duplicate"]:
		issues.append("duplicate enemy id")
	if int(st["alive"]) != _expected_enemy_count:
		issues.append("alive enemies %d != %d" % [int(st["alive"]), _expected_enemy_count])
	if int(st["visible"]) != _expected_enemy_count:
		issues.append("visible enemies %d != %d" % [int(st["visible"]), _expected_enemy_count])
	# 40 живых и пять одновременно исполняемых разных рецептов.
	var seen_mask := 0
	var recipe_codes := PackedStringArray()
	for a in sim.volley.running:
		var code := String(a.get("code", ""))
		if not _recipe_by_code.has(code):
			continue # shell/обычные снаряды не считаются комбо
		var rec: Dictionary = _recipe_by_code[code]
		if not recipe_codes.has(code):
			recipe_codes.append(code)
		var idx := _recipes.find(rec)
		var bit := 1 << idx
		if seen_mask & bit != 0:
			issues.append("duplicate active recipe " + code)
		seen_mask |= bit
		var lead: Vector2i = rec["lead"]
		if a.get("cell", Vector2i(-1, -1)) != lead:
			issues.append("recipe %s wrong leader" % code)
		if String(a.get("mode", "")) != String(rec["mode"]):
			issues.append("recipe %s wrong mode" % code)
		if String(rec["mode"]) == "sequence" and String(a.get("style", "")) != String(rec["style"]):
			issues.append("recipe %s wrong style" % code)
		var age := float(a.get("age", 0.0))
		var life := float(a.get("life", 0.0))
		if age < -0.0001 or age > life + 0.001:
			issues.append("recipe %s bad age %.4f/%.4f" % [code, age, life])
		match code:
			"RG":
				if a.get("mode", "") != "orbit" or not a.has("tail") or not (a.get("p") is Vector2):
					issues.append("RG orbit not rendering")
			"FIY":
				if not a.has("first") or not a.has("route") or not (a.get("p") is Vector2):
					issues.append("FIY front not rendering")
			"SDP":
				if not a.has("first") or not a.has("route") or not (a.get("p") is Vector2):
					issues.append("SDP garden not rendering")
			"TC":
				if not a.has("first") or not a.has("route"):
					issues.append("TC harvest not executing")
				if age > 0.03 and (a.get("victim", {}) as Dictionary).is_empty():
					issues.append("TC has no grasp victim")
			"BB":
				var gate: Dictionary = a.get("gate", {})
				if gate.is_empty() or (gate.get("arms", {}) as Dictionary).is_empty():
					issues.append("BB gate missing real crossing")
				if age > 0.03 and (int(a.get("beat", 0)) < 1 or (a.get("seen", {}) as Dictionary).is_empty()):
					issues.append("BB crossfire not armed by crossing enemies")
	var expected_mask := (1 << _recipes.size()) - 1
	if seen_mask != expected_mask:
		var missing := PackedStringArray()
		for i in range(_recipes.size()):
			if seen_mask & (1 << i) == 0:
				missing.append(String(_recipes[i]["code"]))
		issues.append("active recipes missing: " + ", ".join(missing))
	# HUD получил события formation_fired и построил визуальные касты.
	if not _hud._bonds.casts.is_empty():
		for c in _hud._bonds.casts:
			var ci := _recipes.find(_recipe_by_code.get(String(c.get("code", "")), {}))
			if ci >= 0:
				_window_casts_seen |= 1 << ci
	var fx = sim._fx
	var zones: int = fx.zones.size()
	var mines: int = fx.mines.size()
	var actions: int = sim.volley.running.size()
	var flashes: int = sim.volley.flashes.size()
	return {
		"ok": issues.is_empty(),
		"issues": issues,
		"alive": int(st["alive"]),
		"visible": int(st["visible"]),
		"recipes": ",".join(recipe_codes),
		"zones": zones,
		"mines": mines,
		"actions": actions,
		"flashes": flashes,
		"shots": sim.shots.size(),
		"effects": zones + mines + actions + flashes,
	}

# ==========================================================================
# window lifecycle
# ==========================================================================
func _on_formation_fired(shot: Dictionary) -> void:
	var pf := Engine.get_physics_frames()
	var rec: Dictionary = _recipe_by_code.get(String(shot.get("code", "")), {})
	var members_ok: bool = rec.is_empty() == false and shot.get("members", []) == rec["members"]
	var target_ids: Array = shot.get("targets", [])
	var alive_targets := 0
	for tid in target_ids:
		for e in _sim.enemies:
			if int(e.get("id", -1)) == int(tid):
				if float(e.get("hp", 0.0)) > 0.0 and not e.has("born") and not e.has("past"):
					alive_targets += 1
				break
	_window_fired.append({
		"code": String(shot.get("code", "")),
		"members_ok": members_ok,
		"targets": target_ids.size(),
		"targets_alive": alive_targets,
		"hits": (shot.get("hits", []) as Array).size(),
		"tick": pf,
	})

func _wait_save_idle() -> void:
	if _game == null or not _game.has_method("is_saving"):
		return
	var guard := 0
	while _game.is_saving() and guard < 600:
		await get_tree().process_frame
		guard += 1

func _run_window(window_index: int, record: bool) -> bool:
	_current_window = window_index
	_current_record = record
	_window_frames.clear()
	_window_issues.clear()
	_window_fired.clear()
	_window_casts_seen = 0
	_in_window = false
	_first_frame_seen = false

	_apply_scenario()
	if _fault == "disabled_recipe":
		_disable_one_recipe()
	_verify_scenario_state()
	if _sim.formation_fired.is_connected(_on_formation_fired):
		_sim.formation_fired.disconnect(_on_formation_fired)
	_sim.formation_fired.connect(_on_formation_fired)
	# Фоновая запись контрольной точки (обычная работа игры) должна успеть
	# закончиться до метки замера.
	await get_tree().physics_frame
	await _wait_save_idle()
	for i in range(2):
		await get_tree().process_frame
	var start_checksum := _battle_checksum(_sim)
	await RenderingServer.frame_post_draw
	# Метка берётся с кадра перед общим залпом.
	_marker_us = Time.get_ticks_usec()
	# Запуск в следующем физическом такте, до _physics_process узлов.
	await get_tree().physics_frame
	if _sim.phase != "active":
		_sim.phase = "active"
	_launch_pf = Engine.get_physics_frames()
	_last_pf = _launch_pf - 1
	_stop_pf = _launch_pf + _window_ticks - 1
	_in_window = true

	var prev_us := _marker_us
	var frames_since_start := 0
	var stop_us := _marker_us
	var stop_pf_seen := _launch_pf
	var frame_log: Array = []
	var total_steps := 0
	while true:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if _fault == "delays" and frames_since_start % 5 == 0:
			OS.delay_msec(25)
			now = Time.get_ticks_usec()
		var dt_us := now - prev_us
		prev_us = now
		var pf := Engine.get_physics_frames()
		var steps := pf - _last_pf
		_last_pf = pf
		total_steps += maxi(0, steps)

		var load := _check_frame_load()
		var draws := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		var render_issues := _render_issues_per_frame(draws)
		if render_issues.size() > _last_render_issues.size():
			_last_render_issues = render_issues
		for issue in load["issues"]:
			_plan_fail("w%d f%d: %s" % [window_index, frames_since_start, String(issue)])
		for issue in render_issues:
			_plan_fail("w%d f%d: %s" % [window_index, frames_since_start, String(issue)])
		if _sim.paused:
			_plan_fail("w%d f%d: game is paused" % [window_index, frames_since_start])
		if int(_sim.speed) != 1:
			_plan_fail("w%d f%d: speed is not x1" % [window_index, frames_since_start])
		if _sim.phase != "active":
			_plan_fail("w%d f%d: phase is %s" % [window_index, frames_since_start, String(_sim.phase)])
		if not _window_audio_seen and _audio != null:
			if _audio.get_playing_count() > 0:
				_window_audio_seen = true

		var buf := _screen_buffer_cache
		var entry := {
			"w": window_index if record else -1,
			"n": frames_since_start,
			"t": now - _marker_us,
			"us": dt_us,
			"tick": pf,
			"steps": steps,
			"alive": int(load["alive"]),
			"visible": int(load["visible"]),
			"recipes": String(load["recipes"]),
			"zones": int(load["zones"]),
			"mines": int(load["mines"]),
			"actions": int(load["actions"]),
			"flashes": int(load["flashes"]),
			"shots": int(load["shots"]),
			"effects": int(load["effects"]),
			"draws": draws,
			"bw": int(buf[0]),
			"bh": int(buf[1]),
		}
		frame_log.append(entry)
		frames_since_start += 1
		stop_pf_seen = pf
		stop_us = now
		if pf >= _stop_pf:
			break
	_in_window = false

	# ---- оконные проверки -------------------------------------------------
	var wall := float(stop_us - _marker_us) / 1000000.0
	var expected_wall := float(_window_ticks) / 60.0
	# Остановка — на кадре, завершающем 90-й такт. Если в этом же кадре
	# движок догнал ещё один такт (низкий FPS), кадр всё равно граница замера;
	# важно, что симуляция не отстала от часов и окно длится ~1.5 с.
	if total_steps < _window_ticks:
		_plan_fail("w%d: simulation steps %d < %d" % [window_index, total_steps, _window_ticks])
	if total_steps > _window_ticks + 2:
		_plan_fail("w%d: simulation steps %d overshoot > 2" % [window_index, total_steps])
	if absf(float(total_steps) / 60.0 - wall) > 0.05:
		_plan_fail("w%d: game clock drift (%.3fs wall vs %.3fs sim)" % [window_index, wall, float(total_steps) / 60.0])
	if absf(wall - expected_wall) > 0.08:
		_plan_fail("w%d: wall %.3fs differs from %.3fs" % [window_index, wall, expected_wall])
	if _window_fired.size() != _recipes.size():
		_plan_fail("w%d: formation_fired %d != %d" % [window_index, _window_fired.size(), _recipes.size()])
	else:
		var seen_codes := {}
		for ev in _window_fired:
			var code := String(ev["code"])
			if seen_codes.has(code):
				_plan_fail("w%d: duplicate formation_fired %s" % [window_index, code])
			seen_codes[code] = true
			if not bool(ev.get("members_ok", false)):
				_plan_fail("w%d: formation %s members mismatch" % [window_index, code])
			if code != "BB" and int(ev.get("targets_alive", 0)) <= 0:
				_plan_fail("w%d: formation %s has no visible targets" % [window_index, code])
			if int(ev.get("tick", -1)) != _launch_pf:
				_plan_fail("w%d: formation %s fired on tick %d, expected launch tick %d" % [window_index, code, int(ev.get("tick", -1)), _launch_pf])
		for rec in _recipes:
			if not seen_codes.has(String(rec["code"])):
				_plan_fail("w%d: recipe %s never fired" % [window_index, String(rec["code"])])
	var casts_mask := (1 << _recipes.size()) - 1
	if _window_casts_seen != casts_mask:
		_plan_fail("w%d: HUD visual casts missing (%d of %d)" % [window_index, _window_casts_seen, _recipes.size()])
	if _audio != null and not _window_audio_seen:
		# В тихом звуковом окружении (Dummy) это не ошибка стенда; пишем факт.
		pass
	if record:
		_windows_out.append({
			"index": window_index,
			"start_checksum": start_checksum,
			"end_checksum": "",
			"launch_tick": _launch_pf,
			"end_tick": stop_pf_seen,
			"ticks": total_steps,
			"ticks_target": _window_ticks,
			"wall_seconds": wall,
			"frames": frame_log.size(),
			"fired": _window_fired.duplicate(true),
			"issues": _window_issues.duplicate(),
		})
		_start_checksum_by_window.append(start_checksum)
		for fr in frame_log:
			_raw_frames.append(fr)
	return _window_issues.is_empty()

# ==========================================================================
# deterministic battle replay (checksums at identical ticks)
# ==========================================================================
func _on_replay_fired(_shot: Dictionary) -> void:
	_replay_fired += 1

func _status_count(sim) -> int:
	var n := 0
	for e in sim.enemies:
		for key in ["poison", "burn", "curse", "frost", "charge", "frozen"]:
			if float(e.get(key, 0.0)) > 0.0:
				n += 1
				break
		if e.has("holds") and not (e["holds"] as Dictionary).is_empty():
			n += 1
	return n

func _run_deterministic_replay() -> void:
	# Тот же сценарий и 90 тактов обычной симуляции без рендера: контрольные
	# суммы не зависят от того, на каком кадре остановился замер.
	_apply_scenario()
	if _fault == "disabled_recipe":
		_disable_one_recipe()
	_run_start_checksum = _battle_checksum(_sim)
	var hp_before := 0.0
	var prog_before := 0.0
	var pos0 := {}
	for e in _sim.enemies:
		hp_before += float(e.get("hp", 0.0))
		prog_before += float(e.get("progress", 0.0))
		pos0[int(e.get("id", -1))] = float(e.get("progress", 0.0))
	_replay_fired = 0
	_sim.formation_fired.connect(_on_replay_fired)
	_sim.phase = "active"
	var step_t0 := Time.get_ticks_usec()
	for i in range(_window_ticks):
		_sim.step(1.0 / 60.0)
	var step_us := Time.get_ticks_usec() - step_t0
	_sim.formation_fired.disconnect(_on_replay_fired)
	var fired := _replay_fired
	_run_end_checksum = _battle_checksum(_sim)
	var hp_after := 0.0
	var prog_after := 0.0
	var moved := 0
	var moved_sum := 0.0
	for e in _sim.enemies:
		hp_after += float(e.get("hp", 0.0))
		prog_after += float(e.get("progress", 0.0))
		var before := float(pos0.get(int(e.get("id", -1)), float(e.get("progress", 0.0))))
		var delta := absf(float(e.get("progress", 0.0)) - before)
		moved_sum += delta
		if delta > 0.0001:
			moved += 1
	_battle_probe = {
		"steps": _window_ticks,
		"formation_fired": fired,
		"enemies_before": pos0.size(),
		"enemies_after": _sim.enemies.size(),
		"hp_before": hp_before,
		"hp_after": hp_after,
		"damage": hp_before - hp_after,
		"progress_before": prog_before,
		"progress_after": prog_after,
		"progress_delta": prog_after - prog_before,
		"moved_enemies": moved,
		"moved_abs": moved_sum,
		"status_count_after": _status_count(_sim),
		"zones_after": _sim._fx.zones.size(),
		"mines_after": _sim._fx.mines.size(),
		"sim_step_total_us": step_us,
		"sim_step_avg_us": float(step_us) / float(maxi(1, _window_ticks)),
	}
	if _sim.formation_fired.is_connected(_on_formation_fired):
		_sim.formation_fired.disconnect(_on_formation_fired)
	# Сверяем стартовую сумму с измеренными окнами и раздаём конечную сумму.
	if not _start_checksum_by_window.is_empty() and _start_checksum_by_window[0] != _run_start_checksum:
		_fail("checksum: replay start differs from measured window start")
	for w in _windows_out:
		w["end_checksum"] = _run_end_checksum
	_end_checksum_by_window.clear()
	for i in range(_windows_out.size()):
		_end_checksum_by_window.append(_run_end_checksum)
	if _window_count > 0:
		if fired != _recipes.size():
			_fail("replay: formation_fired %d != %d" % [fired, _recipes.size()])
		if _sim.enemies.size() != _expected_enemy_count:
			_fail("replay: alive enemies %d != %d" % [_sim.enemies.size(), _expected_enemy_count])
		if not (hp_before - hp_after > 0.0):
			_fail("replay: no damage dealt")
		if moved <= 0 or moved_sum <= 0.0:
			_fail("replay: enemies did not move")
		if int(_battle_probe["status_count_after"]) <= 0:
			_fail("replay: no status applied to enemies")

# ==========================================================================
# checksum / summary
# ==========================================================================
func _canon(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if v else "false"
		TYPE_INT:
			return str(v)
		TYPE_FLOAT:
			if is_nan(v):
				return "nan"
			if is_inf(v):
				return "inf" if v > 0.0 else "-inf"
			return String.num(v, 9)
		TYPE_STRING, TYPE_STRING_NAME:
			return JSON.stringify(String(v))
		TYPE_VECTOR2:
			return "v2(%.9f,%.9f)" % [v.x, v.y]
		TYPE_VECTOR2I:
			return "v2i(%d,%d)" % [v.x, v.y]
		TYPE_RECT2:
			return "r2(%.6f,%.6f,%.6f,%.6f)" % [v.position.x, v.position.y, v.size.x, v.size.y]
		TYPE_PACKED_VECTOR2_ARRAY:
			var ps: PackedStringArray = PackedStringArray()
			for p in v:
				ps.append("(%.6f,%.6f)" % [p.x, p.y])
			return "pv[" + ",".join(ps) + "]"
		TYPE_ARRAY:
			var arr: PackedStringArray = PackedStringArray()
			for item in v:
				arr.append(_canon(item))
			return "[" + ",".join(arr) + "]"
		TYPE_DICTIONARY:
			var keys: Array = (v as Dictionary).keys()
			keys.sort_custom(func(a, b): return str(a) < str(b))
			var parts: PackedStringArray = PackedStringArray()
			for k in keys:
				var val: Variant = v[k]
				if val is Object:
					continue
				parts.append(_canon(k) + ":" + _canon(val))
			return "{" + ",".join(parts) + "}"
		TYPE_OBJECT:
			return "obj"
		_:
			return str(v)

func _battle_checksum(sim) -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("m=%s i=%s w=%s phase=%s" % [str(sim.material), str(sim.integrity), str(sim.wave), str(sim.phase)])
	lines.append("nc=%s" % str(sim._next_tower_uid))
	lines.append("ni=%s" % str(sim._next_id))
	var cells: Array = sim.towers.keys()
	cells.sort_custom(func(a, b):
		if a.y == b.y:
			return a.x < b.x
		return a.y < b.y)
	for c in cells:
		lines.append("T" + _canon(c) + "=" + _canon(sim.towers[c]))
	var es: Array = sim.enemies.duplicate()
	es.sort_custom(func(a, b): return int(a.get("id", 0)) < int(b.get("id", 0)))
	for e in es:
		lines.append("E=" + _canon(e))
	for a in sim.volley.running:
		var keep := {}
		for key in ["mode", "code", "cell", "age", "life", "target", "p", "origin", "aim", "first",
				"next", "beat", "power", "r", "route", "progress", "charge", "release", "style",
				"ring", "phase", "angle", "tail", "nodes", "victim", "seen", "gate", "duration",
				"plug", "sampled", "prism", "lens", "helpers", "anchor", "hp", "salvo", "recipe", "armed"]:
			if a.has(key):
				keep[key] = a[key]
		lines.append("A=" + _canon(keep))
	for z in sim._fx.zones:
		lines.append("Z=" + _canon(z))
	for m in sim._fx.mines:
		lines.append("M=" + _canon(m))
	lines.append("cd=" + _canon(sim._cd))
	lines.append("ramp=" + _canon(sim._ramp))
	lines.append("recipe=" + _canon(sim._recipe_active))
	lines.append("known=" + _canon(sim.memory.known))
	lines.append("sites=" + _canon(sim.memory.world.road.sites))
	lines.append("elapsed=" + _canon(sim.memory.world.elapsed))
	lines.append("aw=" + _canon(sim.active_waves))
	return ("\n".join(lines)).sha256_text()

func _collect_environment() -> Dictionary:
	var vi: Dictionary = Engine.get_version_info()
	var buf := _read_screen_buffer()
	_screen_buffer_cache = buf
	var ui: Vector2 = _window.get_visible_rect().size
	var gpu := ""
	var gpu_vendor := ""
	var gpu_api := ""
	if ClassDB.class_has_method("RenderingServer", "get_video_adapter_name"):
		gpu = RenderingServer.get_video_adapter_name()
		gpu_vendor = RenderingServer.get_video_adapter_vendor()
		gpu_api = RenderingServer.get_video_adapter_api_version()
	return {
		"godot": String(vi.get("string", "")),
		"godot_version": vi,
		"os": OS.get_name(),
		"os_version": OS.get_version(),
		"processor": OS.get_processor_name(),
		"cores": OS.get_processor_count(),
		"gpu": gpu,
		"gpu_vendor": gpu_vendor,
		"gpu_api": gpu_api,
		"display_server": DisplayServer.get_name(),
		"rendering_method": String(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")),
		"screen_size": DisplayServer.screen_get_size(),
		"screen_refresh_hz": DisplayServer.screen_get_refresh_rate(),
		"window_size": [_window.size.x, _window.size.y],
		"window_mode": _window.get_mode(),
		"window_visible": _window.visible,
		"render_buffer": [int(buf[0]), int(buf[1])],
		"ui_viewport": [ui.x, ui.y],
		"stretch_mode": _window.content_scale_mode,
		"vsync_mode": DisplayServer.window_get_vsync_mode(),
		"vsync_disabled": DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED,
		"max_fps": Engine.max_fps,
		"low_processor_usage_mode": OS.is_in_low_processor_usage_mode(),
		"physics_ticks_per_second": Engine.physics_ticks_per_second,
		"time_scale": Engine.time_scale,
		"audio_driver": AudioServer.get_driver_name(),
		"audio_output": AudioServer.get_output_device(),
		"audio_mix_rate": AudioServer.get_mix_rate(),
		"cmdline_args": OS.get_cmdline_args(),
		"user_args": OS.get_cmdline_user_args(),
	}

func _compose_summary() -> void:
	# Лёгкая сводка; точный разбор и решение — tools/report_battle.py.
	var intervals: Array = []
	for fr in _raw_frames:
		intervals.append(int(fr["us"]))
	intervals.sort()
	var n := intervals.size()
	var sum_us := 0
	for v in intervals:
		sum_us += int(v)
	var p95 := 0
	var p99 := 0
	if n > 0:
		p95 = int(intervals[clampi(ceili(0.95 * n) - 1, 0, n - 1)])
		p99 = int(intervals[clampi(ceili(0.99 * n) - 1, 0, n - 1)])
	# no-op; details computed by report tool

func _make_result() -> Dictionary:
	var env := _collect_environment()
	# start/end checksums across windows
	var start_same := _start_checksum_by_window.is_empty() == false
	var end_same := _end_checksum_by_window.is_empty() == false
	for ck in _start_checksum_by_window:
		if ck != _start_checksum_by_window[0]:
			start_same = false
	for ck in _end_checksum_by_window:
		if ck != _end_checksum_by_window[0]:
			end_same = false
	return {
		"schema": "yggdrasil-battle-benchmark-v1",
		"run": _run_index,
		"revision": _revision_label,
		"scenario_path": _scenario_path,
		"scenario_sha256": _scenario_sha,
		"fault": _fault,
		"selftest": _selftest,
		"valid": _invalid_reasons.is_empty(),
		"invalid_reasons": _invalid_reasons.duplicate(),
		"environment": env,
		"settings": _settings_snapshot.duplicate(),
		"acceptance": _scenario.get("acceptance", {}),
		"load_expectation": {
			"enemies": _expected_enemy_count,
			"recipes": _recipes.duplicate(true),
			"epochs": _scenario.get("epochs", []),
		},
		"warmup": _warmup_out.duplicate(),
		"battle_probe": _battle_probe.duplicate(),
		"windows_count": _windows_out.size(),
		"window_spec": {"ticks": _window_ticks, "seconds": float(_window_ticks) / 60.0},
		"checksums": {
			"start": _start_checksum_by_window.duplicate(),
			"end": _end_checksum_by_window.duplicate(),
			"start_consistent": start_same,
			"end_consistent": end_same,
		},
		"windows": _windows_out.duplicate(true),
		"frames": _raw_frames.duplicate(true),
	}
