extends RefCounted
# generated module: tower_build.gd

# ---------------------------------------------------------------- build/edit
static func _road_geometry(_simr, primary: Array, layout: Dictionary) -> Array[PackedVector2Array]:
	var routes = [primary]
	for arm in range(1,layout.get("branches",[]).size()):
		routes.append(_simr.Maps.route_for(layout,arm))
	return _simr.Placement.Road.strokes(_simr.Placement.Road.build(routes))

static func buildable(_simr, cell: Vector2i) -> bool:
	return _simr.Placement.clear_at(cell,Vector2i(_simr.WIDTH,_simr.HEIGHT),_simr.road_strokes,_simr.towers)


## Empty string when a build of `id` at `cell` would be accepted (no side effects).
static func build_error(_simr, cell: Vector2i, id: String) -> String:
	if not _simr.TYPES.has(id):
		return "Неизвестный тип башни"
	if _simr.phase == "win" or _simr.phase == "loss":
		return "Игра завершена"
	if not _simr.tower_allowed(id):
		return "Башня не входит в выбранные фракции"
	if _simr.ExpeditionRules.has_vow(_simr.battle_context, "solitude"):
		for tower in _simr.towers.values():
			if String(tower.get("id", "")) == id:
				return "Одиночество: уже есть башня этого вида"
	if not _simr.buildable(cell):
		return "Место занято, на дороге или за краем поля"
	if id == "portal":
		var pv: Dictionary = _simr._portal_candidate_for(cell)
		if pv.has("error"):
			return String(pv["error"])
	if _simr.material < int(_simr.TYPES[id]["cost"]):
		return "Недостаточно материала"
	return ""

static func build(_simr, cell: Vector2i, id: String) -> bool:
	_simr.last_error = ""
	var err: String = _simr.build_error(cell, id)
	if err != "":
		_simr.last_error = err
		return false
	var cost: int = int(_simr.TYPES[id]["cost"])
	_simr.material -= cost
	_simr.towers[cell] = _simr._make_tower(id, 1)
	if id=="portal":
		_simr.towers[cell].anchor = _simr._portal_candidate_for(cell).pin
	_simr._invest[cell] = cost
	_simr._cd[cell] = 0.0
	_simr.revision += 1
	# 1.1: auto-connect this new tower (as modifier, host, or both) to the nearest
	# legal free slot, if any — without ever changing an existing link.
	_simr._auto_connect(cell)
	return true


## Canonical tower record. `level` is the legacy 1..3 group level (kept for old
## recipes/scenarios and for the HUD); `track` holds the independent 1.1 rows; a
## fresh tower starts every applicable row at TRACK_START with `level` = 1.
static func _fresh_tower_uid(_simr) -> int:
	var value: int = _simr._next_tower_uid
	_simr._next_tower_uid += 1
	return value

static func _make_tower(_simr, id: String, level: int) -> Dictionary:
	var track: Dictionary = {}
	for stat in _simr.UPGRADE_THRESHOLDS.get(id, {}):
		track[String(stat)] = clampi(level, _simr.TRACK_START, _simr.MAX_TRACK_LEVEL)
	return {"id": id, "level": clampi(level, 1, _simr.MAX_LEVEL), "host": _simr.SENTINEL, "mods": [], "track": track, "priority": _simr.TARGET_PRIORITY_NEAREST, "uid": _simr._fresh_tower_uid()}


## The applicable upgrade rows of a type, in a stable order.
static func _track_ids(_simr, id: String) -> Array:
	var out: Array = []
	for stat in ["rate", "damage", "range"]:
		if (_simr.UPGRADE_THRESHOLDS.get(id, {}) as Dictionary).has(stat):
			out.append(stat)
	return out

static func upgrade_cost(_simr, cell: Vector2i) -> int:
	if not _simr.towers.has(cell):
		return -1
	var lvl: int = int(_simr.towers[cell]["level"])
	if lvl >= _simr.MAX_LEVEL:
		return -1
	var base: int = int(_simr.TYPES[_simr.towers[cell]["id"]]["cost"])
	return int(round(float(base) * float(_simr.UPGRADE_COST[lvl + 1])))

static func upgrade(_simr, cell: Vector2i) -> bool:
	# Legacy GROUP upgrade (kept for old scenarios/recipes and the HUD where
	# upgrade_tracks is empty, e.g. the portal). It raises the group level by one and
	# SYNCS every applicable track to the new level, so combat matches the old
	# level-based numbers exactly (F-compat: recipe III still needs two upgrades).
	_simr.last_error = ""
	if _simr.towers.has(cell) and _simr._track_ids(String(_simr.towers[cell]["id"])).has("range") and not _simr.ExpeditionRules.allows_upgrade(_simr.battle_context, "range"):
		_simr.last_error = "Забвение: нельзя улучшать дальность, в том числе пакетом"
		return false
	var cost: int = _simr.upgrade_cost(cell)
	if cost < 0:
		_simr.last_error = "Улучшение недоступно"
		return false
	if _simr.material < cost:
		_simr.last_error = "Недостаточно материала"
		return false
	_simr.material -= cost
	var new_level: int = mini(_simr.MAX_LEVEL, int(_simr.towers[cell]["level"]) + 1)
	_simr.towers[cell]["level"] = new_level
	_simr._recompute_tracks(cell)
	_simr._invest[cell] = int(_simr._invest.get(cell, int(_simr.TYPES[_simr.towers[cell]["id"]]["cost"]))) + cost
	_simr.revision += 1
	return true


# ---------------------------------------------------------------- 1.1 upgrade tracks
## The independent rows of `cell` as {stat: {level, cost, target}} plus, wherever the
## simulation really produces the number, the optional preview fields
## {current, next, unit}. Only the type's genuinely-applicable stats appear. `cost` is
## -1 when the row is at its maximum; `target` is the threshold level (0 when the type
## defines no threshold for it). The preview is READ-ONLY: it reuses the very formulas
## combat consumes (_damage_at / _interval_for / _range_at), so it can never drift
## from the fight, and it never mutates, clones or trial-upgrades the sim.
static func upgrade_tracks(_simr, cell: Vector2i) -> Dictionary:
	var out: Dictionary = {}
	if not _simr.towers.has(cell):
		return out
	var id: String = String(_simr.towers[cell]["id"])
	var spec: Dictionary = _simr.UPGRADE_THRESHOLDS.get(id, {})
	for stat in _simr._track_ids(id):
		var lvl: int = _simr._track_level(cell, stat)
		var target: int = int(spec.get(stat, 0))
		var max_level: int = target if target > 0 else _simr.MAX_TRACK_LEVEL
		var cost: int = -1 if lvl >= max_level else _simr._stat_cost(id, stat, lvl)
		var row: Dictionary = {"level": lvl, "cost": cost, "target": target}
		if not _simr.ExpeditionRules.allows_upgrade(_simr.battle_context, stat):
			row["locked"] = true
			row["reason"] = "Забвение: дальность закрыта"
			row["cost"] = -1
		_simr._preview_row(row, cell, id, stat, lvl, max_level)
		out[stat] = row
	return out


## Fill `row` with current/next/unit. `next` is omitted at the row maximum (there is
## nothing left to compare against) while `current` stays. A stat whose real mechanic
## the preview cannot reproduce gets NO values at all: an empty arrow is honest, an
## invented number is not.
static func _preview_row(_simr, row: Dictionary, cell: Vector2i, id: String, stat: String, lvl: int, max_level: int) -> void:
	var cur: Dictionary = _simr._stat_value(cell, id, stat, lvl)
	if cur.is_empty():
		return
	row["current"] = cur["value"]
	row["unit"] = cur["unit"]
	if lvl >= max_level:
		return
	var nxt: Dictionary = _simr._stat_value(cell, id, stat, lvl + 1)
	if not nxt.is_empty():
		row["next"] = nxt["value"]


## The real magnitude one row produces at `level`, as {value, unit} — or {} when the
## stat is not a plain number this module can be asked for. Rows whose formula lives
## in the effects module (transmute's production interval, the AURA strength and
## radius curves of slow/haste/collector) are left WITHOUT a number on purpose:
## reproducing them here would duplicate a formula, and a copy drifts.
static func _stat_value(_simr, cell: Vector2i, id: String, stat: String, level: int) -> Dictionary:
	match stat:
		"damage":
			return _simr._damage_row_value(id, level)
		"rate":
			# A continuous attack (the laser beam) has no interval: it is reported as
			# absent rather than as a misleading 0 s.
			var interval: float = _simr._interval_for(cell, id, level)
			if interval <= 0.0:
				return {}
			return {"value": interval, "unit": "с"}
		"range":
			if float(_simr.TYPES.get(id, {}).get("range", 0.0)) <= 0.0:
				return {}
			return {"value": _simr._range_at(id, level) + _simr._expander_bonus(cell), "unit": "кл."}
	return {}


## DAMAGE row magnitude. The row's growth curve is always _dmg_mult, but what it
## scales differs per type — direct damage, a zone's DPS, a mine blast, the
## expander's radius grant — so the base comes from the same constant combat
## multiplies. A damage row that scales neither damage nor radius (aura strength,
## production) returns {} and stays without a number.
static func _damage_row_value(_simr, id: String, level: int) -> Dictionary:
	match id:
		"fire":
			return {"value": _simr.Effects.DPS_FIRE * _simr._dmg_mult(level), "unit": "урон/с"}
		"roots":
			return {"value": _simr.Effects.DPS_ROOTS * _simr._dmg_mult(level), "unit": "урон/с"}
		"seeds":
			return {"value": _simr.Effects.MINE_BLAST * _simr._dmg_mult(level), "unit": "урон"}
		"expander":
			# Its DAMAGE row only widens the host: EXPANDER_BONUS cells per level.
			return {"value": _simr.EXPANDER_BONUS * float(level), "unit": "кл."}
	if not _simr._attack_profile(id).has("damage"):
		return {}
	# The laser is a continuous beam, so its damage figure is already per second.
	return {"value": _simr._damage_at(id, level), "unit": "урон/с" if id == "laser" else "урон"}


## Advance one independent row. Returns false (and sets last_error) when the row does
## not apply to this type, the row is maxed, or material is short.
static func upgrade_stat(_simr, cell: Vector2i, stat: String) -> bool:
	_simr.last_error = ""
	if not _simr.ExpeditionRules.allows_upgrade(_simr.battle_context, stat):
		_simr.last_error = "Забвение: нельзя улучшать дальность"
		return false
	if not _simr.towers.has(cell):
		_simr.last_error = "Башня не найдена"
		return false
	var id: String = String(_simr.towers[cell]["id"])
	if not _simr._track_ids(id).has(stat):
		_simr.last_error = "Параметр недоступен для этой башни"
		return false
	var target: int = int((_simr.UPGRADE_THRESHOLDS.get(id, {}) as Dictionary).get(stat, 0))
	var max_level: int = target if target > 0 else _simr.MAX_TRACK_LEVEL
	var lvl: int = _simr._track_level(cell, stat)
	if lvl >= max_level:
		_simr.last_error = "Максимальный уровень параметра"
		return false
	var cost: int = _simr._stat_cost(id, stat, lvl)
	if _simr.material < cost:
		_simr.last_error = "Недостаточно материала"
		return false
	_simr.material -= cost
	_simr._set_track(cell, stat, lvl + 1)
	# Keep the legacy group level = the HIGHEST row across all tracks (so recipe III
	# stays reachable with an equivalent investment through the new rows, and raising
	# a lower row never lowers the group level).
	var top: int = _simr.TRACK_START
	for st in _simr._track_ids(id):
		top = maxi(top, _simr._track_level(cell, st))
	_simr.towers[cell]["level"] = clampi(mini(_simr.MAX_LEVEL, top), 1, _simr.MAX_LEVEL)
	_simr._invest[cell] = int(_simr._invest.get(cell, int(_simr.TYPES[id]["cost"]))) + cost
	_simr.revision += 1
	return true


# Build a complete list of purchases before charging anything. A support
# tower can reach III via any single row, so compare remaining prices.
static func talent_plan(_simr, c: Vector2i) -> Dictionary:
	if not _simr.towers.has(c) or _simr.special_ready(c):
		return {}
	var id: String = _simr.towers[c].id
	var requirements: Dictionary = _simr.Talents.DATA[id][1]
	var choices = [requirements]
	if requirements.is_empty():
		choices.clear()
		for stat in _simr._track_ids(id):
			choices.append({stat:3})
		if choices.is_empty():
			choices.append({"":3})
	var best = {}
	for req in choices:
		if req.has("range") and not _simr.ExpeditionRules.allows_upgrade(_simr.battle_context, "range"):
			continue # A package requiring a forbidden stat is never a fallback purchase.
		var steps = []
		var cost = 0
		for stat in req:
			var current: int = _simr.towers[c].level if stat=="" else _simr._track_level(c,stat)
			for level in range(current,req[stat]):
				steps.append(stat)
				if stat=="":
					cost += roundi(_simr.TYPES[id].cost*_simr.UPGRADE_COST[level+1])
				else:
					cost += _simr._stat_cost(id,stat,level)
		if best.is_empty() or cost < best.cost:
			best = {"cost":cost,"steps":steps}
	return best

static func learn_talent(_simr, c: Vector2i) -> bool:
	var plan = _simr.talent_plan(c)
	if plan.is_empty() or _simr.phase in ["win","loss"]:
		return false
	if _simr.material < plan.cost:
		_simr.last_error = "Недостаточно материала"
		return false
	for stat in plan.steps:
		if not (_simr.upgrade(c) if stat=="" else _simr.upgrade_stat(c,stat)):
			return false
	return _simr.special_ready(c)

static func special_ready(_simr, cell: Vector2i) -> bool:
	return _simr.towers.has(cell) and _simr.Talents.unlocked(_simr,cell)



## Real combat damage for a tower (used by the attack loops and the track tests).
static func _tower_damage(_simr, cell: Vector2i) -> float:
	if not _simr.towers.has(cell):
		return 0.0
	return _simr._damage_at(String(_simr.towers[cell]["id"]), _simr._track_level(cell, "damage"))


## Real cooldown (seconds) for a tower, honouring the rate row.
static func _tower_cooldown(_simr, cell: Vector2i) -> float:
	if not _simr.towers.has(cell):
		return 0.0
	return _simr._interval_at(String(_simr.towers[cell]["id"]), _simr._track_level(cell, "rate"))


## The attack profile (damage/cooldown) a type really fires with: M1 towers live in
## BASE_ATTACK, the twelve M2 towers in the catalog. Empty for a pure support id.
static func _attack_profile(_simr, id: String) -> Dictionary:
	if _simr.BASE_ATTACK.has(id):
		return _simr.BASE_ATTACK[id]
	if _simr.Cat.ATTACK.has(id):
		return _simr.Cat.ATTACK[id]
	return {}


## Damage (or DPS, for a continuous attack) one attack of `id` carries at a given
## DAMAGE row level. Single source for combat, the effects module and the preview.
static func _damage_at(_simr, id: String, level: int) -> float:
	return float(_simr._attack_profile(id).get("damage", 0.0)) * _simr._dmg_mult(level)


## Interval between attacks at a given RATE row level, before the haste aura. A
## continuous attack (the laser beam) has no interval and reports 0.0.
static func _interval_at(_simr, id: String, level: int) -> float:
	return float(_simr._attack_profile(id).get("cooldown", 0.0)) * _simr._cd_mult(level)


## Interval at a given RATE row level with the haste aura applied. The aura depends
## on the haste towers around the cell, not on this row's level, so a forecast can
## reuse it for the next level unchanged.
static func _interval_for(_simr, cell: Vector2i, id: String, level: int) -> float:
	return _simr._interval_at(id, level) / _simr._fx.rate(_simr, cell)


## The interval this tower uses right now — exactly what the attack loops consume.
static func _tower_interval(_simr, cell: Vector2i) -> float:
	if not _simr.towers.has(cell):
		return 0.0
	return _simr._interval_for(cell, String(_simr.towers[cell]["id"]), _simr._track_level(cell, "rate"))

static func _track_level(_simr, cell: Vector2i, stat: String) -> int:
	var t: Dictionary = _simr.towers.get(cell, {})
	var track: Dictionary = t.get("track", {})
	return clampi(int(track.get(stat, _simr.TRACK_START)), _simr.TRACK_START, _simr.MAX_TRACK_LEVEL)

static func _set_track(_simr, cell: Vector2i, stat: String, value: int) -> void:
	if not _simr.towers.has(cell):
		return
	var t: Dictionary = _simr.towers[cell]
	if not t.has("track"):
		t["track"] = {}
	t["track"][stat] = clampi(value, _simr.TRACK_START, _simr.MAX_TRACK_LEVEL)


## Sync every applicable row to the tower's (legacy) group level.
static func _recompute_tracks(_simr, cell: Vector2i) -> void:
	if not _simr.towers.has(cell):
		return
	var id: String = String(_simr.towers[cell]["id"])
	var lvl: int = clampi(int(_simr.towers[cell]["level"]), 1, _simr.MAX_LEVEL)
	var track: Dictionary = {}
	for stat in _simr._track_ids(id):
		track[stat] = lvl
	_simr.towers[cell]["track"] = track


## Per-step cost of raising `stat` from `lvl`. Deterministic, monotonic, positive.
static func _stat_cost(_simr, id: String, stat: String, lvl: int) -> int:
	var base: int = int(_simr.TYPES[id]["cost"])
	var weight: float = {"rate": 0.7, "damage": 0.8, "range": 0.6}.get(stat, 0.7)
	# Keep the opening prices, then flatten the cost of completing a group.
	var cost_level = float(lvl)
	if stat == "damage" and _simr.ATTACKERS.has(id) and lvl > 3:
		cost_level = 3.0 + (lvl - 3) * 0.28
	return maxi(1, int(round(float(base) * weight * pow(cost_level, 0.6))))


## Fallback invested-material reconstruction for a record without a stored `invest`
## field: the build cost plus every paid row step up to each row's level.
static func _invest_for(_simr, rec: Dictionary) -> int:
	var id: String = String(rec.get("id", ""))
	if not _simr.TYPES.has(id):
		return 0
	var total: int = int(_simr.TYPES[id]["cost"])
	var track: Dictionary = rec.get("track", {})
	for stat in track:
		var lvl: int = clampi(int(track[stat]), _simr.TRACK_START, _simr.MAX_TRACK_LEVEL)
		for l in range(_simr.TRACK_START, lvl):
			total += _simr._stat_cost(id, String(stat), l)
	return total

static func sell_value(_simr, cell: Vector2i) -> int:
	if not _simr.towers.has(cell):
		return 0
	var invested: int = int(_simr._invest.get(cell, int(_simr.TYPES[_simr.towers[cell]["id"]]["cost"])))
	return int(round(float(invested) * _simr.SELL_RATIO))

static func sell_error(_simr, cell: Vector2i) -> String:
	if not _simr.towers.has(cell):
		return "Башня не найдена"
	if not _simr.ExpeditionRules.allows_sell(_simr.battle_context):
		return "Неотвратимость: продажа запрещена"
	return ""

static func sell(_simr, cell: Vector2i) -> bool:
	_simr.last_error = _simr.sell_error(cell)
	if _simr.last_error != "":
		return false
	var t: Dictionary = _simr.towers[cell]
	var host: Vector2i = t["host"]
	if host != _simr.SENTINEL and _simr.towers.has(host):
		(_simr.towers[host]["mods"] as Array).erase(cell)
	for m in t["mods"]:
		if _simr.towers.has(m):
			# Deterministic host-sale outcome: any hosted modifier is FREED (host
			# sentinel) and becomes auto-eligible again (opt-out cleared).
			_simr.towers[m]["host"] = _simr.SENTINEL
			_simr._no_auto.erase(m)
	_simr.material += _simr.sell_value(cell)
	_simr.towers.erase(cell)
	_simr._invest.erase(cell)
	_simr._cd.erase(cell)
	_simr._ramp.erase(cell)
	_simr._no_auto.erase(cell)
	_simr.revision += 1
	return true


# ---------------------------------------------------------------- queries
static func tower_range(_simr, cell: Vector2i) -> float:
	if not _simr.towers.has(cell):
		return 0.0
	return _simr._range_at(String(_simr.towers[cell]["id"]), _simr._track_level(cell, "range")) + _simr._expander_bonus(cell)


## Radius a type's RANGE row reaches at `level`, before any modifier bonus.
static func _range_at(_simr, id: String, level: int) -> float:
	return float(_simr.TYPES[id]["range"]) * _simr._range_mult(level)


## Total radius every expander attached to `cell` grants (its own DAMAGE row).
static func _expander_bonus(_simr, cell: Vector2i) -> float:
	if not _simr.towers.has(cell):
		return 0.0
	var bonus: float = 0.0
	for m in _simr.towers[cell]["mods"]:
		if _simr.towers.has(m) and String(_simr.towers[m]["id"]) == "expander":
			bonus += _simr.EXPANDER_BONUS * float(_simr._track_level(m, "damage"))
	return bonus

## Independent-track growth. Levels 1..3 reproduce the exact legacy level curves, so
## a legacy group upgrade (which syncs all tracks) yields the old combat numbers; the
## curves extend beyond 3 but stay bounded (no degenerate rate-of-fire battery, and
## continuous laser / zones / mines stay within the caps).
static func _dmg_mult(_simr, level: int) -> float:
	var L: int = clampi(level, 1, _simr.MAX_TRACK_LEVEL)
	if L <= 3:
		return [1.0, 1.0, 1.5, 2.2][L]
	return minf(_simr.DMG_CAP, 2.2 + float(L - 3) * _simr.DMG_STEP)

static func _range_mult(_simr, level: int) -> float:
	var L: int = clampi(level, 1, _simr.MAX_TRACK_LEVEL)
	if L <= 3:
		return [1.0, 1.0, 1.15, 1.3][L]
	return minf(_simr.RANGE_CAP, 1.3 + float(L - 3) * _simr.RANGE_STEP)

static func _cd_mult(_simr, level: int) -> float:
	var L: int = clampi(level, 1, _simr.MAX_TRACK_LEVEL)
	if L <= 3:
		return [1.0, 1.0, 0.85, 0.7][L]
	return maxf(_simr.CD_FLOOR, 0.7 - float(L - 3) * _simr.RATE_STEP)

static func _slow_mult(_simr, level: int) -> float:
	var L: int = clampi(level, 1, _simr.MAX_TRACK_LEVEL)
	if L <= 3:
		return [1.0, 1.0, 1.25, 1.5][L]
	return minf(2.2, 1.5 + float(L - 3) * 0.04)
