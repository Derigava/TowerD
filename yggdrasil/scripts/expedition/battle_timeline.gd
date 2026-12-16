extends RefCounted

static func enable_battle_history(s) -> void:
	if s.history == null:
		s.history = s.ExpeditionHistory.new()

static func disable_battle_history(s) -> void:
	if s.history != null:
		s.history.clear()
		s.history = null

static func time_tear_info(s) -> Dictionary:
	if s.history == null or s.phase != "active":
		return {"available": false, "seconds": 0.0, "available_seconds": 0.0}
	var plan: Dictionary = s.history.plan()
	if plan.is_empty():
		return {"available": false, "seconds": 0.0, "available_seconds": s.history.available_seconds()}
	return {
		"available": true,
		"seconds": float(plan.get("seconds", 0.0)),
		"available_seconds": float(plan.get("available", 0.0)),
	}

static func use_time_tear(s) -> bool:
	s.last_error = ""
	if s.history == null:
		s.last_error = "История боя ещё не накоплена"
		return false
	if s.phase != "active":
		s.last_error = "Слеза доступна только в активном бою"
		return false
	if not s.history.rewind(s):
		s.last_error = "Недостаточно истории для отката"
		return false
	s.last_error = ""
	return true

static func battle_snapshot(s) -> Dictionary:
	if s.phase != "active":
		return {}
	var runtime: Dictionary = {}
	for cell in s._sorted_cells():
		var t: Dictionary = s.towers[cell]
		var rt: Dictionary = {}
		for key in s.TOWER_RUNTIME_KEYS:
			if t.has(key):
				rt[key] = s._clone_data(t[key])
		rt["cd"] = float(s._cd.get(cell, 0.0))
		if s._ramp.has(cell):
			rt["ramp"] = s._clone_data(s._ramp[cell])
		runtime[str(int(t.get("uid", 0)))] = rt
	var routes: Dictionary = {}
	for rid in s._routes:
		routes[int(rid)] = (s._routes[rid] as Array).duplicate()
	return {
		"version": 1,
		"wave": s.wave,
		"material": s.material,
		"integrity": s.integrity,
		"speed": s.speed,
		"phase": s.phase,
		"prep_timer": s.prep_timer,
		"prep_running": s.prep_running,
		"auto_waves": s.auto_waves,
		"last_started": s._last_started,
		"start_rev": s._start_rev,
		"next_id": s._next_id,
		"enemies": s._clone_data(s.enemies),
		"active_waves": s._clone_data(s.active_waves),
		"queue": s._clone_data(s._queue),
		"wave_cfg": s._clone_data(s._wave_cfg),
		"spawn_plan": s._clone_data(s._spawn_plan),
		"spawned": s._spawned,
		"spawn_total": s._spawn_total,
		"spawn_timer": s._spawn_timer,
		"routes": routes,
		"tower_runtime": runtime,
		"fx_zones": s._clone_data(s._fx.zones),
		"fx_mines": s._clone_data(s._fx.mines),
		"fx_clock": s._fx._clock,
		"fx_hit_stamp": s._clone_data(s._fx._hit_stamp),
		"second_trees": s._clone_data(s._second_trees),
		"second_tree_seq": s._second_tree_seq,
	}

static func restore_battle_snapshot(s, snapshot: Dictionary) -> bool:
	if snapshot.is_empty() or int(snapshot.get("version", 0)) != 1:
		s.last_error = "Повреждённый снимок боя"
		return false
	if String(snapshot.get("phase", "")) != "active":
		s.last_error = "Снимок не является активным боем"
		return false
	s.wave = int(snapshot.get("wave", s.wave))
	# Current material stays exactly as it is: sold towers/items are not returned
	# and kills done after the snapshot cannot duplicate currency on rewind.
	s.integrity = clampi(int(snapshot.get("integrity", s.integrity)), 0, s.integrity_cap())
	s.speed = int(snapshot.get("speed", 1))
	s.phase = String(snapshot.get("phase", "active"))
	s.prep_timer = float(snapshot.get("prep_timer", 0.0))
	s.prep_running = bool(snapshot.get("prep_running", false))
	s.auto_waves = bool(snapshot.get("auto_waves", false))
	s._last_started = int(snapshot.get("last_started", -1))
	s._start_rev = int(snapshot.get("start_rev", -1))
	s._next_id = maxi(1, int(snapshot.get("next_id", 1)))
	s.enemies = s._clone_data(snapshot.get("enemies", []))
	# The time tear keeps money. Restoring a spent allowance would mint it again.
	var balances := {}
	for w in s.active_waves: balances[w.wave]=w.get("extra",0)
	s.active_waves = s._clone_data(snapshot.get("active_waves", []))
	for w in s.active_waves:
		w.extra=maxi(w.get("extra",0),balances.get(w.wave,0))
	s._queue = s._clone_data(snapshot.get("queue", []))
	s._wave_cfg = s._clone_data(snapshot.get("wave_cfg", {}))
	s._spawn_plan = s._clone_data(snapshot.get("spawn_plan", []))
	s._spawned = int(snapshot.get("spawned", 0))
	s._spawn_total = int(snapshot.get("spawn_total", 0))
	s._spawn_timer = float(snapshot.get("spawn_timer", 0.0))
	s._routes = {}
	var saved_routes: Variant = snapshot.get("routes", {})
	if saved_routes is Dictionary:
		for rid in (saved_routes as Dictionary).keys():
			s._routes[int(rid)] = s._clone_data((saved_routes as Dictionary)[rid])
	# Buildings, material, items and links remain current. Only battle timers
	# for towers that still exist are restored by stable tower UID.
	var saved_runtime: Dictionary = snapshot.get("tower_runtime", {})
	s._cd = {}
	s._ramp = {}
	for cell in s._sorted_cells():
		var t: Dictionary = s.towers[cell]
		var key: String = str(int(t.get("uid", 0)))
		if saved_runtime.has(key):
			var rt: Dictionary = saved_runtime[key]
			for field in s.TOWER_RUNTIME_KEYS:
				if rt.has(field):
					t[field] = s._clone_data(rt[field])
				else:
					t.erase(field)
			s._cd[cell] = float(rt.get("cd", 0.0))
			if rt.has("ramp") and rt["ramp"] != null:
				s._ramp[cell] = s._clone_data(rt["ramp"])
		else:
			for field in s.TOWER_RUNTIME_KEYS:
				t.erase(field)
			# A tower built after the snapshot gets a normal delay, never a free shot.
			s._cd[cell] = s._tower_interval(cell)
	s._fx.zones = s._clone_data(snapshot.get("fx_zones", []))
	s._fx.mines = s._clone_data(snapshot.get("fx_mines", []))
	s._fx._clock = float(snapshot.get("fx_clock", 0.0))
	s._fx._hit_stamp = s._clone_data(snapshot.get("fx_hit_stamp", {}))
	s._second_trees = s._clone_data(snapshot.get("second_trees", []))
	s._second_tree_seq = int(snapshot.get("second_tree_seq", 0))
	s._ep_cache.clear()
	s._preview_cache.clear()
	s._portal_rev = -1
	s.lasers.clear()
	s.volley.clear()
	s.shots.clear()
	s.revision += 1
	s._baseline = s._snapshot()
	s._baseline["wave"] = s.wave
	s.last_error = ""
	return true

static func clone_data(s, value: Variant) -> Variant:
	if value is Dictionary:
		var out: Dictionary = {}
		for key in (value as Dictionary).keys():
			out[key] = s._clone_data((value as Dictionary)[key])
		return out
	if value is Array:
		var list: Array = []
		for item in value as Array:
			list.append(s._clone_data(item))
		return list
	return value
