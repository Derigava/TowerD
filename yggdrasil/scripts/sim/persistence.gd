extends RefCounted

# ---------------------------------------------------------------- save/restore
static func checkpoint(sim) -> Dictionary:
	if sim.phase == "win" or sim.phase == "loss":
		return {}
	if sim.phase == "active" and sim.waves_in_flight():
		return sim._baseline.duplicate(true)
	return _snapshot(sim)

static func _snapshot(sim) -> Dictionary:
	var list: Array = []
	for cell in sim._sorted_cells():
		var t: Dictionary = sim.towers[cell]
		var rec: Dictionary = {
			"x": cell.x,
			"y": cell.y,
			"id": t["id"],
			"level": t["level"],
			"host_x": (t["host"] as Vector2i).x,
			"host_y": (t["host"] as Vector2i).y,
			"uid": int(t.get("uid", 0)),
		}
		if t.get("bound",false): rec.bound = true
		if t.id=="portal" and t.has("anchor"):
			rec.anchor = t.anchor.duplicate()
		# M6 target priority (defaults to nearest-to-root for legacy saves).
		if int(t.get("priority", sim.TARGET_PRIORITY_NEAREST)) != sim.TARGET_PRIORITY_NEAREST:
			rec["priority"] = int(t.get("priority", sim.TARGET_PRIORITY_NEAREST))
		# 1.1: persist the independent rows and the manual auto-opt-out.
		if t.has("track") and not (t["track"] as Dictionary).is_empty():
			rec["track"] = (t["track"] as Dictionary).duplicate()
		if sim._no_auto.has(cell):
			rec["no_auto"] = true
		# Exact invested-material history (needed for a correct sell refund, esp.
		# when rows were raised through independent steps).
		rec["invest"] = int(sim._invest.get(cell, int(sim.TYPES[String(t["id"])]["cost"])))
		list.append(rec)
	var recipes: Array = []
	for leader in sim._recipe_active:
		var members: Array = []
		for c in sim._recipe_locks.get(leader, []):
			members.append({"x": (c as Vector2i).x, "y": (c as Vector2i).y})
		recipes.append({"x": (leader as Vector2i).x, "y": (leader as Vector2i).y, "members": members})
	var snapshot = {
		"version": 1,
		"wave": sim.wave,
		"wave_seed": sim.wave_seed,
		"material": sim.material,
		"integrity": sim.integrity,
		"leaks": sim.leaks,
		"last_breach": sim.last_breach,
		"speed": sim.speed,
		"towers": list,
		"recipes": recipes,
		"map": sim.map_id,
		"prep_timer": sim.prep_timer,
		"mode": sim.mode,
		"best_wave": sim.best_wave,
	}
	if sim.shaman_due or sim.truce:
		snapshot.chains = [sim.shaman_due,sim.truce]
	if not sim.expedition_active(): snapshot.reactions=sim.memory.reactions.snapshot(sim)
	if not sim.expedition_active(): snapshot.chaos_memory = sim.memory.snapshot()
	if sim.expedition_active():
		var contract = sim.battle_context.duplicate(true)
		# RunStore owns the outer checkpoint. Never nest the previous snapshot inside
		# every new snapshot when a battle is restored and saved repeatedly.
		contract["checkpoint"] = {}
		snapshot["expedition"] = contract
	return snapshot
