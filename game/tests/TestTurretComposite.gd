extends Node
## Тесты композитного визуала турелей (TurretCompositeView).

const CompositeScene := preload("res://scenes/visual/TurretCompositeView.tscn")
const TurretScript := preload("res://scripts/entities/turret.gd")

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
	for id in ["Blue", "Green", "Red", "Yellow"]:
		var view = CompositeScene.instantiate()
		add_child(view)
		var ok: bool = view.setup(id)
		_check("%s: parts imported" % id, ok, str(view._parts.keys()))
		_check("%s: base/body present" % id,
			view._parts.has("Base") and view._parts.has("Body"))
		_check("%s: weapon present" % id, view._parts.has("Weapon"))
		if view.weapon != null:
			view.set_aim(0.0)
			_check("%s: aim 0" % id, is_equal_approx(view.weapon.rotation, 0.0),
				str(view.weapon.rotation))
			view.set_aim(PI / 2.0)
			_check("%s: aim pi/2" % id, is_equal_approx(view.weapon.rotation, PI / 2.0),
				str(view.weapon.rotation))
		view.set_selected(true)
		_check("%s: selected tint" % id, view.modulate != Color.WHITE)
		view.set_selected(false)
		_check("%s: unselected tint" % id, view.modulate == Color.WHITE)
		view.queue_free()
		await get_tree().process_frame

	# Turret должен создать композит при setup.
	GameState.start_match({"mode": "debug", "difficulty": "easy", "map_id": "map1", "cash": 1000})
	var turret = TurretScript.new()
	add_child(turret)
	turret.setup(DataRegistry.get_turret("Blue"), null)
	_check("turret: composite attached", turret._composite != null)
	if turret._composite != null:
		_check("turret: composite has weapon", turret._composite.weapon != null)
	turret.queue_free()

	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
