extends Node
## Челленджи: wavesize/wavespeed списками циклируются по волнам.

const WaveDirectorScript := preload("res://scripts/core/wave_director.gd")

var _passed := 0
var _failed := 0


class FakeWorld extends Node:
	var spawned: Array = []
	var alive_count := 0

	func spawn_enemy(type_index: int, hp: float, speed: float, bounty: int):
		spawned.append({"type": type_index, "hp": hp, "speed": speed, "bounty": bounty})
		alive_count += 1
		return self

	func enemy_count() -> int:
		return alive_count


func _check(label: String, condition: bool, detail: String = "") -> void:
	if condition:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		print("FAIL: ", label, ("  (" + detail + ")") if detail != "" else "")


func _ready() -> void:
	print("=== TestWaveLists ===")
	GameState.start_match({"mode": "challenge", "difficulty": "easy", "map_id": "map1", "cash": 30, "lives": 10})
	var world := FakeWorld.new()
	add_child(world)
	var director = WaveDirectorScript.new()
	add_child(director)
	director.setup(world, "easy", {
		"wave_size": 3,
		"wave_size_list": [3, 2, 1],
		"speed": 60.0,
		"speed_list": [60, 90],
		"spawn_interval": 0.1,
		"interwave": 0.1,
	})

	_check("wave1 size 3", director.wave_size == 3)
	_check("wave1 speed 60", is_equal_approx(director.wave_speed, 60.0))
	# Промотать первую волну.
	for i in 100:
		director.simulate(0.1)
		if world.spawned.size() >= 3:
			break
	_check("wave1 spawned 3", world.spawned.size() == 3, str(world.spawned.size()))
	_check("wave1 speeds 60", world.spawned[0]["speed"] == 60.0)

	# Убить всех, дождаться следующей волны.
	world.alive_count = 0
	for i in 20:
		director.simulate(0.1)
		if director.wave_num >= 2:
			break
	_check("wave2 started", director.wave_num == 2, str(director.wave_num))
	_check("wave2 size 2", director.wave_size == 2, str(director.wave_size))
	_check("wave2 speed 90", is_equal_approx(director.wave_speed, 90.0), str(director.wave_speed))

	for i in 100:
		director.simulate(0.1)
		if world.spawned.size() >= 5:
			break
	var wave2_speeds: Array = []
	for entry in world.spawned.slice(3):
		wave2_speeds.append(entry["speed"])
	_check("wave2 spawned 2 at 90", wave2_speeds.size() == 2 and wave2_speeds[0] == 90.0, str(wave2_speeds))

	# Третья волна: size 1, speed снова 60 (цикл).
	world.alive_count = 0
	for i in 20:
		director.simulate(0.1)
		if director.wave_num >= 3:
			break
	_check("wave3 size 1", director.wave_size == 1, str(director.wave_size))
	_check("wave3 speed 60 (cycle)", is_equal_approx(director.wave_speed, 60.0), str(director.wave_speed))

	world.queue_free()
	director.queue_free()
	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
