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
var _cell_info_cache: Dictionary = {} # cell -> [revision, id, mod bits, near_electric]
