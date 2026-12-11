extends Node
## Тесты сохранений: дефолты, запись/чтение, повреждённый JSON и бэкап.

const SAVE_PATH := "user://save.json"

var _passed := 0
var _failed := 0
var _original := ""
var _had_original := false


func _check(label: String, condition: bool, detail: String = "") -> void:
	if condition:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		print("FAIL: ", label, ("  (" + detail + ")") if detail != "" else "")


func _ready() -> void:
	print("=== TestSaveLoad ===")
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f != null:
			_original = f.get_as_text()
			_had_original = true

	# 1. Настройка пишется и читается обратно.
	SaveGame.data = SaveGame.default_data()
	SaveGame.set_setting("test_probe", 123)
	SaveGame.save_game()
	_check("save file exists", FileAccess.file_exists(SAVE_PATH))
	var parsed: Variant = _read_json()
	_check("saved JSON is a dictionary", typeof(parsed) == TYPE_DICTIONARY)
	if typeof(parsed) == TYPE_DICTIONARY:
		_check("setting persisted", int(parsed.get("settings", {}).get("test_probe", 0)) == 123)
		_check("version persisted", int(parsed.get("version", 0)) == SaveGame.SAVE_VERSION)

	# 2. load_game читает файл.
	SaveGame.data = {}
	SaveGame.load_game()
	_check("load_game restores setting", int(SaveGame.get_setting("test_probe", 0)) == 123)

	# 3. Повреждённый файл: дефолты + бэкап, без перезаписи мусора.
	_write_text("{ this is not json ")
	SaveGame.data = {}
	SaveGame.load_game()
	_check("corrupt save falls back to defaults", SaveGame.data.has("settings"))
	_check("corrupt save creates .bak", FileAccess.file_exists(SAVE_PATH + ".bak"))
	_check("defaults do not keep probe", int(SaveGame.get_setting("test_probe", 0)) == 0)

	# 4. Восстанавливаем исходное состояние пользователя.
	if _had_original:
		_write_text(_original)
		SaveGame.load_game()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH + ".bak"))
		SaveGame.data = SaveGame.default_data()
	_check("restore leaves usable data", SaveGame.data.has("settings"))

	print("=== RESULT: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _read_json() -> Variant:
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	return JSON.parse_string(f.get_as_text()) if f != null else null


func _write_text(text: String) -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
