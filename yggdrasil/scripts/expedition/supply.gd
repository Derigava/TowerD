extends RefCounted
class_name ExpeditionSupply
## Pure supply helpers shared by model/tests. Simulation effects live in Sim;
## this module never decides awards or mutates a running battle.

const Catalog = preload("res://scripts/expedition/catalog.gd")

static func compatible_ids(vows: Array) -> Array:
	var out: Array = []
	for supply_id in Catalog.supply_ids():
		if Catalog.supply_allowed(String(supply_id), vows):
			out.append(String(supply_id))
	return out

static func make_offer(run_seed: int, offer_index: int, vows: Array, size: int = 3) -> Array:
	var pool: Array = compatible_ids(vows)
	pool.sort_custom(func(a: String, b: String) -> bool:
		var ha: int = absi(("%d:%d:%s" % [run_seed, offer_index, a]).hash())
		var hb: int = absi(("%d:%d:%s" % [run_seed, offer_index, b]).hash())
		if ha == hb:
			return a < b
		return ha < hb)
	return pool.slice(0, mini(size, pool.size()))

static func instance_uid(run_id: String, item_id: String, offer_index: int) -> String:
	return "%s-%d-%s" % [run_id, offer_index, item_id]

static func find_uid(bag: Array, uid: String) -> int:
	for i in range(bag.size()):
		if String((bag[i] as Dictionary).get("uid", "")) == uid:
			return i
	return -1
