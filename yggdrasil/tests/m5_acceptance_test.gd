extends SceneTree
## M5 acceptance gates (finish-roadmap.md M5: performance, integrity, acceptance
## §14–16, §20). Headless, deterministic, no real save file is ever touched.
##
## Covers the behavioural gates for the final MVP:
##   * restore hardening — a malformed scalar/vector field or an unknown save
##     version is rejected CLEANLY and leaves the CURRENT sim state byte-for-byte
##     unchanged (no half-restore, no runtime error);
##   * old-save compatibility — the real M1 on-disk shape and an M2/M3/M4 shape
##     (version 1, host links, recipes) both restore;
##   * fixed-clock acceptance — ×2 speed advances the SAME fixed step as ×1 (it
##     only runs more fixed steps, never a larger dt), and pause/resume does not
##     perturb the timeline;
##   * real 10-wave victory still reachable from START_MATERIAL;
##   * the tick trace is bit-for-bit deterministic across two identical runs.
##
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m5_acceptance_test.gd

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

# ---------------------------------------------------------------- state fingerprint
## Stable, order-independent fingerprint of the simulation state (the `speed`
## knob is configuration, not timeline, so it is deliberately excluded). Used to
## prove that a rejected restore changed nothing and that two timelines are
## identical.
func _fp(s) -> String:
	var parts: PackedStringArray = PackedStringArray()
	parts.append("m=%d i=%d w=%d rev=%d phase=%s paused=%s" % [
		s.material, s.integrity, s.wave, s.revision, s.phase, str(s.paused)])
	parts.append("nt=%d" % s.towers.size())
	for cell in s._sorted_cells():
		var t: Dictionary = s.towers[cell]
		parts.append("T%d,%d,%s,%d,%d,%d,%d" % [cell.x, cell.y, String(t["id"]),
			int(t["level"]), (t["host"] as Vector2i).x, (t["host"] as Vector2i).y,
			(t["mods"] as Array).size()])
	parts.append("ne=%d" % s.enemies.size())
	for e in s.enemies:
		parts.append("E%d,%.6f,%.4f,%s,%.4f,%.4f,%.4f" % [int(e["id"]),
			float(e["progress"]), float(e["hp"]), String(e["kind"]),
			float(e.get("poison", 0.0)), float(e.get("slow", 0.0)),
			float(e.get("speed_mult", 1.0))])
	parts.append("ns=%d nz=%d nm=%d" % [s.shots.size(), s._fx.zones.size(), s._fx.mines.size()])
	return "\n".join(parts)

# ---------------------------------------------------------------- scenario helpers
## A small deterministic live scenario: a few towers, wave 1 running with enemies
## on the board (steps taken so effects/statuses exist).
func _live_scenario() -> RefCounted:
	var s = Sim.new()
	s.material = 100000
	for entry in [[Vector2i(3, 2), "turret"], [Vector2i(4, 2), "laser"],
			[Vector2i(5, 2), "tentacles"], [Vector2i(6, 2), "poison"],
			[Vector2i(7, 2), "fire"], [Vector2i(8, 2), "cold"]]:
		s.build(entry[0], entry[1])
	s.attach(Vector2i(6, 2), Vector2i(5, 2))
	s.start_wave()
	for i in range(90):
		s.step(FIXED_DT)
	return s

## Mimics the controller's fixed-step loop: `speed` runs that many fixed steps per
## frame; a paused sim takes no steps. This is the exact contract under test.
func _advance(s, frames: int, dt: float) -> void:
	for f in range(frames):
		if s.phase == "active" and not s.paused:
			for k in range(s.speed):
				if s.phase != "active":
					break
				s.step(dt)

# ---------------------------------------------------------------- 1. restore hardening
func _test_malformed_restore_leaves_state_unchanged() -> void:
	var base := {"version": 1, "wave": 3, "material": 50, "integrity": 18, "speed": 1, "towers": []}
	var fixtures: Array = [
		["wave string", _mut(base, "wave", "3")],
		["wave Vector2i", _mut(base, "wave", Vector2i(3, 4))],
		["wave Array", _mut(base, "wave", [3])],
		["wave bool", _mut(base, "wave", true)],
		["material Vector2", _mut(base, "material", Vector2(1, 2))],
		["material Dictionary", _mut(base, "material", {"v": 1})],
		["integrity Array", _mut(base, "integrity", [1])],
		["speed Vector2i", _mut(base, "speed", Vector2i(1, 1))],
		["unknown version", _mut(base, "version", 99)],
		["version string", _mut(base, "version", "1")],
		["fractional version", _mut(base, "version", 1.5)],
		["fractional wave", _mut(base, "wave", 2.5)],
		["infinite material", _mut(base, "material", INF)],
		["missing towers", _drop_key(base, "towers")],
		["towers not array", _mut(base, "towers", {"x": 1})],
		["tower x dict", _mut(base, "towers", [{"x": {"a": 1}, "y": 2, "id": "turret"}])],
		["tower y array", _mut(base, "towers", [{"x": 4, "y": [2], "id": "turret"}])],
		["tower id dict", _mut(base, "towers", [{"x": 4, "y": 2, "id": {"a": 1}}])],
		["tower level dict", _mut(base, "towers", [{"x": 4, "y": 2, "id": "turret", "level": {"a": 1}}])],
		["tower host_x array", _mut(base, "towers", [{"x": 4, "y": 2, "id": "turret", "host_x": [1], "host_y": 2}])],
		["wave out of range 0", _mut(base, "wave", 0)],
		["wave out of range 0", _mut(base, "wave", 0)],
		["wave beyond the endless ceiling", _mut(base, "wave", Sim.WAVE_HARD_LIMIT + 1)],
	]
	for fx in fixtures:
		var s = _live_scenario()
		var before: String = _fp(s)
		var rev_before: int = s.revision
		var loaded: bool = s.restore(fx[1])
		eq(loaded, false, "malformed '%s' must be rejected" % fx[0])
		ok(s.last_error != "", "malformed '%s' sets an error message" % fx[0])
		eq(_fp(s), before, "malformed '%s' leaves current state unchanged" % fx[0])
		eq(s.revision, rev_before, "malformed '%s' does not bump revision" % fx[0])

func _mut(base: Dictionary, key: String, value) -> Dictionary:
	var d: Dictionary = base.duplicate(true)
	d[key] = value
	return d

func _drop_key(base: Dictionary, key: String) -> Dictionary:
	var d: Dictionary = base.duplicate(true)
	d.erase(key)
	return d

# ---------------------------------------------------------------- 2. old-save compat
func _test_old_save_compat() -> void:
	# The real M1 on-disk shape: no M2-only fields at all.
	var m1: Dictionary = {"version": 1, "wave": 3, "material": 46, "integrity": 18, "speed": 2,
		"towers": [
			{"x": 4, "y": 2, "id": "tentacles", "level": 2},
			{"x": 5, "y": 2, "id": "poison", "level": 1, "host_x": 4, "host_y": 2},
			{"x": 4, "y": 1, "id": "expander", "level": 1, "host_x": 4, "host_y": 2}]}
	var s = Sim.new()
	ok(s.restore(m1), "M1 save restores")
	eq(s.wave, 3, "M1: wave")
	eq(s.material, 46, "M1: material")
	eq(s.integrity, 18, "M1: integrity")
	eq(s.speed, 2, "M1: speed")
	eq(int(s.towers[Vector2i(4, 2)]["level"]), 2, "M1: host level")
	eq((s.towers[Vector2i(4, 2)]["mods"] as Array).size(), 2, "M1: both links")

	# An M2/M3/M4 shape: version 1, speed, host links AND a pinned recipe.
	# Layout: seeds(leader)+roots+collector all level III, mutually adjacent.
	var m4: Dictionary = {"version": 1, "wave": 7, "material": 120, "integrity": 14, "speed": 2,
		"towers": [
			{"x": 2, "y": 2, "id": "seeds", "level": 3},
			{"x": 3, "y": 2, "id": "roots", "level": 3},
			{"x": 3, "y": 1, "id": "collector", "level": 3},
			{"x": 8, "y": 2, "id": "turret", "level": 3},
			{"x": 9, "y": 2, "id": "cold", "level": 1, "host_x": 8, "host_y": 2}],
		"recipes": [{"x": 2, "y": 2, "members": [{"x": 2, "y": 2}, {"x": 3, "y": 2}, {"x": 3, "y": 1}]}]}
	var s2 = Sim.new()
	ok(s2.restore(m4), "M2/M3/M4-shaped save restores")
	eq(s2.wave, 7, "M4: wave")
	eq(s2.speed, 2, "M4: speed")
	eq((s2.towers[Vector2i(8, 2)]["mods"] as Array).size(), 1, "M4: host link")
	ok(s2.recipe_active(Vector2i(2, 2)), "M4: pinned recipe restored active")

	# Recipe-only save from an older M2 build (leader only, no members) still works.
	var m2old: Dictionary = {"version": 1, "wave": 4, "material": 10, "integrity": 20, "speed": 1,
		"towers": [
			{"x": 2, "y": 2, "id": "seeds", "level": 3},
			{"x": 3, "y": 2, "id": "roots", "level": 3},
			{"x": 3, "y": 1, "id": "collector", "level": 3}],
		"recipes": [{"x": 2, "y": 2}]}
	var s3 = Sim.new()
	ok(s3.restore(m2old), "M2 leader-only recipe save restores")
	ok(s3.recipe_active(Vector2i(2, 2)), "M2 leader-only recipe re-derived active")

# ---------------------------------------------------------------- 3. ×1 / ×2 clock
func _test_speed_same_fixed_timeline() -> void:
	var a = _live_scenario()
	a.speed = 1
	_advance(a, 120, FIXED_DT)   # 120 fixed steps
	var b = _live_scenario()
	b.speed = 2
	_advance(b, 60, FIXED_DT)    # ×2 -> 120 fixed steps
	eq(_fp(a), _fp(b), "×2 runs the same fixed-step timeline as ×1 (dt never scales)")

	# And ×2 really is twice the distance per frame (not a no-op).
	var c = _live_scenario()
	c.speed = 2
	_advance(c, 60, FIXED_DT)
	var d = _live_scenario()
	d.speed = 1
	_advance(d, 60, FIXED_DT)    # half the steps -> must differ
	ok(_fp(c) != _fp(d), "×2 advances further than ×1 after the same frame count")

# ---------------------------------------------------------------- 4. pause / resume
func _test_pause_resume() -> void:
	var ref = _live_scenario()
	_advance(ref, 180, FIXED_DT)  # 180 fixed steps, never paused

	var p = _live_scenario()
	_advance(p, 60, FIXED_DT)
	p.paused = true
	var before_pause: String = _fp(p)
	_advance(p, 90, FIXED_DT)     # paused: must take zero steps
	eq(_fp(p), before_pause, "paused sim takes no simulation steps")
	p.paused = false
	_advance(p, 120, FIXED_DT)    # resume: 60+120 = 180 steps total
	eq(_fp(p), _fp(ref), "pause/resume preserves the fixed-step timeline exactly")

# ---------------------------------------------------------------- 5. real 10-wave win
func _test_real_ten_wave_victory() -> void:
	# The proven "real budget" build from the M2 integration suite: a genuine win
	# from START_MATERIAL with no injected currency. After the M5 optimisation the
	# combat outcomes must be unchanged, so this must still reach "win".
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
	var links: Array = [
		[Vector2i(4, 2), Vector2i(5, 2)], [Vector2i(5, 1), Vector2i(5, 2)],
		[Vector2i(10, 2), Vector2i(9, 2)], [Vector2i(9, 1), Vector2i(9, 2)],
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
		for a in links:
			s.attach(a[0], a[1])
		if not s.start_wave():
			break
		var ticks := 0
		# Endless mode: play ten waves and then judge the run (no artificial win).
		while s.waves_in_flight() and s.phase != "loss" and ticks < 60000:
			s.step(FIXED_DT)
			ticks += 1
		if s.phase == "loss" or s.waves_in_flight():
			break
	ok(s.wave == 11 and not s.waves_in_flight() and s.enemies.is_empty(), "all ten waves finished")
	ok(s.wave >= 11, "ten waves were reached on the endless ladder")
	eq(s.phase != "loss", true, "real budget: cleared all ten waves after the M5 optimisation")
	ok(s.integrity > 0, "real budget: survived with integrity remaining")

# ---------------------------------------------------------------- 6. trace determinism
func _test_trace_determinism() -> void:
	var a = _trace()
	var b = _trace()
	eq(a.size(), b.size(), "trace length equal")
	var mism: int = 0
	for i in range(mini(a.size(), b.size())):
		if a[i] != b[i]:
			mism += 1
	eq(mism, 0, "tick trace bit-identical across two independent runs (deterministic)")
	ok(a[a.size() - 1] != "", "trace produced a non-empty final fingerprint")

## Fixed-step trace with checkpoints every 60 ticks.
func _trace() -> Array:
	var s = Sim.new()
	s.material = 100000
	for entry in [[Vector2i(3, 2), "turret"], [Vector2i(4, 2), "laser"],
			[Vector2i(5, 2), "tentacles"], [Vector2i(6, 2), "poison"]]:
		s.build(entry[0], entry[1])
	s.attach(Vector2i(6, 2), Vector2i(5, 2))
	s.start_wave()
	var out: Array = [_fp(s)]
	for i in range(300):
		s.step(FIXED_DT)
		if (i + 1) % 60 == 0:
			out.append(_fp(s))
	return out

# ---------------------------------------------------------------- runner
func _run() -> void:
	print("m5_acceptance_test: running M5 gates...")
	_test_malformed_restore_leaves_state_unchanged()
	_test_old_save_compat()
	_test_speed_same_fixed_timeline()
	_test_pause_resume()
	_test_real_ten_wave_victory()
	_test_trace_determinism()
	print("m5_acceptance_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
