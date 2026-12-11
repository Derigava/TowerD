extends Node
## Система модов (M7): пользовательские оверрайды значений из data/mods.json.
##
## Мод — это «дельта» от дефолтов в формате ModManager.modAsObject:
##     { "<item>": { "<asset>": <value>, ... }, ... }
## Например:
##     { "GameSettings": { "starting_cash_easy": 999, "wave_size": 3 } }
##
## Активный мод хранится в SaveGame.data["active_mod"] = {"name": ..., "deltas": ...}.
## Потребители (DataRegistry/GameState/WaveDirector) спрашивают значения через
## DataRegistry, который уже учитывает активный мод.
##
## TODO (UI): экран выбора/редактирования модов, список item/asset из
## item_library/asset_library, пресеты. Здесь только ядро без UI.
## TODO (турели/комбо): TurretXXX и Combo_* пока не применяются — см. отчёт.

## Активный мод изменился (имя; пустая строка — мод снят). Для UI/подписчиков.
signal mod_changed(mod_name: String)

const SAVE_KEY := "active_mod"
const MODS_PATH := "res://data/mods.json"

## Резервные значения, если mods.json/DataRegistry недоступны.
const FALLBACK_CASH := 30
const FALLBACK_LIVES := 10
const FALLBACK_ENERGY := 10.0
const FALLBACK_SPACING_MS := 700
const FALLBACK_SPEED := 60.0
const FALLBACK_WAVE_SIZE := 10

## Имя активного мода ("" — мод не активен).
var active_name: String = ""
## Валидированные дельты: item -> {asset: value}.
var deltas: Dictionary = {}

## item -> {asset: type} из mod_assets (read-only ссылка на данные DataRegistry).
var _items: Dictionary = {}
## asset -> metadata из asset_library (нужна для arrayIndexed: key_field/val_field).
var _asset_meta: Dictionary = {}


func _ready() -> void:
	_ensure_library()
	_load_from_save()


# ------------------------------------------------------------------- library ---

## Ленивая инициализация справочников из mods.json (через DataRegistry, если он есть).
func _ensure_library() -> void:
	if not _items.is_empty():
		return
	var registry: Node = get_node_or_null("/root/DataRegistry")
	var source: Variant = null
	if registry != null:
		source = registry.get("mods")
	if typeof(source) != TYPE_DICTIONARY or (source as Dictionary).is_empty():
		source = _read_mods_json()
	_set_library(source if typeof(source) == TYPE_DICTIONARY else {})


func _set_library(data: Dictionary) -> void:
	_items = {}
	_asset_meta = {}
	var raw_items: Variant = data.get("mod_assets", {})
	if typeof(raw_items) == TYPE_DICTIONARY:
		_items = raw_items
	var raw_meta: Variant = data.get("asset_library", {})
	if typeof(raw_meta) == TYPE_DICTIONARY:
		_asset_meta = raw_meta


func _read_mods_json() -> Variant:
	if not FileAccess.file_exists(MODS_PATH):
		push_warning("Mods: нет файла %s" % MODS_PATH)
		return null
	var file := FileAccess.open(MODS_PATH, FileAccess.READ)
	if file == null:
		return null
	return JSON.parse_string(file.get_as_text())


# --------------------------------------------------------------------- state ---

func is_active() -> bool:
	return not deltas.is_empty()


## Копия активного мода: {"name": String, "deltas": <modAsObject>}.
func get_mod() -> Dictionary:
	return {"name": active_name, "deltas": deltas.duplicate(true)}


## Значение оверрайда или fallback, если мод/ассет не задан.
func get_value(item: String, asset: String, fallback: Variant = null) -> Variant:
	if not is_active():
		return fallback
	var item_deltas: Variant = deltas.get(item)
	if typeof(item_deltas) != TYPE_DICTIONARY:
		return fallback
	var item_values: Dictionary = item_deltas
	return item_values.get(asset, fallback)


func has_override(item: String, asset: String) -> bool:
	var item_deltas: Variant = deltas.get(item)
	if typeof(item_deltas) != TYPE_DICTIONARY:
		return false
	var item_values: Dictionary = item_deltas
	return item_values.has(asset)


# ------------------------------------------------------------------ mutators ---

## Применить мод. Валидирует ВСЁ; при любой ошибке активный мод не меняется.
func set_mod(obj: Dictionary, name: String = "custom") -> bool:
	_ensure_library()
	var validated: Variant = _validate_mod(obj)
	if typeof(validated) != TYPE_DICTIONARY:
		push_warning("Mods: мод '%s' отклонён валидацией, активный мод не изменён" % name)
		return false

	var valid: Dictionary = validated
	deltas = valid.duplicate(true)
	active_name = name if not name.is_empty() else "custom"
	_store()
	mod_changed.emit(active_name)
	return true


## Принять JSON-файл мода. Поддерживаются оба формата:
##   {"item": {"asset": value}}                     — «голый» modAsObject;
##   {"name": "...", "deltas": {"item": {...}}}     — как отдаёт mod_to_json().
func set_mod_from_json(text: String) -> bool:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Mods: JSON мода не является объектом")
		return false

	var obj: Dictionary = parsed
	var mod_name := "custom"
	var raw_deltas: Variant = obj.get("deltas")
	if typeof(raw_deltas) == TYPE_DICTIONARY:
		mod_name = String(obj.get("name", "custom"))
		obj = raw_deltas
	return set_mod(obj, mod_name)


func mod_to_json() -> String:
	return JSON.stringify(get_mod(), "\t")


func clear_mod() -> void:
	if active_name.is_empty() and deltas.is_empty():
		return
	active_name = ""
	deltas = {}
	_store()
	mod_changed.emit("")


# ----------------------------------------------------------------- save/load ---

func _store() -> void:
	var save: Node = get_node_or_null("/root/SaveGame")
	if save == null:
		return
	var raw_data: Variant = save.get("data")
	if typeof(raw_data) != TYPE_DICTIONARY:
		return
	# SaveGame.data — тот же объект-словарь (Dictionary передаётся по ссылке).
	var save_data: Dictionary = raw_data
	if deltas.is_empty():
		save_data.erase(SAVE_KEY)
	else:
		save_data[SAVE_KEY] = {"name": active_name, "deltas": deltas.duplicate(true)}
	if save.has_method("queue_save"):
		save.call("queue_save")


func _load_from_save() -> void:
	active_name = ""
	deltas = {}

	var save: Node = get_node_or_null("/root/SaveGame")
	if save == null:
		return
	var raw_data: Variant = save.get("data")
	if typeof(raw_data) != TYPE_DICTIONARY:
		return
	var save_data: Dictionary = raw_data

	var stored: Variant = save_data.get(SAVE_KEY)
	if typeof(stored) != TYPE_DICTIONARY:
		return
	var data: Dictionary = stored

	var raw: Variant = data.get("deltas", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return

	var validated: Variant = _validate_mod(raw)
	if typeof(validated) != TYPE_DICTIONARY:
		# Битый/устаревший мод из сейва: отключаем, чтобы не сломать запуск.
		push_warning("Mods: сохранённый мод не прошёл валидацию и отключён")
		save_data.erase(SAVE_KEY)
		if save.has_method("queue_save"):
			save.call("queue_save")
		return

	var loaded: Dictionary = validated
	if loaded.is_empty():
		return
	deltas = loaded
	active_name = String(data.get("name", "custom"))


# --------------------------------------------------------------- validation ---

## Возвращает нормализованные дельты или null, если мод невалиден.
## Пустой словарь — валидный (пустой) мод.
func _validate_mod(obj: Dictionary) -> Variant:
	var out: Dictionary = {}

	for item_key in obj.keys():
		var item := String(item_key)
		var raw_types: Variant = _items.get(item)
		if typeof(raw_types) != TYPE_DICTIONARY:
			push_warning("Mods: неизвестный item '%s'" % item)
			return null

		var raw_entry: Variant = obj[item_key]
		if typeof(raw_entry) != TYPE_DICTIONARY:
			push_warning("Mods: item '%s' должен быть объектом asset->value" % item)
			return null

		var asset_types: Dictionary = raw_types
		var entry: Dictionary = raw_entry
		var out_entry: Dictionary = {}
		for asset_key in entry.keys():
			var asset := String(asset_key)
			var expected := String(asset_types.get(asset, ""))
			if expected.is_empty():
				push_warning("Mods: неизвестный asset '%s.%s'" % [item, asset])
				return null

			var value: Variant = entry[asset_key]
			if not _is_valid_value(expected, asset, value):
				push_warning("Mods: неверный тип значения для '%s.%s' (ожидался %s)"
					% [item, asset, expected])
				return null

			out_entry[asset] = _normalize_value(expected, value)
		out[item] = out_entry

	return out


func _is_valid_value(expected: String, asset: String, value: Variant) -> bool:
	match expected:
		"number":
			return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
		"integer":
			if typeof(value) == TYPE_INT:
				return true
			# JSON может отдать целое как float — принимаем, если дробной части нет.
			return typeof(value) == TYPE_FLOAT and is_equal_approx(float(value), roundf(float(value)))
		"boolean":
			return typeof(value) == TYPE_BOOL
		"string":
			return typeof(value) == TYPE_STRING
		"arrayIndexed":
			return _is_valid_indexed(asset, value)
		_:
			return false


## arrayIndexed в моде — объект с двумя массивами (см. key_field/val_field
## в asset_library), например {"wave": [...], "rate": [...]}.
func _is_valid_indexed(asset: String, value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var data: Dictionary = value

	var meta: Variant = _asset_meta.get(asset)
	var key_field := ""
	var val_field := ""
	if typeof(meta) == TYPE_DICTIONARY:
		var meta_dict: Dictionary = meta
		key_field = String(meta_dict.get("key_field", ""))
		val_field = String(meta_dict.get("val_field", ""))

	if not key_field.is_empty() and not val_field.is_empty():
		var raw_keys: Variant = data.get(key_field)
		var raw_vals: Variant = data.get(val_field)
		if not _is_numeric_array(raw_keys) or not _is_numeric_array(raw_vals):
			return false
		var keys: Array = raw_keys
		var vals: Array = raw_vals
		return keys.size() == vals.size()

	# Без метаданных: ровно два числовых массива одинаковой длины.
	if data.size() != 2:
		return false
	var sizes: Array[int] = []
	var keys_list: Array = data.keys()
	for key in keys_list:
		var arr: Variant = data[key]
		if not _is_numeric_array(arr):
			return false
		var arr_list: Array = arr
		sizes.append(arr_list.size())
	return sizes[0] == sizes[1]


func _is_numeric_array(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	for item in list:
		if typeof(item) != TYPE_INT and typeof(item) != TYPE_FLOAT:
			return false
	return true


func _normalize_value(expected: String, value: Variant) -> Variant:
	if expected == "integer" and typeof(value) == TYPE_FLOAT:
		return int(roundf(float(value)))
	return value


# ------------------------------------------------------------------ helpers ---
#
# Хелперы отдают fallback, если оверрайда нет. Вызывающий (DataRegistry)
# передаёт сюда значение по умолчанию из constants/enemies.

func starting_cash(difficulty: String, fallback: int = FALLBACK_CASH) -> int:
	return int(get_value("GameSettings", "starting_cash_%s" % difficulty, fallback))


## В mods.json нет ассета player_lives (жизни живут в constants.game_manager),
## поэтому пока всегда fallback. Расширять только вместе с mods.json.
func player_lives(fallback: int = FALLBACK_LIVES) -> int:
	return int(get_value("GameSettings", "player_lives", fallback))


func difficulty_speed(difficulty: String, fallback: float = FALLBACK_SPEED) -> float:
	return float(get_value("GameSettings", "attacker_speed_%s" % difficulty, fallback))


func wave_size(fallback: int = FALLBACK_WAVE_SIZE) -> int:
	return int(get_value("GameSettings", "wave_size", fallback))


## Интервал между атакующими в миллисекундах (как в mods.json).
func attacker_spacing_ms(fallback: int = FALLBACK_SPACING_MS) -> int:
	return int(get_value("GameSettings", "attacker_spacing", fallback))


func attacker_energy(fallback: float = FALLBACK_ENERGY) -> float:
	return float(get_value("GameSettings", "attacker_energy", fallback))


## Таблица HP по волнам для сложности: {"1": 1.3, "10": 1.2, ...}.
## Пустой словарь — оверрайда нет ( или он битый).
func hp_rate_table(difficulty: String) -> Dictionary:
	var raw: Variant = get_value("GameSettings", "attacker_hp_rate_%s" % difficulty, null)
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var data: Dictionary = raw
	var raw_waves: Variant = data.get("wave", [])
	var raw_rates: Variant = data.get("rate", [])
	if typeof(raw_waves) != TYPE_ARRAY or typeof(raw_rates) != TYPE_ARRAY:
		return {}
	var waves: Array = raw_waves
	var rates: Array = raw_rates

	var out: Dictionary = {}
	var count := mini(waves.size(), rates.size())
	for i in count:
		out[str(int(waves[i]))] = float(rates[i])
	return out
