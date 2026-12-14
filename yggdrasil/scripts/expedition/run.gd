extends RefCounted
class_name ExpeditionRun
## Serializable five-battle state machine. No Node, Callable, supply effect or
## simulation object is retained; Sim catalogs are consumed only at validation.

const Rules = preload("res://scripts/expedition/rules.gd")
const Catalog = preload("res://scripts/expedition/catalog.gd")
const Supply = preload("res://scripts/expedition/supply.gd")

const STATES: Array = ["prepare", "route", "battle", "result", "lost"]
const MAP_OPTIONS: Array = [
	["origin"],
	["serpentine", "root_bend"],
	["fork"],
	["labyrinth", "serpentine"],
	["root_bend"],
]
const ROUTE_OPTIONS: Dictionary = {
	0: ["serpentine", "root_bend"],
	2: ["labyrinth", "serpentine"],
}
const FIXED_NEXT_MAP: Dictionary = {
	1: "fork",
	3: "root_bend",
}
const MAX_BAG: int = 2
const OFFER_SIZE: int = 3

var id: String = ""
var ruleset: int = Rules.RULESET_VERSION
var seed: int = 0
var start: Dictionary = {}
var state: String = "idle"
var stage: int = 0
var path: Array = []
var integrity: int = 0
## One terminal result per stage. A route state has already completed its current
## stage; prepare/battle/lost have not. Result requires all five entries.
var completed: Array = []
var bag: Array = []
var offer: Variant = null
var axis: Variant = null
var battle: Variant = null
var last_error: String = ""

var _tower_ids: Array = []


func start_new(
	run_id: String,
	run_seed: int,
	factions: Array,
	vows: Array,
	sim_factions: Dictionary,
	sim_attackers: Array,
	sim_types: Dictionary,
	mirror: bool = false,
	initial_supply_id: String = ""
) -> bool:
	if run_id.is_empty():
		return _fail("Пустой ID похода")
	var checked: Dictionary = _check_selection(factions, vows, sim_factions, sim_attackers, sim_types)
	if checked.has("error"):
		return _fail(String(checked["error"]))
	var clean_vows: Array = checked["vows"]
	var clean_factions: Array = checked["factions"]
	var context: Dictionary = {"kind": "expedition", "vows": clean_vows}
	if initial_supply_id != "":
		if not Catalog.is_known_supply(initial_supply_id) or not Catalog.supply_allowed(initial_supply_id, clean_vows):
			return _fail("Подарок несовместим с выбранными веригами")

	id = run_id
	ruleset = Rules.RULESET_VERSION
	seed = run_seed
	start = {
		"vows": clean_vows.duplicate(),
		"factions": clean_factions.duplicate(),
		"mirror": mirror,
	}
	state = "prepare"
	stage = 0
	path = ["origin"]
	integrity = Rules.integrity_cap(context)
	completed = [false, false, false, false, false]
	bag = []
	if initial_supply_id != "":
		bag.append({"uid": "gift-%s-%s" % [id, initial_supply_id], "id": initial_supply_id})
	offer = _make_offer(0)
	axis = null
	battle = null
	_tower_ids = (checked["tower_ids"] as Array).duplicate()
	last_error = ""
	return true


func _make_offer(offer_index: int) -> Dictionary:
	return {"index": offer_index, "ids": Supply.make_offer(seed, offer_index, start.get("vows", []), OFFER_SIZE)}


func offer_active() -> bool:
	return offer is Dictionary


func offer_ids() -> Array:
	if offer is Dictionary:
		return (offer["ids"] as Array).duplicate()
	return []


func resolve_offer(supply_id: String, replace_slot: int = -1) -> bool:
	if offer == null or not (offer is Dictionary):
		return _fail("Предложение уже обработано")
	var active: Dictionary = offer
	var offered: Array = active.get("ids", [])
	if supply_id == "":
		offer = null
		last_error = ""
		return true
	if not offered.has(supply_id):
		return _fail("Припас не входит в текущее предложение")
	if not Catalog.is_known_supply(supply_id) or not Catalog.supply_allowed(supply_id, start.get("vows", [])):
		return _fail("Припас запрещён выбранными веригами")
	var uid: String = Supply.instance_uid(id, supply_id, int(active.get("index", 0)))
	if bag.size() >= MAX_BAG:
		if replace_slot < 0 or replace_slot >= bag.size():
			return _fail("Сумка заполнена: выберите место для замены или пройдите мимо")
		bag[replace_slot] = {"uid": uid, "id": supply_id}
	else:
		bag.append({"uid": uid, "id": supply_id})
	offer = null
	last_error = ""
	return true


func bag_full() -> bool:
	return bag.size() >= MAX_BAG


func find_supply(uid: String) -> int:
	return Supply.find_uid(bag, uid)


func consume_supply(uid: String) -> bool:
	var index: int = find_supply(uid)
	if index < 0:
		return _fail("Экземпляр припаса не найден")
	bag.remove_at(index)
	last_error = ""
	return true


func has_supply(supply_id: String) -> bool:
	for entry in bag:
		if String((entry as Dictionary).get("id", "")) == supply_id:
			return true
	return false


func options() -> Array:
	if state != "route":
		return []
	return (ROUTE_OPTIONS.get(stage, []) as Array).duplicate()


func current_map() -> String:
	if path.is_empty() or stage < 0 or stage >= path.size():
		return ""
	return String(path[stage])


func open_battle() -> Dictionary:
	if state != "prepare" or current_map().is_empty() or integrity <= 0:
		_fail("Бой сейчас недоступен")
		return {}
	if offer != null:
		_fail("Сначала выберите припас или пройдите мимо")
		return {}
	var vows: Array = start.get("vows", [])
	var factions: Array = start.get("factions", [])
	battle = {
		"kind": "expedition",
		"run_id": id,
		"ruleset": ruleset,
		"seed": seed,
		"stage": stage,
		"path": path.duplicate(),
		"map": current_map(),
		"map_id": current_map(),
		"wave_limit": Rules.WAVES_PER_BATTLE,
		"final": stage == 4,
		"mirror": bool(start.get("mirror", false)),
		"axis": axis.duplicate(true) if axis is Dictionary else null,
		"vows": vows.duplicate(),
		"factions": factions.duplicate(),
		"tower_ids": _tower_ids.duplicate(),
		"integrity": integrity,
		"started": false,
		"checkpoint": {},
	}
	if not Rules.validate_battle_context(battle):
		battle = null
		_fail("Некорректный контекст боя")
		return {}
	state = "battle"
	last_error = ""
	return (battle as Dictionary).duplicate(true)


func capture_battle(checkpoint: Dictionary, started: bool) -> bool:
	if state != "battle" or not (battle is Dictionary):
		return _fail("Нет открытого боя")
	if not _json_safe(checkpoint):
		return _fail("Checkpoint содержит несериализуемые данные")
	var context: Dictionary = battle
	if bool(context.get("started", false)) and not started:
		return _fail("Нельзя вернуть бой в незапущенное состояние")
	context["checkpoint"] = _canonical_json(checkpoint)
	context["started"] = started
	last_error = ""
	return true


func choose_route(map_id: String) -> bool:
	if state != "route":
		return _fail("Развилка сейчас недоступна")
	if offer != null:
		return _fail("Сначала выберите припас или пройдите мимо")
	if not options().has(map_id):
		return _fail("Эта карта не доступна на текущей развилке")
	path.append(map_id)
	stage += 1
	state = "prepare"
	axis = null
	battle = null
	last_error = ""
	return true


func can_set_axis() -> bool:
	if not bool(start.get("mirror", false)) or state != "battle" or not (battle is Dictionary):
		return false
	var context: Dictionary = battle
	return not bool(context.get("started", false))


func set_axis(ax: float, ay: float, bx: float, by: float) -> bool:
	if not can_set_axis():
		return _fail("Ось можно менять только до первой волны")
	var candidate: Dictionary = {"ax": ax, "ay": ay, "bx": bx, "by": by}
	if not Rules.valid_axis(candidate):
		return _fail("Нужны две разные точки оси в пределах поля")
	axis = candidate.duplicate(true)
	(battle as Dictionary)["axis"] = axis.duplicate(true)
	last_error = ""
	return true


func clear_axis() -> bool:
	if not bool(start.get("mirror", false)):
		return _fail("Зеркало не взято в этот поход")
	if not can_set_axis():
		return _fail("Ось можно менять только до первой волны")
	axis = null
	(battle as Dictionary)["axis"] = null
	last_error = ""
	return true


func finish_battle(won: bool, remaining_integrity: int) -> bool:
	if state != "battle" or not (battle is Dictionary):
		return _fail("Нет завершаемого боя")
	var context: Dictionary = battle
	if context.get("started") != true:
		return _fail("Нельзя завершить бой до запуска первой волны")
	if remaining_integrity < 0 or remaining_integrity > Rules.integrity_cap(context):
		return _fail("Некорректная целостность после боя")

	integrity = remaining_integrity
	battle = null
	axis = null
	if not won or integrity <= 0:
		state = "lost"
		offer = null
		bag.clear() # leftovers burn after a defeat and never carry to a new run
		last_error = ""
		return true

	completed[stage] = true
	var next_offer_index: int = stage + 1
	if stage == 4:
		state = "result"
		offer = null
	else:
		if ROUTE_OPTIONS.has(stage):
			state = "route"
		else:
			var finished_stage: int = stage
			stage += 1
			path.append(String(FIXED_NEXT_MAP[finished_stage]))
			state = "prepare"
		offer = _make_offer(next_offer_index)
	last_error = ""
	return true


func is_complete() -> bool:
	if state != "result" or stage != 4 or path.size() != 5 or current_map() != "root_bend" or integrity <= 0:
		return false
	if completed.size() != 5:
		return false
	for result in completed:
		if result != true:
			return false
	return true


func to_dict() -> Dictionary:
	return {
		"id": id,
		"ruleset": ruleset,
		"seed": seed,
		"start": start.duplicate(true),
		"state": state,
		"stage": stage,
		"path": path.duplicate(true),
		"integrity": integrity,
		"completed": completed.duplicate(true),
		"bag": bag.duplicate(true),
		"offer": (offer as Dictionary).duplicate(true) if offer is Dictionary else null,
		"axis": (axis as Dictionary).duplicate(true) if axis is Dictionary else null,
		"battle": (battle as Dictionary).duplicate(true) if battle is Dictionary else null,
	}


## Decode into locals and commit only after every invariant has passed. A failed
## restore changes no run field (last_error is the sole diagnostic exception).
func restore(
	data: Dictionary,
	sim_factions: Dictionary,
	sim_attackers: Array,
	sim_types: Dictionary
) -> bool:
	var decoded: Dictionary = _decode(data, sim_factions, sim_attackers, sim_types)
	if decoded.has("error"):
		return _fail(String(decoded["error"]))
	id = decoded["id"]
	ruleset = decoded["ruleset"]
	seed = decoded["seed"]
	start = decoded["start"]
	state = decoded["state"]
	stage = decoded["stage"]
	path = decoded["path"]
	integrity = decoded["integrity"]
	completed = decoded["completed"]
	bag = decoded["bag"]
	offer = decoded["offer"]
	axis = decoded["axis"]
	battle = decoded["battle"]
	_tower_ids = decoded["tower_ids"]
	last_error = ""
	return true


static func _decode(
	data: Dictionary,
	sim_factions: Dictionary,
	sim_attackers: Array,
	sim_types: Dictionary
) -> Dictionary:
	var required: Array = [
		"id", "ruleset", "seed", "start", "state", "stage", "path",
		"integrity", "completed", "bag", "offer", "axis", "battle",
	]
	for key in required:
		if not data.has(key):
			return _decode_error("В записи похода нет поля " + key)
	if not (data["id"] is String) or String(data["id"]).is_empty():
		return _decode_error("Некорректный ID похода")
	if not _is_integer(data["ruleset"]) or int(data["ruleset"]) != Rules.RULESET_VERSION:
		return _decode_error("Неизвестная версия правил похода")
	if not _is_integer(data["seed"]):
		return _decode_error("Некорректный seed похода")
	if not (data["start"] is Dictionary):
		return _decode_error("start должен быть объектом")
	var start_data: Dictionary = data["start"]
	if start_data.size() != 3 or not start_data.has("vows") or not start_data.has("factions") or not start_data.has("mirror"):
		return _decode_error("Некорректный набор полей start")
	if not (start_data["vows"] is Array) or not (start_data["factions"] is Array) or not (start_data["mirror"] is bool):
		return _decode_error("Некорректные типы start")
	var checked: Dictionary = _check_selection(start_data["factions"], start_data["vows"], sim_factions, sim_attackers, sim_types)
	if checked.has("error"):
		return checked
	var clean_vows: Array = checked["vows"]
	var clean_factions: Array = checked["factions"]
	var clean_start: Dictionary = {
		"vows": clean_vows.duplicate(),
		"factions": clean_factions.duplicate(),
		"mirror": bool(start_data["mirror"]),
	}

	if not (data["state"] is String) or not STATES.has(data["state"]):
		return _decode_error("Неизвестное состояние похода")
	var decoded_state: String = data["state"]
	if not _is_integer(data["stage"]):
		return _decode_error("Некорректный переход")
	var decoded_stage: int = int(data["stage"])
	if decoded_stage < 0 or decoded_stage >= 5:
		return _decode_error("Переход вне маршрута")
	if not (data["path"] is Array):
		return _decode_error("path должен быть массивом")
	var decoded_path: Array = []
	for map_value in data["path"] as Array:
		if not (map_value is String):
			return _decode_error("Некорректная карта в path")
		decoded_path.append(String(map_value))
	if not _is_integer(data["integrity"]):
		return _decode_error("Некорректная целостность")
	var decoded_integrity: int = int(data["integrity"])
	var cap_context: Dictionary = {"kind": "expedition", "vows": clean_vows}
	if decoded_integrity < 0 or decoded_integrity > Rules.integrity_cap(cap_context):
		return _decode_error("Целостность вне потолка")
	if not (data["completed"] is Array) or (data["completed"] as Array).size() != 5:
		return _decode_error("completed должен содержать пять результатов")
	var decoded_completed: Array = []
	for result in data["completed"] as Array:
		if not (result is bool):
			return _decode_error("completed принимает только bool")
		decoded_completed.append(bool(result))
	if not _valid_progress(decoded_state, decoded_stage, decoded_path, decoded_completed, decoded_integrity):
		return _decode_error("Противоречивое состояние маршрута")

	if not (data["bag"] is Array):
		return _decode_error("bag должен быть массивом")
	if (data["bag"] as Array).size() > MAX_BAG:
		return _decode_error("В сумке больше двух мест")
	var decoded_bag: Array = []
	var bag_uids: Dictionary = {}
	for item_value in data["bag"] as Array:
		if not (item_value is Dictionary):
			return _decode_error("Некорректная запись припаса")
		var item: Dictionary = item_value
		if not (item.get("uid") is String) or String(item["uid"]).is_empty():
			return _decode_error("У припаса нет уникального ID")
		if not (item.get("id") is String) or not Catalog.is_known_supply(String(item["id"])):
			return _decode_error("Неизвестный припас в сумке")
		if not Catalog.supply_allowed(String(item["id"]), clean_vows):
			return _decode_error("Запрещённый веригами припас в сумке")
		var uid: String = String(item["uid"])
		if bag_uids.has(uid):
			return _decode_error("Повтор UID припаса")
		bag_uids[uid] = true
		decoded_bag.append({"uid": uid, "id": String(item["id"])})

	var decoded_offer: Variant = null
	if data["offer"] != null:
		if decoded_state in ["battle", "result", "lost"]:
			return _decode_error("Необработанное предложение в этом состоянии")
		if not (data["offer"] is Dictionary):
			return _decode_error("offer должен быть объектом или null")
		var offer_data: Dictionary = data["offer"]
		if not _is_integer(offer_data.get("index")) or int(offer_data["index"]) < 0:
			return _decode_error("Некорректный номер предложения")
		if not (offer_data.get("ids") is Array):
			return _decode_error("Некорректный список предложения")
		var offered_ids: Array = []
		var seen_offer: Dictionary = {}
		for offered_value in offer_data["ids"] as Array:
			if not (offered_value is String) or not Catalog.is_known_supply(String(offered_value)):
				return _decode_error("Неизвестный припас в предложении")
			var offered_id: String = String(offered_value)
			if seen_offer.has(offered_id) or not Catalog.supply_allowed(offered_id, clean_vows):
				return _decode_error("Некорректный или несовместимый припас в предложении")
			seen_offer[offered_id] = true
			offered_ids.append(offered_id)
		if offered_ids.is_empty() or offered_ids.size() > OFFER_SIZE:
			return _decode_error("Предложение должно содержать от 1 до 3 припасов")
		decoded_offer = {"index": int(offer_data["index"]), "ids": offered_ids}

	var decoded_axis: Variant = null
	if data["axis"] != null:
		if not bool(clean_start["mirror"]) or not Rules.valid_axis(data["axis"]):
			return _decode_error("Некорректная ось Зеркала")
		var axis_data: Dictionary = data["axis"]
		decoded_axis = {
			"ax": float(axis_data["ax"]), "ay": float(axis_data["ay"]),
			"bx": float(axis_data["bx"]), "by": float(axis_data["by"]),
		}

	var decoded_battle: Variant = null
	if decoded_state == "battle":
		if not (data["battle"] is Dictionary):
			return _decode_error("В состоянии battle нужен контекст")
		var context: Dictionary = data["battle"]
		if not Rules.validate_battle_context(context):
			return _decode_error("Некорректный контекст боя")
		if String(context["run_id"]) != String(data["id"]) or int(context["ruleset"]) != int(data["ruleset"]) or int(context["seed"]) != int(data["seed"]):
			return _decode_error("Контекст принадлежит другому походу")
		if int(context["stage"]) != decoded_stage or context["path"] != decoded_path or String(context["map"]) != String(decoded_path[decoded_stage]):
			return _decode_error("Контекст указывает на другой переход")
		if context.has("map_id") and String(context["map_id"]) != String(decoded_path[decoded_stage]):
			return _decode_error("map_id не совпадает с картой")
		if context["vows"] != clean_vows or context["factions"] != clean_factions or context["tower_ids"] != checked["tower_ids"]:
			return _decode_error("Контекст изменил стартовые обязательства")
		if int(context["integrity"]) != decoded_integrity:
			return _decode_error("Контекст изменил целостность до итога боя")
		if bool(context.get("mirror", false)) != bool(clean_start["mirror"]):
			return _decode_error("Контекст изменил снаряжение Зеркала")
		var context_axis: Variant = context.get("axis", null)
		if (context_axis == null) != (decoded_axis == null):
			return _decode_error("Контекст потерял ось Зеркала")
		if context_axis != null:
			if not (context_axis is Dictionary):
				return _decode_error("Некорректная ось в контексте")
			if not is_equal_approx(float(context_axis.get("ax", -1)), float(decoded_axis["ax"])) \
					or not is_equal_approx(float(context_axis.get("ay", -1)), float(decoded_axis["ay"])) \
					or not is_equal_approx(float(context_axis.get("bx", -1)), float(decoded_axis["bx"])) \
					or not is_equal_approx(float(context_axis.get("by", -1)), float(decoded_axis["by"])):
				return _decode_error("Ось контекста не совпадает с сохранённой")
		decoded_battle = _canonical_json(context)
	elif data["battle"] != null:
		return _decode_error("Закрытый бой должен быть null")

	return {
		"id": String(data["id"]),
		"ruleset": int(data["ruleset"]),
		"seed": int(data["seed"]),
		"start": clean_start,
		"state": decoded_state,
		"stage": decoded_stage,
		"path": decoded_path,
		"integrity": decoded_integrity,
		"completed": decoded_completed,
		"bag": decoded_bag,
		"offer": decoded_offer,
		"axis": decoded_axis,
		"battle": decoded_battle,
		"tower_ids": (checked["tower_ids"] as Array).duplicate(),
	}


static func _check_selection(
	factions: Array,
	vows: Array,
	sim_factions: Dictionary,
	sim_attackers: Array,
	sim_types: Dictionary
) -> Dictionary:
	if Catalog.required_vow_ids(Rules.RULESET_VERSION).is_empty():
		return _decode_error("Каталог вериг недоступен: " + Catalog.error())
	var clean_vows: Array = []
	var vow_seen: Dictionary = {}
	for vow_value in vows:
		if not (vow_value is String):
			return _decode_error("ID вериги должен быть строкой")
		var vow_id: String = vow_value
		if vow_seen.has(vow_id):
			return _decode_error("Повтор вериги: " + vow_id)
		if not Catalog.is_known_vow(vow_id):
			return _decode_error("Неизвестная верига: " + vow_id)
		vow_seen[vow_id] = true
		clean_vows.append(vow_id)
	if factions.is_empty() or factions.size() > 3:
		return _decode_error("Нужно выбрать от одной до трёх фракций")
	var clean_factions: Array = []
	var faction_seen: Dictionary = {}
	for faction_value in factions:
		if not (faction_value is String):
			return _decode_error("ID фракции должен быть строкой")
		var faction_id: String = faction_value
		if faction_seen.has(faction_id):
			return _decode_error("Повтор фракции: " + faction_id)
		if not Catalog.is_known_faction(faction_id):
			return _decode_error("Неизвестная фракция: " + faction_id)
		faction_seen[faction_id] = true
		clean_factions.append(faction_id)
	if vow_seen.has("loyalty") and clean_factions.size() != 1:
		return _decode_error("Обет верности требует ровно одну фракцию")

	var context: Dictionary = {"kind": "expedition", "vows": clean_vows}
	var material: int = Rules.start_material(context)
	var tower_ids: Array = []
	var affordable_attacker: bool = false
	for faction_id in clean_factions:
		var russian_key: String = Catalog.sim_faction_key(faction_id)
		if russian_key.is_empty() or not (sim_factions.get(russian_key) is Array):
			return _decode_error("Фракция отсутствует в Sim.FACTIONS: " + faction_id)
		var sim_towers: Array = sim_factions[russian_key]
		var faction_row: Array = Catalog.faction(faction_id)
		if faction_row.is_empty() or not sim_towers.has(String(faction_row[2])):
			return _decode_error("Каталог и Sim расходятся по фракции: " + faction_id)
		for tower_value in sim_towers:
			if not (tower_value is String):
				return _decode_error("Некорректный ID башни в Sim.FACTIONS")
			var tower_id: String = tower_value
			if not (sim_types.get(tower_id) is Dictionary):
				return _decode_error("Башня отсутствует в Sim.TYPES: " + tower_id)
			var spec: Dictionary = sim_types[tower_id]
			if not _is_integer(spec.get("cost")) or int(spec["cost"]) < 0:
				return _decode_error("Некорректная стоимость башни: " + tower_id)
			if not tower_ids.has(tower_id):
				tower_ids.append(tower_id)
			if sim_attackers.has(tower_id) and int(spec["cost"]) <= material:
				affordable_attacker = true
	if not affordable_attacker:
		return _decode_error("Нужна фракция с атакующей башней не дороже %d материи" % material)
	return {
		"vows": clean_vows,
		"factions": clean_factions,
		"tower_ids": tower_ids,
	}


static func _valid_progress(
	decoded_state: String,
	decoded_stage: int,
	decoded_path: Array,
	decoded_completed: Array,
	decoded_integrity: int
) -> bool:
	if decoded_path.size() != decoded_stage + 1:
		return false
	for index in range(decoded_stage + 1):
		if not (MAP_OPTIONS[index] as Array).has(decoded_path[index]):
			return false
	for index in range(5):
		var expected: bool = index < decoded_stage
		if index == decoded_stage:
			expected = decoded_state == "route" or decoded_state == "result"
		elif index > decoded_stage:
			expected = false
		if decoded_completed[index] != expected:
			return false
	match decoded_state:
		"route":
			return ROUTE_OPTIONS.has(decoded_stage) and decoded_integrity > 0
		"result":
			return decoded_stage == 4 and decoded_integrity > 0
		"prepare", "battle":
			return decoded_integrity > 0
		"lost":
			return true
	return false


static func _json_safe(value: Variant) -> bool:
	if value == null or value is String or value is bool or value is int:
		return true
	if value is float:
		return is_finite(float(value))
	if value is Array:
		for item in value as Array:
			if not _json_safe(item):
				return false
		return true
	if value is Dictionary:
		for key in (value as Dictionary).keys():
			if not (key is String) or not _json_safe((value as Dictionary)[key]):
				return false
		return true
	return false


static func _canonical_json(value: Variant) -> Variant:
	# JSON.parse_string represents every number as float. Canonicalize integral
	# values recursively so to_dict() is stable across any number of save/load
	# cycles, including inside an opaque simulation checkpoint.
	if value is float and is_finite(float(value)) and floor(float(value)) == float(value):
		return int(value)
	if value is Array:
		var out_array: Array = []
		for item in value as Array:
			out_array.append(_canonical_json(item))
		return out_array
	if value is Dictionary:
		var out_dictionary: Dictionary = {}
		for key in (value as Dictionary).keys():
			out_dictionary[key] = _canonical_json((value as Dictionary)[key])
		return out_dictionary
	return value


static func _is_integer(value: Variant) -> bool:
	if value is int:
		return true
	return value is float and is_finite(float(value)) and floor(float(value)) == float(value)


func _fail(message: String) -> bool:
	last_error = message
	return false


static func _decode_error(message: String) -> Dictionary:
	return {"error": message}
