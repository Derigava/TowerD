extends SceneTree
## Headless tests for scripts/m2/chaos.gd (M2 chaos traits module).
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m2_chaos_test.gd

const Chaos := preload("res://scripts/m2/chaos.gd")

var _pass: int = 0
var _fail: int = 0

func _initialize() -> void:
	call_deferred("_run")

# ---------------------------------------------------------------- harness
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

# A configured enemy. The position callable takes the ENEMY (M6 contract: a fork
# enemy must be measured on its own arm), so the double reads its `progress`.
func _enemy(id: int, prog: float, hp: float, max_hp: float, kind: String,
		reward: int = 3, portal: bool = false) -> Dictionary:
	var e := {
		"id": id, "progress": prog, "hp": hp, "max_hp": max_hp, "kind": kind,
		"reward": reward, "speed_mult": 1.0, "portal_used": portal,
	}
	Chaos.configure(e)
	return e

func _posf() -> Callable:
	return func(e: Dictionary) -> Vector2: return Vector2(float(e.get("progress", 0.0)), 0.0)

func _nextid(counter: Array) -> Callable:
	return func() -> int:
		counter[0] += 1
		return counter[0]

# ---------------------------------------------------------------- driver
func _run() -> void:
	test_names()
	test_configure_defaults()
	test_tick_guards()
	test_healer_heals_wounded_ally()
	test_healer_respects_max_and_radius()
	test_healer_interval()
	test_merge_conserves_health_and_reward()
	test_merge_requires_both_merge_kind()
	test_merge_distance_gate()
	test_parasite_penalty_bounded()
	test_settle_death_removes_enemy()
	test_split_conserves_budget_and_inherits_portal()
	test_conductor_distributes_and_conserves()
	test_conductor_no_neighbors_takes_full()
	test_conductor_no_recursion()
	test_agitator_boost_and_decay()
	test_agitator_no_infinite_accumulation()
	test_incubator_bounded_offspring()
	test_tick_mixed_no_crash()

	print("m2_chaos_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- tests
func test_names() -> void:
	for k in ["normal", "healer", "merge", "split", "parasite", "incubator", "conductor", "agitator"]:
		ok(Chaos.NAMES.has(k), "NAMES has " + k)
		ok((Chaos.NAMES[k] as String).length() > 0, k + " has a label")
	eq(Chaos.NAMES.size(), 8, "eight chaos kinds")

func test_configure_defaults() -> void:
	var e := {"id": 1, "progress": 0.0, "hp": 5.0, "max_hp": 5.0, "kind": "normal"}
	Chaos.configure(e)
	eq(int(e["reward"]), 3, "default reward budget is 3")
	approx(float(e["speed_mult"]), 1.0, "default speed_mult is 1")
	eq(bool(e["portal_used"]), false, "default portal_used is false")
	var e2 := {"id": 2, "progress": 0.0, "hp": 1.0, "max_hp": 1.0, "kind": "normal",
		"reward": 7, "speed_mult": 2.0, "portal_used": true}
	Chaos.configure(e2)
	eq(int(e2["reward"]), 7, "configure keeps existing reward")
	approx(float(e2["speed_mult"]), 2.0, "configure keeps existing speed")
	eq(bool(e2["portal_used"]), true, "configure keeps existing portal flag")

func test_tick_guards() -> void:
	var empty: Array = []
	Chaos.tick(empty, 0.1, _posf(), _nextid([0]))
	eq(empty.size(), 0, "tick on empty list is safe")
	var e := _enemy(1, 0.0, 10.0, 10.0, "healer")
	var l := [e]
	Chaos.tick(l, 0.0, _posf(), _nextid([0]))
	eq(l.size(), 1, "tick with non-positive dt is a no-op")

func test_healer_heals_wounded_ally() -> void:
	var h := _enemy(1, 0.0, 20.0, 20.0, "healer")
	var w := _enemy(2, 1.0, 10.0, 20.0, "normal")
	var l := [h, w]
	Chaos.tick(l, 1.0, _posf(), _nextid([0]))
	approx(float(w["hp"]), 14.0, "healer heals a wounded ally")
	approx(float(h["hp"]), 20.0, "healer does not heal itself")

func test_healer_respects_max_and_radius() -> void:
	var h := _enemy(1, 0.0, 20.0, 20.0, "healer")
	var near := _enemy(2, 0.5, 19.0, 20.0, "normal")
	var far := _enemy(3, 10.0, 5.0, 20.0, "normal")
	var l := [h, near, far]
	Chaos.tick(l, 1.0, _posf(), _nextid([0]))
	approx(float(near["hp"]), 20.0, "heal is clamped to max hp")
	approx(float(far["hp"]), 5.0, "healer ignores an ally outside radius")

func test_healer_interval() -> void:
	var h := _enemy(1, 0.0, 20.0, 20.0, "healer")
	var w := _enemy(2, 0.5, 1.0, 100.0, "normal")
	var l := [h, w]
	Chaos.tick(l, 0.1, _posf(), _nextid([0]))
	approx(float(w["hp"]), 5.0, "first heal fires immediately")
	Chaos.tick(l, 0.1, _posf(), _nextid([0]))
	approx(float(w["hp"]), 5.0, "no heal before the interval elapses")
	Chaos.tick(l, 1.5, _posf(), _nextid([0]))
	approx(float(w["hp"]), 9.0, "heal fires again after the interval")

func test_merge_conserves_health_and_reward() -> void:
	var a := _enemy(1, 0.0, 10.0, 20.0, "merge", 3, false)
	var b := _enemy(2, 0.4, 6.0, 12.0, "merge", 5, true)
	var l := [a, b]
	Chaos.tick(l, 0.1, _posf(), _nextid([100]))
	eq(l.size(), 1, "two merge enemies become one")
	var m = l[0]
	approx(float(m["hp"]), 16.0, "merge conserves current health")
	approx(float(m["max_hp"]), 32.0, "merge sums max health")
	eq(int(m["reward"]), 8, "merge sums reward (no free material)")
	eq(bool(m["portal_used"]), true, "merge inherits the portal flag")

func test_merge_requires_both_merge_kind() -> void:
	var a := _enemy(1, 0.0, 10.0, 20.0, "merge")
	var b := _enemy(2, 0.1, 10.0, 20.0, "normal")
	var l := [a, b]
	Chaos.tick(l, 0.1, _posf(), _nextid([0]))
	eq(l.size(), 2, "a non-merge neighbour does not merge")

func test_merge_distance_gate() -> void:
	var a := _enemy(1, 0.0, 10.0, 20.0, "merge")
	var b := _enemy(2, 5.0, 6.0, 12.0, "merge")
	var l := [a, b]
	Chaos.tick(l, 0.1, _posf(), _nextid([100]))
	eq(l.size(), 2, "distant merge enemies stay separate")

func test_parasite_penalty_bounded() -> void:
	var v0 := _enemy(1, 0.0, 5.0, 10.0, "normal", 3)
	eq(Chaos.settle_death(v0, [v0], _nextid([0])), 3, "base reward without parasites")
	var v1 := _enemy(2, 0.0, 5.0, 10.0, "normal", 3)
	var p1 := _enemy(3, 0.0, 5.0, 5.0, "parasite")
	eq(Chaos.settle_death(v1, [v1, p1], _nextid([0])), 2, "one parasite costs 1")
	var v3 := _enemy(4, 0.0, 5.0, 10.0, "normal", 3)
	var l3 := [v3, _enemy(5, 0.0, 5.0, 5.0, "parasite"),
		_enemy(6, 0.0, 5.0, 5.0, "parasite"), _enemy(7, 0.0, 5.0, 5.0, "parasite")]
	eq(Chaos.settle_death(v3, l3, _nextid([0])), 1, "parasite penalty is clamped to 2")
	var v4 := _enemy(8, 0.0, 5.0, 10.0, "normal", 1)
	var lz := [v4, _enemy(9, 0.0, 5.0, 5.0, "parasite"), _enemy(10, 0.0, 5.0, 5.0, "parasite")]
	eq(Chaos.settle_death(v4, lz, _nextid([0])), 0, "reward never drops below zero")

func test_settle_death_removes_enemy() -> void:
	var v := _enemy(1, 0.0, 0.0, 10.0, "normal", 3)
	var l := [v]
	eq(Chaos.settle_death(v, l, _nextid([0])), 3, "returns the base reward")
	eq(l.size(), 0, "the dead enemy is removed from the list")

func test_split_conserves_budget_and_inherits_portal() -> void:
	var s := _enemy(1, 2.0, 0.0, 20.0, "split", 3, true)
	var l := [s]
	var r: int = Chaos.settle_death(s, l, _nextid([100]))
	eq(l.size(), 2, "split spawns two creatures")
	eq(r, 1, "parent returns the conserved remainder")
	var total: int = r
	var hp_budget := 0.0
	for c in l:
		eq(String(c["kind"]), "normal", "child is a normal creature")
		ok(bool(c["portal_used"]), "child inherits the portal flag")
		approx(float(c["progress"]), 2.0, "child inherits progress")
		total += int(c["reward"])
		hp_budget += float(c["max_hp"])
	eq(total, 3, "split conserves the total reward budget")
	ok(hp_budget <= 20.0 + 1e-4, "split does not create extra mass")

func test_conductor_distributes_and_conserves() -> void:
	var c := _enemy(1, 1.0, 100.0, 100.0, "conductor")
	var n1 := _enemy(2, 1.4, 100.0, 100.0, "normal")
	var n2 := _enemy(3, 0.6, 100.0, 100.0, "normal")
	var l := [c, n1, n2]
	Chaos.hurt(c, 10.0, l, _posf())
	var delta := (100.0 - float(c["hp"])) + (100.0 - float(n1["hp"])) + (100.0 - float(n2["hp"]))
	approx(delta, 10.0, "total damage is preserved across the conductor")
	ok(float(c["hp"]) < 100.0, "conductor takes a share")
	ok(float(n1["hp"]) < 100.0 and float(n2["hp"]) < 100.0, "neighbours take shares")

func test_conductor_no_neighbors_takes_full() -> void:
	var c := _enemy(1, 1.0, 100.0, 100.0, "conductor")
	var l := [c]
	Chaos.hurt(c, 10.0, l, _posf())
	approx(float(c["hp"]), 90.0, "a lone conductor takes the full hit")

func test_conductor_no_recursion() -> void:
	var c1 := _enemy(1, 1.0, 100.0, 100.0, "conductor")
	var c2 := _enemy(2, 1.4, 100.0, 100.0, "conductor")
	var l := [c1, c2]
	Chaos.hurt(c1, 10.0, l, _posf())
	var total := (100.0 - float(c1["hp"])) + (100.0 - float(c2["hp"]))
	approx(total, 10.0, "no recursive transfer: damage applied exactly once")
	ok(float(c2["hp"]) >= 90.0 - 1e-4, "a neighbour conductor is not redistributed again")

func test_agitator_boost_and_decay() -> void:
	var a := _enemy(1, 1.0, 50.0, 50.0, "agitator")
	var t := _enemy(2, 1.2, 50.0, 50.0, "normal")
	var l := [a, t]
	Chaos.tick(l, 0.1, _posf(), _nextid([0]))
	ok(float(t["speed_mult"]) > 1.0, "agitator boosts a neighbour's speed")
	ok(float(t["speed_mult"]) <= Chaos.AGITATOR_MAX_MULT + 1e-4, "boost is capped")
	l.erase(a)
	for i in range(60):
		Chaos.tick(l, 0.1, _posf(), _nextid([0]))
	approx(float(t["speed_mult"]), 1.0, "boost decays back to base after its duration")

func test_agitator_no_infinite_accumulation() -> void:
	var a := _enemy(1, 1.0, 50.0, 50.0, "agitator")
	var t := _enemy(2, 1.2, 50.0, 50.0, "normal")
	var l := [a, t]
	var peak := 0.0
	for i in range(200):
		Chaos.tick(l, 0.1, _posf(), _nextid([0]))
		peak = maxf(peak, float(t["speed_mult"]))
	ok(peak <= Chaos.AGITATOR_MAX_MULT + 1e-4, "speed never accumulates past the cap")

func test_incubator_bounded_offspring() -> void:
	var inc := _enemy(1, 0.0, 50.0, 50.0, "incubator")
	var l := [inc]
	var nextv := _nextid([0])
	for i in range(200):
		Chaos.tick(l, 0.1, _posf(), nextv)
	eq(l.size(), 1 + Chaos.INCUBATOR_OFFSPRING, "offspring reserve is finite")
	var total_reward := 0
	for c in l:
		total_reward += int(c.get("reward", 0))
	eq(total_reward, 3, "offspring do not add free economy")
	for c in l:
		if String(c["kind"]) == "normal":
			eq(bool(c["portal_used"]), bool(inc["portal_used"]), "child inherits the portal flag")

func test_tick_mixed_no_crash() -> void:
	var l := [
		_enemy(1, 0.0, 20.0, 20.0, "healer"),
		_enemy(2, 0.5, 10.0, 20.0, "normal"),
		_enemy(3, 1.0, 20.0, 20.0, "merge"),
		_enemy(4, 1.2, 15.0, 20.0, "merge"),
		_enemy(5, 2.0, 30.0, 30.0, "incubator"),
		_enemy(6, 2.5, 30.0, 30.0, "agitator"),
		_enemy(7, 3.0, 30.0, 30.0, "conductor"),
		_enemy(8, 3.1, 30.0, 30.0, "parasite"),
	]
	var before := l.size()
	Chaos.tick(l, 0.1, _posf(), _nextid([1000]))
	ok(l.size() >= before - 1 and l.size() <= before + 2, "bounded structural change")
	ok(true, "mixed tick did not crash")
