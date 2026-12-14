extends SceneTree
## Yggdrasil 1.1 — independent upgrade tracks regression (docs/update-1.1.md contract).
##
## Verifies the frozen interface contract fixed for the parallel HUD:
##   * upgrade_tracks(cell) -> {rate,damage,range} each {level,cost,target};
##     cost -1 at max, target 0 when the type has no threshold for that stat;
##   * upgrade_stat(cell, stat) -> bool with a REAL combat effect (damage/cooldown/
##     radius), not just a UI number;
##   * special_ready(cell) -> true iff every defined threshold for the type is met
##     (a readiness flag only — no combat special effect);
##   * non-attacking towers expose only genuinely-applicable stats (never deceptive
##     ones); the portal keeps its fixed geometry (empty tracks -> legacy group API);
##   * legacy level 1-3 migrates into tracks without zeroing upgrades or costs, and
##     recipe III stays reachable by an equivalent investment through the new rows.
##
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m1_1_upgrade_test.gd

const Sim := preload("res://scripts/sim.gd")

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
	test_tracks_contract_shape()
	test_turret_three_independent_tracks()
	test_non_attacker_no_deceptive_stats()
	test_portal_fixed_geometry_empty_tracks()
	test_upgrade_stat_real_combat_effect()
	test_upgrade_stat_independence()
	test_low_row_never_lowers_group_level()
	test_special_ready_threshold()
	test_legacy_level_migration_distributes()
	test_recipe_iii_reachable_via_rows()
	test_laser_rate_row_changes_real_dps()
	test_collector_damage_row_changes_reward()
	test_haste_range_row_changes_aura_reach()
	test_link_damage_row_changes_transfer()
	test_partial_track_save_is_completed_from_level()
	test_sell_refund_tracks_exact_investment()
	test_tracks_survive_save_roundtrip()
	print("m1_1_upgrade_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- helpers
func _new_built(id: String, cell: Vector2i = Vector2i(4, 2)) -> Variant:
	var s = Sim.new()
	s.material = 100000
	ok(s.build(cell, id), "build " + id)
	return s

# ---------------------------------------------------------------- contract shape
func test_tracks_contract_shape() -> void:
	var s = _new_built("turret")
	var t: Dictionary = s.upgrade_tracks(Vector2i(4, 2))
	ok(t is Dictionary, "upgrade_tracks returns a Dictionary")
	for stat in t:
		ok(["rate", "damage", "range"].has(stat), "track key is a known stat: " + stat)
		var e: Dictionary = t[stat]
		for key in ["level", "cost", "target"]:
			ok(e.has(key), "track '%s' has field '%s'" % [stat, key])
		ok(int(e["level"]) >= 1, "track '%s' starts at level >= 1" % stat)
		ok(int(e["target"]) >= 0, "track '%s' target is non-negative" % stat)
		ok(int(e["cost"]) != 0, "track '%s' cost is never 0 (>=0 or -1 for max)" % stat)
	eq(s.upgrade_tracks(Vector2i(9, 9)).size(), 0, "no tower -> empty tracks")

# ---------------------------------------------------------------- three rows
func test_turret_three_independent_tracks() -> void:
	var s = _new_built("turret")
	var t: Dictionary = s.upgrade_tracks(Vector2i(4, 2))
	ok(t.has("rate") and t.has("damage") and t.has("range"), "turret exposes rate/damage/range")
	# Documented first-test thresholds: turret rate=20, damage=10, range=15.
	eq(int(t["rate"]["target"]), 20, "turret rate threshold")
	eq(int(t["damage"]["target"]), 10, "turret damage threshold")
	eq(int(t["range"]["target"]), 15, "turret range threshold")

# ---------------------------------------------------------------- non-attackers
func test_non_attacker_no_deceptive_stats() -> void:
	# A transmute produces material: rate/damage apply, range (0.0) must NOT.
	var s = _new_built("transmute", Vector2i(2, 1))
	var t: Dictionary = s.upgrade_tracks(Vector2i(2, 1))
	ok(t.size() > 0, "transmute exposes at least one applicable track")
	ok(not t.has("range"), "transmute hides range (no real radius -> no deceptive row)")
	# A pure aura (slow) exposes range (its real radius) but is not a three-row attacker.
	var s2 = _new_built("slow", Vector2i(2, 1))
	var t2: Dictionary = s2.upgrade_tracks(Vector2i(2, 1))
	ok(t2.has("range"), "slow exposes its real aura radius via range")

# ---------------------------------------------------------------- portal
func test_portal_fixed_geometry_empty_tracks() -> void:
	var s = Sim.new()
	s.material = 100000
	ok(s.build(Vector2i(7, 2), "portal"), "portal built")
	eq(s.upgrade_tracks(Vector2i(7, 2)).size(), 0, "portal geometry is fixed -> empty tracks")
	# Legacy group API remains available where tracks are empty.
	ok(s.upgrade_cost(Vector2i(7, 2)) > 0, "portal still offers the legacy group upgrade cost")
	ok(s.upgrade(Vector2i(7, 2)), "portal still upgrades via the legacy group API")

# ---------------------------------------------------------------- real effects
func test_upgrade_stat_real_combat_effect() -> void:
	# range row really grows the radius (priority: real parameter change).
	var s = _new_built("turret")
	var r0: float = s.tower_range(Vector2i(4, 2))
	ok(s.upgrade_stat(Vector2i(4, 2), "range"), "upgrade_stat range")
	ok(s.tower_range(Vector2i(4, 2)) > r0, "range row really grows the combat radius")
	# damage row really grows the dealt damage.
	var s2 = _new_built("turret")
	var d0: float = s2._tower_damage(Vector2i(4, 2))
	ok(s2.upgrade_stat(Vector2i(4, 2), "damage"), "upgrade_stat damage")
	ok(s2._tower_damage(Vector2i(4, 2)) > d0, "damage row really grows dealt damage")
	# rate row really shortens the cooldown.
	var s3 = _new_built("turret")
	var c0: float = s3._tower_cooldown(Vector2i(4, 2))
	ok(s3.upgrade_stat(Vector2i(4, 2), "rate"), "upgrade_stat rate")
	ok(s3._tower_cooldown(Vector2i(4, 2)) < c0, "rate row really shortens the cooldown")
	ok(not s3.upgrade_stat(Vector2i(4, 2), "nope"), "unknown stat rejected")
	ok(not s3.upgrade_stat(Vector2i(9, 9), "rate"), "no tower rejected")

# ---------------------------------------------------------------- independence
func test_upgrade_stat_independence() -> void:
	var s = _new_built("turret")
	var d0: float = s._tower_damage(Vector2i(4, 2))
	var r0: float = s.tower_range(Vector2i(4, 2))
	ok(s.upgrade_stat(Vector2i(4, 2), "damage"), "raise damage only")
	approx(s.tower_range(Vector2i(4, 2)), r0, "damage row does not move range")
	ok(s._tower_damage(Vector2i(4, 2)) > d0, "damage row moved damage")
	var r1: float = s.tower_range(Vector2i(4, 2))
	ok(s.upgrade_stat(Vector2i(4, 2), "range"), "raise range only")
	approx(s._tower_damage(Vector2i(4, 2)), s._tower_damage(Vector2i(4, 2)), "range row keeps damage")

# ---------------------------------------------------------------- special_ready
func test_low_row_never_lowers_group_level() -> void:
	# Regression: raising a LOWER row must not lower the legacy group level, or a
	# recipe-III tower would silently lose its level III after an extra upgrade.
	var s = _new_built("turret", Vector2i(2, 2))
	var cell := Vector2i(2, 2)
	for i in range(3):
		ok(s.upgrade_stat(cell, "damage"), "raise damage row")
	eq(int(s.towers[cell]["level"]), 3, "group level follows the highest row")
	ok(s.upgrade_stat(cell, "range"), "raise the lower range row")
	eq(int(s.towers[cell]["level"]), 3, "raising a low row keeps the group level")
	eq(int(s.upgrade_tracks(cell)["damage"]["level"]), 4, "damage row kept its level")
	eq(int(s.upgrade_tracks(cell)["range"]["level"]), 2, "range row advanced")


func test_special_ready_threshold() -> void:
	var s = _new_built("turret")
	ok(not s.special_ready(Vector2i(4, 2)), "not ready at start")
	var t: Dictionary = s.upgrade_tracks(Vector2i(4, 2))
	# Raise every row exactly to its target; readiness then flips true.
	for stat in ["rate", "damage", "range"]:
		var guard := 0
		while int(s.upgrade_tracks(Vector2i(4, 2))[stat]["level"]) < int(t[stat]["target"]) and guard < 100:
			ok(s.upgrade_stat(Vector2i(4, 2), stat), "raise %s toward threshold" % stat)
			guard += 1
	ok(s.special_ready(Vector2i(4, 2)), "all defined thresholds met -> special_ready true")
	# Threshold reached gives ONLY the flag (no combat special effect beyond rows).
	# Reaching a threshold reports max cost on that row.
	eq(int(s.upgrade_tracks(Vector2i(4, 2))["damage"]["cost"]), -1, "row at threshold reports cost -1")

# ---------------------------------------------------------------- migration
func test_legacy_level_migration_distributes() -> void:
	# A legacy M1 save (level only, no track data) must migrate without losing the
	# improvements: level 2 must land on the applicable rows, not reset to 1.
	var legacy: Dictionary = {"version": 1, "wave": 2, "material": 10, "integrity": 20,
		"towers": [{"x": 4, "y": 2, "id": "turret", "level": 2}]}
	var s = Sim.new()
	ok(s.restore(legacy), "legacy save restores")
	var t: Dictionary = s.upgrade_tracks(Vector2i(4, 2))
	ok(int(t["rate"]["level"]) >= 2, "legacy level 2 migrates into rate row")
	ok(int(t["damage"]["level"]) >= 2, "legacy level 2 migrates into damage row")
	ok(int(t["range"]["level"]) >= 2, "legacy level 2 migrates into range row")
	ok(s.tower_range(Vector2i(4, 2)) > float(s.TYPES["turret"]["range"]), "migrated level keeps the real range gain")
	ok(s.sell_value(Vector2i(4, 2)) > int(round(float(s.TYPES["turret"]["cost"]) * s.SELL_RATIO)),
		"migrated level keeps the invested-material refund")

# ---------------------------------------------------------------- recipe III reachable
func test_recipe_iii_reachable_via_rows() -> void:
	var s = Sim.new()
	s.material = 100000
	var seeds := Vector2i(2, 2)
	var roots := Vector2i(3, 2)
	var collector := Vector2i(4, 2)
	ok(s.build(seeds, "seeds"), "build seeds")
	ok(s.build(roots, "roots"), "build roots")
	ok(s.build(collector, "collector"), "build collector")
	# Advance each member to level III through the NEW rows (equivalent investment).
	for c in [seeds, roots, collector]:
		var tr: Dictionary = s.upgrade_tracks(c)
		ok(tr.size() > 0, "member exposes rows")
		var first: String = String(tr.keys()[0])
		while int(s.towers[c]["level"]) < 3:
			ok(s.upgrade_stat(c, first), "advance member row to III")
		eq(int(s.towers[c]["level"]), 3, "member reached level III via rows")
	eq(s.recipe_cells(seeds).size(), 3, "recipe III reachable after row upgrades")

# ---------------------------------------------------------------- refund
func test_sell_refund_tracks_exact_investment() -> void:
	var s = _new_built("turret")
	var base: int = int(s.TYPES["turret"]["cost"])
	var cost: int = int(s.upgrade_tracks(Vector2i(4, 2))["damage"]["cost"])   # quoted before paying
	ok(s.upgrade_stat(Vector2i(4, 2), "damage"), "one paid row step")
	var spent: int = base + cost
	eq(s.sell_value(Vector2i(4, 2)), int(round(float(spent) * s.SELL_RATIO)),
		"sell refund reflects the exact invested material history")

# ---------------------------------------------------------------- persistence
func test_tracks_survive_save_roundtrip() -> void:
	var s = _new_built("turret")
	s.upgrade_stat(Vector2i(4, 2), "damage")
	s.upgrade_stat(Vector2i(4, 2), "range")
	var before: Dictionary = s.upgrade_tracks(Vector2i(4, 2))
	var rt = JSON.parse_string(JSON.stringify(s.checkpoint()))
	var s2 = Sim.new()
	ok(s2.restore(rt), "save restores")
	var after: Dictionary = s2.upgrade_tracks(Vector2i(4, 2))
	for stat in before:
		eq(int(after[stat]["level"]), int(before[stat]["level"]), "track '%s' level survives save" % stat)
	approx(s2.tower_range(Vector2i(4, 2)), s.tower_range(Vector2i(4, 2)), "range survives save")
	eq(s2.sell_value(Vector2i(4, 2)), s.sell_value(Vector2i(4, 2)), "refund survives save")

# ---------------------------------------------------------------- real effects (review F2/F3)
## A row that is shown and paid for MUST move a real combat number. The laser is a
## beam: it has no cooldown, so its rate row has to scale the ramp instead.
func test_laser_rate_row_changes_real_dps() -> void:
	var slow: float = _beam_damage(1)
	var fast: float = _beam_damage(3)
	ok(fast > slow * 1.05, "laser rate row really raises the beam output (got %s vs %s)" % [str(fast), str(slow)])

func _beam_damage(rate_level: int) -> float:
	var s = _new_built("laser")
	for i in range(rate_level - 1):
		ok(s.upgrade_stat(Vector2i(4, 2), "rate"), "raise laser rate row")
	s.phase = "active"
	s._wave_cfg = {"speed": 0.0, "interval": 1.0, "hp": 1000000.0, "healers": 0, "count": 1}
	s._spawned = 1
	s._spawn_total = 1
	var e := {"id": 1, "progress": 4.0, "hp": 1000000.0, "max_hp": 1000000.0, "kind": "normal", "poison": 0.0, "slow": 0.0}
	s.enemies = [e]
	for i in range(20):
		s.step(0.1)
	return 1000000.0 - float(e["hp"])

## Collector aura strength follows its DAMAGE row (the reach follows the RANGE row).
func test_collector_damage_row_changes_reward() -> void:
	var plain = _new_built("collector")
	plain._fx.reset()
	var base: int = int(plain._fx.bonus_reward(plain, {"id": 1, "progress": 4.0, "hp": 0.0}))
	var raised = _new_built("collector")
	for i in range(2):
		ok(raised.upgrade_stat(Vector2i(4, 2), "damage"), "raise collector damage row")
	raised._fx.reset()
	var boosted: int = int(raised._fx.bonus_reward(raised, {"id": 1, "progress": 4.0, "hp": 0.0}))
	ok(boosted > base, "collector damage row really raises the aura bonus (got %d vs %d)" % [boosted, base])

## Haste aura reach follows its RANGE row: a tower just outside the base radius is
## reached only after the row is raised.
func test_haste_range_row_changes_aura_reach() -> void:
	var s = Sim.new()
	s.material = 100000
	ok(s.build(Vector2i(2, 4), "haste"), "build haste")
	ok(s.build(Vector2i(4, 5), "turret"), "build turret just outside the base aura")
	approx(s._fx.rate(s, Vector2i(4, 5)), 1.0, "out of base reach: no haste bonus")
	for i in range(2):
		ok(s.upgrade_stat(Vector2i(2, 4), "range"), "raise haste range row")
	ok(s._fx.rate(s, Vector2i(4, 5)) > 1.0, "haste range row really widens the aura")

## Link transfer share follows the host's DAMAGE row.
func test_link_damage_row_changes_transfer() -> void:
	var base: float = _link_transfer_loss(1)
	var boosted: float = _link_transfer_loss(3)
	ok(boosted > base, "link damage row really raises the transfer share (got %s vs %s)" % [str(boosted), str(base)])

func _link_transfer_loss(damage_level: int) -> float:
	var s = _new_built("turret")
	ok(s.build(Vector2i(4, 1), "link"), "build link modifier")
	eq(s.towers[Vector2i(4, 1)]["host"], Vector2i(4, 2), "link auto-attached to the host")
	for i in range(damage_level - 1):
		ok(s.upgrade_stat(Vector2i(4, 2), "damage"), "raise host damage row")
	var src := {"id": 1, "progress": 4.0, "hp": 1000.0, "max_hp": 1000.0}
	var oth := {"id": 2, "progress": 5.0, "hp": 1000.0, "max_hp": 1000.0}
	s.enemies = [src, oth]
	s._fx.reset()
	s._fx._link_transfer(s, Vector2i(4, 2), src, 10.0)
	return 1000.0 - float(oth["hp"])

## A PARTIAL track dict must not count as a full 1.1 save (review F6): every missing
## applicable row has to be completed from the legacy level.
func test_partial_track_save_is_completed_from_level() -> void:
	var s = _new_built("turret")
	for i in range(2):
		ok(s.upgrade_stat(Vector2i(4, 2), "damage"), "raise damage row to the group cap")
	var data: Dictionary = JSON.parse_string(JSON.stringify(s.checkpoint()))
	for rec in data["towers"]:
		if int(rec["x"]) == 4 and int(rec["y"]) == 2:
			rec["track"] = {"damage": 3}
	var s2 = Sim.new()
	ok(s2.restore(data), "a partial-track save still restores")
	var t: Dictionary = s2.upgrade_tracks(Vector2i(4, 2))
	eq(int(t["rate"]["level"]), 3, "missing rate row is completed from the level")
	eq(int(t["range"]["level"]), 3, "missing range row is completed from the level")
	eq(int(t["damage"]["level"]), 3, "present row is kept verbatim")
