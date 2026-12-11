extends Node
## Минимальная смоук-сцена: проверяет, что автолоады грузятся, данные видны,
## а ключевые числа совпадают с AS2.

func _check(label: String, condition: bool) -> bool:
	print(("PASS: " if condition else "FAIL: ") + label)
	return condition


func _ready() -> void:
	var ok := true

	ok = _check("DataRegistry loaded", DataRegistry._loaded) and ok
	ok = _check("18 turret defs", DataRegistry.turret_defs().size() == 18) and ok
	ok = _check("13 maps", DataRegistry.map_list().size() == 13) and ok
	ok = _check("14 playable challenge presets", DataRegistry.challenge_list().size() == 14) and ok
	ok = _check("9 enemy types", DataRegistry.enemy_types().size() == 9) and ok

	var blue: Dictionary = DataRegistry.get_turret("Blue")
	ok = _check("Cannon cost 10", int(blue.get("cost", 0)) == 10) and ok
	ok = _check("Cannon damage 15", is_equal_approx(float(blue.get("damage", 0.0)), 15.0)) and ok
	ok = _check("Cannon range 130", is_equal_approx(float(blue.get("range", 0.0)), 130.0)) and ok
	ok = _check("Cannon rate 100", is_equal_approx(float(blue.get("rate", 0.0)), 100.0)) and ok

	var classic: Dictionary = DataRegistry.get_map("map1")
	ok = _check("Classic has 13 waypoints", (classic.get("waypoints", []) as Array).size() == 13) and ok
	ok = _check("Classic base x ~574.9", is_equal_approx(float(classic.get("base", {}).get("x", 0.0)), 574.9)) and ok

	ok = _check("starting cash easy = 30", DataRegistry.starting_cash("easy") == 30) and ok
	ok = _check("player lives = 10", DataRegistry.player_lives() == 10) and ok
	ok = _check("easy speed = 60", is_equal_approx(DataRegistry.difficulty_speed("easy"), 60.0)) and ok
	ok = _check("hard speed = 80", is_equal_approx(DataRegistry.difficulty_speed("hard"), 80.0)) and ok
	ok = _check("wave 1 hp rate = 1.3", is_equal_approx(float(DataRegistry.enemy_scaling("easy").get("1", 0.0)), 1.3)) and ok

	ok = _check("save settings present", SaveGame.data.has("settings")) and ok
	ok = _check("clock tick rate = 60", is_equal_approx(GameClock.TICK_RATE, 60.0)) and ok
	ok = _check("audio pool = 16", Audio._players.size() == 16) and ok
	ok = _check("audio library built", not Audio.library.is_empty()) and ok

	print("=== RESULT: %s ===" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)
