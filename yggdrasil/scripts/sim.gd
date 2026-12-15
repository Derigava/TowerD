extends "res://scripts/sim/sim_base.gd"

# --- modular modules ---
const MirrorSupply := preload("res://scripts/sim/mirror_supply.gd")
const Waves := preload("res://scripts/sim/waves.gd")
const TowerBuild := preload("res://scripts/sim/tower_build.gd")
const Linking := preload("res://scripts/sim/linking.gd")
const Routes := preload("res://scripts/sim/routes.gd")
const CombatFlow := preload("res://scripts/sim/combat_flow.gd")
const Persistence := preload("res://scripts/sim/persistence.gd")

const SHOT_TTL: float = 0.09


func fusion_risk() -> int:
	if not adaptive() or not can_start():
		return 0
	for e in enemies:
		if e.progress<=Chaos.MERGE_DIST and Confluence.eligible(e):
			return int(e.get("merge_count",1))+1
	return 0

func adaptive() -> bool:
	return mode==MODE_ENDLESS and battle_context.is_empty()

func _init() -> void:
	reset()


# ---------------------------------------------------------------- lifecycle
func reset() -> void:
	_reset_to(Maps.DEFAULT_ID)

func _reset_to(id: String) -> void:
	map_id = id if Maps.has(id) else Maps.DEFAULT_ID
	_map_tuning = Maps.tuning(map_id)
	_explicit_path = []
	_extra_route_cells = {}
	_routes = {}
	material = START_MATERIAL
	integrity = MAX_INTEGRITY
	wave = 1
	phase = "prep"
	paused = false
	speed = 1
	revision = 0
	last_error = ""
	memory = Memory.new()
	mode = MODE_ENDLESS
	best_wave = 0
	battle_context = {}
	mirror_enabled = false
	mirror_axis_a = Vector2.ZERO
	mirror_axis_b = Vector2.ZERO
	mirror_axis_set = false
	_next_tower_uid = 1
	_paid_spawns = {}
	_second_trees = []
	_second_tree_seq = 0
	_coin_sources = {}
	if history != null:
		history.clear()
		history = null
	towers = {}
	enemies = []
	shots = []
	active_waves = []
	prep_timer = 0.0
	prep_running = false
	auto_waves = false
	_queue = []
	_last_started = -1
	_start_rev = -1
	_invest = {}
	_no_auto = {}
	_next_id = 1
	path.clear()
	if _explicit_path.is_empty():
		for c in _primary_route(map_id):
			path.append(c)
	else:
		for c in _explicit_path:
			path.append(c)
	_refresh_extra_routes()
	_clear_wave_state()
	_baseline = {}
	_reset_portals()
	_recipe_active = {}
	_recipe_locks = {}
	_ep_cache = {}
	_fx.reset()


## Start a run on `id` (the map screen calls this). Any current progress is
## discarded; an unknown id falls back to the default map. `game_mode` selects
## MODE_ENDLESS or MODE_CAMPAIGN (sprint §2.2); an unknown mode keeps endless.
func new_game(id: String = Maps.DEFAULT_ID, game_mode: String = MODE_ENDLESS) -> bool:
	_explicit_path = []
	_reset_to(id)
	mode = game_mode if (game_mode == MODE_ENDLESS or game_mode == MODE_CAMPAIGN) else MODE_ENDLESS
	revision += 1
	return true


## Start one expedition field. The context is produced and validated by the
## isolated run model; normal new_game() never accepts or invents this contract.
func new_expedition(id: String, context: Dictionary) -> bool:
	if not ExpeditionRules.validate_battle_context(context) or not Maps.has(id):
		last_error = "Некорректный контекст экспедиции"
		return false
	if String(context.get("map", "")) != id:
		last_error = "Карта не совпадает с маршрутом экспедиции"
		return false
	_explicit_path = []
	_reset_to(id)
	battle_context = context.duplicate(true)
	mirror_enabled = bool(battle_context.get("mirror", false))
	_apply_axis_dict(battle_context.get("axis"))
	mode = MODE_ENDLESS
	material = ExpeditionRules.start_material(battle_context)
	integrity = clampi(int(battle_context.get("integrity", ExpeditionRules.integrity_cap(battle_context))), 0, ExpeditionRules.integrity_cap(battle_context))
	auto_waves = false # The FIRST wave is always planned manually, including Haste.
	revision += 1
	return true


## Node-graph route (M6, for tests / scripted scenarios): a path of cells given
## explicitly. `id` only decides the wave tuning (a fork fork-splits by kind when
## its catalog entry is a fork). The route must be connected and in bounds.
func new_game_path(cells: Array, id: String = "") -> bool:
	var clean: Array = []
	for c in cells:
		if c is Vector2i and _in_bounds(c):
			clean.append(c)
	if clean.size() < 2:
		last_error = "Некорректный маршрут"
		return false
	for i in range(1, clean.size()):
		var a: Vector2i = clean[i - 1]
		var b: Vector2i = clean[i]
		if a == b or absi(a.x - b.x) + absi(a.y - b.y) != 1:
			last_error = "Маршрут разорван"
			return false
	_explicit_path = clean
	_reset_to(id if Maps.has(id) else map_id)
	revision += 1
	return true


## The first (primary) route of a map: the shared entrance plus, on a fork map,
## the first arm — so `path[0]` and `path[last]` stay one entrance/one exit.
func _primary_route(id: String) -> Array:
	return Maps.route_for(Maps.resolve(id), 0)

func map_name() -> String:
	return String(Maps.resolve(map_id).get("name", map_id))

func can_cast_roots() -> bool:
	return ExpeditionRules.allows_roots(battle_context) and phase == "active" and not paused and not roots_spent and not enemies.is_empty()

func cast_roots() -> bool:
	if not can_cast_roots():
		return false
	roots_left = ROOT_DURATION
	roots_spent = true
	return true

# --- delegation wrappers ---
func _apply_axis_dict(value: Variant) -> void: return MirrorSupply._apply_axis_dict(self, value)
func mirror_axis_data() -> Variant: return MirrorSupply.mirror_axis_data(self)
func mirror_axis_segment() -> Array: return MirrorSupply.mirror_axis_segment(self)
func set_mirror_axis(a: Vector2, b: Vector2) -> bool: return MirrorSupply.set_mirror_axis(self, a, b)
func clear_mirror_axis() -> bool: return MirrorSupply.clear_mirror_axis(self)
func mirror_axis_reflect(point: Vector2) -> Vector2: return MirrorSupply.mirror_axis_reflect(self, point)
func projection_for(cell: Vector2i) -> Vector2i: return MirrorSupply.projection_for(self, cell)
func mirror_projections() -> Dictionary: return MirrorSupply.mirror_projections(self)
func _link_adjacent(a: Vector2i, b: Vector2i) -> bool: return MirrorSupply._link_adjacent(self, a, b)
func expedition_active() -> bool: return MirrorSupply.expedition_active(self)
func integrity_cap() -> int: return MirrorSupply.integrity_cap(self)
func tower_allowed(id: String) -> bool: return MirrorSupply.tower_allowed(self, id)
func attach_allowed() -> bool: return MirrorSupply.attach_allowed(self)
func sell_allowed() -> bool: return MirrorSupply.sell_allowed(self)
func roots_allowed() -> bool: return MirrorSupply.roots_allowed(self)
func _clear_wave_state() -> void: return Waves._clear_wave_state(self)
func _reset_portals() -> void: return Waves._reset_portals(self)
func wave_config(n: int) -> Dictionary: return Waves.wave_config(self, n)
func wave_cfg(n: int = -1) -> Dictionary: return Waves.wave_cfg(self, n)
func next_wave() -> int: return Waves.next_wave(self)
func queued_count() -> int: return Waves.queued_count(self)
func has_prep() -> bool: return Waves.has_prep(self)
func can_start() -> bool: return Waves.can_start(self)
func max_active_waves() -> int: return Waves.max_active_waves(self)
func waves_in_flight() -> bool: return Waves.waves_in_flight(self)
func active_count() -> int: return Waves.active_count(self)
func active_wave_numbers() -> Array: return Waves.active_wave_numbers(self)
func start_label() -> Dictionary: return Waves.start_label(self)
func start_wave() -> bool: return Waves.start_wave(self)
func early_start_bonus() -> int: return Waves.early_start_bonus(self)
func queue_waves(n: int) -> int: return Waves.queue_waves(self, n)
func _launchable(n: int) -> bool: return Waves._launchable(self, n)
func start_specific(n: int) -> bool: return Waves.start_specific(self, n)
func _after_start() -> void: return Waves._after_start(self)
func _prep_time() -> float: return Waves._prep_time(self)
func _launch_wave(n: int, _auto: bool) -> bool: return Waves._launch_wave(self, n, _auto)
func auto_start() -> bool: return Waves.auto_start(self)
func _build_spawn_plan(cfg: Dictionary) -> Array: return Waves._build_spawn_plan(self, cfg)
func _road_geometry(primary: Array, layout: Dictionary) -> Array[PackedVector2Array]: return TowerBuild._road_geometry(self, primary, layout)
func buildable(cell: Vector2i) -> bool: return TowerBuild.buildable(self, cell)
func build_error(cell: Vector2i, id: String) -> String: return TowerBuild.build_error(self, cell, id)
func build(cell: Vector2i, id: String) -> bool: return TowerBuild.build(self, cell, id)
func _fresh_tower_uid() -> int: return TowerBuild._fresh_tower_uid(self)
func _make_tower(id: String, level: int) -> Dictionary: return TowerBuild._make_tower(self, id, level)
func _track_ids(id: String) -> Array: return TowerBuild._track_ids(self, id)
func upgrade_cost(cell: Vector2i) -> int: return TowerBuild.upgrade_cost(self, cell)
func upgrade(cell: Vector2i) -> bool: return TowerBuild.upgrade(self, cell)
func upgrade_tracks(cell: Vector2i) -> Dictionary: return TowerBuild.upgrade_tracks(self, cell)
func _preview_row(row: Dictionary, cell: Vector2i, id: String, stat: String, lvl: int, max_level: int) -> void: return TowerBuild._preview_row(self, row, cell, id, stat, lvl, max_level)
func _stat_value(cell: Vector2i, id: String, stat: String, level: int) -> Dictionary: return TowerBuild._stat_value(self, cell, id, stat, level)
func _damage_row_value(id: String, level: int) -> Dictionary: return TowerBuild._damage_row_value(self, id, level)
func upgrade_stat(cell: Vector2i, stat: String) -> bool: return TowerBuild.upgrade_stat(self, cell, stat)
func talent_plan(c: Vector2i) -> Dictionary: return TowerBuild.talent_plan(self, c)
func learn_talent(c: Vector2i) -> bool: return TowerBuild.learn_talent(self, c)
func special_ready(cell: Vector2i) -> bool: return TowerBuild.special_ready(self, cell)
func _tower_damage(cell: Vector2i) -> float: return TowerBuild._tower_damage(self, cell)
func _tower_cooldown(cell: Vector2i) -> float: return TowerBuild._tower_cooldown(self, cell)
func _attack_profile(id: String) -> Dictionary: return TowerBuild._attack_profile(self, id)
func _damage_at(id: String, level: int) -> float: return TowerBuild._damage_at(self, id, level)
func _interval_at(id: String, level: int) -> float: return TowerBuild._interval_at(self, id, level)
func _interval_for(cell: Vector2i, id: String, level: int) -> float: return TowerBuild._interval_for(self, cell, id, level)
func _tower_interval(cell: Vector2i) -> float: return TowerBuild._tower_interval(self, cell)
func _track_level(cell: Vector2i, stat: String) -> int: return TowerBuild._track_level(self, cell, stat)
func _set_track(cell: Vector2i, stat: String, value: int) -> void: return TowerBuild._set_track(self, cell, stat, value)
func _recompute_tracks(cell: Vector2i) -> void: return TowerBuild._recompute_tracks(self, cell)
func _stat_cost(id: String, stat: String, lvl: int) -> int: return TowerBuild._stat_cost(self, id, stat, lvl)
func _invest_for(rec: Dictionary) -> int: return TowerBuild._invest_for(self, rec)
func sell_value(cell: Vector2i) -> int: return TowerBuild.sell_value(self, cell)
func sell_error(cell: Vector2i) -> String: return TowerBuild.sell_error(self, cell)
func sell(cell: Vector2i) -> bool: return TowerBuild.sell(self, cell)
func attach_error(mod_cell: Vector2i, host_cell: Vector2i) -> String: return Linking.attach_error(self, mod_cell, host_cell)
func attach(mod_cell: Vector2i, host_cell: Vector2i) -> bool: return Linking.attach(self, mod_cell, host_cell)
func detach(mod_cell: Vector2i) -> bool: return Linking.detach(self, mod_cell)
func _auto_connect(cell: Vector2i) -> int: return Linking._auto_connect(self, cell)
func _nearest_auto_host(mod_cell: Vector2i) -> Vector2i: return Linking._nearest_auto_host(self, mod_cell)
func _is_better_candidate(_unused: Vector2i, best: Vector2i, cand: Vector2i, origin: Vector2i) -> bool: return Linking._is_better_candidate(self, _unused, best, cand, origin)
func tower_range(cell: Vector2i) -> float: return TowerBuild.tower_range(self, cell)
func _range_at(id: String, level: int) -> float: return TowerBuild._range_at(self, id, level)
func _expander_bonus(cell: Vector2i) -> float: return TowerBuild._expander_bonus(self, cell)
func enemy_pos(progress: float) -> Vector2: return Routes.enemy_pos(self, progress)
func enemy_position(e: Dictionary) -> Vector2: return Routes.enemy_position(self, e)
func _e_pos(e: Dictionary) -> Vector2: return Routes._e_pos(self, e)
func _pos_on_route(route: Array, progress: float) -> Vector2: return Routes._pos_on_route(self, route, progress)
func route_of(e: Dictionary) -> Array: return Routes.route_of(self, e)
func route_cells() -> Dictionary: return Routes.route_cells(self)
func _refresh_extra_routes() -> void: return Routes._refresh_extra_routes(self)
func wave_preview() -> String: return Waves.wave_preview(self)
func set_speed(value: int) -> void: return Waves.set_speed(self, value)
func portal_distance() -> int: return Linking.portal_distance(self)
func _gate_view(gate: Dictionary, gates: Array) -> Dictionary: return Linking._gate_view(self, gate, gates)
func portal_preview(cell: Vector2i) -> Dictionary: return Linking.portal_preview(self, cell)
func portal_endpoints(cell: Vector2i) -> Dictionary: return Linking.portal_endpoints(self, cell)
func recipe_cells(leader: Vector2i) -> Array[Vector2i]: return Linking.recipe_cells(self, leader)
func recipe_active(cell: Vector2i) -> bool: return Linking.recipe_active(self, cell)
func toggle_recipe(leader: Vector2i) -> bool: return Linking.toggle_recipe(self, leader)
func _locked_members(leader: Vector2i) -> Array: return Linking._locked_members(self, leader)
func target_priority(cell: Vector2i) -> int: return Linking.target_priority(self, cell)
func set_target_priority(cell: Vector2i, mode: int) -> bool: return Linking.set_target_priority(self, cell, mode)
func supply_route_point(world: Vector2, tolerance: float = 0.9) -> Dictionary: return MirrorSupply.supply_route_point(self, world, tolerance)
func second_tree_preview(point: Dictionary) -> Dictionary: return MirrorSupply.second_tree_preview(self, point)
func second_tree_error(point: Dictionary) -> String: return MirrorSupply.second_tree_error(self, point)
func plant_second_tree(point: Dictionary) -> bool: return MirrorSupply.plant_second_tree(self, point)
func giant_ashes_sources() -> Array: return MirrorSupply.giant_ashes_sources(self)
func giant_ashes_error(wave_no: int) -> String: return MirrorSupply.giant_ashes_error(self, wave_no)
func use_giant_ashes(wave_no: int) -> bool: return MirrorSupply.use_giant_ashes(self, wave_no)
func last_argument_error(cell: Vector2i, target: Dictionary) -> String: return MirrorSupply.last_argument_error(self, cell, target)
func last_argument_preview(cell: Vector2i, target: Dictionary) -> Dictionary: return MirrorSupply.last_argument_preview(self, cell, target)
func use_last_argument(cell: Vector2i, target: Dictionary) -> bool: return MirrorSupply.use_last_argument(self, cell, target)
func twin_coin_candidates() -> Array: return MirrorSupply.twin_coin_candidates(self)
func twin_coin_source(item_uid: String) -> Vector2i: return MirrorSupply.twin_coin_source(self, item_uid)
func twin_coin_error(source: Vector2i, positions: Array) -> String: return MirrorSupply.twin_coin_error(self, source, positions)
func use_twin_coin(item_uid: String, source: Vector2i, positions: Array) -> bool: return MirrorSupply.use_twin_coin(self, item_uid, source, positions)
func checkpoint() -> Dictionary: return Persistence.checkpoint(self)
func restore(data: Dictionary) -> bool: return Persistence.restore(self, data)
func _recipe_valid_for(leader: Vector2i, members: Array) -> bool: return Linking._recipe_valid_for(self, leader, members)
func enable_battle_history() -> void: return Persistence.enable_battle_history(self)
func disable_battle_history() -> void: return Persistence.disable_battle_history(self)
func time_tear_info() -> Dictionary: return Persistence.time_tear_info(self)
func use_time_tear() -> bool: return Persistence.use_time_tear(self)
func battle_snapshot() -> Dictionary: return Persistence.battle_snapshot(self)
func restore_battle_snapshot(snapshot: Dictionary) -> bool: return Persistence.restore_battle_snapshot(self, snapshot)
func _clone_data(value: Variant) -> Variant: return Persistence._clone_data(self, value)
func step(dt: float) -> void: return CombatFlow.step(self, dt)
func _tick_prep(dt: float) -> void: return Waves._tick_prep(self, dt)
func _update_spawns(dt: float) -> void: return Waves._update_spawns(self, dt)
func _spawn_enemy(entry: Dictionary, index: int, cfg: Dictionary) -> void: return Waves._spawn_enemy(self, entry, index, cfg)
func _register_child_route(parent: Dictionary, child: Dictionary) -> void: return Waves._register_child_route(self, parent, child)
func _fresh_id() -> int: return Waves._fresh_id(self)
func _update_slow() -> void: return CombatFlow._update_slow(self)
func _drop_second_tree_hold(enemy_id: int) -> void: return CombatFlow._drop_second_tree_hold(self, enemy_id)
func _update_enemies(dt: float) -> void: return CombatFlow._update_enemies(self, dt)
func _route_len(e: Dictionary) -> int: return CombatFlow._route_len(self, e)
func _release_route(e: Dictionary) -> void: return CombatFlow._release_route(self, e)
func _settle_kill(e: Dictionary) -> void: return CombatFlow._settle_kill(self, e)
func try_combo(cell: Vector2i, e: Dictionary) -> bool: return CombatFlow.try_combo(self, cell, e)
func _fire_group(cell: Vector2i,e: Dictionary) -> bool: return CombatFlow._fire_group(self, cell, e)
func _update_towers(dt: float) -> void: return CombatFlow._update_towers(self, dt)
func _beam_power(cell: Vector2i,dmg: float,heat: float) -> float: return CombatFlow._beam_power(self, cell, dmg, heat)
func _targets_in_range(origin: Vector2, radius: float, kind: String, priority: int = TARGET_PRIORITY_NEAREST) -> Array: return CombatFlow._targets_in_range(self, origin, radius, kind, priority)
func _priority_better(a: Dictionary, b: Dictionary, priority: int) -> bool: return CombatFlow._priority_better(self, a, b, priority)
func _update_shots(dt: float) -> void: return CombatFlow._update_shots(self, dt)
func _emit_shot(from: Vector2, to: Vector2, kind: String, radius: float = 0.0) -> void: return CombatFlow._emit_shot(self, from, to, kind, radius)
func _check_wave_end() -> void: return Waves._check_wave_end(self)
func _damage(e: Dictionary, amount: float) -> void: return CombatFlow._damage(self, e, amount)
func _apply_poison(e: Dictionary) -> void: return CombatFlow._apply_poison(self, e)
func _has_mod(cell: Vector2i, id: String) -> bool: return CombatFlow._has_mod(self, cell, id)
func _ensure_portals() -> void: return CombatFlow._ensure_portals(self)
func _portal_routes(primary: Array, layout: Dictionary) -> Array: return CombatFlow._portal_routes(self, primary, layout)
func _rebuild_portals() -> void: return CombatFlow._rebuild_portals(self)
func _portal_candidate_for(cell: Vector2i) -> Dictionary: return CombatFlow._portal_candidate_for(self, cell)
func _snapshot() -> Dictionary: return Persistence._snapshot(self)
func _sorted_cells() -> Array: return Routes._sorted_cells(self)
func _sorted_keys(d: Dictionary) -> Array: return Routes._sorted_keys(self, d)
func _center(cell: Vector2i) -> Vector2: return Routes._center(self, cell)
func _adjacent(a: Vector2i, b: Vector2i) -> bool: return Routes._adjacent(self, a, b)
func _in_bounds(cell: Vector2i) -> bool: return Routes._in_bounds(self, cell)
func _is_num(v: Variant) -> bool: return Routes._is_num(self, v)
func _cell_valid(cell: Vector2i) -> bool: return Routes._cell_valid(self, cell)
func _dmg_mult(level: int) -> float: return TowerBuild._dmg_mult(self, level)
func _range_mult(level: int) -> float: return TowerBuild._range_mult(self, level)
func _cd_mult(level: int) -> float: return TowerBuild._cd_mult(self, level)
func _slow_mult(level: int) -> float: return TowerBuild._slow_mult(self, level)
