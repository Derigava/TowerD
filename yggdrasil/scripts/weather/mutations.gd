extends RefCounted
const Catalog := preload("res://scripts/weather/catalog.gd")

static func imprint(e: Dictionary,id: String) -> void:
	e.adaptation = id
	var trait_id: String = Catalog.EVENTS[id].trait
	if not trait_id.is_empty(): e.fn2 = trait_id
	if id=="loop":
		e.portal_used = true
		e.td_count = 99

static func spend(e: Dictionary) -> void:
	e.spent_weather = true
	e.weather_flash = 0.42

static func signal_pack(enemies: Array,id: String) -> void:
	for e in enemies:
		if e.get("adaptation","")!=id or e.hp<=0 or e.has("spent_weather"): continue
		match id:
			"chorus":
				e.fn2 = "incubator"
				e.offspring_left = 1
				e._inc_t = 0.0
			"overlap": e.rush = 0.85
			_: continue
		spend(e)

static func disarm(e: Dictionary) -> bool:
	if e.get("adaptation","")!="mines" or e.has("spent_weather"): return false
	spend(e)
	return true

# Progress is meaningful only on one arm. Ties use spawn IDs rather than array order.
static func _neighbour(e: Dictionary,enemies: Array,behind: bool) -> Dictionary:
	var best := {}
	var distance := 1.65
	for other in enemies:
		if other.id==e.id or other.hp<=0 or other.has("warden") or other.has("shell"): continue
		if other.get("arm",0)!=e.get("arm",0): continue
		var gap: float = e.progress-other.progress
		if behind and gap<=0: continue
		gap = absf(gap)
		if gap<distance or (gap==distance and (best.is_empty() or other.id<best.id)):
			best = other
			distance = gap
	return best

static func react(e: Dictionary,dt: float,enemies: Array) -> void:
	if e.get("rush",0)>0: e.rush = maxf(0,e.rush-dt)
	if e.get("weather_flash",0)>0: e.weather_flash = maxf(0,e.weather_flash-dt)
	if e.has("spent_weather"): return
	if e.get("weather_wait",0)>0:
		e.weather_wait -= dt
		return
	match e.adaptation:
		"venom":
			if e.get("poison",0)<=0: return
			e.fn2 = "split"
		"fire":
			if e.get("burn",0)<=0 or e.hp<=0: return
			e.burn = 0.0
			e.rush = 0.8
		"frost":
			if e.get("frozen",0)>0 or e.get("slow",0)>0:
				e.was_held = true
				return
			if not e.has("was_held"): return
			e.rush = 0.8
		"roots","focus","charge","curse","links":
			if e.hp<=0 or enemies.is_empty() or not _assisted(e,enemies): return
		_: return
	spend(e)

static func _assisted(e: Dictionary,enemies: Array) -> bool:
	var id: String = e.adaptation
	match id:
		"focus":
			if e.hp>e.max_hp*0.5: return false
		"roots":
			if not e.has("in_briar"): return false
			e.erase("in_briar")
		"charge":
			if e.get("charge",0)<=0: return false
		"curse":
			if e.get("debt",0)<=0: return false
		"links":
			var marks := 0
			for key in ["burn","poison","curse","charge","frost","slow","frozen"]:
				if e.get(key,0)>0: marks += 1
			if marks<2: return false
	e.weather_wait = 0.15
	var peer := _neighbour(e,enemies,id in ["focus","roots","charge"])
	if peer.is_empty(): return false
	match id:
		"focus":
			var p: float = peer.progress
			peer.progress = e.progress
			e.progress = p
		"roots": peer.progress = e.progress
		"charge":
			e.charge = 0.0
			peer.rush = maxf(0.75,peer.get("rush",0))
		"curse":
			e.debt = 0.0
			e.doom = 0.0
		"links":
			if peer.get("poison",0)<=0 and peer.get("burn",0)<=0: return false
			peer.poison = 0.0
			peer.burn = 0.0
			peer.erase("venom")
	peer.healed = 0.32
	return true
