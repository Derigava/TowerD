extends Node
## Тесты применения модов к турелям и комбо.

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
	print("=== TestModsApply ===")
	Mods.clear_mod()

	var base: Dictionary = DataRegistry.get_turret("Blue")
	_check("base: Blue 15/130/100/cost10",
		is_equal_approx(float(base.get("damage", 0)), 15.0)
			and is_equal_approx(float(base.get("range", 0)), 130.0)
			and is_equal_approx(float(base.get("rate", 0)), 100.0)
			and int(base.get("cost", 0)) == 10)
	var base_combo: Dictionary = DataRegistry.combo_defs().get("clusterbomb", {})
	_check("base: clusterbomb blast 7000000", is_equal_approx(float(base_combo.get("blast_damage", 0)), 7000000.0))
	_check("base: clusterbomb recharge 5000", is_equal_approx(float(base_combo.get("recharge", 0)), 5000.0))

	var mod := {
		"TurretBlue": {
			"weapon_damage": 999, "weapon_range": 500, "weapon_rate": 200,
			"turret_cost": 77,
			"upgrade_damage": {"cost": [1, 2], "amount": [100, 200]},
		},
		"Combo_clusterbomb": {"blast_damage": 123456, "recharge": 1000},
	}
	_check("mod applied", Mods.set_mod(mod, "apply-test"))

	var modded: Dictionary = DataRegistry.get_turret("Blue")
	_check("mod: damage 999", is_equal_approx(float(modded.get("damage", 0)), 999.0))
	_check("mod: range 500", is_equal_approx(float(modded.get("range", 0)), 500.0))
	_check("mod: rate 200", is_equal_approx(float(modded.get("rate", 0)), 200.0))
	_check("mod: cost 77", int(modded.get("cost", 0)) == 77)
	var upgrades: Dictionary = modded.get("upgrades", {})
	_check("mod: upgrade_damage cost/amount",
		(upgrades.get("damage", {}).get("cost", []) as Array) == [1, 2]
			and (upgrades.get("damage", {}).get("amount", []) as Array) == [100, 200],
		str(upgrades.get("damage")))

	var modded_combo: Dictionary = DataRegistry.combo_defs().get("clusterbomb", {})
	_check("mod: combo blast 123456", is_equal_approx(float(modded_combo.get("blast_damage", 0)), 123456.0))
	_check("mod: combo recharge 1000", is_equal_approx(float(modded_combo.get("recharge", 0)), 1000.0))

	GameState.start_match({"mode": "debug", "difficulty": "easy", "map_id": "map1", "cash": 10000})
	var turret = TurretScript.new()
	add_child(turret)
	turret.setup(DataRegistry.get_turret("Blue"), null)
	_check("turret uses modded stats",
		is_equal_approx(turret.get_effective_damage(), 999.0)
			and is_equal_approx(turret.get_effective_range(), 500.0)
			and is_equal_approx(turret.get_effective_rate(), 200.0))
	_check("turret cash_value cost 77", turret.cash_value == 77)
	turret.queue_free()

	Mods.clear_mod()
	var restored: Dictionary = DataRegistry.get_turret("Blue")
	_check("cleared: damage 15", is_equal_approx(float(restored.get("damage", 0)), 15.0))
	_check("cleared: range 130", is_equal_approx(float(restored.get("range", 0)), 130.0))
	_check("cleared: rate 100", is_equal_approx(float(restored.get("rate", 0)), 100.0))
	_check("cleared: cost 10", int(restored.get("cost", 0)) == 10)
	var cleared_combo: Dictionary = DataRegistry.combo_defs().get("clusterbomb", {})
	_check("cleared: combo blast 7000000", is_equal_approx(float(cleared_combo.get("blast_damage", 0)), 7000000.0))
	_check("cleared: combo recharge 5000", is_equal_approx(float(cleared_combo.get("recharge", 0)), 5000.0))

	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
