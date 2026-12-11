extends Node
## Проверка всех 13 карт: данные, геометрия, загрузка в GameWorld.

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


func _road_length(points: Array) -> float:
	var total := 0.0
	for i in range(points.size() - 1):
		var a := Vector2(float(points[i].get("x", 0.0)), float(points[i].get("y", 0.0)))
		var b := Vector2(float(points[i + 1].get("x", 0.0)), float(points[i + 1].get("y", 0.0)))
		total += a.distance_to(b)
	return total


func _ready() -> void:
	print("=== TestMaps ===")
	var maps: Array[Dictionary] = DataRegistry.map_list()
	_check("13 maps listed", maps.size() == 13, str(maps.size()))
	_check("Classic map present", maps.any(func(m): return m["id"] == "map1"))
	_check("Tutorial map present", maps.any(func(m): return m["id"] == "tutorial"))

	for entry in maps:
		var id := String(entry.get("id", ""))
		var map: Dictionary = DataRegistry.get_map(id)
		var waypoints: Array = map.get("waypoints", [])
		var base: Dictionary = map.get("base", {})
		var bx := float(base.get("x", -1.0))
		var by := float(base.get("y", -1.0))

		_check("%s: has >= 2 waypoints" % id, waypoints.size() >= 2, str(waypoints.size()))
		_check("%s: base inside 720x480" % id, bx >= 0.0 and bx <= 720.0 and by >= 0.0 and by <= 480.0,
			"base=(%.1f, %.1f)" % [bx, by])
		var inside := true
		for wp in waypoints:
			var wx := float(wp.get("x", 0.0))
			var wy := float(wp.get("y", 0.0))
			if wx < -8.0 or wx > 728.0 or wy < -8.0 or wy > 488.0:
				inside = false
				break
		_check("%s: waypoints inside play area" % id, inside)
		_check("%s: road length > 0" % id, _road_length(waypoints) > 0.0)

		GameState.start_match({"mode": "normal", "difficulty": "easy", "map_id": id})
		var world = GameWorldScript.new()
		add_child(world)
		world.setup({"mode": "normal", "difficulty": "easy", "map_id": id})
		_check("%s: GameWorld loaded" % id, world.map_name != "" and world.waypoints.size() == waypoints.size(),
			"name=%s wp=%d/%d" % [world.map_name, world.waypoints.size(), waypoints.size()])
		_check("%s: base position applied" % id, world.base_position.distance_to(Vector2(bx, by)) < 0.01)
		_check("%s: wave started" % id, GameState.wave >= 1, str(GameState.wave))
		world.queue_free()
		await get_tree().process_frame

	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
