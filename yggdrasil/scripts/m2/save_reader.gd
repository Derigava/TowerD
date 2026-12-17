extends RefCounted

static func restore(s, data: Dictionary) -> bool:
	s.last_error = ""
	if typeof(data) != TYPE_DICTIONARY:
		s.last_error = "Некорректные данные сохранения"
		return false
	# Only format version 1 exists. An explicit unknown version is refused; a
	# missing version is treated as legacy v1 (M1 saves predate the field).
	if data.has("version"):
		if not s._is_num(data["version"]) or int(data["version"]) != 1:
			s.last_error = "Неподдерживаемая версия сохранения"
			return false
	for key in ["wave", "material", "integrity", "towers"]:
		if not data.has(key):
			s.last_error = "Повреждённое сохранение"
			return false
	# Strict scalar typing: a malformed scalar/vector/bool in a required numeric
	# field is rejected BEFORE any state mutation, so a damaged save can never
	# leave the sim half-restored (see M5 acceptance).
	if not s._is_num(data["wave"]) or not s._is_num(data["material"]) or not s._is_num(data["integrity"]):
		s.last_error = "Повреждённое сохранение"
		return false
	if data.has("speed") and not s._is_num(data["speed"]):
		s.last_error = "Повреждённое сохранение"
		return false
	var saved_battle: Dictionary = {}
	if data.has("expedition"):
		if not (data["expedition"] is Dictionary) or not s.ExpeditionRules.validate_battle_context(data["expedition"]):
			s.last_error = "Некорректный контекст экспедиции"
			return false
		saved_battle = (data["expedition"] as Dictionary).duplicate(true)
	var new_wave: int = int(data["wave"])
	if new_wave < 1 or new_wave > s.WAVE_HARD_LIMIT:
		s.last_error = "Повреждённое сохранение"
		return false
	if not saved_battle.is_empty() and new_wave > s.ExpeditionRules.wave_limit(saved_battle):
		s.last_error = "Волна выходит за пределы экспедиционного поля"
		return false
	# M6 game mode: a legacy save (pre-modes) has no field and stays endless.
	# The mode decides the wave ceiling, so a campaign save pointing past the last
	# campaign wave is refused HERE, before any state mutation: accepting it would
	# leave the run in a dead end (nothing to start, no wave to win with).
	var saved_mode: String = String(data.get("mode", s.MODE_ENDLESS))
	if saved_mode != s.MODE_ENDLESS and saved_mode != s.MODE_CAMPAIGN:
		saved_mode = s.MODE_ENDLESS
	if not saved_battle.is_empty() and saved_mode != s.MODE_ENDLESS:
		s.last_error = "Экспедиция не является обычной кампанией"
		return false
	if saved_mode == s.MODE_CAMPAIGN and new_wave > s.CAMPAIGN_WAVES:
		s.last_error = "Повреждённое сохранение"
		return false
	if not (data["towers"] is Array):
		s.last_error = "Повреждённое сохранение"
		return false
	# M6: the map the run is played on. A save from before maps existed has no
	# such field and belongs to the default (legacy) route; an unknown id is a
	# damaged save, not a silent switch to another map.
	var saved_map: String = s.Maps.DEFAULT_ID
	if data.has("map"):
		if not (data["map"] is String) or not s.Maps.has(String(data["map"])):
			s.last_error = "Повреждённое сохранение"
			return false
		saved_map = String(data["map"])
	if not saved_battle.is_empty() and String(saved_battle.get("map", "")) != saved_map:
		s.last_error = "Карта не совпадает с маршрутом экспедиции"
		return false
	var saved_prep: float = s.PREP_TIME * float(s.Maps.tuning(saved_map).get("timer", 1.0))
	if data.has("prep_timer"):
		if not (data.has("prep_timer")) or not s._is_num(data["prep_timer"]):
			s.last_error = "Повреждённое сохранение"
			return false
		saved_prep = clampf(float(data["prep_timer"]), 0.0, s.PREP_TIME * 4.0)

	var saved_layout = s.Maps.resolve(saved_map)
	var saved_road = s._road_geometry(s.Maps.route_for(saved_layout,0),saved_layout)
	var tmp: Dictionary = {}
	var expedition_type_counts: Dictionary = {}
	var used_uids: Dictionary = {}
	var next_uid_guess: int = 1
	var max_uid: int = 0
	for rec in data["towers"]:
		if not (rec is Dictionary) or not rec.has("x") or not rec.has("y") or not rec.has("id"):
			s.last_error = "Повреждённое сохранение"
			return false
		if not s._is_num(rec["x"]) or not s._is_num(rec["y"]) or not (rec["id"] is String):
			s.last_error = "Повреждённое сохранение"
			return false
		if rec.has("level") and not s._is_num(rec["level"]):
			s.last_error = "Повреждённое сохранение"
			return false
		if (rec.has("host_x") and not s._is_num(rec["host_x"])) or (rec.has("host_y") and not s._is_num(rec["host_y"])):
			s.last_error = "Повреждённое сохранение"
			return false
		var cell := Vector2i(int(rec["x"]), int(rec["y"]))
		var id := String(rec["id"])
		if not s.TYPES.has(id) or not s.Placement.clear_at(cell,Vector2i(s.WIDTH,s.HEIGHT),saved_road,tmp):
			s.last_error = "Повреждённое сохранение"
			return false
		if not saved_battle.is_empty():
			if not s.ExpeditionRules.allows_tower(saved_battle, id):
				s.last_error = "Сохранена башня вне выбранных фракций"
				return false
			expedition_type_counts[id] = int(expedition_type_counts.get(id, 0)) + 1
			if s.ExpeditionRules.has_vow(saved_battle, "solitude") and int(expedition_type_counts[id]) > 1:
				s.last_error = "Одиночество: дубликат башни в сохранении"
				return false
		var level: int = int(rec.get("level", 1))
		if level < 1 or level > s.MAX_LEVEL:
			s.last_error = "Повреждённое сохранение"
			return false
		var host = s.SENTINEL
		if rec.has("host_x") and rec.has("host_y"):
			var hx: int = int(rec["host_x"])
			var hy: int = int(rec["host_y"])
			if hx >= 0 and hy >= 0:
				host = Vector2i(hx, hy)
		# 1.1 track migration: an old 1.0.x save stores only `level`. Distribute the
		# legacy level across the applicable rows so no improvement/investment is
		# lost; a 1.1 save carries the exact rows verbatim.
		var track: Dictionary = {}
		var stored: Dictionary = rec["track"] if rec.get("track") is Dictionary else {}
		# A PARTIAL track dict must not count as a full 1.1 save: fill every missing
		# applicable row from the legacy level so no improvement is silently lost.
		var had_track: bool = not s._track_ids(id).is_empty()
		for stat in s._track_ids(id):
			if stored.has(stat) and s._is_num(stored[stat]):
				track[stat] = clampi(int(stored[stat]), s.TRACK_START, s.MAX_TRACK_LEVEL)
			else:
				track[stat] = clampi(level, s.TRACK_START, s.MAX_TRACK_LEVEL)
				had_track = false
		if not saved_battle.is_empty() and s._track_ids(id).has("range") and not s.ExpeditionRules.allows_upgrade(saved_battle, "range") and int(track.get("range", 1)) > s.TRACK_START:
			s.last_error = "Забвение: в сохранении улучшена дальность"
			return false
		# Exact invested history is persisted for 1.1 saves; a legacy 1.0.x save has
		# no such field, so reconstruct the legacy group-upgrade cost curve.
		var invest: int = -1
		if rec.has("invest") and s._is_num(rec["invest"]) and int(rec["invest"]) >= 0:
			invest = int(rec["invest"])
		elif not had_track:
			var base0: int = int(s.TYPES[id]["cost"])
			invest = base0
			for lv in range(2, level + 1):
				invest += int(round(float(base0) * float(s.UPGRADE_COST[lv])))
		var tower_uid: int = 0
		if rec.has("uid"):
			if not s._is_num(rec["uid"]) or int(rec["uid"]) <= 0:
				s.last_error = "Повреждённое сохранение"
				return false
			tower_uid = int(rec["uid"])
			if used_uids.has(tower_uid):
				s.last_error = "Повреждённое сохранение"
				return false
		else:
			while used_uids.has(next_uid_guess) or next_uid_guess == tower_uid:
				next_uid_guess += 1
			tower_uid = next_uid_guess
			next_uid_guess += 1
		used_uids[tower_uid] = true
		max_uid = maxi(max_uid, tower_uid)
		tmp[cell] = {"id": id, "level": level, "host": host, "mods": [], "track": track, "invest": invest,
			"priority": clampi(int(rec.get("priority", s.TARGET_PRIORITY_NEAREST)), 0, 3), "uid": tower_uid}
		if rec.get("bound",false): tmp[cell].bound = true
		if id=="portal" and rec.has("anchor"):
			var pin = rec.anchor
			if not pin is Dictionary or not s._is_num(pin.get("arm")) or not s._is_num(pin.get("center")):
				s.last_error = "Повреждённое сохранение"
				return false
			tmp[cell].anchor = {"arm":int(pin.arm),"center":int(pin.center)}
	# Preserve manual auto-opt-outs (a saved flag; old saves simply have none).
	var no_auto_cells: Array = []
	for rec in data["towers"]:
		if (rec is Dictionary) and bool(rec.get("no_auto", false)) and rec.has("x") and rec.has("y"):
			no_auto_cells.append(Vector2i(int(rec["x"]), int(rec["y"])))
	for cell in tmp:
		var host: Vector2i = tmp[cell]["host"]
		if host == s.SENTINEL:
			continue
		if not saved_battle.is_empty() and not s.ExpeditionRules.allows_attach(saved_battle):
			s.last_error = "Разобщение: сохранена запрещённая связь"
			return false
		if not tmp.has(host):
			s.last_error = "Повреждённое сохранение"
			return false
		if not s.MODIFIERS.has(tmp[cell]["id"]) or not s.ATTACKERS.has(tmp[host]["id"]):
			s.last_error = "Повреждённое сохранение"
			return false
		if not s._adjacent(cell, host):
			var saved_axis: Variant = saved_battle.get("axis", null)
			var linked_by_mirror: bool = false
			if bool(saved_battle.get("mirror", false)) and saved_axis is Dictionary:
				var ax: Dictionary = saved_axis
				var a := Vector2(float(ax.get("ax", 0.0)), float(ax.get("ay", 0.0)))
				var b := Vector2(float(ax.get("bx", 0.0)), float(ax.get("by", 0.0)))
				var u: Vector2 = (b - a).normalized() if (b - a).length_squared() > 0.000001 else Vector2.ZERO
				if u != Vector2.ZERO:
					for pair in [[cell, host], [host, cell]]:
						var src: Vector2i = pair[0]
						var dst_cell: Vector2i = pair[1]
						var p: Vector2 = s.Placement.point(src)
						var reflected: Vector2 = a + 2.0 * u * (p - a).dot(u) - (p - a)
						var proj: Vector2i = s.Placement.key(reflected)
						if proj != src and s.Placement.near(proj, dst_cell) and s.Placement.clear_at(proj, Vector2i(s.WIDTH, s.HEIGHT), saved_road, tmp):
							linked_by_mirror = true
							break
			if not linked_by_mirror:
				s.last_error = "Повреждённое сохранение"
				return false
		(tmp[host]["mods"] as Array).append(cell)
	# Validate portal placement on restore (T14 / GDD §7.1): every stored portal
	# must still form a legal, non-overlapping candidate on the route of the
	# SAVED map — the route _reset_to() below installs — not on `path` of the sim
	# being restored into, which may still be the default map (origin) where the
	# same portal is illegal. Validating early keeps the commit atomic: a refused
	# save must not mutate this sim at all.
	var saved_routes = s._portal_routes(s.Maps.route_for(saved_layout,0),saved_layout)
	var occ: Array = []
	for cell in s._sorted_keys(tmp):
		if String(tmp[cell]["id"]) != "portal":
			continue
		var c = s.Board.portal_plan(saved_routes,cell,occ,saved_layout.get("portal_distance",s.PORTAL_DISTANCE),
			tmp[cell].get("anchor",{}),not tmp[cell].has("anchor"))
		if c.has("error"):
			s.last_error = "Повреждённое сохранение"
			return false
		tmp[cell].anchor = c.pin
		occ.append_array(c.gates)
	# Optional M2 recipe leaders (old M1 saves omit the field -> no recipes).
	# Recipes are advisory extras: a malformed entry is skipped, never allowed to
	# raise a runtime error or abort a save that is otherwise valid.
	var recipes: Array = []
	if data.get("recipes") is Array:
		recipes = data["recipes"]

	# All validated: commit atomically.
	var rev: int = s.revision
	s._reset_to(saved_map)
	s.battle_context = saved_battle.duplicate(true)
	s.mirror_enabled = bool(saved_battle.get("mirror", false))
	s._apply_axis_dict(saved_battle.get("axis"))
	s._next_tower_uid = max_uid + 1
	s.wave = new_wave
	s.wave_seed = int(data.wave_seed) & 0xffffffff if s._is_num(data.get("wave_seed")) else 0
	var expedition_started := not saved_battle.is_empty() and bool(saved_battle.get("started", false))
	s.phase = "active" if expedition_started else "prep"
	s.prep_running = saved_battle.is_empty() or expedition_started
	s.prep_timer = saved_prep
	s.auto_waves = expedition_started and s.ExpeditionRules.forced_auto_waves(saved_battle)
	if s._is_num(data.get("leaks")):
		s.leaks = maxi(0,int(data.leaks))
	if data.get("last_breach") is String:
		s.last_breach = data.last_breach
	s.material = max(0, int(data["material"]))
	s.integrity = clampi(int(data["integrity"]), 0, s.ExpeditionRules.integrity_cap(saved_battle))
	var spd: int = int(data.get("speed", 1))
	s.speed = spd if (spd == 1 or spd == 2) else 1
	# M6 game mode: validated at the top (a legacy save without the field is endless).
	s.mode = saved_mode
	var chains = data.get("chains",[0,0])
	if chains is Array and chains.size()==2 and s._is_num(chains[0]) and s._is_num(chains[1]):
		s.shaman_due = maxi(0,int(chains[0]))
		s.truce = maxi(0,int(chains[1]))
	if not s.expedition_active(): s.memory.restore(s,data.get("chaos_memory",{}))
	var stored_best: Variant = data.get("best_wave", 0)
	if s._is_num(stored_best):
		s.best_wave = clampi(int(stored_best), 0, s.WAVE_HARD_LIMIT)
	s.towers = tmp
	for c in tmp:
		if tmp[c].has("bound"): s.memory.reactions.seals.append(c)
	if not s.expedition_active(): s.memory.reactions.restore(s,data.get("reactions",{}))
	s._invest = {}
	for cell in s.towers:
		var rec: Dictionary = s.towers[cell]
		var stored: int = int(rec.get("invest", -1))
		if stored >= 0:
			s._invest[cell] = stored
		else:
			s._invest[cell] = s._invest_for(rec)
		rec.erase("invest")
	s._no_auto = {}
	for c in no_auto_cells:
		if s.towers.has(c) and s.MODIFIERS.has(String(s.towers[c]["id"])):
			s._no_auto[c] = true
	# 1.1: auto-connect any FREE modifier that has no saved opt-out (migration of
	# old unlinked towers + a consistent board after load). Direction 1 only: each
	# free modifier is attached to its nearest host; this deliberately avoids a
	# cascade where a dual-role tower (fire/electric) would also ADOPT a neighbour
	# during restore. Saved links and every recipe pin are already restored above.
	for cell in s._sorted_cells():
		var rec: Dictionary = s.towers[cell]
		if not s.ExpeditionRules.allows_attach(saved_battle):
			break
		if s.MODIFIERS.has(String(rec["id"])) and (rec["host"] as Vector2i) == s.SENTINEL and not s._no_auto.has(cell):
			var host: Vector2i = s._nearest_auto_host(cell)
			if host != s.SENTINEL:
				s.attach(cell, host)
	for rec in recipes:
		if not (rec is Dictionary) or not rec.has("x") or not rec.has("y"):
			continue
		if not s._is_num(rec["x"]) or not s._is_num(rec["y"]):
			continue
		var leader := Vector2i(int(rec["x"]), int(rec["y"]))
		# New saves pin the exact locked members; restore them verbatim when they
		# still validate (F2). Old M2 saves stored only the leader (backward compat).
		var members: Array = []
		if rec.get("members") is Array:
			for m in rec["members"]:
				if m is Dictionary and m.has("x") and m.has("y") and s._is_num(m["x"]) and s._is_num(m["y"]):
					members.append(Vector2i(int(m["x"]), int(m["y"])))
		if members.size() == 3 and s._recipe_valid_for(leader, members):
			s._recipe_active[leader] = true
			s._recipe_locks[leader] = members.duplicate()
			continue
		var cells: Array[Vector2i] = s.recipe_cells(leader)
		if cells.size() == 3:
			s._recipe_active[leader] = true
			s._recipe_locks[leader] = cells.duplicate()
	if s.shaman_due!=0 and not s.memory.reactions.seals.is_empty():
		s.memory.reactions.bind_majority(s,maxi(0,s.memory.responses.get("chains",1)-1))
	s.revision = rev + 1
	s.last_error = ""
	return true
