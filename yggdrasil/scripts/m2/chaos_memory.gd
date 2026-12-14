extends RefCounted
## Endless only. Read one resolved field, then commit a forecast for a future
## wave. No random draws, combat-time scans of the board or profile bonuses.
const Geo := preload("res://scripts/m2/placement.gd")
# Title, visible cause, new behaviour, inherited chaos function.
const EVENTS := {
	"roots":["Пробуждение терновника","Лоза заняла полпути","Возбудители подгоняют хвост колонны","agitator"],
	"fire":["Рождённые в пламени","Горела половина павших","Носитель сбрасывает огонь и делает рывок","healer"],
	"venom":["Линька","Яд на половине павших","Первое отравление заставит носителя разделиться при гибели","split"],
	"frost":["Ледоход","Колонну держат в оковах","После остановки носитель ускоряется","agitator"],
	"gold":["Десятина","Треть вложений ушла в добычу","Два паразита крадут добычу, пока живы","parasite"],
	"beam":["Раскол света","Четыре лазера в цепи","Проводники делят удар с соседями","conductor"],
	"reach":["Пустая оболочка","Зона накрывает полпути","На месте убитого остаются два малых тела","split"],
	"loop":["Без возврата","Петля вернула троих","Разведчики уже прошли через портал","incubator"],
	"chorus":["Второй голос","Три комбо за бой","Инкубаторы выпускают подкрепления после залпа","incubator"],
	"focus":["Многоголовый","Половина вложений в одну башню","Передовые бойцы делятся при гибели","split"]
}
var known: Array = []
var pending := ""
var last := ""
var next_allowed := 5
var notice := ""
var stats := {}
var hunting := false

func reset_counts() -> void:
	stats = {"dead":0,"fire":0,"venom":0,"frost":0,"loop":0,"chorus":0}

func _init() -> void:
	reset_counts()

func record(e: Dictionary) -> void:
	stats.dead += 1
	if e.get("burn",0)>0: stats.fire += 1
	if e.get("poison",0)>0: stats.venom += 1
	if e.get("frozen",0)>0 or e.get("slow",0)>0: stats.frost += 1
	if e.get("td_count",0)>0 or e.get("portal_used",false): stats.loop += 1

func _observations(s) -> Array:
	var triggers := []
	for k in ["fire","venom","frost"]:
		if stats.dead>=6 and stats[k]*2>=stats.dead:
			triggers.append(k)
	if stats.loop>=3: triggers.append("loop")
	if stats.chorus>=3: triggers.append("chorus")
	var total := 0
	var gold := 0
	var peak := 0
	var covered := {}
	var large := false
	var beam := false
	var routes: Array = s._portal_routes(s.path,s.Maps.resolve(s.map_id))
	var segments := 0
	for route in routes: segments += route.size()
	for c in s.towers:
		var id: String = s.towers[c].id
		var cost: int = s._invest.get(c,0)
		total += cost
		if id in ["collector","transmute"]:
			gold += cost
		if id in s.ATTACKERS:
			peak = maxi(peak,cost)
		if id=="laser" and s.lasers.line(s,c).size()>=4:
			beam = true
		if id not in ["roots","fire","rocket","tentacles","electric"]:
			continue
		var radius: float = s.tower_range(c)
		var origin := Geo.point(c)
		var index := 0
		var count := 0
		for route in routes:
			for cell in route:
				if origin.distance_squared_to(Geo.point(cell)) <= radius*radius:
					count += 1
					if id=="roots": covered[index] = true
				index += 1
		if count*2>=segments: large = true
	if total>=150 and 3*gold>=total: triggers.append("gold")
	if segments>0 and covered.size()*2>=segments: triggers.append("roots")
	if beam: triggers.append("beam")
	if large: triggers.append("reach")
	if peak>=150 and 2*peak>=total: triggers.append("focus")
	return triggers

func resolve(s) -> void:
	var n: int = s.next_wave()
	if n>=next_allowed and pending.is_empty() and hunt(n).is_empty():
		var pool := _observations(s)
		for id in pool:
			if id not in known:
				pending = id
				break
		if pending.is_empty() and not pool.is_empty():
			pending = pool[1] if pool.size()>1 and pool[0]==last else pool[0]
	reset_counts()

func title() -> String:
	return EVENTS[pending][0] if EVENTS.has(pending) else ""

func detail() -> String:
	if pending.is_empty(): return ""
	var rule: Array = EVENTS[pending]
	return "%s · %s. %s" % [rule[0],rule[1],rule[2]]

func prepare(entry: Dictionary) -> void:
	notice = ""
	var quarry := hunt(entry.wave)
	if not quarry.is_empty() and entry.plan.size()>1 and entry.plan[1]=="normal":
		entry.hunt = quarry
		hunting = true
		notice = "На охоту вышел "+quarry.name+" · "+EVENTS[quarry.escort][2]
		entry.mutations = {}
		for i in range(2,entry.plan.size()):
			if entry.plan[i]=="normal":
				entry.mutations[i] = quarry.escort
				if entry.mutations.size()==2: break
		return
	if pending.is_empty(): return
	# Keep the vanguard and all scheduled specials. Only ordinary slots mutate.
	var slots := []
	for i in range(1,entry.plan.size()):
		if entry.plan[i]=="normal":
			slots.append(i)
	if slots.is_empty(): return
	notice = detail()
	entry.mutations = {slots[0]:pending}
	if slots.size()>1:
		entry.mutations[slots.back()] = pending
	if pending not in known:
		known.append(pending)
	last = pending
	pending = ""
	next_allowed = entry.wave+3

static func imprint(e: Dictionary,id: String) -> void:
	e.adaptation = id
	match id:
		"loop":
			e.portal_used = true
			e.td_count = 99
		"venom": pass # The split gene only activates on exposure.
		_: e.fn2 = EVENTS[id][3]

static func react(e: Dictionary,dt: float) -> void:
	if e.get("rush",0)>0:
		e.rush = maxf(0,e.rush-dt)
	match e.adaptation:
		"venom":
			if e.get("poison",0)>0: e.fn2 = "split"
		"fire":
			if e.get("burn",0)>0 and not e.has("rush"):
				e.burn = 0.0
				e.rush = 0.8
		"frost":
			if e.get("frozen",0)>0 or e.get("slow",0)>0:
				e.was_held = true
			elif e.get("was_held",false) and not e.has("rush"):
				e.rush = 0.8

func snapshot() -> Dictionary:
	return {"known":known.duplicate(),"pending":pending,"last":last,"next":next_allowed}

func restore(data: Variant) -> void:
	if not data is Dictionary: return
	if data.get("known") is Array:
		for id in data.known:
			if id is String and EVENTS.has(id) and id not in known: known.append(id)
	if data.get("pending") is String and EVENTS.has(data.pending): pending = data.pending
	if data.get("last") in known: last = data.last
	if typeof(data.get("next")) in [TYPE_INT,TYPE_FLOAT]:
		next_allowed = maxi(5,int(data.next))

# First adaptation supplies the moveset, second supplies the escort.
# Remember only discoveries made during this defence.
const PROFILES := {"fire":40,"venom":20,"gold":30,"beam":10,"reach":10,
	"roots":30,"loop":40,"chorus":50,"focus":20,"frost":50}
const NAMES := {"fire":"Углеглот","venom":"Линялый","gold":"Мытник","beam":"Стеклорез","reach":"Полый",
	"roots":"Терновник","loop":"Скиталец","chorus":"Звонарь","focus":"Двуликий","frost":"Ледокол"}
const EPITHETS := {"fire":"пепла","venom":"яда","gold":"дани","beam":"света","reach":"пустоты",
	"roots":"чащи","loop":"петли","chorus":"эха","focus":"раскола","frost":"зимы"}

func hunt(n: int) -> Dictionary:
	if n<=0 or n%10!=0 or known.size()<2:
		return {}
	var a: String = known[-2]
	var b: String = known[-1]
	return {"name":NAMES[a]+" "+EPITHETS[b],"profile":PROFILES[a],"escort":b}
