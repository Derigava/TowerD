extends RefCounted
const Geo := preload("res://scripts/m2/placement.gd")

static func counters() -> Dictionary:
	return {"dead":0,"fire":0,"venom":0,"frost":0,"charge":0,"loop":0}

static func death(stats: Dictionary,e: Dictionary) -> void:
	stats.dead += 1
	if e.get("fire_kill",false) or e.get("burn",0)>0: stats.fire += 1
	if e.get("poison",0)>0 or e.get("toxin_kill",false): stats.venom += 1
	if e.get("frost",0)>0 or e.get("holds",{}).has("ice") or e.get("fracture",0)>0: stats.frost += 1
	if e.get("charge",0)>0 or e.get("discharged",false): stats.charge += 1

static func collect(s,stats: Dictionary) -> Dictionary:
	var causes := {}
	var descriptions := {"fire":"Горели","venom":"Отравлены","frost":"Скованы льдом","charge":"Поражены током"}
	for id in descriptions:
		if stats.dead>=6 and stats[id]*2>=stats.dead:
			causes[id] = "%s %d из %d" % [descriptions[id],stats[id],stats.dead]
	if stats.loop>=maxi(4,ceili(stats.dead*0.4)): causes.loop = "Возвратов за волну %d" % stats.loop
	var covered := {}
	var total := 0
	var gold := 0
	var beam := 0
	var cells: Array = []
	for c in s.towers:
		var id: String = s.towers[c].id
		var cost: int = s._invest.get(c,0)
		total += cost
		if id in ["collector","transmute"]: gold += cost
		if id=="laser": beam = maxi(beam,s.lasers.line(s,c).size())
		if id!="roots": continue
		if cells.is_empty(): cells = s.route_cells().keys()
		var radius: float = s.tower_range(c)
		for cell in cells:
			if Geo.point(c).distance_squared_to(Geo.point(cell))<=radius*radius:
				covered[cell] = true
	if total>=150 and gold*3>=total: causes.gold = "В добычу вложено %d из %d" % [gold,total]
	if not cells.is_empty() and covered.size()*2>=cells.size():
		causes.roots = "Лоза покрыла %d из %d клеток" % [covered.size(),cells.size()]
	if beam>=4: causes.beam = "Лазеров в цепи %d" % beam
	return causes
