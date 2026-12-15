extends RefCounted
# generated module: effects_attack.gd

# ---------------------------------------------------------------- attack
static func attack(_fxr, s, cell: Vector2i, targets: Array, dt: float) -> void:
	if not s.towers.has(cell):
		return
	var id: String = String(s.towers[cell]["id"])
	if not _fxr.Cat.ATTACK.has(id):
		return
	var atk: Dictionary = _fxr.Cat.ATTACK[id]
	var dmg: float = _fxr._dmg_for(s, cell, float(atk["damage"]))
	match id:
		"rocket":
			_fxr._attack_rocket(s, cell, targets, dmg)
		"curse":
			for e in targets:
				s._damage(e,dmg)
				e.debt = e.get("debt",0.0)+dmg*6.0+_fxr.Roles.armour(e,0.14)
				e.doom = 0.45
				_fxr.on_hit(s, cell, e, dmg)
				_fxr._emit(s, s._center(cell), s._e_pos(e), "curse")
		"fire":
			_fxr._attack_fire(s, cell, targets)
		"cold":
			for e in targets:
				s._damage(e, dmg)
				if s.has_method("try_combo"):
					_fxr.Roles.frost(s,cell,e,dmg)
				_fxr.on_hit(s, cell, e, dmg)
				_fxr._emit(s, s._center(cell), s._e_pos(e), "cold")
		"electric":
			for e in targets:
				s._damage(e, dmg)
				if s.has_method("try_combo"):
					_fxr.Roles.electric(s,e,dmg)
				_fxr.on_hit(s, cell, e, dmg)
				_fxr._emit(s, s._center(cell), s._e_pos(e), "electric")
		"roots":
			_fxr._attack_roots(s, cell, targets)
		"seeds":
			_fxr._attack_seeds(s, cell, targets)

static func _attack_rocket(_fxr, s, cell: Vector2i, targets: Array, dmg: float) -> void:
	if targets.is_empty():
		return
	var hit: Vector2 = s._e_pos(targets[0])
	_fxr._emit(s, s._center(cell), hit, "rocket", _fxr.Cat.SPLASH_RADIUS)
	for e in s.enemies:
		if float(e.get("hp", 0.0)) <= 0.0:
			continue
		if hit.distance_to(s._e_pos(e)) <= _fxr.Cat.SPLASH_RADIUS:
			# Reinforced nose on upgraded rockets. Splash keeps its base power.
			var impact = dmg
			if e.id==targets[0].id and s.has_method("try_combo"):
				impact += smoothstep(12,18,dmg)*(dmg*0.85+_fxr.Roles.armour(e,0.085))
			s._damage(e, impact)
			_fxr.on_hit(s, cell, e, impact)

static func _attack_fire(_fxr, s, cell: Vector2i, targets: Array) -> void:
	if targets.is_empty():
		return
	var pos: Vector2 = s._e_pos(targets[0])
	var radius: float = _fxr._radius_for(s, cell, _fxr.RADIUS_FIRE)
	_fxr._emit(s, s._center(cell), pos, "fire", radius)
	# Zone strength follows the tower's damage row (real parameter change, not UI).
	_fxr._add_zone(pos, radius, _fxr._dmg_for(s, cell, _fxr.DPS_FIRE), _fxr.LIFE_FIRE, cell)

static func _attack_roots(_fxr, s, cell: Vector2i, _targets: Array) -> void:
	# Base roots ability (GDD §5.5): a plain damage zone around the tower.
	# The recipe tagging lives on the SEEDS leader (see _tick_mines), not here.
	var radius: float = _fxr._radius_for(s, cell, _fxr.RADIUS_ROOTS)
	_fxr._emit(s, s._center(cell), s._center(cell), "roots", radius)
	_fxr._add_zone(s._center(cell), radius, _fxr._dmg_for(s, cell, _fxr.DPS_ROOTS), _fxr.LIFE_ROOTS, cell, false, true)

static func _attack_seeds(_fxr, s, cell: Vector2i, _targets: Array) -> void:
	if _fxr.mines.size() >= _fxr.MAX_MINES:
		return
	var target_cell = _fxr._nearest_path_cell(s, cell)
	if target_cell == Vector2i(-1, -1):
		return
	# Remember the planting tower so a trigger can consult recipe_active(cell).
	var spot: Vector2 = s._center(target_cell)
	# Mine blast strength follows the tower's damage row.
	_fxr.mines.append({"pos": spot, "ttl": _fxr.MINE_LIFE, "damage": _fxr._dmg_for(s, cell, _fxr.MINE_BLAST), "cell": cell})
	_fxr._emit(s, s._center(cell), spot, "seeds")

# Damage multiplier of a tower's DAMAGE row. Prefers the integrator's real-track
# hook (sim._tower_damage) so 1.1 independent upgrades change actual combat; falls
# back to the legacy level curve for isolated hosts (no _tower_damage method).
static func _dmg_mult_for(_fxr, s, cell: Vector2i) -> float:
	var id: String = String(s.towers[cell]["id"])
	var base: float = float(_fxr.Cat.ATTACK[id]["damage"]) if _fxr.Cat.ATTACK.has(id) else 1.0
	if s.has_method("_tower_damage") and base > 0.0:
		return float(s._tower_damage(cell)) / base
	return float(_fxr._LEVEL_MULT[clampi(int(s.towers[cell].get("level", 1)), 1, 3)])


## Scale a base damage/DPS constant by the tower's damage row.
static func _dmg_for(_fxr, s, cell: Vector2i, base: float) -> float:
	return base * _fxr._dmg_mult_for(s, cell)


## A tower's effect-strength level for a track, preferring the integrator's real
## track hook and falling back to the legacy group level for isolated hosts.
## Damage-row scale for non-attack effects; 1.0 when the integrator has no hook.
static func _dmg_scale(_fxr, s, cell: Vector2i) -> float:
	if s.has_method("_dmg_mult"):
		return float(s._dmg_mult(_fxr._effect_level(s, cell, "damage")))
	return 1.0

static func _effect_level(_fxr, s, cell: Vector2i, stat: String) -> int:
	if s.has_method("_track_level"):
		return int(s._track_level(cell, stat))
	return clampi(int(s.towers[cell].get("level", 1)), 1, 3)


## Scale a base effect radius by a tower's real range row (level 1 -> ratio 1.0).
static func _radius_for(_fxr, s, cell: Vector2i, base: float) -> float:
	if not s.has_method("tower_range"):
		return base
	var id: String = String(s.towers[cell]["id"])
	var br: float = float(_fxr.Cat.TYPES[id]["range"]) if _fxr.Cat.TYPES.has(id) else 0.0
	if br <= 0.0:
		return base
	var real: float = float(s.tower_range(cell))
	if real <= 0.0:
		return base
	return base * maxf(0.5, real / br)


# ---------------------------------------------------------------- on_hit
static func on_hit(_fxr, s, cell: Vector2i, e: Dictionary, amount: float) -> void:
	if not s.towers.has(cell):
		return
	var id: String = String(s.towers[cell]["id"])
	# Consume statuses already on the target on ANY hit (direct hit). Consumption
	# is bounded by the status pool, which additions below keep capped/throttled.
	if float(e.get("frost", 0.0)) > 0.0:
		if id in ["turret","laser","rocket","tentacles","electric"] and e.get("fracture",0)>0 and s.has_method("try_combo"):
			_fxr.Roles.shatter(s,e,6.0+float(e.frost))
			e.fracture = 0
		s._damage(e, minf(float(e["frost"]), _fxr.FROST_MAX))
		e["frost"] = 0.0
	if float(e.get("charge", 0.0)) > 0.0:
		s._damage(e, float(e["charge"]))
		e["charge"] = 0.0
		e.discharged = true
	# «Резонансный лазер» (§6.2): an irradiated target that has gone through a loop
	# detonates as an amplified electric charge on the next laser hit. The mark is
	# consumed so a re-pass cannot chain; the charge is capped for the same reason.
	if id == "laser" and _fxr._resonance_active(s, cell):
		if float(e.get("res_mark", 0.0)) > 0.0 and int(e.get("td_count", 0)) > 0:
			e["charge"] = minf(float(e.get("charge", 0.0)) + _fxr.RESONANCE_CHARGE, _fxr.RESONANCE_CHARGE_CAP)
			e["res_mark"] = 0.0
			_fxr._emit(s, s._center(cell), s._e_pos(e), "resonance")
		else:
			e["res_mark"] = _fxr.RESONANCE_MARK_LIFE
	# Poison (M1 status, retained in sim's pool). A poison tower, or any attacker
	# hosting a poison modifier, applies poison on EVERY actual hit — direct, zone
	# or mine — so attaching poison to a new attacker is never inert. Applied
	# unconditionally (not under the flat-status throttle) to mirror the M1 path;
	# the pool is capped by sim (`POISON_MAX`), so sustained hits stay bounded.
	var poisoned_before: float = float(e.get("poison", 0.0))
	var venom: bool = id == "poison" or s._has_mod(cell, "poison")
	if venom:
		if s.has_method("_apply_poison"):
			s._apply_poison(e)
	# «Едкая связь» (S1): the refill on an already poisoned target is wasted (the
	# pool is full), so a carrier's hit converts it into a bounded burst. Skipped
	# for the native poison tower itself, so solo poison stays exactly as before.
	if id != "poison" and poisoned_before > 0.0 and venom \
			and _fxr._claim(cell,e,true):
		var burst: float = minf(_fxr.POISON_SYNERGY_CAP, minf(poisoned_before, _fxr.POISON_REF_CAP) * _fxr.POISON_SYNERGY_RATIO)
		s._damage(e, burst)
		_fxr._emit(s, s._center(cell), s._e_pos(e), "poison")
	# Flat status ADDITIONS are throttled at source/target: a beam/pulse firing
	# every frame must not stack charge/frost/curse per frame (GDD §4.4).
	if _fxr._claim(cell,e,false):
		# Direct status of the hitting tower.
		if id == "cold":
			e["frost"] = minf(float(e.get("frost", 0.0)) + _fxr.FROST_BONUS, _fxr.FROST_MAX)
		# Modifiers registered on the host.
		if id == "curse" or s._has_mod(cell, "curse"):
			e["curse"] = minf(float(e.get("curse", 0.0)) + _fxr.CURSE_TIME, _fxr.CURSE_MAX)
			if e.get("doom",0)<=0:
				e.doom = 1.0
				e.debt = 1.0+amount*0.46
		if s._has_mod(cell, "cold"):
			e["frost"] = minf(float(e.get("frost", 0.0)) + _fxr.FROST_BONUS, _fxr.FROST_MAX)
		# 1.1 Fire modifier: the host's hit adds bounded BURNING.
		if s._has_mod(cell, "fire"):
			e["burn"] = minf(float(e.get("burn", 0.0)) + _fxr.BURN_TIME, _fxr.BURN_MAX)
		# Electric charge (GDD §5.3 + 1.1): a hit charges AT MOST ONCE. The hit's
		# own electric source — an electric tower, OR a host carrying an electric
		# modifier — charges directly; only when the hit has no electric source of
		# its own does a nearby electric tower's AURA charge it. This prevents the
		# same source being counted twice on the same hit (no double electric).
		var own_electric: bool = (id == "electric") or s._has_mod(cell, "electric")
		if own_electric:
			e["charge"] = minf(float(e.get("charge", 0.0)) + _fxr.CHARGE_STEP, _fxr.CHARGE_CAP)
		elif _fxr._near_electric(s, cell):
			e["charge"] = minf(float(e.get("charge", 0.0)) + _fxr.CHARGE_STEP, _fxr.CHARGE_CAP)
	# Damage transfer is proportional to `amount`, so it stays bounded per frame.
	if s._has_mod(cell, "link"):
		_fxr._link_transfer(s, cell, e, amount)

static func _near_electric(_fxr, s, cell: Vector2i) -> bool:
	var origin: Vector2 = s._center(cell)
	for other in s.towers:
		if String(s.towers[other]["id"]) != "electric":
			continue
		if origin.distance_to(s._center(other)) <= _fxr.ELECTRIC_AURA:
			return true
	return false


# Each source has its own timer, even when 10 zones overlap 80 targets.
# Never reset unrelated cooldowns at a capacity boundary.
static func _claim(_fxr, cell: Vector2i, e: Dictionary, poison: bool) -> bool:
	var uid = int(e.get("id",-1))
	if not _fxr._hit_stamp.has(uid):
		if _fxr._hit_stamp.size()>=_fxr.MAX_HIT_STAMPS:
			_fxr._hit_stamp.erase(_fxr._hit_stamp.keys()[0])
		_fxr._hit_stamp[uid] = {}
	var hits: Dictionary = _fxr._hit_stamp[uid]
	var key = (cell.x << 32) | (cell.y & 0xffffffff)
	if poison:
		key = ~key
	if _fxr._clock < float(hits.get(key,-1.0)):
		return false
	hits[key] = _fxr._clock + (_fxr.POISON_SYNERGY_INTERVAL if poison else _fxr.ON_HIT_MIN_INTERVAL)
	return true

static func _link_transfer(_fxr, s, cell: Vector2i, source: Dictionary, amount: float) -> void:
	# Damage up to LINK_TARGETS nearest other enemies; direct damage only
	# (no on_hit recursion) so the transfer cannot loop (GDD §5.2).
	var others: Array = []
	for e in s.enemies:
		if e["id"] == source["id"] or float(e.get("hp", 0.0)) <= 0.0:
			continue
		others.append(e)
	others.sort_custom(func(a, b) -> bool:
		var da: float = absf(float(a["progress"]) - float(source["progress"]))
		var db: float = absf(float(b["progress"]) - float(source["progress"]))
		if is_equal_approx(da, db):
			return int(a["id"]) < int(b["id"])
		return da < db)
	# Transfer share scales with the host's DAMAGE row (level 1 == base ratio).
	var share: float = amount * _fxr.LINK_RATIO * _fxr._dmg_scale(s, cell)
	var count: int = mini(_fxr.LINK_TARGETS, others.size())
	for i in range(count):
		s._damage(others[i], share)


# ---------------------------------------------------------------- rate
static func rate(_fxr, s, cell: Vector2i) -> float:
	var bonus: float = 0.0
	if not s.towers.has(cell):
		return 1.0
	var origin: Vector2 = s._center(cell)
	for other in s.towers:
		if String(s.towers[other]["id"]) != "haste":
			continue
		# Aura reach follows the haste tower's RANGE row (level 1 == base radius).
		var reach: float = _fxr.HASTE_RADIUS
		if s.has_method("tower_range"):
			reach = float(s.tower_range(other))
		if origin.distance_to(s._center(other)) <= reach:
			# Haste strength scales with its DAMAGE row (effect strength) when the
			# integrator exposes the track hook; falls back to the legacy level.
			var lvl: int = _fxr._effect_level(s, other, "damage")
			bonus = maxf(bonus, _fxr.HASTE_STEP * float(lvl))
	return 1.0 + minf(bonus, _fxr.HASTE_MAX)


# ---------------------------------------------------------------- reward
static func bonus_reward(_fxr, s, e: Dictionary) -> int:
	var extra: int = 0
	var pos: Vector2 = s._e_pos(e)
	# Collector aura: kill inside a collector's zone (radius follows its RANGE row).
	if _fxr._collect_total < _fxr.COLLECTOR_WAVE_CAP:
		for cell in s.towers:
			if String(s.towers[cell]["id"]) != "collector":
				continue
			var reach: float = float(_fxr.Cat.TYPES["collector"]["range"])
			if s.has_method("tower_range"):
				reach = float(s.tower_range(cell))
			if s._center(cell).distance_to(pos) <= reach:
				# Bonus scales with the collector's DAMAGE row (effect strength).
				var give: int = int(round(float(_fxr.COLLECTOR_BONUS) * _fxr._dmg_scale(s, cell)))
				give = mini(give, _fxr.COLLECTOR_WAVE_CAP - _fxr._collect_total)
				if give <= 0:
					continue
				extra += give
				_fxr._collect_total += give
				if _fxr._collect_total >= _fxr.COLLECTOR_WAVE_CAP:
					break
	# «Корни-сборщики» recipe bonus (capped, and only while still active).
	var rc: int = int(e.get("rc", 0))
	if rc > 0 and _fxr._recipe_awarded < _fxr.RECIPE_WAVE_CAP:
		var rcell: Vector2i = e.get("rc_cell", _fxr.SENTINEL)
		if _fxr._recipe_active_cell(s, rcell):
			var give: int = mini(rc, _fxr.RECIPE_WAVE_CAP - _fxr._recipe_awarded)
			extra += give
			_fxr._recipe_awarded += give
	# Always clear the tag so a deactivated recipe leaves no ghost bonus behind.
	e.erase("rc")
	e.erase("rc_cell")
	return extra


# ---------------------------------------------------------------- helpers
## Recipe gate: only true when `recipe_active` exists (board_rules/sim) and the
## leader cell is real. A missing method degrades to "no recipe" (safe fallback).
static func _recipe_active_cell(_fxr, s, cell: Vector2i) -> bool:
	if cell == _fxr.SENTINEL:
		return false
	if not s.has_method("recipe_active"):
		return false
	return bool(s.recipe_active(cell))


## True when the resonance-laser recipe is active AND led by the laser `cell`.
static func _resonance_active(_fxr, s, cell: Vector2i) -> bool:
	if not s.has_method("recipe_active"):
		return false
	if not s.towers.has(cell):
		return false
	if String(s.towers[cell]["id"]) != "laser":
		return false
	return bool(s.recipe_active(cell))


## Emit one render event through the sim's public shots contract. Degrades to a
## no-op when the host sim does not expose it (unit doubles / older hosts), so
## the effects module never hard-depends on the event channel.
static func _emit(_fxr, s, from: Vector2, to: Vector2, kind: String, radius: float) -> void:
	if s.has_method("_emit_shot"):
		s._emit_shot(from, to, kind, radius)

static func _nearest_path_cell(_fxr, s, cell: Vector2i) -> Vector2i:
	var best = Vector2i(-1, -1)
	var best_d: float = INF
	var origin: Vector2 = s._center(cell)
	var reach: float = maxf(float(_fxr.Cat.TYPES["seeds"]["range"]), 2.5)
	for pc in s.path:
		var d: float = origin.distance_to(s._center(pc))
		if d <= reach and d < best_d:
			best_d = d
			best = pc
	return best
