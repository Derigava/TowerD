extends RefCounted
class_name ExpeditionCatalog
## Versioned expedition text and identifiers. This module deliberately knows
## nothing about Sim: callers resolve Russian faction keys against Sim.FACTIONS.

const DATA_PATH: String = "res://data/expedition_catalog.json"
const RULESET_VERSION: int = 1
const LEGEND_ID: String = "blind_mirror"

const EXPECTED_VOW_IDS: Array = [
	"loyalty", "scarcity", "irrevocable", "solitude", "silence",
	"fragility", "haste", "isolation", "oblivion",
]
const EXPECTED_SUPPLY_IDS: Array = [
	"last_argument", "time_tear", "second_tree", "giant_ashes", "twin_coin",
]
const EXPECTED_FACTION_IDS: Array = [
	"legion", "nature", "cult", "elements", "alchemy", "chrono",
]
const EXPECTED_FACTION_KEYS: Dictionary = {
	"legion": "Легион",
	"nature": "Природа",
	"cult": "Культ",
	"elements": "Элементалисты",
	"alchemy": "Алхимики",
	"chrono": "Хроно",
}

static var _cache: Dictionary = {}
static var _last_error: String = ""


static func load_catalog(path: String = DATA_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return _fail("Каталог экспедиций не найден: " + path)
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return _fail("Повреждён JSON каталога: " + json.get_error_message())
	if not (json.data is Dictionary):
		return _fail("Корень каталога должен быть объектом")
	var candidate: Dictionary = (json.data as Dictionary).duplicate(true)
	if not validate(candidate):
		return false
	_cache = candidate
	_last_error = ""
	return true


static func validate(data: Dictionary) -> bool:
	if not _is_integer(data.get("version")) or int(data["version"]) != RULESET_VERSION:
		return _fail("Неизвестная версия каталога")
	if not _validate_vows(data.get("vows")):
		return false
	if not _validate_supplies(data.get("supplies")):
		return false
	if not _validate_factions(data.get("factions")):
		return false
	if not _validate_legend(data.get("legend")):
		return false
	_last_error = ""
	return true


static func data() -> Dictionary:
	if not _ensure_loaded():
		return {}
	return _cache.duplicate(true)


static func vows() -> Array:
	if not _ensure_loaded():
		return []
	return (_cache["vows"] as Array).duplicate(true)


static func supplies() -> Array:
	if not _ensure_loaded():
		return []
	return (_cache["supplies"] as Array).duplicate(true)


static func factions() -> Array:
	if not _ensure_loaded():
		return []
	return (_cache["factions"] as Array).duplicate(true)


static func legend() -> Dictionary:
	if not _ensure_loaded():
		return {}
	return (_cache["legend"] as Dictionary).duplicate(true)


static func vow_ids() -> Array:
	var out: Array = []
	for row in vows():
		out.append(String(row["id"]))
	return out


static func supply_ids() -> Array:
	var out: Array = []
	for row in supplies():
		out.append(String(row["id"]))
	return out


static func faction_ids() -> Array:
	var out: Array = []
	for row in factions():
		out.append(String(row[0]))
	return out


## Stable ruleset -> required-ID mapping. Awards must use this set, never the
## player's already-won shields or merely the size of a selected list.
static func required_vow_ids(ruleset: int) -> Array:
	return vow_ids() if ruleset == RULESET_VERSION else []


static func faction_map() -> Dictionary:
	var out: Dictionary = {}
	for row in factions():
		out[String(row[0])] = String(row[1])
	return out


static func sim_faction_key(faction_id: String) -> String:
	return String(EXPECTED_FACTION_KEYS.get(faction_id, ""))


static func vow(vow_id: String) -> Dictionary:
	for row in vows():
		if String(row["id"]) == vow_id:
			return row
	return {}


static func supply(supply_id: String) -> Dictionary:
	for row in supplies():
		if String(row["id"]) == supply_id:
			return row
	return {}


static func faction(faction_id: String) -> Array:
	for row in factions():
		if String(row[0]) == faction_id:
			return row
	return []


static func is_known_vow(vow_id: String) -> bool:
	return EXPECTED_VOW_IDS.has(vow_id)


static func is_known_supply(supply_id: String) -> bool:
	return EXPECTED_SUPPLY_IDS.has(supply_id)


static func supply_allowed(supply_id: String, vows: Array) -> bool:
	var row: Dictionary = supply(supply_id)
	if row.is_empty():
		return false
	for excluded in row.get("exclude", []):
		if vows.has(String(excluded)):
			return false
	return true


static func is_known_faction(faction_id: String) -> bool:
	return EXPECTED_FACTION_IDS.has(faction_id)


static func error() -> String:
	return _last_error


static func _ensure_loaded() -> bool:
	return not _cache.is_empty() or load_catalog()


static func _validate_vows(value: Variant) -> bool:
	if not (value is Array):
		return _fail("vows должен быть массивом")
	var seen: Dictionary = {}
	for value_row in value as Array:
		if not (value_row is Dictionary):
			return _fail("Некорректная запись вериги")
		var row: Dictionary = value_row
		for field in ["id", "title", "desc"]:
			if not (row.get(field) is String) or String(row[field]).is_empty():
				return _fail("Верига без поля " + field)
		var row_id: String = row["id"]
		if seen.has(row_id):
			return _fail("Повтор ID вериги: " + row_id)
		if not EXPECTED_VOW_IDS.has(row_id):
			return _fail("Неизвестный ID вериги: " + row_id)
		seen[row_id] = true
	return _require_exact_ids(seen, EXPECTED_VOW_IDS, "вериг")


static func _validate_supplies(value: Variant) -> bool:
	if not (value is Array):
		return _fail("supplies должен быть массивом")
	var seen: Dictionary = {}
	for value_row in value as Array:
		if not (value_row is Dictionary):
			return _fail("Некорректная запись припаса")
		var row: Dictionary = value_row
		for field in ["id", "title", "desc"]:
			if not (row.get(field) is String) or String(row[field]).is_empty():
				return _fail("Припас без поля " + field)
		var row_id: String = row["id"]
		if seen.has(row_id):
			return _fail("Повтор ID припаса: " + row_id)
		if not EXPECTED_SUPPLY_IDS.has(row_id):
			return _fail("Неизвестный ID припаса: " + row_id)
		seen[row_id] = true
		if not _is_integer(row.get("uses")) or int(row["uses"]) < 0:
			return _fail("Некорректное число использований припаса: " + row_id)
		if not (row.get("exclude") is Array):
			return _fail("exclude припаса должен быть массивом: " + row_id)
		var excluded: Dictionary = {}
		for excluded_value in row["exclude"] as Array:
			if not (excluded_value is String):
				return _fail("Некорректный ID в exclude: " + row_id)
			var excluded_id: String = excluded_value
			if not EXPECTED_VOW_IDS.has(excluded_id):
				return _fail("Неизвестный ID в exclude: " + excluded_id)
			if excluded.has(excluded_id):
				return _fail("Повтор ID в exclude: " + excluded_id)
			excluded[excluded_id] = true
	return _require_exact_ids(seen, EXPECTED_SUPPLY_IDS, "припасов")


static func _validate_factions(value: Variant) -> bool:
	if not (value is Array):
		return _fail("factions должен быть массивом")
	var seen: Dictionary = {}
	var russian_seen: Dictionary = {}
	for row_value in value as Array:
		if not (row_value is Array) or (row_value as Array).size() != 3:
			return _fail("Фракция должна быть тройкой [id, ключ Sim, башня]")
		var row: Array = row_value
		for field in row:
			if not (field is String) or String(field).is_empty():
				return _fail("Пустое поле фракции")
		var row_id: String = row[0]
		var russian_key: String = row[1]
		if seen.has(row_id):
			return _fail("Повтор ID фракции: " + row_id)
		if not EXPECTED_FACTION_IDS.has(row_id):
			return _fail("Неизвестный ID фракции: " + row_id)
		if EXPECTED_FACTION_KEYS.get(row_id, "") != russian_key:
			return _fail("Неверный русский ключ фракции: " + row_id)
		if russian_seen.has(russian_key):
			return _fail("Повтор русского ключа фракции: " + russian_key)
		seen[row_id] = true
		russian_seen[russian_key] = true
	return _require_exact_ids(seen, EXPECTED_FACTION_IDS, "фракций")


static func _validate_legend(value: Variant) -> bool:
	if not (value is Dictionary):
		return _fail("legend должен быть объектом")
	var row: Dictionary = value
	for field in ["id", "title", "lore", "desc"]:
		if not (row.get(field) is String) or String(row[field]).is_empty():
			return _fail("Легенда без поля " + field)
	if row["id"] != LEGEND_ID:
		return _fail("Неизвестный ID легенды")
	if not (row.get("requires") is Array):
		return _fail("requires легенды должен быть массивом")
	var seen: Dictionary = {}
	for required_value in row["requires"] as Array:
		if not (required_value is String):
			return _fail("Некорректный ID в requires легенды")
		var required_id: String = required_value
		if seen.has(required_id):
			return _fail("Повтор ID в requires легенды: " + required_id)
		if not EXPECTED_VOW_IDS.has(required_id):
			return _fail("Неизвестный ID в requires легенды: " + required_id)
		seen[required_id] = true
	return _require_exact_ids(seen, EXPECTED_VOW_IDS, "обязательных вериг")


static func _require_exact_ids(seen: Dictionary, expected: Array, label: String) -> bool:
	if seen.size() != expected.size():
		return _fail("Неполный набор " + label)
	for expected_id in expected:
		if not seen.has(expected_id):
			return _fail("Отсутствует ID: " + String(expected_id))
	return true


static func _is_integer(value: Variant) -> bool:
	if value is int:
		return true
	return value is float and is_finite(float(value)) and floor(float(value)) == float(value)


static func _fail(message: String) -> bool:
	_last_error = message
	return false
