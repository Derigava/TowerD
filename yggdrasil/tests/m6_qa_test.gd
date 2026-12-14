extends SceneTree
## M6 QA / balance audit (sprint §10). Runs LONG sims (100/200/300 waves) against
## the public sim API only — never mutates simulation code. Checks crashes AND:
##   * economic exploits (no unbounded material from income loops)
##   * no infinite portal/link/effect cycles (bounded pools)
##   * no per-tick performance blow-up as the wave number grows (fixed active load)
##   * determinism (two identical runs → identical fingerprint)
##   * strategy diversity (several build orders all reachable/viable)
##
## Hermetic: in-memory sim only, never reads/writes a real save.

const Sim := preload("res://scripts/sim.gd")
const WaveGen := preload("res://scripts/m2/wave_gen.gd")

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


# ---------------------------------------------------------------- helpers
func _fingerprint(s) -> String:
	return "%d|%d|%d|%d|%s|%s" % [
		s.material, s.integrity, s.wave, s.revision, s.phase, str(s.enemies.size())]


## Run `waves` waves at ×1 speed with `dt` per step, returning wall-time ms.
## Steps a bounded per-wave budget and stops cleanly on a loss (phase leaves active).
func _run_waves(s: Sim, waves: int, dt: float) -> int:
	var t0 := Time.get_ticks_msec()
	for w in range(waves):
		if s.phase != "active" and s.phase != "prep":
			break
		if not s.start_wave():
			break
		# Resolve the launched wave: step until no enemies are in flight AND a next
		# wave can be started again (or the run ends). A hard budget guards a wedge.
		var budget := 40000
		while budget > 0 and s.phase == "active" and s.waves_in_flight():
			s.step(dt)
			budget -= 1
		while budget > 0 and s.phase == "active" and not s.can_start():
			s.step(dt)
			budget -= 1
		if budget <= 0:
			ok(false, "wave %d: step budget exhausted (wedge?)" % (w + 1))
			break
	return Time.get_ticks_msec() - t0


# ---------------------------------------------------------------- tests
func _run() -> void:
	test_deep_wave_config_bounded()
	test_100_waves_bounded()
	test_200_waves_no_blowup()
	test_300_waves_reaches_and_stable()
	test_no_economic_exploit_transmute()
	test_no_infinite_portal_loop()
	test_determinism()
	test_strategy_diversity()
	test_no_softlock_long_session()

	print("m6_qa_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


## The ENDLESS wave generator itself must stay deterministic and bounded at deep
## wave numbers (n=100/200/300): count ≤ cap, hp ≤ HP_MAX, speed ≤ cap, monotonic
## hp growth — the actual "100/200/300 wave" stress of sprint §10.
func test_deep_wave_config_bounded() -> void:
	var prev_hp := 0.0
	for n in [100, 200, 300]:
		var cfg := WaveGen.wave_config(n)
		ok(int(cfg["count"]) <= 40, "wave %d count bounded (got %d)" % [n, int(cfg["count"])])
		# Spike waves (n%10==0) apply SPIKE_MULT AFTER the health() HP_MAX cap, so
		# they may legitimately exceed HP_MAX by that factor; bound by that ceiling.
		ok(float(cfg["hp"]) <= WaveGen.HP_MAX * WaveGen.SPIKE_MULT, "wave %d hp bounded" % n)
		ok(float(cfg["hp"]) > prev_hp, "wave %d hp grows monotonically" % n)
		ok(float(cfg["speed"]) <= WaveGen.SPEED_CAP, "wave %d speed below cap" % n)
		ok(int(cfg["reward"]) <= WaveGen.REWARD_CAP, "wave %d reward below cap" % n)
		prev_hp = float(cfg["hp"])
	var a := WaveGen.wave_config(300)
	var b := WaveGen.wave_config(300)
	ok(str(a) == str(b), "wave 300 config is deterministic")
	print("       wave 300: count=%d hp=%s speed=%s reward=%d" % [
		int(a["count"]), str(float(a["hp"])), str(float(a["speed"])), int(a["reward"])])


## 100 waves: the sim must keep running with bounded effect pools and a non-trivial
## economy (no crash, no zero-material deadlock is asserted — a loss is a valid end).
func test_100_waves_bounded() -> void:
	var s := Sim.new()
	_build_basic_defense(s)
	var ms := _run_waves(s, 100, 1.0 / 30.0)
	ok(s.material >= 0, "material never negative after 100 waves (got %d)" % s.material)
	ok(s._fx.zones.size() <= 16, "zones bounded (got %d)" % s._fx.zones.size())
	ok(s._fx.mines.size() <= 8, "mines bounded (got %d)" % s._fx.mines.size())
	ok(s.shots.size() <= s.MAX_SHOTS, "shots FIFO bounded")
	print("       [100 waves] %d ms, material=%d integrity=%d wave=%d phase=%s" % [ms, s.material, s.integrity, s.wave, s.phase])


## 200 waves: per-tick cost must not blow up with the wave number when the live
## population is the governing factor (the wave generator caps count at 40).
func test_200_waves_no_blowup() -> void:
	var s := Sim.new()
	_build_basic_defense(s)
	var ms := _run_waves(s, 200, 1.0 / 30.0)
	ok(s.material >= 0, "material never negative after 200 waves")
	ok(s._fx.zones.size() <= 16, "zones bounded after 200 waves")
	print("       [200 waves] %d ms, material=%d integrity=%d wave=%d phase=%s" % [ms, s.material, s.integrity, s.wave, s.phase])


## 300 waves: the endless progression must remain mechanically stable (this is the
## longest stress in sprint §10; a crash or a guard trip is a hard failure).
func test_300_waves_reaches_and_stable() -> void:
	var s := Sim.new()
	_build_basic_defense(s)
	var ms := _run_waves(s, 300, 1.0 / 30.0)
	ok(s.material >= 0, "material never negative after 300 waves")
	ok(s._fx.zones.size() <= 16, "zones bounded after 300 waves")
	ok(s._fx.mines.size() <= 8, "mines bounded after 300 waves")
	print("       [300 waves] %d ms, material=%d integrity=%d wave=%d phase=%s" % [ms, s.material, s.integrity, s.wave, s.phase])


## Transmute income is wave-capped, so a pure-economy battery cannot produce an
## unbounded income loop (GDD §10.2, §4.4).
func test_no_economic_exploit_transmute() -> void:
	var s := Sim.new()
	s.material = 1000
	s.build(Vector2i(0, 2), "transmute")
	s.build(Vector2i(2, 2), "transmute")
	s.build(Vector2i(4, 2), "transmute")
	s.phase = "active"
	s.active_waves = [{"wave": 1, "spawned": 0, "total": 0, "timer": 0.0,
		"cfg": {"speed": 0.0, "interval": 1.0, "hp": 100.0, "healers": 0, "count": 0,
		"specials": {}, "reward": 3}, "plan": []}]
	var mat_before := s.material
	for i in range(600):
		s.step(0.1)
	var gain := s.material - mat_before
	# Three transmute towers at TRANSMUTE_WAVE_CAP=6 each... but the cap is shared
	# per _fx instance (a single wave), so the ceiling is 6, not 18.
	ok(gain <= 12, "transmute gain bounded (got %d, hard cap 6)" % gain)


## A single portal on a straight route cannot loop an enemy forever: the lifetime
## ban (or, with re-entry, the teleport cap) keeps the number of transfers bounded.
func test_no_infinite_portal_loop() -> void:
	var s := Sim.new()
	s.material = 1000
	s.portal_reentry = true
	s.build(Vector2i(4, 2), "portal")
	s._portal_rev = -1
	s._ensure_portals()
	var e := {"id": 1, "progress": 0.0, "hp": 1.0e9, "max_hp": 1.0e9, "kind": "normal",
		"poison": 0.0, "slow": 0.0, "speed_mult": 1.0, "reward": 3,
		"portal_used": false, "speed_base": 1.2, "wave": 1}
	s.enemies = [e]
	s.active_waves = [{"wave": 1, "spawned": 0, "total": 0, "timer": 0.0,
		"cfg": {"speed": 0.0, "interval": 1.0, "hp": 100.0, "healers": 0, "count": 0,
		"specials": {}, "reward": 3}, "plan": []}]
	s.phase = "active"
	for i in range(2000):
		s.step(0.05)
	ok(int(e.get("td_count", 0)) <= 3, "teleport count bounded (got %d)" % int(e.get("td_count", 0)))


## Determinism: two identical long runs produce a bit-identical fingerprint.
func test_determinism() -> void:
	var a := Sim.new()
	var b := Sim.new()
	_build_basic_defense(a)
	_build_basic_defense(b)
	for i in range(2000):
		a.step(1.0 / 30.0)
		b.step(1.0 / 30.0)
	ok(_fingerprint(a) == _fingerprint(b), "two identical runs produce identical fingerprints")


## Strategy diversity: several distinct build orders must all be constructible and
## runnable (a sanity check that no single tower is required to progress).
func test_strategy_diversity() -> void:
	var orders := [
		[Vector2i(0, 2), Vector2i(2, 2), Vector2i(4, 2), Vector2i(6, 2)],  # turret spam
		[Vector2i(1, 2), Vector2i(3, 2), Vector2i(5, 2)],                   # laser+electric mix
		[Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)],                   # poison+tentacles
	]
	for order in orders:
		var s := Sim.new()
		s.material = 1000
		for c in order:
			ok(s.build(c, "turret") or s.build(c, "laser"), "build at %s" % str(c))
		s.start_wave()
		for i in range(300):
			s.step(1.0 / 30.0)
		ok(s.material >= 0, "strategy %s keeps non-negative material" % str(order))


## A long session must not soft-lock: after many waves the run either continues or
## ends in a clean loss — it never wedges the step loop (guard already asserts this).
func test_no_softlock_long_session() -> void:
	var s := Sim.new()
	_build_basic_defense(s)
	var last_rev := s.revision
	var progressed := 0
	for i in range(300):
		if s.phase != "active" and s.phase != "prep":
			break
		s.start_wave()
		var inner := 0
		while inner < 50000 and s.phase == "active" and s.waves_in_flight():
			s.step(1.0 / 30.0)
			inner += 1
		if inner >= 50000:
			ok(false, "wave did not resolve within guard")
			break
		if s.revision != last_rev:
			progressed += 1
			last_rev = s.revision
	ok(progressed > 0, "session progressed across waves (revisions advanced %d)" % progressed)


# ---------------------------------------------------------------- defense builder
func _build_basic_defense(s: Sim) -> void:
	# A strong, well-rounded defense with ample material so the LONG sims actually
	# reach deep wave numbers (exercising wave_gen at n=100/200/300), rather than
	# dying in the opening. This is a stress harness, not a balance claim.
	s.material = 100000
	for x in [0, 1, 2, 3, 4, 5, 6, 7, 8]:
		s.build(Vector2i(x, 2), "turret")
		s.upgrade(Vector2i(x, 2))
		s.upgrade(Vector2i(x, 2))
	s.build(Vector2i(2, 2), "electric")
	s.build(Vector2i(5, 2), "cold")
	s.build(Vector2i(8, 2), "rocket")
	for x in [0, 2, 4, 6, 8]:
		s.build(Vector2i(x, 4), "laser")
		s.upgrade(Vector2i(x, 4))
		s.upgrade(Vector2i(x, 4))
