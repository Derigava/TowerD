extends Node
## Регресс: турель должна стрелять повторно, а не один раз.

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
	print("=== TestTurretFire ===")
	GameState.start_match({"mode": "debug", "difficulty": "easy", "map_id": "map1", "cash": 10000})
	var world = WorldScript.new()
	add_child(world)
	var turret = TurretScript.new()
	world.add_child(turret)
	turret.global_position = Vector2(200.0, 200.0)
	turret.setup(DataRegistry.get_turret("Blue"), world)
	world.turrets.append(turret)

	var enemy = EnemyScript.new()
	world.add_child(enemy)
	enemy.setup(0, 10000.0, 0.0, 1, PackedVector2Array([Vector2(270.0, 200.0), Vector2(290.0, 200.0)]))
	enemy.global_position = Vector2(270.0, 200.0)
	world.enemies.append(enemy)

	var shots := 0
	var last_hp: float = enemy.hp
	for i in 300:
		world.simulate(1.0 / 60.0)
		if enemy.hp < last_hp:
			shots += 1
			last_hp = enemy.hp
	_check("turret fires repeatedly (>=5 hits / 5s)", shots >= 5, "shots=%d hp=%.1f" % [shots, enemy.hp])
	_check("turret cooldown cycles", turret.cooldown <= turret.get_fire_interval() + 0.001)
	_check("enemy alive", enemy.alive)
	_check("no leaked projectile lock", world.projectiles.size() < 20, str(world.projectiles.size()))

	# Цель умерла и освобождена — турель обязана переключиться, а не зависнуть.
	enemy.queue_free()
	await get_tree().process_frame
	var enemy2 = EnemyScript.new()
	world.add_child(enemy2)
	enemy2.setup(0, 10000.0, 0.0, 1, PackedVector2Array([Vector2(270.0, 200.0), Vector2(290.0, 200.0)]))
	enemy2.global_position = Vector2(270.0, 200.0)
	world.enemies.append(enemy2)
	var hp_before: float = enemy2.hp
	for i in 180:
		world.simulate(1.0 / 60.0)
	_check("reacquires after target freed", enemy2.hp < hp_before and turret.target == enemy2,
		"hp=%.1f target=%s" % [enemy2.hp, str(turret.target)])

	world.queue_free()
	await get_tree().process_frame

	# Все базовые/продвинутые типы должны стрелять повторно.
	for id in ["Blue", "Green", "Red", "Yellow", "Sniper", "Railgun"]:
		var w = WorldScript.new()
		add_child(w)
		var t = TurretScript.new()
		w.add_child(t)
		t.global_position = Vector2(200.0, 200.0)
		t.setup(DataRegistry.get_turret(id), w)
		w.turrets.append(t)
		var e = EnemyScript.new()
		w.add_child(e)
		e.setup(0, 100000000.0, 0.0, 1, PackedVector2Array([Vector2(250.0, 200.0), Vector2(300.0, 200.0)]))
		e.global_position = Vector2(250.0, 200.0)
		w.enemies.append(e)
		var hits := 0
		var hp: float = e.hp
		for i in 300:
			w.simulate(1.0 / 60.0)
			if e.hp < hp:
				hits += 1
				hp = e.hp
		_check("%s fires repeatedly" % id, hits >= 2, "hits=%d hp=%.1f" % [hits, e.hp])
		w.queue_free()
		await get_tree().process_frame
	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
