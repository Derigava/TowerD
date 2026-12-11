extends Node
## Тесты продвинутых турелей: Sniper, Railgun и модификаторы-ауры.

const TurretScript := preload("res://scripts/entities/turret.gd")
const EnemyScript := preload("res://scripts/entities/enemy.gd")
const GameWorldScript := preload("res://scripts/world/game_world.gd")

var _passed := 0
var _failed := 0


func _check(label: String, condition: bool, detail: String = "") -> void:
	if condition:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		print("FAIL: ", label, ("  (" + detail + ")") if detail != "" else "")


func _ready() -> void:
	print("=== TestAdvancedTurrets ===")
	GameState.start_match({"mode": "debug", "difficulty": "easy", "cash": 1000000, "lives": 10})
	_test_data()
	_test_sniper()
	_test_railgun()
	_test_modifiers()
	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_data() -> void:
	var sniper: Dictionary = DataRegistry.get_turret("Sniper")
	_check("sniper cost 12000", int(sniper.get("cost", 0)) == 12000)
	_check("sniper 3000000/300/30",
		is_equal_approx(float(sniper.get("damage", 0)), 3000000.0)
			and is_equal_approx(float(sniper.get("range", 0)), 300.0)
			and is_equal_approx(float(sniper.get("rate", 0)), 30.0))
	_check("sniper weapon BulletSniper", String(sniper.get("weapon_type", "")) == "BulletSniper")

	var rail: Dictionary = DataRegistry.get_turret("Railgun")
	_check("railgun cost 12000", int(rail.get("cost", 0)) == 12000)
	_check("railgun 4000000/300/30",
		is_equal_approx(float(rail.get("damage", 0)), 4000000.0)
			and is_equal_approx(float(rail.get("range", 0)), 300.0)
			and is_equal_approx(float(rail.get("rate", 0)), 30.0))
	_check("railgun weapon RailLaser", String(rail.get("weapon_type", "")) == "RailLaser")

	var damage_up: Dictionary = DataRegistry.get_turret("DamageUp")
	_check("DamageUp subtype modifier", String(damage_up.get("turret_subtype", "")) == "modifier")
	_check("DamageUp damage mult +0.4",
		is_equal_approx(float(damage_up.get("parameters", {}).get("modify_up_damage_mult", 0.0)), 0.4))


func _make_world():
	var world = GameWorldScript.new()
	add_child(world)
	world.setup({"mode": "normal", "difficulty": "easy", "map_id": "map1"})
	return world


func _add_turret(world, id: String, pos: Vector2):
	var turret = TurretScript.new()
	world.add_child(turret)
	turret.global_position = pos
	turret.setup(DataRegistry.get_turret(id), world)
	world.turrets.append(turret)
	return turret


func _add_enemy(world, pos: Vector2, hp: float = 10000000.0):
	var enemy = EnemyScript.new()
	world.add_child(enemy)
	enemy.setup(0, hp, 0.0, 1, PackedVector2Array([pos]))
	enemy.global_position = pos
	world.enemies.append(enemy)
	return enemy


func _test_sniper() -> void:
	var world = _make_world()
	var sniper = _add_turret(world, "Sniper", Vector2(50.0, 50.0))
	var enemy = _add_enemy(world, Vector2(250.0, 50.0), 10000000.0)
	sniper.simulate(1.0 / 60.0)
	_check("sniper hits instantly for 3M", is_equal_approx(enemy.hp, 7000000.0), str(enemy.hp))
	_check("sniper has no flying projectile", world.projectiles.is_empty())
	_check("sniper visual effect spawned", world.effects.size() == 1)
	world.queue_free()


func _test_railgun() -> void:
	var world = _make_world()
	var railgun = _add_turret(world, "Railgun", Vector2(20.0, 100.0))
	var a = _add_enemy(world, Vector2(120.0, 100.0))
	var b = _add_enemy(world, Vector2(220.0, 100.0))
	var c = _add_enemy(world, Vector2(319.0, 100.0))
	var off = _add_enemy(world, Vector2(170.0, 140.0))
	railgun.simulate(1.0 / 60.0)
	_check("railgun hits first", is_equal_approx(a.hp, 6000000.0), str(a.hp))
	_check("railgun pierces second", is_equal_approx(b.hp, 6000000.0), str(b.hp))
	_check("railgun pierces third", is_equal_approx(c.hp, 6000000.0), str(c.hp))
	_check("railgun misses off-line enemy", is_equal_approx(off.hp, 10000000.0), str(off.hp))
	_check("railgun effect spawned", world.effects.size() == 1)
	world.queue_free()


func _modifier_case(modifier_id: String, expected: Dictionary) -> void:
	var world = _make_world()
	var blue = _add_turret(world, "Blue", Vector2(200.0, 200.0))
	var mod = _add_turret(world, modifier_id, Vector2(240.0, 200.0))
	var before_damage := blue.get_effective_damage()
	var before_range := blue.get_effective_range()
	var before_rate := blue.get_effective_rate()
	mod.simulate(1.0 / 60.0)
	_check("%s: aura applied; damage" % modifier_id,
		is_equal_approx(blue.get_effective_damage(), float(expected["damage"])),
		"before=%.2f now=%.2f" % [before_damage, blue.get_effective_damage()])
	_check("%s: range" % modifier_id,
		is_equal_approx(blue.get_effective_range(), float(expected["range"])),
		"before=%.2f now=%.2f" % [before_range, blue.get_effective_range()])
	_check("%s: rate" % modifier_id,
		is_equal_approx(blue.get_effective_rate(), float(expected["rate"])),
		"before=%.2f now=%.2f" % [before_rate, blue.get_effective_rate()])
	world.sell_turret(mod)
	_check("%s: sold removes aura" % modifier_id,
		is_equal_approx(blue.get_effective_damage(), before_damage)
			and is_equal_approx(blue.get_effective_range(), before_range)
			and is_equal_approx(blue.get_effective_rate(), before_rate))
	world.queue_free()


func _test_modifiers() -> void:
	# AS2 modifyStat: (base + added) * mult, где базовый mult = 1.
	# DamageUp: +0.4 mult => 15*1.4 = 21.
	_modifier_case("DamageUp", {"damage": 21.0, "range": 130.0, "rate": 100.0})
	# RangeUp: +100 add => 130+100 = 230.
	_modifier_case("RangeUp", {"damage": 15.0, "range": 230.0, "rate": 100.0})
	# RateUp: +1.2 mult => 100*2.2 = 220.
	_modifier_case("RateUp", {"damage": 15.0, "range": 130.0, "rate": 220.0})
	# Exchange-версии: отрицательные множители.
	_modifier_case("RangeUpExchange", {
		"damage": 15.0, "range": 230.0, "rate": 100.0 * 0.75,
	})
