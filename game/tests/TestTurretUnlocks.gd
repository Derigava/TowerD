extends Node
## Разблокировки турелей по убийствам и режимам (turrets_unlock_by_kills).

const HUD_SCENE := preload("res://scenes/ui/HUD.tscn")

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
	print("=== TestTurretUnlocks ===")
	_test_normal()
	_test_modes()
	await _test_hud_refresh()
	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_normal() -> void:
	GameState.start_match({"mode": "normal", "difficulty": "easy", "map_id": "map1", "cash": 50000, "lives": 10})
	var available := GameState.available_turrets()
	_check("normal: 4 base turrets", available.size() == 4, str(available))
	_check("normal: Blue/Green/Red/Yellow", available == ["Blue", "Green", "Red", "Yellow"], str(available))
	_check("normal: Sniper locked", not GameState.is_turret_available("Sniper"))
	_check("normal: RangeUp locked", not GameState.is_turret_available("RangeUp"))

	var unlocked_events := [0]
	var on_changed := func(): unlocked_events[0] += 1
	GameState.turrets_changed.connect(on_changed)

	# 300 убийств -> RangeUp.
	GameState.total_kills = 299
	GameState.register_kill(0)
	_check("300 kills: RangeUp unlocked", GameState.is_turret_available("RangeUp"))
	_check("300 kills: signal emitted once", unlocked_events[0] == 1, str(unlocked_events[0]))
	_check("300 kills: Sniper still locked", not GameState.is_turret_available("Sniper"))

	# 450 -> DamageUp.
	GameState.total_kills = 449
	GameState.register_kill(0)
	_check("450 kills: DamageUp unlocked", GameState.is_turret_available("DamageUp"))
	_check("450 kills: two unlock events", unlocked_events[0] == 2, str(unlocked_events[0]))
	GameState.turrets_changed.disconnect(on_changed)

	# Повторное прохождение порога не дублирует сигнал.
	var repeats := [0]
	var on_repeat := func(): repeats[0] += 1
	GameState.turrets_changed.connect(on_repeat)
	GameState.total_kills = 300
	GameState.register_kill(0)
	_check("repeated threshold does not re-emit", repeats[0] == 0, str(repeats[0]))
	GameState.turrets_changed.disconnect(on_repeat)


func _test_modes() -> void:
	GameState.start_match({"mode": "sandbox", "difficulty": "easy", "map_id": "map1", "cash": 100000})
	_check("sandbox: RangeUp/DamageUp/Targeter unlocked",
		GameState.is_turret_available("RangeUp") and GameState.is_turret_available("DamageUp")
			and GameState.is_turret_available("Targeter"))
	_check("sandbox: Sniper/Railgun locked",
		not GameState.is_turret_available("Sniper") and not GameState.is_turret_available("Railgun"))

	GameState.start_match({"mode": "sandbox2", "difficulty": "easy", "map_id": "map1", "cash": 1000000})
	_check("sandbox2: all turrets unlocked", GameState.available_turrets().size() == GameState.TURRET_ORDER.size(),
		str(GameState.available_turrets().size()))

	GameState.start_match({"mode": "debug", "difficulty": "easy", "map_id": "map1", "cash": 1000000})
	_check("debug: all turrets unlocked", GameState.available_turrets().size() == GameState.TURRET_ORDER.size())


func _test_hud_refresh() -> void:
	GameState.start_match({"mode": "normal", "difficulty": "easy", "map_id": "map1", "cash": 50000, "lives": 10})
	var hud = HUD_SCENE.instantiate()
	add_child(hud)
	hud.setup(null)
	await get_tree().process_frame
	_check("hud: 4 turret buttons initially", hud._turret_buttons.size() == 4, str(hud._turret_buttons.size()))
	_check("hud: no RangeUp button", not hud._turret_buttons.has("RangeUp"))

	GameState.total_kills = 299
	GameState.register_kill(0)
	await get_tree().process_frame
	_check("hud: RangeUp button appears after unlock", hud._turret_buttons.has("RangeUp"),
		str(hud._turret_buttons.keys()))
	_check("hud: 5 turret buttons after unlock", hud._turret_buttons.size() == 5, str(hud._turret_buttons.size()))
	hud.queue_free()
	await get_tree().process_frame
