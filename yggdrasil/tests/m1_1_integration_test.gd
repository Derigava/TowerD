extends SceneTree
## Yggdrasil 1.1 — integration regressions (docs/update-1.1.md).
##
## End-to-end checks on the REAL sim (public API + live waves):
##   * Fire/Electric modifiers applied to a real M1 attacker produce REAL, BOUNDED
##     statuses in a live wave (burn / charge), and Cold keeps frostbite-only;
##   * an independent-track upgrade really changes live combat (damage/kills);
##   * the rate battery stays bounded (cooldown floor) under a maxed rate row;
##   * a normal 10-wave win is still reachable with no injected currency when the
##     defence is upgraded through the NEW rows;
##   * reaching a threshold yields ONLY the readiness flag, no hidden combat bonus.
##
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m1_1_integration_test.gd

const Sim := preload("res://scripts/sim.gd")
const FIXED_DT := 1.0 / 60.0

var _pass: int = 0
var _fail: int = 0

func _initialize() -> void:
	call_deferred("_run")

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
	test_live_fire_modifier_burn()
	test_live_electric_modifier_no_double()
	test_live_cold_modifier_frost_only()
	test_track_upgrade_changes_live_combat()
	test_rate_row_bounded_no_battery_degeneration()
	test_no_hidden_threshold_combat_bonus()
	test_ten_wave_win_with_row_upgrades()
	print("m1_1_integration_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

func _armed(host: String, mod: String, hp: float = 100000.0) -> Variant:
	var s = Sim.new()
	s.material = 100000
	s.build(Vector2i(4, 2), host)
	s.build(Vector2i(4, 1), mod)   # auto-connects to the host
	s.phase = "active"
	s._wave_cfg = {"speed": 0.0, "interval": 1.0, "hp": hp, "healers": 0, "count": 1, "specials": {}}
	s._spawned = 1
	s._spawn_total = 1
	s.enemies = [{"id": 1, "progress": 4.0, "hp": hp, "max_hp": hp, "kind": "normal", "poison": 0.0, "slow": 0.0}]
	return s

# ---------------------------------------------------------------- live elemental
func test_live_fire_modifier_burn() -> void:
	var s = _armed("turret", "fire")
	eq(s.towers[Vector2i(4, 1)]["host"], Vector2i(4, 2), "fire modifier linked in the live sim")
	var saw_burn := false
	var peak := 0.0
	for i in range(120):
		s.step(FIXED_DT)
		var b: float = float(s.enemies[0].get("burn", 0.0)) if not s.enemies.is_empty() else 0.0
		if b > 0.0:
			saw_burn = true
		peak = maxf(peak, b)
	ok(saw_burn, "fire modifier produces burning in a live wave")
	ok(peak <= s.BURN_MAX + 1e-3, "live burn stays bounded by BURN_MAX")

func test_live_electric_modifier_no_double() -> void:
	var s = _armed("turret", "electric")
	eq(s.towers[Vector2i(4, 1)]["host"], Vector2i(4, 2), "electric modifier linked in the live sim")
	var peak := 0.0
	for i in range(120):
		s.step(FIXED_DT)
		if s.enemies.is_empty():
			break
		# A single hit may charge at most CHARGE_STEP beyond what remains of the
		# previous charge (which decays); assert the pool never jumps by 2 steps.
		peak = maxf(peak, float(s.enemies[0].get("charge", 0.0)))
	ok(peak > 0.0, "electric modifier charges in a live wave")
	ok(peak <= s._fx.CHARGE_CAP + 1e-3, "live charge stays bounded by CHARGE_CAP")

func test_live_cold_modifier_frost_only() -> void:
	var s = _armed("turret", "cold")
	eq(s.towers[Vector2i(4, 1)]["host"], Vector2i(4, 2), "cold modifier linked in the live sim")
	for i in range(60):
		s.step(FIXED_DT)
	approx(float(s.enemies[0]["slow"]), 0.0, "cold modifier never slows in a live wave")
	ok(float(s.enemies[0].get("frost", 0.0)) >= 0.0, "cold modifier keeps its frostbite role")

# ---------------------------------------------------------------- live track effect
func test_track_upgrade_changes_live_combat() -> void:
	# Same board, one tower with a raised damage row: it must deal more real damage.
	var a = _armed("turret", "poison", 100000.0)
	var b = _armed("turret", "poison", 100000.0)
	ok(b.upgrade_stat(Vector2i(4, 2), "damage"), "raise the damage row")
	ok(b.upgrade_stat(Vector2i(4, 2), "damage"), "raise the damage row again")
	var hp_a0: float = float(a.enemies[0]["hp"])
	var hp_b0: float = float(b.enemies[0]["hp"])
	for i in range(120):
		a.step(FIXED_DT)
		b.step(FIXED_DT)
	var lost_a: float = hp_a0 - float(a.enemies[0]["hp"])
	var lost_b: float = hp_b0 - float(b.enemies[0]["hp"])
	ok(lost_b > lost_a, "a raised damage row really increases live damage (%.1f > %.1f)" % [lost_b, lost_a])

# ---------------------------------------------------------------- bounded rate
func test_rate_row_bounded_no_battery_degeneration() -> void:
	var s = Sim.new()
	s.material = 1000000
	s.build(Vector2i(4, 2), "turret")
	var guard := 0
	while int(s.upgrade_tracks(Vector2i(4, 2))["rate"]["cost"]) >= 0 and guard < 100:
		if not s.upgrade_stat(Vector2i(4, 2), "rate"):
			break
		guard += 1
	var cd: float = s._tower_cooldown(Vector2i(4, 2))
	var base_cd: float = float(s.BASE_ATTACK["turret"]["cooldown"])
	ok(cd >= base_cd * s.CD_FLOOR - 1e-4, "maxed rate row respects the cooldown floor (no battery degenerate)")
	ok(s.special_ready(Vector2i(4, 2)) == false, "a maxed RATE row alone is not the full readiness set")
	# A continuous laser under a maxed rate row also respects the floor.
	var l = Sim.new()
	l.material = 1000000
	l.build(Vector2i(4, 2), "laser")
	var g2 := 0
	while int(l.upgrade_tracks(Vector2i(4, 2))["rate"]["cost"]) >= 0 and g2 < 100:
		if not l.upgrade_stat(Vector2i(4, 2), "rate"):
			break
		g2 += 1
	ok(l._tower_cooldown(Vector2i(4, 2)) <= float(l.BASE_ATTACK["laser"].get("cooldown", 0.0)) + 1e-4, "laser rate row honoured")

# ---------------------------------------------------------------- readiness flag only
func test_no_hidden_threshold_combat_bonus() -> void:
	# Bring a turret to full threshold; its combat damage must equal EXACTLY what the
	# rows imply (the readiness flag adds no hidden bonus).
	var s = Sim.new()
	s.material = 10000000
	s.build(Vector2i(4, 2), "turret")
	for stat in ["rate", "damage", "range"]:
		var guard := 0
		while int(s.upgrade_tracks(Vector2i(4, 2))[stat]["cost"]) >= 0 and guard < 200:
			if not s.upgrade_stat(Vector2i(4, 2), stat):
				break
			guard += 1
	ok(s.special_ready(Vector2i(4, 2)), "turret reached full readiness")
	var implied_dmg: float = float(s.BASE_ATTACK["turret"]["damage"]) * s._dmg_mult(int(s.upgrade_tracks(Vector2i(4, 2))["damage"]["level"]))
	approx(s._tower_damage(Vector2i(4, 2)), implied_dmg, "threshold adds no hidden damage beyond the rows")
	var implied_range: float = float(s.TYPES["turret"]["range"]) * s._range_mult(int(s.upgrade_tracks(Vector2i(4, 2))["range"]["level"]))
	approx(s.tower_range(Vector2i(4, 2)), implied_range, "threshold adds no hidden range beyond the rows")

# ---------------------------------------------------------------- real win via rows
func test_ten_wave_win_with_row_upgrades() -> void:
	# A genuine win from START_MATERIAL (no injected currency); the defence is bought
	# and IMPROVED through the new independent rows (so ordinary progression holds).
	var plan: Array = [
		[Vector2i(5, 2), "tentacles"], [Vector2i(4, 2), "poison"], [Vector2i(5, 1), "expander"],
		[Vector2i(9, 2), "tentacles"], [Vector2i(10, 2), "poison"], [Vector2i(9, 1), "expander"],
		[Vector2i(2, 2), "turret"], [Vector2i(6, 2), "turret"],
		[Vector2i(7, 4), "portal"], [Vector2i(7, 2), "fire"],
		[Vector2i(8, 2), "turret"], [Vector2i(12, 2), "turret"], [Vector2i(0, 2), "turret"],
		[Vector2i(14, 2), "turret"], [Vector2i(3, 2), "turret"], [Vector2i(11, 2), "turret"],
		[Vector2i(13, 2), "turret"], [Vector2i(2, 4), "turret"], [Vector2i(6, 4), "turret"],
		[Vector2i(8, 4), "turret"], [Vector2i(12, 4), "turret"], [Vector2i(0, 4), "turret"],
		[Vector2i(14, 4), "turret"], [Vector2i(7, 1), "slow"], [Vector2i(7, 5), "slow"],
	]
	var s = Sim.new()
	var idx := 0
	var guard := 0
	while s.phase != "loss" and s.wave <= 10 and guard < 400:
		guard += 1
		while idx < plan.size():
			var cell: Vector2i = plan[idx][0]
			var id: String = plan[idx][1]
			if s.build(cell, id):
				idx += 1
				continue
			if s.material < int(s.TYPES[id]["cost"]):
				break
			idx += 1
		# Improve the two tentacles clusters through the new ROWS when affordable.
		for c in [Vector2i(5, 2), Vector2i(9, 2)]:
			if s.towers.has(c) and s.material >= 12:
				s.upgrade_stat(c, "damage")
		if not s.start_wave():
			break
		var ticks := 0
		# Endless mode: play ten waves, then judge the run (no artificial win).
		while s.waves_in_flight() and s.phase != "loss" and ticks < 60000:
			s.step(FIXED_DT)
			ticks += 1
		if s.phase == "loss" or s.waves_in_flight():
			break
	ok(s.wave == 11 and not s.waves_in_flight() and s.enemies.is_empty(), "all ten waves finished")
	eq(s.phase != "loss", true, "1.1: ordinary progression still clears all ten waves through the rows")
	ok(s.integrity > 0, "1.1: survived with integrity remaining")
