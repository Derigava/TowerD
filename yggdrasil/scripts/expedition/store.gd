extends RefCounted
class_name ExpeditionStore
## One synchronous writer for the expedition profile and run. Campaign
## checkpoints and endless records are neither read nor migrated by this module.

const RunModel = preload("res://scripts/expedition/run.gd")
const Rules = preload("res://scripts/expedition/rules.gd")
const Catalog = preload("res://scripts/expedition/catalog.gd")
const Sim = preload("res://scripts/sim.gd")

const PATH: String = "user://expeditions_v1.json"
const SCHEMA: int = 1

var path: String = PATH
var revision: int = 0
var profile: Dictionary = _default_profile()
var run: RunModel = null
var last_error: String = ""

var _blocked: bool = false
var _disk_text: String = ""
var _sim_factions: Dictionary = {}
var _sim_attackers: Array = []
var _sim_types: Dictionary = {}


func _init(custom_path: String = "") -> void:
	if not custom_path.is_empty():
		path = custom_path
	_sim_factions = Sim.FACTIONS.duplicate(true)
	_sim_attackers = Sim.ATTACKERS.duplicate()
	_sim_types = Sim.TYPES.duplicate(true)
	self.load()


func new_run(
	run_id: String,
	run_seed: int,
	factions: Array,
	vows: Array,
	sim_factions: Dictionary = Sim.FACTIONS,
	sim_attackers: Array = Sim.ATTACKERS,
	sim_types: Dictionary = Sim.TYPES,
	mirror: bool = false,
	replace_confirmed: bool = false
) -> bool:
	if _blocked:
		return _fail("Повреждённый или неизвестный файл не перезаписывается автоматически")
	if run != null:
		if run.state == "result":
			if profile.get("last_award_run") != run.id:
				return _fail("Сначала зафиксируйте результат завершённого похода")
		elif run.state != "lost" and not replace_confirmed:
			return _fail("Активный поход нельзя заменить без явного подтверждения")
	if profile.get("last_award_run") == run_id:
		return _fail("ID уже закрытого похода нельзя использовать повторно")
	var gift_id: String = ""
	var gift_value: Variant = profile.get("next_supply")
	if gift_value != null:
		if not (gift_value is String) or not Catalog.is_known_supply(String(gift_value)):
			return _fail("Некорректный дорожный подарок в профиле")
		gift_id = String(gift_value)
		if not Catalog.supply_allowed(gift_id, vows):
			return _fail("Дорожный подарок %s несовместим с выбранными веригами: выберите другой или откажитесь" % gift_id)
	var candidate: RunModel = RunModel.new()
	if not candidate.start_new(run_id, run_seed, factions, vows, sim_factions, sim_attackers, sim_types, mirror, gift_id):
		return _fail(candidate.last_error)
	var previous_run: RunModel = run
	var previous_factions: Dictionary = _sim_factions
	var previous_attackers: Array = _sim_attackers
	var previous_types: Dictionary = _sim_types
	var previous_profile: Dictionary = profile.duplicate(true)
	run = candidate
	profile["next_supply"] = null
	_sim_factions = sim_factions.duplicate(true)
	_sim_attackers = sim_attackers.duplicate()
	_sim_types = sim_types.duplicate(true)
	if not save():
		run = previous_run
		profile = previous_profile
		_sim_factions = previous_factions
		_sim_attackers = previous_attackers
		_sim_types = previous_types
		return false
	last_error = ""
	return true


func load(
	sim_factions: Dictionary = Sim.FACTIONS,
	sim_attackers: Array = Sim.ATTACKERS,
	sim_types: Dictionary = Sim.TYPES
) -> bool:
	if not FileAccess.file_exists(path):
		if FileAccess.file_exists(_backup_path()):
			_blocked = true
			return _fail("Основной файл отсутствует; требуется явное recover_backup()")
		if revision == 0 and run == null and _disk_text.is_empty():
			profile = _default_profile()
			_sim_factions = sim_factions.duplicate(true)
			_sim_attackers = sim_attackers.duplicate()
			_sim_types = sim_types.duplicate(true)
			_blocked = false
			last_error = ""
			return true
		_blocked = true
		return _fail("Файл экспедиции потерян; автоматическая замена запрещена")
	var raw: String = FileAccess.get_file_as_string(path)
	var decoded: Dictionary = _read_shell(path, sim_factions, sim_attackers, sim_types)
	if decoded.has("error"):
		_blocked = true
		return _fail(String(decoded["error"]))
	revision = decoded["revision"]
	profile = decoded["profile"]
	run = decoded["run"]
	_sim_factions = sim_factions.duplicate(true)
	_sim_attackers = sim_attackers.duplicate()
	_sim_types = sim_types.duplicate(true)
	_disk_text = raw
	_blocked = false
	last_error = ""
	return true


## Atomically stage, read back, back up the previous canonical file, then rename.
## The in-memory revision advances only after the final rename succeeds.
func save() -> bool:
	if _blocked:
		return _fail("Сохранение заблокировано до восстановления повреждённого файла")
	var next_revision: int = revision + 1
	var shell: Dictionary = {
		"schema": SCHEMA,
		"revision": next_revision,
		"profile": profile.duplicate(true),
		"run": run.to_dict() if run != null else null,
	}
	var validated: Dictionary = _decode_shell(shell, _sim_factions, _sim_attackers, _sim_types)
	if validated.has("error"):
		return _fail("Отказ записи некорректного состояния: " + String(validated["error"]))
	var payload: String = JSON.stringify(shell, "\t", true, true)
	var base_dir: String = path.get_base_dir()
	if not base_dir.is_empty() and DirAccess.make_dir_recursive_absolute(base_dir) != OK:
		return _fail("Не удалось создать каталог сохранения")

	var canonical_exists: bool = FileAccess.file_exists(path)
	var previous_text: String = ""
	if canonical_exists:
		previous_text = FileAccess.get_file_as_string(path)
		var disk: Dictionary = _read_shell(path, _sim_factions, _sim_attackers, _sim_types)
		if disk.has("error"):
			_blocked = true
			return _fail("Файл на диске повреждён; запись отменена")
		if int(disk["revision"]) != revision or (not _disk_text.is_empty() and previous_text != _disk_text):
			_blocked = true
			return _fail("Файл изменился извне; требуется явная загрузка")
	elif revision != 0 or not _disk_text.is_empty():
		_blocked = true
		return _fail("Канонический файл исчез; запись отменена")

	var temp: String = _temp_path()
	if not _write_verified(temp, payload):
		_drop(temp)
		return _fail("Не удалось записать или перечитать временный файл")
	if canonical_exists:
		var backup_temp: String = _backup_path() + ".tmp"
		if not _write_verified(backup_temp, previous_text):
			_drop(temp)
			_drop(backup_temp)
			return _fail("Не удалось создать резервную копию")
		if DirAccess.rename_absolute(backup_temp, _backup_path()) != OK:
			_drop(temp)
			_drop(backup_temp)
			return _fail("Не удалось зафиксировать резервную копию")
	if DirAccess.rename_absolute(temp, path) != OK:
		_drop(temp)
		return _fail("Не удалось заменить канонический файл")
	revision = next_revision
	_disk_text = payload
	_blocked = false
	last_error = ""
	return true


## Commit only a model-certified final result. Repeating the exact commit is a
## no-op, including its revision and pending scene.
func commit_result() -> bool:
	if _blocked:
		return _fail("Награда заблокирована до восстановления файла")
	if run == null:
		return _fail("Нет похода для фиксации")
	var checked: RunModel = RunModel.new()
	if not checked.restore(run.to_dict(), _sim_factions, _sim_attackers, _sim_types):
		return _fail("Повреждённый поход не даёт награды: " + checked.last_error)
	if checked.state != "result" or checked.stage != 4 or checked.path.size() != 5 or checked.current_map() != "root_bend":
		return _fail("Награда доступна только на последнем узле")
	if checked.integrity <= 0 or checked.completed.size() != 5:
		return _fail("Награда требует положительной целостности и пять побед")
	for completed_result in checked.completed:
		if completed_result != true:
			return _fail("Не все пять боёв подтверждены")
	var profile_result: Dictionary = _decode_profile(profile)
	if profile_result.has("error"):
		return _fail(String(profile_result["error"]))
	var next_profile: Dictionary = profile_result["profile"]
	var selected_vows: Array = checked.start["vows"]
	var full_set: bool = _is_full_vow_set(selected_vows, checked.ruleset)

	if next_profile.get("last_award_run") == checked.id:
		for vow_id in selected_vows:
			if not (next_profile["won_vows"] as Array).has(vow_id):
				return _fail("Повторная фиксация не совпадает с won_vows")
		if full_set and not (next_profile["unlocked"] as Array).has(Catalog.LEGEND_ID):
			return _fail("Повторная фиксация потеряла Зеркало")
		last_error = ""
		return true

	var won: Array = (next_profile["won_vows"] as Array).duplicate()
	for vow_id in selected_vows:
		if not won.has(vow_id):
			won.append(vow_id)
	var ordered_won: Array = []
	for vow_id in Catalog.vow_ids():
		if won.has(vow_id):
			ordered_won.append(vow_id)
	next_profile["won_vows"] = ordered_won
	if full_set and not (next_profile["unlocked"] as Array).has(Catalog.LEGEND_ID):
		(next_profile["unlocked"] as Array).append(Catalog.LEGEND_ID)
		next_profile["pending_scene"] = Catalog.LEGEND_ID
	next_profile["last_award_run"] = checked.id
	# next_supply intentionally stays null: travel gifts and supply effects are
	# outside this stage and cannot be emitted accidentally by the model.
	var previous_profile: Dictionary = profile.duplicate(true)
	profile = next_profile
	if not save():
		profile = previous_profile
		return false
	last_error = ""
	return true


func set_next_supply(supply_id: String) -> bool:
	if _blocked:
		return _fail("Файл требует восстановления")
	if not Catalog.is_known_supply(supply_id):
		return _fail("Неизвестный дорожный подарок")
	var previous: Variant = profile.get("next_supply")
	profile["next_supply"] = supply_id
	if not save():
		profile["next_supply"] = previous
		return false
	last_error = ""
	return true


func clear_next_supply() -> bool:
	if _blocked:
		return _fail("Файл требует восстановления")
	var previous: Variant = profile.get("next_supply")
	if previous == null:
		last_error = ""
		return true
	profile["next_supply"] = null
	if not save():
		profile["next_supply"] = previous
		return false
	last_error = ""
	return true


func acknowledge_mirror_scene() -> bool:
	if _blocked:
		return _fail("Файл требует восстановления")
	if profile.get("pending_scene") == null:
		last_error = ""
		return true
	if profile.get("pending_scene") != Catalog.LEGEND_ID:
		return _fail("Неизвестная ожидающая сцена")
	var previous: Variant = profile["pending_scene"]
	profile["pending_scene"] = null
	if not save():
		profile["pending_scene"] = previous
		return false
	last_error = ""
	return true


## Explicit recovery is the only operation allowed to replace a damaged or
## unknown canonical file. A valid canonical file is never downgraded to .bak.
func recover_backup(
	sim_factions: Dictionary = Sim.FACTIONS,
	sim_attackers: Array = Sim.ATTACKERS,
	sim_types: Dictionary = Sim.TYPES
) -> bool:
	if not FileAccess.file_exists(_backup_path()):
		return _fail("Резервная копия отсутствует")
	if FileAccess.file_exists(path):
		var canonical: Dictionary = _read_shell(path, sim_factions, sim_attackers, sim_types)
		if not canonical.has("error"):
			return _fail("Канонический файл исправен; откат к копии запрещён")
	var backup_text: String = FileAccess.get_file_as_string(_backup_path())
	var decoded: Dictionary = _read_shell(_backup_path(), sim_factions, sim_attackers, sim_types)
	if decoded.has("error"):
		return _fail("Резервная копия повреждена: " + String(decoded["error"]))
	var base_dir: String = path.get_base_dir()
	if not base_dir.is_empty() and DirAccess.make_dir_recursive_absolute(base_dir) != OK:
		return _fail("Не удалось создать каталог восстановления")
	var temp: String = _temp_path()
	if not _write_verified(temp, backup_text):
		_drop(temp)
		return _fail("Не удалось перечитать восстановленный файл")
	if DirAccess.rename_absolute(temp, path) != OK:
		_drop(temp)
		return _fail("Не удалось восстановить канонический файл")
	revision = decoded["revision"]
	profile = decoded["profile"]
	run = decoded["run"]
	_sim_factions = sim_factions.duplicate(true)
	_sim_attackers = sim_attackers.duplicate()
	_sim_types = sim_types.duplicate(true)
	_disk_text = backup_text
	_blocked = false
	last_error = ""
	return true


func is_blocked() -> bool:
	return _blocked


func _temp_path() -> String:
	return path + ".tmp"


func _backup_path() -> String:
	return path + ".bak"


static func _read_shell(
	file_path: String,
	sim_factions: Dictionary,
	sim_attackers: Array,
	sim_types: Dictionary
) -> Dictionary:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file_path)) != OK:
		return {"error": "Повреждён JSON: " + json.get_error_message()}
	if not (json.data is Dictionary):
		return {"error": "Корень сохранения должен быть объектом"}
	return _decode_shell(json.data, sim_factions, sim_attackers, sim_types)


static func _decode_shell(
	value: Variant,
	sim_factions: Dictionary,
	sim_attackers: Array,
	sim_types: Dictionary
) -> Dictionary:
	if not (value is Dictionary):
		return {"error": "Сохранение должно быть объектом"}
	var data: Dictionary = value
	for key in ["schema", "revision", "profile", "run"]:
		if not data.has(key):
			return {"error": "Нет поля сохранения " + key}
	if not _is_integer(data["schema"]) or int(data["schema"]) != SCHEMA:
		return {"error": "Неизвестная версия схемы сохранения"}
	if not _is_integer(data["revision"]) or int(data["revision"]) < 0:
		return {"error": "Некорректная revision"}
	var profile_result: Dictionary = _decode_profile(data["profile"])
	if profile_result.has("error"):
		return profile_result
	var clean_profile: Dictionary = profile_result["profile"]
	var decoded_run: RunModel = null
	if data["run"] != null:
		if not (data["run"] is Dictionary):
			return {"error": "run должен быть объектом или null"}
		decoded_run = RunModel.new()
		if not decoded_run.restore(data["run"], sim_factions, sim_attackers, sim_types):
			return {"error": "Повреждён run: " + decoded_run.last_error}
	if decoded_run != null and clean_profile.get("last_award_run") == decoded_run.id:
		if not decoded_run.is_complete():
			return {"error": "last_award_run ссылается на незавершённый поход"}
		for vow_id in decoded_run.start["vows"] as Array:
			if not (clean_profile["won_vows"] as Array).has(vow_id):
				return {"error": "Зафиксированный поход потерял щит в won_vows"}
		if _is_full_vow_set(decoded_run.start["vows"], decoded_run.ruleset) and not (clean_profile["unlocked"] as Array).has(Catalog.LEGEND_ID):
			return {"error": "Полный зафиксированный поход потерял Зеркало"}
	return {
		"revision": int(data["revision"]),
		"profile": clean_profile,
		"run": decoded_run,
	}


static func _decode_profile(value: Variant) -> Dictionary:
	if not (value is Dictionary):
		return {"error": "profile должен быть объектом"}
	var data: Dictionary = value
	for key in ["won_vows", "unlocked", "next_supply", "last_award_run", "pending_scene"]:
		if not data.has(key):
			return {"error": "Нет поля profile." + key}
	if not (data["won_vows"] is Array):
		return {"error": "won_vows должен быть массивом"}
	var seen: Dictionary = {}
	for vow_value in data["won_vows"] as Array:
		if not (vow_value is String) or not Catalog.is_known_vow(String(vow_value)):
			return {"error": "Неизвестный ID в won_vows"}
		if seen.has(vow_value):
			return {"error": "Повтор ID в won_vows"}
		seen[vow_value] = true
	var ordered_won: Array = []
	for vow_id in Catalog.vow_ids():
		if seen.has(vow_id):
			ordered_won.append(vow_id)
	if not (data["unlocked"] is Array):
		return {"error": "unlocked должен быть массивом"}
	var unlocked: Array = []
	for unlock_value in data["unlocked"] as Array:
		if unlock_value != Catalog.LEGEND_ID:
			return {"error": "Неизвестный ID в unlocked"}
		if unlocked.has(unlock_value):
			return {"error": "Повтор Зеркала в unlocked"}
		unlocked.append(unlock_value)
	if data["next_supply"] != null and (not (data["next_supply"] is String) or not Catalog.is_known_supply(String(data["next_supply"]))):
		return {"error": "Некорректный дорожный подарок в профиле"}
	if data["last_award_run"] != null and (not (data["last_award_run"] is String) or String(data["last_award_run"]).is_empty()):
		return {"error": "Некорректный last_award_run"}
	if data["pending_scene"] != null and data["pending_scene"] != Catalog.LEGEND_ID:
		return {"error": "Неизвестная pending_scene"}
	if data["pending_scene"] != null and not unlocked.has(Catalog.LEGEND_ID):
		return {"error": "pending_scene без права на Зеркало"}
	return {"profile": {
		"won_vows": ordered_won,
		"unlocked": unlocked,
		"next_supply": String(data["next_supply"]) if data["next_supply"] != null else null,
		"last_award_run": data["last_award_run"],
		"pending_scene": data["pending_scene"],
	}}


static func _is_full_vow_set(selected: Array, ruleset: int) -> bool:
	var required: Array = Catalog.required_vow_ids(ruleset)
	if required.is_empty() or selected.size() != required.size():
		return false
	var selected_set: Dictionary = {}
	for vow_id in selected:
		if selected_set.has(vow_id) or not required.has(vow_id):
			return false
		selected_set[vow_id] = true
	for required_id in required:
		if not selected_set.has(required_id):
			return false
	return true


static func _default_profile() -> Dictionary:
	return {
		"won_vows": [],
		"unlocked": [],
		"next_supply": null,
		"last_award_run": null,
		"pending_scene": null,
	}


static func _write_verified(temp_path: String, payload: String) -> bool:
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(payload)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK:
		return false
	return FileAccess.get_file_as_string(temp_path) == payload


static func _drop(file_path: String) -> void:
	if FileAccess.file_exists(file_path):
		DirAccess.remove_absolute(file_path)


static func _is_integer(value: Variant) -> bool:
	if value is int:
		return true
	return value is float and is_finite(float(value)) and floor(float(value)) == float(value)


func _fail(message: String) -> bool:
	last_error = message
	return false
