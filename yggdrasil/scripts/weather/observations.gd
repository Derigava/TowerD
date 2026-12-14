extends RefCounted
const Geo := preload("res://scripts/m2/placement.gd")

static func counters() -> Dictionary:
	return {"dead":0,"fire":0,"venom":0,"frost":0,"curse":0,"charge":0,
		"loop":0,"chorus":0,"mines":0,"overlap":0}

static func death(stats: Dictionary,e: Dictionary) -> void:
	stats.dead += 1
	if e.get("fire_kill",false): stats.fire += 1
	if e.get("poison",0)>0 or e.get("toxin_kill",false): stats.venom += 1
	if e.get("frozen",0)>0 or e.get("slow",0)>0: stats.frost += 1
	if e.get("curse",0)>0 or e.get("debt",0)>0: stats.curse += 1
	if e.get("charge",0)>0 or e.get("discharged",false): stats.charge += 1

static func collect(s,stats: Dictionary) -> Dictionary:
	var causes := {}
	var descriptions := {"fire":"Огонь добил","venom":"Отравлены","frost":"Скованы",
		"curse":"Прокляты","charge":"Поражены током"}
	for id in descriptions:
		if stats.dead>=6 and stats[id]*2>=stats.dead:
			causes[id] = "%s %d из %d" % [descriptions[id],stats[id],stats.dead]
	if stats.loop>=3: causes.loop = "Переносов через петлю %d" % stats.loop
	if stats.mines>=4: causes.mines = "Сработало мин %d" % stats.mines
	if stats.chorus>=3: causes.chorus = "Комбо за бой %d" % stats.chorus
	if stats.overlap>=3: causes.overlap = "Одновременных волн %d" % stats.overlap
	_board(s,causes)
	return causes

# Sample each physical road cell once, including the common fork tail.
static func _board(s,causes: Dictionary) -> void:
	var cells: Array = s.route_cells().keys()
	var covered := {}
	var widest := 0
	var total := 0
	var gold := 0
	var peak := 0
	var beam := 0
	var links := 0
	for c in s.towers:
		var tower: Dictionary = s.towers[c]
		var id: String = tower.id
		var cost: int = s._invest.get(c,0)
		total += cost
		if id in ["collector","transmute"]: gold += cost
		if id in s.ATTACKERS:
			peak = maxi(peak,cost)
			links = maxi(links,tower.get("mods",[]).size())
		if id=="laser": beam = maxi(beam,s.lasers.line(s,c).size())
		if id not in ["roots","fire","rocket","tentacles","electric"]: continue
		var radius: float = s.tower_range(c)
		var origin := Geo.point(c)
		var count := 0
		for cell in cells:
			if origin.distance_squared_to(Geo.point(cell))<=radius*radius:
				count += 1
				if id=="roots": covered[cell] = true
		widest = maxi(widest,count)
	if total>=150 and gold*3>=total: causes.gold = "В добычу вложено %d из %d" % [gold,total]
	if not cells.is_empty() and covered.size()*2>=cells.size():
		causes.roots = "Лоза покрыла %d из %d клеток" % [covered.size(),cells.size()]
	if beam>=4: causes.beam = "Лазеров в цепи %d" % beam
	if links>=3: causes.links = "Связей у одной башни %d" % links
	if not cells.is_empty() and widest*2>=cells.size():
		causes.reach = "Одна зона охватила %d из %d клеток" % [widest,cells.size()]
	if peak>=150 and peak*2>=total: causes.focus = "В одну башню вложено %d из %d" % [peak,total]
