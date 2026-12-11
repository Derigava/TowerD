extends Node
## Загрузка извлечённых из AS2 данных (reference/data -> game/data).
## Все числа хранятся в JSON, код только исполняет правила.

const DATA_DIR := "res://data"

## Классическая карта из RoadManager.layoutBuild() — резерв, если JSON ещё нет.
const FALLBACK_MAP := {
	"name": "Classic",
	"base": {"x": 574.9, "y": 75.7},
	"waypoints": [
		{"x": 0, "y": 446.2},
		{"x": 84, "y": 382},
		{"x": 300.45, "y": 382},
		{"x": 465.85, "y": 223.6},
		{"x": 636.9, "y": 223.6},
		{"x": 636.9, "y": 382},
		{"x": 465.85, "y": 382},
		{"x": 300.4, "y": 223.6},
		{"x": 192.2, "y": 223.6},
		{"x": 192.2, "y": 35.8},
		{"x": 84, "y": 35.8},
		{"x": 84, "y": 129.1},
		{"x": 574.4, "y": 129.1},
	],
}

## Базовые статы четырёх стартовых турелей (значения из AS2-конструкторов).
const FALLBACK_TURRETS := {
	"Blue": {
		"id": "Blue", "display_name": "Cannon", "cost": 10,
		"damage": 15.0, "range": 130.0, "rate": 100.0,
		"weapon_type": "Bullet", "color": "#3a7bd5",
	},
	"Green": {
		"id": "Green", "display_name": "Laser", "cost": 15,
		"damage": 25.0, "range": 100.0, "rate": 60.0,
		"weapon_type": "LaserBeam", "color": "#46d369",
	},
	"Red": {
		"id": "Red", "display_name": "Rocket", "cost": 20,
		"damage": 50.0, "range": 200.0, "rate": 50.0,
		"weapon_type": "Rocket", "color": "#e05353",
	},
	"Yellow": {
		"id": "Yellow", "display_name": "Tazer", "cost": 50,
		"damage": 50.0, "range": 70.0, "rate": 60.0,
		"weapon_type": "Spark", "color": "#f2c94c",
	},
}

var turrets: Dictionary = {}
var enemies: Dictionary = {}
var maps: Dictionary = {}
var challenges: Array = []
var mods: Dictionary = {}
var constants: Dictionary = {}
var sounds: Dictionary = {}
var strings: Dictionary = {}
## Пользовательские карты (редактор), не входят в извлечённый JSON.
var custom_maps: Dictionary = {}

var _loaded := false


func _ready() -> void:
	load_all()


func load_all() -> void:
	turrets = _dict_or_empty(_read_json("turrets.json"))
	enemies = _dict_or_empty(_read_json("enemies.json"))
	maps = _dict_or_empty(_read_json("maps.json"))
	mods = _dict_or_empty(_read_json("mods.json"))
	constants = _dict_or_empty(_read_json("constants.json"))
	sounds = _dict_or_empty(_read_json("sounds.json"))
	strings = _dict_or_empty(_read_json("strings.json"))

	var chal: Variant = _read_json("challenges.json")
	if typeof(chal) == TYPE_DICTIONARY:
		var list: Variant = chal.get("presets", chal.get("challenges", []))
		challenges = list if typeof(list) == TYPE_ARRAY else []
	elif typeof(chal) == TYPE_ARRAY:
		challenges = chal
	else:
		challenges = []

	_loaded = true


func _dict_or_empty(value: Variant) -> Dictionary:
	return value if typeof(value) == TYPE_DICTIONARY else {}


func _read_json(filename: String) -> Variant:
	var path := DATA_DIR.path_join(filename)
	if not FileAccess.file_exists(path):
		push_warning("DataRegistry: нет файла %s (используем резерв)" % path)
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed == null:
		push_error("DataRegistry: не удалось разобрать %s" % path)
		return null
	return parsed


func turret_defs() -> Dictionary:
	var source: Variant = turrets
	if typeof(source) == TYPE_DICTIONARY and source.has("turrets"):
		source = source["turrets"]

	var out: Dictionary = {}
	if typeof(source) == TYPE_ARRAY:
		# extract_data.py выдаёт список турелей.
		for item in source:
			if typeof(item) == TYPE_DICTIONARY and item.has("id"):
				out[String(item["id"])] = item
	elif typeof(source) == TYPE_DICTIONARY:
		out = source

	if out.is_empty():
		return FALLBACK_TURRETS
	return out


## turrets_available из GameManager.as (по умолчанию открыты 4 базовые).
func turrets_available_default() -> Dictionary:
	var gm: Dictionary = constants.get("game_manager", {}) if typeof(constants.get("game_manager")) == TYPE_DICTIONARY else {}
	var value: Variant = gm.get("turrets_available_default", {})
	if typeof(value) == TYPE_DICTIONARY:
		return value
	return {"Blue": true, "Green": true, "Red": true, "Yellow": true}


## turrets_unlock_by_kills: { "300": ["RangeUp"], ... }.
func turrets_unlock_by_kills() -> Dictionary:
	var gm: Dictionary = constants.get("game_manager", {}) if typeof(constants.get("game_manager")) == TYPE_DICTIONARY else {}
	var value: Variant = gm.get("turrets_unlock_by_kills", {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


func turret_costs() -> Dictionary:
	var gm: Dictionary = constants.get("game_manager", {}) if typeof(constants.get("game_manager")) == TYPE_DICTIONARY else {}
	var value: Variant = gm.get("turret_costs", {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


## Данные комбо из mods.json (combo_defaults): recharge/damage/cluster/...
func combo_defs() -> Dictionary:
	var value: Variant = mods.get("combo_defaults", {})
	return value.duplicate(true) if typeof(value) == TYPE_DICTIONARY else {}


func get_turret(id: String) -> Dictionary:
	var defs := turret_defs()
	var raw: Variant = defs.get(id, FALLBACK_TURRETS.get(id, {}))
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	return _normalize_turret(id, raw)


func _normalize_turret(id: String, raw: Dictionary) -> Dictionary:
	var out: Dictionary = raw.duplicate(true)
	out["id"] = id

	var base: Dictionary = {}
	if typeof(out.get("base")) == TYPE_DICTIONARY:
		base = out["base"]
	elif typeof(out.get("weapon")) == TYPE_DICTIONARY:
		base = out["weapon"]

	var params: Dictionary = {}
	if typeof(out.get("parameters")) == TYPE_DICTIONARY:
		params = out["parameters"]

	out["display_name"] = String(out.get("display_name", out.get("name", id)))
	out["cost"] = int(out.get("game_cost", out.get("cost", out.get("class_cost", base.get("cost", 0)))))
	out["damage"] = float(base.get("weapon_damage", out.get("weapon_damage", params.get("weapon_damage", 0.0))))
	out["range"] = float(base.get("weapon_range", out.get("weapon_range", params.get("weapon_range", 0.0))))
	out["rate"] = float(base.get("weapon_rate", out.get("weapon_rate", params.get("weapon_rate", 60.0))))
	out["weapon_type"] = String(base.get("weapon_type", out.get("weapon_type", "Bullet")))
	out["target_type"] = String(base.get("target_type", params.get("target_type", "near")))
	out["turret_subtype"] = String(out.get("turret_subtype", params.get("turret_subtype", "weapon")))
	out["turret_type"] = String(out.get("turret_type", params.get("turret_type", id)))

	if typeof(out.get("upgrades")) != TYPE_DICTIONARY:
		out["upgrades"] = {}
	if typeof(out.get("flags")) != TYPE_DICTIONARY:
		out["flags"] = {}
	if typeof(out.get("freakout")) != TYPE_DICTIONARY:
		out["freakout"] = {}

	# Цепочка снарядов по уровням урона: extra_arrays.upgrade_bullet.
	var extra: Dictionary = {}
	if typeof(out.get("extra_arrays")) == TYPE_DICTIONARY:
		extra = out["extra_arrays"]
	out["upgrade_bullet"] = extra.get("upgrade_bullet", out.get("upgrade_bullet", []))

	if not out.has("color"):
		out["color"] = FALLBACK_TURRETS.get(id, {}).get("color", "#9aa4b2")
	return out


##
## Турели, доступные для постройки с начала партии (кампания).
## Позже список расширяется разблокировками волн (turrets_unlock).
##
func buildable_turrets() -> Array[String]:
	var ids: Array[String] = ["Blue", "Green", "Red", "Yellow"]
	var defs := turret_defs()
	var out: Array[String] = []
	for id in ids:
		if defs.has(id):
			out.append(id)
	return out if not out.is_empty() else ids


func get_map(id: String) -> Dictionary:
	# Пользовательские карты имеют приоритет над встроенными.
	if custom_maps.has(id) and typeof(custom_maps[id]) == TYPE_DICTIONARY:
		return _normalize_map(id, custom_maps[id])

	var map_id := id
	var aliases: Variant = maps.get("aliases", {})
	if typeof(aliases) == TYPE_DICTIONARY and aliases.has(id):
		map_id = String(aliases[id])
	elif typeof(aliases) == TYPE_ARRAY and id == "standard":
		map_id = "map1"

	var source: Variant = maps
	if typeof(source) == TYPE_DICTIONARY and source.has("maps"):
		source = source["maps"]

	var raw: Variant = null
	if typeof(source) == TYPE_DICTIONARY:
		raw = source.get(map_id, null)
		if typeof(raw) == TYPE_DICTIONARY:
			return _normalize_map(map_id, raw)
	elif typeof(source) == TYPE_ARRAY:
		for item in source:
			if typeof(item) == TYPE_DICTIONARY and String(item.get("id", "")) == map_id:
				return _normalize_map(map_id, item)
	return _normalize_map(map_id, FALLBACK_MAP.duplicate(true))


func _normalize_map(id: String, raw: Dictionary) -> Dictionary:
	var out: Dictionary = raw.duplicate(true)
	out["id"] = id
	if not out.has("name"):
		out["name"] = id
	if not out.has("base"):
		out["base"] = FALLBACK_MAP["base"].duplicate(true)
	if not out.has("waypoints"):
		var road: Variant = out.get("road", [])
		out["waypoints"] = road if typeof(road) == TYPE_ARRAY else FALLBACK_MAP["waypoints"]
	return out


func map_list() -> Array[Dictionary]:
	var source: Variant = maps
	if typeof(source) == TYPE_DICTIONARY and source.has("maps"):
		source = source["maps"]

	var out: Array[Dictionary] = []
	if typeof(source) == TYPE_DICTIONARY:
		for key in source.keys():
			var item: Variant = source[key]
			if typeof(item) == TYPE_DICTIONARY:
				out.append({"id": String(key), "name": String(item.get("name", key))})
	elif typeof(source) == TYPE_ARRAY:
		for item in source:
			if typeof(item) == TYPE_DICTIONARY:
				out.append({"id": String(item.get("id", "")), "name": String(item.get("name", ""))})

	if out.is_empty():
		out.append({"id": "map1", "name": "Classic"})
	for key in custom_maps.keys():
		if typeof(custom_maps[key]) == TYPE_DICTIONARY:
			var data: Dictionary = custom_maps[key]
			out.append({"id": String(key), "name": String(data.get("name", key)), "custom": true})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["name"]) < String(b["name"]))
	return out


## Редактор карт: зарегистрировать пользовательскую карту на время сессии.
func register_custom_map(id: String, data: Dictionary) -> void:
	if id.is_empty() or typeof(data) != TYPE_DICTIONARY:
		return
	var stored: Dictionary = data.duplicate(true)
	stored["id"] = id
	custom_maps[id] = stored


func unregister_custom_map(id: String) -> void:
	custom_maps.erase(id)


func is_custom_map(id: String) -> bool:
	return custom_maps.has(id)


func constant(key: String, fallback: Variant = null) -> Variant:
	return constants.get(key, fallback)


func _number(value: Variant, fallback: float) -> float:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return float(value)
	if typeof(value) == TYPE_STRING and String(value).is_valid_float():
		return float(value)
	return fallback


func _integer(value: Variant, fallback: int) -> int:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return int(value)
	if typeof(value) == TYPE_STRING and String(value).is_valid_int():
		return int(value)
	return fallback


func starting_cash(difficulty: String) -> int:
	var gm: Dictionary = constants.get("game_manager", {}) if typeof(constants.get("game_manager")) == TYPE_DICTIONARY else {}
	var levels: Variant = gm.get("starting_cash_levels", constants.get("starting_cash_levels", constants.get("starting_cash", null)))
	if typeof(levels) == TYPE_DICTIONARY and levels.has(difficulty):
		return _integer(levels[difficulty], 30)
	match difficulty:
		"sandbox":
			return 100000
		"sandbox2":
			return 1000000
		"debug":
			return 10000000
		_:
			return 30


func player_lives() -> int:
	var gm: Dictionary = constants.get("game_manager", {}) if typeof(constants.get("game_manager")) == TYPE_DICTIONARY else {}
	return _integer(gm.get("player_lives", constants.get("player_lives")), 10)


func difficulty_speed(difficulty: String = "") -> float:
	var key := difficulty if difficulty != "" else "easy"
	var diff: Variant = enemies.get("difficulty", null)
	if typeof(diff) == TYPE_DICTIONARY and typeof(diff.get(key)) == TYPE_DICTIONARY:
		return _number(diff[key].get("speed"), 60.0)
	var gm: Dictionary = constants.get("game_manager", {}) if typeof(constants.get("game_manager")) == TYPE_DICTIONARY else {}
	return _number(gm.get("attacker_speed"), 60.0)


func enemy_scaling(difficulty: String) -> Dictionary:
	var diff: Variant = enemies.get("difficulty", null)
	if typeof(diff) == TYPE_DICTIONARY and typeof(diff.get(difficulty)) == TYPE_DICTIONARY:
		var data: Dictionary = diff[difficulty]
		var table: Variant = data.get("hp_rate_by_wave", null)
		if typeof(table) == TYPE_DICTIONARY:
			return table
	return {"1": 1.3, "10": 1.2, "30": 1.15, "40": 1.1, "60": 1.09, "80": 1.05, "100": 1.04, "120": 1.03, "200": 1.02}


func enemy_types() -> Array:
	var list: Variant = enemies.get("types", [])
	return list if typeof(list) == TYPE_ARRAY else []


func wave_generation() -> Dictionary:
	var value: Variant = enemies.get("wave_generation", {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


func challenge_list(include_debug: bool = false) -> Array:
	var out: Array = []
	for item in challenges:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		if not include_debug and bool(item.get("debug_only", false)):
			continue
		out.append(item)
	return out


func wave_size() -> int:
	return _integer(enemies.get("wave_generation", {}).get("wave_size", 10), 10)


## Интервал между врагами в секундах (AS2 хранит миллисекунды).
func attacker_spacing() -> float:
	var gm: Dictionary = constants.get("game_manager", {}) if typeof(constants.get("game_manager")) == TYPE_DICTIONARY else {}
	return _number(gm.get("attacker_spacing"), 700.0) / 1000.0
