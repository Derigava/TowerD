extends RefCounted
## M2 tower effects module (GDD §4–6). One instance per sim, created and driven
## by the integrator (see docs/m2-effects-handoff.md). Access via preload; no
## class_name. Implements the added abilities of the 12 new towers EXCEPT portal
## motion, which belongs to board_rules + sim.
##
## Hooks installed by the integrator:
##   reset()                                   clear runtime state (also wave start)
##   tick(s, dt)                               runtime zones / mines / economics
##   attack(s, cell, targets, dt)              on cooldown for new attackers
##   on_hit(s, cell, e, amount)                direct/zone/mine hit, ALL attackers
##                                             (applies poison via sim's pool)
##   rate(s, cell) -> float                    attack-rate multiplier from haste aura (>=1)
##   bonus_reward(s, e) -> int                 extra material (collector aura + recipe), capped
##
## on_hit flat status bonuses (charge/frost/curse/electric aura) are throttled at
## source/target (ON_HIT_MIN_INTERVAL) so a per-frame beam cannot stack them uncapped.
## Poison (sim-owned pool) is applied here for every real hit — direct, zone or
## mine — so a poison modifier is never inert on a new attacker; sim's capped pool
## keeps sustained hits bounded.
## The «Корни-сборщики» recipe is keyed on the SEEDS leader: a triggered seed grows a
## roots zone while recipe_active(seedcell) holds, and the reward is capped + ghost-free.
##
## `s` is an untyped sim-like object exposing: towers, enemies, material, path,
## _e_pos(e), _center(cell), _damage(e, amount), _has_mod(cell, id),
## recipe_cells(leader), recipe_active(leader). Unannotated `s` avoids preload cycles.

const Roles := preload("res://scripts/m2/roles.gd")
const Cat := preload("res://scripts/m2/tower_catalog.gd")

# Bounds — every timed effect is capped (GDD §4.4: no infinite loops).
const LIFE_FIRE := 3.0
const RADIUS_FIRE := 1.3
const DPS_FIRE := 3.0
const LIFE_ROOTS := 4.0
const RADIUS_ROOTS := 1.8
const DPS_ROOTS := 4.0
const MAX_ZONES := 16

const MINE_LIFE := 30.0
const MINE_TRIGGER := 0.6
const MINE_BLAST := 12.0
const MAX_MINES := 8

const CURSE_TIME := 3.0
const CURSE_MAX := 6.0
const CURSE_DPS := 1.0

# 1.1 Fire modifier: a bounded BURNING status added on a host's hits (the Fire
# tower keeps its own route-zone attack). Bounds mirror the poison pool style.
const BURN_DPS := 1.5
const BURN_TIME := 3.0
const BURN_MAX := 6.0

const FROST_BONUS := 4.0
const FROST_MAX := 8.0
const FROST_LIFE := 4.0

const CHARGE_STEP := 2.0
const CHARGE_CAP := 6.0
const CHARGE_LIFE := 3.0

const HASTE_STEP := 0.25
const HASTE_MAX := 0.5
const HASTE_RADIUS := 2.0

const Mutations := preload("res://scripts/weather/mutations.gd")
const Great := preload("res://scripts/m2/great_combos.gd")
const TRANSMUTE_INTERVAL := 3.0
const TRANSMUTE_AMOUNT := 1
const TRANSMUTE_WAVE_CAP := 6

const COLLECTOR_BONUS := 1
const COLLECTOR_WAVE_CAP := 6

const LINK_RATIO := 0.35
const LINK_TARGETS := 2

const RECIPE_BONUS := 1
const RECIPE_WAVE_CAP := 3

# «Резонансный лазер» (GDD §6.2): a laser irradiates its target with a short-lived
# mark; when an irradiated target has gone through a temporal loop (td_count > 0) and
# the laser hits it again, the mark detonates as an amplified electric charge. Bounded:
# the mark has a lifetime, the charge is capped, and the mark is consumed on detonation
# so a single re-pass cannot chain the bonus.
const RESONANCE_MARK_LIFE := 2.0
const RESONANCE_CHARGE := 4.0
const RESONANCE_CHARGE_CAP := 8.0

# Electric nearby-attack aura (GDD §5.3; §6.1 example C pinned consistently as
# "the aura reaches the attacker's SOURCE cell"). An attacker whose source cell
# lies within this radius of any electric tower adds charge to its target on hit.
const ELECTRIC_AURA := 2.8
# Flat on_hit status bonuses are applied at most once per this interval per
# (source cell, target enemy). A beam/pulse that fires every frame must not stack
# charge/frost/curse every frame — throttle at source/target (GDD §4.4 bounds).
const ON_HIT_MIN_INTERVAL := 0.15
const MAX_HIT_STAMPS := 512

# «Едкая связь» (S1): poison is a TIME pool (sim adds POISON_TIME, capped by
# POISON_MAX) with a constant DoT, so once the pool is full — which a poison
# tower's own cloud keeps it — another +POISON_TIME adds no damage. A host that
# carries the poison MODIFIER and lands a hit on an ALREADY poisoned target turns
# that redundant refill into a small burst. Bound at source/target: strength
# scales with the poison left on the target and is capped, and the burst fires at
# most once per interval per (source cell, target), so a per-frame beam or a zone
# tick cannot trigger it every frame. The native poison tower is excluded, so a
# single poison tower is not strengthened; any other host qualifies (no host ids).
const POISON_SYNERGY_RATIO := 0.25
const POISON_SYNERGY_CAP := 2.0
const POISON_SYNERGY_INTERVAL := 0.4
## Mirrors sim's POISON_MAX, used only to bound the ratio input.
const POISON_REF_CAP := 6.0

const _LEVEL_MULT: Array = [1.0, 1.0, 1.4, 1.9]
const SENTINEL: Vector2i = Vector2i(-1, -1)

# ---- runtime state (bounded) ------------------------------------------------
var zones: Array = []          # {kind, pos, radius, dps, ttl, cell}
var mines: Array = []          # {pos, ttl, damage}
var _trans_timer: Dictionary = {}   # cell -> remaining time
var _trans_total: int = 0
var _collect_total: int = 0
var _recipe_awarded: int = 0
var _clock: float = 0.0             # advanced by tick(); throttles on_hit at source/target
var _hit_stamp: Dictionary = {} # enemy id -> signed source key -> next allowed hit

func reset() -> void:
	zones.clear()
	mines.clear()
	_trans_timer.clear()
	_trans_total = 0
	_collect_total = 0
	_recipe_awarded = 0
	_clock = 0.0
	_hit_stamp.clear()

# ---------------------------------------------------------------- tick
func tick(s, dt: float) -> void:
	if dt <= 0.0:
		return
	_clock += dt
	_tick_zones(s, dt)
	_tick_mines(s, dt)
	_tick_status(s, dt)
	_tick_transmute(s, dt)

func _tick_zones(s, dt: float) -> void:
	var pending := zones
	zones = []
	var live_sim: bool = s.has_method("try_combo")
	for z in pending:
		z["ttl"] = float(z["ttl"]) - dt
		if float(z["ttl"]) <= 0.0:
			continue
		var pos: Vector2 = z["pos"]
		var radius: float = float(z["radius"])
		var dps: float = float(z["dps"])
		var recipe: bool = bool(z.get("recipe", false))
		var tower: Dictionary = s.towers.get(z.cell,{})
		var roots: bool = live_sim and tower.get("id","")=="roots" and not z.get("combo",false)
		var ground: bool = live_sim and not z.get("rooted",false)
		# Plain roots have no on-hit additions. Recheck consumable marks per victim.
		var plain: bool = roots and tower.get("mods",[]).is_empty() and not _near_electric(s,z.cell)
		var aimed := false
		var last_pos := Vector2.ZERO
		for e in s.enemies:
			if float(e.get("hp", 0.0)) <= 0.0:
				continue
			var at: Vector2 = s._e_pos(e)
			if pos.distance_squared_to(at) <= radius*radius:
				if z.get("rooted",false) and e.get("adaptation","")=="roots": e.in_briar = true
				if roots:
					# A cast locks the tower for the tick. Aim still follows the last hit.
					if not aimed:
						s.try_combo(z.cell,e)
						aimed = true
					last_pos = at
					# A burning traveller can set one small patch of each thicket alight.
					if e.get("burn",0)>0 and not z.get("charred",false):
						z.charred = true
						_add_zone(at,0.68,4.0,1.45,z.cell)
						zones.back().combo = true
						zones.back().effect = "fire"
						s.volley.flash("flare",at,at,0.25)
				if ground:
					if z.get("effect","fire")=="fire":
						Roles.kindle(s,e)
					elif z.effect=="gas":
						# One dose per cloud, including arrivals after the initial blast.
						if not z.has("exposed"):
							z.exposed = {}
						if not z.exposed.has(e.id):
							z.exposed[e.id] = true
							s._apply_poison(e)
				var burning: bool = ground and z.get("effect","fire")=="fire" and e.hp>0
				s._damage(e, dps * dt)
				if burning and e.hp<=0: e.fire_kill = true
				# An actual zone hit routes through on_hit, so a modifier hosted
				# by the zone's tower (e.g. poison) applies to zone damage too.
				if not plain or e.get("frost",0)>0 or e.get("charge",0)>0:
					on_hit(s, z["cell"], e, dps * dt)
				if recipe:
					# Tag the struck enemy for the recipe, remembering WHICH
					# leader gated it so a deactivated recipe pays no ghost bonus.
					e["rc"] = RECIPE_BONUS
					e["rc_cell"] = z["cell"]
		if aimed:
			tower.aim = last_pos
		zones.append(z)
	if zones.size() > MAX_ZONES:
		zones = zones.slice(-MAX_ZONES)

func harvest_remaining(s) -> void:
	for i in range(mines.size()-1,-1,-1):
		if mines[i].get("graft","")=="DSm":
			Great.harvest(s,mines[i])
			mines.remove_at(i)

func _tick_mines(s, dt: float) -> void:
	var pending := mines
	mines = []
	for m in pending:
		m["ttl"] = float(m["ttl"]) - dt
		if float(m["ttl"]) <= 0.0:
			Great.harvest(s,m)
			continue
		if m.get("arming",0)>0:
			m.arming -= dt
			if m.arming>0:
				mines.append(m)
				continue
		var pos: Vector2 = m["pos"]
		var spent: bool = false
		for e in s.enemies:
			if float(e.get("hp", 0.0)) <= 0.0:
				continue
			if pos.distance_to(s._e_pos(e)) <= MINE_TRIGGER:
				if Mutations.disarm(e):
					spent = true
					break
				if s.has_method("adaptive") and s.adaptive(): s.memory.stats.mines += 1
				if s.has_method("try_combo") and s.towers.has(m.cell) and s.towers[m.cell].id == "seeds" and not m.get("combo",false):
					s.try_combo(m.cell,e)
				s._damage(e, float(m["damage"]))
				if s.has_method("try_combo"):
					Roles.harvest_mine(s,e,m)
					if not m.has("graft"):
						for patch in zones:
							if patch.get("rooted",false) and pos.distance_to(patch.pos)<=patch.radius:
								s.Talents.hold(e,"snare",0.58)
								break
					if m.has("graft"):
						s.volley.Living.germinate(s,m,e)
				# A mine's actual hit routes through on_hit (poison + host mods).
				on_hit(s, m["cell"], e, float(m["damage"]))
				# «Корни-сборщики» (§6.2): while the recipe on the planting
				# SEEDS tower is active, a triggered seed also grows a damaging
				# roots zone at the struck point ("seeds grow roots").
				if _recipe_active_cell(s, m.get("cell", SENTINEL)):
					var sprout: Vector2 = s._e_pos(e)
					# Actual sprouting: a triggered seed grows a roots zone. Emit a
					# `recipe_roots` event so the combo's payoff is visible in battle.
					_emit(s, m["pos"], sprout, "recipe_roots", RADIUS_ROOTS)
					_add_zone(sprout, RADIUS_ROOTS,
						DPS_ROOTS, LIFE_ROOTS, m["cell"], true)
				spent = true
				break
		if not spent:
			mines.append(m)
	if mines.size() > MAX_MINES:
		mines = mines.slice(-MAX_MINES)

func _tick_status(s, dt: float) -> void:
	for e in s.enemies:
		if float(e.get("curse", 0.0)) > 0.0:
			if e.get("doom",0)>0:
				e.doom = maxf(0,e.doom-dt)
				if e.doom<=0 or e.curse<=dt:
					if s.has_method("try_combo"):
						Roles.cash_out(s,e)
					else:
						s._damage(e,e.get("debt",0))
						e.debt = 0.0
			e["curse"] = maxf(0.0, float(e["curse"]) - dt)
		# 1.1 burning (fire modifier): a bounded DoT status.
		if float(e.get("burn", 0.0)) > 0.0:
			var alive: bool = e.hp>0
			s._damage(e, BURN_DPS * dt)
			if alive and e.hp<=0: e.fire_kill = true
			e["burn"] = maxf(0.0, float(e["burn"]) - dt)
		if float(e.get("frost", 0.0)) > 0.0:
			e["frost"] = maxf(0.0, float(e["frost"]) - dt)
			if e.frost<=0:
				e.fracture = 0
		if float(e.get("charge", 0.0)) > 0.0:
			e["charge"] = maxf(0.0, float(e["charge"]) - dt)
		# Resonance mark decay (consumed by detonation, else fades after its life).
		if float(e.get("res_mark", 0.0)) > 0.0:
			e["res_mark"] = maxf(0.0, float(e["res_mark"]) - dt)

func _tick_transmute(s, dt: float) -> void:
	for cell in s.towers:
		if String(s.towers[cell]["id"]) != "transmute":
			continue
		# rate row = production frequency (higher row -> shorter interval, floored);
		# damage row = effect strength (material per tick). The per-wave cap still
		# hard-bounds the output, so no rate battery can degenerate.
		var rlvl: int = _effect_level(s, cell, "rate")
		var dlvl: int = _effect_level(s, cell, "damage")
		var interval: float = maxf(TRANSMUTE_INTERVAL * 0.5, TRANSMUTE_INTERVAL - float(rlvl - 1) * 0.1)
		var amount: int = maxi(1, TRANSMUTE_AMOUNT + int(floor(float(dlvl - 1) * 0.5)))
		var timer: float = float(_trans_timer.get(cell, interval)) - dt
		if timer <= 0.0:
			var lab: Dictionary = s.towers[cell]
			var spent := lab.has("stone") and Great.distill(s,cell,lab)
			if not spent and _trans_total < TRANSMUTE_WAVE_CAP:
				var give: int = mini(amount, TRANSMUTE_WAVE_CAP - _trans_total)
				s.material += give
				_trans_total += give
			timer += interval
		_trans_timer[cell] = timer

# ---------------------------------------------------------------- attack
func attack(s, cell: Vector2i, targets: Array, dt: float) -> void:
	if not s.towers.has(cell):
		return
	var id: String = String(s.towers[cell]["id"])
	if not Cat.ATTACK.has(id):
		return
	var atk: Dictionary = Cat.ATTACK[id]
	var dmg: float = _dmg_for(s, cell, float(atk["damage"]))
	match id:
		"rocket":
			_attack_rocket(s, cell, targets, dmg)
		"curse":
			for e in targets:
				s._damage(e,dmg)
				e.debt = e.get("debt",0.0)+dmg*6.0+Roles.armour(e,0.14)
				e.doom = 0.45
				on_hit(s, cell, e, dmg)
				_emit(s, s._center(cell), s._e_pos(e), "curse")
		"fire":
			_attack_fire(s, cell, targets)
		"cold":
			for e in targets:
				s._damage(e, dmg)
				if s.has_method("try_combo"):
					Roles.frost(s,cell,e,dmg)
				on_hit(s, cell, e, dmg)
				_emit(s, s._center(cell), s._e_pos(e), "cold")
		"electric":
			for e in targets:
				s._damage(e, dmg)
				if s.has_method("try_combo"):
					Roles.electric(s,e,dmg)
				on_hit(s, cell, e, dmg)
				_emit(s, s._center(cell), s._e_pos(e), "electric")
		"roots":
			_attack_roots(s, cell, targets)
		"seeds":
			_attack_seeds(s, cell, targets)

func _attack_rocket(s, cell: Vector2i, targets: Array, dmg: float) -> void:
	if targets.is_empty():
		return
	var hit: Vector2 = s._e_pos(targets[0])
	_emit(s, s._center(cell), hit, "rocket", Cat.SPLASH_RADIUS)
	for e in s.enemies:
		if float(e.get("hp", 0.0)) <= 0.0:
			continue
		if hit.distance_to(s._e_pos(e)) <= Cat.SPLASH_RADIUS:
			# Reinforced nose on upgraded rockets. Splash keeps its base power.
			var impact := dmg
			if e.id==targets[0].id and s.has_method("try_combo"):
				impact += smoothstep(12,18,dmg)*(dmg*0.85+Roles.armour(e,0.085))
			s._damage(e, impact)
			on_hit(s, cell, e, impact)

func _attack_fire(s, cell: Vector2i, targets: Array) -> void:
	if targets.is_empty():
		return
	var pos: Vector2 = s._e_pos(targets[0])
	var radius: float = _radius_for(s, cell, RADIUS_FIRE)
	_emit(s, s._center(cell), pos, "fire", radius)
	# Zone strength follows the tower's damage row (real parameter change, not UI).
	_add_zone(pos, radius, _dmg_for(s, cell, DPS_FIRE), LIFE_FIRE, cell)

func _attack_roots(s, cell: Vector2i, _targets: Array) -> void:
	# Base roots ability (GDD §5.5): a plain damage zone around the tower.
	# The recipe tagging lives on the SEEDS leader (see _tick_mines), not here.
	var radius: float = _radius_for(s, cell, RADIUS_ROOTS)
	_emit(s, s._center(cell), s._center(cell), "roots", radius)
	_add_zone(s._center(cell), radius, _dmg_for(s, cell, DPS_ROOTS), LIFE_ROOTS, cell, false, true)

func _attack_seeds(s, cell: Vector2i, _targets: Array) -> void:
	if mines.size() >= MAX_MINES:
		return
	var target_cell := _nearest_path_cell(s, cell)
	if target_cell == Vector2i(-1, -1):
		return
	# Remember the planting tower so a trigger can consult recipe_active(cell).
	var spot: Vector2 = s._center(target_cell)
	# Mine blast strength follows the tower's damage row.
	mines.append({"pos": spot, "ttl": MINE_LIFE, "damage": _dmg_for(s, cell, MINE_BLAST), "cell": cell})
	_emit(s, s._center(cell), spot, "seeds")

func _add_zone(pos: Vector2, radius: float, dps: float, life: float, cell: Vector2i, recipe: bool = false, rooted: bool = false) -> void:
	if zones.size() >= MAX_ZONES:
		zones.pop_front()
	zones.append({"pos": pos, "radius": radius, "dps": dps, "ttl": life, "lifetime": life, "cell": cell, "recipe": recipe, "rooted": recipe or rooted})

# Damage multiplier of a tower's DAMAGE row. Prefers the integrator's real-track
# hook (sim._tower_damage) so 1.1 independent upgrades change actual combat; falls
# back to the legacy level curve for isolated hosts (no _tower_damage method).
func _dmg_mult_for(s, cell: Vector2i) -> float:
	var id: String = String(s.towers[cell]["id"])
	var base: float = float(Cat.ATTACK[id]["damage"]) if Cat.ATTACK.has(id) else 1.0
	if s.has_method("_tower_damage") and base > 0.0:
		return float(s._tower_damage(cell)) / base
	return float(_LEVEL_MULT[clampi(int(s.towers[cell].get("level", 1)), 1, 3)])

## Scale a base damage/DPS constant by the tower's damage row.
func _dmg_for(s, cell: Vector2i, base: float) -> float:
	return base * _dmg_mult_for(s, cell)

## A tower's effect-strength level for a track, preferring the integrator's real
## track hook and falling back to the legacy group level for isolated hosts.
## Damage-row scale for non-attack effects; 1.0 when the integrator has no hook.
func _dmg_scale(s, cell: Vector2i) -> float:
	if s.has_method("_dmg_mult"):
		return float(s._dmg_mult(_effect_level(s, cell, "damage")))
	return 1.0

func _effect_level(s, cell: Vector2i, stat: String) -> int:
	if s.has_method("_track_level"):
		return int(s._track_level(cell, stat))
	return clampi(int(s.towers[cell].get("level", 1)), 1, 3)

## Scale a base effect radius by a tower's real range row (level 1 -> ratio 1.0).
func _radius_for(s, cell: Vector2i, base: float) -> float:
	if not s.has_method("tower_range"):
		return base
	var id: String = String(s.towers[cell]["id"])
	var br: float = float(Cat.TYPES[id]["range"]) if Cat.TYPES.has(id) else 0.0
	if br <= 0.0:
		return base
	var real: float = float(s.tower_range(cell))
	if real <= 0.0:
		return base
	return base * maxf(0.5, real / br)

# ---------------------------------------------------------------- on_hit
func on_hit(s, cell: Vector2i, e: Dictionary, amount: float) -> void:
	if not s.towers.has(cell):
		return
	var id: String = String(s.towers[cell]["id"])
	# Consume statuses already on the target on ANY hit (direct hit). Consumption
	# is bounded by the status pool, which additions below keep capped/throttled.
	if float(e.get("frost", 0.0)) > 0.0:
		if id in ["turret","laser","rocket","tentacles","electric"] and e.get("fracture",0)>0 and s.has_method("try_combo"):
			Roles.shatter(s,e,6.0+float(e.frost))
			e.fracture = 0
		s._damage(e, minf(float(e["frost"]), FROST_MAX))
		e["frost"] = 0.0
	if float(e.get("charge", 0.0)) > 0.0:
		s._damage(e, float(e["charge"]))
		e["charge"] = 0.0
		e.discharged = true
	# «Резонансный лазер» (§6.2): an irradiated target that has gone through a loop
	# detonates as an amplified electric charge on the next laser hit. The mark is
	# consumed so a re-pass cannot chain; the charge is capped for the same reason.
	if id == "laser" and _resonance_active(s, cell):
		if float(e.get("res_mark", 0.0)) > 0.0 and int(e.get("td_count", 0)) > 0:
			e["charge"] = minf(float(e.get("charge", 0.0)) + RESONANCE_CHARGE, RESONANCE_CHARGE_CAP)
			e["res_mark"] = 0.0
			_emit(s, s._center(cell), s._e_pos(e), "resonance")
		else:
			e["res_mark"] = RESONANCE_MARK_LIFE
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
			and _claim(cell,e,true):
		var burst: float = minf(POISON_SYNERGY_CAP, minf(poisoned_before, POISON_REF_CAP) * POISON_SYNERGY_RATIO)
		s._damage(e, burst)
		_emit(s, s._center(cell), s._e_pos(e), "poison")
	# Flat status ADDITIONS are throttled at source/target: a beam/pulse firing
	# every frame must not stack charge/frost/curse per frame (GDD §4.4).
	if _claim(cell,e,false):
		# Direct status of the hitting tower.
		if id == "cold":
			e["frost"] = minf(float(e.get("frost", 0.0)) + FROST_BONUS, FROST_MAX)
		# Modifiers registered on the host.
		if id == "curse" or s._has_mod(cell, "curse"):
			e["curse"] = minf(float(e.get("curse", 0.0)) + CURSE_TIME, CURSE_MAX)
			if e.get("doom",0)<=0:
				e.doom = 1.0
				e.debt = 1.0+amount*0.46
		if s._has_mod(cell, "cold"):
			e["frost"] = minf(float(e.get("frost", 0.0)) + FROST_BONUS, FROST_MAX)
		# 1.1 Fire modifier: the host's hit adds bounded BURNING.
		if s._has_mod(cell, "fire"):
			e["burn"] = minf(float(e.get("burn", 0.0)) + BURN_TIME, BURN_MAX)
		# Electric charge (GDD §5.3 + 1.1): a hit charges AT MOST ONCE. The hit's
		# own electric source — an electric tower, OR a host carrying an electric
		# modifier — charges directly; only when the hit has no electric source of
		# its own does a nearby electric tower's AURA charge it. This prevents the
		# same source being counted twice on the same hit (no double electric).
		var own_electric: bool = (id == "electric") or s._has_mod(cell, "electric")
		if own_electric:
			e["charge"] = minf(float(e.get("charge", 0.0)) + CHARGE_STEP, CHARGE_CAP)
		elif _near_electric(s, cell):
			e["charge"] = minf(float(e.get("charge", 0.0)) + CHARGE_STEP, CHARGE_CAP)
	# Damage transfer is proportional to `amount`, so it stays bounded per frame.
	if s._has_mod(cell, "link"):
		_link_transfer(s, cell, e, amount)

func _near_electric(s, cell: Vector2i) -> bool:
	var origin: Vector2 = s._center(cell)
	for other in s.towers:
		if String(s.towers[other]["id"]) != "electric":
			continue
		if origin.distance_to(s._center(other)) <= ELECTRIC_AURA:
			return true
	return false

# Each source has its own timer, even when 10 zones overlap 80 targets.
# Never reset unrelated cooldowns at a capacity boundary.
func _claim(cell: Vector2i, e: Dictionary, poison: bool) -> bool:
	var uid := int(e.get("id",-1))
	if not _hit_stamp.has(uid):
		if _hit_stamp.size()>=MAX_HIT_STAMPS:
			_hit_stamp.erase(_hit_stamp.keys()[0])
		_hit_stamp[uid] = {}
	var hits: Dictionary = _hit_stamp[uid]
	var key := (cell.x << 32) | (cell.y & 0xffffffff)
	if poison:
		key = ~key
	if _clock < float(hits.get(key,-1.0)):
		return false
	hits[key] = _clock + (POISON_SYNERGY_INTERVAL if poison else ON_HIT_MIN_INTERVAL)
	return true

func _link_transfer(s, cell: Vector2i, source: Dictionary, amount: float) -> void:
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
	var share: float = amount * LINK_RATIO * _dmg_scale(s, cell)
	var count: int = mini(LINK_TARGETS, others.size())
	for i in range(count):
		s._damage(others[i], share)

# ---------------------------------------------------------------- rate
func rate(s, cell: Vector2i) -> float:
	var bonus: float = 0.0
	if not s.towers.has(cell):
		return 1.0
	var origin: Vector2 = s._center(cell)
	for other in s.towers:
		if String(s.towers[other]["id"]) != "haste":
			continue
		# Aura reach follows the haste tower's RANGE row (level 1 == base radius).
		var reach: float = HASTE_RADIUS
		if s.has_method("tower_range"):
			reach = float(s.tower_range(other))
		if origin.distance_to(s._center(other)) <= reach:
			# Haste strength scales with its DAMAGE row (effect strength) when the
			# integrator exposes the track hook; falls back to the legacy level.
			var lvl: int = _effect_level(s, other, "damage")
			bonus = maxf(bonus, HASTE_STEP * float(lvl))
	return 1.0 + minf(bonus, HASTE_MAX)

# ---------------------------------------------------------------- reward
func bonus_reward(s, e: Dictionary) -> int:
	var extra: int = 0
	var pos: Vector2 = s._e_pos(e)
	# Collector aura: kill inside a collector's zone (radius follows its RANGE row).
	if _collect_total < COLLECTOR_WAVE_CAP:
		for cell in s.towers:
			if String(s.towers[cell]["id"]) != "collector":
				continue
			var reach: float = float(Cat.TYPES["collector"]["range"])
			if s.has_method("tower_range"):
				reach = float(s.tower_range(cell))
			if s._center(cell).distance_to(pos) <= reach:
				# Bonus scales with the collector's DAMAGE row (effect strength).
				var give: int = int(round(float(COLLECTOR_BONUS) * _dmg_scale(s, cell)))
				give = mini(give, COLLECTOR_WAVE_CAP - _collect_total)
				if give <= 0:
					continue
				extra += give
				_collect_total += give
				if _collect_total >= COLLECTOR_WAVE_CAP:
					break
	# «Корни-сборщики» recipe bonus (capped, and only while still active).
	var rc: int = int(e.get("rc", 0))
	if rc > 0 and _recipe_awarded < RECIPE_WAVE_CAP:
		var rcell: Vector2i = e.get("rc_cell", SENTINEL)
		if _recipe_active_cell(s, rcell):
			var give: int = mini(rc, RECIPE_WAVE_CAP - _recipe_awarded)
			extra += give
			_recipe_awarded += give
	# Always clear the tag so a deactivated recipe leaves no ghost bonus behind.
	e.erase("rc")
	e.erase("rc_cell")
	return extra

# ---------------------------------------------------------------- helpers
## Recipe gate: only true when `recipe_active` exists (board_rules/sim) and the
## leader cell is real. A missing method degrades to "no recipe" (safe fallback).
func _recipe_active_cell(s, cell: Vector2i) -> bool:
	if cell == SENTINEL:
		return false
	if not s.has_method("recipe_active"):
		return false
	return bool(s.recipe_active(cell))

## True when the resonance-laser recipe is active AND led by the laser `cell`.
func _resonance_active(s, cell: Vector2i) -> bool:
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
func _emit(s, from: Vector2, to: Vector2, kind: String, radius: float = 0.0) -> void:
	if s.has_method("_emit_shot"):
		s._emit_shot(from, to, kind, radius)

func _nearest_path_cell(s, cell: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d: float = INF
	var origin: Vector2 = s._center(cell)
	var reach: float = maxf(float(Cat.TYPES["seeds"]["range"]), 2.5)
	for pc in s.path:
		var d: float = origin.distance_to(s._center(pc))
		if d <= reach and d < best_d:
			best_d = d
			best = pc
	return best
