extends SceneTree
## S2 — предварительный показ улучшения (docs/planning/merge.md §2 «Развитие»).
##
## Проверяет контракт превью в Sim.upgrade_tracks(cell):
##   * каждая строка сохраняет старые поля level/cost/target и получает
##     ОПЦИОНАЛЬНЫЕ current и next (числа) и unit (урон, с, кл., урон/с);
##   * у максимума next отсутствует, current остаётся;
##   * прогноз СОВПАДАЕТ с фактическим боем после покупки на нескольких уровнях
##     (урон, интервал, радиус) для турели, щупалец, ракетницы и лазера;
##   * запрос не меняет состояние симуляции и детерминирован;
##   * нехватка средств не мешает прогнозу и не тратит материал;
##   * расширитель учтён в дальности, а неподдерживаемая механика не выдумывает
##     чисел (аура «Замедления» — без урона; у луча — без нулевого интервала).
##
## Run: tools/godot.sh --headless --path yggdrasil -s tests/upgrade_preview_test.gd

const Sim := preload("res://scripts/sim.gd")

## Units the contract allows. Anything else would be an invented measurement.
const UNITS: Array = ["урон", "с", "кл.", "урон/с"]

var _pass: int = 0
var _fail: int = 0
var _cell := Vector2i(4, 2)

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
	test_rows_keep_old_fields_and_add_preview()
	test_combat_baseline_is_unchanged()
	test_turret_forecast_matches_fact_at_several_levels()
	test_tentacles_forecast_matches_fact()
	test_rocket_forecast_matches_fact()
	test_laser_shows_no_zero_interval()
	test_combat_fact_matches_quoted_numbers()
	test_request_does_not_change_state()
	test_max_row_has_no_next()
	test_short_material_keeps_preview_and_refuses()
	test_expander_counts_in_range()
	test_no_fabricated_values()
	test_preview_values_are_finite()
	print("upgrade_preview_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- helpers
func _new_built(id: String) -> Variant:
	var s = Sim.new()
	s.material = 100000
	ok(s.build(_cell, id), "build " + id)
	return s

## A fresh sim holding one tower of `id`, on the first free cell that accepts it.
func _fresh_with(id: String) -> Dictionary:
	var s = Sim.new()
	s.material = 100000
	for c in [Vector2i(4, 2), Vector2i(2, 1), Vector2i(9, 1), Vector2i(9, 5), Vector2i(2, 5)]:
		if s.buildable(c) and s.build(c, id):
			return {"sim": s, "cell": c}
	ok(false, "could not build " + id)
	return {"sim": s, "cell": Vector2i(-1, -1)}

## A single stationary enemy in range of the tower under test, with the wave
## machinery bypassed exactly as the other 1.1 combat tests do it.
func _arm_fracas(s, dt: float) -> Dictionary:
	s.phase = "active"
	s._wave_cfg = {"speed": 0.0, "interval": 1.0, "hp": 1000000.0, "healers": 0, "count": 1}
	s._spawned = 1
	s._spawn_total = 1
	s._fx.reset()
	var e := {"id": 1, "progress": 4.0,
		"hp": 1000000.0, "max_hp": 1000000.0, "kind": "normal", "poison": 0.0, "slow": 0.0}
	s.enemies = [e]
	return e

## HP really removed by one combat tick.
func _tick_damage(s, dt: float = 0.1) -> float:
	var e: Dictionary = _arm_fracas(s, dt)
	var before: float = float(e["hp"])
	s.step(dt)
	return before - float(e["hp"])

## Real gap between the first two hits of a tower on a stationary enemy.
func _hit_gap(s, dt: float = 0.02, steps: int = 400) -> float:
	var e: Dictionary = _arm_fracas(s, dt)
	var hits: Array = []
	var hp: float = float(e["hp"])
	var t: float = 0.0
	for i in range(steps):
		s.step(dt)
		t += dt
		if float(e["hp"]) < hp - 1e-9:
			hits.append(t)
			hp = float(e["hp"])
		if hits.size() >= 2:
			break
	if hits.size() < 2:
		return -1.0
	return float(hits[1]) - float(hits[0])

# ---------------------------------------------------------------- contract shape
func test_rows_keep_old_fields_and_add_preview() -> void:
	var s = _new_built("turret")
	var t: Dictionary = s.upgrade_tracks(_cell)
	for stat in ["rate", "damage", "range"]:
		var row: Dictionary = t[stat]
		for key in ["level", "cost", "target"]:
			ok(row.has(key), "row '%s' keeps the legacy field '%s'" % [stat, key])
		ok(row.has("current"), "row '%s' carries a current value" % stat)
		ok(row.has("next"), "row '%s' carries a next value (not at max yet)" % stat)
		ok(row.has("unit"), "row '%s' names its unit" % stat)
		ok(UNITS.has(String(row.get("unit", ""))), "row '%s' uses a contract unit (got %s)" % [stat, str(row.get("unit"))])
		var cur = row.get("current")
		var nxt = row.get("next")
		ok(cur is float or cur is int, "row '%s' current is a number" % stat)
		ok(nxt is float or nxt is int, "row '%s' next is a number" % stat)

# ---------------------------------------------------------------- no balance drift
func test_combat_baseline_is_unchanged() -> void:
	var s = _new_built("turret")
	approx(s._tower_damage(_cell), 4.0, "turret base damage unchanged")
	approx(s._tower_cooldown(_cell), 0.57, "turret base interval unchanged")
	approx(s.tower_range(_cell), 2.5, "turret base radius unchanged")
	var tent = _fresh_with("tentacles")
	approx(float(tent["sim"]._tower_damage(tent["cell"])), 6.0, "tentacles base damage unchanged")
	approx(float(tent["sim"]._tower_cooldown(tent["cell"])), 1.0, "tentacles base interval unchanged")
	approx(float(tent["sim"].tower_range(tent["cell"])), 1.6, "tentacles base radius unchanged")
	var rock = _fresh_with("rocket")
	approx(float(rock["sim"]._tower_damage(rock["cell"])), 12.0, "rocket base damage unchanged")
	approx(float(rock["sim"]._tower_cooldown(rock["cell"])), 1.4, "rocket base interval unchanged")
	approx(float(rock["sim"].tower_range(rock["cell"])), 3.2, "rocket base radius unchanged")
	var las = _fresh_with("laser")
	approx(float(las["sim"]._tower_damage(las["cell"])), 5.0, "laser base damage/DPS unchanged")

# ---------------------------------------------------------------- forecast == fact
func test_turret_forecast_matches_fact_at_several_levels() -> void:
	var s = _new_built("turret")
	for i in range(4):
		var drow: Dictionary = s.upgrade_tracks(_cell)["damage"]
		approx(float(drow["current"]), s._tower_damage(_cell), "turret damage current == real damage (row %d)" % int(drow["level"]))
		var dnext: float = float(drow["next"])
		ok(s.upgrade_stat(_cell, "damage"), "buy the quoted damage row")
		approx(s._tower_damage(_cell), dnext, "turret damage forecast == fact after the purchase")
		var rrow: Dictionary = s.upgrade_tracks(_cell)["rate"]
		approx(float(rrow["current"]), s._tower_interval(_cell), "turret interval current == real interval")
		var rnext: float = float(rrow["next"])
		ok(s.upgrade_stat(_cell, "rate"), "buy the quoted rate row")
		approx(s._tower_interval(_cell), rnext, "turret interval forecast == fact after the purchase")
		var grow: Dictionary = s.upgrade_tracks(_cell)["range"]
		approx(float(grow["current"]), s.tower_range(_cell), "turret radius current == real radius")
		var gnext: float = float(grow["next"])
		ok(s.upgrade_stat(_cell, "range"), "buy the quoted range row")
		approx(s.tower_range(_cell), gnext, "turret radius forecast == fact after the purchase")

func test_tentacles_forecast_matches_fact() -> void:
	var s = _new_built("tentacles")
	for i in range(3):
		var drow: Dictionary = s.upgrade_tracks(_cell)["damage"]
		approx(float(drow["current"]), s._tower_damage(_cell), "tentacles damage current == real damage")
		var dnext: float = float(drow["next"])
		ok(s.upgrade_stat(_cell, "damage"), "buy the quoted tentacles damage row")
		approx(s._tower_damage(_cell), dnext, "tentacles damage forecast == fact")
		var rrow: Dictionary = s.upgrade_tracks(_cell)["rate"]
		var rnext: float = float(rrow["next"])
		ok(s.upgrade_stat(_cell, "rate"), "buy the quoted tentacles rate row")
		approx(s._tower_cooldown(_cell), rnext, "tentacles interval forecast == fact")
		var grow: Dictionary = s.upgrade_tracks(_cell)["range"]
		var gnext: float = float(grow["next"])
		ok(s.upgrade_stat(_cell, "range"), "buy the quoted tentacles range row")
		approx(s.tower_range(_cell), gnext, "tentacles radius forecast == fact")

func test_rocket_forecast_matches_fact() -> void:
	var s = _new_built("rocket")
	for i in range(3):
		var drow: Dictionary = s.upgrade_tracks(_cell)["damage"]
		approx(float(drow["current"]), s._tower_damage(_cell), "rocket damage current == real damage")
		var dnext: float = float(drow["next"])
		ok(s.upgrade_stat(_cell, "damage"), "buy the quoted rocket damage row")
		approx(s._tower_damage(_cell), dnext, "rocket damage forecast == fact")
		var rrow: Dictionary = s.upgrade_tracks(_cell)["rate"]
		var rnext: float = float(rrow["next"])
		ok(s.upgrade_stat(_cell, "rate"), "buy the quoted rocket rate row")
		approx(s._tower_cooldown(_cell), rnext, "rocket interval forecast == fact")
		var grow: Dictionary = s.upgrade_tracks(_cell)["range"]
		var gnext: float = float(grow["next"])
		ok(s.upgrade_stat(_cell, "range"), "buy the quoted rocket range row")
		approx(s.tower_range(_cell), gnext, "rocket radius forecast == fact")

# ---------------------------------------------------------------- laser / beam
func test_laser_shows_no_zero_interval() -> void:
	var s = _new_built("laser")
	var t: Dictionary = s.upgrade_tracks(_cell)
	ok(t.has("rate"), "laser still exposes its rate row")
	ok(not t["rate"].has("current"), "laser rate row shows no current (a beam has no interval)")
	ok(not t["rate"].has("next"), "laser rate row shows no forecast interval")
	ok(not t["rate"].has("unit"), "laser rate row names no unit for the interval it does not have")
	ok(t["damage"].has("current") and t["damage"].has("next"), "laser damage row is still previewed")
	eq(String(t["damage"].get("unit", "")), "урон/с", "laser damage is quoted per second")
	ok(t["range"].has("current") and t["range"].has("next"), "laser radius row is still previewed")
	for stat in t:
		var row: Dictionary = t[stat]
		if row.has("current"):
			ok(float(row["current"]) > 0.0, "laser never quotes a zero current (%s)" % stat)
		if row.has("next"):
			ok(float(row["next"]) > 0.0, "laser never quotes a zero next (%s)" % stat)
	# the damage forecast is the real beam output
	var drow: Dictionary = t["damage"]
	var dnext: float = float(drow["next"])
	ok(s.upgrade_stat(_cell, "damage"), "buy the quoted laser damage row")
	approx(s._tower_damage(_cell), dnext, "laser damage forecast == fact after the purchase")

# ---------------------------------------------------------------- forecast vs combat
func test_combat_fact_matches_quoted_numbers() -> void:
	# Turret: one tick really removes the quoted damage, and the quoted interval is
	# the real gap between two shots.
	var s = _new_built("turret")
	var drow: Dictionary = s.upgrade_tracks(_cell)["damage"]
	approx(_tick_damage(s, 0.1), float(drow["current"]), "a real turret tick removes the quoted damage", 0.01)
	var s2 = _new_built("turret")
	var gap: float = _hit_gap(s2, 0.02)
	approx(gap, float(s2.upgrade_tracks(_cell)["rate"]["current"]), "the quoted interval is the real gap between shots", 0.02 + 1e-6)
	# Tentacles: area hit on a single target matches the quoted damage.
	var s3 = _new_built("tentacles")
	approx(_tick_damage(s3, 0.1), float(s3.upgrade_tracks(_cell)["damage"]["current"]), "a real tentacles tick removes the quoted damage", 0.01)
	# Rocket: splash on a single target matches the quoted damage.
	var s4 = _new_built("rocket")
	approx(_tick_damage(s4, 0.1), float(s4.upgrade_tracks(_cell)["damage"]["current"]), "a real rocket tick removes the quoted damage", 0.01)
	# Laser: a continuous beam removes dps * dt.
	var s5 = _new_built("laser")
	approx(_tick_damage(s5, 0.1), float(s5.upgrade_tracks(_cell)["damage"]["current"]) * 0.1, "a real beam tick removes the quoted dps", 0.01)

# ---------------------------------------------------------------- read-only
func test_request_does_not_change_state() -> void:
	var s = _new_built("turret")
	ok(s.build(Vector2i(4, 1), "expander"), "build an expander for the snapshot")
	s.material = 77
	var stamp := func() -> String:
		return str([s.material, s.revision, s.towers, s.enemies, s.phase, s.wave, s._cd, s._ramp, s.last_error])
	var before: String = stamp.call()
	var rows: Dictionary = s.upgrade_tracks(_cell)
	var after: String = stamp.call()
	eq(after, before, "upgrade_tracks leaves the simulation untouched")
	eq(str(s.upgrade_tracks(_cell)), str(rows), "the preview is deterministic")
	ok(int(rows["damage"]["cost"]) > 0, "the quoted price is still there")

# ---------------------------------------------------------------- max / money
func test_max_row_has_no_next() -> void:
	var s = _new_built("turret")
	var guard := 0
	while int(s.upgrade_tracks(_cell)["damage"]["cost"]) >= 0 and guard < 40:
		ok(s.upgrade_stat(_cell, "damage"), "raise the damage row toward its threshold")
		guard += 1
	var row: Dictionary = s.upgrade_tracks(_cell)["damage"]
	eq(int(row["level"]), 10, "the damage row reached its documented threshold")
	eq(int(row["cost"]), -1, "a maxed row still reports cost -1")
	ok(not row.has("next"), "a maxed row shows no next value")
	ok(row.has("current"), "a maxed row still shows the current value")
	approx(float(row["current"]), s._tower_damage(_cell), "the maxed row current is the real damage")

func test_short_material_keeps_preview_and_refuses() -> void:
	var s = _new_built("turret")
	s.material = 3
	var row: Dictionary = s.upgrade_tracks(_cell)["damage"]
	ok(int(row["cost"]) > 3, "the quote is above the available material")
	ok(row.has("current") and row.has("next"), "the forecast does not depend on the purse")
	ok(not s.upgrade_stat(_cell, "damage"), "the purchase is refused")
	eq(String(s.last_error), "Недостаточно материала", "the refusal names the missing material")
	eq(s.material, 3, "a refused purchase spends nothing")
	approx(s._tower_damage(_cell), float(row["current"]), "the refusal changed nothing in combat")

# ---------------------------------------------------------------- modifiers / no invention
func test_expander_counts_in_range() -> void:
	var s = _new_built("turret")
	ok(s.build(Vector2i(4, 1), "expander"), "build the expander next to the host")
	eq(s.towers[Vector2i(4, 1)]["host"], _cell, "the expander attached itself to the host")
	var bonus: float = float(s.EXPANDER_BONUS) * float(s._track_level(Vector2i(4, 1), "damage"))
	ok(bonus > 0.0, "the expander really grants radius")
	var row: Dictionary = s.upgrade_tracks(_cell)["range"]
	approx(float(row["current"]), float(s.TYPES["turret"]["range"]) + bonus, "the current radius already includes the expander")
	approx(float(row["current"]), s.tower_range(_cell), "the current radius is the real combat radius")
	var want: float = float(row["next"])
	ok(s.upgrade_stat(_cell, "range"), "buy the quoted range row")
	approx(s.tower_range(_cell), want, "expander + forecast == real radius after the purchase")

func test_no_fabricated_values() -> void:
	# «Замедление»: the DAMAGE row scales an aura, so no damage number may be invented.
	var slow = _fresh_with("slow")
	var srows: Dictionary = slow["sim"].upgrade_tracks(slow["cell"])
	ok(srows.has("damage"), "slow exposes its damage row")
	ok(not srows["damage"].has("current"), "slow damage row invents no damage number")
	ok(not srows["damage"].has("next"), "slow damage row invents no damage forecast")
	ok(srows.has("range") and srows["range"].has("current"), "slow still quotes its real aura radius")
	# «Ускоритель»: same rule for its effect-strength row.
	var haste = _fresh_with("haste")
	var hrows: Dictionary = haste["sim"].upgrade_tracks(haste["cell"])
	ok(not hrows["damage"].has("current"), "haste damage row invents no damage number")
	# «Расширитель»: its DAMAGE row is a pure radius grant — quoted in cells.
	var ex = _fresh_with("expander")
	var erows: Dictionary = ex["sim"].upgrade_tracks(ex["cell"])
	eq(String(erows["damage"].get("unit", "")), "кл.", "expander damage row is measured in cells")
	approx(float(erows["damage"].get("current", -1.0)), 1.5, "expander grants 1.5 cells at level 1")
	approx(float(erows["damage"].get("next", -1.0)), 3.0, "the next expander level grants 3 cells")
	# A cell without a tower has no rows and no preview.
	eq(slow["sim"].upgrade_tracks(Vector2i(13, 6)).size(), 0, "no tower -> no rows (and no invented values)")

## Invariant + diagnostic: every quoted number is a finite positive value, and the
## table is printed so the numbers behind the HUD card are visible in the log.
func test_preview_values_are_finite() -> void:
	for id in ["turret", "laser", "tentacles", "rocket", "poison", "fire", "cold",
			"slow", "haste", "expander", "link", "transmute"]:
		var made: Dictionary = _fresh_with(id)
		var s = made["sim"]
		var cell: Vector2i = made["cell"]
		var rows: Dictionary = s.upgrade_tracks(cell)
		var parts: Array = []
		for stat in rows:
			var row: Dictionary = rows[stat]
			if not row.has("current"):
				parts.append("%s=—" % stat)
				continue
			var cur: float = float(row["current"])
			ok(is_finite(cur) and cur > 0.0, "%s %s quotes a finite positive current" % [id, stat])
			var nxt = row.get("next", null)
			if nxt == null:
				parts.append("%s=%.2f(max) %s" % [stat, cur, str(row.get("unit", ""))])
			else:
				ok(is_finite(float(nxt)), "%s %s quotes a finite next" % [id, stat])
				parts.append("%s=%.2f->%.2f %s" % [stat, cur, float(nxt), str(row.get("unit", ""))])
		print("[preview] %s: %s" % [id, ", ".join(parts)])
