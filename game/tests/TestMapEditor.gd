extends Node
## TestMapEditor (M6): документ, сохранение в user://save.json, DataRegistry,
## загрузка/удаление и роутинг Main -> mapping.
##
## Запуск:
##   godot --headless --path game res://tests/TestMapEditor.tscn

const EDITOR_SCENE := preload("res://scenes/screens/MappingEditor.tscn")
const MAIN_SCENE := preload("res://scenes/Main.tscn")

const SAVE_PATH := "user://save.json"

var _passed := 0
var _failed := 0
var _created_id := ""


func _ready() -> void:
	print("=== TestMapEditor ===")
	await _run_all()
	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	await get_tree().process_frame
	get_tree().quit(0 if _failed == 0 else 1)


func _run_all() -> void:
	var editor: Control = EDITOR_SCENE.instantiate()
	add_child(editor)
	await get_tree().process_frame

	_check("editor instantiates", editor != null and editor.is_inside_tree())
	_check("field is 720x480", editor.get_node("MapCanvas").size.is_equal_approx(Vector2(720, 480)),
		str(editor.get_node("MapCanvas").size))

	# --- валидация нового документа ---------------------------------------
	editor.new_map("Test Route")
	_check("empty map is invalid", editor.validate().size() >= 2, str(editor.validate()))
	_check("invalid map does not save", editor.save_map() == "")

	# --- построение карты через публичный API -----------------------------
	_check("add waypoint 1", editor.add_waypoint(Vector2(80, 400)))
	_check("add waypoint 2", editor.add_waypoint(Vector2(300, 400)))
	_check("add waypoint 3", editor.add_waypoint(Vector2(300, 220)))
	_check("waypoints = 3", editor.get_waypoint_count() == 3, str(editor.get_waypoint_count()))
	_check("duplicate rejected", not editor.add_waypoint(Vector2(80, 400)))
	_check("base unset blocks save", not editor.validate().is_empty())

	editor.set_base_point(Vector2(600, 100))
	_check("base is set", editor.has_base())
	_check("map is valid", editor.validate().is_empty(), str(editor.validate()))

	# --- insert / undo / remove -------------------------------------------
	_check("insert waypoint", editor.insert_waypoint(1, Vector2(200, 400)))
	_check("inserted count = 4", editor.get_waypoint_count() == 4, str(editor.get_waypoint_count()))
	_check("inserted at index 1",
		editor.get_waypoints()[1].distance_to(Vector2(200, 400)) < 0.2,
		str(editor.get_waypoints()[1]))
	_check("undo removes inserted", editor.undo())
	_check("undo count = 3", editor.get_waypoint_count() == 3, str(editor.get_waypoint_count()))
	_check("undo restores index 1",
		editor.get_waypoints()[1].distance_to(Vector2(300, 400)) < 0.2,
		str(editor.get_waypoints()[1]))
	_check("remove waypoint", editor.remove_waypoint(1) and editor.get_waypoint_count() == 2)
	_check("add waypoint after remove", editor.add_waypoint(Vector2(420, 180)))
	_check("final waypoints = 3", editor.get_waypoint_count() == 3)

	# --- save --------------------------------------------------------------
	var map_name := "Test Route %d" % Time.get_ticks_msec()
	editor.set_map_name(map_name)
	var map_id: String = editor.save_map()
	_created_id = map_id
	_check("save returns id", not map_id.is_empty(), map_id)
	_check("slug id is lowercase ascii", map_id == map_id.to_lower(),
		map_id)

	var stored := SaveGame.get_custom_map(map_id)
	_check("SaveGame stores map", not stored.is_empty())
	_check("stored name matches", String(stored.get("name", "")) == map_name,
		String(stored.get("name", "")))
	var stored_points: Array = stored.get("waypoints", [])
	_check("stored waypoint count", stored_points.size() == 3, str(stored_points.size()))
	if stored_points.size() == 3:
		_check("stored first waypoint",
			Vector2(float(stored_points[0].get("x", -1)), float(stored_points[0].get("y", -1)))
				.distance_to(Vector2(80, 400)) < 0.2,
			str(stored_points[0]))
		var stored_base: Dictionary = stored.get("base", {})
		_check("stored base",
			Vector2(float(stored_base.get("x", -1)), float(stored_base.get("y", -1)))
				.distance_to(Vector2(600, 100)) < 0.2,
			str(stored_base))

	# --- DataRegistry ------------------------------------------------------
	_check("registry knows custom map", DataRegistry.is_custom_map(map_id))
	var registry_map := DataRegistry.get_map(map_id)
	_check("registry map has waypoints",
		Array(registry_map.get("waypoints", [])).size() == 3,
		str(registry_map.get("waypoints", [])))
	_check("registry map has base", registry_map.has("base"))
	var listed := DataRegistry.map_list().filter(func(entry: Dictionary) -> bool:
		return String(entry.get("id", "")) == map_id)
	_check("map_list includes custom", listed.size() == 1 and bool(listed[0].get("custom", false)),
		str(listed))

	# --- persistence: только user://save.json ------------------------------
	SaveGame.save_game()
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(file.get_as_text()) if file != null else null
	var disk_maps: Dictionary = parsed.get("custom_maps", {}) if typeof(parsed) == TYPE_DICTIONARY else {}
	_check("map persisted to user://save.json", disk_maps.has(map_id), SAVE_PATH)

	# --- load back into a fresh document ----------------------------------
	editor.new_map("")
	_check("new clears waypoints", editor.get_waypoint_count() == 0)
	_check("load restores map", editor.load_map(map_id))
	_check("loaded waypoints = 3", editor.get_waypoint_count() == 3)
	_check("loaded base", editor.get_base_point().distance_to(Vector2(600, 100)) < 0.2)
	_check("loaded id", editor.get_current_id() == map_id)

	# --- Play Test emits a match request ----------------------------------
	var requests: Array = []
	var capture := func(screen_name: String, params: Dictionary) -> void:
		requests.append({"screen": screen_name, "params": params})
	Events.screen_requested.connect(capture)
	editor.play_test()
	Events.screen_requested.disconnect(capture)
	_check("play test emits game request", requests.size() == 1, str(requests))
	if requests.size() == 1:
		var request: Dictionary = requests[0]
		var params: Dictionary = request["params"]
		_check("play screen = game", String(request["screen"]) == "game")
		_check("play map_id matches", String(params.get("map_id", "")) == map_id)
		_check("play difficulty easy", String(params.get("difficulty", "")) == "easy")
		_check("play mode normal", String(params.get("mode", "")) == "normal")
		_check("play cash 30", int(params.get("cash", 0)) == 30)

	# --- delete + cleanup --------------------------------------------------
	_check("delete map", editor.delete_map(map_id))
	_check("SaveGame map removed", SaveGame.get_custom_map(map_id).is_empty())
	_check("registry map removed", not DataRegistry.is_custom_map(map_id))
	_check("map_list no custom entry", DataRegistry.map_list().filter(func(entry: Dictionary) -> bool:
		return String(entry.get("id", "")) == map_id).is_empty())
	SaveGame.save_game()
	var file_after := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var parsed_after: Variant = JSON.parse_string(file_after.get_as_text()) if file_after != null else null
	var disk_after: Dictionary = parsed_after.get("custom_maps", {}) if typeof(parsed_after) == TYPE_DICTIONARY else {}
	_check("no map trash in user://save.json", not disk_after.has(map_id))

	editor.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	# --- Main routing ------------------------------------------------------
	var main: Node = MAIN_SCENE.instantiate()
	add_child(main)
	await get_tree().process_frame
	main.show_screen("mapping", {})
	await get_tree().process_frame
	await get_tree().process_frame
	_check("Main routes mapping", main.get_current_screen_name() == "mapping",
		main.get_current_screen_name())
	main.show_screen("menu", {})
	await get_tree().process_frame
	_check("Main returns to menu", main.get_current_screen_name() == "menu",
		main.get_current_screen_name())
	main.queue_free()
	await get_tree().process_frame

	# Страховка, если тест упал до delete_map.
	if not _created_id.is_empty() and not SaveGame.get_custom_map(_created_id).is_empty():
		SaveGame.delete_custom_map(_created_id)
		DataRegistry.unregister_custom_map(_created_id)
		SaveGame.save_game()


func _check(title: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS: " + title)
	else:
		_failed += 1
		print("FAIL: " + title + ("" if detail.is_empty() else "  (" + detail + ")"))
