extends RefCounted

# ---------------------------------------------------------------- attack
static func attack(effects, s, cell: Vector2i, targets: Array, dt: float) -> void:
	if not s.towers.has(cell):
		return
	var id: String = String(s.towers[cell]["id"])
	if not effects.Cat.ATTACK.has(id):
		return
	var atk: Dictionary = effects.Cat.ATTACK[id]
	var dmg: float = _dmg_for(effects, s, cell, float(atk["damage"]))
	match id:
		"rocket":
			_attack_rocket(effects, s, cell, targets, dmg)
		"curse":
			for e in targets:
				s._damage(e,dmg)
				e.debt = e.get("debt",0.0)+dmg*6.0+effects.Roles.armour(e,0.14)
				e.doom = 0.45
				on_hit(effects, s, cell, e, dmg)
				effects._emit(s, s._center(cell), s._e_pos(e), "curse")
		"fire":
			_attack_fire(effects, s, cell, targets)
		"cold":
			for e in targets:
				var insulated: bool=e.has("cracked") and not e.has("exposed")
				if insulated:
					s._damage(e,dmg*0.25)
					effects._emit(s,s._center(cell),s._e_pos(e),"cold")
					continue
				s._damage(e, dmg)
				if s.has_method("try_combo"):
					effects.Roles.frost(s,cell,e,dmg)
				on_hit(effects, s, cell, e, dmg)
				effects._emit(s, s._center(cell), s._e_pos(e), "cold")
		"electric":
			for e in targets:
				s._damage(e, dmg)
				if s.has_method("try_combo"):
					if "charge" in s.memory.known:
						s.memory.world.currents.conduct(s,e,cell)
					effects.Roles.electric(s,e,dmg)
				on_hit(effects, s, cell, e, dmg)
				effects._emit(s, s._center(cell), s._e_pos(e), "electric")
		"roots":
			_attack_roots(effects, s, cell, targets)
		"seeds":
			_attack_seeds(effects, s, cell, targets)

static func _attack_rocket(effects, s, cell: Vector2i, targets: Array, dmg: float) -> void:
	if targets.is_empty():
		return
	var hit: Vector2 = s._e_pos(targets[0])
	_emit(effects, s, s._center(cell), hit, "rocket", effects.Cat.SPLASH_RADIUS)
	for e in s.enemies:
		if float(e.get("hp", 0.0)) <= 0.0:
			continue
		if hit.distance_to(s._e_pos(e)) <= effects.Cat.SPLASH_RADIUS:
			# Reinforced nose on upgraded rockets. Splash keeps its base power.
			var impact = dmg
			if e.id==targets[0].id and s.has_method("try_combo"):
				impact += smoothstep(12,18,dmg)*(dmg*0.85+effects.Roles.armour(e,0.085))
			if e.has("resonance"): impact=effects.Roles.repeated(s,e,"rocket",impact)
			s._damage(e, impact)
			on_hit(effects, s, cell, e, impact)

static func _attack_fire(effects, s, cell: Vector2i, targets: Array) -> void:
	if targets.is_empty():
		return
	var pos: Vector2 = s._e_pos(targets[0])
	var radius: float = _radius_for(effects, s, cell, effects.RADIUS_FIRE)
	_emit(effects, s, s._center(cell), pos, "fire", radius)
	# Zone strength follows the tower's damage row (real parameter change, not UI).
	effects._add_zone(pos, radius, _dmg_for(effects, s, cell, effects.DPS_FIRE), effects.LIFE_FIRE, cell)

static func _attack_roots(effects, s, cell: Vector2i, _targets: Array) -> void:
	# Base roots ability (GDD §5.5): a plain damage zone around the tower.
	# The recipe tagging lives on the SEEDS leader (see _tick_mines), not here.
	var radius: float = _radius_for(effects, s, cell, effects.RADIUS_ROOTS)
	_emit(effects, s, s._center(cell), s._center(cell), "roots", radius)
	effects._add_zone(s._center(cell), radius, _dmg_for(effects, s, cell, effects.DPS_ROOTS), effects.LIFE_ROOTS, cell, false, true)

static func _attack_seeds(effects, s, cell: Vector2i, _targets: Array) -> void:
	if effects.mines.size() >= effects.MAX_MINES:
		return
	var target_cell = _nearest_path_cell(effects, s, cell)
	if target_cell == Vector2i(-1, -1):
		return
	# Remember the planting tower so a trigger can consult recipe_active(cell).
	var spot: Vector2 = s._center(target_cell)
	# Mine blast strength follows the tower's damage row.
	effects.mines.append({"pos": spot, "ttl": effects.MINE_LIFE, "damage": _dmg_for(effects, s, cell, effects.MINE_BLAST), "cell": cell})
	effects._emit(s, s._center(cell), spot, "seeds")

# Damage multiplier of a tower's DAMAGE row. Prefers the integrator's real-track
# hook (sim._tower_damage) so 1.1 independent upgrades change actual combat; falls
# back to the legacy level curve for isolated hosts (no _tower_damage method).
static func _dmg_mult_for(effects, s, cell: Vector2i) -> float:
	var id: String = String(s.towers[cell]["id"])
	var base: float = float(effects.Cat.ATTACK[id]["damage"]) if effects.Cat.ATTACK.has(id) else 1.0
	if s.has_method("_tower_damage") and base > 0.0:
		return float(s._tower_damage(cell)) / base
	return float(effects._LEVEL_MULT[clampi(int(s.towers[cell].get("level", 1)), 1, 3)])

## Scale a base damage/DPS constant by the tower's damage row.
static func _dmg_for(effects, s, cell: Vector2i, base: float) -> float:
	return base * _dmg_mult_for(effects, s, cell)

## A tower's effect-strength level for a track, preferring the integrator's real
## track hook and falling back to the legacy group level for isolated hosts.
## Damage-row scale for non-attack effects; 1.0 when the integrator has no hook.
static func _dmg_scale(effects, s, cell: Vector2i) -> float:
	if s.has_method("_dmg_mult"):
		return float(s._dmg_mult(_effect_level(effects, s, cell, "damage")))
	return 1.0

static func _effect_level(effects, s, cell: Vector2i, stat: String) -> int:
	if s.has_method("_track_level"):
		return int(s._track_level(cell, stat))
	return clampi(int(s.towers[cell].get("level", 1)), 1, 3)

## Scale a base effect radius by a tower's real range row (level 1 -> ratio 1.0).
static func _radius_for(effects, s, cell: Vector2i, base: float) -> float:
	if not s.has_method("tower_range"):
		return base
	var id: String = String(s.towers[cell]["id"])
	var br: float = float(effects.Cat.TYPES[id]["range"]) if effects.Cat.TYPES.has(id) else 0.0
	if br <= 0.0:
		return base
	var real: float = float(s.tower_range(cell))
	if real <= 0.0:
		return base
	return base * maxf(0.5, real / br)

# ---------------------------------------------------------------- on_hit
const MOD_POISON := 1
const MOD_CURSE := 2
const MOD_COLD := 4
const MOD_FIRE := 8
const MOD_ELECTRIC := 16
const MOD_LINK := 32
const SHATTER_IDS := ["turret", "laser", "rocket", "tentacles", "electric"]

static func _mod_bit(id: String) -> int:
	match id:
		"poison": return MOD_POISON
		"curse": return MOD_CURSE
		"cold": return MOD_COLD
		"fire": return MOD_FIRE
		"electric": return MOD_ELECTRIC
		"link": return MOD_LINK
	return 0

static func _cell_info(effects, s, cell: Vector2i) -> Array:
	var rv: Variant = s.get("revision")
	var has_rev := rv != null
	var rev := int(rv) if has_rev else 0
	if has_rev:
		var rec_cached: Variant = effects._cell_info_cache.get(cell)
		if rec_cached != null and int(rec_cached[0]) == rev:
			return rec_cached
	var id := ""
	var bits := 0
	var towers: Dictionary = s.towers
	var flux: Dictionary = s.memory.world.currents.relays if s.has_method("adaptive") else {}
	if towers.has(cell):
		var t: Dictionary = towers[cell]
		id = String(t.get("id", ""))
		for m in t.get("mods", []):
			if towers.has(m) and not flux.has(m) and not t.has("discord") and not t.has("bound") and not towers[m].has("bound") and not towers[m].has("discord"):
				bits |= _mod_bit(String((towers[m] as Dictionary).get("id", "")))
	var near := false
	var origin: Vector2 = s._center(cell)
	for other in towers:
		if String((towers[other] as Dictionary).get("id", "")) == "electric" and not flux.has(other) and not towers[other].has("bound") and not towers[other].has("discord") and origin.distance_to(s._center(other)) <= effects.ELECTRIC_AURA:
			near = true
			break
	if towers.has(cell) and (towers[cell].has("discord") or towers[cell].has("bound")): near=false
	var out: Array = [rev, id, bits, near]
	if has_rev:
		effects._cell_info_cache[cell] = out
	return out

static func on_hit(effects, s, cell: Vector2i, e: Dictionary, amount: float) -> void:
	var info := _cell_info(effects, s, cell)
	var id: String = String(info[1])
	var bits: int = int(info[2])
	if id == "laser":
		var lasers: Variant = s.get("lasers")
		if lasers != null and lasers.active.has(cell):
			for mid in lasers.active[cell].get("mods", {}):
				bits |= _mod_bit(String(mid))
	var shatter_id: bool = id in SHATTER_IDS
	if shatter_id and s.has_method("adaptive") and "fire" in s.memory.known:
		s.memory.world.shatter(s, e)
	# Consume statuses already on the target on ANY hit (direct hit). Consumption
	# is bounded by the status pool, which additions below keep capped/throttled.
	var frost := float(e.get("frost", 0.0))
	if frost > 0.0:
		if shatter_id and e.get("fracture", 0) > 0 and s.has_method("try_combo"):
			effects.Roles.shatter(s, e, 6.0 + frost)
			e.fracture = 0
		s._damage(e, minf(frost, effects.FROST_MAX))
		e["frost"] = 0.0
	var charge := float(e.get("charge", 0.0))
	if charge > 0.0:
		s._damage(e, charge)
		e["charge"] = 0.0
		e.discharged = true
	if id == "laser" and _resonance_active(effects, s, cell):
		if float(e.get("res_mark", 0.0)) > 0.0 and int(e.get("td_count", 0)) > 0:
			e["charge"] = minf(float(e.get("charge", 0.0)) + effects.RESONANCE_CHARGE, effects.RESONANCE_CHARGE_CAP)
			e["res_mark"] = 0.0
			effects._emit(s, s._center(cell), s._e_pos(e), "resonance")
		else:
			e["res_mark"] = effects.RESONANCE_MARK_LIFE
	var poisoned_before := float(e.get("poison", 0.0))
	var venom: bool = id == "poison" or (bits & MOD_POISON) != 0
	if venom:
		if s.has_method("_apply_poison"):
			s._apply_poison(e)
	if id != "poison" and poisoned_before > 0.0 and venom and _claim(effects, cell, e, true):
		var burst: float = minf(effects.POISON_SYNERGY_CAP, minf(poisoned_before, effects.POISON_REF_CAP) * effects.POISON_SYNERGY_RATIO)
		s._damage(e, burst)
		effects._emit(s, s._center(cell), s._e_pos(e), "poison")
	if _claim(effects, cell, e, false):
		if id == "cold":
			e["frost"] = minf(float(e.get("frost", 0.0)) + effects.FROST_BONUS, effects.FROST_MAX)
		if id == "curse" or (bits & MOD_CURSE) != 0:
			e["curse"] = minf(float(e.get("curse", 0.0)) + effects.CURSE_TIME, effects.CURSE_MAX)
			if e.get("doom", 0) <= 0:
				e.doom = 1.0
				e.debt = 1.0 + amount * 0.46
		if (bits & MOD_COLD) != 0:
			e["frost"] = minf(float(e.get("frost", 0.0)) + effects.FROST_BONUS, effects.FROST_MAX)
		if (bits & MOD_FIRE) != 0:
			e["burn"] = minf(float(e.get("burn", 0.0)) + effects.BURN_TIME, effects.BURN_MAX)
		if id == "electric" or (bits & MOD_ELECTRIC) != 0:
			e["charge"] = minf(float(e.get("charge", 0.0)) + effects.CHARGE_STEP, effects.CHARGE_CAP)
		elif bool(info[3]):
			e["charge"] = minf(float(e.get("charge", 0.0)) + effects.CHARGE_STEP, effects.CHARGE_CAP)
	if (bits & MOD_LINK) != 0:
		_link_transfer(effects, s, cell, e, amount)

static func _unused_on_hit_tail(effects, s, cell: Vector2i, e: Dictionary, amount: float) -> void:
	if not s.towers.has(cell):
		return
	var id: String = String(s.towers[cell]["id"])
	if id in ["turret","laser","rocket","tentacles","electric"] and s.has_method("adaptive") and "fire" in s.memory.known:
		s.memory.world.shatter(s,e)
	# Consume statuses already on the target on ANY hit (direct hit). Consumption
	# is bounded by the status pool, which additions below keep capped/throttled.
	if float(e.get("frost", 0.0)) > 0.0:
		if id in ["turret","laser","rocket","tentacles","electric"] and e.get("fracture",0)>0 and s.has_method("try_combo"):
			effects.Roles.shatter(s,e,6.0+float(e.frost))
			e.fracture = 0
		s._damage(e, minf(float(e["frost"]), effects.FROST_MAX))
		e["frost"] = 0.0
	if float(e.get("charge", 0.0)) > 0.0:
		s._damage(e, float(e["charge"]))
		e["charge"] = 0.0
		e.discharged = true
	# «Резонансный лазер» (§6.2): an irradiated target that has gone through a loop
	# detonates as an amplified electric charge on the next laser hit. The mark is
	# consumed so a re-pass cannot chain; the charge is capped for the same reason.
	if id == "laser" and _resonance_active(effects, s, cell):
		if float(e.get("res_mark", 0.0)) > 0.0 and int(e.get("td_count", 0)) > 0:
			e["charge"] = minf(float(e.get("charge", 0.0)) + effects.RESONANCE_CHARGE, effects.RESONANCE_CHARGE_CAP)
			e["res_mark"] = 0.0
			effects._emit(s, s._center(cell), s._e_pos(e), "resonance")
		else:
			e["res_mark"] = effects.RESONANCE_MARK_LIFE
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
			and _claim(effects, cell,e,true):
		var burst: float = minf(effects.POISON_SYNERGY_CAP, minf(poisoned_before, effects.POISON_REF_CAP) * effects.POISON_SYNERGY_RATIO)
		s._damage(e, burst)
		effects._emit(s, s._center(cell), s._e_pos(e), "poison")
	# Flat status ADDITIONS are throttled at source/target: a beam/pulse firing
	# every frame must not stack charge/frost/curse per frame (GDD §4.4).
	if _claim(effects, cell,e,false):
		# Direct status of the hitting tower.
		if id == "cold":
			e["frost"] = minf(float(e.get("frost", 0.0)) + effects.FROST_BONUS, effects.FROST_MAX)
		# Modifiers registered on the host.
		if id == "curse" or s._has_mod(cell, "curse"):
			e["curse"] = minf(float(e.get("curse", 0.0)) + effects.CURSE_TIME, effects.CURSE_MAX)
			if e.get("doom",0)<=0:
				e.doom = 1.0
				e.debt = 1.0+amount*0.46
		if s._has_mod(cell, "cold"):
			e["frost"] = minf(float(e.get("frost", 0.0)) + effects.FROST_BONUS, effects.FROST_MAX)
		# 1.1 Fire modifier: the host's hit adds bounded BURNING.
		if s._has_mod(cell, "fire"):
			e["burn"] = minf(float(e.get("burn", 0.0)) + effects.BURN_TIME, effects.BURN_MAX)
		# Electric charge (GDD §5.3 + 1.1): a hit charges AT MOST ONCE. The hit's
		# own electric source — an electric tower, OR a host carrying an electric
		# modifier — charges directly; only when the hit has no electric source of
		# its own does a nearby electric tower's AURA charge it. This prevents the
		# same source being counted twice on the same hit (no double electric).
		var own_electric: bool = (id == "electric") or s._has_mod(cell, "electric")
		if own_electric:
			e["charge"] = minf(float(e.get("charge", 0.0)) + effects.CHARGE_STEP, effects.CHARGE_CAP)
		elif _near_electric(effects, s, cell):
			e["charge"] = minf(float(e.get("charge", 0.0)) + effects.CHARGE_STEP, effects.CHARGE_CAP)
	# Damage transfer is proportional to `amount`, so it stays bounded per frame.
	if s._has_mod(cell, "link"):
		_link_transfer(effects, s, cell, e, amount)

static func _near_electric(effects, s, cell: Vector2i) -> bool:
	var origin: Vector2 = s._center(cell)
	for other in s.towers:
		if String(s.towers[other]["id"]) != "electric" or (s.has_method("adaptive") and s.memory.world.currents.relays.has(other)) or s.towers[other].has("bound") or s.towers[other].has("discord") or s.towers.get(cell,{}).has("discord"):
			continue
		if origin.distance_to(s._center(other)) <= effects.ELECTRIC_AURA:
			return true
	return false

# Each source has its own timer, even when 10 zones overlap 80 targets.
# Never reset unrelated cooldowns at a capacity boundary.
static func _claim(effects, cell: Vector2i, e: Dictionary, poison: bool) -> bool:
	var uid = int(e.get("id",-1))
	if not effects._hit_stamp.has(uid):
		if effects._hit_stamp.size()>=effects.MAX_HIT_STAMPS:
			effects._hit_stamp.erase(effects._hit_stamp.keys()[0])
		effects._hit_stamp[uid] = {}
	var hits: Dictionary = effects._hit_stamp[uid]
	var key = (cell.x << 32) | (cell.y & 0xffffffff)
	if poison:
		key = ~key
	if effects._clock < float(hits.get(key,-1.0)):
		return false
	hits[key] = effects._clock + (effects.POISON_SYNERGY_INTERVAL if poison else effects.ON_HIT_MIN_INTERVAL)
	return true

static func _link_transfer(effects, s, cell: Vector2i, source: Dictionary, amount: float) -> void:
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
	var share: float = amount * effects.LINK_RATIO * _dmg_scale(effects, s, cell)
	var count: int = mini(effects.LINK_TARGETS, others.size())
	for i in range(count):
		s._damage(others[i], share)

# ---------------------------------------------------------------- rate
static func rate(effects, s, cell: Vector2i) -> float:
	var bonus: float = 0.0
	if not s.towers.has(cell):
		return 1.0
	var origin: Vector2 = s._center(cell)
	for other in s.towers:
		if String(s.towers[other]["id"]) != "haste" or s.towers[other].has("bound") or s.towers[other].has("discord") or s.towers[cell].has("discord"):
			continue
		# Aura reach follows the haste tower's RANGE row (level 1 == base radius).
		var reach: float = effects.HASTE_RADIUS
		if s.has_method("tower_range"):
			reach = float(s.tower_range(other))
		if origin.distance_to(s._center(other)) <= reach:
			# Haste strength scales with its DAMAGE row (effect strength) when the
			# integrator exposes the track hook; falls back to the legacy level.
			var lvl: int = _effect_level(effects, s, other, "damage")
			bonus = maxf(bonus, effects.HASTE_STEP * float(lvl))
	return 1.0 + minf(bonus, effects.HASTE_MAX)

# ---------------------------------------------------------------- reward
static func bonus_reward(effects, s, e: Dictionary) -> int:
	var extra: int = 0
	var pos: Vector2 = s._e_pos(e)
	# Collector aura: kill inside a collector's zone (radius follows its RANGE row).
	var live: bool = s.has_method("adaptive") and not s.active_waves.is_empty()
	if live or effects._collect_total < effects.COLLECTOR_WAVE_CAP:
		for cell in s.towers:
			if String(s.towers[cell]["id"]) != "collector" or s.towers[cell].has("bound"):
				continue
			var reach: float = float(effects.Cat.TYPES["collector"]["range"])
			if s.has_method("tower_range"):
				reach = float(s.tower_range(cell))
			if s._center(cell).distance_to(pos) <= reach:
				# Bonus scales with the collector's DAMAGE row (effect strength).
				var give: int = int(round(float(effects.COLLECTOR_BONUS) * _dmg_scale(effects, s, cell)))
				if not live: give = mini(give, effects.COLLECTOR_WAVE_CAP - effects._collect_total)
				if give <= 0:
					continue
				extra += give
				effects._collect_total += give
				if not live and effects._collect_total >= effects.COLLECTOR_WAVE_CAP:
					break
	# «Корни-сборщики» recipe bonus (capped, and only while still active).
	var rc: int = int(e.get("rc", 0))
	if rc > 0 and (live or effects._recipe_awarded < effects.RECIPE_WAVE_CAP):
		var rcell: Vector2i = e.get("rc_cell", effects.SENTINEL)
		if _recipe_active_cell(effects, s, rcell):
			var give: int = rc if live else mini(rc, effects.RECIPE_WAVE_CAP - effects._recipe_awarded)
			extra += give
			effects._recipe_awarded += give
	# Always clear the tag so a deactivated recipe leaves no ghost bonus behind.
	e.erase("rc")
	e.erase("rc_cell")
	return extra

# ---------------------------------------------------------------- helpers
## Recipe gate: only true when `recipe_active` exists (board_rules/sim) and the
## leader cell is real. A missing method degrades to "no recipe" (safe fallback).
static func _recipe_active_cell(effects, s, cell: Vector2i) -> bool:
	if cell == effects.SENTINEL:
		return false
	if not s.has_method("recipe_active"):
		return false
	return bool(s.recipe_active(cell))

## True when the resonance-laser recipe is active AND led by the laser `cell`.
static func _resonance_active(effects, s, cell: Vector2i) -> bool:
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
static func _emit(effects, s, from: Vector2, to: Vector2, kind: String, radius: float) -> void:
	if s.has_method("_emit_shot"):
		s._emit_shot(from, to, kind, radius)

static func _nearest_path_cell(effects, s, cell: Vector2i) -> Vector2i:
	var best = Vector2i(-1, -1)
	var best_d: float = INF
	var origin: Vector2 = s._center(cell)
	var reach: float = maxf(float(effects.Cat.TYPES["seeds"]["range"]), 2.5)
	for pc in s.path:
		var d: float = origin.distance_to(s._center(pc))
		if d <= reach and d < best_d:
			best_d = d
			best = pc
	return best
