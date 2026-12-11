extends Node
## Смоук-тест экранов выбора игры и челленджей.

const GameSelectScene := preload("res://scenes/screens/GameSelect.tscn")
const ChallengeSelectScene := preload("res://scenes/screens/ChallengeSelect.tscn")

var _passed := 0
var _failed := 0


func _check(label: String, condition: bool, detail: String = "") -> void:
	if condition:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		print("FAIL: ", label, ("  (" + detail + ")") if detail != "" else "")


func _button_texts(root: Node) -> Array[String]:
	var out: Array[String] = []
	for node in root.find_children("*", "Button", true, false):
		out.append((node as Button).text)
	return out


func _ready() -> void:
	print("=== TestScreens ===")

	var gs = GameSelectScene.instantiate()
	add_child(gs)
	if gs.has_method("setup"):
		gs.setup({})
	await get_tree().process_frame
	var gs_buttons := _button_texts(gs)
	_check("GameSelect builds buttons", gs_buttons.size() > 10, str(gs_buttons.size()))
	_check("GameSelect has Start Campaign", gs_buttons.any(func(t): return t.contains("Campaign")))
	_check("GameSelect has Back", gs_buttons.any(func(t): return t.contains("Back")))
	_check("GameSelect lists 13 maps", gs_buttons.filter(func(t): return t != "" and not t.contains("Back") and not t.contains("Campaign")).size() >= 13,
		str(gs_buttons.size()))
	gs.queue_free()
	await get_tree().process_frame

	var cs = ChallengeSelectScene.instantiate()
	add_child(cs)
	if cs.has_method("setup"):
		cs.setup({})
	await get_tree().process_frame
	var cs_buttons := _button_texts(cs)
	_check("ChallengeSelect builds buttons", cs_buttons.size() > 10, str(cs_buttons.size()))
	_check("ChallengeSelect has Play", cs_buttons.any(func(t): return t.contains("Play")))
	_check("ChallengeSelect lists 14 presets", cs_buttons.filter(func(t): return t != "" and not t.contains("Play") and not t.contains("Back")).size() >= 14,
		str(cs_buttons.size()))
	cs.queue_free()
	await get_tree().process_frame

	_check("DataRegistry has 14 presets", DataRegistry.challenge_list().size() == 14)
	_check("DataRegistry has 13 maps", DataRegistry.map_list().size() == 13)

	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
