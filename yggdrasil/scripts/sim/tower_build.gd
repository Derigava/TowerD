extends RefCounted

# ---------------------------------------------------------------- build/edit
static func _road_geometry(sim, primary: Array, layout: Dictionary) -> Array[PackedVector2Array]:
	var routes = [primary]
	for arm in range(1,layout.get("branches",[]).size()):
		routes.append(sim.Maps.route_for(layout,arm))
	return sim.Placement.Road.strokes(sim.Placement.Road.build(routes))

static func buildable(sim, cell: Vector2i) -> bool:
	return sim.Placement.clear_at(cell,Vector2i(sim.WIDTH,sim.HEIGHT),sim.road_strokes,sim.towers)

## Empty string when a build of `id` at `cell` would be accepted (no side effects).
static func build_error(sim, cell: Vector2i, id: String) -> String:
	if not sim.TYPES.has(id):
		return "Неизвестный тип башни"
	if sim.phase == "win" or sim.phase == "loss":
		return "Игра завершена"
	if not sim.tower_allowed(id):
		return "Башня не входит в выбранные фракции"
	if sim.ExpeditionRules.has_vow(sim.battle_context, "solitude"):
		for tower in sim.towers.values():
			if String(tower.get("id", "")) == id:
				return "Одиночество: уже есть башня этого вида"
	if not buildable(sim, cell):
		return "Место занято, на дороге или за краем поля"
	if id == "portal":
		var pv: Dictionary = sim._portal_candidate_for(cell)
		if pv.has("error"):
			return String(pv["error"])
	if sim.material < int(sim.TYPES[id]["cost"]):
		return "Недостаточно материала"
	return ""

static func build(sim, cell: Vector2i, id: String) -> bool:
	sim.last_error = ""
	var err: String = build_error(sim, cell, id)
	if err != "":
		sim.last_error = err
		return false
	var cost: int = int(sim.TYPES[id]["cost"])
	sim.material -= cost
	sim.towers[cell] = _make_tower(sim, id, 1)
	if id=="portal":
		sim.towers[cell].anchor = sim._portal_candidate_for(cell).pin
	sim._invest[cell] = cost
	sim._cd[cell] = 0.0
	sim.revision += 1
	# 1.1: auto-connect this new tower (as modifier, host, or both) to the nearest
	# legal free slot, if any — without ever changing an existing link.
	sim._auto_connect(cell)
	if sim.shaman_due!=0:
		sim.memory.reactions.bind_majority(sim,maxi(0,sim.memory.responses.get("chains",1)-1))
	return true

## Canonical tower record. `level` is the legacy 1..3 group level (kept for old
## recipes/scenarios and for the HUD); `track` holds the independent 1.1 rows; a
## fresh tower starts every applicable row at TRACK_START with `level` = 1.
static func _fresh_tower_uid(sim) -> int:
	var value: int = sim._next_tower_uid
	sim._next_tower_uid += 1
	return value

static func _make_tower(sim, id: String, level: int) -> Dictionary:
	var track: Dictionary = {}
	for stat in sim.UPGRADE_THRESHOLDS.get(id, {}):
		track[String(stat)] = clampi(level, sim.TRACK_START, sim.MAX_TRACK_LEVEL)
	return {"id": id, "level": clampi(level, 1, sim.MAX_LEVEL), "host": sim.SENTINEL, "mods": [], "track": track, "priority": sim.TARGET_PRIORITY_NEAREST, "uid": _fresh_tower_uid(sim)}

## The applicable upgrade rows of a type, in a stable order.
static func _track_ids(sim, id: String) -> Array:
	var out: Array = []
	for stat in ["rate", "damage", "range"]:
		if (sim.UPGRADE_THRESHOLDS.get(id, {}) as Dictionary).has(stat):
			out.append(stat)
	return out

static func upgrade_cost(sim, cell: Vector2i) -> int:
	if not sim.towers.has(cell):
		return -1
	var lvl: int = int(sim.towers[cell]["level"])
	if lvl >= sim.MAX_LEVEL:
		return -1
	var base: int = int(sim.TYPES[sim.towers[cell]["id"]]["cost"])
	return int(round(float(base) * float(sim.UPGRADE_COST[lvl + 1])))

static func upgrade(sim, cell: Vector2i) -> bool:
	# Legacy GROUP upgrade (kept for old scenarios/recipes and the HUD where
	# upgrade_tracks is empty, e.g. the portal). It raises the group level by one and
	# SYNCS every applicable track to the new level, so combat matches the old
	# level-based numbers exactly (F-compat: recipe III still needs two upgrades).
	sim.last_error = ""
	if sim.towers.has(cell) and _track_ids(sim, String(sim.towers[cell]["id"])).has("range") and not sim.ExpeditionRules.allows_upgrade(sim.battle_context, "range"):
		sim.last_error = "Забвение: нельзя улучшать дальность, в том числе пакетом"
		return false
	var cost: int = upgrade_cost(sim, cell)
	if cost < 0:
		sim.last_error = "Улучшение недоступно"
		return false
	if sim.material < cost:
		sim.last_error = "Недостаточно материала"
		return false
	sim.material -= cost
	var new_level: int = mini(sim.MAX_LEVEL, int(sim.towers[cell]["level"]) + 1)
	sim.towers[cell]["level"] = new_level
	_recompute_tracks(sim, cell)
	sim._invest[cell] = int(sim._invest.get(cell, int(sim.TYPES[sim.towers[cell]["id"]]["cost"]))) + cost
	sim.revision += 1
	return true

# ---------------------------------------------------------------- 1.1 upgrade tracks
## The independent rows of `cell` as {stat: {level, cost, target}} plus, wherever the
## simulation really produces the number, the optional preview fields
## {current, next, unit}. Only the type's genuinely-applicable stats appear. `cost` is
## -1 when the row is at its maximum; `target` is the threshold level (0 when the type
## defines no threshold for it). The preview is READ-ONLY: it reuses the very formulas
## combat consumes (_damage_at / _interval_for / _range_at), so it can never drift
## from the fight, and it never mutates, clones or trial-upgrades the sim.
static func upgrade_tracks(sim, cell: Vector2i) -> Dictionary:
	var out: Dictionary = {}
	if not sim.towers.has(cell):
		return out
	var id: String = String(sim.towers[cell]["id"])
	var spec: Dictionary = sim.UPGRADE_THRESHOLDS.get(id, {})
	for stat in _track_ids(sim, id):
		var lvl: int = _track_level(sim, cell, stat)
		var target: int = int(spec.get(stat, 0))
		var max_level: int = target if target > 0 else sim.MAX_TRACK_LEVEL
		var cost: int = -1 if lvl >= max_level else _stat_cost(sim, id, stat, lvl)
		var row: Dictionary = {"level": lvl, "cost": cost, "target": target}
		if not sim.ExpeditionRules.allows_upgrade(sim.battle_context, stat):
			row["locked"] = true
			row["reason"] = "Забвение: дальность закрыта"
			row["cost"] = -1
		_preview_row(sim, row, cell, id, stat, lvl, max_level)
		out[stat] = row
	return out

## Fill `row` with current/next/unit. `next` is omitted at the row maximum (there is
## nothing left to compare against) while `current` stays. A stat whose real mechanic
## the preview cannot reproduce gets NO values at all: an empty arrow is honest, an
## invented number is not.
static func _preview_row(sim, row: Dictionary, cell: Vector2i, id: String, stat: String, lvl: int, max_level: int) -> void:
	var cur: Dictionary = _stat_value(sim, cell, id, stat, lvl)
	if cur.is_empty():
		return
	row["current"] = cur["value"]
	row["unit"] = cur["unit"]
	if lvl >= max_level:
		return
	var nxt: Dictionary = _stat_value(sim, cell, id, stat, lvl + 1)
	if not nxt.is_empty():
		row["next"] = nxt["value"]

## The real magnitude one row produces at `level`, as {value, unit} — or {} when the
## stat is not a plain number this module can be asked for. Rows whose formula lives
## in the effects module (transmute's production interval, the AURA strength and
## radius curves of slow/haste/collector) are left WITHOUT a number on purpose:
## reproducing them here would duplicate a formula, and a copy drifts.
static func _stat_value(sim, cell: Vector2i, id: String, stat: String, level: int) -> Dictionary:
	match stat:
		"damage":
			return _damage_row_value(sim, id, level)
		"rate":
			# A continuous attack (the laser beam) has no interval: it is reported as
			# absent rather than as a misleading 0 s.
			var interval: float = _interval_for(sim, cell, id, level)
			if interval <= 0.0:
				return {}
			return {"value": interval, "unit": "с"}
		"range":
			if float(sim.TYPES.get(id, {}).get("range", 0.0)) <= 0.0:
				return {}
			return {"value": _range_at(sim, id, level) + _expander_bonus(sim, cell), "unit": "кл."}
	return {}

## DAMAGE row magnitude. The row's growth curve is always _dmg_mult, but what it
## scales differs per type — direct damage, a zone's DPS, a mine blast, the
## expander's radius grant — so the base comes from the same constant combat
## multiplies. A damage row that scales neither damage nor radius (aura strength,
## production) returns {} and stays without a number.
static func _damage_row_value(sim, id: String, level: int) -> Dictionary:
	match id:
		"fire":
			return {"value": sim.Effects.DPS_FIRE * _dmg_mult(sim, level), "unit": "урон/с"}
		"roots":
			return {"value": sim.Effects.DPS_ROOTS * _dmg_mult(sim, level), "unit": "урон/с"}
		"seeds":
			return {"value": sim.Effects.MINE_BLAST * _dmg_mult(sim, level), "unit": "урон"}
		"expander":
			# Its DAMAGE row only widens the host: EXPANDER_BONUS cells per level.
			return {"value": sim.EXPANDER_BONUS * float(level), "unit": "кл."}
	if not _attack_profile(sim, id).has("damage"):
		return {}
	# The laser is a continuous beam, so its damage figure is already per second.
	return {"value": _damage_at(sim, id, level), "unit": "урон/с" if id == "laser" else "урон"}

## Advance one independent row. Returns false (and sets last_error) when the row does
## not apply to this type, the row is maxed, or material is short.
static func upgrade_stat(sim, cell: Vector2i, stat: String) -> bool:
	sim.last_error = ""
	if not sim.ExpeditionRules.allows_upgrade(sim.battle_context, stat):
		sim.last_error = "Забвение: нельзя улучшать дальность"
		return false
	if not sim.towers.has(cell):
		sim.last_error = "Башня не найдена"
		return false
	var id: String = String(sim.towers[cell]["id"])
	if not _track_ids(sim, id).has(stat):
		sim.last_error = "Параметр недоступен для этой башни"
		return false
	var target: int = int((sim.UPGRADE_THRESHOLDS.get(id, {}) as Dictionary).get(stat, 0))
	var max_level: int = target if target > 0 else sim.MAX_TRACK_LEVEL
	var lvl: int = _track_level(sim, cell, stat)
	if lvl >= max_level:
		sim.last_error = "Максимальный уровень параметра"
		return false
	var cost: int = _stat_cost(sim, id, stat, lvl)
	if sim.material < cost:
		sim.last_error = "Недостаточно материала"
		return false
	sim.material -= cost
	_set_track(sim, cell, stat, lvl + 1)
	# Keep the legacy group level = the HIGHEST row across all tracks (so recipe III
	# stays reachable with an equivalent investment through the new rows, and raising
	# a lower row never lowers the group level).
	var top: int = sim.TRACK_START
	for st in _track_ids(sim, id):
		top = maxi(top, _track_level(sim, cell, st))
	sim.towers[cell]["level"] = clampi(mini(sim.MAX_LEVEL, top), 1, sim.MAX_LEVEL)
	sim._invest[cell] = int(sim._invest.get(cell, int(sim.TYPES[id]["cost"]))) + cost
	sim.revision += 1
	return true

# Build a complete list of purchases before charging anything. A support
# tower can reach III via any single row, so compare remaining prices.
static func talent_plan(sim, c: Vector2i) -> Dictionary:
	if not sim.towers.has(c) or special_ready(sim, c):
		return {}
	var id: String = sim.towers[c].id
	var requirements: Dictionary = sim.Talents.DATA[id][1]
	var choices = [requirements]
	if requirements.is_empty():
		choices.clear()
		for stat in _track_ids(sim, id):
			choices.append({stat:3})
		if choices.is_empty():
			choices.append({"":3})
	var best = {}
	for req in choices:
		if req.has("range") and not sim.ExpeditionRules.allows_upgrade(sim.battle_context, "range"):
			continue # A package requiring a forbidden stat is never a fallback purchase.
		var steps = []
		var cost = 0
		for stat in req:
			var current: int = sim.towers[c].level if stat=="" else _track_level(sim, c,stat)
			for level in range(current,req[stat]):
				steps.append(stat)
				if stat=="":
					cost += roundi(sim.TYPES[id].cost*sim.UPGRADE_COST[level+1])
				else:
					cost += _stat_cost(sim, id,stat,level)
		if best.is_empty() or cost < best.cost:
			best = {"cost":cost,"steps":steps}
	return best

static func learn_talent(sim, c: Vector2i) -> bool:
	var plan = talent_plan(sim, c)
	if plan.is_empty() or sim.phase in ["win","loss"]:
		return false
	if sim.material < plan.cost:
		sim.last_error = "Недостаточно материала"
		return false
	for stat in plan.steps:
		if not (upgrade(sim, c) if stat=="" else upgrade_stat(sim, c,stat)):
			return false
	return special_ready(sim, c)

static func special_ready(sim, cell: Vector2i) -> bool:
	return sim.towers.has(cell) and sim.Talents.unlocked(sim,cell)

## Real combat damage for a tower (used by the attack loops and the track tests).
static func _tower_damage(sim, cell: Vector2i) -> float:
	if not sim.towers.has(cell):
		return 0.0
	return _damage_at(sim, String(sim.towers[cell]["id"]), _track_level(sim, cell, "damage"))

## Real cooldown (seconds) for a tower, honouring the rate row.
static func _tower_cooldown(sim, cell: Vector2i) -> float:
	if not sim.towers.has(cell):
		return 0.0
	return _interval_at(sim, String(sim.towers[cell]["id"]), _track_level(sim, cell, "rate"))

## The attack profile (damage/cooldown) a type really fires with: M1 towers live in
## BASE_ATTACK, the twelve M2 towers in the catalog. Empty for a pure support id.
static func _attack_profile(sim, id: String) -> Dictionary:
	if sim.BASE_ATTACK.has(id):
		return sim.BASE_ATTACK[id]
	if sim.Cat.ATTACK.has(id):
		return sim.Cat.ATTACK[id]
	return {}

## Damage (or DPS, for a continuous attack) one attack of `id` carries at a given
## DAMAGE row level. Single source for combat, the effects module and the preview.
static func _damage_at(sim, id: String, level: int) -> float:
	return float(_attack_profile(sim, id).get("damage", 0.0)) * _dmg_mult(sim, level)

## Interval between attacks at a given RATE row level, before the haste aura. A
## continuous attack (the laser beam) has no interval and reports 0.0.
static func _interval_at(sim, id: String, level: int) -> float:
	return float(_attack_profile(sim, id).get("cooldown", 0.0)) * _cd_mult(sim, level)

## Interval at a given RATE row level with the haste aura applied. The aura depends
## on the haste towers around the cell, not on this row's level, so a forecast can
## reuse it for the next level unchanged.
static func _interval_for(sim, cell: Vector2i, id: String, level: int) -> float:
	return _interval_at(sim, id, level) / sim._fx.rate(sim, cell)

## The interval this tower uses right now — exactly what the attack loops consume.
static func _tower_interval(sim, cell: Vector2i) -> float:
	if not sim.towers.has(cell):
		return 0.0
	return _interval_for(sim, cell, String(sim.towers[cell]["id"]), _track_level(sim, cell, "rate"))

static func _track_level(sim, cell: Vector2i, stat: String) -> int:
	var t: Dictionary = sim.towers.get(cell, {})
	var track: Dictionary = t.get("track", {})
	return clampi(int(track.get(stat, sim.TRACK_START)), sim.TRACK_START, sim.MAX_TRACK_LEVEL)

static func _set_track(sim, cell: Vector2i, stat: String, value: int) -> void:
	if not sim.towers.has(cell):
		return
	var t: Dictionary = sim.towers[cell]
	if not t.has("track"):
		t["track"] = {}
	t["track"][stat] = clampi(value, sim.TRACK_START, sim.MAX_TRACK_LEVEL)

## Sync every applicable row to the tower's (legacy) group level.
static func _recompute_tracks(sim, cell: Vector2i) -> void:
	if not sim.towers.has(cell):
		return
	var id: String = String(sim.towers[cell]["id"])
	var lvl: int = clampi(int(sim.towers[cell]["level"]), 1, sim.MAX_LEVEL)
	var track: Dictionary = {}
	for stat in _track_ids(sim, id):
		track[stat] = lvl
	sim.towers[cell]["track"] = track

## Per-step cost of raising `stat` from `lvl`. Deterministic, monotonic, positive.
static func _stat_cost(sim, id: String, stat: String, lvl: int) -> int:
	var base: int = int(sim.TYPES[id]["cost"])
	var weight: float = {"rate": 0.7, "damage": 0.8, "range": 0.6}.get(stat, 0.7)
	# Keep the opening prices, then flatten the cost of completing a group.
	var cost_level = float(lvl)
	if stat == "damage" and sim.ATTACKERS.has(id) and lvl > 3:
		cost_level = 3.0 + (lvl - 3) * 0.28
	return maxi(1, int(round(float(base) * weight * pow(cost_level, 0.6))))

## Fallback invested-material reconstruction for a record without a stored `invest`
## field: the build cost plus every paid row step up to each row's level.
static func _invest_for(sim, rec: Dictionary) -> int:
	var id: String = String(rec.get("id", ""))
	if not sim.TYPES.has(id):
		return 0
	var total: int = int(sim.TYPES[id]["cost"])
	var track: Dictionary = rec.get("track", {})
	for stat in track:
		var lvl: int = clampi(int(track[stat]), sim.TRACK_START, sim.MAX_TRACK_LEVEL)
		for l in range(sim.TRACK_START, lvl):
			total += _stat_cost(sim, id, String(stat), l)
	return total

static func sell_value(sim, cell: Vector2i) -> int:
	if not sim.towers.has(cell):
		return 0
	var invested: int = int(sim._invest.get(cell, int(sim.TYPES[sim.towers[cell]["id"]]["cost"])))
	return int(round(float(invested) * sim.SELL_RATIO))

static func sell_error(sim, cell: Vector2i) -> String:
	if sim.towers.get(cell,{}).has("bound"): return "Проклятие оков"
	if not sim.towers.has(cell):
		return "Башня не найдена"
	if not sim.ExpeditionRules.allows_sell(sim.battle_context):
		return "Неотвратимость: продажа запрещена"
	return ""

static func sell(sim, cell: Vector2i) -> bool:
	sim.last_error = sell_error(sim, cell)
	if sim.last_error != "":
		return false
	var t: Dictionary = sim.towers[cell]
	var host: Vector2i = t["host"]
	if host != sim.SENTINEL and sim.towers.has(host):
		(sim.towers[host]["mods"] as Array).erase(cell)
	for m in t["mods"]:
		if sim.towers.has(m):
			# Deterministic host-sale outcome: any hosted modifier is FREED (host
			# sentinel) and becomes auto-eligible again (opt-out cleared).
			sim.towers[m]["host"] = sim.SENTINEL
			sim._no_auto.erase(m)
	sim.material += sell_value(sim, cell)
	sim.towers.erase(cell)
	sim.memory.world.currents.remove_tower(cell)
	sim._invest.erase(cell)
	sim._cd.erase(cell)
	sim._ramp.erase(cell)
	sim._no_auto.erase(cell)
	sim.revision += 1
	return true

# ---------------------------------------------------------------- queries
static func tower_range(sim, cell: Vector2i) -> float:
	if not sim.towers.has(cell):
		return 0.0
	return _range_at(sim, String(sim.towers[cell]["id"]), _track_level(sim, cell, "range")) + _expander_bonus(sim, cell)

## Radius a type's RANGE row reaches at `level`, before any modifier bonus.
static func _range_at(sim, id: String, level: int) -> float:
	return float(sim.TYPES[id]["range"]) * _range_mult(sim, level)

## Total radius every expander attached to `cell` grants (its own DAMAGE row).
static func _expander_bonus(sim, cell: Vector2i) -> float:
	if not sim.towers.has(cell):
		return 0.0
	var bonus: float = 0.0
	if not sim.connected_tower(cell): return 0.0
	for m in sim.towers[cell]["mods"]:
		if sim.connected_tower(m) and String(sim.towers[m]["id"]) == "expander":
			bonus += sim.EXPANDER_BONUS * float(_track_level(sim, m, "damage"))
	return bonus

## Independent-track growth. Levels 1..3 reproduce the exact legacy level curves, so
## a legacy group upgrade (which syncs all tracks) yields the old combat numbers; the
## curves extend beyond 3 but stay bounded (no degenerate rate-of-fire battery, and
## continuous laser / zones / mines stay within the caps).
static func _dmg_mult(sim, level: int) -> float:
	var L: int = clampi(level, 1, sim.MAX_TRACK_LEVEL)
	if L <= 3:
		return [1.0, 1.0, 1.5, 2.2][L]
	return minf(sim.DMG_CAP, 2.2 + float(L - 3) * sim.DMG_STEP)

static func _range_mult(sim, level: int) -> float:
	var L: int = clampi(level, 1, sim.MAX_TRACK_LEVEL)
	if L <= 3:
		return [1.0, 1.0, 1.15, 1.3][L]
	return minf(sim.RANGE_CAP, 1.3 + float(L - 3) * sim.RANGE_STEP)

static func _cd_mult(sim, level: int) -> float:
	var L: int = clampi(level, 1, sim.MAX_TRACK_LEVEL)
	if L <= 3:
		return [1.0, 1.0, 0.85, 0.7][L]
	return maxf(sim.CD_FLOOR, 0.7 - float(L - 3) * sim.RATE_STEP)

static func _slow_mult(sim, level: int) -> float:
	var L: int = clampi(level, 1, sim.MAX_TRACK_LEVEL)
	if L <= 3:
		return [1.0, 1.0, 1.25, 1.5][L]
	return minf(2.2, 1.5 + float(L - 3) * 0.04)
