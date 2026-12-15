extends RefCounted
# generated module: persistence.gd

# ---------------------------------------------------------------- save/restore
static func checkpoint(_simr) -> Dictionary:
	if _simr.phase == "win" or _simr.phase == "loss":
		return {}
	if _simr.phase == "active" and _simr.waves_in_flight():
		return _simr._baseline.duplicate(true)
	return _simr._snapshot()

static func restore(_simr, data: Dictionary) -> bool:
	return _simr.SaveReader.restore(_simr, data)


static func enable_battle_history(_simr) -> void:
	_simr.Timeline.enable_battle_history(_simr)

static func disable_battle_history(_simr) -> void:
	_simr.Timeline.disable_battle_history(_simr)

static func time_tear_info(_simr) -> Dictionary:
	return _simr.Timeline.time_tear_info(_simr)

static func use_time_tear(_simr) -> bool:
	return _simr.Timeline.use_time_tear(_simr)

static func battle_snapshot(_simr) -> Dictionary:
	return _simr.Timeline.battle_snapshot(_simr)

static func restore_battle_snapshot(_simr, snapshot: Dictionary) -> bool:
	return _simr.Timeline.restore_battle_snapshot(_simr, snapshot)

static func _clone_data(_simr, value: Variant) -> Variant:
	return _simr.Timeline.clone_data(_simr, value)


static func _snapshot(_simr) -> Dictionary:
	var list: Array = []
	for cell in _simr._sorted_cells():
		var t: Dictionary = _simr.towers[cell]
		var rec: Dictionary = {
			"x": cell.x,
			"y": cell.y,
			"id": t["id"],
			"level": t["level"],
			"host_x": (t["host"] as Vector2i).x,
			"host_y": (t["host"] as Vector2i).y,
			"uid": int(t.get("uid", 0)),
		}
		if t.id=="portal" and t.has("anchor"):
			rec.anchor = t.anchor.duplicate()
		# M6 target priority (defaults to nearest-to-root for legacy saves).
		if int(t.get("priority", _simr.TARGET_PRIORITY_NEAREST)) != _simr.TARGET_PRIORITY_NEAREST:
			rec["priority"] = int(t.get("priority", _simr.TARGET_PRIORITY_NEAREST))
		# 1.1: persist the independent rows and the manual auto-opt-out.
		if t.has("track") and not (t["track"] as Dictionary).is_empty():
			rec["track"] = (t["track"] as Dictionary).duplicate()
		if _simr._no_auto.has(cell):
			rec["no_auto"] = true
		# Exact invested-material history (needed for a correct sell refund, esp.
		# when rows were raised through independent steps).
		rec["invest"] = int(_simr._invest.get(cell, int(_simr.TYPES[String(t["id"])]["cost"])))
		list.append(rec)
	var recipes: Array = []
	for leader in _simr._recipe_active:
		var members: Array = []
		for c in _simr._recipe_locks.get(leader, []):
			members.append({"x": (c as Vector2i).x, "y": (c as Vector2i).y})
		recipes.append({"x": (leader as Vector2i).x, "y": (leader as Vector2i).y, "members": members})
	var snapshot = {
		"version": 1,
		"wave": _simr.wave,
		"material": _simr.material,
		"integrity": _simr.integrity,
		"speed": _simr.speed,
		"towers": list,
		"recipes": recipes,
		"map": _simr.map_id,
		"prep_timer": _simr.prep_timer,
		"mode": _simr.mode,
		"best_wave": _simr.best_wave,
	}
	if _simr.adaptive(): snapshot.chaos_memory = _simr.memory.snapshot()
	if _simr.expedition_active():
		var contract = _simr.battle_context.duplicate(true)
		# RunStore owns the outer checkpoint. Never nest the previous snapshot inside
		# every new snapshot when a battle is restored and saved repeatedly.
		contract["checkpoint"] = {}
		snapshot["expedition"] = contract
	return snapshot
