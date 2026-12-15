extends RefCounted
## M2 chaos traits (GDD §8). Stateless helpers: all module constants are const,
## all per-enemy state lives on the enemy Dictionaries themselves, so callers can
## preload the script without installing it as a node.
##
## Enemy Dictionary contract used by this module (managed by sim):
##   id:int, progress:float, kind:String, hp:float, max_hp:float
## configure() additionally prepares: reward:int (shared budget), speed_mult:float,
## portal_used:bool. Periodic-effect timers are stored as private "_*" keys.
##
## Economy/health invariants enforced here (GDD §8.3):
##   * merge sums current and max health, sums reward -> no free health/material
##   * split spawns SPLIT_COUNT creatures sharing the parent reward/health budget
##   * parasite penalty is bounded (PARASITE_PENALTY_MAX) and never goes below 0
##   * conductor redistributes damage exactly once; the sum is preserved
##   * portal_used (temporal shift) is inherited by merge/split offspring
##   * wave and merge_waves follow every offspring until the whole mass is gone
## settle_death() returns only the base reward; aura/effect material is added
## outside by sim / tower_effects.bonus_reward.

# The eight M2 chaos kinds (normal + seven functions): id -> Russian label.
const NAMES: Dictionary = {
	"normal": "Обычный",
	"healer": "Регенератор",
	"merge": "Слияние",
	"split": "Делитель",
	"parasite": "Паразит",
	"incubator": "Инкубатор",
	"conductor": "Проводник",
	"agitator": "Возбудитель",
}

# Default per-enemy reward budget (GDD §10.1 demo value).
const REWARD_DEFAULT: int = 3

# Parasite economy limits (GDD §8.2, §10.1): -1 per living parasite, total <= 2.
const PARASITE_PENALTY: int = 1
const PARASITE_PENALTY_MAX: int = 2

# Healer limits (GDD §8.2): radius/frequency bounded, never heals itself.
const HEAL_RADIUS: float = 3.0
const HEAL_AMOUNT: float = 4.0
const HEAL_INTERVAL: float = 1.5
const HEAL_MARK: float = 0.38
const ACT_DURATION := 0.42

# All animation triggers live on the actor and use simulation time. Rapid
# ticks of the same continuous effect do not restart its pose every frame.
static func act(e: Dictionary, event: String) -> void:
	if e.get("act","")==event and e.get("act_left",0.0)>0:
		return
	e.act = event
	e.act_left = ACT_DURATION


# Merge proximity in path-progress/per-cell distance units.
const MERGE_DIST: float = 0.6
# One pool per status, even when both combatants are marked.
const MERGE_STATUS := ["poison", "burn", "curse", "charge", "frost", "res_mark",
	"venom", "sear", "fracture", "doom", "debt", "echo_lock", "frozen", "surge", "healed"]

# Split budget (GDD §8.3): children share the parent budget, no new mass/material.
const SPLIT_COUNT: int = 2
const SPLIT_CHILD_HP_FRAC: float = 0.4
const SPLIT_REWARD_DIVISOR: int = 3

# Incubator limits (GDD §8.2): finite offspring reserve, no free economy.
const INCUBATOR_INTERVAL: float = 3.0
const INCUBATOR_OFFSPRING: int = 2
const INCUBATOR_CHILD_HP_FRAC: float = 0.5

# Conductor limits (GDD §8.2): 1-2 links, single distribution, no recursion.
const CONDUCTOR_RADIUS: float = 1.5
const CONDUCTOR_SHARE: float = 0.4
const CONDUCTOR_LINKS: int = 2

# Agitator limits (GDD §8.2): bounded duration/strength, speed does not stack.
const AGITATOR_INTERVAL: float = 2.0
const AGITATOR_RADIUS: float = 2.0
const AGITATOR_MULT: float = 1.4
const AGITATOR_MAX_MULT: float = 1.6
const AGITATOR_DURATION: float = 1.5

# ---------------------------------------------------------------- configure
## Prepare the shared-budget / speed / portal fields on a freshly spawned enemy.
## Idempotent: existing values are preserved, so sim may call it freely.
## M6: an enemy may carry up to TWO chaos functions — the primary `kind` plus an
## optional secondary `fn2` (GDD §8.1). Timers for EITHER function are prepared.
static func configure(e: Dictionary) -> void:
	if not e.has("reward"):
		e["reward"] = REWARD_DEFAULT
	if not e.has("speed_mult"):
		e["speed_mult"] = 1.0
	if not e.has("portal_used"):
		e["portal_used"] = false
	_configure_fn(e, String(e.get("kind", "normal")))
	_configure_fn(e, String(e.get("fn2", "")))

## Prepare the per-function runtime timers for one function id ("" = none).
static func _configure_fn(e: Dictionary, fn: String) -> void:
	if fn == "healer":
		if not e.has("_heal_t"):
			e["_heal_t"] = 0.0
	elif fn == "incubator":
		if not e.has("_inc_t"):
			e["_inc_t"] = 0.0
		if not e.has("offspring_left"):
			e["offspring_left"] = INCUBATOR_OFFSPRING
	elif fn == "agitator":
		if not e.has("_agit_cd"):
			e["_agit_cd"] = 0.0

## True when `fn` is the enemy's primary OR secondary function.
static func _has_fn(e: Dictionary, fn: String) -> bool:
	return String(e.get("kind", "")) == fn or String(e.get("fn2", "")) == fn

# ---------------------------------------------------------------- tick
## Advance the active chaos traits for one step. Handles healer/merge/incubator/
## agitator. The enemy list is only structurally mutated after a safe iteration.
## pos: Callable(enemy:Dictionary) -> Vector2 (sim.enemy_position): the
## per-enemy position, so a fork enemy is measured on ITS own arm.
## next_id: Callable() -> int, returns a fresh enemy id (no arguments).
## on_birth(parent, child) registers per-enemy routing before any targeting.
## on_absorb(enemy) releases a route without triggering a kill or a payout.
static func tick(enemies: Array, dt: float, pos: Callable, next_id: Callable,
		on_birth: Callable = Callable(), on_absorb: Callable = Callable()) -> void:
	if dt <= 0.0 or enemies.is_empty():
		return
	# Advance existing marks before either heal source can refresh them.
	for e in enemies:
		if e.has("act_left"):
			e.act_left -= dt
			if e.act_left<=0:
				e.erase("act")
				e.erase("act_left")
		if e.has("healed"):
			e.healed -= dt
			if e.healed<=0:
				e.erase("healed")
	_tick_agitator(enemies, dt, pos)
	_tick_healer(enemies, dt, pos)
	_tick_incubator(enemies, dt, next_id, on_birth)
	_tick_merge(enemies, pos, on_absorb)

# ---------------------------------------------------------------- settle_death
## Resolve a death. Returns the base material reward at this moment (minus the
## bounded living-parasite penalty, floored at 0). Removes the dead enemy from
## the list; a "split" enemy appends SPLIT_COUNT children that inherit its
## portal flag and share its reward/health budget. Aura/effect material is added
## outside this function.
static func settle_death(e: Dictionary, enemies: Array, next_id: Callable, on_birth: Callable = Callable()) -> int:
	var penalty: int = _parasite_penalty(enemies, e)
	var base: int = maxi(0, int(e.get("reward", REWARD_DEFAULT)) - penalty)
	var eid: int = int(e.get("id", -1))
	_remove_by_id(enemies, eid)
	if not _has_fn(e, "split"):
		return base
	# Children share the (already parasite-adjusted) budget: total material is
	# conserved, nothing is created out of thin air.
	var per_child: int = int(floor(float(base) / float(SPLIT_REWARD_DIVISOR)))
	var children_budget: int = mini(base, per_child * SPLIT_COUNT)
	for i in range(SPLIT_COUNT):
		var child := _split_child(e, next_id, per_child)
		act(child,"split_left" if i==0 else "split_right")
		if on_birth.is_valid():
			on_birth.call(e, child)
		enemies.append(child)
	return base - children_budget

# ---------------------------------------------------------------- hurt
## Apply damage to an enemy. A conductor distributes CONDUCTOR_SHARE of the
## amount among up to CONDUCTOR_LINKS living neighbours within CONDUCTOR_RADIUS;
## the total dealt is preserved and transfer never recurses.
static func hurt(e: Dictionary, amount: float, enemies: Array, pos: Callable) -> void:
	if amount <= 0.0:
		return
	if not _has_fn(e, "conductor"):
		e["hp"] = float(e.get("hp", 0.0)) - amount
		return
	var links: Array = _conductor_links(e, enemies, pos)
	if links.is_empty():
		e["hp"] = float(e.get("hp", 0.0)) - amount
		return
	act(e,"share")
	var share: float = amount * CONDUCTOR_SHARE
	var each: float = share / float(links.size())
	e["hp"] = float(e.get("hp", 0.0)) - (amount - share)
	for o in links:
		o["hp"] = float(o.get("hp", 0.0)) - each

# ---------------------------------------------------------------- internals: tick
static func _tick_agitator(enemies: Array, dt: float, pos: Callable) -> void:
	# Decay active boosts back to their stored base before (re)applying.
	for e in enemies:
		if bool(e.get("_agit_boost", false)):
			e["_agit_t"] = float(e.get("_agit_t", 0.0)) - dt
			if float(e["_agit_t"]) <= 0.0:
				e["speed_mult"] = float(e.get("_agit_base", 1.0))
				e.erase("_agit_boost")
				e.erase("_agit_t")
				e.erase("_agit_base")
	for e in enemies:
		if not _has_fn(e, "agitator") or float(e.get("hp", 0.0)) <= 0.0:
			continue
		e["_agit_cd"] = float(e.get("_agit_cd", 0.0)) - dt
		if float(e["_agit_cd"]) > 0.0:
			continue
		var origin: Vector2 = pos.call(e)
		var acted: bool = false
		for o in enemies:
			if int(o.get("id", -1)) == int(e.get("id", -2)):
				continue
			if float(o.get("hp", 0.0)) <= 0.0:
				continue
			if origin.distance_to(pos.call(o)) > AGITATOR_RADIUS:
				continue
			if not bool(o.get("_agit_boost", false)):
				o["_agit_base"] = float(o.get("speed_mult", 1.0))
			# max() prevents stacking; the cap prevents infinite accumulation.
			o["speed_mult"] = minf(AGITATOR_MAX_MULT, maxf(float(o.get("speed_mult", 1.0)), AGITATOR_MULT))
			o["_agit_t"] = AGITATOR_DURATION
			o["_agit_boost"] = true
			acted = true
		if acted:
			act(e,"howl")
			e["_agit_cd"] = AGITATOR_INTERVAL

static func heal(e: Dictionary, amount: float) -> void:
	var before := float(e.hp)
	e.hp = minf(e.max_hp,before+amount)
	if e.hp>before:
		e.healed = HEAL_MARK


static func _tick_healer(enemies: Array, dt: float, pos: Callable) -> void:
	for e in enemies:
		if not _has_fn(e, "healer") or float(e.get("hp", 0.0)) <= 0.0:
			continue
		e["_heal_t"] = float(e.get("_heal_t", 0.0)) - dt
		if float(e["_heal_t"]) > 0.0:
			continue
		var origin: Vector2 = pos.call(e)
		var target: Variant = null
		var best_d: float = INF
		for o in enemies:
			if int(o.get("id", -1)) == int(e.get("id", -2)):
				continue
			if float(o.get("hp", 0.0)) <= 0.0 or float(o.get("hp", 0.0)) >= float(o.get("max_hp", 0.0)):
				continue
			var d: float = origin.distance_to(pos.call(o))
			if d <= HEAL_RADIUS and (d < best_d or (d == best_d and target != null and int(o.get("id", 0)) < int(target["id"]))):
				best_d = d
				target = o
		if target != null:
			act(e,"heal")
			heal(target,HEAL_AMOUNT)
			e["_heal_t"] = HEAL_INTERVAL

static func _tick_incubator(enemies: Array, dt: float, next_id: Callable, on_birth: Callable) -> void:
	var additions: Array = []
	for e in enemies:
		if not _has_fn(e, "incubator") or float(e.get("hp", 0.0)) <= 0.0:
			continue
		if not e.has("offspring_left"):
			e["offspring_left"] = INCUBATOR_OFFSPRING
		e["_inc_t"] = float(e.get("_inc_t", 0.0)) - dt
		if float(e["_inc_t"]) > 0.0:
			continue
		if int(e.get("offspring_left", 0)) <= 0:
			continue
		e["offspring_left"] = int(e.get("offspring_left", 0)) - 1
		e["_inc_t"] = INCUBATOR_INTERVAL
		act(e,"brood")
		var child := _incubator_child(e, next_id)
		act(child,"hatch")
		if on_birth.is_valid():
			on_birth.call(e, child)
		additions.append(child)
	if not additions.is_empty():
		enemies.append_array(additions)

static func _can_merge(e: Dictionary) -> bool:
	return _has_fn(e, "merge") and e.get("hp", 0.0) > 0.0 and e.has("id") and not e.has("warden") and not bool(e.get("ashes_giant", false))

static func _tick_merge(enemies: Array, pos: Callable, on_absorb: Callable) -> void:
	if enemies.size() < 2:
		return
	var consumed: Dictionary = {}
	for i in range(enemies.size()):
		var a: Dictionary = enemies[i]
		if not _can_merge(a) or consumed.has(a.id):
			continue
		for j in range(i + 1, enemies.size()):
			var b: Dictionary = enemies[j]
			if not _can_merge(b) or consumed.has(b.id) or a.id == b.id:
				continue
			# Progress and portal anchors are local to one arm, even on the shared tail.
			if a.get("arm", 0) != b.get("arm", 0):
				continue
			if _dist(a, b, pos) > MERGE_DIST:
				continue
			_absorb(a, b)
			consumed[b.id] = true
			break
	if consumed.is_empty():
		return
	var kept: Array = []
	for o in enemies:
		if not consumed.has(int(o.get("id", -1))):
			kept.append(o)
		elif on_absorb.is_valid():
			on_absorb.call(o)
	enemies.clear()
	enemies.append_array(kept)

static func _absorb(a: Dictionary, b: Dictionary) -> void:
	act(a, "merge")
	a.hp += b.hp
	a.max_hp += b.max_hp
	a.reward = int(a.get("reward", REWARD_DEFAULT)) + int(b.get("reward", REWARD_DEFAULT))
	var ids: Array = a.get("merged_ids", [])
	ids.append(b.id)
	ids.append_array(b.get("merged_ids", []))
	a.merged_ids = ids
	a.merge_count = 1 + ids.size()
	# A mixed mass keeps every contributing wave in flight, including after
	# a second merger. Several original bodies may belong to the same wave.
	var waves: Array = []
	for member in [a, b]:
		if member.has("wave") and not waves.has(member.wave):
			waves.append(member.wave)
		for wave in member.get("merge_waves", []):
			if not waves.has(wave):
				waves.append(wave)
	waves.sort()
	a.merge_waves = waves
	a.progress = maxf(a.get("progress", 0.0), b.get("progress", 0.0))
	a.portal_used = a.get("portal_used", false) or b.get("portal_used", false)
	if b.has("td_count"):
		a.td_count = maxi(a.get("td_count", 0), b.td_count)
	if b.has("td_progress"):
		a.td_progress = maxf(a.get("td_progress", 0.0), b.td_progress)
	_merge_effects(a, b)

static func _merge_effects(a: Dictionary, b: Dictionary) -> void:
	if b.has("loot"):
		a.loot = int(a.get("loot",0))+b.loot
		a.adaptation = "gold"
	for key in MERGE_STATUS:
		if b.get(key, 0.0) > a.get(key, 0.0):
			a[key] = b[key]
	if b.has("holds"):
		var holds: Dictionary = a.get("holds", {})
		for key in b.holds:
			holds[key] = maxf(holds.get(key, 0.0), b.holds[key])
		a.holds = holds
	# Keep the amount and its own expiry together. One kill triggers one bonus.
	if b.get("bounty_time", 0.0) > a.get("bounty_time", 0.0):
		a.bounty_time = b.bounty_time
		a.bounty = b.bounty
	if b.get("rc", 0) > a.get("rc", 0):
		a.rc = b.rc
		a.rc_cell = b.rc_cell
	if b.has("rally_in"):
		a.rally_in = minf(a.get("rally_in", INF), b.rally_in)
	# Inheriting boosted speed without its clock would make haste permanent.
	if a.get("_agit_boost", false) or b.get("_agit_boost", false):
		var base_a: float = a.get("_agit_base" if a.get("_agit_boost", false) else "speed_mult", 1.0)
		var base_b: float = b.get("_agit_base" if b.get("_agit_boost", false) else "speed_mult", 1.0)
		a._agit_base = maxf(base_a, base_b)
		a._agit_t = maxf(a.get("_agit_t", 0.0), b.get("_agit_t", 0.0))
		a._agit_boost = true
	a.speed_mult = minf(AGITATOR_MAX_MULT, maxf(a.get("speed_mult", 1.0), b.get("speed_mult", 1.0)))
	# A transferred function keeps its cooldown and any spent brood reserve.
	if a.get("fn2", "") == "":
		var secondary: String = b.kind if b.get("fn2", "") == "merge" else b.get("fn2", "")
		if secondary not in ["", "normal", "merge"]:
			a.fn2 = secondary
			for key in ["_heal_t", "_agit_cd", "_inc_t", "offspring_left"]:
				if b.has(key):
					a[key] = b[key]

# ---------------------------------------------------------------- internals: helpers
# The function that produced a child is spent, even when it came from fn2.
# Passing it on would reset the brood reserve or split the same mass forever.
static func _split_child(parent: Dictionary, next_id: Callable, reward: int) -> Dictionary:
	var mass: float = float(parent.get("max_hp", 0.0)) * SPLIT_CHILD_HP_FRAC
	var child: Dictionary = {
		"id": int(next_id.call()),
		"progress": float(parent.get("progress", 0.0)),
		"hp": mass,
		"max_hp": mass,
		"kind": "normal",
		"reward": reward,
		"speed_mult": float(parent.get("speed_mult", 1.0)),
		"portal_used": bool(parent.get("portal_used", false)),
		"fn2": "" if parent.get("fn2", "") == "split" else String(parent.get("fn2", "")),
	}
	_inherit_context(parent, child)
	return child

static func _incubator_child(parent: Dictionary, next_id: Callable) -> Dictionary:
	var mass: float = float(parent.get("max_hp", 0.0)) * INCUBATOR_CHILD_HP_FRAC
	var child: Dictionary = {
		"id": int(next_id.call()),
		"progress": float(parent.get("progress", 0.0)),
		"hp": mass,
		"max_hp": mass,
		"kind": "normal",
		"reward": 0,  # accounted by the parent budget: no free economy
		"speed_mult": float(parent.get("speed_mult", 1.0)),
		"portal_used": bool(parent.get("portal_used", false)),
		"fn2": "" if parent.get("fn2", "") == "incubator" else String(parent.get("fn2", "")),
	}
	_inherit_context(parent, child)
	return child

## Preserve wave membership, the branch actually taken and the temporal
## loop budget. A missing key stays absent, particularly td_progress before
## the first transfer. The sim gives each child its own route ID.
static func _inherit_context(parent: Dictionary, child: Dictionary) -> void:
	for key in ["wave","merge_waves","arm","td_count","td_progress","_agit_boost","_agit_base","_agit_t"]:
		if parent.has(key):
			child[key] = parent[key]


static func _conductor_links(e: Dictionary, enemies: Array, pos: Callable) -> Array:
	var origin: Vector2 = pos.call(e)
	var eid: int = int(e.get("id", -1))
	var cands: Array = []
	for o in enemies:
		if int(o.get("id", -2)) == eid or float(o.get("hp", 0.0)) <= 0.0:
			continue
		var d: float = origin.distance_to(pos.call(o))
		if d <= CONDUCTOR_RADIUS:
			cands.append({"e": o, "d": d, "id": int(o.get("id", 0))})
	cands.sort_custom(func(x, y) -> bool:
		if float(x["d"]) == float(y["d"]):
			return int(x["id"]) < int(y["id"])
		return float(x["d"]) < float(y["d"]))
	var links: Array = []
	for i in range(mini(CONDUCTOR_LINKS, cands.size())):
		links.append(cands[i]["e"])
	return links

static func _parasite_penalty(enemies: Array, exclude: Dictionary) -> int:
	var eid: int = int(exclude.get("id", -1))
	var count: int = 0
	for o in enemies:
		if int(o.get("id", -2)) == eid:
			continue
		if _has_fn(o, "parasite") and float(o.get("hp", 0.0)) > 0.0:
			if count<PARASITE_PENALTY_MAX and int(exclude.get("reward",0))>count:
				act(o,"siphon")
			count += 1
	return mini(count * PARASITE_PENALTY, PARASITE_PENALTY_MAX)

static func _remove_by_id(enemies: Array, id: int) -> void:
	for i in range(enemies.size()):
		if int(enemies[i].get("id", -99999)) == id:
			enemies.remove_at(i)
			return

static func _dist(a: Dictionary, b: Dictionary, pos: Callable) -> float:
	var pa: Vector2 = pos.call(a)
	var pb: Vector2 = pos.call(b)
	return pa.distance_to(pb)
