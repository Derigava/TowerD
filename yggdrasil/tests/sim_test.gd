extends SceneTree
## Headless tests for scripts/sim.gd (Yggdrasil first playable).
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/sim_test.gd

const Sim := preload("res://scripts/sim.gd")

var _pass: int = 0
var _fail: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _new() -> RefCounted:
	return Sim.new()

func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)

func eq(a, b, msg: String) -> void:
	ok(a == b, "%s (got %s, want %s)" % [msg, str(a), str(b)])

func approx(a: float, b: float, msg: String, eps := 1e-3) -> void:
	ok(absf(a - b) <= eps, "%s (got %s, want %s)" % [msg, str(a), str(b)])

func _run() -> void:
	test_initial_state()
	test_path_and_positions()
	test_build_validation()
	test_all_types()
	test_upgrade_and_sell()
	test_attach_rules()
	test_move_modifier_to_another_host()
	test_expander_range()
	test_slow_max()
	test_poison_independent_and_attack_mod()
	test_healer()
	test_area_range_combo()
	test_enemy_walk_and_leak()
	test_loss()
	test_revision_and_speed()
	test_stop_when_not_active()
	test_wave_transitions()
	test_cooldown_attack_and_shots()
	test_checkpoint_restore()
	test_restore_invalid()
	test_full_playthrough_win()

	print("sim_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- tests
func test_initial_state() -> void:
	var s = _new()
	eq(s.WIDTH, 15, "WIDTH")
	eq(s.HEIGHT, 7, "HEIGHT")
	eq(s.MAX_WAVES, 10, "MAX_WAVES")
	eq(s.material, s.START_MATERIAL, "start material")
	eq(s.integrity, s.MAX_INTEGRITY, "start integrity")
	eq(s.wave, 1, "start wave")
	eq(s.phase, "prep", "start phase")
	eq(s.paused, false, "start paused")
	eq(s.speed, 1, "start speed")
	eq(s.revision, 0, "start revision")
	eq(s.towers.size(), 0, "no towers")
	eq(s.enemies.size(), 0, "no enemies")
	for id in ["turret", "laser", "tentacles", "poison", "expander", "slow"]:
		ok(s.TYPES.has(id), "TYPES has " + id)
		ok((s.TYPES[id]["name"] as String).length() > 0, id + " has name")
		ok(int(s.TYPES[id]["cost"]) > 0, id + " has cost")

func test_path_and_positions() -> void:
	var s = _new()
	eq(s.path.size(), 15, "path length")
	var linear := true
	for i in range(1, s.path.size()):
		if s.path[i] != s.path[i - 1] + Vector2i(1, 0):
			linear = false
	ok(linear, "path is linear horizontal")
	ok(s.enemy_pos(0.0).is_equal_approx(Vector2(0.5, 3.5)), "pos at 0")
	ok(s.enemy_pos(1.0).is_equal_approx(Vector2(1.5, 3.5)), "pos at 1")
	ok(s.enemy_pos(0.5).is_equal_approx(Vector2(1.0, 3.5)), "pos at 0.5")
	ok(s.enemy_pos(100.0).is_equal_approx(Vector2(14.5, 3.5)), "pos clamped")

func test_build_validation() -> void:
	var s = _new()
	ok(not s.buildable(Vector2i(3, 3)), "path cell not buildable")
	ok(s.buildable(Vector2i(0, 2)), "off-path buildable")
	ok(not s.buildable(Vector2i(-1, 0)), "out of bounds not buildable")
	var rev: int = s.revision
	ok(not s.build(Vector2i(3, 3), "turret"), "build on path fails")
	ok(s.last_error.length() > 0, "build path sets error")
	ok(not s.build(Vector2i(0, 2), "nope"), "unknown type fails")
	ok(s.build(Vector2i(0, 2), "turret"), "build turret ok")
	ok(s.towers.has(Vector2i(0, 2)), "tower stored")
	eq(s.towers[Vector2i(0, 2)]["id"], "turret", "tower id")
	eq(s.towers[Vector2i(0, 2)]["level"], 1, "tower level")
	eq(s.towers[Vector2i(0, 2)]["host"], Vector2i(-1, -1), "tower host sentinel")
	eq(s.material, s.START_MATERIAL - 20, "material spent")
	ok(s.revision > rev, "build bumps revision")
	ok(not s.buildable(Vector2i(0, 2)), "occupied not buildable")
	ok(not s.build(Vector2i(0, 2), "turret"), "occupied build fails")
	s.material = 0
	ok(not s.build(Vector2i(1, 2), "turret"), "insufficient material fails")

func test_all_types() -> void:
	var s = _new()
	s.material = 1000
	var cells := {
		"turret": Vector2i(0, 0), "laser": Vector2i(1, 0), "tentacles": Vector2i(2, 0),
		"poison": Vector2i(3, 0), "expander": Vector2i(4, 0), "slow": Vector2i(5, 0),
	}
	for id in cells:
		ok(s.build(cells[id], id), "build " + id)
	eq(s.towers.size(), 6, "six towers built")

func test_upgrade_and_sell() -> void:
	var s = _new()
	s.material = 1000
	s.build(Vector2i(0, 2), "turret")
	var r1: float = s.tower_range(Vector2i(0, 2))
	var uc1: int = s.upgrade_cost(Vector2i(0, 2))
	ok(uc1 > 0, "level1->2 cost available")
	eq(s.upgrade_cost(Vector2i(9, 9)), -1, "no tower upgrade cost -1")
	var mat_before: int = s.material
	ok(s.upgrade(Vector2i(0, 2)), "upgrade to level 2")
	eq(s.towers[Vector2i(0, 2)]["level"], 2, "level now 2")
	eq(s.material, mat_before - uc1, "upgrade spent cost")
	ok(s.tower_range(Vector2i(0, 2)) > r1, "range grows with level")
	ok(s.upgrade(Vector2i(0, 2)), "upgrade to level 3")
	eq(s.upgrade_cost(Vector2i(0, 2)), -1, "max level cost -1")
	ok(not s.upgrade(Vector2i(0, 2)), "upgrade at max fails")
	var sv: int = s.sell_value(Vector2i(0, 2))
	ok(sv > 0, "sell value positive")
	var m2: int = s.material
	ok(s.sell(Vector2i(0, 2)), "sell ok")
	eq(s.material, m2 + sv, "sell refunds value")
	ok(not s.towers.has(Vector2i(0, 2)), "tower removed")
	ok(not s.sell(Vector2i(0, 2)), "sell empty cell fails")
	eq(s.sell_value(Vector2i(9, 9)), 0, "sell value no tower 0")

func test_attach_rules() -> void:
	var s = _new()
	s.material = 1000
	s.build(Vector2i(0, 2), "turret")     # host
	s.build(Vector2i(1, 2), "poison")     # adjacent modifier
	s.build(Vector2i(1, 1), "expander")   # adjacent modifier
	s.build(Vector2i(0, 1), "poison")     # adjacent modifier (third)
	s.build(Vector2i(5, 5), "poison")     # far modifier
	s.build(Vector2i(6, 5), "slow")       # non-attacking host
	# 1.1 auto-connect fills free slots on build; drop those links so the MANUAL
	# attach rules below are exercised on a clean board (the API is unchanged).
	for mod_cell in [Vector2i(1, 2), Vector2i(1, 1), Vector2i(0, 1)]:
		if (s.towers[mod_cell]["host"] as Vector2i) != Vector2i(-1, -1):
			s.detach(mod_cell)
	eq(s.attach_error(Vector2i(1, 2), Vector2i(0, 2)), "", "valid attach")
	eq(s.attach_error(Vector2i(5, 5), Vector2i(0, 2)), "Носитель слишком далеко", "far rejected")
	eq(s.attach_error(Vector2i(1, 2), Vector2i(6, 5)), "Носитель не поддерживает модификаторы", "non-hoster rejected")
	eq(s.attach_error(Vector2i(6, 5), Vector2i(0, 2)), "Этот тип атаки не поддерживает эффект", "non-modifier rejected")
	ok(s.attach(Vector2i(1, 2), Vector2i(0, 2)), "attach poison")
	ok(s.attach(Vector2i(1, 1), Vector2i(0, 2)), "attach expander")
	eq((s.towers[Vector2i(0, 2)]["mods"] as Array).size(), 2, "host has 2 mods")
	ok(s.attach(Vector2i(1, 2), Vector2i(0, 2)), "re-attach is no-op true")
	eq(s.attach_error(Vector2i(0, 1), Vector2i(0, 2)), "", "third neighbour is eligible")
	ok(s.attach(Vector2i(0, 1), Vector2i(0, 2)), "third attach succeeds")
	eq(s.towers[Vector2i(0,2)].mods.size(),3,"three connected towers")
	ok(s.detach(Vector2i(1, 1)), "detach ok")
	eq(s.towers[Vector2i(1, 1)]["host"], Vector2i(-1, -1), "detached host sentinel")
	eq((s.towers[Vector2i(0, 2)]["mods"] as Array).size(), 2, "other two links survive")
	ok(s.attach(Vector2i(0, 1), Vector2i(0, 2)), "same link stays idempotent")
	ok(not s.detach(Vector2i(1, 1)), "detach unattached fails")

func test_move_modifier_to_another_host() -> void:
	var s = _new()
	s.material = 1000
	var old_host := Vector2i(0, 2)
	var new_host := Vector2i(2, 2)
	var modifier := Vector2i(1, 2)
	s.build(old_host, "turret")
	s.build(new_host, "turret")
	# 1.1 auto-connect attaches the modifier on build (equidistant hosts tie-break
	# to the lower (y,x) host). Drop it so the explicit MOVE is the thing tested.
	s.build(modifier, "expander")
	if (s.towers[modifier]["host"] as Vector2i) != Vector2i(-1, -1):
		s.detach(modifier)
	var base: float = s.tower_range(old_host)
	ok(s.attach(modifier, old_host), "initial attachment")
	ok(s.attach(modifier, new_host), "attachment moves to new host")
	approx(s.tower_range(old_host), base, "old host loses modifier bonus")
	approx(s.tower_range(new_host), base + s.EXPANDER_BONUS, "new host gets modifier bonus")
	s.sell(old_host)
	eq(s.towers[modifier]["host"], new_host, "selling old host preserves new attachment")

func test_expander_range() -> void:
	var s = _new()
	s.material = 1000
	s.build(Vector2i(0, 2), "turret")
	var base: float = s.tower_range(Vector2i(0, 2))
	s.build(Vector2i(1, 2), "expander")
	s.attach(Vector2i(1, 2), Vector2i(0, 2))
	approx(s.tower_range(Vector2i(0, 2)), base + s.EXPANDER_BONUS, "expander adds range")
	s.upgrade(Vector2i(1, 2))
	approx(s.tower_range(Vector2i(0, 2)), base + s.EXPANDER_BONUS * 2.0, "expander level scales")

func test_slow_max() -> void:
	var s = _new()
	s.material = 1000
	s.build(Vector2i(0, 2), "slow")
	s.build(Vector2i(1, 2), "slow")
	s.start_wave()
	s.step(0.05)
	ok(not s.enemies.is_empty(), "enemy spawned")
	var e = s.enemies[0]
	# enemy at progress ~0 is inside both slow auras
	approx(float(e["slow"]), s.SLOW_STRENGTH, "two slows do not stack (max)")
	ok(float(e["slow"]) < s.SLOW_MAX + 1e-4, "slow respects max cap")

func test_poison_independent_and_attack_mod() -> void:
	# Independent: poison tower's own cloud damages + poisons without attachment.
	var s = _new()
	s.material = 1000
	s.build(Vector2i(0, 2), "poison")
	s.start_wave()
	for i in range(6):
		s.step(0.05)
	ok(s.enemies[0]["hp"] < s.enemies[0]["max_hp"], "poison self-attack damages")
	ok(float(s.enemies[0]["poison"]) > 0.0, "poison self-attack applies poison")

	# Attached: poison as modifier adds DoT to host turret; host attack stays active.
	var s2 = _new()
	s2.material = 1000
	s2.build(Vector2i(0, 2), "turret")
	s2.build(Vector2i(1, 2), "poison")
	ok(s2.attach(Vector2i(1, 2), Vector2i(0, 2)), "attach poison to turret")
	s2.start_wave()
	for i in range(6):
		s2.step(0.05)
	var e2 = s2.enemies[0]
	ok(e2["hp"] < e2["max_hp"], "turret shot damages")
	ok(float(e2["poison"]) > 0.0, "attached poison adds DoT to host attacks")
	# Bound check: poison can never exceed cap.
	for i in range(200):
		s2.step(0.02)
	for e in s2.enemies:
		ok(float(e["poison"]) <= s2.POISON_MAX + 1e-4, "poison bounded")

func test_healer() -> void:
	var s = _new()
	s.phase = "active"
	s._wave_cfg = {"speed": 0.0, "interval": 1.0, "hp": 30.0, "healers": 1, "count": 2}
	s._spawned = 2
	s._spawn_total = 2
	s.enemies = [
		{"id": 1, "progress": 2.0, "hp": 10.0, "max_hp": 30.0, "kind": "normal", "poison": 0.0, "slow": 0.0},
		{"id": 2, "progress": 2.5, "hp": 30.0, "max_hp": 30.0, "kind": "healer", "poison": 0.0, "slow": 0.0},
	]
	var before: float = s.enemies[0]["hp"]
	for i in range(100):
		s.step(0.05)
	ok(float(s.enemies[0]["hp"]) > before, "healer restores wounded ally")
	ok(float(s.enemies[0]["hp"]) <= float(s.enemies[0]["max_hp"]) + 1e-4, "heal respects max hp")

func test_area_range_combo() -> void:
	# T02-style: tentacles (area) + poison (modifier) + expander (range).
	var s = _new()
	s.material = 1000
	s.build(Vector2i(0, 2), "tentacles")
	s.build(Vector2i(0, 1), "poison")
	s.build(Vector2i(1, 2), "expander")
	# 1.1 auto-connect may already link both on build; drop them so the explicit
	# attach below (the behaviour under test) starts from a clean board.
	for mod_cell in [Vector2i(0, 1), Vector2i(1, 2)]:
		if (s.towers[mod_cell]["host"] as Vector2i) != Vector2i(-1, -1):
			s.detach(mod_cell)
	var base_range: float = s.tower_range(Vector2i(0, 2))
	ok(s.attach(Vector2i(0, 1), Vector2i(0, 2)), "attach poison to tentacles")
	ok(s.attach(Vector2i(1, 2), Vector2i(0, 2)), "attach expander to tentacles")
	ok(s.tower_range(Vector2i(0, 2)) > base_range, "expander grows tentacles radius")
	# Feed two enemies into range.
	s.phase = "active"
	s._wave_cfg = {"speed": 0.0, "interval": 1.0, "hp": 40.0, "healers": 0, "count": 2}
	s._spawned = 2
	s._spawn_total = 2
	s.enemies = [
		{"id": 1, "progress": 0.0, "hp": 40.0, "max_hp": 40.0, "kind": "normal", "poison": 0.0, "slow": 0.0},
		{"id": 2, "progress": 0.6, "hp": 40.0, "max_hp": 40.0, "kind": "normal", "poison": 0.0, "slow": 0.0},
	]
	s.step(0.05)
	ok(s.enemies[0]["hp"] < 40.0 and s.enemies[1]["hp"] < 40.0, "area attack hits both enemies")
	ok(float(s.enemies[0]["poison"]) > 0.0 and float(s.enemies[1]["poison"]) > 0.0, "each area hit applies poison")

func test_enemy_walk_and_leak() -> void:
	var s = _new()
	s.integrity = 5
	s.start_wave()
	s.step(0.5)
	var p0: float = s.enemies[0]["progress"]
	for i in range(4):
		s.step(0.5)
	ok(s.enemies[0]["progress"] > p0, "enemy advances")
	var guard := 0
	while s.integrity == 5 and guard < 400:
		s.step(0.5)
		guard += 1
	ok(s.integrity < 5, "enemy reaching root damages integrity")

func test_loss() -> void:
	var s = _new()
	s.integrity = s.LEAK_DAMAGE
	s.start_wave()
	var guard := 0
	while s.phase == "active" and guard < 400:
		s.step(0.5)
		guard += 1
	eq(s.phase, "loss", "game is lost when integrity hits zero")
	eq(s.integrity, 0, "integrity floored at zero")
	ok(s.checkpoint().is_empty(), "checkpoint empty on loss")

func test_revision_and_speed() -> void:
	var s = _new()
	var r: int = s.revision
	s.set_speed(2)
	eq(s.speed, 2, "speed set to 2")
	ok(s.revision > r, "speed toggles revision")
	var r2: int = s.revision
	s.set_speed(2)
	eq(s.revision, r2, "same speed no revision")
	s.paused = true
	ok(s.paused, "paused settable")
	s.paused = false

func test_stop_when_not_active() -> void:
	var s = _new()
	s.integrity = 3
	s.step(10.0)
	eq(s.phase, "prep", "step ignored during prep")
	eq(s.enemies.size(), 0, "no enemies during prep")

func test_wave_transitions() -> void:
	var s = _new()
	s.material = 100000
	fill_defense(s)
	var started: int = s.revision
	ok(s.start_wave(), "start wave 1")
	eq(s.phase, "active", "phase active")
	ok(s.revision > started, "start_wave bumps revision")
	# M6: a wave can be launched while the previous one is still running; only a
	# start in the SAME instant is refused (one gesture = one launch).
	s.revision += 1
	ok(s.start_wave(), "a second wave can be launched while the first runs")
	eq(s.active_waves.size(), 2, "two waves are in flight at once")
	ok(not s.start_wave(), "a start in the same instant is refused")
	var guard := 0
	while s.active_waves.size() > 0 and guard < 60000:
		s.step(0.05)
		guard += 1
	eq(s.active_waves.size(), 0, "both waves finished")
	ok(s.prep_running and s.prep_timer > 0.0, "preparation countdown runs after the waves end")
	eq(s.wave, 3, "two waves were launched and the counter points at the third")

func test_cooldown_attack_and_shots() -> void:
	var s = _new()
	s.material = 1000
	s.build(Vector2i(0, 2), "turret")
	s.start_wave()
	s.step(0.05)
	ok(not s.shots.is_empty(), "shots emitted")
	var sh: Dictionary = s.shots[0]
	for key in ["from", "to", "kind", "ttl"]:
		ok(sh.has(key), "shot has " + key)
	ok(sh["kind"] == "turret", "shot kind")

func test_checkpoint_restore() -> void:
	var s = _new()
	s.material = 1000
	s.build(Vector2i(0, 2), "turret")
	s.build(Vector2i(1, 2), "poison")
	s.attach(Vector2i(1, 2), Vector2i(0, 2))
	s.upgrade(Vector2i(0, 2))
	var data: Dictionary = s.checkpoint()
	ok(not data.is_empty(), "prep checkpoint non-empty")
	# JSON round-trip safety.
	var roundtrip = JSON.parse_string(JSON.stringify(data))
	var s2 = _new()
	ok(s2.restore(roundtrip), "restore valid checkpoint")
	eq(s2.material, s.material, "restored material")
	eq(s2.wave, s.wave, "restored wave")
	eq(s2.integrity, s.integrity, "restored integrity")
	eq(s2.towers.size(), s.towers.size(), "restored towers count")
	eq(s2.towers[Vector2i(0, 2)]["level"], 2, "restored level")
	eq(s2.sell_value(Vector2i(0, 2)), s.sell_value(Vector2i(0, 2)), "restored upgrade refund")
	eq(s2.towers[Vector2i(1, 2)]["host"], Vector2i(0, 2), "restored host link")
	# active phase -> baseline (prep) checkpoint
	s.start_wave()
	for i in range(4):
		s.step(0.1)
	var active_ck: Dictionary = s.checkpoint()
	ok(not active_ck.is_empty(), "mid-wave checkpoint returns baseline")
	eq(int(active_ck["wave"]), 1, "baseline wave")
	var s3 = _new()
	ok(s3.restore(active_ck), "restore baseline")
	eq(s3.phase, "prep", "baseline restores to prep")

func test_restore_invalid() -> void:
	var s = _new()
	s.material = 1000
	s.build(Vector2i(0, 2), "turret")
	var towers_before: int = s.towers.size()
	ok(not s.restore({}), "empty restore fails")
	ok(not s.restore({"wave": 1, "material": 0}), "missing keys fail")
	# M6: waves are endless, so wave 99 is a valid save; only nonsense is refused.
	ok(s.restore({"wave": 99, "material": 0, "integrity": 1, "towers": []}), "wave 99 restores (endless)")
	s = _new()
	s.material = 1000
	s.build(Vector2i(0, 2), "turret")
	ok(not s.restore({"wave": 0, "material": 0, "integrity": 1, "towers": []}), "wave 0 fails")
	ok(not s.restore({"wave": s.WAVE_HARD_LIMIT + 1, "material": 0, "integrity": 1, "towers": []}), "wave beyond the ceiling fails")
	ok(not s.restore({"wave": 1, "material": 0, "integrity": 1,
		"towers": [{"x": 0, "y": 2, "id": "not_a_tower"}]}), "bad tower id fails")
	ok(not s.restore({"wave": 1, "material": 0, "integrity": 1,
		"towers": [{"x": 3, "y": 3, "id": "turret"}]}), "tower on path fails")
	eq(s.towers.size(), towers_before, "failed restore leaves state unchanged")

func test_full_playthrough_win() -> void:
	var s = _new()
	var host := Vector2i(4, 2)
	var poison := Vector2i(5, 2)
	var expander := Vector2i(4, 1)
	ok(s.build(host, "tentacles"), "starting budget buys tentacles")
	ok(s.build(poison, "poison"), "starting budget buys poison")
	ok(s.build(expander, "expander"), "starting budget buys expander")
	ok(s.build(Vector2i(9, 2), "turret"), "starting budget buys a backstop turret")
	ok(s.attach(poison, host) and s.attach(expander, host), "both modifiers attach to tentacles")
	var plan := [Vector2i(7, 2), Vector2i(11, 2), Vector2i(6, 4), Vector2i(9, 4),
		Vector2i(4, 4), Vector2i(12, 4), Vector2i(7, 4), Vector2i(11, 4)]
	var bought := 0
	for wave_num in range(1, 6):
		while bought < plan.size() and s.build(plan[bought], "turret"):
			bought += 1
		if not s.start_wave():
			break
		for tick in range(2400):
			if s.active_waves.is_empty():
				break
			s.step(1.0 / 60.0)
		if wave_num == 1:
			ok(s.material > 0, "first wave funds expansion")
	eq(s.wave, 6, "advanced past the original five waves")
	eq(s.active_waves.size(), 0, "wave five is over")
	ok(s.phase == "active" and s.prep_running, "the run stays endless: prep for the next wave")
	eq(s.integrity, s.MAX_INTEGRITY, "no leaks with reference layout")

func fill_defense(s) -> void:
	for y in [1, 2, 4, 5]:
		for x in range(s.WIDTH):
			s.build(Vector2i(x, y), "turret")
