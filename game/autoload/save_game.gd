extends Node
## Сохранения и настройки. Заменяет Flash SharedObject "onslaught".
## Файл: user://save.json (та же логическая схема полей, что в оригинале).

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 1
const SAVE_DEBOUNCE_SEC := 0.5

var data: Dictionary = {}

var _save_timer: Timer


func _ready() -> void:
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_DEBOUNCE_SEC
	_save_timer.timeout.connect(save_game)
	add_child(_save_timer)
	load_game()


func default_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"settings": {
			"sound": true,
			"sound_volume": 80,
			"sound_pan": 1.6,
			"sound_announce_wave": true,
			"smoke": true,
			"smoke_max": 100,
			"quality": "high",
			"time_scale": 1.0,
			"wave_follow": false,
			"turret_info_show": true,
		},
		"unlocks": {
			"extreme": false,
			"sandbox": false,
			"sandbox2": false,
			"modding": false,
			"challenge": false,
			"tutorial_done": false,
		},
		"completed": {"easy": false, "medium": false, "hard": false},
		"best": {},
		"custom_maps": {},
		"player_name": "",
	}


func load_game() -> void:
	data = default_data()

	if FileAccess.file_exists(SAVE_PATH):
		var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if file != null:
			var text := file.get_as_text()
			var parsed: Variant = JSON.parse_string(text)
			if typeof(parsed) == TYPE_DICTIONARY:
				_merge_defaults(data, parsed)
				_migrate()
			else:
				var backup := SAVE_PATH + ".bak"
				var backup_file := FileAccess.open(backup, FileAccess.WRITE)
				if backup_file != null:
					backup_file.store_string(text)
				push_warning("SaveGame: повреждённый сейв, бэкап: %s" % backup)
		else:
			push_warning("SaveGame: не удалось открыть %s" % SAVE_PATH)
	else:
		save_game()

	_register_custom_maps()
	save_game()


func _register_custom_maps() -> void:
	if not has_node("/root/DataRegistry"):
		return
	var custom: Variant = data.get("custom_maps", {})
	if typeof(custom) == TYPE_DICTIONARY:
		for id in custom.keys():
			if typeof(custom[id]) == TYPE_DICTIONARY:
				DataRegistry.register_custom_map(String(id), custom[id])


func _migrate() -> void:
	var version := int(data.get("version", 0))
	if version < SAVE_VERSION:
		# Заготовка под будущие миграции.
		data["version"] = SAVE_VERSION


func save_game() -> void:
	if _save_timer != null:
		_save_timer.stop()
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("SaveGame: не удалось записать %s" % SAVE_PATH)
		return
	file.store_string(JSON.stringify(data, "\t"))


## Отложенная запись для частых изменений (ползунки настроек).
func queue_save() -> void:
	if _save_timer != null:
		_save_timer.start()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if data is Dictionary and not data.is_empty():
			save_game()


func _merge_defaults(target: Dictionary, source: Dictionary) -> void:
	for key in source.keys():
		if target.has(key) and typeof(target[key]) == TYPE_DICTIONARY and typeof(source[key]) == TYPE_DICTIONARY:
			_merge_defaults(target[key], source[key])
		else:
			target[key] = source[key]


func get_setting(key: String, fallback: Variant = null) -> Variant:
	return data.get("settings", {}).get(key, fallback)


func set_setting(key: String, value: Variant) -> void:
	data["settings"][key] = value
	queue_save()


func is_unlocked(mode: String) -> bool:
	return bool(data.get("unlocks", {}).get(mode, false))


func unlock_mode(mode: String) -> void:
	data["unlocks"][mode] = true
	queue_save()


func complete_difficulty(difficulty: String) -> void:
	data["completed"][difficulty] = true
	queue_save()


func is_difficulty_complete(difficulty: String) -> bool:
	return bool(data.get("completed", {}).get(difficulty, false))


func set_best(key: String, value: Variant) -> void:
	data["best"][key] = value
	queue_save()


func get_best(key: String, fallback: Variant = null) -> Variant:
	return data.get("best", {}).get(key, fallback)


# ------------------------------------------------------------ custom maps ---

func save_custom_map(id: String, map_data: Dictionary) -> void:
	if id.is_empty() or typeof(map_data) != TYPE_DICTIONARY:
		return
	var stored: Dictionary = map_data.duplicate(true)
	stored["id"] = id
	data["custom_maps"][id] = stored
	if has_node("/root/DataRegistry"):
		DataRegistry.register_custom_map(id, stored)
	queue_save()


func get_custom_map(id: String) -> Dictionary:
	var stored: Variant = data.get("custom_maps", {}).get(id, null)
	return stored if typeof(stored) == TYPE_DICTIONARY else {}


func delete_custom_map(id: String) -> void:
	data.get("custom_maps", {}).erase(id)
	if has_node("/root/DataRegistry"):
		DataRegistry.unregister_custom_map(id)
	queue_save()


func list_custom_maps() -> Array:
	var out: Array = []
	var maps: Variant = data.get("custom_maps", {})
	if typeof(maps) != TYPE_DICTIONARY:
		return out
	for id in maps.keys():
		if typeof(maps[id]) == TYPE_DICTIONARY:
			out.append({"id": String(id), "name": String(maps[id].get("name", id))})
	out.sort_custom(func(a, b): return String(a["name"]) < String(b["name"]))
	return out
