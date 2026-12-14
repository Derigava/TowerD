extends SceneTree
## Headless tests for M6 combat mechanics (Phase C, sprint §6).
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m6_combat_test.gd
##
## Covers:
##   1. Target priority modes (TARGET_PRIORITIES, set_target_priority, target_priority)
##   2. Dual enemy functions (fn2)
##   3. Portal re-entry after N cells (advance_with_portals_reenter, portal_reentry flag)
##   4. «Резонансный лазер» recipe
##   5. Economy invariants audit

const Sim := preload("res://scripts/sim.gd")
const Board := preload("res://scripts/m2/board_rules.gd")
const Chaos := preload("res://scripts/m2/chaos.gd")

var _pass: int = 0
var _fail: int = 0

func _init() -> void:
	_run()
	quit()


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func eq(a, b, msg: String) -> void:
	ok(a == b, "%s (got %s, want %s)" % [msg, str(a), str(b)])


func _run() -> void:
	test_priority_constants()
	test_priority_default_nearest()
	test_priority_modes()
	test_priority_tiebreaker()
	test_priority_api()
	test_priority_save_restore()
	test_priority_legacy_default()
	test_fn2_default_and_configure()
	test_fn2_merge_conserves()
	test_fn2_split_inherits()
	test_fn2_spawn_with_fn2()
	test_portal_reentry_after_n_cells()
	test_portal_reentry_max_teleports()
	test_portal_reentry_disabled_default()
	test_resonance_laser_members()
	test_resonance_laser_activation()
	test_resonance_laser_sell_deactivates()
	test_resonance_laser_effect()
	test_economy_no_double_reward_on_portal()
	test_economy_split_merge_conserve()
	test_economy_sell_refund()

	print("m6_combat_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


# ================================================================
# Task 1: Target priorities
# ================================================================
func test_priority_constants() -> void:
	var s := Sim.new()
	var prios: Array = s.get("TARGET_PRIORITIES")
	eq(prios.size(), 4, "four priority modes")
	for i in range(4):
		ok((prios[i] is Dictionary) and prios[i].has("id") and prios[i].has("name"),
			"priority entry %d is Dictionary with id+name" % i)


func test_priority_default_nearest() -> void:
	var s := Sim.new()
	s.material = 1000
	s.build(Vector2i(0, 2), "turret")
	s.phase = "active"
	var e1 := _enemy(1, 3.0, 20.0)
	var e2 := _enemy(2, 7.0, 20.0)
	var e3 := _enemy(3, 5.0, 20.0)
	s.enemies = [e1, e2, e3]
	s.active_waves = [_dummy_wave()]
	var targets = s._targets_in_range(s._center(Vector2i(0, 2)), 10.0, "single")
	eq(targets.size(), 1, "one target selected")
	eq(targets[0]["id"], 2, "default picks nearest to root (largest progress)")


func test_priority_modes() -> void:
	var s := Sim.new()
	s.material = 1000
	s.build(Vector2i(0, 2), "turret")

	# Mode 1: first entered (smallest id)
	s.set_target_priority(Vector2i(0, 2), 1)
	s.phase = "active"
	s.enemies = [_enemy(10, 3.0, 20.0), _enemy(5, 3.1, 20.0), _enemy(15, 2.9, 20.0)]
	s.active_waves = [_dummy_wave()]
	var targets = s._targets_in_range(s._center(Vector2i(0, 2)), 10.0, "single", 1)
	eq(targets[0]["id"], 5, "mode 1 picks smallest id (first spawned)")

	# Mode 2: min health
	s.set_target_priority(Vector2i(0, 2), 2)
	s.enemies = [_enemy(1, 3.0, 5.0), _enemy(2, 3.0, 20.0), _enemy(3, 3.0, 1.0)]
	targets = s._targets_in_range(s._center(Vector2i(0, 2)), 10.0, "single", 2)
	eq(targets[0]["id"], 3, "mode 2 picks min health")

	# Mode 3: max health
	s.set_target_priority(Vector2i(0, 2), 3)
	targets = s._targets_in_range(s._center(Vector2i(0, 2)), 10.0, "single", 3)
	eq(targets[0]["id"], 2, "mode 3 picks max health")


func test_priority_tiebreaker() -> void:
	var s := Sim.new()
	s.material = 1000
	s.build(Vector2i(0, 2), "turret")
	s.phase = "active"
	# All equal hp, different ids: tiebreaker picks smallest id.
	s.enemies = [_enemy(5, 3.0, 10.0), _enemy(2, 3.0, 10.0), _enemy(7, 3.0, 10.0)]
	s.active_waves = [_dummy_wave()]
	var targets = s._targets_in_range(s._center(Vector2i(0, 2)), 10.0, "single", 2)
	eq(targets[0]["id"], 2, "equal health tiebreaker picks smallest id")


func test_priority_api() -> void:
	var s := Sim.new()
	s.material = 1000
	s.build(Vector2i(0, 2), "turret")
	eq(s.target_priority(Vector2i(0, 2)), 0, "default priority is 0")
	ok(s.set_target_priority(Vector2i(0, 2), 1), "set valid priority returns true")
	eq(s.target_priority(Vector2i(0, 2)), 1, "priority changed to 1")
	ok(not s.set_target_priority(Vector2i(99, 99), 1), "invalid cell returns false")
	eq(s.last_error.length() > 0, true, "error set for invalid cell")
	ok(not s.set_target_priority(Vector2i(0, 2), 99), "invalid mode returns false")


func test_priority_save_restore() -> void:
	var s := Sim.new()
	s.material = 1000
	s.build(Vector2i(0, 2), "turret")
	s.build(Vector2i(2, 2), "laser")
	s.set_target_priority(Vector2i(0, 2), 3)
	s.set_target_priority(Vector2i(2, 2), 1)
	var cp := s.checkpoint()
	var s2 := Sim.new()
	ok(s2.restore(cp), "restore succeeds")
	eq(s2.target_priority(Vector2i(0, 2)), 3, "priority 3 survived round-trip")
	eq(s2.target_priority(Vector2i(2, 2)), 1, "priority 1 survived round-trip")


func test_priority_legacy_default() -> void:
	var s := Sim.new()
	s.material = 1000
	s.build(Vector2i(0, 2), "turret")
	var cp := s.checkpoint()
	for rec in cp["towers"]:
		rec.erase("priority")
	var s2 := Sim.new()
	ok(s2.restore(cp), "restore legacy save succeeds")
	eq(s2.target_priority(Vector2i(0, 2)), 0, "legacy save defaults priority to 0")


# ================================================================
# Task 2: Dual functions (fn2)
# ================================================================
func test_fn2_default_and_configure() -> void:
	var e := {"id": 1, "progress": 0.0, "hp": 10.0, "max_hp": 10.0, "kind": "normal"}
	Chaos.configure(e)
	ok(not e.has("fn2") or e.get("fn2", "") == "", "fn2 empty by default")
	var e2 := {"id": 2, "progress": 0.0, "hp": 10.0, "max_hp": 10.0, "kind": "merge", "fn2": "healer"}
	Chaos.configure(e2)
	eq(e2.get("fn2", ""), "healer", "fn2 set")
	ok(e2.has("_heal_t"), "healer timer initialised from fn2")


func test_fn2_merge_conserves() -> void:
	var counter := [100]
	var enemies: Array = []
	var a := _enemy2(1, 1.0, 10.0, 10.0, "merge", "healer")
	var b := _enemy2(2, 1.2, 15.0, 15.0, "merge", "agitator")
	enemies = [a, b]
	var pos := func(e: Dictionary) -> Vector2: return Vector2(float(e.get("progress", 0.0)), 0.0)
	Chaos.tick(enemies, 0.1, pos, _nextid(counter))
	eq(enemies.size(), 1, "two merges become one")
	ok(enemies[0].get("fn2", "") == "healer" or enemies[0].get("fn2", "") == "agitator",
		"one fn2 survives merge")


func test_fn2_split_inherits() -> void:
	var counter := [100]
	var enemies: Array = []
	var parent := _enemy2(1, 1.0, 30.0, 30.0, "split", "parasite")
	enemies = [parent]
	Chaos.settle_death(parent, enemies, _nextid(counter))
	ok(enemies.size() >= 1, "split creates children")
	if enemies.size() > 0:
		eq(String(enemies[0].get("fn2", "")), "parasite", "split child inherits fn2")


func test_fn2_spawn_with_fn2() -> void:
	var s := Sim.new()
	s.material = 1000
	s.phase = "active"
	var cfg := {"count": 2, "interval": 0.1, "hp": 20.0, "speed": 1.0, "healers": 0,
		"specials": {"merge": 1}, "reward": 3}
	var entry := {"wave": 1, "spawned": 0, "total": 2, "timer": 0.0, "cfg": cfg,
		"plan": ["normal", {"kind": "merge", "fn2": "healer"}]}
	s.active_waves = [entry]
	s.step(0.1)
	ok(s.enemies.size() >= 1, "enemy spawned")
	var spawned_fn2 := false
	for e in s.enemies:
		if String(e.get("fn2", "")) == "healer":
			spawned_fn2 = true
	ok(spawned_fn2, "a spawned enemy carries fn2=healer")


# ================================================================
# Task 3: Portal re-entry
# ================================================================
func test_portal_reentry_after_n_cells() -> void:
	# With the lifetime ban, an enemy teleports once. With re-entry enabled, it can
	# be teleported again only after TD_REENTRY_CELLS new cells.
	var s := Sim.new()
	s.material = 1000
	s.portal_reentry = true
	s.build(Vector2i(4, 2), "portal")
	s._portal_rev = -1
	s._ensure_portals()
	ok(s._portals.size() >= 1, "at least one portal built")
	var e := _enemy(1, 0.0, 200.0)
	s.enemies = [e]
	s.active_waves = [_dummy_wave()]
	s.phase = "active"
	for i in range(200):
		s.step(0.1)
	ok(int(e.get("td_count", 0)) >= 1, "enemy teleported at least once under re-entry")


func test_portal_reentry_max_teleports() -> void:
	var s := Sim.new()
	s.material = 1000
	s.portal_reentry = true
	s.build(Vector2i(4, 2), "portal")
	s._portal_rev = -1
	s._ensure_portals()
	var e := _enemy(1, 0.0, 200.0)
	s.enemies = [e]
	s.active_waves = [_dummy_wave()]
	s.phase = "active"
	for i in range(600):
		s.step(0.05)
	ok(int(e.get("td_count", 0)) <= Board.TD_MAX_TELEPORTS,
		"teleport count %d does not exceed max %d" % [int(e.get("td_count", 0)), Board.TD_MAX_TELEPORTS])


func test_portal_reentry_disabled_default() -> void:
	# Default: lifetime ban — a teleported enemy keeps walking past a second portal.
	var e := {"progress": 1.0, "portal_used": true}
	var r: float = Board.advance_with_portals(e, 5.0, [{"entry": 3, "exit": 0}])
	eq(r, 5.0, "lifetime ban: already-used portal ignored")


# ================================================================
# Task 4: «Резонансный лазер» recipe
# ================================================================
func _build_resonance(s: Sim) -> void:
	s.material = 1000
	# Members must be adjacency-connected AND the portal must sit beside a straight
	# middle route section (origin map: path row 3, portal beside cell 4 -> exit 1).
	s.build(Vector2i(4, 1), "laser")
	s.build(Vector2i(4, 2), "portal")
	s.build(Vector2i(5, 1), "electric")
	for c in [Vector2i(4, 1), Vector2i(4, 2), Vector2i(5, 1)]:
		s.upgrade(c)
		s.upgrade(c)


func test_resonance_laser_members() -> void:
	var s := Sim.new()
	_build_resonance(s)
	var cells: Array[Vector2i] = Board.recipe_resonance_laser_cells(s.towers, Vector2i(4, 1))
	eq(cells.size(), 3, "resonance recipe finds 3 members")
	if cells.size() == 3:
		ok(cells.has(Vector2i(4, 1)), "recipe includes laser leader")
		ok(cells.has(Vector2i(4, 2)), "recipe includes portal")
		ok(cells.has(Vector2i(5, 1)), "recipe includes electric")


func test_resonance_laser_activation() -> void:
	var s := Sim.new()
	_build_resonance(s)
	ok(s.toggle_recipe(Vector2i(4, 1)), "toggle activates resonance laser")
	ok(s.recipe_active(Vector2i(4, 1)), "leader is recipe_active")
	ok(s.recipe_active(Vector2i(4, 2)), "portal member is recipe_active")
	ok(s.recipe_active(Vector2i(5, 1)), "electric member is recipe_active")
	ok(not s.toggle_recipe(Vector2i(4, 1)), "toggle returns false when deactivating")
	ok(not s.recipe_active(Vector2i(4, 1)), "leader no longer active")


func test_resonance_laser_sell_deactivates() -> void:
	var s := Sim.new()
	_build_resonance(s)
	s.toggle_recipe(Vector2i(4, 1))
	s.sell(Vector2i(5, 1))
	ok(not s.recipe_active(Vector2i(4, 1)), "selling member deactivates recipe")


func test_resonance_laser_effect() -> void:
	var s := Sim.new()
	_build_resonance(s)
	ok(s.toggle_recipe(Vector2i(4, 1)), "recipe activated")
	var e := _enemy(1, 4.0, 200.0)
	e["td_count"] = 1  # already went through a loop
	s.enemies = [e]
	s.active_waves = [_dummy_wave()]
	s.phase = "active"
	for i in range(40):
		s.step(0.05)
	# No crash; the laser hit and either set or consumed the resonance mark.
	ok(e.has("res_mark") or e.has("charge"), "resonance effect ran without crash")


# ================================================================
# Task 5: Economy audit
# ================================================================
func test_economy_no_double_reward_on_portal() -> void:
	var s := Sim.new()
	s.material = 1000
	s.build(Vector2i(0, 4), "portal")
	s._portal_rev = -1
	s._ensure_portals()
	var e := _enemy(1, 0.0, 50.0)
	s.enemies = [e]
	s.active_waves = [_dummy_wave()]
	s.phase = "active"
	var mat_before := s.material
	for i in range(200):
		s.step(0.05)
		if s.enemies.is_empty() or s.phase == "loss":
			break
	var gain := s.material - mat_before
	ok(gain >= 0, "material did not decrease")
	ok(gain <= 10, "material gain from single enemy is bounded (got %d)" % gain)


func test_economy_split_merge_conserve() -> void:
	var counter := [100]
	var enemies: Array = []
	var parent := _enemy2(1, 1.0, 30.0, 30.0, "split", "")
	enemies = [parent]
	var reward_before := int(parent.get("reward", 3))
	var returned := Chaos.settle_death(parent, enemies, _nextid(counter))
	var children_reward := 0
	for c in enemies:
		children_reward += int(c.get("reward", 0))
	ok(returned + children_reward <= reward_before + 1, "split conserves total reward budget")


func test_economy_sell_refund() -> void:
	var s := Sim.new()
	s.material = 1000
	s.build(Vector2i(0, 2), "turret")
	var cost := int(s.TYPES["turret"]["cost"])
	var expected_refund := int(round(float(cost) * s.SELL_RATIO))
	eq(s.sell_value(Vector2i(0, 2)), expected_refund, "sell value is 70%% of cost")
	var mat_before := s.material
	s.sell(Vector2i(0, 2))
	eq(s.material - mat_before, expected_refund, "sell refund is correct")


# ================================================================
# Harness helpers
# ================================================================
func _enemy(id: int, prog: float, hp: float, kind: String = "normal") -> Dictionary:
	var e := {"id": id, "progress": prog, "hp": hp, "max_hp": hp, "kind": kind,
		"poison": 0.0, "slow": 0.0, "speed_mult": 1.0, "reward": 3,
		"portal_used": false, "speed_base": 1.2, "wave": 1}
	Chaos.configure(e)
	return e


func _enemy2(id: int, prog: float, hp: float, max_hp: float, kind: String, fn2: String) -> Dictionary:
	var e := {"id": id, "progress": prog, "hp": hp, "max_hp": max_hp, "kind": kind,
		"fn2": fn2, "poison": 0.0, "slow": 0.0, "speed_mult": 1.0, "reward": 3,
		"portal_used": false}
	Chaos.configure(e)
	return e


func _nextid(counter: Array) -> Callable:
	return func() -> int:
		counter[0] += 1
		return counter[0]


func _dummy_wave() -> Dictionary:
	return {"wave": 1, "spawned": 0, "total": 0, "timer": 0.0,
		"cfg": {"speed": 0.0, "interval": 1.0, "hp": 100.0, "healers": 0, "count": 0,
		"specials": {}, "reward": 3}, "plan": []}
