extends SceneTree
## Hotfix 1.0.1 gameplay regression suite (docs/hotfix-1.0.1.md, §«Игровая логика»).
##
## Reproduces the player reports on a *playable* match driven ONLY through the
## public API (build / attach / upgrade / toggle_recipe / start_wave / step):
##   * «много атак никак не проявляется» -> every attacking kind must show both a
##     real damage/status fact AND a readable event in the shared `sim.shots`
##     contract (from/to in grid units, kind, ttl, optional radius).
##   * «временная петля не работает» -> an actual transfer emits a `portal` event
##     (entry -> exit), and the built loop exposes `portal_endpoints(cell)`.
##   * «комбо не работает» -> the ordinary modifier combo and the Roots-Collectors
##     recipe are reachable with money EARNED in the match (no injected tower /
##     link / portal lists, no injected budget) and the sprout emits `recipe_roots`.
##   * the new event stream is BOUNDED (never grows past Sim.MAX_SHOTS).
##
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/hotfix_gameplay_test.gd

const Sim := preload("res://scripts/sim.gd")

const FIXED_DT := 1.0 / 60.0
const ATTACKERS: Array = ["turret", "laser", "tentacles", "poison", "rocket",
	"curse", "fire", "cold", "electric", "roots", "seeds"]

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

# ---------------------------------------------------------------- helpers
## Step the running wave to its end (prep/win/loss), noting one frame at a time so
## transient events (ttl ~0.09 s) are observed rather than missed between frames.
func _play_wave(s, kinds: Dictionary, peak: Array) -> int:
	var guard := 0
	while s.phase == "active" and s.waves_in_flight() and guard < 60000:
		s.step(FIXED_DT)
		for sh in s.shots:
			kinds[String(sh["kind"])] = true
		if peak.size() > 0:
			peak[0] = maxi(int(peak[0]), s.shots.size())
		guard += 1
	return guard

## True when at least one living enemy carries damage or a status right now.
func _some_enemy_hurt(s) -> bool:
	for e in s.enemies:
		if float(e.get("hp", 0.0)) < float(e.get("max_hp", 0.0)) - 1e-4:
			return true
		if float(e.get("poison", 0.0)) > 0.0 or float(e.get("frost", 0.0)) > 0.0 \
				or float(e.get("curse", 0.0)) > 0.0 or float(e.get("charge", 0.0)) > 0.0:
			return true
	return false

## Kills observed this wave = enemies seen minus enemies still alive at the end.
func _run_match_for_attacker(id: String) -> Dictionary:
	var s = Sim.new()
	ok(s.build(Vector2i(7, 2), id), "build %s" % id)
	s.start_wave()
	var kinds: Dictionary = {}
	var peak: Array = [0]
	var seen: Dictionary = {}
	var hurt := false
	var guard := 0
	while s.phase == "active" and s.waves_in_flight() and guard < 60000:
		s.step(FIXED_DT)
		for sh in s.shots:
			kinds[String(sh["kind"])] = true
		peak[0] = maxi(int(peak[0]), s.shots.size())
		for e in s.enemies:
			seen[int(e["id"])] = true
			if float(e["hp"]) < float(e["max_hp"]) - 1e-4:
				hurt = true
		guard += 1
	return {"kinds": kinds, "kills": seen.size() - s.enemies.size(), "hurt": hurt, "peak": peak[0]}

# ---------------------------------------------------------------- tests
func _run() -> void:
	print("hotfix_gameplay_test: reproducing player reports on a public playable match...")
	test_attacker_event_and_damage_coverage()
	test_ordinary_combo_reachable_with_earned_money()
	test_portal_transfer_event_and_endpoints()
	test_roots_collectors_reachable_with_earned_money()
	test_events_bounded_and_contract()
	print("hotfix_gameplay_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

## (1) Every attacking kind must produce an observable fact (damage) AND a readable
## event with the ids named in the doc: rocket/curse/fire/cold/electric/roots/seeds
## plus the M1 ids.
func test_attacker_event_and_damage_coverage() -> void:
	for id in ATTACKERS:
		var r: Dictionary = _run_match_for_attacker(id)
		var kinds: Dictionary = r["kinds"]
		ok(int(r["kills"]) > 0, "%s deals real damage (kills=%d)" % [id, int(r["kills"])])
		ok(bool(r["hurt"]), "%s leaves an observable damage/status fact" % id)
		ok(kinds.has(id), "%s emits a readable '%s' event" % [id, id])

## (2) The ordinary combo (a modifier attached to an attacker) is reachable with
## money earned by playing — no injected towers, links or budget.
func test_ordinary_combo_reachable_with_earned_money() -> void:
	var s = Sim.new()
	# Wave 1 with a single turret only: this is the money the combo is bought with.
	ok(s.build(Vector2i(5, 2), "turret"), "seed turret for wave 1")
	var start_material: int = s.material
	ok(s.start_wave(), "start wave 1")
	var earned_kinds: Dictionary = {}
	_play_wave(s, earned_kinds, [])
	var earned: int = s.material
	ok(earned > start_material - int(s.TYPES["turret"]["cost"]), "wave 1 earned material (%d)" % earned)
	# Buy the modifier from EARNED money only.
	var poison_cell := Vector2i(6, 2)
	ok(s.material >= int(s.TYPES["poison"]["cost"]), "afford poison from earned material")
	ok(s.build(poison_cell, "poison"), "build poison modifier")
	ok(s.attach(poison_cell, Vector2i(5, 2)), "attach poison to the turret (ordinary combo)")
	# Wave 2: the combo must actually apply poison as a readable status fact.
	ok(s.start_wave(), "start wave 2")
	var kinds: Dictionary = {}
	var poisoned := false
	var guard := 0
	while s.phase == "active" and s.waves_in_flight() and guard < 60000:
		s.step(FIXED_DT)
		for sh in s.shots:
			kinds[String(sh["kind"])] = true
		for e in s.enemies:
			if float(e.get("poison", 0.0)) > 0.0:
				poisoned = true
		guard += 1
	ok(poisoned, "combo applies poison (observable status)")
	ok(kinds.has("turret"), "combo still shows the host's shot event")

## (3) A built temporal loop transfers an enemy for real and reports it; the built
## anchors are exposed by portal_endpoints() without touching internal lists.
func test_portal_transfer_event_and_endpoints() -> void:
	var s = Sim.new()
	var cell := Vector2i(7, 2)
	var pv: Dictionary = s.portal_preview(cell)
	ok(String(pv.get("error", "")) == "", "portal preview valid on empty cell")
	eq(int(pv.get("entry", -1)), 10, "preview entry index")
	eq(int(pv.get("exit", -1)), 4, "preview exit index")
	ok(s.build(cell, "portal"), "build the temporal loop (public build)")
	ok(s.has_method("portal_endpoints"), "sim exposes portal_endpoints(cell)")
	var pe: Dictionary = s.portal_endpoints(cell)
	ok(String(pe.get("error", "")) == "", "built loop endpoints valid")
	eq(int(pe.get("entry", -1)), int(pv.get("entry", -2)), "endpoints entry matches preview")
	eq(int(pe.get("exit", -1)), int(pv.get("exit", -2)), "endpoints exit matches preview")
	var none: Dictionary = s.portal_endpoints(Vector2i(0, 0))
	ok(String(none.get("error", "")).length() > 0, "portal_endpoints reports error off-loop")
	ok(none.has("entry") and none.has("exit") and none.has("error"), "endpoints keeps contract shape")
	# Run a real wave: an actual transfer must emit a `portal` event (entry -> exit).
	ok(s.start_wave(), "start wave with the loop")
	var portal_event: Dictionary = {}
	var guard := 0
	while s.phase == "active" and s.waves_in_flight() and guard < 60000 and portal_event.is_empty():
		s.step(FIXED_DT)
		for sh in s.shots:
			if String(sh["kind"]) == "portal":
				portal_event = sh
				break
		guard += 1
	ok(not portal_event.is_empty(), "an actual transfer emits a 'portal' event")
	if not portal_event.is_empty():
		var from: Vector2 = portal_event["from"]
		var to: Vector2 = portal_event["to"]
		ok(from != to, "portal event runs entry -> exit (from != to)")
		ok(float(portal_event["ttl"]) > 0.0, "portal event carries a positive ttl")

## (4) Roots-Collectors is reachable with EARNED money and activates; a triggered
## seed sprouts a roots zone and emits `recipe_roots`.
func test_roots_collectors_reachable_with_earned_money() -> void:
	var seeds := Vector2i(6, 4)
	var roots := Vector2i(7, 4)
	var collector := Vector2i(8, 4)
	# Priority build plan; every entry is bought from earned income only.
	var plan: Array = [
		[Vector2i(5, 2), "tentacles"], [Vector2i(4, 2), "poison"], [Vector2i(5, 1), "expander"],
		[Vector2i(9, 2), "tentacles"], [Vector2i(10, 2), "poison"], [Vector2i(9, 1), "expander"],
		[seeds, "seeds"], [roots, "roots"], [collector, "collector"],
		[Vector2i(2, 2), "turret"], [Vector2i(12, 2), "turret"],
	]
	var links: Array = [
		[Vector2i(4, 2), Vector2i(5, 2)], [Vector2i(5, 1), Vector2i(5, 2)],
		[Vector2i(10, 2), Vector2i(9, 2)], [Vector2i(9, 1), Vector2i(9, 2)],
	]
	var s = Sim.new()
	var idx := 0
	var guard := 0
	var activated := false
	var kinds: Dictionary = {}
	var peak: Array = [0]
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
		# Level the three members toward III (their upgrades cost earned income).
		var progressed := true
		while progressed:
			progressed = false
			for c in [seeds, roots, collector]:
				if s.towers.has(c) and int(s.towers[c]["level"]) < 3 and s.material >= s.upgrade_cost(c):
					s.upgrade(c)
					progressed = true
					break
		if s.recipe_cells(seeds).size() == 3 and not s.recipe_active(roots):
			s.toggle_recipe(seeds)
		if s.recipe_active(roots):
			activated = true
		if not s.start_wave():
			break
		_play_wave(s, kinds, peak)
	ok(s.wave == 11 and not s.waves_in_flight() and s.enemies.is_empty(), "ten waves finished with the recipe layout")
	eq(s.phase != "loss", true, "the earning layout clears all ten waves (endless: no artificial win)")
	ok(s.integrity > 0, "the earning layout keeps the tree alive")
	ok(activated, "Roots-Collectors becomes active with earned money")
	ok(kinds.has("seeds"), "seeds emit a mine event")
	ok(kinds.has("roots"), "roots emit a zone event")
	ok(kinds.has("recipe_roots"), "a triggered seed sprouts roots (recipe_roots event)")
	ok(int(peak[0]) <= int(s.MAX_SHOTS), "event peak stayed within MAX_SHOTS (%d <= %d)" % [int(peak[0]), int(s.MAX_SHOTS)])

## (5) The event stream is hard-bounded and every event keeps the public contract.
func test_events_bounded_and_contract() -> void:
	ok(int(Sim.MAX_SHOTS) > 0, "MAX_SHOTS is a real capacity")
	var s = Sim.new()
	# A deliberately busy board: many towers firing at once.
	s.material = 100000   # budget for THIS structural test only (not a reachability proof)
	for c in [Vector2i(0, 2), Vector2i(3, 2), Vector2i(6, 2), Vector2i(9, 2), Vector2i(12, 2),
			Vector2i(0, 4), Vector2i(3, 4), Vector2i(6, 4), Vector2i(9, 4), Vector2i(12, 4)]:
		s.build(c, "tentacles")
	s.start_wave()
	var peak := 0
	var sample: Dictionary = {}
	var guard := 0
	while guard < 60 * 30:
		s.step(FIXED_DT)
		peak = maxi(peak, s.shots.size())
		if sample.is_empty() and not s.shots.is_empty():
			sample = s.shots[0]
		guard += 1
	ok(peak <= int(s.MAX_SHOTS), "shots never exceed MAX_SHOTS under load (peak=%d)" % peak)
	if not sample.is_empty():
		for key in ["from", "to", "kind", "ttl"]:
			ok(sample.has(key), "event keeps public field '" + key + "'")
		ok(sample["from"] is Vector2 and sample["to"] is Vector2, "from/to are world Vector2")
		ok(sample["kind"] is String, "kind is a String id")
