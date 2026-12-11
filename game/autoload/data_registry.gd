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
		var list: Variant = chal.get("challenges", [])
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
	if typeof(source) == TYPE_DICTIONARY and not source.is_empty():
		return source
	return FALLBACK_TURRETS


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
	out["display_name"] = String(out.get("display_name", out.get("name", id)))
	out["cost"] = int(out.get("cost", base.get("cost", 0)))
	out["damage"] = float(out.get("damage", base.get("damage", 0.0)))
	out["range"] = float(out.get("range", base.get("range", 0.0)))
	out["rate"] = float(out.get("rate", base.get("rate", 60.0)))
	out["weapon_type"] = String(out.get("weapon_type", base.get("weapon_type", "Bullet")))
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
	var source: Variant = maps
	if typeof(source) == TYPE_DICTIONARY and source.has("maps"):
		source = source["maps"]

	var raw: Variant = null
	if typeof(source) == TYPE_DICTIONARY:
		raw = source.get(id, null)
		if typeof(raw) == TYPE_DICTIONARY:
			# Разрешаем формат { "map1": { "id": "map1", ... } }.
			raw = raw.duplicate(true)
			raw["id"] = id
			return _normalize_map(id, raw)
	elif typeof(source) == TYPE_ARRAY:
		for item in source:
			if typeof(item) == TYPE_DICTIONARY and String(item.get("id", "")) == id:
				return _normalize_map(id, item)
	return _normalize_map(id, FALLBACK_MAP.duplicate(true))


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
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["name"]) < String(b["name"]))
	return out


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
	var levels: Variant = constants.get("starting_cash_levels", constants.get("starting_cash", null))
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
	return _integer(constants.get("player_lives"), 10)


func difficulty_speed(difficulty: String = "") -> float:
	var speeds: Variant = constants.get("attacker_speed", null)
	if typeof(speeds) == TYPE_DICTIONARY:
		var key := difficulty if difficulty != "" else "easy"
		return _number(speeds.get(key), 60.0)
	return 60.0


func enemy_scaling(difficulty: String) -> Dictionary:
	var scaling: Variant = constants.get("attacker_hp_rate", null)
	if typeof(scaling) == TYPE_DICTIONARY and typeof(scaling.get(difficulty)) == TYPE_DICTIONARY:
		return scaling[difficulty]
	return {"1": 1.3, "10": 1.2, "30": 1.15, "40": 1.1, "60": 1.09, "80": 1.05, "100": 1.04, "120": 1.03, "200": 1.02}


func wave_size() -> int:
	return _integer(constants.get("wave_size"), 10)


## Интервал между врагами в секундах (AS2 хранит миллисекунды).
func attacker_spacing() -> float:
	return _number(constants.get("attacker_spacing"), 700.0) / 1000.0
