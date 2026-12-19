extends SceneTree
## M2 integration tests — wires board_rules + chaos + tower_catalog/effects into
## scripts/sim.gd and verifies the end-to-end contracts.
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m2_integration_test.gd

const Sim := preload("res://scripts/sim.gd")
const Cat := preload("res://scripts/m2/tower_catalog.gd")
const Chaos := preload("res://scripts/m2/chaos.gd")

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

func _enemy(id: int, prog: float, hp: float, kind: String = "normal") -> Dictionary:
	var e := {"id": id, "progress": prog, "hp": hp, "max_hp": hp, "kind": kind, "poison": 0.0, "slow": 0.0}
	Chaos.configure(e)
	return e

## Build towers, freeze the route (speed 0) and place enemies, then return the sim.
func _armed(towers: Array, enemies: Array, speed: float = 0.0) -> RefCounted:
	var s = Sim.new()
	s.material = 100000
	for t in towers:
		s.build(t[0], t[1])
	s.phase = "active"
	# M6: waves are independent runtime entries. Freeze this one (nothing left to
	# spawn) and let the supplied enemies carry their own speed.
	for e in enemies:
		e["wave"] = 1
		e["speed_base"] = speed
	s.active_waves = [{"wave": 1, "spawned": enemies.size(), "total": enemies.size(),
		"timer": 0.0, "cfg": {"speed": speed, "interval": 1.0, "hp": 100.0, "healers": 0,
		"count": enemies.size(), "specials": {}, "reward": 3},
		"plan": []}]
	s.wave = 2
	s._last_started = 1
	s.enemies = enemies
	return s

func _run() -> void:
	test_campaign_pressure()
	test_roster_merge()
	test_new_towers_build_upgrade_sell()
	test_effects_wired_fire_cold_electric_roots_seeds()
	test_effects_wired_auras_economy()
	test_t04_cold_roots_do_not_slow()
	test_portal_preview_and_build()
	test_t05_t07_portal_motion()
	test_t06_two_portals_once()
	test_t08_merge()
	test_t09_split_inherits_portal()
	test_t10_parasite_reward()
	test_t11_conductor()
	test_t12_incubator_bounded()
	test_t13_recipe_lifecycle()
	test_f1_poison_through_new_attackers()
	test_f1_poison_does_not_change_m1()
	test_f2_recipe_lock_survives_extra_roots()
	test_f2_recipe_lock_save_roundtrip()
	test_t14_save_roundtrip()
	test_wave_director_introduces_traits()
	test_real_budget_win()
	print("m2_integration_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- roster
func test_roster_merge() -> void:
	var s = Sim.new()
	eq(s.TYPES.size(), 18, "full 18-tower roster")
	for id in ["turret", "laser", "tentacles", "poison", "expander", "slow"]:
		ok(s.TYPES.has(id), "M1 id present: " + id)
	for id in Cat.TYPES:
		ok(s.TYPES.has(id), "catalog id merged: " + id)
		eq(String(s.TYPES[id]["name"]), String(Cat.TYPES[id]["name"]), id + " name matches catalog")
		eq(int(s.TYPES[id]["cost"]), int(Cat.TYPES[id]["cost"]), id + " cost matches catalog")
		approx(float(s.TYPES[id]["range"]), float(Cat.TYPES[id]["range"]), id + " range matches catalog")
	for id in Cat.ATTACKERS:
		ok(s.ATTACKERS.has(id), "attacker merged: " + id)
	for id in Cat.MODIFIERS:
		ok(s.MODIFIERS.has(id), "modifier merged: " + id)
	eq(s.FACTIONS.size(), 6, "six factions exposed")
	for f in Cat.FACTIONS:
		ok(s.FACTIONS.has(f), "faction present: " + f)
		eq((s.FACTIONS[f] as Array).size(), 3, "faction has 3 ids: " + f)

func test_new_towers_build_upgrade_sell() -> void:
	var s = Sim.new()
	s.material = 100000
	var cells := {
		"rocket": Vector2i(0, 0), "link": Vector2i(1, 0), "curse": Vector2i(2, 0),
		"fire": Vector2i(3, 0), "cold": Vector2i(4, 0), "electric": Vector2i(5, 0),
		"haste": Vector2i(0, 1), "roots": Vector2i(1, 1), "seeds": Vector2i(2, 1),
		"collector": Vector2i(3, 1), "transmute": Vector2i(4, 1),
	}
	for id in cells:
		var c: Vector2i = cells[id]
		ok(s.build(c, id), "build " + id)
		ok(s.upgrade(c), "upgrade " + id)
		eq(int(s.towers[c]["level"]), 2, id + " level 2")
		ok(s.sell(c), "sell " + id)
	# portal needs a legal device cell (adjacent to the route centre).
	var probe = Sim.new()
	probe.material = 1000
	eq(probe.build_error(Vector2i(7, 2), "portal"), "", "build_error empty on a legal portal cell")
	ok(probe.build_error(Vector2i(0, 0), "portal") != "", "non-centre portal cell rejected")
	ok(s.build(Vector2i(7, 2), "portal"), "build portal on valid cell")

# ---------------------------------------------------------------- effects
func test_effects_wired_fire_cold_electric_roots_seeds() -> void:
	# fire: spawns a route zone that deals periodic damage.
	var s = _armed([[Vector2i(7, 2), "fire"]], [_enemy(1, 7.0, 100000.0)])
	for i in range(40):
		s.step(0.1)
	ok(s._fx.zones.size() > 0, "fire wired: zone created")
	ok(float(s.enemies[0]["hp"]) < 100000.0, "fire wired: zone damages")
	# cold: frostbite mark.
	s = _armed([[Vector2i(7, 2), "cold"]], [_enemy(1, 7.0, 100000.0)])
	for i in range(20):
		s.step(0.1)
	ok(float(s.enemies[0].get("frost", 0.0)) > 0.0, "cold wired: frostbite applied")
	approx(float(s.enemies[0]["slow"]), 0.0, "cold never slows")
	# electric: charge.
	s = _armed([[Vector2i(7, 2), "electric"]], [_enemy(1, 7.0, 100000.0)])
	for i in range(20):
		s.step(0.1)
	ok(float(s.enemies[0].get("charge", 0.0)) > 0.0, "electric wired: charge applied")
	# roots: self-centred damage zone.
	s = _armed([[Vector2i(7, 2), "roots"]], [_enemy(1, 7.0, 100000.0)])
	for i in range(20):
		s.step(0.1)
	ok(s._fx.zones.size() > 0, "roots wired: zone created")
	ok(float(s.enemies[0]["hp"]) < 100000.0, "roots wired: zone damages")
	# seeds: mine on the nearest path cell, triggers on pass.
	s = _armed([[Vector2i(7, 2), "seeds"]], [_enemy(1, 7.0, 100000.0)])
	s.step(0.1)
	ok(s._fx.mines.size() > 0, "seeds wired: mine placed without a target")
	for i in range(40):
		s.step(0.1)
	ok(float(s.enemies[0]["hp"]) < 100000.0, "seeds wired: mine damages a passing enemy")

func test_effects_wired_auras_economy() -> void:
	# haste boosts a neighbouring attacker's rate (>=1, capped).
	var s = Sim.new()
	s.material = 100000
	s.build(Vector2i(4, 2), "turret")
	approx(s._fx.rate(s, Vector2i(4, 2)), 1.0, "no haste baseline")
	s.build(Vector2i(4, 1), "haste")
	ok(s._fx.rate(s, Vector2i(4, 2)) > 1.0, "haste wired: rate boosted")
	# collector aura rewards a kill inside its zone.
	s = Sim.new()
	s.material = 100000
	s.build(Vector2i(7, 2), "collector")
	var near := _enemy(1, 7.0, 10.0)
	ok(s._fx.bonus_reward(s, near) > 0, "collector wired: bonus reward in zone")
	var far := _enemy(2, 0.0, 10.0)
	eq(s._fx.bonus_reward(s, far), 0, "collector: no reward outside zone")
	# transmute produces material over time (capped per wave).
	s = _armed([[Vector2i(1, 1), "transmute"]], [_enemy(1, 0.0, 100000.0)])
	var start: int = s.material
	for i in range(200):
		s.step(0.1)
	ok(s.material > start, "transmute wired: material produced")
	ok(s.material - start <= s._fx.TRANSMUTE_WAVE_CAP, "transmute wired: capped")

func test_t04_cold_roots_do_not_slow() -> void:
	var s = _armed([[Vector2i(6, 2), "cold"], [Vector2i(8, 2), "roots"], [Vector2i(7, 2), "fire"]],
		[_enemy(1, 7.0, 100000.0)])
	for i in range(20):
		s.step(0.1)
	approx(float(s.enemies[0]["slow"]), 0.0, "T04: cold/roots/fire do not reduce speed")

# ---------------------------------------------------------------- portal
func test_portal_preview_and_build() -> void:
	var s = Sim.new()
	s.material = 1000
	var pv: Dictionary = s.portal_preview(Vector2i(7, 2))
	ok(pv.has("entry") and pv.has("exit") and pv.has("error"), "preview shape entry/exit/error")
	eq(String(pv["error"]), "", "centre device valid")
	eq(int(pv["entry"]), 10, "preview entry index")
	eq(int(pv["exit"]), 4, "preview exit index")
	var bad: Dictionary = s.portal_preview(Vector2i(0, 0))
	ok(String(bad["error"]) != "", "far device preview reports error")
	ok(s.build(Vector2i(7, 2), "portal"), "portal builds on valid cell")
	eq(s.build_error(Vector2i(7, 2), "pokemon"), "Неизвестный тип башни", "unknown id error")
	# layout change invalidates the cache: a second (overlapping) portal is refused
	var second: Dictionary = s.portal_preview(Vector2i(8, 2))
	ok(not String(second["error"]).is_empty(), "overlapping second portal refused by board")

func test_t05_t07_portal_motion() -> void:
	# T05: enemy crosses the entry on a straight run -> teleported once.
	var s = _armed([], [_enemy(1, 9.9, 100.0)], 2.0)
	s._portals = [{"entry": 10, "exit": 4, "cell": Vector2i(7, 2)}]
	s._portal_rev = s.revision
	s.step(0.1)
	approx(float(s.enemies[0]["progress"]), 4.0, "T05: teleported back to the exit")
	eq(bool(s.enemies[0]["portal_used"]), true, "T05: portal_used flag set")
	# T07: a high-speed tick jumps past the entry cell in one step.
	var s2 = _armed([], [_enemy(1, 9.0, 100.0)], 100.0)
	s2._portals = [{"entry": 10, "exit": 4, "cell": Vector2i(7, 2)}]
	s2._portal_rev = s2.revision
	s2.step(0.1)
	approx(float(s2.enemies[0]["progress"]), 4.0, "T07: crossing detected despite the jump")
	eq(bool(s2.enemies[0]["portal_used"]), true, "T07: flag set on jumped crossing")

func test_t06_two_portals_once() -> void:
	var s = Sim.new()
	ok(s.build(Vector2i(3, 2), "portal"), "first portal built on real map")
	# The second loop must have a REAL entry anchor on the legacy straight route:
	# the two-portal rule can only be exercised by crossing it.
	var second: Vector2i = Vector2i(11, 2)
	ok(s.build(second, "portal"), "second non-overlapping portal built on real map")
	ok(s.start_wave(), "T06 starts wave with both portals installed")
	eq(int(s.portal_endpoints(second).get("entry", -1)), 14, "T06: the second portal has a real entry anchor")
	s.enemies = [_enemy(101, 5.9, 100.0)]
	s.enemies[0]["wave"] = 1
	s.step(0.1)
	approx(float(s.enemies[0]["progress"]), 0.0, "T06: real first entry reached and rewinds")
	eq(bool(s.enemies[0]["portal_used"]), true, "T06: flag set")
	# The enemy has already used a loop, so the SECOND anchor (entry 14, exit 8)
	# must not fire again: it keeps walking to 11.9 instead of jumping back to 8.
	s.enemies[0]["progress"] = 10.9
	s.step(1.0)
	approx(float(s.enemies[0]["progress"]), 11.9, "T06: second real portal ignored for same enemy")

# ---------------------------------------------------------------- chaos
func test_t08_merge() -> void:
	var a := _enemy(1, 1.0, 10.0, "merge")
	var b := _enemy(2, 1.2, 6.0, "merge")
	var s = _armed([], [a, b])
	s.step(0.1)
	eq(s.enemies.size(), 1, "T08: merge combines two")
	approx(float(s.enemies[0]["hp"]), 16.0, "T08: current health conserved (sum)")
	eq(int(s.enemies[0]["reward"]), 6, "T08: reward conserved (sum), no free material")

func test_t09_split_inherits_portal() -> void:
	var v := _enemy(1, 5.0, 0.0, "split")
	v["portal_used"] = true
	var s = _armed([], [v])
	s.step(0.1)
	eq(s.enemies.size(), 2, "T09: split spawns two children")
	for c in s.enemies:
		eq(String(c["kind"]), "normal", "T09: child is normal")
		eq(bool(c["portal_used"]), true, "T09: child inherits the portal flag")

func test_t10_parasite_reward() -> void:
	var normal := _enemy(1, 5.0, 0.0, "normal")
	var p1 := _enemy(2, 7.0, 50.0, "parasite")
	var p2 := _enemy(3, 7.2, 50.0, "parasite")
	var s = _armed([], [normal, p1, p2])
	var before: int = s.material
	s.step(0.1)
	# base reward 3, two living parasites -> penalty 2 -> +1, never negative
	eq(s.material - before, 1, "T10: parasite penalty applied while alive")
	eq(int(Chaos.settle_death(_enemy(9, 5.0, 0.0, "normal"), [_enemy(9, 5.0, 0.0, "normal")], Callable(self, "_noid"))), 3, "T10: no parasites -> full base reward")

func _noid() -> int:
	return 0

func test_t11_conductor() -> void:
	var c := _enemy(1, 5.0, 100.0, "conductor")
	var n1 := _enemy(2, 5.3, 100.0, "normal")
	var n2 := _enemy(3, 4.7, 100.0, "normal")
	var s = _armed([], [c, n1, n2])
	s._damage(c, 10.0)
	var total: float = (100.0 - float(c["hp"])) + (100.0 - float(n1["hp"])) + (100.0 - float(n2["hp"]))
	approx(total, 10.0, "T11: total damage preserved across the conductor")

func test_t12_incubator_bounded() -> void:
	var inc := _enemy(1, 5.0, 50.0, "incubator")
	var s = _armed([], [inc])
	# A wave's premises can end before the offspring reserve is spent (the wave
	# entry has nothing left to spawn), so the reserve is measured while the
	# incubator is still alive rather than after a fixed 20 s wall clock.
	var peak: int = 1
	for i in range(60):
		s.step(0.1)
		peak = maxi(peak, s.enemies.size())
		if s.enemies.size() >= 1 + Chaos.INCUBATOR_OFFSPRING:
			break
	eq(peak, 1 + Chaos.INCUBATOR_OFFSPRING, "T12: offspring reserve is finite")
	var reward_total := 0
	for c in s.enemies:
		reward_total += int(c.get("reward", 0))
	eq(reward_total, 3, "T12: no free economy from offspring")

# ---------------------------------------------------------------- recipe (T13)
func test_t13_recipe_lifecycle() -> void:
	var s = Sim.new()
	s.material = 100000
	var seeds := Vector2i(2, 2)
	var roots := Vector2i(3, 2)
	var collector := Vector2i(4, 2)
	ok(s.build(seeds, "seeds"), "seeds built (leader)")
	ok(s.build(roots, "roots"), "roots built")
	ok(s.build(collector, "collector"), "collector built")
	eq(s.recipe_cells(seeds).size(), 0, "recipe inactive at level I")
	for cell in [seeds, roots, collector]:
		s.upgrade(cell)
		s.upgrade(cell)
		eq(int(s.towers[cell]["level"]), 3, "member raised to III")
	eq(s.recipe_cells(seeds).size(), 3, "all-III linked set validates")
	ok(s.toggle_recipe(seeds), "recipe activated")
	ok(s.recipe_active(seeds), "leader reports active")
	ok(s.recipe_active(roots), "member (roots) reports active")
	ok(s.recipe_active(collector), "member (collector) reports active")
	# T13: selling a member deactivates the recipe and clears its members.
	ok(s.sell(roots), "sell the roots member")
	ok(not s.recipe_active(seeds), "recipe deactivated after member removed")
	ok(not s.recipe_active(collector), "no ghost recipe on the remaining member")

# ---------------------------------------------------------------- F1 regression
## F1: a poison modifier attached to a NEW attacker must apply poison on every
## real hit (direct, zone and mine), even when the enemy sits outside the poison
## tower's own cloud (reviewer repro: cold@(7,2), poison@(7,1), progress 6.0).
func test_f1_poison_through_new_attackers() -> void:
	var s = _armed([[Vector2i(7, 2), "cold"], [Vector2i(7, 1), "poison"]],
		[_enemy(1, 6.0, 100000.0)])
	ok(s.attach(Vector2i(7, 1), Vector2i(7, 2)), "F1: poison attaches to cold")
	ok(s.enemy_pos(6.0).distance_to(s._center(Vector2i(7, 1))) > s.tower_range(Vector2i(7, 1)),
		"F1: enemy is outside the poison cloud")
	for i in range(20):
		s.step(0.1)
	ok(float(s.enemies[0].get("poison", 0.0)) > 0.0, "F1: poison applied by a new DIRECT attacker (cold)")

	var f = _armed([[Vector2i(7, 2), "fire"], [Vector2i(7, 1), "poison"]],
		[_enemy(1, 6.0, 100000.0)])
	ok(f.attach(Vector2i(7, 1), Vector2i(7, 2)), "F1: poison attaches to fire")
	for i in range(30):
		f.step(0.1)
	ok(f._fx.zones.size() > 0, "F1: fire zone created")
	ok(float(f.enemies[0].get("poison", 0.0)) > 0.0, "F1: poison applied by a ZONE hit (fire)")

	var r = _armed([[Vector2i(7, 2), "roots"], [Vector2i(7, 1), "poison"]],
		[_enemy(1, 6.0, 100000.0)])
	ok(r.attach(Vector2i(7, 1), Vector2i(7, 2)), "F1: poison attaches to roots")
	for i in range(20):
		r.step(0.1)
	ok(r._fx.zones.size() > 0, "F1: roots zone created")
	ok(float(r.enemies[0].get("poison", 0.0)) > 0.0, "F1: poison applied by a ZONE hit (roots)")

	var m = _armed([[Vector2i(7, 2), "seeds"], [Vector2i(6, 1), "poison"]],
		[_enemy(1, 7.0, 100000.0)])
	ok(m.attach(Vector2i(6, 1), Vector2i(7, 2)), "F1: poison attaches to seeds")
	m.step(0.1)
	ok(m._fx.mines.size() > 0, "F1: mine placed")
	for i in range(5):
		m.step(0.1)
	ok(m._fx.mines.size() == 0, "F1: mine spent on the passing enemy")
	ok(float(m.enemies[0].get("poison", 0.0)) > 0.0, "F1: poison applied by a MINE hit (seeds)")

## F1 must not alter the unaffected M1 poison path (or unbounded it).
func test_f1_poison_does_not_change_m1() -> void:
	var s = _armed([[Vector2i(7, 2), "turret"]], [_enemy(1, 7.0, 100000.0)])
	for i in range(20):
		s.step(0.1)
	eq(float(s.enemies[0].get("poison", 0.0)), 0.0, "M1: a plain turret never applies poison")
	var s2 = _armed([[Vector2i(7, 2), "turret"], [Vector2i(7, 1), "poison"]],
		[_enemy(1, 7.0, 100000.0)])
	ok(s2.attach(Vector2i(7, 1), Vector2i(7, 2)), "M1: poison attaches to turret")
	for i in range(20):
		s2.step(0.1)
	ok(float(s2.enemies[0].get("poison", 0.0)) > 0.0, "M1: attached poison still poisons the host's hits")
	ok(float(s2.enemies[0].get("poison", 0.0)) <= s2.POISON_MAX + 1e-4, "M1: poison stays bounded")

# ---------------------------------------------------------------- F2 regression
## F2: adding another level-III roots shifts the deterministic canonical pick, but
## the recipe's locked members must stay valid on their own merits.
func test_f2_recipe_lock_survives_extra_roots() -> void:
	var s = Sim.new()
	s.material = 100000
	var seeds := Vector2i(3, 2)
	var roots := Vector2i(4, 2)
	var collector := Vector2i(5, 2)
	for cell in [seeds, roots, collector]:
		var id := "seeds" if cell == seeds else ("roots" if cell == roots else "collector")
		ok(s.build(cell, id), "F2 build " + id)
		s.upgrade(cell)
		s.upgrade(cell)
	ok(s.toggle_recipe(seeds), "F2 recipe activated")
	ok(s.recipe_active(roots), "F2 locked roots active before the shift")
	# A second level-III roots that sorts lower (y then x) changes recipe_cells().
	ok(s.build(Vector2i(3, 1), "roots"), "F2 extra roots built")
	s.upgrade(Vector2i(3, 1))
	s.upgrade(Vector2i(3, 1))
	eq(int(s.towers[Vector2i(3, 1)]["level"]), 3, "F2 extra roots is level III")
	eq(s.recipe_cells(seeds)[1], Vector2i(3, 1), "F2 canonical pick shifted to the new roots")
	ok(s.recipe_active(seeds), "F2 leader stays active despite the canonical shift")
	ok(s.recipe_active(roots), "F2 original roots stays active despite the canonical shift")
	ok(s.recipe_active(collector), "F2 collector stays active despite the canonical shift")

## F2: the exact locked members survive save/load; legacy saves stay readable.
func test_f2_recipe_lock_save_roundtrip() -> void:
	var s = Sim.new()
	s.material = 100000
	var seeds := Vector2i(3, 2)
	var roots := Vector2i(4, 2)
	var collector := Vector2i(5, 2)
	for cell in [seeds, roots, collector]:
		var id := "seeds" if cell == seeds else ("roots" if cell == roots else "collector")
		s.build(cell, id)
		s.upgrade(cell)
		s.upgrade(cell)
	s.toggle_recipe(seeds)
	# Add the shifting roots, then save: the lock must persist verbatim.
	s.build(Vector2i(3, 1), "roots")
	s.upgrade(Vector2i(3, 1))
	s.upgrade(Vector2i(3, 1))
	var rt = JSON.parse_string(JSON.stringify(s.checkpoint()))
	var s2 = Sim.new()
	ok(s2.restore(rt), "F2 save restores")
	ok(s2.recipe_active(roots), "F2 exact locked roots preserved through save/load")
	ok(s2.recipe_active(collector), "F2 collector preserved through save/load")
	ok(s2.recipe_active(seeds), "F2 leader preserved through save/load")
	# Selling a locked member invalidates; no ghost on the survivors.
	ok(s2.sell(roots), "F2 sell the locked roots")
	ok(not s2.recipe_active(seeds), "F2 recipe deactivates when a locked member is sold")
	ok(not s2.recipe_active(collector), "F2 no ghost recipe on the remaining member")
	# Backward compat: an old save without "members" falls back to the canonical set.
	var legacy: Dictionary = rt.duplicate(true)
	for rec in legacy["recipes"]:
		rec.erase("members")
	var s3 = Sim.new()
	ok(s3.restore(legacy), "F2 legacy save restores")
	ok(s3.recipe_active(seeds), "F2 legacy leader activates via the canonical fallback")

# ---------------------------------------------------------------- saves (T14)
func test_t14_save_roundtrip() -> void:
	var s = Sim.new()
	s.material = 100000
	s.build(Vector2i(7, 2), "portal")
	s.build(Vector2i(6, 2), "fire")
	s.build(Vector2i(2, 2), "seeds")
	s.build(Vector2i(3, 2), "roots")
	s.build(Vector2i(4, 2), "collector")
	s.build(Vector2i(4, 4), "cold")
	s.upgrade(Vector2i(2, 2))
	s.wave = 4
	var data: Dictionary = s.checkpoint()
	var rt = JSON.parse_string(JSON.stringify(data))
	var s2 = Sim.new()
	ok(s2.restore(rt), "T14: checkpoint restores")
	eq(s2.wave, 4, "T14: wave restored")
	eq(s2.towers.size(), s.towers.size(), "T14: tower count restored")
	eq(s2.towers[Vector2i(2, 2)]["level"], 2, "T14: level restored")
	eq(String(s2.towers[Vector2i(7, 2)]["id"]), "portal", "T14: portal restored")
	s2._ensure_portals()
	eq(s2._portals.size(), 1, "T14: restored portal rebuilt & validated")
	# Corrupt portal placement must be rejected on restore.
	var bad: Dictionary = rt.duplicate(true)
	bad["towers"].append({"x": 0, "y": 0, "id": "portal", "level": 1})
	ok(not s2.restore(bad), "T14: invalid portal placement rejected on restore")

# ---------------------------------------------------------------- director
func test_wave_director_introduces_traits() -> void:
	var seen: Dictionary = {}
	for w in range(1, Sim.WAVES_OPENING.size() + 1):
		for k in (Sim.WAVES_OPENING[w - 1].get("specials", {}) as Dictionary):
			seen[String(k)] = true
		if int(Sim.WAVES_OPENING[w - 1].get("healers", 0)) > 0:
			seen["healer"] = true
	seen["normal"] = true
	for want in ["normal", "healer", "merge", "split", "parasite", "incubator", "conductor", "agitator"]:
		ok(seen.has(want), "director introduces trait: " + want)
	eq(Sim.WAVES_OPENING.size(), 10, "the hand-tuned opening has ten waves")
	# Waves 1-5 keep the M1 balance (no specials beyond healers).
	for w in range(5):
		eq((Sim.WAVES_OPENING[w].get("specials", {}) as Dictionary).size(), 0, "wave %d keeps M1 balance" % (w + 1))
	# M6: the progression is ENDLESS — wave 11+ is generated, not capped.
	var gen = Sim.new()
	ok(gen.wave_config(11)["count"] > 0, "endless: wave 11 exists")
	ok(float(gen.wave_config(300)["hp"]) > float(gen.wave_config(299)["hp"]), "endless: health still grows at 300")
	ok(int(gen.wave_config(200)["count"]) > 0, "endless: wave 200 is populated")

# ---------------------------------------------------------------- win path
func test_real_budget_win() -> void:
	# A genuine winning path from START_MATERIAL with no injected currency.
	# Two M1 combo clusters (tentacles + poison + expander) carry the DPS, a
	# turret wall fills in, then the portal + fire M2 towers as income arrives.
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
				break   # wait for wave income
			idx += 1     # permanently invalid for this board -> skip
		for a in links:
			s.attach(a[0], a[1])
		if not s.start_wave():
			break
		var ticks := 0
		# Endless mode: the waves keep coming, so the scenario plays exactly ten
		# waves and then judges the run (M6 removed the artificial "win").
		while s.waves_in_flight() and s.phase != "loss" and ticks < 60000:
			s.step(1.0 / 60.0)
			ticks += 1
		if s.phase == "loss" or s.waves_in_flight():
			break
	ok(s.wave == 11 and not s.waves_in_flight() and s.enemies.is_empty(), "all ten waves finished")
	eq(s.phase != "loss", true, "real budget: cleared all ten waves")
	ok(s.integrity > 0, "real budget: survived with integrity remaining")
	var used_portal := false
	var used_new := false
	for c in s.towers:
		var id := String(s.towers[c]["id"])
		if id == "portal":
			used_portal = true
		if Cat.TYPES.has(id):
			used_new = true
	ok(used_portal, "real budget: a portal was built")
	ok(used_new, "real budget: at least one new tower was built")

func _crowd_hit(kind: String, count: int, wave: int, mode: String) -> float:
	var group := []
	for i in count:
		group.append(_enemy(i+1,7.0,1000.0))
	var s = _armed([[Vector2i(7,2),kind]],group)
	s.mode = mode
	s._last_started = wave
	s.step(0.1)
	s.step(0.1)
	return 1000.0 - float(group[0].hp)

func test_campaign_pressure() -> void:
	for kind in ["roots","tentacles"]:
		var base := _crowd_hit(kind,10,40,"endless")
		var late := _crowd_hit(kind,10,40,"campaign")
		approx(_crowd_hit(kind,10,10,"campaign"),base,kind+" opening")
		approx(_crowd_hit(kind,5,40,"campaign"),base,kind+" small group")
		ok(late < base and late*10 > base*5,kind+" crowd still takes more total damage")
	for mode in ["campaign","endless"]:
		var e := _enemy(1,4.0,1000.0)
		var s = _armed([], [e], 1.0)
		s.mode = mode
		e.wave = 40
		e.frozen = 5.0
		for i in 20:
			s._update_enemies(0.1)
		ok((e.progress > 4.0) == (mode == "campaign"),mode+" long freeze resistance")
