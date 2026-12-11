extends Node
## Автотесты боевого ядра (headless).
## Запуск: godot --headless --path game res://tests/TestCombat.tscn

const RoadPathScript := preload("res://scripts/core/road.gd")
const EnemyScript := preload("res://scripts/entities/enemy.gd")
const TurretScript := preload("res://scripts/entities/turret.gd")
const ProjectileScript := preload("res://scripts/entities/projectile.gd")
const WaveDirectorScript := preload("res://scripts/core/wave_director.gd")

var _passed := 0
var _failed := 0


func _ready() -> void:
	print("=== TestCombat ===")
	_test_road()
	_test_enemy()
	_test_turret()
	_test_projectile()
	_test_wave_director()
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


## Классические путевые точки (как в DataRegistry.FALLBACK_MAP).
func _classic_points() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(0, 446.2),
		Vector2(84, 382),
		Vector2(300.45, 382),
		Vector2(465.85, 223.6),
		Vector2(636.9, 223.6),
		Vector2(636.9, 382),
		Vector2(465.85, 382),
		Vector2(300.4, 223.6),
		Vector2(192.2, 223.6),
		Vector2(192.2, 35.8),
		Vector2(84, 35.8),
		Vector2(84, 129.1),
		Vector2(574.4, 129.1),
	])


func _test_road() -> void:
	var pts := _classic_points()
	var road = RoadPathScript.new()
	add_child(road)
	road.setup(pts)

	var expected := 0.0
	for i in pts.size() - 1:
		expected += pts[i].distance_to(pts[i + 1])

	_check("road: total length == sum of segments",
		absf(road.get_total_length() - expected) < 0.01,
		"got %.3f expected %.3f" % [road.get_total_length(), expected])
	_check("road: position_at(0) == first waypoint",
		road.position_at(0.0).is_equal_approx(pts[0]),
		str(road.position_at(0.0)))
	_check("road: position_at(total) == last waypoint",
		road.position_at(road.get_total_length()).is_equal_approx(pts[pts.size() - 1]))
	_check("road: progress_at(first) == 0",
		is_zero_approx(road.progress_at(pts[0])),
		str(road.progress_at(pts[0])))
	_check("road: progress_at(last) == 1",
		absf(road.progress_at(pts[pts.size() - 1]) - 1.0) < 0.0001)
	# Точка на 40 px ниже вершины второй точки дороги.
	var off := pts[2] + Vector2(0.0, 40.0)
	_check("road: distance_to_path ~= 40",
		absf(road.distance_to_path(off) - 40.0) < 0.5,
		str(road.distance_to_path(off)))
	road.queue_free()


func _test_enemy() -> void:
	var enemy = EnemyScript.new()
	add_child(enemy)
	var reached := [0]
	var deaths := [0]
	enemy.reached_base.connect(func(e): reached[0] += 1)
	enemy.died.connect(func(e): deaths[0] += 1)
	enemy.setup(0, 10.0, 50.0, 1, PackedVector2Array([Vector2(0, 0), Vector2(100, 0)]))

	_check("enemy: starts at first waypoint", enemy.global_position.is_equal_approx(Vector2(0, 0)))
	enemy.simulate(1.0)
	_check("enemy: moves speed*dt",
		absf(enemy.progress - 50.0) < 0.001 and enemy.global_position.is_equal_approx(Vector2(50, 0)),
		"progress=%.3f pos=%s" % [enemy.progress, str(enemy.global_position)])
	enemy.simulate(5.0)
	_check("enemy: reaches base and emits once",
		reached[0] == 1 and not enemy.alive and enemy.global_position.is_equal_approx(Vector2(100, 0)),
		"reached=%d alive=%s" % [reached[0], str(enemy.alive)])
	enemy.simulate(1.0)
	_check("enemy: no double reach signal", reached[0] == 1 and deaths[0] == 0)
	enemy.queue_free()

	var victim = EnemyScript.new()
	add_child(victim)
	var died := [0]
	victim.died.connect(func(e): died[0] += 1)
	victim.setup(3, 30.0, 60.0, 2, PackedVector2Array([Vector2(0, 0), Vector2(10, 0)]))
	victim.take_damage(20.0)
	_check("enemy: damage reduces hp, not dead yet", is_equal_approx(victim.hp, 10.0) and victim.alive)
	victim.take_damage(20.0)
	victim.take_damage(20.0)
	_check("enemy: death signal emitted once", died[0] == 1 and not victim.alive and is_zero_approx(victim.hp))
	victim.queue_free()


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


func _test_turret() -> void:
	var world := FakeTurretWorld.new()
	add_child(world)

	var enemy = EnemyScript.new()
	add_child(enemy)
	enemy.setup(0, 1000.0, 0.0, 1, PackedVector2Array([Vector2(100, 0)]))
	world.targets.append(enemy)

	var def := {
		"id": "Blue", "display_name": "Cannon", "cost": 10,
		"damage": 15.0, "range": 130.0, "rate": 100.0,
		"weapon_type": "Bullet", "color": "#3a7bd5",
	}
	var turret = TurretScript.new()
	add_child(turret)
	turret.setup(def, world)
	_check("turret: def stored", turret.def.get("id", "") == "Blue")

	var elapsed := 0.0
	while elapsed < 1.5:
		turret.simulate(1.0 / 60.0)
		elapsed += 1.0 / 60.0

	# rate 100 => 60/100 = 0.6 s; за 1.5 s ожидаем 3 выстрела (0, 0.6, 1.2).
	var shots: int = world.shots.size()
	_check("turret: fires every 0.6s (2..3 shots in 1.5s)", shots >= 2 and shots <= 3, "shots=%d" % shots)
	_check("turret: damage passed to world",
		shots > 0 and is_equal_approx(float(world.shots[0]["damage"]), 15.0))
	_check("turret: aims at target", absf(turret.angle) < 0.001 and turret.target == enemy)
	turret.queue_free()
	world.queue_free()


func _test_projectile() -> void:
	var enemy = EnemyScript.new()
	add_child(enemy)
	enemy.setup(0, 1000.0, 0.0, 1, PackedVector2Array([Vector2(200, 0)]))

	var projectile = ProjectileScript.new()
	add_child(projectile)
	projectile.setup(Vector2(0, 0), enemy, 40.0, {"color": "#e05353", "weapon_type": "Rocket"})

	var time := 0.0
	while projectile.alive and time < 2.0:
		projectile.simulate(1.0 / 60.0)
		time += 1.0 / 60.0
	_check("projectile: hits target", not projectile.alive and absf(enemy.hp - 960.0) < 0.001,
		"hp=%.2f alive=%s t=%.2f" % [enemy.hp, str(projectile.alive), time])
	_check("projectile: damage applied once", is_equal_approx(enemy.hp, 960.0))
	projectile.queue_free()

	var gone = EnemyScript.new()
	add_child(gone)
	gone.setup(0, 10.0, 0.0, 1, PackedVector2Array([Vector2(50, 0)]))
	var p2 = ProjectileScript.new()
	add_child(p2)
	p2.setup(Vector2(0, 0), gone, 10.0, {})
	gone.free()
	p2.simulate(1.0 / 60.0)
	_check("projectile: removed when target invalid", not p2.alive)
	p2.queue_free()
	enemy.queue_free()


class FakeWaveWorld:
	extends Node
	var enemies: Array = []
	var spawns: Array = []

	func spawn_enemy(p_type_index: int, p_hp: float, p_speed: float, p_bounty: int) -> Node2D:
		var node := Node2D.new()
		add_child(node)
		enemies.append(node)
		spawns.append({
			"type_index": p_type_index,
			"hp": p_hp,
			"speed": p_speed,
			"bounty": p_bounty,
		})
		return node

	func enemy_count() -> int:
		return enemies.size()


func _test_wave_director() -> void:
	# Сброс состояния вручную: GameState.start_match() обращается к DataRegistry,
	# который в текущей сборке может быть недоступен (см. отчёт).
	GameState.difficulty = "easy"
	GameState.wave = 0
	GameState.game_over = false
	GameState.running = true
	GameState.lives = 10
	GameState.cash = 30

	var world := FakeWaveWorld.new()
	add_child(world)
	var director = WaveDirectorScript.new()
	add_child(director)

	var announced: Array = []
	var on_wave := func(w): announced.append(w)
	Events.wave_started.connect(on_wave)

	director.setup(world, "easy", {"wave_size": 10})
	_check("wave: wave 1 announced", announced.size() == 1 and int(announced[0]) == 1 and GameState.wave == 1)

	var elapsed := 0.0
	while elapsed < 7.5:
		director.simulate(0.05)
		elapsed += 0.05

	var first: Dictionary = world.spawns[0] if not world.spawns.is_empty() else {}
	_check("wave: spawns 10 enemies", world.spawns.size() == 10 and director.spawn_left == 0,
		"spawns=%d left=%d" % [world.spawns.size(), director.spawn_left])
	_check("wave: wave 1 stats (hp 10, bounty 1, speed 60, type 0)",
		not first.is_empty()
			and is_equal_approx(float(first["hp"]), 10.0)
			and int(first["bounty"]) == 1
			and is_equal_approx(float(first["speed"]), 60.0)
			and int(first["type_index"]) == 0,
		str(first))

	# Пока враги живы — следующая волна не начинается.
	elapsed = 0.0
	while elapsed < 4.0:
		director.simulate(0.05)
		elapsed += 0.05
	_check("wave: waits while enemies alive", director.wave_num == 1 and GameState.wave == 1)

	# Зачищаем волну и прокручиваем паузу между волнами.
	for e in world.enemies:
		e.queue_free()
	world.enemies.clear()

	elapsed = 0.0
	while elapsed < 4.0:
		director.simulate(0.05)
		elapsed += 0.05
	_check("wave: advances after clear", director.wave_num == 2 and GameState.wave == 2 and announced.size() == 2,
		"wave_num=%d announced=%s" % [director.wave_num, str(announced)])
	_check("wave: wave 2 type index wraps", world.spawns.size() > 10
		and int(world.spawns[10]["type_index"]) == 1)

	Events.wave_started.disconnect(on_wave)
	director.queue_free()
	world.queue_free()
