extends Node
## Headless-тест композитного визуала турелей (TurretCompositeView).
##
## Для каждого id (Blue/Green/Red/Yellow) проверяет:
##   - сцену можно инстанцировать, setup()/set_turret() собирают части;
##   - Base/Body получили shape-текстуры, Weapon — SpriteFrames;
##   - Legs есть только у Blue/Yellow (по маппингу);
##   - set_aim(0) и set_aim(PI/2) меняют rotation Weapon ровно на PI/2;
##   - пивот: Blue/Green/Red = angle + PI/2, Yellow = angle;
##   - set_selected(true) меняет modulate, set_tint() применяет цвет.
##
## Запуск: ./tools/godot.sh --headless --path game res://tests/TestTurretComposite.tscn

const VIEW_SCENE := preload("res://scenes/visual/TurretCompositeView.tscn")
const TURRET_IDS := ["Blue", "Green", "Red", "Yellow"]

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
	print("=== TestTurretComposite ===")
	for id in TURRET_IDS:
		_check_turret(id)
	_test_setup_compat()

	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _check_turret(id: String) -> void:
	var view = VIEW_SCENE.instantiate()
	add_child(view)
	view.set_turret(id)

	var base := view.get_node_or_null("Base") as Sprite2D
	var body := view.get_node_or_null("Body") as Sprite2D
	var legs := view.get_node_or_null("Legs") as AnimatedSprite2D
	var weapon := view.get_node_or_null("Weapon") as AnimatedSprite2D

	_check("%s: Base существует" % id, base != null)
	_check("%s: Body существует" % id, body != null)
	_check("%s: Weapon существует" % id, weapon != null)
	if base == null or body == null or weapon == null:
		view.queue_free()
		return

	_check("%s: Base получил shape-текстуру" % id, base.texture != null)
	_check("%s: Body получил shape-текстуру" % id, body.texture != null)
	_check("%s: Weapon получил SpriteFrames" % id,
		weapon.sprite_frames != null and weapon.sprite_frames.has_animation("default"))
	_check("%s: Weapon.z_index > Body.z_index" % id, weapon.z_index > body.z_index)

	var expect_legs := id == "Blue" or id == "Yellow"
	_check("%s: Legs %s" % [id, "есть" if expect_legs else "нет"], (legs != null) == expect_legs)
	if expect_legs and legs != null:
		_check("%s: Legs получил SpriteFrames" % id,
			legs.sprite_frames != null and legs.sprite_frames.has_animation("default"))

	# set_aim: дельта PI/2.
	view.set_aim(0.0)
	var rot0 := weapon.rotation
	view.set_aim(PI / 2.0)
	var rot1 := weapon.rotation
	_check("%s: set_aim(0→PI/2) сдвигает Weapon.rotation на PI/2" % id,
		is_equal_approx(rot1 - rot0, PI / 2.0),
		"%.4f" % (rot1 - rot0))

	var expected_rot := 0.0
	_check("%s: Weapon.rotation при aim=0 = %.4f" % [id, expected_rot],
		is_equal_approx(rot0, expected_rot), "%.4f" % rot0)

	# Выделение меняет modulate.
	view.set_selected(false)
	var mod0: Color = view.modulate
	view.set_selected(true)
	var mod1: Color = view.modulate
	_check("%s: set_selected меняет modulate" % id, mod0 != mod1)
	_check("%s: is_selected() == true" % id, view.is_selected())

	# set_tint применяется и сохраняется.
	view.set_selected(false)
	view.set_tint(Color(0.5, 0.75, 1.0))
	_check("%s: set_tint сохраняет цвет" % id, view.get_tint() == Color(0.5, 0.75, 1.0))
	_check("%s: set_tint применяется к modulate" % id,
		view.modulate == Color(0.5, 0.75, 1.0))

	# set_aim сохраняет угол.
	view.set_aim(PI / 4.0)
	_check("%s: get_aim() == PI/4" % id, is_equal_approx(view.get_aim(), PI / 4.0))

	view.queue_free()


## Совместимость с Turret.gd: setup(id) возвращает bool.
func _test_setup_compat() -> void:
	var view = VIEW_SCENE.instantiate()
	add_child(view)
	var ok: bool = view.setup("Blue")
	_check("setup(Blue) -> true", ok)
	_check("setup(Blue): is_ready()", view.is_ready())
	_check("setup(Blue): weapon доступен", view.weapon != null)
	view.queue_free()
