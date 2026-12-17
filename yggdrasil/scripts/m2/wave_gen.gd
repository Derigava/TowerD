extends RefCounted
## Wave generator: an ENDLESS, deterministic difficulty progression.
##
## Working balance hypothesis — NOT final:
##   * health   H(n)  = 20 * 1.11^(n-1) **bounded by** a log-domain ramp:
##                      20 * BASE^(n-1) * (p / BASE)  where p = 1 + LN(n) * (BASE-1) * SLOW
##     The pure exponential would make wave 300 ~1e13 hp; the log ramp keeps the
##     health curve smooth (no jump at the cap by construction) while still rising
##     strictly every wave, so late waves are hard but reachable.
##   * count    grows ~0.55 per wave, capped (a screen can only hold so many).
##   * interval between spawns shrinks slowly (floored).
##   * speed    grows log-linearly, capped (a hard wall on walking speed).
##   * kinds    new chaos functions appear in a fixed order, then BECOME MORE
##              COMMON — difficulty is mixed, not just HP.
##   * periodic spikes every SPIKE_EVERY waves (x1.25 health, one extra special).
##   * economy  kill reward grows log-linearly, so income tracks health cost.
##
## Waves 1..10 reproduce the historical hand-tuned opening (healer at 3, merge at 6,
## split at 7, parasite/conductor at 8, incubator at 9, the full mix at 10), and the
## numeric curve joins it at wave 10 without a jump.

const BASE_HP: float = 20.0
const HP_GROWTH: float = 1.11
## Log-domain ramp: p(n) = 1 + ln(n) * (HP_GROWTH - 1) * SLOW_RAMP
const SLOW_RAMP: float = 6.0
const HP_PER_WAVE_FLOOR: float = 0.10   ## health must strictly grow (min +10%/wave)
const HP_MAX: float = 1.0e11            ## absolute sanity bound for the float pool

const COUNT_BASE: int = 6
const COUNT_GROWTH: float = 0.55
const COUNT_CAP: int = 40
const INTERVAL_BASE: float = 1.0
const INTERVAL_DECAY: float = 0.985
const INTERVAL_FLOOR: float = 0.35
const SPEED_BASE: float = 1.2
const SPEED_GROWTH: float = 0.016
const SPEED_CAP: float = 2.4

const REWARD_BASE: int = 3
const REWARD_GROWTH: float = 0.045
const REWARD_CAP: int = 60

const SPIKE_EVERY: int = 10
const SPIKE_MULT: float = 1.25

## The historical 10-wave opening (WAVES in old sim.gd). `specials` maps a chaos
## kind to its count; leftovers are `normal`, healers are appended last.
const OPENING: Array = [
	{"count": 6, "interval": 1.0, "hp": 20.0, "speed": 1.2, "healers": 0, "specials": {}},
	{"count": 8, "interval": 0.9, "hp": 26.0, "speed": 1.2, "healers": 0, "specials": {}},
	{"count": 8, "interval": 0.85, "hp": 34.0, "speed": 1.3, "healers": 1, "specials": {}},
	{"count": 6, "interval": 1.8, "hp": 86.0, "speed": 1.65, "healers": 2, "specials": {}},
	{"count": 16, "interval": 0.35, "hp": 38.0, "speed": 1.4, "healers": 2, "specials": {}},
	{"count": 9, "interval": 0.7, "hp": 56.0, "speed": 1.35, "healers": 0, "specials": {"merge": 3}},
	{"count": 10, "interval": 0.68, "hp": 60.0, "speed": 1.35, "healers": 0, "specials": {"split": 3}},
	{"count": 10, "interval": 0.66, "hp": 64.0, "speed": 1.4, "healers": 0, "specials": {"parasite": 3, "conductor": 2}},
	{"count": 11, "interval": 0.64, "hp": 70.0, "speed": 1.4, "healers": 0, "specials": {"incubator": 3, "merge": 2}},
	{"count": 12, "interval": 0.6, "hp": 76.0, "speed": 1.45, "healers": 0, "specials": {"agitator": 3, "split": 2, "conductor": 2, "parasite": 2}},
]
## The generated curve is blended onto the opening so wave 10 of the formula
## connects exactly to the hand-tuned wave 10 (no step at the join).
const JOIN_WAVE: int = 10
# Campaign pressure peaks before the first crowd and converges at wave ten.
const EARLY_LOAD: Array[float] = [1.40,1.42,1.38,1.16,1.24,1.22,1.18,1.14,1.08,1.0]

## --- the finite campaign (waves 11..50) --------------------------------------
## The endless ramp above is unbounded by design (1.11^n keeps growing), so a
## 50-wave run on it demands ~430 000 health on wave 50 while the whole board
## delivers ~40 000 damage per wave: unreachable. The campaign therefore has its
## OWN curve for waves > JOIN_WAVE, and only the health changes — count, interval,
## speed, healers, chaos functions and the reward budget stay exactly the endless
## ones, so nothing is eased through the composition.
##
## Shape: hp(n) = hp(JOIN_WAVE) * (n / JOIN_WAVE)^CAMP_EXP * load(n).
## A power law (not the endless exponential) makes the relative step fall every
## wave, which is what a board looks like: damage grows with the cumulative income
## of the run, and that income grows far slower than 1.11^n. Anchored at wave 10,
## so the join has no step at all.
const CAMP_EXP: float = 1.09
## Noticeable tests every CAMP_TEST_EVERY waves from CAMP_TEST_FROM (health only),
## each followed by a breather the very next wave.
const CAMP_TEST_FROM: int = 15
const CAMP_TEST_EVERY: int = 5
const CAMP_TEST_MULT: float = 1.18
const CAMP_BREATHER_MULT: float = 0.90
## Mode tag the simulation passes to route the configuration (see sim.wave_config).
const MODE_CAMPAIGN: String = "campaign"

## When each chaos function starts appearing, and how fast it gets common.
const SPECIALS: Array = [
	{"kind": "merge", "from": 6, "cap": 5},
	{"kind": "split", "from": 7, "cap": 5},
	{"kind": "parasite", "from": 8, "cap": 4},
	{"kind": "conductor", "from": 8, "cap": 5},
	{"kind": "incubator", "from": 9, "cap": 4},
	{"kind": "agitator", "from": 10, "cap": 5},
]
const HEALER_CAP: int = 4


## Pure health curve for wave `n` (1-based).
static func health(n: int) -> float:
	var w: int = maxi(1, n)
	var x: float = float(w - 1)
	var p: float = 1.0 + log(float(w) + 1.0) * (HP_GROWTH - 1.0) * SLOW_RAMP
	var h: float = BASE_HP * pow(HP_GROWTH, x) * (p / HP_GROWTH)
	h = maxf(h, BASE_HP * (1.0 + HP_PER_WAVE_FLOOR) ** float(w - 1))
	return minf(HP_MAX, h)


## Blend the hand-tuned opening onto the generated curve (waves 1..JOIN_WAVE).
static func _blend(n: int, formula: float, opening: float) -> float:
	if n > JOIN_WAVE:
		return formula
	var t: float = float(n - 1) / float(JOIN_WAVE - 1)
	return opening * (1.0 - t) + formula * t


## True on a campaign test wave (a visible difficulty spike, health only).
static func campaign_test(n: int) -> bool:
	return n >= CAMP_TEST_FROM and n % CAMP_TEST_EVERY == 0


## True on the breather right after a campaign test wave.
static func campaign_breather(n: int) -> bool:
	return n > CAMP_TEST_FROM and n % CAMP_TEST_EVERY == 1


## Health multiplier of the campaign curve on wave `n` (1.0 on a plain wave).
static func campaign_load(n: int) -> float:
	if campaign_test(n):
		return CAMP_TEST_MULT
	if campaign_breather(n):
		return CAMP_BREATHER_MULT
	return 1.0


## Health of ONE enemy on the campaign curve (waves > JOIN_WAVE). Anchored at the
## join, so hp(JOIN_WAVE + 1) is a normal step from the opening, never a jump.
static func campaign_health(n: int) -> float:
	var w: int = maxi(JOIN_WAVE + 1, n)
	return health(JOIN_WAVE) * pow(float(w) / float(JOIN_WAVE), CAMP_EXP) * campaign_load(w)


## Wave count for the generated part — ONE formula for both modes, so the campaign
## can never be eased by thinning the wave out.
## Full wave configuration for wave `n` (1-based, unbounded). Deterministic.
## `map` is the maps.gd entry (may be {}) and scales hp/speed by its tuning.
## `mode` routes the curve: "campaign" gives waves 11..50 the finite campaign
## health (see CAMP_* above); any other value keeps the endless ramp untouched.
## Count, interval, speed, healers, functions and reward are IDENTICAL in both
## modes — the campaign is retuned by health alone.
static func wave_config(n: int, map: Dictionary = {}, mode: String = "") -> Dictionary:
	var w: int = maxi(1, n)
	var campaign: bool = mode == MODE_CAMPAIGN
	var tuning: Dictionary = map.get("tuning", {})
	var map_hp: float = float(tuning.get("hp", 1.0))
	var map_speed: float = float(tuning.get("speed", 1.0))
	var formula_hp: float = health(w)
	var opener: Dictionary = OPENING[w - 1] if w <= OPENING.size() else {}
	var opening_hp: float = float(opener.get("hp", formula_hp))
	var hp: float = _blend(w, formula_hp, opening_hp) * map_hp
	var spike: bool = w > OPENING.size() and is_spike(w)
	if campaign and w > JOIN_WAVE:
		hp = campaign_health(w) * map_hp
		spike = campaign_test(w)
	elif spike:
		hp *= SPIKE_MULT
	if campaign and w <= JOIN_WAVE:
		hp *= EARLY_LOAD[w - 1]
	# Longer routes let the same tower hit several bends. Ramp after the
	# opening so the extra exposure matters most during late challenges.
	if campaign and map.get("id","origin") != "origin":
		var peak := 0.32 if map.id == "fork" else 0.48
		hp *= 1.0 + peak*smoothstep(5.0,50.0,float(w))
	var count: int = int(opener.get("count", mini(COUNT_CAP, COUNT_BASE + int(floor(float(w - 1) * COUNT_GROWTH)))))
	if w > JOIN_WAVE:
		count = mini(COUNT_CAP, COUNT_BASE + int(floor(float(w - 1) * COUNT_GROWTH)))
	var interval: float = float(opener.get("interval", maxf(INTERVAL_FLOOR, INTERVAL_BASE * pow(INTERVAL_DECAY, float(w - 1)))))
	if w > JOIN_WAVE:
		interval = maxf(INTERVAL_FLOOR, INTERVAL_BASE * pow(INTERVAL_DECAY, float(w - 1)))
	var speed: float = float(opener.get("speed", minf(SPEED_CAP, SPEED_BASE + SPEED_GROWTH * log(float(w)))))
	if w > JOIN_WAVE:
		speed = minf(SPEED_CAP, SPEED_BASE + SPEED_GROWTH * log(float(w)) + 0.05 * log(float(w)))
	speed *= map_speed
	var healers: int = int(opener.get("healers", 0))
	var specials: Dictionary = (opener.get("specials", {}) as Dictionary).duplicate() if opener.has("specials") else {}
	if w > JOIN_WAVE:
		specials = _specials_for(w, count)
		healers = HEALER_CAP if w % 7 == 0 else mini(HEALER_CAP, 1 + int(float(w) / 25.0))
	if w > OPENING.size() and is_spike(w):
		# Composition follows the WAVE, not the mode: every 10th wave carries one of
		# the strongest available functions in both modes, so a campaign test wave
		# never differs in its roster — only in health.
		var extra_kind: String = _available_kinds(w)[-1]
		specials[extra_kind] = int(specials.get(extra_kind, 0)) + 1
	var special_total: int = 0
	for k in specials:
		special_total += int(specials[k])
	# never let the mix crowd out the plain body of the wave
	if special_total + healers > count:
		var room: int = maxi(0, count - healers)
		var trimmed: Dictionary = {}
		var used: int = 0
		for s in SPECIALS:
			var k: String = String(s["kind"])
			if not specials.has(k):
				continue
			var want: int = mini(int(specials[k]), room - used)
			if want > 0:
				trimmed[k] = want
				used += want
		specials = trimmed
		healers = mini(healers, maxi(0, count - used))
	return {
		"count": count,
		"interval": interval,
		"hp": hp,
		"speed": speed,
		"healers": healers,
		"specials": specials,
		"reward": reward(w),
		# Reported flag keeps the historical endless semantics for waves 1..10
		# (wave 10 was always marked) — compatibility with the old configs/UI.
		"spike": spike or (w <= OPENING.size() and is_spike(w)),
	}


static func is_spike(n: int) -> bool:
	return n >= SPIKE_EVERY and n % SPIKE_EVERY == 0


## Every chaos kind that may appear on wave `n`.
static func _available_kinds(n: int) -> Array:
	var out: Array = []
	for s in SPECIALS:
		if n >= int(s["from"]):
			out.append(String(s["kind"]))
	if out.is_empty():
		out.append("merge")
	return out


static func _specials_for(n: int, count: int) -> Dictionary:
	var out: Dictionary = {}
	for s in SPECIALS:
		var from: int = int(s["from"])
		if n < from:
			continue
		var kind: String = String(s["kind"])
		var cap: int = int(s["cap"])
		# share of the wave: starts at 1 right when it unlocks, grows ~1 per 12 waves
		var want: int = 1 + int(floor(float(n - from) / 12.0))
		want = mini(cap, mini(want, maxi(1, int(float(count) * 0.2))))
		if want > 0:
			out[kind] = want
	return out


## Material for killing one enemy of wave `n` (the per-enemy reward budget).
static func reward(n: int) -> int:
	var w: int = maxi(1, n)
	return clampi(REWARD_BASE + int(floor(REWARD_GROWTH * float(w) * log(float(w) + 1.0))), REWARD_BASE, REWARD_CAP)


## Russian, one-line description of the wave for the HUD strip.
static func preview(n: int, map: Dictionary, chaos_names: Dictionary, mode: String = "", cfg: Dictionary = {}) -> String:
	if cfg.is_empty(): cfg = wave_config(n, map, mode)
	var text := "Волна %d: %d врагов, здоровье %d" % [n, int(cfg["count"]), int(round(float(cfg["hp"])))]
	if cfg.has("formation"): text += " · %s · фаз %d" % [cfg.formation,cfg.phases.size()]
	else: text += ", интервал %.2f с" % float(cfg["interval"])
	var healers: int = int(cfg["healers"])
	if healers > 0:
		text += ", лекарей: %d" % healers
	var specials: Dictionary = cfg["specials"]
	if not specials.is_empty():
		var labels: Array = []
		for k in specials:
			labels.append("%s×%d" % [String(chaos_names.get(k, k)), int(specials[k])])
		text += ", функции: " + ", ".join(labels)
	if bool(cfg["spike"]):
		text += " · скачок сложности"
	return text + "."
