extends RefCounted
class_name ExpeditionRules
## Pure rules facade. An empty context is the unchanged campaign/endless ruleset;
## only kind="expedition" activates vows and the five-by-eight battle contract.

const Catalog = preload("res://scripts/expedition/catalog.gd")

const RULESET_VERSION: int = 1
const WAVES_PER_BATTLE: int = 8
const BASE_MATERIAL: int = 100
const BASE_INTEGRITY: int = 20
const NORMAL_WAVE_LIMIT: int = 1000000
const SCARCITY_NUMERATOR: int = 70
const SCARCITY_DENOMINATOR: int = 100


static func is_expedition(context: Dictionary) -> bool:
	return context.get("kind") is String and context.get("kind") == "expedition"


static func has_vow(context: Dictionary, id: String) -> bool:
	if not is_expedition(context):
		return false
	var selected: Variant = context.get("vows", [])
	return selected is Array and (selected as Array).has(id)


static func wave_limit(context: Dictionary) -> int:
	return WAVES_PER_BATTLE if is_expedition(context) else NORMAL_WAVE_LIMIT


static func stage_load(context: Dictionary) -> float:
	const LOAD := [1.0,1.04,1.09,1.15,1.22]
	return LOAD[clampi(int(context.get("stage",0)),0,LOAD.size()-1)]


static func start_material(context: Dictionary) -> int:
	if has_vow(context, "scarcity"):
		return int(floor(float(BASE_MATERIAL * SCARCITY_NUMERATOR) / float(SCARCITY_DENOMINATOR)))
	return BASE_MATERIAL


static func integrity_cap(context: Dictionary) -> int:
	return 1 if has_vow(context, "fragility") else BASE_INTEGRITY


static func allows_tower(context: Dictionary, id: String) -> bool:
	if not is_expedition(context):
		return true
	var tower_ids: Variant = context.get("tower_ids", [])
	return tower_ids is Array and (tower_ids as Array).has(id)


static func allows_sell(context: Dictionary) -> bool:
	return not has_vow(context, "irrevocable")


static func allows_attach(context: Dictionary) -> bool:
	return not has_vow(context, "isolation")


static func allows_combos(context: Dictionary) -> bool:
	return not has_vow(context, "silence")


static func allows_upgrade(context: Dictionary, stat: String) -> bool:
	return stat != "range" or not has_vow(context, "oblivion")


static func forced_auto_waves(context: Dictionary) -> bool:
	return has_vow(context, "haste")


static func validate_battle_context(context: Dictionary) -> bool:
	if context.is_empty():
		return true
	if not is_expedition(context):
		var ordinary_kind: Variant = context.get("kind")
		return ordinary_kind is String and (ordinary_kind == "campaign" or ordinary_kind == "endless")
	if not (context.get("run_id") is String) or String(context["run_id"]).is_empty():
		return false
	if not _is_integer(context.get("ruleset")) or int(context["ruleset"]) != RULESET_VERSION:
		return false
	if not _is_integer(context.get("seed")):
		return false
	if not _is_integer(context.get("stage")):
		return false
	var stage: int = int(context["stage"])
	if stage < 0 or stage >= 5:
		return false
	if not _is_integer(context.get("wave_limit")) or int(context["wave_limit"]) != WAVES_PER_BATTLE:
		return false
	if not (context.get("final") is bool) or bool(context["final"]) != (stage == 4):
		return false
	if not (context.get("started") is bool):
		return false
	if not _valid_id_array(context.get("vows"), Catalog.EXPECTED_VOW_IDS, true):
		return false
	if not _valid_id_array(context.get("factions"), Catalog.EXPECTED_FACTION_IDS, false):
		return false
	var factions: Array = context["factions"]
	if factions.is_empty() or factions.size() > 3:
		return false
	if (context["vows"] as Array).has("loyalty") and factions.size() != 1:
		return false
	if not _valid_string_array(context.get("tower_ids"), false):
		return false
	if (context["tower_ids"] as Array).is_empty():
		return false
	if not (context.get("path") is Array):
		return false
	var route: Array = context["path"]
	if route.size() != stage + 1:
		return false
	for map_value in route:
		if not (map_value is String) or String(map_value).is_empty():
			return false
	if not (context.get("map") is String) or String(context["map"]) != String(route[stage]):
		return false
	if context.has("map_id") and context.get("map_id") != context.get("map"):
		return false
	if not _is_integer(context.get("integrity")):
		return false
	var remaining: int = int(context["integrity"])
	if remaining <= 0 or remaining > integrity_cap(context):
		return false
	if not (context.get("checkpoint") is Dictionary):
		return false
	var mirror_value: Variant = context.get("mirror", false)
	if not (mirror_value is bool):
		return false
	if context.has("axis") and context["axis"] != null:
		if not bool(mirror_value) or not valid_axis(context["axis"]):
			return false
	if bool(mirror_value):
		# The axis is optional before/at the start, but if present must be valid.
		if context.has("axis") and context["axis"] != null and not valid_axis(context["axis"]):
			return false
	elif context.has("axis") and context["axis"] != null:
		return false
	return _json_safe(context["checkpoint"])


static func valid_axis(value: Variant) -> bool:
	if not (value is Dictionary):
		return false
	var axis: Dictionary = value
	for key in ["ax", "ay", "bx", "by"]:
		if not axis.has(key) or not (axis[key] is int or axis[key] is float):
			return false
		if not is_finite(float(axis[key])):
			return false
	var ax: float = float(axis["ax"])
	var ay: float = float(axis["ay"])
	var bx: float = float(axis["bx"])
	var by: float = float(axis["by"])
	if ax < 0.0 or ay < 0.0 or bx < 0.0 or by < 0.0 or ax > 15.0 or ay > 7.0 or bx > 15.0 or by > 7.0:
		return false
	return Vector2(ax, ay).distance_squared_to(Vector2(bx, by)) > 0.000001


static func _valid_id_array(value: Variant, known_ids: Array, allow_empty: bool) -> bool:
	if not _valid_string_array(value, allow_empty):
		return false
	for id_value in value as Array:
		if not known_ids.has(id_value):
			return false
	return true


static func _valid_string_array(value: Variant, allow_empty: bool) -> bool:
	if not (value is Array):
		return false
	var values: Array = value
	if not allow_empty and values.is_empty():
		return false
	var seen: Dictionary = {}
	for item in values:
		if not (item is String) or String(item).is_empty() or seen.has(item):
			return false
		seen[item] = true
	return true


static func _is_integer(value: Variant) -> bool:
	if value is int:
		return true
	return value is float and is_finite(float(value)) and floor(float(value)) == float(value)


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
