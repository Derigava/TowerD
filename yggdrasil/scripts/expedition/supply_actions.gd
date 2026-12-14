extends RefCounted

static func supply_arm_route(s, arm: int) -> Array:
	if s.Maps.is_fork(s.map_id):
		return s.Maps.route_for(s.Maps.resolve(s.map_id), clampi(arm, 0, 1))
	return s.path

static func supply_radius_reaches(s, cell: Vector2i, target_pos: Vector2) -> bool:
	if not s.towers.has(cell):
		return false
	var id: String = String(s.towers[cell]["id"])
	var reach: float = s.tower_range(cell)
	if id == "seeds":
		reach = maxf(reach, 2.5)
	return s.Placement.point(cell).distance_to(target_pos) <= reach + 0.05

static func supply_route_point(s, world: Vector2, tolerance: float = 0.9) -> Dictionary:
	var options: Array = [0]
	if s.Maps.is_fork(s.map_id):
		options = [0, 1]
	var best: Dictionary = {}
	var best_dist: float = tolerance
	for arm_value in options:
		var arm: int = int(arm_value)
		var route: Array = supply_arm_route(s, arm)
		if route.size() < 2:
			continue
		for i in range(route.size() - 1):
			var p0: Vector2 = s.Placement.point(route[i])
			var p1: Vector2 = s.Placement.point(route[i + 1])
			var q: Vector2 = Geometry2D.get_closest_point_to_segment(world, p0, p1)
			var d: float = world.distance_to(q)
			if d > best_dist:
				continue
			var seg: Vector2 = p1 - p0
			var t: float = 0.0
			if seg.length_squared() > 0.000001:
				t = clampf((q - p0).dot(seg) / seg.length_squared(), 0.0, 1.0)
			var progress: float = float(i) + t
			if progress < 0.05 or progress > float(route.size() - 1) - 0.05:
				continue
			best_dist = d
			best = {"valid": true, "arm": arm, "progress": progress, "point": q, "route": route}
	if best.is_empty():
		return {"valid": false, "error": "Нужна точка на линии движения внутри поля"}
	return best

static func second_tree_preview(s, point: Dictionary) -> Dictionary:
	var error: String = second_tree_error(s, point)
	return {
		"valid": error == "",
		"error": error,
		"arm": int(point.get("arm", 0)),
		"progress": float(point.get("progress", 0.0)),
		"point": point.get("point", Vector2.ZERO),
		"ttl": 8.0,
	}

static func second_tree_error(s, point: Dictionary) -> String:
	if s.phase == "win" or s.phase == "loss":
		return "Бой завершён"
	if not (point is Dictionary) or not bool(point.get("valid", false)):
		return String((point as Dictionary).get("error", "Нужна точка на маршруте")) if point is Dictionary else "Нужна точка на маршруте"
	var arm: int = int(point.get("arm", 0))
	var progress: float = float(point.get("progress", -1.0))
	var route: Array = supply_arm_route(s, arm)
	if progress < 0.05 or progress > float(route.size() - 1) - 0.05:
		return "Нельзя поставить Семя за выходом"
	for tree in s._second_trees:
		if int(tree.get("arm", 0)) == arm and absf(float(tree.get("progress", -999.0)) - progress) <= 0.35:
			return "В этой точке уже растёт второе Древо"
	return ""

static func plant_second_tree(s, point: Dictionary) -> bool:
	s.last_error = second_tree_error(s, point)
	if s.last_error != "":
		return false
	s._second_tree_seq += 1
	var center: Vector2 = point.get("point", Vector2.ZERO)
	s._second_trees.append({
		"id": s._second_tree_seq,
		"arm": int(point.get("arm", 0)),
		"progress": float(point.get("progress", 0.0)),
		"point": center,
		"ttl": 8.0,
		"held": [],
		"warden_time": {},
		"warden_done": {},
	})
	s.revision += 1
	s.last_error = ""
	return true

static func giant_ashes_sources(s) -> Array:
	var counts: Dictionary = {}
	for e in s.enemies:
		if float(e.get("hp", 0.0)) <= 0.0:
			continue
		var w: int = int(e.get("wave", -1))
		counts[w] = int(counts.get(w, 0)) + 1
	var out: Array = []
	for w in counts.keys():
		out.append({"wave": int(w), "count": int(counts[w])})
	return out

static func giant_ashes_error(s, wave_no: int) -> String:
	if s.phase == "win" or s.phase == "loss":
		return "Бой завершён"
	var count: int = 0
	for e in s.enemies:
		if int(e.get("wave", -1)) == wave_no and float(e.get("hp", 0.0)) > 0.0:
			count += 1
	if count < 2:
		return "Нужно как минимум два живых врага выбранной волны"
	return ""

static func enemy_progress_share(s, e: Dictionary) -> float:
	var length: int = s._route_len(e)
	if length <= 1:
		return 0.0
	return clampf(float(e.get("progress", 0.0)) / float(length - 1), 0.0, 1.0)

static func use_giant_ashes(s, wave_no: int) -> bool:
	s.last_error = giant_ashes_error(s, wave_no)
	if s.last_error != "":
		return false
	var selected: Array = []
	for e in s.enemies:
		if int(e.get("wave", -1)) == wave_no and float(e.get("hp", 0.0)) > 0.0:
			selected.append(e)
	if selected.size() < 2:
		s.last_error = "Нужно как минимум два живых врага выбранной волны"
		return false
	var leader: Dictionary = selected[0]
	for e in selected:
		if bool(e.has("warden")) and not bool(leader.has("warden")):
			leader = e
			continue
		if bool(e.has("warden")) != bool(leader.has("warden")):
			continue
		if enemy_progress_share(s, e) > enemy_progress_share(s, leader) + 0.000001:
			leader = e
		elif is_equal_approx(enemy_progress_share(s, e), enemy_progress_share(s, leader)) and int(e.get("id", 0)) < int(leader.get("id", 0)):
			leader = e
	var total_hp: float = 0.0
	var total_max: float = 0.0
	var total_reward: int = int(leader.get("reward", s.Chaos.REWARD_DEFAULT))
	var slowest_speed: float = float(leader.get("speed_base", 1.0))
	var merged_ids: Array = []
	var merged_waves: Array = []
	var merged_pay_keys: Array = []
	var statuses: Dictionary = {}
	var status_caps: Dictionary = {"poison": s.POISON_MAX, "burn": s.BURN_MAX, "slow": s.SLOW_MAX, "frost": 8.0, "charge": 6.0, "curse": 6.0}
	for e in selected:
		total_hp += float(e.get("hp", 0.0))
		total_max += float(e.get("max_hp", 0.0))
		if e != leader:
			total_reward += int(e.get("reward", s.Chaos.REWARD_DEFAULT))
		if e != leader and float(e.get("speed_base", slowest_speed)) < slowest_speed:
			slowest_speed = float(e.get("speed_base", slowest_speed))
		if e != leader:
			merged_ids.append(int(e.get("id", -1)))
		for mid in e.get("merged_ids", []):
			if not merged_ids.has(int(mid)):
				merged_ids.append(int(mid))
		var w: int = int(e.get("wave", wave_no))
		if not merged_waves.has(w):
			merged_waves.append(w)
		for mw in e.get("merge_waves", []):
			if not merged_waves.has(int(mw)):
				merged_waves.append(int(mw))
		for pk in e.get("merged_pay_keys", [e.get("pay_key", "")]):
			if String(pk) != "" and not merged_pay_keys.has(String(pk)):
				merged_pay_keys.append(String(pk))
		for key in ["poison", "burn", "slow", "frost", "charge", "curse", "venom", "doom", "frozen"]:
			if e.has(key) and float(e.get(key, 0.0)) > float(statuses.get(key, 0.0)):
				statuses[key] = float(e.get(key, 0.0))
		if e.has("holds") and e["holds"] is Dictionary:
			if not leader.has("holds"):
				leader["holds"] = {}
			for source in (e["holds"] as Dictionary).keys():
				leader["holds"][source] = maxf(float(leader["holds"].get(source, 0.0)), float((e["holds"] as Dictionary)[source]))
	merged_waves.sort()
	for key in statuses.keys():
		var val: float = float(statuses[key])
		if status_caps.has(key):
			val = minf(val, float(status_caps[key]))
		leader[key] = val
	for key in ["ashes_giant"]:
		leader[key] = true
	leader["hp"] = total_hp
	leader["max_hp"] = total_max
	leader["speed_base"] = slowest_speed
	leader["reward"] = total_reward
	leader["merged_ids"] = merged_ids
	leader["merge_waves"] = merged_waves
	leader["merge_count"] = 1 + merged_ids.size()
	leader["merged_pay_keys"] = merged_pay_keys
	# Remove every other selected body and release its route exactly once.
	var removed: Dictionary = {}
	for e in selected:
		if e == leader:
			continue
		removed[int(e.get("id", -1))] = true
		s._release_route(e)
		s._drop_second_tree_hold(int(e.get("id", -1)))
	var kept: Array = []
	for e in s.enemies:
		if not removed.has(int(e.get("id", -1))):
			kept.append(e)
	s.enemies = kept
	s.revision += 1
	s.last_error = ""
	return true

static func last_argument_error(s, cell: Vector2i, target: Dictionary) -> String:
	if s.phase == "win" or s.phase == "loss":
		return "Бой завершён"
	if s.ExpeditionRules.has_vow(s.battle_context, "irrevocable"):
		return "Неотвратимость запрещает продажу и Последний довод"
	if not s.towers.has(cell):
		return "Башня не найдена"
	var id: String = String(s.towers[cell]["id"])
	if not s.ATTACKERS.has(id):
		return "Эта башня не наносит урон"
	if not s.ExpeditionRules.allows_sell(s.battle_context):
		return "Продажа запрещена"
	if int(s._invest.get(cell, s._invest_for(s.towers[cell]))) <= 0:
		return "У башни нет вложений для залпа"
	if not (target is Dictionary) or not bool(target.get("valid", false)):
		return String((target as Dictionary).get("error", "Нужна точка дороги")) if target is Dictionary else "Нужна точка дороги"
	var arm: int = int(target.get("arm", 0))
	var progress: float = float(target.get("progress", -1.0))
	var route: Array = supply_arm_route(s, arm)
	if progress < 0.0 or progress > float(route.size() - 1) - 0.05:
		return "Точка вне маршрута"
	var point: Vector2 = target.get("point", Vector2.ZERO)
	if not supply_radius_reaches(s, cell, point):
		return "Точка дороги вне досягаемости башни"
	var count: int = 0
	for e in s.enemies:
		if float(e.get("hp", 0.0)) <= 0.0:
			continue
		if int(e.get("arm", 0)) != arm:
			continue
		if absf(float(e.get("progress", 0.0)) - progress) <= 1.2:
			count += 1
	if count == 0:
		return "На участке нет врагов — дождитесь цели или отмените"
	return ""

static func last_argument_preview(s, cell: Vector2i, target: Dictionary) -> Dictionary:
	var error: String = last_argument_error(s, cell, target)
	var invest: int = s._invest_for(s.towers.get(cell, {})) if s.towers.has(cell) else 0
	if s.towers.has(cell):
		invest = int(s._invest.get(cell, invest))
	var progress: float = float(target.get("progress", 0.0)) if target is Dictionary else 0.0
	var count: int = 0
	if s.towers.has(cell) and target is Dictionary and bool(target.get("valid", false)):
		for e in s.enemies:
			if float(e.get("hp", 0.0)) > 0.0 and int(e.get("arm", 0)) == int(target.get("arm", 0)) and absf(float(e.get("progress", 0.0)) - progress) <= 1.2:
				count += 1
	return {
		"valid": error == "",
		"error": error,
		"budget": invest * 4,
		"sell_value": s.sell_value(cell),
		"enemies": count,
		"from": progress - 1.2,
		"to": progress + 1.2,
	}

static func use_last_argument(s, cell: Vector2i, target: Dictionary) -> bool:
	s.last_error = last_argument_error(s, cell, target)
	if s.last_error != "":
		return false
	var invest: int = int(s._invest.get(cell, s._invest_for(s.towers[cell])))
	if invest <= 0:
		s.last_error = "У башни нет вложений для залпа"
		return false
	var budget: int = invest * 4
	var arm: int = int(target.get("arm", 0))
	var progress: float = float(target.get("progress", 0.0))
	var origin: Vector2 = s._center(cell)
	var target_point: Vector2 = target.get("point", Vector2.ZERO)
	var id: String = String(s.towers[cell]["id"])
	var victims: Array = []
	for e in s.enemies:
		if float(e.get("hp", 0.0)) > 0.0 and int(e.get("arm", 0)) == arm and absf(float(e.get("progress", 0.0)) - progress) <= 1.2:
			victims.append(e)
	if victims.is_empty():
		s.last_error = "На участке нет врагов"
		return false
	if not s.sell(cell):
		return false
	var share: float = float(budget) / float(victims.size())
	for e in victims:
		s._damage(e, share)
	s._emit_shot(origin, target_point, id, 0.45)
	s.shots.back().merge({"supply": "last_argument", "budget": budget, "arm": arm, "progress": progress, "victims": victims.size()})
	s.last_error = ""
	return true

static func twin_coin_candidates(s) -> Array:
	var out: Array = s._sorted_cells()
	return out

static func twin_coin_source(s, item_uid: String) -> Vector2i:
	s.last_error = ""
	if s.phase == "win" or s.phase == "loss":
		s.last_error = "Бой завершён"
		return s.SENTINEL
	if s.ExpeditionRules.has_vow(s.battle_context, "solitude"):
		s.last_error = "Одиночество исключает Монету"
		return s.SENTINEL
	var candidates: Array = twin_coin_candidates(s)
	if candidates.is_empty():
		s.last_error = "Нет реальных башен для броска"
		return s.SENTINEL
	if s._coin_sources.has(item_uid):
		var stored: Vector2i = s._coin_sources[item_uid]
		if candidates.has(stored):
			return stored
		s.last_error = "Зафиксированная башня исчезла"
		return s.SENTINEL
	var base: String = "%s:%s:%s:%s" % [String(s.battle_context.get("run_id", "battle")), str(s.battle_context.get("seed", 0)), s.map_id, item_uid]
	var index: int = absi(base.hash()) % candidates.size()
	var chosen: Vector2i = candidates[index]
	s._coin_sources[item_uid] = chosen
	return chosen

static func portal_gate_map_excluding(s, exclude: Vector2i, extra_positions: Array = []) -> Dictionary:
	# Build geoms for all portals except source, plus optional new copy cells.
	var routes: Array = s._portal_routes(s.path, s.Maps.resolve(s.map_id))
	var occ: Array = []
	var gates_by_cell: Dictionary = {}
	var cells: Array = s._sorted_cells()
	for cell in cells:
		if cell == exclude or not s.towers.has(cell) or String(s.towers[cell]["id"]) != "portal":
			continue
		var plan: Dictionary = s.Board.portal_plan(routes, cell, occ, s.portal_distance(), s.towers[cell].get("anchor", {}))
		if not plan.has("error"):
			gates_by_cell[cell] = plan
			occ.append_array(plan.gates)
	return {"routes": routes, "occupied": occ, "gates": gates_by_cell}

static func twin_coin_error(s, source: Vector2i, positions: Array) -> String:
	if s.phase == "win" or s.phase == "loss":
		return "Бой завершён"
	if s.ExpeditionRules.has_vow(s.battle_context, "solitude"):
		return "Одиночество исключает Монету"
	if not s.towers.has(source):
		return "Башня-исходник не найдена"
	if positions.size() != 3:
		return "Нужно ровно три позиции для копий"
	var id: String = String(s.towers[source]["id"])
	var temp: Dictionary = {}
	for c in s.towers:
		if c != source:
			temp[c] = s.towers[c]
	var placed: Array = []
	for index in range(3):
		if not (positions[index] is Vector2i):
			return "Некорректная точка копии"
		var pos: Vector2i = positions[index]
		if placed.has(pos):
			return "Копии должны стоять в разных местах"
		if not s.Placement.clear_at(pos, Vector2i(s.WIDTH, s.HEIGHT), s.road_strokes, temp):
			return "Место для копии занято, на дороге или за краем поля"
		temp[pos] = {"id": id}
		placed.append(pos)
	if id == "portal":
		var gates_info: Dictionary = portal_gate_map_excluding(s, source)
		var occ: Array = (gates_info["occupied"] as Array).duplicate()
		var routes: Array = gates_info["routes"]
		for pos in placed:
			var plan: Dictionary = s.Board.portal_plan(routes, pos, occ, s.portal_distance())
			if plan.has("error"):
				return String(plan["error"])
			occ.append_array(plan.gates)
	return ""

static func use_twin_coin(s, item_uid: String, source: Vector2i, positions: Array) -> bool:
	s.last_error = ""
	var fixed: Vector2i = twin_coin_source(s, item_uid)
	if s.last_error != "":
		return false
	if fixed != source:
		s.last_error = "Результат броска уже зафиксирован для этого экземпляра"
		return false
	var error: String = twin_coin_error(s, source, positions)
	if error != "":
		s.last_error = error
		return false
	var original: Dictionary = s.towers[source]
	var source_id: String = String(original["id"])
	var source_level: int = int(original.get("level", 1))
	var source_track: Dictionary = (original.get("track", {}) as Dictionary).duplicate(true)
	var source_priority: int = int(original.get("priority", s.TARGET_PRIORITY_NEAREST))
	var total_invest: int = int(s._invest.get(source, s._invest_for(original)))
	var base_share: int = total_invest / 3
	var remainder: int = total_invest % 3
	# Remove source without refund or kill payout.
	var host: Vector2i = original.get("host", s.SENTINEL)
	if host != s.SENTINEL and s.towers.has(host):
		(s.towers[host]["mods"] as Array).erase(source)
	for m in original.get("mods", []):
		if s.towers.has(m):
			s.towers[m]["host"] = s.SENTINEL
			s._no_auto.erase(m)
	s.towers.erase(source)
	s._invest.erase(source)
	s._cd.erase(source)
	s._ramp.erase(source)
	s._no_auto.erase(source)
	s._recipe_active.erase(source)
	s._recipe_locks.erase(source)
	# Create three complete copies with new UIDs and split investment exactly.
	for index in range(3):
		var pos: Vector2i = positions[index]
		var copy: Dictionary = s._make_tower(source_id, source_level)
		copy["track"] = source_track.duplicate(true)
		copy["priority"] = source_priority
		if source_id == "portal":
			var gi: Dictionary = portal_gate_map_excluding(s, source, positions)
			var occ_now: Array = []
			for cell_key in s._sorted_cells():
				if cell_key == pos:
					continue
				if s.towers.has(cell_key) and String(s.towers[cell_key]["id"]) == "portal":
					var pplan: Dictionary = s.Board.portal_plan((gi["routes"] as Array), cell_key, occ_now, s.portal_distance(), s.towers[cell_key].get("anchor", {}))
					if not pplan.has("error"):
						occ_now.append_array(pplan.gates)
			var plan: Dictionary = s.Board.portal_plan((gi["routes"] as Array), pos, occ_now, s.portal_distance())
			if not plan.has("error"):
				copy["anchor"] = plan.pin
		s.towers[pos] = copy
		s._invest[pos] = base_share + (1 if index < remainder else 0)
		s._cd[pos] = 0.0
	if s.ExpeditionRules.allows_attach(s.battle_context):
		for pos in positions:
			s._auto_connect(pos)
	s.revision += 1
	s.last_error = ""
	return true
