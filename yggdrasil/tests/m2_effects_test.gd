extends SceneTree
## Stand-alone tests for scripts/m2/tower_catalog.gd and scripts/m2/tower_effects.gd.
## Self-contained minimal harness (no sim.gd) so the effect module is verified in
## isolation before the integrator wires hooks.
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tests/m2_effects_test.gd

const Catalog := preload("res://scripts/m2/tower_catalog.gd")
const Effects := preload("res://scripts/m2/tower_effects.gd")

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
	test_catalog_types()
	test_catalog_factions()
	test_catalog_attack_roles()
	test_reset_clears_state()
	test_rocket_splash()
	test_curse_self_and_modifier()
	test_fire_zone_ticks()
	test_cold_frostbite_not_slow()
	test_electric_charge_aura()
	test_electric_aura_distance()
	test_on_hit_beam_throttled()
	test_haste_rate_capped()
	test_roots_zone()
	test_seeds_mines_bounded()
	test_collector_reward()
	test_transmute_economy()
	test_link_transfer_bounded()
	test_recipe_roots_collectors()
	test_poison_through_on_hit_and_zones()
	test_bounds_caps()

	print("m2_effects_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)

# ---------------------------------------------------------------- harness
const SENTINEL := Vector2i(-1, -1)

class Harness extends RefCounted:
	var towers: Dictionary = {}      # Vector2i -> {id, level, host, mods}
	var enemies: Array = []
	var material: int = 100
	var path: Array[Vector2i] = []
	var _recipe: Dictionary = {}          # leader -> Array[Vector2i]
	var _recipe_active: Dictionary = {}   # leader -> bool

	func _init() -> void:
		for x in range(15):
			path.append(Vector2i(x, 3))

	func add_tower(cell: Vector2i, id: String, level: int = 1) -> void:
		towers[cell] = {"id": id, "level": level, "host": Vector2i(-1, -1), "mods": []}

	func add_mod(mod_cell: Vector2i, host_cell: Vector2i, id: String, level: int = 1) -> void:
		add_tower(mod_cell, id, level)
		towers[mod_cell]["host"] = host_cell
		(towers[host_cell]["mods"] as Array).append(mod_cell)

	func add_enemy(id: int, progress: float, hp: float) -> Dictionary:
		var e := {"id": id, "progress": progress, "hp": hp, "max_hp": hp,
			"kind": "normal", "poison": 0.0, "slow": 0.0}
		enemies.append(e)
		return e

	func center(cell: Vector2i) -> Vector2:
		return Vector2(cell) + Vector2(0.5, 0.5)
	func _center(cell: Vector2i) -> Vector2:
		return center(cell)

	func enemy_pos(progress: float) -> Vector2:
		var n: int = path.size()
		if progress <= 0.0:
			return center(path[0])
		if progress >= float(n - 1):
			return center(path[n - 1])
		var i: int = int(floor(progress))
		var f: float = progress - float(i)
		return center(path[i]).lerp(center(path[i + 1]), f)

	# M6 contract: the effects module reads an enemy's own position (a fork enemy
	# walks its own arm). This double has a single route, so it delegates.
	func enemy_position(e: Dictionary) -> Vector2:
		return enemy_pos(float(e.get("progress", 0.0)))

	func _e_pos(e: Dictionary) -> Vector2:
		return enemy_position(e)

	func _damage(e: Dictionary, amount: float) -> void:
		e["hp"] = float(e["hp"]) - amount

	func _apply_poison(e: Dictionary) -> void:
		# Mirrors sim's poison pool (POISON_TIME / POISON_MAX) so the effects
		# module can route poison through on_hit.
		e["poison"] = minf(float(e.get("poison", 0.0)) + 3.0, 6.0)

	func _has_mod(cell: Vector2i, id: String) -> bool:
		if not towers.has(cell):
			return false
		for m in towers[cell]["mods"]:
			if towers.has(m) and towers[m]["id"] == id:
				return true
		return false

	func recipe_cells(leader: Vector2i) -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		if _recipe.has(leader):
			for c in _recipe[leader]:
				out.append(c)
		return out

	func recipe_active(leader: Vector2i) -> bool:
		return bool(_recipe_active.get(leader, false))

	func tower_range(cell: Vector2i) -> float:
		if not towers.has(cell):
			return 0.0
		return float(Catalog.TYPES[towers[cell]["id"]]["range"])

func _new_harness() -> Harness:
	return Harness.new()

# ---------------------------------------------------------------- catalog
func test_catalog_types() -> void:
	var expected := ["rocket", "link", "curse", "fire", "cold", "electric",
		"portal", "haste", "roots", "seeds", "collector", "transmute"]
	eq(Catalog.TYPES.size(), 12, "catalog has 12 new types")
	for id in expected:
		ok(Catalog.TYPES.has(id), "TYPES has " + id)
		if Catalog.TYPES.has(id):
			ok(String(Catalog.TYPES[id]["name"]).length() > 0, id + " has russian name")
			ok(int(Catalog.TYPES[id]["cost"]) > 0, id + " has positive cost")
			ok(float(Catalog.TYPES[id]["range"]) >= 0.0, id + " has range")
			ok(String(Catalog.TYPES[id]["description"]).length() > 0, id + " has description")

func test_catalog_factions() -> void:
	eq(Catalog.FACTIONS.size(), 6, "six factions")
	var all: Array = []
	for f in Catalog.FACTIONS:
		eq((Catalog.FACTIONS[f] as Array).size(), 3, "faction " + f + " has 3 ids")
		all.append_array(Catalog.FACTIONS[f])
	eq(all.size(), 18, "18 ids total across factions")
	for id in all:
		ok(Catalog.TYPES.has(id) or ["turret", "laser", "tentacles", "poison", "expander", "slow"].has(id),
			"faction id resolvable: " + String(id))

func test_catalog_attack_roles() -> void:
	for id in ["rocket", "curse", "fire", "cold", "electric", "roots", "seeds"]:
		ok(Catalog.ATTACKERS.has(id), "attacker: " + id)
	for id in ["link", "curse", "cold"]:
		ok(Catalog.MODIFIERS.has(id), "modifier: " + id)
	ok(not Catalog.ATTACKERS.has("haste"), "haste is not attacker")
	ok(not Catalog.ATTACKERS.has("portal"), "portal is not attacker")
	for id in Catalog.ATTACKERS:
		ok(Catalog.ATTACK.has(id), "ATTACK defines " + id)
		ok(String(Catalog.ATTACK[id]["kind"]).length() > 0, id + " attack kind")
		ok(float(Catalog.ATTACK[id]["damage"]) > 0.0, id + " attack damage")
		ok(float(Catalog.ATTACK[id]["cooldown"]) > 0.0, id + " attack cooldown")

# ---------------------------------------------------------------- lifecycle
func test_reset_clears_state() -> void:
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(4, 2), "fire")
	s.add_enemy(1, 4.0, 50.0)
	fx.attack(s, Vector2i(4, 2), [s.enemies[0]], 0.1)
	s.add_tower(Vector2i(5, 2), "seeds")
	fx.attack(s, Vector2i(5, 2), [], 0.1)
	ok(fx.zones.size() > 0 or fx.mines.size() > 0, "fx created runtime state")
	fx.reset()
	eq(fx.zones.size(), 0, "reset clears zones")
	eq(fx.mines.size(), 0, "reset clears mines")
	eq(fx.bonus_reward(s, s.add_enemy(9, 4.0, 10.0)), 0, "reset clears economy counters")

# ---------------------------------------------------------------- abilities
func test_rocket_splash() -> void:
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(2, 2), "rocket")
	var e1 := s.add_enemy(1, 2.0, 100.0)
	var e2 := s.add_enemy(2, 2.3, 100.0)
	fx.attack(s, Vector2i(2, 2), [e1], 0.1)
	ok(e1["hp"] < 100.0, "rocket damages primary target")
	ok(e2["hp"] < 100.0, "rocket splash damages nearby secondary target")

func test_curse_self_and_modifier() -> void:
	# self attack applies curse status
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(2, 2), "curse")
	var e := s.add_enemy(1, 2.0, 100.0)
	fx.attack(s, Vector2i(2, 2), [e], 0.1)
	ok(float(e.get("curse", 0.0)) > 0.0, "curse self-attack applies curse")
	var before: float = e["hp"]
	fx.tick(s, 0.5)
	ok(e["hp"] < before, "curse DoT ticks damage")
	# modifier: host hits apply curse
	var s2 := _new_harness()
	var fx2 := Effects.new()
	s2.add_tower(Vector2i(2, 2), "turret")
	s2.add_mod(Vector2i(2, 1), Vector2i(2, 2), "curse")
	var e2 := s2.add_enemy(1, 2.0, 100.0)
	fx2.on_hit(s2, Vector2i(2, 2), e2, 5.0)
	ok(float(e2.get("curse", 0.0)) > 0.0, "curse modifier infects host attacks")

func test_fire_zone_ticks() -> void:
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(2, 2), "fire")
	var e := s.add_enemy(1, 2.0, 100.0)
	fx.attack(s, Vector2i(2, 2), [e], 0.1)
	eq(fx.zones.size(), 1, "fire spawns one route zone")
	var before: float = e["hp"]
	for i in range(5):
		fx.tick(s, 0.2)
	ok(e["hp"] < before, "fire zone deals periodic damage")
	# bounded lifetime
	for i in range(200):
		fx.tick(s, 0.2)
	eq(fx.zones.size(), 0, "fire zone expires")

func test_cold_frostbite_not_slow() -> void:
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(2, 2), "cold")
	s.add_tower(Vector2i(3, 2), "turret")
	var e := s.add_enemy(1, 2.0, 200.0)
	fx.attack(s, Vector2i(2, 2), [e], 0.1)
	ok(float(e.get("frost", 0.0)) > 0.0, "cold applies frostbite mark")
	eq(float(e["slow"]), 0.0, "frostbite is not slow")
	# next hit from any attacker consumes the mark for bonus damage
	var hp_before: float = e["hp"]
	fx.on_hit(s, Vector2i(3, 2), e, 1.0)
	var dealt: float = hp_before - float(e["hp"])
	ok(dealt > 1.0, "frostbite amplifies the next hit")
	eq(float(e.get("frost", 0.0)), 0.0, "frostbite consumed after the hit")

func test_electric_charge_aura() -> void:
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(2, 2), "electric")
	s.add_tower(Vector2i(3, 2), "turret")   # inside the electric aura
	var e := s.add_enemy(1, 2.0, 200.0)
	fx.attack(s, Vector2i(2, 2), [e], 0.1)
	ok(float(e.get("charge", 0.0)) > 0.0, "electric charges its target")
	# A hit from a compatible nearby attacker discharges, then the aura recharges.
	var hp_before: float = e["hp"]
	fx.on_hit(s, Vector2i(3, 2), e, 1.0)
	ok(hp_before - float(e["hp"]) > 1.0, "nearby attack discharges stored charge for bonus damage")
	ok(float(e.get("charge", 0.0)) > 0.0, "nearby hit recharges through the electric aura")
	ok(float(e["charge"]) <= fx.CHARGE_CAP + 1e-4, "aura charge bounded by cap")
	fx.on_hit(s, Vector2i(3, 2), e, 1.0)
	ok(float(e["charge"]) <= fx.CHARGE_CAP + 1e-4, "aura charge stays capped across hits")

func test_electric_aura_distance() -> void:
	# An attacker outside the electric aura neither charges nor is benefited.
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(2, 2), "electric")
	s.add_tower(Vector2i(12, 2), "turret")   # far from any electric tower
	var e := s.add_enemy(1, 2.0, 200.0)
	fx.on_hit(s, Vector2i(12, 2), e, 1.0)
	eq(float(e.get("charge", 0.0)), 0.0, "no electric charge when the attacker is out of aura range")

func test_on_hit_beam_throttled() -> void:
	# A laser/beam hits every frame; flat on_hit bonuses must be throttled at the
	# source/target, else they become uncapped with every frame (GDD §4.4 bounds).
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(2, 2), "electric")
	s.add_tower(Vector2i(3, 2), "laser")     # beam inside the electric aura
	var e := s.add_enemy(1, 2.0, 100000.0)
	for i in range(120):
		fx.on_hit(s, Vector2i(3, 2), e, 0.0)
	var lost: float = 100000.0 - float(e["hp"])
	ok(lost <= fx.CHARGE_CAP + 1e-3, "per-frame beam bonuses stay bounded (throttled at source/target)")

func test_haste_rate_capped() -> void:
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(4, 2), "turret")
	approx(fx.rate(s, Vector2i(4, 2)), 1.0, "no haste baseline")
	s.add_tower(Vector2i(4, 1), "haste")
	var r1: float = fx.rate(s, Vector2i(4, 2))
	ok(r1 > 1.0, "haste boosts rate")
	s.add_tower(Vector2i(5, 1), "haste")
	s.add_tower(Vector2i(3, 1), "haste")
	var r2: float = fx.rate(s, Vector2i(4, 2))
	ok(r2 <= 1.0 + fx.HASTE_MAX + 1e-4, "haste bonus capped at max")

func test_roots_zone() -> void:
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(3, 2), "roots")
	var e := s.add_enemy(1, 3.0, 100.0)
	fx.attack(s, Vector2i(3, 2), [e], 0.1)
	eq(fx.zones.size(), 1, "roots spawns a damage zone")
	var before: float = e["hp"]
	for i in range(4):
		fx.tick(s, 0.25)
	ok(e["hp"] < before, "roots zone deals periodic damage")

func test_seeds_mines_bounded() -> void:
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(3, 2), "seeds")
	fx.attack(s, Vector2i(3, 2), [], 0.1)
	eq(fx.mines.size(), 1, "seeds places a mine without targets")
	var mine_pos: Vector2 = fx.mines[0]["pos"]
	# enemy arrives at the mined path cell
	var prog := 3
	var e := s.add_enemy(1, float(prog), 100.0)
	# snap progress to the mine cell center (row 3 -> progress index)
	e["progress"] = mine_pos.x - 0.5
	fx.tick(s, 0.1)
	ok(e["hp"] < 100.0, "mine triggers and damages a passing enemy")
	eq(fx.mines.size(), 0, "spent mine removed")
	# caps: never exceed MAX_MINES
	for i in range(40):
		fx.attack(s, Vector2i(3, 2), [], 0.1)
	ok(fx.mines.size() <= fx.MAX_MINES, "mines bounded by MAX_MINES")
	# expiry bounded
	for i in range(400):
		fx.tick(s, 0.5)
	ok(fx.mines.size() <= fx.MAX_MINES, "mine expiry keeps bounds")

func test_collector_reward() -> void:
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(2, 2), "collector")
	var near := s.add_enemy(1, 2.0, 10.0)
	var far := s.add_enemy(2, 12.0, 10.0)
	ok(fx.bonus_reward(s, near) > 0, "collector aura rewards kill in zone")
	eq(fx.bonus_reward(s, far), 0, "no reward outside collector zone")

func test_transmute_economy() -> void:
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(1, 1), "transmute")
	var start: int = s.material
	for i in range(100):
		fx.tick(s, 0.1)
	ok(s.material > start, "transmute produces material over time")
	# bounded per-wave cap
	var after: int = s.material
	for i in range(400):
		fx.tick(s, 0.1)
	ok(s.material - start <= fx.TRANSMUTE_WAVE_CAP, "transmute production capped")

func test_link_transfer_bounded() -> void:
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(2, 2), "turret")
	s.add_mod(Vector2i(2, 1), Vector2i(2, 2), "link")
	var e1 := s.add_enemy(1, 2.0, 100.0)
	var e2 := s.add_enemy(2, 2.3, 100.0)
	var e3 := s.add_enemy(3, 2.6, 100.0)
	fx.on_hit(s, Vector2i(2, 2), e1, 10.0)
	ok(e2["hp"] < 100.0 or e3["hp"] < 100.0, "link transfers share to a linked target")
	ok(float(e2["hp"]) >= 100.0 - 10.0 * fx.LINK_RATIO - 1e-3, "transfer bounded by ratio (no runaway)")

func test_recipe_roots_collectors() -> void:
	# Leader is SEEDS (GDD §6.2): a seed triggered while the recipe is active
	# grows a damaging roots zone that extracts bounded material from the enemy.
	var s := _new_harness()
	var fx := Effects.new()
	var leader := Vector2i(3, 2)
	s.add_tower(leader, "seeds", 3)
	s.add_tower(Vector2i(3, 1), "roots", 3)
	s.add_tower(Vector2i(3, 0), "collector", 3)   # out of the enemy's aura range
	s._recipe[leader] = [leader, Vector2i(3, 1), Vector2i(3, 0)]
	s._recipe_active[leader] = true
	eq(s.recipe_cells(leader).size(), 3, "recipe_cells returns 3 members")
	ok(s.recipe_active(leader), "recipe_active true")
	fx.attack(s, leader, [], 0.1)
	eq(fx.mines.size(), 1, "seeds places a mine")
	var mine_pos: Vector2 = fx.mines[0]["pos"]
	var e := s.add_enemy(1, 0.0, 100.0)
	e["progress"] = mine_pos.x - 0.5
	fx.tick(s, 0.1)
	eq(fx.mines.size(), 0, "recipe seed spends its mine")
	ok(fx.zones.size() >= 1, "triggered seed grows a roots zone (recipe)")
	var before: float = float(e["hp"])
	for i in range(6):
		fx.tick(s, 0.25)
	ok(float(e["hp"]) < before, "recipe root zone damages the struck enemy")
	ok(fx.bonus_reward(s, e) > 0, "active recipe extracts bounded material from the struck enemy")
	# Ghost bonus: deactivating the recipe before the kill yields nothing.
	var s2 := _new_harness()
	var fx2 := Effects.new()
	var leader2 := Vector2i(3, 2)
	s2.add_tower(leader2, "seeds", 3)
	s2.add_tower(Vector2i(3, 1), "roots", 3)
	s2.add_tower(Vector2i(3, 0), "collector", 3)   # out of the enemy's aura range
	s2._recipe[leader2] = [leader2, Vector2i(3, 1), Vector2i(3, 0)]
	s2._recipe_active[leader2] = true
	fx2.attack(s2, leader2, [], 0.1)
	var m2: Vector2 = fx2.mines[0]["pos"]
	var e2 := s2.add_enemy(1, 0.0, 100.0)
	e2["progress"] = m2.x - 0.5
	fx2.tick(s2, 0.1)
	for i in range(4):
		fx2.tick(s2, 0.25)
	s2._recipe_active[leader2] = false   # member sold / detached
	eq(fx2.bonus_reward(s2, e2), 0, "no ghost bonus once the recipe is deactivated")
	# Inactive from the start: no recipe zone, no bonus.
	var s3 := _new_harness()
	var fx3 := Effects.new()
	var leader3 := Vector2i(3, 2)
	s3.add_tower(leader3, "seeds", 3)
	s3.add_tower(Vector2i(3, 1), "roots", 3)
	s3.add_tower(Vector2i(3, 0), "collector", 3)   # out of the enemy's aura range
	s3._recipe[leader3] = [leader3, Vector2i(3, 1), Vector2i(3, 0)]
	s3._recipe_active[leader3] = false
	fx3.attack(s3, leader3, [], 0.1)
	var m3: Vector2 = fx3.mines[0]["pos"]
	var e3 := s3.add_enemy(1, 0.0, 100.0)
	e3["progress"] = m3.x - 0.5
	fx3.tick(s3, 0.1)
	eq(fx3.zones.size(), 0, "inactive recipe grows no root zone")
	for i in range(6):
		fx3.tick(s3, 0.25)
	eq(fx3.bonus_reward(s3, e3), 0, "inactive recipe gives no bonus")

func test_poison_through_on_hit_and_zones() -> void:
	# F1 (isolated): a poison modifier on a NEW attacker applies poison via on_hit,
	# and zone hits route through on_hit so they poison too.
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(2, 2), "cold")
	s.add_mod(Vector2i(2, 1), Vector2i(2, 2), "poison")
	var e := s.add_enemy(1, 2.0, 200.0)
	fx.on_hit(s, Vector2i(2, 2), e, 5.0)
	ok(float(e.get("poison", 0.0)) > 0.0, "poison modifier applies via a new attacker's on_hit")

	var s2 := _new_harness()
	var fx2 := Effects.new()
	s2.add_tower(Vector2i(3, 2), "roots")
	s2.add_mod(Vector2i(3, 1), Vector2i(3, 2), "poison")   # out of the enemy's aura range
	var e2 := s2.add_enemy(1, 3.0, 200.0)
	fx2.attack(s2, Vector2i(3, 2), [e2], 0.1)   # self-centred roots zone
	for i in range(4):
		fx2.tick(s2, 0.25)
	ok(float(e2.get("poison", 0.0)) > 0.0, "poison modifier applies via a zone hit")
	ok(float(e2.get("poison", 0.0)) <= 6.0 + 1e-4, "zone poison stays bounded")

func test_bounds_caps() -> void:
	var s := _new_harness()
	var fx := Effects.new()
	s.add_tower(Vector2i(2, 2), "fire")
	var e := s.add_enemy(1, 2.0, 100000.0)
	for i in range(200):
		fx.attack(s, Vector2i(2, 2), [e], 0.1)
	ok(fx.zones.size() <= fx.MAX_ZONES, "zones never exceed cap")
