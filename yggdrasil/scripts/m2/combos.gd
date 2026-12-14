extends RefCounted
const Talents = preload("res://scripts/m2/talents.gd")

# Ordered from specific to general per initiator. The first letter fires.
const TYPES := {"B":"turret", "R":"rocket", "G":"laser", "Y":"electric",
	"T":"tentacles","C":"curse","F":"fire","I":"cold","D":"roots","S":"seeds","P":"poison",
	"a":"slow","h":"haste","p":"portal","x":"link","m":"collector","t":"transmute","e":"expander"}
const LEADS := "BRGTCFIYDSP"
const COLORS := {"B":Color("87ceff"), "R":Color("ff9574"), "G":Color("80f5bc"), "Y":Color("ffe78c"),
	"T":Color("e98fff"),"C":Color("ba91ff"),"F":Color("ff864b"),"I":Color("83eaff"),
	"D":Color("91d976"),"S":Color("ffce61"),"P":Color("bbec72")}
# Name, shared recovery, effect, power, radius.
const TABLE := {
	"GIh":["Северное сияние",7.0,"prism",185,2.2],
	"GF":["Плавильный луч",4.5,"fire",90,1.3],
	"GC":["Луч забвения",5.0,"execute",140,1.3],
	"Gp":["Обратный луч",7.0,"rewind",95,1.4],
	"YFI":["Грозовой фронт",8.0,"storm",195,2.7],
	"YI":["Полярный разряд",4.0,"stun",110,2.0],
	"Yh":["Перегрузка",2.8,"haste",100,1.8],
	"TCx":["Сплетение судеб",7.0,"share",230,2.5],
	"TDD":["Лес рук",6.5,"bind",195,2.8],
	"TC":["Жатва бездны",4.5,"execute",110,1.5],
	"TP":["Ядовитая хватка",4.2,"venom",85,1.55],
	"Ta":["Мёртвая хватка",6.0,"bind",68,1.45],
	"TT":["Воронка",5.0,"pull",105,1.8],
	"CTP":["Чёрная метка",7.5,"execute",235,2.15],
	"CYx":["Обет молнии",7.0,"storm",170,2.7],
	"CT":["Голод стаи",5.0,"share",145,2.0],
	"CP":["Моровое поветрие",5.5,"gas",100,2.0],
	"Cx":["Кровная связь",5.0,"hex",95,2.3],
	"Cp":["Долг времени",6.0,"rewind",100,1.75],
	"FIY":["Сердце бури",7.0,"blast",290,2.6],
	"FPR":["Кипящая смола",7.0,"venom",195,2.4],
	"FI":["Термошок",4.0,"blast",140,2.1],
	"FY":["Дуговая печь",4.5,"storm",140,2.1],
	"FD":["Лесной пожар",5.0,"fire",115,2.1],
	"Fh":["Второе пламя",2.8,"haste",85,1.7],
	"IFY":["Ледяная гроза",8.0,"void",170,2.4],
	"IDa":["Вечная мерзлота",9.5,"bind",115,2.1],
	"IF":["Хрупкий лёд",4.5,"shatter",110,1.7],
	"IY":["Иней",4.0,"stun",110,2.0],
	"IP":["Холодный яд",5.0,"venom",95,1.7],
	"Ia":["Остановка времени",6.0,"void",70,1.5],
	"DSm":["Золотая роща",8.0,"harvest",170,2.5],
	"DTI":["Терновая стена",7.0,"bind",160,2.6],
	"DS":["Подлесок",6.0,"sprout",90,1.7],
	"DF":["Угольные корни",5.0,"fire",105,1.8],
	"DT":["Лоза-удавка",5.0,"bind",75,1.7],
	"Dm":["Плодородие",6.0,"harvest",85,1.8],
	"SDP":["Ядовитый сад",7.0,"gas",165,2.4],
	"SYI":["Снежные споры",7.5,"trap",175,2.3],
	"SD":["Дикий рост",6.0,"sprout",90,1.75],
	"SF":["Огнецвет",5.0,"fire",100,1.75],
	"Sm":["Урожай",6.0,"harvest",85,1.75],
	"Sp":["Петля прорастания",5.5,"rewind",105,1.6],
	"Pte":["Философский камень",9.0,"gold",145,2.5],
	"PFC":["Алая чума",7.0,"venom",175,2.4],
	"PF":["Горючая смесь",4.0,"flash",130,2.0],
	"PI":["Кристаллизация",5.0,"shatter",120,1.7],
	"Pe":["Густой туман",6.0,"gas",80,2.15],
	"Pt":["Золотой осадок",6.0,"gold",90,1.7],
	"RBB":["Сверхновая",7.4,"blast",310,3.1],
	"RRYB":["Огненный дождь",6.5,"fire",155,2.6],
	"RBG":["Ядовитый туман",5.0,"gas",95,2.1],
	"RY":["Громовая ракета",3.0,"stun",95,1.8],
	"RG":["Лазерная ракета",3.0,"rays",90,2.2],
	"GRRB":["Звёздный ливень",9.0,"beam",390,1.1],
	"GRB":["Солнечное копьё",9.0,"beam",290,0.8],
	"YYYG":["Чёрная дыра",11.0,"void",410,3.3],
	"YYBG":["Ударная волна",7.5,"wave",255,3.2],
	"YRB":["Шаровая молния",9.0,"stun",210,2.5],
	"BRRGB":["Призматическое поле",10.8,"prism",370,3.1],
	"BRRB":["Минное поле",8.0,"mine",300,2.5],
	"BRRG":["Звёздная россыпь",11.4,"rays",430,3.7],
	"BRR":["Тяжёлый каскад",6.2,"cluster",220,2.4],
	"BBY":["Грозовая ловушка",7.0,"trap",180,2.0],
	"BRY":["Искровой каскад",5.0,"stun",125,2.0],
	"BRG":["Призматический каскад",8.0,"rays",320,3.1],
	"BRB":["Глубинная ловушка",7.0,"mine",240,2.2],
	"BR":["Каскад",5.0,"cluster",125,1.7],
	"BB":["Ловушка",7.0,"mine",150,1.6],
}
const HELP := {
	"share":"Делит мощь между целями", "hex":"Проклинает группу на 5 с", "execute":"Двойной удар при здоровье ниже 50%",
	"bind":"Удерживает в зарослях на 1,4 с", "pull":"Стягивает группу к цели", "rewind":"Возвращает врагов на 2 клетки",
	"storm":"Разряд с остаточным зарядом", "haste":"Ускоренная перезарядка группы", "shatter":"Разрушает ледяные метки",
	"venom":"Отравляет и поджигает", "sprout":"Мины и заросли", "harvest":"+1 за гибель за 4 с", "gold":"+2 за гибель за 4 с",
	"flash":"Двойной удар по отравленным","blast":"Взрыв по площади", "fire":"Горящая земля", "gas":"Облако яда", "stun":"Разряд и оглушение", "rays":"Лучи по соседним целям", "beam":"Пробивает строй", "void":"Удерживает группу", "wave":"Отбрасывает врагов", "prism":"Лучи и мины", "mine":"Оставляет мины", "trap":"Мины и оглушение", "cluster":"Осколки по группе"}

# Cheapest path from an empty board using the same rows as the HUD.
static func training(s,id: String) -> Dictionary:
	var req: Dictionary = Talents.DATA[id][1]
	if not req.is_empty():
		return req
	var best := ""
	for stat in s._track_ids(id):
		if best == "" or s._stat_cost(id,stat,1) < s._stat_cost(id,best,1):
			best = stat
	return {best:3}

static func full_price(s,code: String) -> int:
	var total := 0
	for letter in code:
		var id: String = TYPES[letter]
		var base: int = s.TYPES[id].cost
		total += base
		var req := training(s,id)
		for stat in req:
			for level in range(1,req[stat]):
				total += s._stat_cost(id,stat,level) if stat != "" else roundi(base*s.UPGRADE_COST[level+1])
	return total


static func preview(s, lead: Vector2i) -> Dictionary:
	var ready := formation(s,lead,true)
	return formation(s,lead) if ready.is_empty() else ready

static func _pool_entries(s, lead: Vector2i, ready: bool, include_images: bool) -> Dictionary:
	var pool := {}
	for key in TYPES:
		pool[key] = []
	# Ordinary adjacent towers first, preserving the historical order. A real
	# formation is always tried before images by formation().
	for c in s.towers:
		if not s._adjacent(c, lead):
			continue
		var k = TYPES.find_key(s.towers[c].id)
		if k != null and (not ready or available(s, c)):
			var entry := {"owner": c, "pos": c, "mirrored": false}
			if s.special_ready(c):
				pool[k].push_front(entry)
			else:
				pool[k].append(entry)
	if include_images and s.has_method("projection_for"):
		var cells: Array = s.towers.keys()
		cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var ua: int = int(s.towers[a].get("uid", 0))
			var ub: int = int(s.towers[b].get("uid", 0))
			if ua != ub:
				return ua < ub
			if a.y == b.y:
				return a.x < b.x
			return a.y < b.y)
		for c in cells:
			if c == lead:
				continue # a real leader cannot invite its own shadow
			var proj: Vector2i = s.projection_for(c)
			if proj == Vector2i(-1, -1):
				continue
			if not s._adjacent(proj, lead):
				continue
			var k = TYPES.find_key(s.towers[c].id)
			if k == null or (ready and not available(s, c)):
				continue
			pool[k].append({"owner": c, "pos": proj, "mirrored": true})
	return pool

static func _unique_owner_count(entries: Array) -> int:
	var owners: Dictionary = {}
	for entry in entries:
		owners[(entry as Dictionary)["owner"]] = true
	return owners.size()

static func formation(s, lead: Vector2i, ready := false) -> Dictionary:
	if not s.towers.has(lead):
		return {}
	var letter = TYPES.find_key(s.towers[lead].id)
	if letter == null or not LEADS.contains(letter) or (ready and not available(s,lead)):
		return {}
	var found: Dictionary = _try_formation(s, lead, String(letter), ready, false)
	if not found.is_empty():
		return found
	if s.has_method("projection_for") and s.has_method("mirror_projections"):
		var enabled: Variant = s.get("mirror_enabled")
		if enabled is bool and bool(enabled):
			return _try_formation(s, lead, String(letter), ready, true)
	return {}

static func _try_formation(s, lead: Vector2i, letter: String, ready: bool, include_images: bool) -> Dictionary:
	var pool: Dictionary = _pool_entries(s, lead, ready, include_images)
	for code in TABLE:
		if code[0] != letter:
			continue
		if (code in ["YYBG","YRB"] and _unique_owner_count(pool.B) != 1) or (code in ["YYYG","YYBG"] and _unique_owner_count(pool.G) != 1):
			continue
		var members := [lead]
		var positions := [lead]
		var used_owners: Dictionary = {lead: true}
		for i in range(1,code.length()):
			var k: String = code[i]
			var chosen: Dictionary = {}
			for entry in pool[k]:
				var owner: Vector2i = entry["owner"]
				if used_owners.has(owner):
					continue
				chosen = entry
				break
			if chosen.is_empty():
				break
			var owner: Vector2i = chosen["owner"]
			used_owners[owner] = true
			members.append(owner)
			positions.append(chosen["pos"])
		if members.size() == code.length():
			return {"code":code, "members":members, "positions":positions}
	return {}

static func available(s, cell: Vector2i) -> bool:
	# Only the initiator needs a normal attack. Helpers spend their group charge.
	return s.special_ready(cell) and s.towers[cell].get("combo_cd",0.0) <= 0

static func fire(s, cell: Vector2i, target: Dictionary) -> bool:
	if not s.towers.has(cell) or not available(s,cell):
		return false
	var group := formation(s,cell,true)
	if group.is_empty():
		return false
	var data: Array = TABLE[group.code]
	for member in group.members:
		var t: Dictionary = s.towers[member]
		t.combo_cd = data[1]
		if member == cell:
			t.skill_cd = data[1]
		t.last_combo = group.code
		t.combo_lead = cell
	var origin: Vector2 = s._center(cell)
	var center: Vector2 = s._e_pos(target)
	# The first contact arms the group. The remaining energy belongs to a
	# real sequence in the simulation, not a particle effect on a dead target.
	var power: float = s.volley.begin(s,group,data,target)
	var radius: float = data[4]
	var effect: String = data[2]
	var end := center + origin.direction_to(center) * 4.0
	var hits := []
	var targets := []
	var victims := []
	for e in s.enemies:
		if e.hp <= 0:
			continue
		var p: Vector2 = s._e_pos(e)
		var d := center.distance_to(p)
		if effect == "beam":
			d = p.distance_to(Geometry2D.get_closest_point_to_segment(p,origin,end))
		if d > radius:
			continue
		hits.append(p)
		targets.append(e.id)
		victims.append(e)
	for e in ([] if group.code[0]=="R" else victims):
		var scale := 1.0
		match effect:
			"share":
				scale = 0.55 + 1.5 / victims.size()
			"hex":
				e.curse = maxf(e.get("curse",0),5)
				e.doom = 1.0
			"execute":
				if e.hp < e.max_hp * 0.5:
					scale = 2.0
			"flash":
				if e.get("poison",0) > 0:
					scale = 2.0
			"shatter":
				if e.get("frost",0) > 0:
					e.frost = 0.0
					scale = 2.0
				else:
					e.frost = 2.0
			"venom":
				s._apply_poison(e)
				e.burn = maxf(e.get("burn",0),2.0)
			"storm":
				e.charge = maxf(e.get("charge",0),3.0)
			"harvest","gold":
				e.bounty_time = 4.0
				e.bounty = 2 if effect == "gold" else 1
			"bind":
				Talents.hold(e,"snare",1.4)
			"pull":
				if Talents.same_route(s,e,target):
					e.progress = move_toward(e.progress,target.progress,1.25)
			"cluster":
				scale = 1.0 - 0.45 * center.distance_to(s._e_pos(e)) / radius
			"stun", "trap":
				Talents.hold(e,"shock",0.9)
			"void":
				Talents.hold(e,"void",3.0)
			"gas":
				s._apply_poison(e)
			"wave":
				e.progress = maxf(0,e.progress-1.5)
		s._damage(e, power * scale)
	# Only the initial forest fire ignites a whole patch on contact.
	# Other hazards are created by the actual mine, seal or moving front.
	if group.code=="FD":
		s._fx._add_zone(center,radius,float(data[3])*0.23,3.0,cell)
		s._fx.zones.back().combo = true
		s._fx.zones.back().effect = effect
	s._emit_shot(origin,center,"combo",radius)
	s.shots.back().merge({"code":group.code,"members":group.members,
		"positions":group.get("positions",group.members),"hits":hits,"targets":targets,"end":end,"ttl":0.55},true)
	s.formation_fired.emit(s.shots.back())
	s.combined.emit(group.code)
	return true
