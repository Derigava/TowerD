extends "res://scripts/expedition/run_base.gd"
class_name ExpeditionRun

# --- modular modules ---
const RunDecode := preload("res://scripts/expedition/run_decode.gd")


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

func _fail(message: String) -> bool:
	last_error = message
	return false

# --- delegation wrappers ---
static func _decode(
	data: Dictionary,
	sim_factions: Dictionary,
	sim_attackers: Array,
	sim_types: Dictionary
) -> Dictionary:
	return RunDecode._decode(data, sim_factions, sim_attackers, sim_types)
static func _check_selection(
	factions: Array,
	vows: Array,
	sim_factions: Dictionary,
	sim_attackers: Array,
	sim_types: Dictionary
) -> Dictionary:
	return RunDecode._check_selection(factions, vows, sim_factions, sim_attackers, sim_types)
static func _valid_progress(
	decoded_state: String,
	decoded_stage: int,
	decoded_path: Array,
	decoded_completed: Array,
	decoded_integrity: int
) -> bool:
	return RunDecode._valid_progress(decoded_state, decoded_stage, decoded_path, decoded_completed, decoded_integrity)
static func _json_safe(value: Variant) -> bool: return RunDecode._json_safe(value)
static func _canonical_json(value: Variant) -> Variant: return RunDecode._canonical_json(value)
static func _is_integer(value: Variant) -> bool: return RunDecode._is_integer(value)
static func _decode_error(message: String) -> Dictionary: return RunDecode._decode_error(message)
