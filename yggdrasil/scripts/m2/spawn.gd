extends RefCounted

static func update_spawns(s, dt: float) -> void:
	if s.active_waves.is_empty():
		return
	for w in s.active_waves:
		var entry: Dictionary = w
		entry["timer"] = float(entry["timer"]) - dt
		var cfg: Dictionary = entry["cfg"]
		var interval: float = maxf(0.05, float(cfg.get("interval", 1.0)))
		var spawned: int = int(entry["spawned"])
		var guard: int = 0
		while spawned < int(entry["total"]) and float(entry["timer"]) <= 0.0 and guard < 256:
			spawn_enemy(s, entry, spawned, cfg)
			spawned += 1
			entry["timer"] = float(entry["timer"]) + interval
			guard += 1
		entry["spawned"] = spawned

static func spawn_enemy(s, entry: Dictionary, index: int, cfg: Dictionary) -> void:
	var plan: Array = entry["plan"]
	var kind: String = "normal"
	var fn2: String = ""
	if index < plan.size():
		var slot = plan[index]
		if slot is Dictionary:
			kind = String(slot.get("kind", "normal"))
			fn2 = String(slot.get("fn2", ""))
		else:
			kind = String(slot)
	var hp: float = float(cfg["hp"])
	var eid: int = s._fresh_id()
	var e: Dictionary = {
		"id": eid,
		"progress": 0.0,
		"hp": hp,
		"max_hp": hp,
		"kind": kind,
		"poison": 0.0,
		"slow": 0.0,
		"wave": int(entry["wave"]),
		"speed_base": float(cfg.get("speed", 1.0)),
		"reward": int(cfg.get("reward", s.Chaos.REWARD_DEFAULT)),
		"pay_key": "%s:%d:%d:%d" % [String(s.battle_context.get("run_id", "battle")), int(entry["wave"]), index, eid],
	}
	if fn2 != "":
		e["fn2"] = fn2
	if s.mode == s.MODE_CAMPAIGN and index == 1 and s.Wardens.NAMES.has(e.wave):
		s.Wardens.mark(e)
	elif s.expedition_active() and index == 1 and bool(s.battle_context.get("final", false)) and int(e.wave) == s.ExpeditionRules.wave_limit(s.battle_context):
		# Reuse the real first warden's behaviour at LOCAL wave eight without adding
		# a global wave-eight boss to the ordinary campaign.
		s.Wardens.mark(e, 10)
	if entry.has("hunt") and index==1:
		s.Wardens.mark(e,entry.hunt.profile)
		e.warden = entry.hunt.name
	elif entry.has("mutations") and entry.mutations.has(index):
		s.Memory.imprint(e,entry.mutations[index])
	apply_fork(s, e, int(entry["wave"]), index)
	s.Chaos.configure(e)
	if index==0 and s.adaptive() and kind=="normal":
		e.vanguard = true
		if s.active_waves.size()>1 and s.Confluence.join(s,e):
			return
	s.enemies.append(e)
	s.encountered.emit(e)

static func apply_fork(s, e: Dictionary, wave_no: int, index: int) -> void:
	if not s.Maps.is_fork(s.map_id):
		return
	var arm: int = s.Maps.branch_for(String(e["kind"]), index + wave_no * 7)
	var route: Array = s.Maps.route_for(s.Maps.resolve(s.map_id), arm)
	if route.is_empty():
		return
	var eid: int = int(e["id"])
	s._routes[eid] = route
	e["arm"] = arm
	e["route_id"] = eid

static func register_child_route(s, parent: Dictionary, child: Dictionary) -> void:
	if parent.has("route_id"):
		s._routes[child.id] = s.route_of(parent)
		child.route_id = child.id
	var parent_key: String = String(parent.get("pay_key", "enemy:%d" % int(parent.get("id", -1))))
	child["pay_key"] = "%s>child:%d" % [parent_key, int(child.id)]
