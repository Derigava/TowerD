extends Node
## Кастомная карта из редактора должна играться через GameWorld.

const GameWorldScript := preload("res://scripts/world/game_world.gd")
const MAP_ID := "qa-custom-map"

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
	print("=== TestCustomMap ===")
	var data := {
		"name": "QA Custom",
		"base": {"x": 620.0, "y": 400.0},
		"waypoints": [
			{"x": 20.0, "y": 40.0},
			{"x": 300.0, "y": 40.0},
			{"x": 300.0, "y": 300.0},
			{"x": 620.0, "y": 300.0},
		],
	}
	SaveGame.save_custom_map(MAP_ID, data)
	_check("SaveGame stores custom map", not SaveGame.get_custom_map(MAP_ID).is_empty())
	_check("DataRegistry knows custom map", DataRegistry.is_custom_map(MAP_ID))

	var listed := DataRegistry.map_list()
	_check("map_list includes custom", listed.any(func(m): return m["id"] == MAP_ID and bool(m.get("custom", false))))

	GameState.start_match({"mode": "normal", "difficulty": "easy", "map_id": MAP_ID, "cash": 30, "lives": 10})
	var world = GameWorldScript.new()
	add_child(world)
	world.setup({"mode": "normal", "difficulty": "easy", "map_id": MAP_ID})
	_check("world loads custom name", world.map_name == "QA Custom", world.map_name)
	_check("world loads 4 waypoints", world.waypoints.size() == 4, str(world.waypoints.size()))
	_check("world loads base", world.base_position.distance_to(Vector2(620.0, 400.0)) < 0.01,
		str(world.base_position))
	_check("wave starts on custom map", GameState.wave >= 1, str(GameState.wave))
	world.queue_free()
	await get_tree().process_frame

	SaveGame.delete_custom_map(MAP_ID)
	_check("delete removes registry map", not DataRegistry.is_custom_map(MAP_ID))
	_check("delete removes save map", SaveGame.get_custom_map(MAP_ID).is_empty())

	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
