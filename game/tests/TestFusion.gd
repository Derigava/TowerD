extends Node
## Fusion: заряжается от Green/Yellow и стреляет накопленным уроном.

const TurretScript := preload("res://scripts/entities/turret.gd")
const EnemyScript := preload("res://scripts/entities/enemy.gd")
const WorldScript := preload("res://scripts/world/game_world.gd")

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
	print("=== TestFusion ===")
	GameState.start_match({"mode": "debug", "difficulty": "easy", "map_id": "map1", "cash": 100000})
	_test_fusion_alone()
	_test_fusion_charged()
	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _make_world():
	var world = WorldScript.new()
	add_child(world)
	return world


func _add_turret(world, id: String, pos: Vector2):
	var turret = TurretScript.new()
	world.add_child(turret)
	turret.global_position = pos
	turret.setup(DataRegistry.get_turret(id), world)
	world.turrets.append(turret)
	return turret


func _add_enemy(world, pos: Vector2, hp: float = 50000000.0):
	var enemy = EnemyScript.new()
	world.add_child(enemy)
	enemy.setup(0, hp, 0.0, 1, PackedVector2Array([pos, pos + Vector2(10.0, 0.0)]))
	enemy.global_position = pos
	world.enemies.append(enemy)
	return enemy


func _test_fusion_alone() -> void:
	var world = _make_world()
	var fusion = _add_turret(world, "Fusion", Vector2(300.0, 300.0))
	var enemy = _add_enemy(world, Vector2(400.0, 300.0))
	_check("fusion: base damage 1M", is_equal_approx(fusion.get_effective_damage(), 1000000.0))
	var fired := false
	for i in 13:
		fusion.simulate(0.5)
		if enemy.hp < 50000000.0:
			fired = true
			break
	_check("fusion alone: fires after store time", fired, str(enemy.hp))
	_check("fusion alone: ~1M damage", is_equal_approx(enemy.hp, 49000000.0), str(enemy.hp))
	world.queue_free()


func _test_fusion_charged() -> void:
	var world = _make_world()
	var fusion = _add_turret(world, "Fusion", Vector2(300.0, 300.0))
	_add_turret(world, "Green", Vector2(330.0, 300.0))
	_add_turret(world, "Yellow", Vector2(340.0, 320.0))
	var enemy = _add_enemy(world, Vector2(400.0, 300.0))
	for i in 13:
		fusion.simulate(0.5)
		# Спутники тоже должны «кормить» Fusion.
		for t in world.turrets:
			if t != fusion:
				t.simulate(0.5)
	var damage_dealt: float = 50000000.0 - enemy.hp
	_check("fusion charged: fires", damage_dealt > 1000000.0, str(damage_dealt))
	_check("fusion charged: stored damage adds", damage_dealt > 1000400.0, str(damage_dealt))
	_check("fusion: no flying projectiles from feeders", world.projectiles.is_empty(),
		str(world.projectiles.size()))
	world.queue_free()
