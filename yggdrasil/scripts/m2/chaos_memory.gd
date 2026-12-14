extends RefCounted
## Endless-run weather. Observations are evaluated at wave boundaries only.
const Catalog := preload("res://scripts/weather/catalog.gd")
const Observations := preload("res://scripts/weather/observations.gd")
const Mutations := preload("res://scripts/weather/mutations.gd")
const EVENTS := Catalog.EVENTS
const FIRST := 5
const INTERVAL := 3
var known: Array = []
var pending := ""
var cause := ""
var last := ""
var next_allowed := FIRST
var notice := ""
var stats := Observations.counters()
var hunting := false
var active := ""
var active_wave := 0

func record(e: Dictionary) -> void:
	Observations.death(stats,e)

func launched(enemies: Array,count: int) -> void:
	stats.overlap = maxi(stats.overlap,count)
	if count>1: Mutations.signal_pack(enemies,"overlap")

func combo(enemies: Array) -> void:
	stats.chorus += 1
	Mutations.signal_pack(enemies,"chorus")

func resolve(s) -> void:
	var n: int = s.next_wave()
	var measured := stats
	stats = Observations.counters()
	if n<next_allowed or not pending.is_empty() or not hunt(n).is_empty(): return
	var causes := Observations.collect(s,measured)
	# Prefer a new response. Rotate learned ones when several builds persist.
	var repeats := []
	for id in EVENTS:
		if not causes.has(id): continue
		if id not in known:
			pending = id
			break
		repeats.append(id)
	if pending.is_empty() and not repeats.is_empty():
		pending = repeats[(repeats.find(last)+1)%repeats.size()]
	if not pending.is_empty(): cause = causes[pending]

func title() -> String:
	return EVENTS[pending].title if EVENTS.has(pending) else ""

func detail() -> String:
	if pending.is_empty(): return ""
	return "%s · %s\n%s" % [title(),cause,EVENTS[pending].effect]

func hunt(n: int) -> Dictionary:
	return Catalog.hunt(known,n)

# The HUD and wave launcher consume exactly the same immutable decision.
func forecast(n: int,plan: Array) -> Dictionary:
	var decision := {"hunt":{},"weather":"","mutations":{}}
	var quarry := hunt(n)
	if pending.is_empty() and quarry.is_empty(): return decision
	var carriers := []
	for i in range(1,plan.size()):
		if plan[i]=="normal": carriers.append(i)
	if carriers.is_empty(): return decision
	if not quarry.is_empty() and carriers[0]==1:
		decision.hunt = quarry
		for i in carriers.slice(1,3):
			decision.mutations[i] = quarry.escort
	elif not pending.is_empty():
		decision.weather = pending
		decision.mutations[carriers.front()] = pending
		if carriers.size()>1: decision.mutations[carriers.back()] = pending
	return decision

func prepare(entry: Dictionary) -> void:
	notice = ""
	var decision := forecast(entry.wave,entry.plan)
	if not decision.hunt.is_empty():
		entry.hunt = decision.hunt
		entry.mutations = decision.mutations
		hunting = true
		notice = "На охоту вышел "+entry.hunt.name
		if not entry.mutations.is_empty():
			notice += "\n"+EVENTS[entry.hunt.escort].effect
		return
	if decision.weather.is_empty(): return
	notice = detail()
	entry.mutations = decision.mutations
	entry.weather = pending
	active = pending
	active_wave = entry.wave
	if pending not in known: known.append(pending)
	last = pending
	pending = ""
	cause = ""
	next_allowed = entry.wave+INTERVAL

func finished(remaining: Array) -> void:
	hunting = false
	active = ""
	active_wave = 0
	for entry in remaining:
		if entry.has("hunt"): hunting = true
		if entry.has("weather"):
			active = entry.weather
			active_wave = entry.wave

static func imprint(e: Dictionary,id: String) -> void:
	Mutations.imprint(e,id)

static func react(e: Dictionary,dt: float,enemies: Array = []) -> void:
	Mutations.react(e,dt,enemies)

func snapshot() -> Dictionary:
	return {"known":known.duplicate(),"pending":pending,"cause":cause,"last":last,"next":next_allowed}

func restore(data: Variant) -> void:
	if not data is Dictionary: return
	if data.get("known") is Array:
		for id in data.known:
			if id is String and EVENTS.has(id) and id not in known: known.append(id)
	if data.get("pending") is String and EVENTS.has(data.pending):
		pending = data.pending
		cause = str(data.get("cause","Хаос запомнил оборону")).left(70)
	if data.get("last") in known: last = data.last
	if typeof(data.get("next")) in [TYPE_INT,TYPE_FLOAT]:
		next_allowed = maxi(FIRST,int(data.next))
