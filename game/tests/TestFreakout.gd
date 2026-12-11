extends Node
## Freakout: после уровней апгрейдов турель периодически усиливается.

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


func _make_blue():
	var turret = TurretScript.new()
	add_child(turret)
	turret.setup(DataRegistry.get_turret("Blue"), null)
	return turret


func _ready() -> void:
	print("=== TestFreakout ===")
	GameState.start_match({"mode": "debug", "difficulty": "easy", "map_id": "map1", "cash": 10000})

	# Без апгрейдов Freakout не активируется.
	var plain = _make_blue()
	for i in 61:
		plain.simulate(1.0)
	_check("plain: not available", not plain.freak_available)
	_check("plain: not active", not plain.freak_active)
	plain.queue_free()
	await get_tree().process_frame

	var turret = _make_blue()
	for i in 4:
		turret.upgrade("damage")
	for i in 4:
		turret.upgrade("rate")
	_check("upgrades: damage level 4", turret.damage_level == 4)
	_check("upgrades: rate level 4", turret.rate_level == 4)

	turret.simulate(0.1)
	_check("threshold: freak_available", turret.freak_available)
	_check("threshold: not active yet", not turret.freak_active)
	var base_damage := turret.get_effective_damage()
	var base_rate := turret.get_effective_rate()
	_check("base: damage 400", is_equal_approx(base_damage, 400.0), str(base_damage))
	_check("base: rate 160", is_equal_approx(base_rate, 160.0), str(base_rate))

	# 60 секунд до активации.
	for i in 60:
		turret.simulate(1.0)
	_check("after 60s: active", turret.freak_active)
	_check("active: remaining > 0", turret.get_freakout_remaining() > 0.0)
	_check("active: damage x3", is_equal_approx(turret.get_effective_damage(), 1200.0),
		str(turret.get_effective_damage()))
	_check("active: rate x4", is_equal_approx(turret.get_effective_rate(), 640.0),
		str(turret.get_effective_rate()))

	for i in 6:
		turret.simulate(1.0)
	_check("after duration: inactive", not turret.freak_active)
	_check("after duration: damage restored", is_equal_approx(turret.get_effective_damage(), 400.0))
	_check("after duration: rate restored", is_equal_approx(turret.get_effective_rate(), 160.0))

	turret.queue_free()
	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
