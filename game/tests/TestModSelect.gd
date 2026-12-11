extends Node
## Тесты экрана модов: item JSON, apply/clear/export/import, маршрут Main.

const MOD_SCENE := preload("res://scenes/screens/ModSelect.tscn")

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
	print("=== TestModSelect ===")
	Mods.clear_mod()
	var screen = MOD_SCENE.instantiate()
	add_child(screen)
	screen.setup({})
	await get_tree().process_frame

	_check("screen: item list populated", screen._item_list.item_count > 10, str(screen._item_list.item_count))

	# Выбираем GameSettings.
	var index := -1
	for i in screen._item_list.item_count:
		if String(screen._item_list.get_item_metadata(i)) == "GameSettings":
			index = i
			break
	_check("screen: GameSettings item exists", index >= 0)
	if index >= 0:
		screen._item_list.select(index)
		screen._on_item_selected(index)
		_check("screen: item editor not empty", screen._item_edit.text.length() > 10)

	screen._item_edit.text = '{"starting_cash_easy":777}'
	screen._on_apply_mod()
	_check("apply: mod active", Mods.is_active())
	_check("apply: starting_cash_easy 777", int(Mods.get_value("GameSettings", "starting_cash_easy", 0)) == 777)

	screen._on_export()
	_check("export: clipboard/text not empty", screen._mod_edit.text.length() > 10)

	screen._on_clear()
	_check("clear: mod inactive", not Mods.is_active())

	screen._mod_edit.text = '{"GameSettings":{"wave_size":7}}'
	screen._on_import()
	_check("import: active", Mods.is_active())
	_check("import: wave_size 7", int(Mods.get_value("GameSettings", "wave_size", 0)) == 7)

	Mods.clear_mod()
	screen.queue_free()
	await get_tree().process_frame

	# Маршрут Main.
	var main = load("res://scenes/Main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.show_screen("modselect", {})
	await get_tree().process_frame
	_check("main: routes modselect", main.get_current_screen_name() == "modselect")
	main.queue_free()
	await get_tree().process_frame

	Mods.clear_mod()
	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
