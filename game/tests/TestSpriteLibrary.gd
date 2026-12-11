extends Node
## Автотесты SpriteLibrary и визуальных префабов (headless).
## Запуск:
##   godot --headless --path game res://tests/TestSpriteLibrary.tscn

const SpriteLibraryScript := preload("res://scripts/visual/sprite_library.gd")
const PreviewBoardScene := preload("res://scenes/visual/PreviewBoard.tscn")
const TurretViewScene := preload("res://scenes/visual/TurretView.tscn")

var _passed := 0
var _failed := 0


func _ready() -> void:
	print("=== TestSpriteLibrary ===")
	_test_manifest()
	_test_frames()
	_test_lookup()
	_test_turret_view()
	await _test_preview_board()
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


func _test_manifest() -> void:
	_check("manifest: загружается", SpriteLibraryScript.is_manifest_loaded())
	_check("manifest: sprite_count == 832",
		SpriteLibraryScript.get_sprite_count() == 832,
		"got %d" % SpriteLibraryScript.get_sprite_count())
	_check("manifest: frame_total == 1319",
		SpriteLibraryScript.get_frame_total() == 1319,
		"got %d" % SpriteLibraryScript.get_frame_total())


func _test_frames() -> void:
	var turret := SpriteLibraryScript.get_frames("TurretBlue")
	_check("frames: TurretBlue имеет кадры",
		turret.get_frame_count("default") > 0,
		"frames=%d" % turret.get_frame_count("default"))

	var info: Dictionary = SpriteLibraryScript.get_info("TurretBlue")
	_check("info: TurretBlue width/height > 0",
		int(info.get("width", 0)) > 0 and int(info.get("height", 0)) > 0,
		str(info))

	# В манифесте Attacker0 реально 9 кадров (задача предполагала 2 — сверено).
	var attacker := SpriteLibraryScript.get_frames("Attacker0")
	_check("frames: Attacker0 == 9 кадров",
		attacker.get_frame_count("default") == 9,
		"frames=%d" % attacker.get_frame_count("default"))

	# char_id из манифеста: Attacker0 = 710.
	var by_id := SpriteLibraryScript.get_frames_by_char_id(710)
	_check("frames: char_id 710 (Attacker0) == 9 кадров",
		by_id.get_frame_count("default") == 9,
		"frames=%d" % by_id.get_frame_count("default"))

	# Неизвестный символ не должен ронять игру: пустой SpriteFrames.
	var missing := SpriteLibraryScript.get_frames("__NoSuchSprite__")
	_check("frames: неизвестный символ -> пустой SpriteFrames",
		missing != null and missing.get_frame_count("default") == 0)


func _test_lookup() -> void:
	_check('find_symbol("turrets.TurretBlue") == "TurretBlue"',
		SpriteLibraryScript.find_symbol("turrets.TurretBlue") == "TurretBlue",
		SpriteLibraryScript.find_symbol("turrets.TurretBlue"))
	_check('find_symbol("PlayerBase") == "PlayerBase"',
		SpriteLibraryScript.find_symbol("PlayerBase") == "PlayerBase",
		SpriteLibraryScript.find_symbol("PlayerBase"))
	_check('find_symbol("attacker0") == "Attacker0" (без регистра)',
		SpriteLibraryScript.find_symbol("attacker0") == "Attacker0",
		SpriteLibraryScript.find_symbol("attacker0"))
	_check('find_symbol("__nope__") == ""',
		SpriteLibraryScript.find_symbol("__nope__") == "")


func _test_turret_view() -> void:
	var view := TurretViewScene.instantiate()
	add_child(view)
	view.call("set_symbol", "TurretRed")
	view.call("set_rotation_deg", 45.0)
	view.call("set_selected", true)
	var sprite := view.get_node_or_null("Sprite") as AnimatedSprite2D
	_check("view: TurretView применяет символ и поворот",
		sprite != null
			and sprite.sprite_frames != null
			and sprite.sprite_frames.get_frame_count("default") > 0
			and is_equal_approx(sprite.rotation, deg_to_rad(45.0)),
		"rotation=%.3f" % (sprite.rotation if sprite != null else 0.0))
	view.queue_free()


func _test_preview_board() -> void:
	var board := PreviewBoardScene.instantiate()
	add_child(board)
	await get_tree().process_frame

	var view_count := 0
	for child in board.get_children():
		if child.has_method("set_symbol"):
			view_count += 1

	_check("preview: PreviewBoard инстанцируется", board.is_inside_tree())
	_check("preview: построено 16 витринных элементов", view_count == 16,
		"views=%d" % view_count)
	board.queue_free()
	await get_tree().process_frame
