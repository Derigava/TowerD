extends RefCounted
const Catalog := preload("res://scripts/weather/catalog.gd")
const Observations := preload("res://scripts/weather/observations.gd")
const World := preload("res://scripts/weather/world.gd")
const EVENTS := Catalog.EVENTS
const FIRST := 10
const INTERVAL := 12
const WINDOW := 7
const REQUIRED := 5
var reactions := preload("res://scripts/weather/reactions.gd").new()
var responses := {}
var world := World.new()
var known: Array = []
var history: Array = []
var pending := ""
var cause := ""
var next_allowed := FIRST
var notice := ""
var announcing := false
var hunting := false
var revision := 0
var _waves := {}
var active: String:
	get: return known.back() if not known.is_empty() else ""

func sample(wave: int) -> Dictionary:
	if not _waves.has(wave): _waves[wave] = Observations.counters()
	return _waves[wave]

func record(e: Dictionary) -> void:
	if not e.has("born"): Observations.death(sample(e.get("wave",0)),e)

func resolve(s,wave: int) -> void:
	var evidence := Observations.collect(s,sample(wave))
	_waves.erase(wave)
	if reactions.state.tithe: evidence.gold="Десятина"
	history.append(evidence)
	if history.size()>WINDOW: history.pop_front()
	revision += 1
	if not s.adaptive(): return
	if s.next_wave()<next_allowed or not pending.is_empty(): return
	var trend := leading()
	if trend.count<REQUIRED: return
	pending = trend.id
	for i in range(history.size()-1,-1,-1):
		if history[i].has(pending):
			cause = history[i][pending]+" · %d волн из %d" % [trend.count,history.size()]
			break

func leading() -> Dictionary:
	var trend := {"id":"","count":0}
	for id in EVENTS:
		if id in known: continue
		var count := 0
		for row in history:
			if row.has(id): count += 1
		if count>trend.count: trend = {"id":id,"count":count}
	return trend

func omen(n: int) -> String:
	if not pending.is_empty(): return EVENTS[pending].title
	var trend := leading()
	if trend.count<2 or n<next_allowed-WINDOW: return ""
	return "%s · %d/%d" % [EVENTS[trend.id].title,mini(REQUIRED,trend.count),REQUIRED]

func detail() -> String:
	if pending.is_empty(): return ""
	var lines := PackedStringArray([EVENTS[pending].title+" · "+cause,EVENTS[pending].effect])
	for pair in Catalog.PAIRS:
		if (pair[0]==pending and pair[1] in known) or (pair[1]==pending and pair[0] in known):
			lines.append(pair[2]+" · "+pair[3])
	return "\n".join(lines)

func description(id: String) -> String:
	var lines := PackedStringArray([EVENTS[id].title,EVENTS[id].effect])
	for pair in Catalog.PAIRS:
		if id in [pair[0],pair[1]] and pair[0] in known and pair[1] in known:
			lines.append(pair[2]+" · "+pair[3])
	return "\n".join(lines)

func forecast(n: int,plan: Array) -> Dictionary:
	var hunt := {}
	if pending.is_empty() and plan.size()>1 and plan[1]=="normal":
		hunt = Catalog.hunt(known,n)
	return {"hunt":hunt,"weather":pending}

func prepare(s,entry: Dictionary) -> void:
	notice = ""
	announcing = not pending.is_empty()
	var decision := forecast(entry.wave,entry.plan)
	if not decision.hunt.is_empty():
		entry.hunt = decision.hunt
		hunting = true
		notice = "На охоту вышел "+entry.hunt.name
	if pending.is_empty(): return
	notice = EVENTS[pending].title
	known.append(pending)
	world.begin(s,pending)
	pending = ""
	cause = ""
	next_allowed = entry.wave+INTERVAL
	revision += 1

func snapshot() -> Dictionary:
	return {"version":2,"known":known.duplicate(),"pending":pending,"cause":cause,
		"next":next_allowed,"history":history.duplicate(true),"world":world.snapshot()}

func restore(s,data: Variant) -> void:
	# Former one-wave carriers are not evidence for permanent epochs.
	if not data is Dictionary or data.get("version",0)!=2: return
	if data.get("known") is Array:
		for id in data.known:
			if id is String and EVENTS.has(id) and id not in known: known.append(id)
	if data.get("pending") is String and EVENTS.has(data.pending) and data.pending not in known:
		pending = data.pending
		cause = str(data.get("cause","")).left(90)
	if typeof(data.get("next")) in [TYPE_INT,TYPE_FLOAT]:
		next_allowed = maxi(FIRST,int(data.next))
	if data.get("history") is Array:
		for row in data.history.slice(-WINDOW):
			if not row is Dictionary: continue
			var clean := {}
			for id in EVENTS:
				if row.get(id) is String: clean[id] = row[id].left(70)
			history.append(clean)
	world.restore(s,data.get("world",{}))
