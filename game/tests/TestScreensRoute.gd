extends Node
## Временная проверка роутинга Main (удаляется после прогона).

const MAIN_SCENE := preload("res://scenes/Main.tscn")

var _passed := 0
var _failed := 0


func _ready() -> void:
	await get_tree().process_frame
	var main: Node = MAIN_SCENE.instantiate()
	add_child(main)
	await get_tree().process_frame
	_check("menu on start", main.get_current_screen_name() == "menu", main.get_current_screen_name())

	main.show_screen("gamesselect", {"difficulty": "hard", "map_id": "map7"})
	await get_tree().process_frame
	await get_tree().process_frame
	_check("gamesselect route", main.get_current_screen_name() == "gamesselect", main.get_current_screen_name())

	Events.screen_requested.emit("menu", {})
	await get_tree().process_frame
	_check("back to menu", main.get_current_screen_name() == "menu", main.get_current_screen_name())

	main.show_screen("challengeselect", {"map_id": "map2"})
	await get_tree().process_frame
	await get_tree().process_frame
	_check("challengeselect route", main.get_current_screen_name() == "challengeselect", main.get_current_screen_name())

	Events.screen_requested.emit("menu", {})
	await get_tree().process_frame
	_check("back to menu again", main.get_current_screen_name() == "menu", main.get_current_screen_name())

	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _check(title: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS: " + title)
	else:
		_failed += 1
		print("FAIL: " + title + "  (" + detail + ")")
