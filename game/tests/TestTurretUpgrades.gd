extends Node
## Автотесты прогрессии башен и типов оружия (headless).
## Запуск: godot --headless --path game res://tests/TestTurretUpgrades.tscn
##
## Числа сверены с AS2: Turret.as (upgradeGetAmount/upgradeGetCost/
## upgradeAsPercent/upgrade*), TurretManager.as (turretSell/turret_resale),
## ShellEngine/RocketEngine/LaserEngine/SparkEngine.

const TurretScript := preload("res://scripts/entities/turret.gd")
const EnemyScript := preload("res://scripts/entities/enemy.gd")
const WorldScript := preload("res://scripts/world/game_world.gd")

var _passed := 0
var _failed := 0


func _ready() -> void:
	print("=== TestTurretUpgrades ===")
	GameState.game_over = false
	_test_cannon_base()
	_test_fire_interval()
	_test_upgrade_damage()
	_test_upgrade_range_rate()
	_test_upgrade_max()
	_test_sell()
	_test_laser_instant()
	_test_rocket_projectile()
	_test_spark_instant()
	_test_upgrade_bullet()
	_test_no_cash()
	_test_snapshot()
	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _check(title: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS: " + title)
	else:
		_failed += 1
		var suffix := "" if detail.is_empty() else "  (" + detail + ")"
		print("FAIL: " + title + suffix)


## --- helpers -----------------------------------------------------------

class FakeTurretWorld:
	extends Node
	var targets: Array = []
	var shots: Array = []

	func find_target(pos: Vector2, p_range: float, _current):
		for e in targets:
			if is_instance_valid(e) and e.alive and pos.distance_to(e.global_position) <= p_range:
				return e
		return null

	func spawn_projectile(turret, p_target, p_damage, p_def) -> void:
		shots.append({"turret": turret, "target": p_target, "damage": p_damage, "def": p_def})


func _make_world() -> Node2D:
	var world: Node2D = WorldScript.new()
	add_child(world)
	return world


func _make_turret(id: String) -> Turret:
	var turret: Turret = TurretScript.new()
	add_child(turret)
	turret.setup(DataRegistry.get_turret(id), null)
	return turret


func _add_turret(world: Node2D, id: String, pos: Vector2) -> Turret:
	var turret: Turret = TurretScript.new()
	world.add_child(turret)
	turret.global_position = pos
	turret.setup(DataRegistry.get_turret(id), world)
	world.turrets.append(turret)
	return turret


func _add_enemy(world: Node2D, pos: Vector2, hp: float = 1000.0) -> Enemy:
	var enemy: Enemy = EnemyScript.new()
	world.add_child(enemy)
	enemy.setup(0, hp, 0.0, 1, PackedVector2Array([pos]))
	world.enemies.append(enemy)
	return enemy


## --- tests -------------------------------------------------------------

func _test_cannon_base() -> void:
	var def: Dictionary = DataRegistry.get_turret("Blue")
	_check("cannon: cost == 10", int(def.get("cost", 0)) == 10, str(def.get("cost")))
	_check("cannon: 15 / 130 / 100",
		is_equal_approx(float(def.get("damage", 0.0)), 15.0)
			and is_equal_approx(float(def.get("range", 0.0)), 130.0)
			and is_equal_approx(float(def.get("rate", 0.0)), 100.0),
		str([def.get("damage"), def.get("range"), def.get("rate")]))
	_check("cannon: weapon_type Bullet", String(def.get("weapon_type", "")) == "Bullet")

	var turret := _make_turret("Blue")
	_check("cannon: starts at level 0",
		turret.damage_level == 0 and turret.range_level == 0 and turret.rate_level == 0)
	_check("cannon: cash_value == cost", turret.cash_value == 10, str(turret.cash_value))
	_check("cannon: effective 15/130/100",
		is_equal_approx(turret.get_effective_damage(), 15.0)
			and is_equal_approx(turret.get_effective_range(), 130.0)
			and is_equal_approx(turret.get_effective_rate(), 100.0))
	turret.queue_free()


func _test_fire_interval() -> void:
	var enemy: Enemy = EnemyScript.new()
	add_child(enemy)
	enemy.setup(0, 1000.0, 0.0, 1, PackedVector2Array([Vector2(100, 0)]))

	var world := FakeTurretWorld.new()
	add_child(world)
	world.targets.append(enemy)

	var turret: Turret = TurretScript.new()
	add_child(turret)
	turret.setup(DataRegistry.get_turret("Blue"), world)

	_check("rate 100 -> interval 0.6s", is_equal_approx(turret.get_fire_interval(), 0.6),
		str(turret.get_fire_interval()))

	var elapsed := 0.0
	while elapsed < 1.1999:
		turret.simulate(1.0 / 60.0)
		elapsed += 1.0 / 60.0
	_check("cannon: 2 shots in 1.2s (strict AS2 cooldown)", world.shots.size() == 2,
		"shots=%d" % world.shots.size())
	_check("cannon: shot damage == 15",
		world.shots.size() > 0 and is_equal_approx(float(world.shots[0]["damage"]), 15.0),
		str(world.shots[0]["damage"]) if world.shots.size() > 0 else "no shots")

	turret.queue_free()
	world.queue_free()
	enemy.queue_free()


func _test_upgrade_damage() -> void:
	GameState.game_over = false
	GameState.cash = 100
	var turret := _make_turret("Blue")

	_check("upgrade damage: first cost 20", turret.get_upgrade_cost("damage") == 20,
		str(turret.get_upgrade_cost("damage")))
	_check("upgrade damage: first amount 30", is_equal_approx(turret.get_upgrade_amount("damage"), 30.0))
	_check("upgrade damage: affordable", turret.can_upgrade("damage"))

	var ok := turret.upgrade("damage")
	_check("upgrade damage: succeeds", ok)
	# AS2 upgradeDamage: weapon_damage = amount (ЗАМЕНА, не прибавка).
	_check("upgrade damage: 30 replaces 15", is_equal_approx(turret.get_effective_damage(), 30.0),
		str(turret.get_effective_damage()))
	_check("upgrade damage: level 1", turret.damage_level == 1)
	_check("upgrade damage: cash 100 - 20 = 80", GameState.cash == 80, str(GameState.cash))
	_check("upgrade damage: cash_value 10 + 20 = 30", turret.cash_value == 30, str(turret.cash_value))
	_check("upgrade damage: percent floor(1/9*100) == 11", turret.upgrade_as_percent("damage") == 11,
		str(turret.upgrade_as_percent("damage")))

	_check("upgrade damage: second cost 50", turret.get_upgrade_cost("damage") == 50,
		str(turret.get_upgrade_cost("damage")))
	_check("upgrade damage: second amount 60", is_equal_approx(turret.get_upgrade_amount("damage"), 60.0))
	turret.queue_free()


func _test_upgrade_range_rate() -> void:
	GameState.game_over = false
	GameState.cash = 1000
	var turret := _make_turret("Blue")

	_check("upgrade range: cost 30", turret.get_upgrade_cost("range") == 30,
		str(turret.get_upgrade_cost("range")))
	_check("upgrade range: amount 140", is_equal_approx(turret.get_upgrade_amount("range"), 140.0))
	_check("upgrade range: applies", turret.upgrade("range"))
	_check("upgrade range: effective 140", is_equal_approx(turret.get_effective_range(), 140.0),
		str(turret.get_effective_range()))

	_check("upgrade rate: cost 50", turret.get_upgrade_cost("rate") == 50,
		str(turret.get_upgrade_cost("rate")))
	_check("upgrade rate: amount 110", is_equal_approx(turret.get_upgrade_amount("rate"), 110.0))
	_check("upgrade rate: applies", turret.upgrade("rate"))
	_check("upgrade rate: effective 110", is_equal_approx(turret.get_effective_rate(), 110.0),
		str(turret.get_effective_rate()))
	_check("upgrade rate: interval 60/110", is_equal_approx(turret.get_fire_interval(), 60.0 / 110.0),
		str(turret.get_fire_interval()))
	_check("upgrade range+rate: cash_value 10+30+50 = 90", turret.cash_value == 90,
		str(turret.cash_value))
	turret.queue_free()


func _test_upgrade_max() -> void:
	GameState.game_over = false
	GameState.cash = 100000
	var turret := _make_turret("Blue")
	for i in 9:
		turret.upgrade("damage")
	_check("upgrade max: 9 levels applied", turret.damage_level == 9, str(turret.damage_level))
	_check("upgrade max: damage 46000", is_equal_approx(turret.get_effective_damage(), 46000.0),
		str(turret.get_effective_damage()))
	_check("upgrade max: no next amount", turret.get_upgrade_amount("damage") < 0.0)
	_check("upgrade max: no next cost", turret.get_upgrade_cost("damage") == -1)
	_check("upgrade max: cannot upgrade further", not turret.upgrade("damage"))
	_check("upgrade max: percent 100", turret.upgrade_as_percent("damage") == 100)
	turret.queue_free()


func _test_sell() -> void:
	GameState.game_over = false
	GameState.cash = 0
	var world := _make_world()
	var turret := _add_turret(world, "Blue", Vector2(400, 300))

	_check("sell: value ceil(10*0.7) == 7", turret.get_sell_value() == 7, str(turret.get_sell_value()))
	var value: int = int(world.sell_turret(turret))
	_check("sell: returns cash 7", value == 7, str(value))
	_check("sell: cash +7", GameState.cash == 7, str(GameState.cash))
	_check("sell: removed from turrets", world.turrets.is_empty())
	world.queue_free()


func _test_laser_instant() -> void:
	GameState.game_over = false
	var world := _make_world()
	var turret := _add_turret(world, "Green", Vector2(400, 300))
	var enemy := _add_enemy(world, Vector2(450, 300))
	turret.simulate(1.0 / 60.0)

	_check("laser: instant damage 25", is_equal_approx(enemy.hp, 975.0), str(enemy.hp))
	_check("laser: no flying projectile", world.projectiles.is_empty(),
		"projectiles=%d" % world.projectiles.size())
	_check("laser: visual effect spawned", world.effects.size() == 1,
		"effects=%d" % world.effects.size())
	world.queue_free()


func _test_rocket_projectile() -> void:
	GameState.game_over = false
	var world := _make_world()
	var turret := _add_turret(world, "Red", Vector2(400, 300))
	var enemy := _add_enemy(world, Vector2(550, 300))
	turret.simulate(1.0 / 60.0)

	_check("rocket: projectile spawned", world.projectiles.size() == 1,
		"projectiles=%d" % world.projectiles.size())
	if world.projectiles.is_empty():
		world.queue_free()
		return
	var shot: Projectile = world.projectiles[0]
	_check("rocket: speed 250 px/s", is_equal_approx(shot.speed, 250.0), str(shot.speed))
	_check("rocket: not instant", not shot.is_instant())

	var t := 0.0
	while shot.alive and t < 3.0:
		shot.simulate(1.0 / 60.0)
		t += 1.0 / 60.0
	_check("rocket: hits target for 50", not shot.alive and is_equal_approx(enemy.hp, 950.0),
		"alive=%s hp=%.2f" % [str(shot.alive), enemy.hp])
	world.queue_free()


func _test_spark_instant() -> void:
	GameState.game_over = false
	var world := _make_world()
	var turret := _add_turret(world, "Yellow", Vector2(400, 300))
	var near := _add_enemy(world, Vector2(455, 300))
	turret.simulate(1.0 / 60.0)

	_check("spark: instant damage 50 within range 70", is_equal_approx(near.hp, 950.0), str(near.hp))
	_check("spark: no flying projectile", world.projectiles.is_empty())
	_check("spark: visual effect spawned", world.effects.size() == 1)

	var world2 := _make_world()
	var far_turret := _add_turret(world2, "Yellow", Vector2(400, 300))
	var far := _add_enemy(world2, Vector2(480, 300))
	far_turret.simulate(1.0 / 60.0)
	_check("spark: out of range 70 is not hit",
		is_equal_approx(far.hp, 1000.0) and far_turret.target == null,
		"hp=%.2f target=%s" % [far.hp, str(far_turret.target)])

	world.queue_free()
	world2.queue_free()


func _test_upgrade_bullet() -> void:
	GameState.game_over = false
	GameState.cash = 10000
	var turret := _make_turret("Blue")
	_check("bullet chain: starts Bullet", String(turret.def.get("weapon_type", "")) == "Bullet")

	turret.upgrade("damage")
	_check("bullet chain: level 1 keeps Bullet",
		String(turret.def.get("weapon_type", "")) == "Bullet",
		String(turret.def.get("weapon_type", "")))

	turret.upgrade("damage")
	_check("bullet chain: level 2 -> Bullet2",
		String(turret.def.get("weapon_type", "")) == "Bullet2",
		String(turret.def.get("weapon_type", "")))
	_check("bullet chain: weapon_script reassigned", turret.weapon_script != null)
	turret.queue_free()


func _test_no_cash() -> void:
	GameState.game_over = false
	GameState.cash = 5
	var turret := _make_turret("Blue")

	_check("no cash: can_upgrade false", not turret.can_upgrade("damage"))
	_check("no cash: upgrade returns false", not turret.upgrade("damage"))
	_check("no cash: cash unchanged", GameState.cash == 5, str(GameState.cash))
	_check("no cash: level stays 0", turret.damage_level == 0)
	_check("no cash: damage stays 15", is_equal_approx(turret.get_effective_damage(), 15.0))
	_check("no cash: cash_value stays 10", turret.cash_value == 10, str(turret.cash_value))
	turret.queue_free()


func _test_snapshot() -> void:
	GameState.game_over = false
	GameState.cash = 100
	var turret := _make_turret("Blue")
	var snap: Dictionary = turret.get_stats_snapshot()
	_check("snapshot: core keys",
		snap.has("damage") and snap.has("range") and snap.has("rate")
			and snap.has("levels") and snap.has("upgrade_costs") and snap.has("sell_value"))
	_check("snapshot: values",
		is_equal_approx(float(snap.get("damage", 0.0)), 15.0)
			and is_equal_approx(float(snap.get("range", 0.0)), 130.0)
			and int(snap.get("sell_value", 0)) == 7)
	var levels: Dictionary = snap.get("levels", {})
	var costs: Dictionary = snap.get("upgrade_costs", {})
	_check("snapshot: levels/costs",
		int(levels.get("damage", -1)) == 0 and int(costs.get("damage", -1)) == 20)
	turret.queue_free()
