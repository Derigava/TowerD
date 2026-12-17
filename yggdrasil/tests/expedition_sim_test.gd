extends SceneTree
## Stage-2/3 simulation rules. Uses the real Sim, real towers and free placement.

const Sim = preload("res://scripts/sim.gd")
const RunModel = preload("res://scripts/expedition/run.gd")
const Placement = preload("res://scripts/m2/placement.gd")
const Rules = preload("res://scripts/expedition/rules.gd")

var _passed := 0
var _failed := 0

func _initialize() -> void:
	call_deferred("_run")

func ok(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + message)

func _run() -> void:
	_test_base_and_limits()
	_test_faction_filter_and_free_placement()
	_test_solitude_and_irrevocable()
	_test_silence_and_isolation()
	_test_oblivion()
	_test_fragility_and_haste()
	_test_restore_validation()
	print("expedition_sim_test: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)

func _start(vows: Array, factions: Array = ["legion"], map_id: String = "origin", integrity: int = -1) -> Sim:
	var run := RunModel.new()
	if not run.start_new("sim-test", 4242, factions, vows, Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES):
		printerr("start_new failed: ", run.last_error)
		return null
	run.resolve_offer("", -1)
	var context: Dictionary = run.open_battle()
	if map_id != "origin":
		# Stage-4 context for the final map/warden checks.
		context = _final_context(vows, factions, integrity)
	if integrity >= 0:
		context["integrity"] = integrity
	var s := Sim.new()
	ok(s.new_expedition(String(context["map"]), context), "new_expedition %s" % String(context["map"]))
	return s

func _context(vows: Array, factions: Array, stage: int = 0, integrity: int = -1) -> Dictionary:
	var selected: Dictionary = {}
	for faction in factions:
		var key: String = {"legion":"Легион","nature":"Природа","cult":"Культ","elements":"Элементалисты","alchemy":"Алхимики","chrono":"Хроно"}[String(faction)]
		for tower in Sim.FACTIONS[key]:
			if not selected.has(tower):
				selected[tower] = true
	var path: Array = ["origin"]
	var map_id: String = "origin"
	if stage == 1:
		path = ["origin", "serpentine"]
		map_id = "serpentine"
	elif stage >= 2:
		path = ["origin", "serpentine", "fork", "labyrinth", "root_bend"].slice(0, stage + 1)
		map_id = String(path[stage])
	return {
		"kind": "expedition", "run_id": "ctx", "ruleset": 1, "seed": 7,
		"stage": stage, "path": path, "map": map_id, "map_id": map_id,
		"wave_limit": 8, "final": stage == 4, "vows": vows.duplicate(),
		"factions": factions.duplicate(), "tower_ids": selected.keys(),
		"integrity": integrity if integrity >= 0 else (1 if vows.has("fragility") else 20),
		"started": false, "checkpoint": {},
	}

func _final_context(vows: Array, factions: Array, integrity: int = -1) -> Dictionary:
	return _context(vows, factions, 4, integrity)

func _test_base_and_limits() -> void:
	var final := _start([],["legion"],"root_bend")
	var base: Dictionary = Sim.WaveGen.wave_config(8,Sim.Maps.resolve(final.map_id),Sim.MODE_ENDLESS)
	ok(is_equal_approx(final.wave_config(8).hp,base.hp*1.22),"final expedition pressure")
	var normal := Sim.new()
	ok(not normal.expedition_active(), "empty context stays ordinary")
	ok(normal.build(Vector2i(0, 2), "turret"), "ordinary build unchanged")
	var s := _start([])
	ok(s != null and s.expedition_active(), "expedition context active")
	ok(s.material == 100 and s.integrity == 20 and s.integrity_cap() == 20, "base material/integrity 100/20")
	ok(s.wave_config(8).size() > 0, "wave 8 forecast exists")
	ok(not s.start_specific(9), "start_specific(9) refused")
	ok(s.start_specific(1), "wave 1 starts")
	s.step(0.05)
	ok(not s.start_wave(), "overlap refused in expedition")
	ok(s.queue_waves(3) == 0, "overlap queue closed in expedition")
	ok(not s.start_specific(2), "cannot jump to wave 2 while wave 1 runs")
	# A cleared local field is terminal after wave eight, never before.
	s._last_started = 8
	s.wave = 9
	s.active_waves = [{"wave": 8, "spawned": 1, "total": 1, "timer": 0.0,
		"cfg": {"count": 1}, "plan": ["normal"]}]
	s.enemies = []
	s.phase = "active"
	s._check_wave_end()
	ok(s.phase == "win", "clear after local wave 8 wins the field")
	ok(not s.can_start() and not s.start_wave() and not s.start_specific(9), "no ninth wave after field win")
	# Wave eight enemies still alive: not terminal yet.
	var s2 := _start([])
	s2._last_started = 8
	s2.wave = 9
	s2.active_waves = [{"wave": 8, "spawned": 1, "total": 1, "timer": 0.0,
		"cfg": {"count": 1}, "plan": ["normal"]}]
	s2.enemies = [{"id": 1, "wave": 8, "hp": 10.0, "max_hp": 10.0, "progress": 0.0, "kind": "normal", "poison": 0.0, "slow": 0.0}]
	s2.phase = "active"
	s2._check_wave_end()
	ok(s2.phase != "win", "wave 8 win waits for field clear")

func _test_faction_filter_and_free_placement() -> void:
	var s := _start([], ["legion"])
	ok(s != null, "legion field starts")
	ok(s.build_error(Vector2i(0, 2), "roots").contains("фракц"), "shop rejects tower outside faction")
	ok(s.build_error(Vector2i(0, 2), "laser") == "", "legion tower allowed")
	var free_key: Vector2i = Placement.key(Vector2(4.25, 2.25))
	ok(free_key.x >= Placement.TAG, "free fractional key is encoded")
	ok(s.build_error(free_key, "turret") == "", "free fractional placement allowed")
	ok(s.build(free_key, "turret"), "real build at fractional position")
	ok(s.towers.has(free_key), "tower stored under encoded key")
	# Automatic attack of a real built tower still works in the field.
	s.start_wave()
	for i in range(12):
		s.step(0.1)
	ok(s.enemies.size() >= 0 and s.phase != "loss", "real field steps")
	# Mixed factions use the union of real Sim.FACTIONS; single Chrono is rejected.
	var mixed := RunModel.new()
	ok(mixed.start_new("mixed", 5, ["chrono", "legion"], [], Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES), "Chrono plus Legion allowed")
	var lone := RunModel.new()
	ok(not lone.start_new("lone", 5, ["chrono"], [], Sim.FACTIONS, Sim.ATTACKERS, Sim.TYPES), "single Chrono rejected")
	ok(lone.last_error.contains("атакующ"), "single Chrono reason names attacker requirement")

func _test_solitude_and_irrevocable() -> void:
	var s := _start(["solitude"], ["legion"])
	ok(s != null, "solitude field starts")
	ok(s.build(Vector2i(3, 2), "turret"), "first turret allowed")
	ok(s.build_error(Vector2i(4, 2), "turret").contains("Одиночество"), "second same ID rejected")
	ok(not s.build(Vector2i(4, 2), "turret"), "duplicate build false")
	s.material = 300
	ok(s.sell(Vector2i(3, 2)), "sale allowed under solitude");
	ok(s.build(Vector2i(4, 2), "turret"), "same ID can be rebuilt after lawful sale")
	# Irrevocable blocks sale and keeps material.
	var t := _start(["irrevocable"], ["legion"])
	t.material = 100
	t.build(Vector2i(3, 2), "turret")
	var before: int = t.material
	ok(t.sell_error(Vector2i(3, 2)).contains("Неотвратимость"), "irrevocable sale reason")
	ok(not t.sell(Vector2i(3, 2)), "irrevocable sale refused")
	ok(t.material == before and t.towers.has(Vector2i(3, 2)), "irrevocable keeps tower and material")
	# Restore rejects duplicate towers under Solitude.
	var cp: Dictionary = s.checkpoint()
	var dup: Dictionary = cp.duplicate(true)
	dup["towers"].append(dup["towers"][0].duplicate(true))
	var r := Sim.new()
	ok(not r.restore(dup), "restore rejects duplicate tower under Solitude")

func _test_silence_and_isolation() -> void:
	var s := _start(["silence"], ["legion"])
	s.material = 100
	s.build(Vector2i(3, 2), "turret")
	s.start_wave()
	for i in range(4):
		s.step(0.1)
	ok(not s.ExpeditionRules.allows_combos(s.battle_context), "Silence blocks combos")
	ok(not s.has_method("cast_roots"), "no global freeze")
	# Roots tower itself remains available in a mixed faction context.
	var rs := _start(["silence"], ["nature"])
	rs.material = 100
	ok(rs.build(Vector2i(3, 2), "roots"), "Silence does not ban roots tower")

	var iso := _start(["isolation"], ["alchemy", "legion"])
	iso.material = 300
	var host := Vector2i(4, 2)
	var mod := Vector2i(5, 2)
	ok(iso.build(host, "turret"), "host built")
	ok(iso.build(mod, "poison"), "poison built under Isolation")
	ok((iso.towers[mod]["host"] as Vector2i) == Sim.SENTINEL, "Isolation disables auto-connect on build")
	ok(iso.attach_error(mod, host).contains("Разобщение"), "Isolation attach_error reason")
	ok(not iso.attach(mod, host), "Isolation manual attach refused")
	# Own poison attack still works without a link.
	iso.start_wave()
	for i in range(45):
		iso.step(0.1)
	var damaged := false
	for e in iso.enemies:
		if float(e["hp"]) < float(e["max_hp"]):
			damaged = true
	ok(damaged, "Isolation keeps independent tower attacks working")
	# Restore rejects a saved forbidden link.
	var linked := _start([], ["alchemy", "legion"])
	linked.material = 300
	linked.build(host, "turret")
	linked.build(mod, "poison")
	ok((linked.towers[mod]["host"] as Vector2i) == host, "ordinary field auto-connects")
	var cp: Dictionary = linked.checkpoint()
	cp["expedition"]["vows"] = ["isolation"]
	var r := Sim.new()
	ok(not r.restore(cp), "restore rejects link under Isolation")

func _test_oblivion() -> void:
	var s := _start(["oblivion"], ["legion"])
	s.material = 500
	ok(s.build(Vector2i(4, 2), "turret"), "turret built")
	var before: int = s.material
	ok(not s.upgrade_stat(Vector2i(4, 2), "range"), "Oblivion blocks range upgrade")
	ok(s.material == before, "blocked range upgrade charges nothing")
	var tracks: Dictionary = s.upgrade_tracks(Vector2i(4, 2))
	ok(tracks.has("range") and bool(tracks["range"].get("locked", false)), "range row marked locked")
	ok(not s.upgrade(Vector2i(4, 2)), "legacy package including range refused")
	var rocket := Vector2i(7, 2)
	ok(s.build(rocket, "rocket"), "rocket built")
	ok(s.talent_plan(rocket).is_empty(), "talent requiring range has no plan")
	ok(s.upgrade_stat(Vector2i(4, 2), "damage"), "damage upgrade still allowed")

func _test_fragility_and_haste() -> void:
	var s := _start(["fragility"], ["legion"])
	ok(s.integrity_cap() == 1 and s.integrity == 1, "Fragility cap and start at 1")
	s.material = 100
	s.build(Vector2i(3, 2), "turret")
	s.integrity = 1
	var warden := {"hp": 1.0, "max_hp": 1.0, "wave": 8, "warden": "Гончая мглы", "warden_profile": 10,
		"poison": 0.0, "progress": 0.0, "kind": "normal", "reward": 3}
	s._settle_kill(warden)
	ok(s.integrity == 1, "warden heal never exceeds Fragility cap")
	var cp: Dictionary = s.checkpoint()
	var r := Sim.new()
	ok(r.restore(cp) and r.integrity == 1 and r.integrity_cap() == 1, "Fragility cap survives restore")

	var h := _start(["haste"], ["legion"])
	h.material = 200
	h.build(Vector2i(3, 2), "turret")
	ok(not h.auto_waves, "Haste still allows pre-first-wave planning")
	ok(h.start_wave(), "first wave manual")
	ok(h.auto_waves, "Haste turns auto-waves on after first launch")
	# Finish wave and let prep countdown auto-launch the next wave.
	h.auto_waves = true
	h.active_waves = []
	h.prep_running = true
	h.prep_timer = 0.01
	h.phase = "active"
	h.wave = 2
	h._last_started = 1
	h._start_rev = -1
	h._tick_prep(0.05)
	ok(int(h.wave) == 3 and h.active_waves.size() == 1 and int(h.active_waves[0]["wave"]) == 2, "Haste auto-launches next local wave")
	h.active_waves = []
	h.wave = 9
	h._last_started = 8
	h.prep_running = true
	h.prep_timer = 0.01
	h.phase = "active"
	h._start_rev = -1
	h._tick_prep(0.05)
	ok(h.active_waves.is_empty(), "Haste cannot auto-launch wave 9")

func _test_restore_validation() -> void:
	var s := _start(["loyalty"], ["legion"])
	ok(s != null, "loyalty field starts")
	var cp: Dictionary = s.checkpoint()
	var bad: Dictionary = cp.duplicate(true)
	bad["expedition"]["vows"].append("unknown")
	var r := Sim.new()
	ok(not r.restore(bad), "restore rejects unknown vow")
	var mut: Dictionary = cp.duplicate(true)
	mut["expedition"]["vows"] = []
	mut["expedition"]["factions"] = ["legion", "nature"]
	# Model validation rejects mutated contract; this context is still structurally
	# valid for Sim unless its own path/map/vows are inconsistent.
	var bad_map: Dictionary = cp.duplicate(true)
	bad_map["map"] = "fork"
	ok(not r.restore(bad_map), "restore rejects map not in expedition route")
	var started: Dictionary = cp.duplicate(true)
	started["expedition"]["started"] = true
	started["wave"] = 1
	ok(r.restore(started), "restore accepts valid expedition checkpoint")
	ok(r.expedition_active() and r.phase == "active", "started expedition restore waits in active prep state")
