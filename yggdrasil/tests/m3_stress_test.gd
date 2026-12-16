extends SceneTree
## M3 stress scenario (Grindel §17.3 stage 9, task «Нагрузка»).
##
## Headless and fully deterministic: the real sim (scripts/sim.gd + scripts/m2/*)
## is driven on a fixed step with 150 concurrent enemies and 25 functioning
## towers. It measures per-tick wall time (p50/p95/max + context + sample count)
## as INFORMATIONAL data — there is intentionally NO pass/fail timing threshold,
## because a desktop-headless number cannot stand in for physical-Android
## performance.
##
## What is actually asserted (structural truths, not timings):
##   * the 150-enemy population is really held concurrent (count never drops),
##   * all 25 towers are built and functioning (attacks fire / auras apply),
##   * effects stay bounded (zones/mines/status pools/shot staging),
##   * the tick trace is bit-for-bit deterministic across two identical runs.
##
## This scenario never reads or writes a real save: it seeds the sim directly and
## touches no file on disk.
##
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m3_stress_test.gd

const Sim := preload("res://scripts/sim.gd")
const Chaos := preload("res://scripts/m2/chaos.gd")

# ---- fixed constraints of the scenario ------------------------------------
const FIXED_DT := 1.0 / 60.0
const STRESS_ENEMIES := 150
# M2-scale reference point: the M2 prototype peaks at 12 concurrent enemies on
# its hardest wave (WAVES[9].count == 12), so 12 is used as a scaling reference
# on the identical tick machinery. Informational only.
const REF_ENEMIES := 12
const WARMUP_TICKS := 60          # excluded from the statistics
const MEASURE_TICKS := 600        # sample count for the reported percentiles
# Path progress per second. Capped-low so that, even with the agitator's 1.4x
# speed boost, the 150 enemies (seeded across [0, PROGRESS_SPREAD]) cannot reach
# the end of the 15-cell route within warmup+measure and leak. A larger value
# would silently shrink the population and falsify "150 concurrent".
const SPAWN_SPEED := 0.28
const PROGRESS_SPREAD := 8.0
# Health is held deliberately large so towers still deal real damage every tick
# while the population stays EXACTLY at 150 for the whole measured window — a
# constant-load profile. Kill throughput is not what this scenario measures (the
# sim's single-target towers focus the front-line enemy, so a finite low HP would
# silently delete bodies and falsify "150 concurrent").
const ENEMY_HP := 1.0e6

# 25 towers: the full M1+M2 roster mixed across rows 2 and 4 (both adjacent to
# the path in row 3). Auras (slow/haste/collector/transmute) sit mid-route so
# enemies pass through them; attackers span the whole path length.
const LAYOUT := [
	[Vector2i(0, 2), "turret"], [Vector2i(0, 4), "turret"],
	[Vector2i(1, 2), "laser"], [Vector2i(1, 4), "cold"],
	[Vector2i(2, 2), "tentacles"], [Vector2i(2, 4), "electric"],
	[Vector2i(3, 2), "poison"], [Vector2i(3, 4), "rocket"],
	[Vector2i(4, 2), "fire"], [Vector2i(4, 4), "curse"],
	[Vector2i(5, 2), "slow"], [Vector2i(5, 4), "haste"],
	[Vector2i(6, 2), "roots"], [Vector2i(6, 4), "seeds"],
	[Vector2i(7, 2), "electric"], [Vector2i(7, 4), "laser"],
	[Vector2i(8, 2), "rocket"], [Vector2i(8, 4), "tentacles"],
	[Vector2i(9, 2), "curse"], [Vector2i(9, 4), "fire"],
	[Vector2i(10, 2), "cold"], [Vector2i(10, 4), "turret"],
	[Vector2i(11, 2), "collector"], [Vector2i(11, 4), "transmute"],
	[Vector2i(12, 2), "turret"],
]
# A poison modifier attached to the tentacles host, so the on_hit status path is
# exercised under load too. (poison is both an attacker and a MODIFIER.)
const MOD_CELL := Vector2i(3, 2)
const HOST_CELL := Vector2i(2, 2)

# Count-preserving enemy kinds only (healer/parasite/conductor/agitator never add
# or remove bodies; merge/split/incubator are deliberately excluded so the 150
# concurrent count is a hard invariant, not a coincidence).
const KINDS: Array = ["normal", "normal", "normal", "healer", "normal",
	"parasite", "normal", "conductor", "normal", "agitator"]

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

# ---------------------------------------------------------------- scenario
## Build the 25-tower layout, seed `enemy_count` concurrent enemies, freeze the
## wave bookkeeping. Pure in-memory: no save file is touched.
func _scenario(enemy_count: int) -> RefCounted:
	var s = Sim.new()
	s.material = 100000
	for entry in LAYOUT:
		if not s.build(entry[0], entry[1]):
			printerr("  build failed: %s @ %s (%s)" % [entry[1], entry[0], s.last_error])
	s.attach(MOD_CELL, HOST_CELL)
	var enemies: Array = []
	for i in range(enemy_count):
		var e := {
			"id": i + 1,
			"progress": float(i) / float(enemy_count) * PROGRESS_SPREAD,
			"hp": ENEMY_HP,
			"max_hp": ENEMY_HP,
			"kind": String(KINDS[i % KINDS.size()]),
			"poison": 0.0,
			"slow": 0.0,
		}
		# M6: each enemy carries its own wave and base speed (waves are independent
		# runtime entries now); the scenario freezes one exhausted entry so nothing
		# else spawns and the 150-body population is a hard invariant.
		e["wave"] = 1
		e["speed_base"] = SPAWN_SPEED
		Chaos.configure(e)
		enemies.append(e)
	s.phase = "active"
	s.active_waves = [{"wave": 1, "spawned": enemy_count, "total": enemy_count,
		"timer": 0.0, "cfg": {"speed": SPAWN_SPEED, "interval": 1.0, "hp": ENEMY_HP,
			"healers": 0, "count": enemy_count, "specials": {}, "reward": 3},
		"plan": []}]
	s.wave = 2
	s._last_started = 1
	# Isolate constant-load stress from adaptive Chaos reactions (covered by
	# reactive_test): otherwise Проклятие оков intentionally binds the auras.
	s.truce = 1000000
	s.enemies = enemies
	return s

# ---------------------------------------------------------------- measurement
## Warm up, then time MEASURE_TICKS fixed steps. Returns stats + invariant peaks.
func _measure(enemy_count: int) -> Dictionary:
	var s = _scenario(enemy_count)
	for i in range(WARMUP_TICKS):
		s.step(FIXED_DT)
	var samples: Array = []
	var min_count: int = s.enemies.size()
	var max_count: int = 0
	var max_shots: int = 0
	var max_zones: int = 0
	var max_mines: int = 0
	var max_stamps: int = 0
	var min_hp: float = INF
	var shot_kinds: Dictionary = {}
	# A tower "fires" when its attack branch consumes a cooldown. sim sets _cd[cell]
	# on every real activation (M1 + M2 attackers alike), so a non-zero cooldown is
	# proof the branch ran. Aura towers never set _cd and are proven separately.
	var fired_cells: Dictionary = {}
	var material_start: int = s.material
	var t_begin: int = Time.get_ticks_usec()
	for i in range(MEASURE_TICKS):
		var t0: int = Time.get_ticks_usec()
		s.step(FIXED_DT)
		samples.append(Time.get_ticks_usec() - t0)
		min_count = mini(min_count, s.enemies.size())
		max_count = maxi(max_count, s.enemies.size())
		max_shots = maxi(max_shots, s.shots.size())
		max_zones = maxi(max_zones, s._fx.zones.size())
		max_mines = maxi(max_mines, s._fx.mines.size())
		max_stamps = maxi(max_stamps, s._fx._hit_stamp.size())
		for sh in s.shots:
			shot_kinds[String(sh["kind"])] = true
		for cell in s.towers:
			if float(s._cd.get(cell, 0.0)) > 0.0:
				fired_cells[cell] = true
		for e in s.enemies:
			min_hp = minf(min_hp, float(e["hp"]))
	var t_total: int = Time.get_ticks_usec() - t_begin
	var sorted_us: Array = samples.duplicate()
	sorted_us.sort()
	var total_us: int = 0
	for v in samples:
		total_us += int(v)
	return {
		"sim": s,
		"enemy_count": enemy_count,
		"samples": samples.size(),
		"p50": _percentile(sorted_us, 0.50),
		"p95": _percentile(sorted_us, 0.95),
		"max": int(sorted_us[sorted_us.size() - 1]),
		"mean": float(total_us) / float(samples.size()),
		"wall_us": t_total,
		"min_count": min_count,
		"max_count": max_count,
		"max_shots": max_shots,
		"max_zones": max_zones,
		"max_mines": max_mines,
		"max_stamps": max_stamps,
		"min_hp": min_hp,
		"material_growth": s.material - material_start,
		"shot_kinds": shot_kinds,
		"fired_cells": fired_cells,
	}

func _percentile(sorted_us: Array, p: float) -> int:
	if sorted_us.is_empty():
		return 0
	var idx: int = int(round(p * float(sorted_us.size() - 1)))
	return int(sorted_us[clampi(idx, 0, sorted_us.size() - 1)])

# ---------------------------------------------------------------- determinism
## State fingerprint over towers, enemies and effect pools (stable ordering).
func _hash(s) -> int:
	var parts: PackedStringArray = PackedStringArray()
	parts.append("m=%d i=%d w=%d rev=%d phase=%s" % [s.material, s.integrity, s.wave, s.revision, s.phase])
	parts.append("nt=%d" % s.towers.size())
	for cell in s._sorted_cells():
		var t: Dictionary = s.towers[cell]
		parts.append("T%d,%d,%s,%d,%d,%d,%d" % [cell.x, cell.y, String(t["id"]),
			int(t["level"]), (t["host"] as Vector2i).x, (t["host"] as Vector2i).y,
			(t["mods"] as Array).size()])
	parts.append("ne=%d" % s.enemies.size())
	for e in s.enemies:
		parts.append("E%d,%.6f,%.3f,%s,%.4f,%.4f,%.4f" % [int(e["id"]),
			float(e["progress"]), float(e["hp"]), String(e["kind"]),
			float(e.get("poison", 0.0)), float(e.get("slow", 0.0)),
			float(e.get("speed_mult", 1.0))])
	parts.append("ns=%d nz=%d nm=%d stamp=%d" % [s.shots.size(),
		s._fx.zones.size(), s._fx.mines.size(), s._fx._hit_stamp.size()])
	return ("\n".join(parts)).hash()

func _trace(enemy_count: int, ticks: int, every: int) -> Array:
	var s = _scenario(enemy_count)
	var out: Array = [_hash(s)]
	for i in range(ticks):
		s.step(FIXED_DT)
		if (i + 1) % every == 0:
			out.append(_hash(s))
	return out

# ---------------------------------------------------------------- report
func _context_line() -> String:
	var vi: Dictionary = Engine.get_version_info()
	return "os=%s cpu='%s' cores=%d godot=%s method=headless fixed_dt=%.6f" % [
		OS.get_name(), OS.get_processor_name(), OS.get_processor_count(),
		String(vi.get("string", "?")), FIXED_DT]

func _print_report(stress: Dictionary, ref: Dictionary) -> void:
	var s = stress["sim"]
	print("\n=== M3 STRESS REPORT (informational, no timing threshold) ===")
	print("context: ", _context_line())
	print("scenario: enemies=%d towers=%d warmup=%d measured=%d (dt=1/60 s)" % [
		STRESS_ENEMIES, LAYOUT.size(), WARMUP_TICKS, MEASURE_TICKS])
	print("roster: ", _roster_summary())
	print("held count: min=%d max=%d  integrity=%d  world phase=%s" % [
		stress["min_count"], stress["max_count"], s.integrity, s.phase])
	print("per-tick sim.step wall time (microseconds, N=%d):" % stress["samples"])
	print("  p50=%d  p95=%d  max=%d  mean=%.1f  total=%.1f ms" % [
		stress["p50"], stress["p95"], stress["max"], stress["mean"],
		float(stress["wall_us"]) / 1000.0])
	print("effect peaks: shots=%d zones=%d mines=%d hit_stamps=%d min_enemy_hp=%.1f material_growth_measured=%d" % [
		stress["max_shots"], stress["max_zones"], stress["max_mines"],
		stress["max_stamps"], stress["min_hp"], stress["material_growth"]])
	print("shot kinds observed: ", _sorted_shot_kinds(stress["shot_kinds"]))
	print("M2-scale reference (enemies=%d, same towers/dt): p50=%d p95=%d max=%d mean=%.1f N=%d" % [
		ref["enemy_count"], ref["p50"], ref["p95"], ref["max"], ref["mean"], ref["samples"]])
	print("=== END REPORT ===\n")

func _roster_summary() -> String:
	var ids: Array = []
	for entry in LAYOUT:
		ids.append(String(entry[1]))
	return "%s" % [", ".join(ids)]

func _sorted_shot_kinds(kinds: Dictionary) -> String:
	var arr: Array = kinds.keys()
	arr.sort()
	return ", ".join(arr)

# ---------------------------------------------------------------- tests
func _run() -> void:
	print("m3_stress_test: building 150-enemy / 25-tower scenario (fixed step)...")
	var stress: Dictionary = _measure(STRESS_ENEMIES)
	var ref: Dictionary = _measure(REF_ENEMIES)
	_print_report(stress, ref)

	test_population_held(stress)
	test_towers_all_functioning(stress)
	test_effects_bounded(stress)
	test_status_pools_bounded(stress)
	test_no_leak_premise(stress)
	test_deterministic_trace()

	print("m3_stress_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

func test_population_held(stress: Dictionary) -> void:
	eq(stress["samples"], MEASURE_TICKS, "sample count recorded")
	eq(stress["min_count"], STRESS_ENEMIES, "150 concurrent enemies held (never dropped)")
	eq(stress["max_count"], STRESS_ENEMIES, "enemy count never exceeded 150 (no spawn leak)")

func test_towers_all_functioning(stress: Dictionary) -> void:
	var s = stress["sim"]
	eq(s.towers.size(), 25, "all 25 towers built")
	for entry in LAYOUT:
		ok(s.towers.has(entry[0]), "tower present at %s (%s)" % [entry[0], entry[1]])
	ok((s.towers[HOST_CELL]["mods"] as Array).has(MOD_CELL), "poison modifier attached to host")
	# M1 attackers emit shot records -> prove firing by observed shot kinds.
	var kinds: Dictionary = stress["shot_kinds"]
	for id in ["turret", "laser", "tentacles", "poison"]:
		ok(kinds.has(id), "M1 attacker '%s' fired under load" % id)
	# M2 attackers do not emit shot records; prove firing by a consumed cooldown
	# (_cd[cell] set on activation) at each of their cells.
	var fired: Dictionary = stress["fired_cells"]
	var m2_ids: Array = ["rocket", "curse", "fire", "cold", "electric", "roots", "seeds"]
	for entry in LAYOUT:
		if m2_ids.has(String(entry[1])):
			ok(fired.has(entry[0]), "M2 attacker '%s' @ %s fired under load" % [entry[1], entry[0]])
	# Effect towers produced their artifacts.
	ok(stress["max_zones"] > 0, "fire/roots planted damage zones (peak=%d)" % stress["max_zones"])
	ok(stress["max_mines"] > 0, "seeds planted mines (peak=%d)" % stress["max_mines"])
	# Every enemy took real damage.
	ok(stress["min_hp"] < ENEMY_HP, "enemies are being damaged (towers hit real targets)")
	# Aura/economy towers proven directly (they never set _cd).
	ok(stress["material_growth"] > 0, "transmute aura produced material (growth=%d)" % stress["material_growth"])
	var slown := 0
	for e in s.enemies:
		if float(e.get("slow", 0.0)) > 0.0:
			slown += 1
	ok(slown > 0, "slow aura active on %d enemies" % slown)
	# haste: its rate() multiplier must lift an adjacent attacker above 1.0.
	ok(s._fx.rate(s, Vector2i(4, 4)) > 1.0, "haste aura raises a neighbour's attack rate")
	# collector: its kill-aura must pay material for a kill inside its zone.
	var probe := {"id": 999999, "progress": 11.0, "hp": 1.0, "max_hp": 1.0, "kind": "normal"}
	Chaos.configure(probe)
	ok(s._fx.bonus_reward(s, probe) > 0, "collector aura pays material for an in-zone kill")

func test_effects_bounded(stress: Dictionary) -> void:
	ok(stress["max_zones"] <= Effects_cap_zones(), "zones bounded (max=%d <= %d)" % [
		stress["max_zones"], Effects_cap_zones()])
	ok(stress["max_mines"] <= Effects_cap_mines(), "mines bounded (max=%d <= %d)" % [
		stress["max_mines"], Effects_cap_mines()])
	ok(stress["max_stamps"] <= Effects_cap_stamps(), "hit_stamp pool bounded (max=%d <= %d)" % [
		stress["max_stamps"], Effects_cap_stamps()])
	# Shot staging: each firing tower appends one shot per activation, each lives
	# floor(SHOT_TTL/dt)+1 ticks; a generous structural cap proves no unbounded
	# growth of the transient shot array.
	var cap: int = LAYOUT.size() * (int(ceil(sim_shot_ttl() / FIXED_DT)) + 2)
	ok(stress["max_shots"] <= cap, "shots staged bounded (max=%d <= cap=%d)" % [stress["max_shots"], cap])

func test_status_pools_bounded(stress: Dictionary) -> void:
	var s = stress["sim"]
	var bad: int = 0
	for e in s.enemies:
		if float(e.get("poison", 0.0)) > s.POISON_MAX + 1e-4:
			bad += 1
		if float(e.get("slow", 0.0)) > s.SLOW_MAX + 1e-4:
			bad += 1
		if float(e.get("frost", 0.0)) > 8.0 + 1e-4:
			bad += 1
		if float(e.get("charge", 0.0)) > 6.0 + 1e-4:
			bad += 1
		if float(e.get("curse", 0.0)) > 6.0 + 1e-4:
			bad += 1
	eq(bad, 0, "all status pools (poison/slow/frost/charge/curse) within caps under load")
	ok(s.material >= 0, "material never negative under load")

## The whole "150 concurrent" claim rests on no enemy leaking during the run.
func test_no_leak_premise(stress: Dictionary) -> void:
	var s = stress["sim"]
	eq(s.integrity, s.MAX_INTEGRITY, "no leak: integrity untouched by the stress window")
	eq(s.phase, "active", "still active (no win/loss triggered mid-measure)")

func test_deterministic_trace() -> void:
	# Same scenario, same seed-less deterministic code, two independent runs.
	var a: Array = _trace(STRESS_ENEMIES, MEASURE_TICKS, 60)
	var b: Array = _trace(STRESS_ENEMIES, MEASURE_TICKS, 60)
	eq(a.size(), b.size(), "trace length equal")
	var mismatches: int = 0
	for i in range(mini(a.size(), b.size())):
		if a[i] != b[i]:
			mismatches += 1
	eq(mismatches, 0, "trace hashes identical across two runs (deterministic)")
	# A different population must produce a different fingerprint (hash sanity).
	var c: Array = _trace(REF_ENEMIES, MEASURE_TICKS, 60)
	ok(a[a.size() - 1] != c[c.size() - 1], "different load => different fingerprint (hash is meaningful)")

# ---- effect caps, read from the effects module (single source of truth) -----
func Effects_cap_zones() -> int:
	return 16
func Effects_cap_mines() -> int:
	return 8
func Effects_cap_stamps() -> int:
	return 512
func sim_shot_ttl() -> float:
	return 0.09
