extends Node
## Тесты Targeter/join и Combonly/комбо (первый срез).

const TurretScript := preload("res://scripts/entities/turret.gd")
const EnemyScript := preload("res://scripts/entities/enemy.gd")
const WorldScript := preload("res://scripts/world/game_world.gd")
const ComboBlackHoleScript := preload("res://scripts/weapons/combo/combo_blackhole.gd")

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
	print("=== TestCombos ===")
	GameState.start_match({"mode": "debug", "difficulty": "easy", "cash": 1000000, "lives": 10})
	_test_targeter_join()
	_test_combos()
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


func _test_targeter_join() -> void:
	var world = _make_world()
	var targeter = _add_turret(world, "Targeter", Vector2(300.0, 300.0))
	var a = _add_turret(world, "Yellow", Vector2(330.0, 300.0))
	var b = _add_turret(world, "Yellow", Vector2(350.0, 310.0))
	var c = _add_turret(world, "Yellow", Vector2(365.0, 295.0))
	var far = _add_turret(world, "Yellow", Vector2(400.0, 300.0))
	var enemy = _add_enemy(world, Vector2(300.0, 380.0))

	targeter.simulate(1.0 / 60.0)
	_check("targeter: joined max 3", targeter.joined.size() == 3, str(targeter.joined.size()))
	_check("targeter: nearest in joined", targeter.joined.has(a) and targeter.joined.has(b) and targeter.joined.has(c))
	_check("targeter: far turret not joined", not targeter.joined.has(far))
	_check("targeter: target acquired", targeter.target == enemy, str(targeter.target))
	_check("join: joined_by set", a.joined_by == targeter)

	# Жёлтая (range 70) не достаёт до цели сама, но получает цель Targeter'а.
	a.simulate(1.0 / 60.0)
	_check("join: shared target used", a.target == enemy, str(a.target))

	world.sell_turret(targeter)
	_check("targeter sold: joins released", a.joined_by == null and b.joined_by == null)
	world.queue_free()


func _setup_combo_world(colors: Array, enemy_hp: float = 50000000.0) -> Array:
	var world = _make_world()
	var combonly = _add_turret(world, "Combonly", Vector2(300.0, 300.0))
	var positions := [
		Vector2(330.0, 300.0), Vector2(340.0, 320.0), Vector2(350.0, 300.0),
		Vector2(320.0, 325.0), Vector2(355.0, 320.0),
	]
	for i in colors.size():
		_add_turret(world, String(colors[i]), positions[i])
	var enemy = _add_enemy(world, Vector2(400.0, 300.0), enemy_hp)
	return [world, combonly, enemy]


func _test_combos() -> void:
	# 1 Red + 1 Blue -> clusterbomb (7M).
	var setup1 = _setup_combo_world(["Red", "Blue"])
	var world1 = setup1[0]
	var comb1 = setup1[1]
	var enemy1 = setup1[2]
	comb1.simulate(0.25)
	_check("combo: red + blue -> clusterbomb", comb1.combo_type == "clusterbomb", comb1.combo_type)
	_check("clusterbomb: damage 7M", is_equal_approx(enemy1.hp, 43000000.0), str(enemy1.hp))
	_check("clusterbomb: visual effect", world1.effects.size() == 1, str(world1.effects.size()))
	var hp_after: float = enemy1.hp
	comb1.simulate(0.1)
	_check("clusterbomb: recharge blocks repeat", is_equal_approx(enemy1.hp, hp_after))
	world1.queue_free()

	# 2 Blue -> landmine (9M).
	var setup2 = _setup_combo_world(["Blue", "Blue"])
	var world2 = setup2[0]
	var comb2 = setup2[1]
	var enemy2 = setup2[2]
	comb2.simulate(0.25)
	_check("combo: 2 blue -> landmine", comb2.combo_type == "landmine", comb2.combo_type)
	_check("landmine: damage 9M", is_equal_approx(enemy2.hp, 41000000.0), str(enemy2.hp))
	world2.queue_free()

	# 3 Yellow + 1 Green -> blackhole.
	var setup3 = _setup_combo_world(["Yellow", "Yellow", "Yellow", "Green"])
	var world3 = setup3[0]
	var comb3 = setup3[1]
	var enemy3 = setup3[2]
	var extra3 = _add_enemy(world3, Vector2(450.0, 300.0))
	comb3.simulate(0.25)
	_check("combo: 3 yellow + green -> blackhole", comb3.combo_type == "blackhole", comb3.combo_type)
	_check("blackhole: effect spawned", world3.effects.size() == 1 and world3.effects[0].get_script() == ComboBlackHoleScript,
		str(world3.effects.size()))
	var before_pos: Vector2 = extra3.global_position
	world3.simulate(0.5)
	_check("blackhole: pulls enemy", extra3.global_position.distance_to(before_pos) > 0.5,
		"moved=%.2f" % extra3.global_position.distance_to(before_pos))
	world3.queue_free()

	# 2 Yellow + Green + Blue -> shockwave (1M у Combonly).
	var setup4 = _setup_combo_world(["Yellow", "Yellow", "Green", "Blue"])
	var world4 = setup4[0]
	var comb4 = setup4[1]
	var enemy4 = setup4[2]
	comb4.simulate(0.25)
	_check("combo: 2 yellow + green + blue -> shockwave", comb4.combo_type == "shockwave", comb4.combo_type)
	_check("shockwave: damage 1M", is_equal_approx(enemy4.hp, 49000000.0), str(enemy4.hp))
	world4.queue_free()

	# 2 Blue + Red -> nuke (60M; цель 100M).
	var setup5 = _setup_combo_world(["Blue", "Blue", "Red"], 100000000.0)
	var world5 = setup5[0]
	var comb5 = setup5[1]
	var enemy5 = setup5[2]
	comb5.simulate(0.25)
	_check("combo: 2 blue + red -> nuke", comb5.combo_type == "nuke", comb5.combo_type)
	_check("nuke: damage 60M", is_equal_approx(enemy5.hp, 40000000.0), str(enemy5.hp))
	world5.queue_free()

	# Red + Green + Blue -> laser_clusterbomb (4M).
	var setup6 = _setup_combo_world(["Red", "Green", "Blue"])
	var world6 = setup6[0]
	var comb6 = setup6[1]
	var enemy6 = setup6[2]
	comb6.simulate(0.25)
	_check("combo: red+green+blue -> laser_clusterbomb", comb6.combo_type == "laser_clusterbomb", comb6.combo_type)
	_check("laser_clusterbomb: damage 4M", is_equal_approx(enemy6.hp, 46000000.0), str(enemy6.hp))
	world6.queue_free()

	# 2 Red + 2 Blue + Green -> big_laser_cluster_landmine (9M).
	var setup7 = _setup_combo_world(["Red", "Red", "Blue", "Blue", "Green"])
	var world7 = setup7[0]
	var comb7 = setup7[1]
	var enemy7 = setup7[2]
	comb7.simulate(0.25)
	_check("combo: 2r+2b+g -> big_laser_cluster_landmine",
		comb7.combo_type == "big_laser_cluster_landmine", comb7.combo_type)
	_check("big_laser_cluster_landmine: damage 9M",
		is_equal_approx(enemy7.hp, 41000000.0), str(enemy7.hp))
	world7.queue_free()
