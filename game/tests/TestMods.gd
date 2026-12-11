extends Node
## Тест ядра системы модов (M7) без UI.
##
## Запуск:
##   tools/godot.sh --headless --path game res://tests/TestMods.tscn
##
## Проверяет: валидацию, влияние на DataRegistry/GameState/WaveDirector,
## JSON roundtrip, отказ при невалидных данных и сохранение в user://save.json.

const TEST_MOD := {
	"GameSettings": {
		"starting_cash_easy": 999,
		"attacker_energy": 50,
		"attacker_speed_easy": 120,
		"wave_size": 3,
	},
}

var _passed := 0
var _failed := 0
var _world: FakeWorld = null


## Заглушка мира: WaveDirector ждёт spawn_enemy()/enemy_count().
class FakeWorld extends Node:
	var spawned: Array[Dictionary] = []

	func spawn_enemy(type_index: int, hp: float, speed: float, bounty: int) -> void:
		spawned.append({"type": type_index, "hp": hp, "speed": speed, "bounty": bounty})

	func enemy_count() -> int:
		return 0


func _ready() -> void:
	print("=== TestMods ===")

	# Чистый старт: если в сейве остался мод от прошлого прогона — снимаем.
	Mods.clear_mod()
	SaveGame.save_game()

	_world = FakeWorld.new()
	add_child(_world)

	_test_defaults()
	_test_set_mod()
	_test_consumers()
	_test_persistence()
	_test_json_roundtrip()
	_test_invalid_mods()
	_test_scaling_override()
	_test_clear()

	# Teardown: не оставляем активный мод и временные узлы.
	Mods.clear_mod()
	SaveGame.save_game()
	if is_instance_valid(_world):
		_world.free()
		_world = null

	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


# --------------------------------------------------------------- utilities ---

func _check(title: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS: " + title)
	else:
		_failed += 1
		var suffix := "" if detail.is_empty() else "  (" + detail + ")"
		print("FAIL: " + title + suffix)


func _check_near(title: String, actual: float, expected: float, eps: float = 0.001) -> void:
	_check(title, absf(actual - expected) <= eps,
		"actual=%.4f expected=%.4f" % [actual, expected])


func _read_save_file() -> Dictionary:
	var path := "user://save.json"
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


# ------------------------------------------------------------ 1: без мода ---

func _test_defaults() -> void:
	print("--- defaults (no mod) ---")
	_check("no mod: is_active() false", not Mods.is_active())
	_check("no mod: starting_cash(easy) == 30",
		DataRegistry.starting_cash("easy") == 30,
		"actual=%d" % DataRegistry.starting_cash("easy"))
	_check("no mod: wave_size() == 10", DataRegistry.wave_size() == 10,
		"actual=%d" % DataRegistry.wave_size())
	_check_near("no mod: attacker_energy() == 10", DataRegistry.attacker_energy(), 10.0)
	_check_near("no mod: difficulty_speed(easy) == 60",
		DataRegistry.difficulty_speed("easy"), 60.0)
	_check_near("no mod: attacker_spacing() == 0.7s",
		DataRegistry.attacker_spacing(), 0.7)


# -------------------------------------------------------- 2: применение мода ---

func _test_set_mod() -> void:
	print("--- set_mod ---")
	_check("set_mod(valid) returns true", Mods.set_mod(TEST_MOD, "test"))
	_check("set_mod: active_name == test", Mods.active_name == "test",
		Mods.active_name)
	_check("set_mod: is_active() true", Mods.is_active())
	_check("set_mod: get_value(starting_cash_easy) == 999",
		int(Mods.get_value("GameSettings", "starting_cash_easy", 0)) == 999)
	_check("set_mod: get_value(unknown asset) == fallback",
		int(Mods.get_value("GameSettings", "nope", 7)) == 7)

	# get_mod() должен отдавать копию, а не живые внутренности.
	var copy := Mods.get_mod()
	var copy_deltas: Dictionary = copy.get("deltas", {})
	copy_deltas.erase("GameSettings")
	_check("get_mod(): returns copy (internal deltas intact)",
		Mods.has_override("GameSettings", "starting_cash_easy"))


# ------------------------------------------- 3: потребители видят оверрайды ---

func _test_consumers() -> void:
	print("--- consumers ---")
	_check("DataRegistry.starting_cash(easy) == 999",
		DataRegistry.starting_cash("easy") == 999,
		"actual=%d" % DataRegistry.starting_cash("easy"))
	_check_near("DataRegistry.difficulty_speed(easy) == 120",
		DataRegistry.difficulty_speed("easy"), 120.0)
	_check_near("DataRegistry.attacker_energy() == 50",
		DataRegistry.attacker_energy(), 50.0)
	_check("DataRegistry.wave_size() == 3", DataRegistry.wave_size() == 3,
		"actual=%d" % DataRegistry.wave_size())
	_check_near("DataRegistry.attacker_spacing() still 0.7s",
		DataRegistry.attacker_spacing(), 0.7)

	GameState.start_match({"mode": "normal", "difficulty": "easy"})
	_check("GameState.start_match: cash == 999", GameState.cash == 999,
		"cash=%d" % GameState.cash)
	_check("GameState.start_match: lives == 10", GameState.lives == 10,
		"lives=%d" % GameState.lives)

	var director := WaveDirector.new()
	add_child(director)
	director.setup(_world, "easy")
	_check_near("WaveDirector: wave_hp == 50", director.wave_hp, 50.0)
	_check("WaveDirector: wave_size == 3", director.wave_size == 3,
		"actual=%d" % director.wave_size)
	_check_near("WaveDirector: wave_speed == 120", director.wave_speed, 120.0)
	_check_near("WaveDirector: spawn_interval == 0.7", director.spawn_interval, 0.7)
	director.free()


# ------------------------------------------------------- 4: запись в сейв ---

func _test_persistence() -> void:
	print("--- persistence ---")
	SaveGame.save_game()

	var stored: Variant = SaveGame.data.get("active_mod")
	_check("save: active_mod stored in SaveGame.data",
		typeof(stored) == TYPE_DICTIONARY)

	var parsed := _read_save_file()
	_check("save: user://save.json contains active_mod",
		parsed.has("active_mod"))
	var active: Dictionary = parsed.get("active_mod", {})
	_check("save: active_mod.name == test",
		String(active.get("name", "")) == "test", str(active.get("name", "")))
	var active_deltas: Dictionary = active.get("deltas", {})
	var settings: Dictionary = active_deltas.get("GameSettings", {})
	_check("save: active_mod value starting_cash_easy == 999 persisted",
		int(settings.get("starting_cash_easy", 0)) == 999,
		str(settings.get("starting_cash_easy", null)))


# ------------------------------------------------------------ 5: JSON API ---

func _test_json_roundtrip() -> void:
	print("--- json roundtrip ---")
	var json := Mods.mod_to_json()
	Mods.clear_mod()
	_check("roundtrip: clear_mod() deactivates",
		not Mods.is_active() and Mods.active_name == "")

	_check("roundtrip: set_mod_from_json(mod_to_json()) returns true",
		Mods.set_mod_from_json(json))
	_check("roundtrip: value preserved (999)",
		int(Mods.get_value("GameSettings", "starting_cash_easy", 0)) == 999)
	_check("roundtrip: name preserved (test)", Mods.active_name == "test",
		Mods.active_name)

	# «Голый» modAsObject (как ModManager.modAsObject) тоже принимается.
	_check("roundtrip: bare modAsObject accepted",
		Mods.set_mod_from_json('{"GameSettings": {"wave_size": 7}}'))
	_check("roundtrip: bare mod applies (wave_size == 7)",
		DataRegistry.wave_size() == 7)
	# Возвращаем основной тестовый мод.
	Mods.set_mod(TEST_MOD, "test")


# ------------------------------------------------------- 6: невалидные моды ---

func _test_invalid_mods() -> void:
	print("--- invalid mods ---")
	var before := Mods.get_mod()

	_check("invalid: unknown asset rejected",
		not Mods.set_mod({"GameSettings": {"no_such_asset": 1}}, "bad"))
	_check("invalid: wrong value type rejected",
		not Mods.set_mod({"GameSettings": {"starting_cash_easy": "999"}}, "bad"))
	_check("invalid: unknown item rejected",
		not Mods.set_mod({"NoSuchItem": {"wave_size": 1}}, "bad"))
	_check("invalid: malformed arrayIndexed rejected",
		not Mods.set_mod(
			{"GameSettings": {"attacker_hp_rate_easy": {"wave": [1], "rate": []}}},
			"bad"))
	_check("invalid: broken JSON rejected", not Mods.set_mod_from_json("{oops"))

	var after := Mods.get_mod()
	_check("invalid: active mod unchanged", after == before, str(after))
	_check("invalid: value still 999",
		int(Mods.get_value("GameSettings", "starting_cash_easy", 0)) == 999)


# ------------------------------------------- 7: оверрайд таблицы HP по волнам ---

func _test_scaling_override() -> void:
	print("--- scaling override ---")
	var ok := Mods.set_mod({
		"GameSettings": {
			"attacker_hp_rate_easy": {"wave": [1, 10], "rate": [2.0, 1.5]},
		},
	}, "scaling")
	_check("scaling: mod accepted", ok)

	var table := DataRegistry.enemy_scaling("easy")
	_check("scaling: wave 1 rate == 2.0",
		is_equal_approx(float(table.get("1", 0.0)), 2.0), str(table))
	_check("scaling: wave 10 rate == 1.5",
		is_equal_approx(float(table.get("10", 0.0)), 1.5), str(table))

	# Восстанавливаем основной тестовый мод.
	Mods.set_mod(TEST_MOD, "test")


# --------------------------------------------------------------- 8: clear ---

func _test_clear() -> void:
	print("--- clear ---")
	Mods.clear_mod()
	_check("clear: is_active() false", not Mods.is_active())
	_check("clear: active_name empty", Mods.active_name == "", Mods.active_name)
	_check("clear: starting_cash(easy) back to 30",
		DataRegistry.starting_cash("easy") == 30,
		"actual=%d" % DataRegistry.starting_cash("easy"))
	_check("clear: wave_size() back to 10", DataRegistry.wave_size() == 10,
		"actual=%d" % DataRegistry.wave_size())
	_check_near("clear: attacker_energy() back to 10",
		DataRegistry.attacker_energy(), 10.0)
	_check_near("clear: difficulty_speed(easy) back to 60",
		DataRegistry.difficulty_speed("easy"), 60.0)

	SaveGame.save_game()
	var parsed := _read_save_file()
	_check("clear: active_mod removed from user://save.json",
		not parsed.has("active_mod"))
