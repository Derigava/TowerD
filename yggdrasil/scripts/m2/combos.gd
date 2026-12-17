extends RefCounted
const Crossing := preload("res://scripts/m2/crossing.gd")
const GREAT := ["BRRGB","YYYG","FIY","DSm","Pte","Ia"]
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
	"BRRGB":["Призматическое поле",10.8,"prism",370,3.1],
	"YYYG":["Чёрная дыра",11.0,"void",410,3.3],
	"FIY":["Сердце бури",7.0,"blast",290,2.6],
	"DSm":["Золотая роща",8.0,"harvest",170,2.5],
	"Pte":["Философский камень",9.0,"gold",145,2.5],
	"Ia":["Остановка времени",6.0,"void",70,1.5],
	"BRG":["Призматический каскад",8.0,"rays",320,3.1],
	"SDP":["Ядовитый сад",7.0,"gas",165,2.4],
	"TCx":["Сплетение судеб",7.0,"share",230,2.5],
	"RG":["Лазерная ракета",3.0,"rays",90,2.2],
	"RY":["Громовая ракета",3.0,"stun",95,1.8],
	"BR":["Каскад",5.0,"cluster",125,1.7],
	"BB":["Ловушка",7.0,"mine",150,1.6],
	"GF":["Плавильный луч",4.5,"fire",90,1.3],
	"Gp":["Обратный луч",7.0,"rewind",95,1.4],
	"GC":["Луч забвения",5.0,"execute",140,1.3],
	"YI":["Полярный разряд",4.0,"stun",110,2.0],
	"Yh":["Перегрузка",2.8,"haste",100,1.8],
	"TT":["Воронка",5.0,"pull",105,1.8],
	"TC":["Жатва бездны",4.5,"execute",110,1.5],
	"TP":["Ядовитая хватка",4.2,"venom",85,1.55],
	"Cx":["Кровная связь",5.0,"hex",95,2.3],
	"Cp":["Долг времени",6.0,"rewind",100,1.75],
	"FI":["Термошок",4.0,"blast",140,2.1],
	"Fh":["Второе пламя",2.8,"haste",85,1.7],
	"SD":["Дикий рост",6.0,"sprout",90,1.75],
	"SF":["Огнецвет",5.0,"fire",100,1.75],
	"Sp":["Петля прорастания",5.5,"rewind",105,1.6],
	"PF":["Горючая смесь",4.0,"flash",130,2.0],
	"Pe":["Густой туман",5.5,"gas",116,2.35],
}
const HELP := {
	"share":"Делит мощь между целями", "hex":"Проклинает группу на 5 с", "execute":"Двойной удар при здоровье ниже 50%",
	"bind":"Удерживает в зарослях на 1,4 с", "pull":"Стягивает группу к цели", "rewind":"Возвращает врагов на 2 клетки",
	"storm":"Разряд с остаточным зарядом", "haste":"Ускоренная перезарядка группы", "shatter":"Разрушает ледяные метки",
	"venom":"Отравляет и поджигает", "sprout":"Мины и заросли", "harvest":"Несработавшие семена дают материю", "gold":"Переносит состояние на отравленных",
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
	# Trained helpers first, then distance and board position, independent of build order.
	for c in s.towers:
		if not s._adjacent(c, lead):
			continue
		var k = TYPES.find_key(s.towers[c].id)
		if k != null and (not ready or available(s, c)):
			pool[k].append({"owner":c,"pos":c,"mirrored":false,"trained":ready or s.special_ready(c)})
	for k in pool:
		if pool[k].size()<2: continue
		var origin: Vector2 = s._center(lead)
		pool[k].sort_custom(func(a,b):
			if a.trained!=b.trained: return a.trained
			var pa: Vector2 = s._center(a.pos)
			var pb: Vector2 = s._center(b.pos)
			var da := pa.distance_squared_to(origin)
			var db := pb.distance_squared_to(origin)
			return da<db if da!=db else pa<pb)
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

static func signature(code: String) -> String:
	var letters := code.split("")
	letters.sort()
	return "".join(letters)

static func canonical(code: String) -> String:
	if TABLE.has(code): return code
	var key := signature(code)
	for recipe in TABLE:
		if signature(recipe)==key: return recipe
	return ""

# A helper can signal a larger crew when it sees the enemy first.
# Only inspect leads for recipes which can actually include this helper.
const SIGNAL := {"R":"B","G":"BY","Y":"F","I":"F","C":"T","S":"D","D":"S","P":"S"}
static func _relay(s,cell: Vector2i,group: Dictionary) -> Dictionary:
	var leads: String = SIGNAL.get(TYPES.find_key(s.towers[cell].id),"")
	if leads.is_empty() or group.get("members",[]).size()>=3: return group
	var best := group
	var size := 2
	for other in s.towers:
		if not s._adjacent(cell,other): continue
		var key = TYPES.find_key(s.towers[other].id)
		if key==null or not leads.contains(key) or not available(s,other): continue
		var candidate := _try_formation(s,other,key,true,false)
		var count: int = candidate.get("members",[]).size()
		if count<size or cell not in candidate.members: continue
		if count>size or (count>2 and other<best.members[0]):
			best = candidate
			size = count
	return best

static func formation(s, lead: Vector2i, ready := false) -> Dictionary:
	if not s.battle_context.is_empty() and not s.ExpeditionRules.allows_combos(s.battle_context): return {}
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
		if Crossing.PAIRS.has(code):
			var gate := Crossing.preview(s,lead,s.towers[lead].id,ready)
			if not gate.is_empty():
				var pair := [lead,gate.partner]
				return {"code":code,"members":pair,"positions":pair,"gate":gate}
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
	return s.connected_tower(cell) and s.special_ready(cell) and s.towers[cell].get("combo_cd",0.0) <= 0

static func fire(s, cell: Vector2i, target: Dictionary) -> bool:
	if not s.towers.has(cell) or not available(s,cell):
		return false
	var group := _relay(s,cell,formation(s,cell,true))
	if group.is_empty():
		return false
	cell = group.members[0]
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
	if group.has("gate"):
		center = group.gate.point
	for e in ([] if group.has("gate") else s.enemies):
		if e.hp <= 0:
			continue
		var p: Vector2 = s._e_pos(e)
		var d := center.distance_to(p)
		if effect == "beam":
			d = p.distance_to(Geometry2D.get_closest_point_to_segment(p,origin,end))
		if d > radius:
			continue
		if group.code[0]!="R": s.memory.world.break_guard(s,e,group.code)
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
			"venom":
				s._apply_poison(e)
				e.burn = maxf(e.get("burn",0),2.0)
			"pull":
				if Talents.same_route(s,e,target):
					e.progress = move_toward(e.progress,target.progress,1.25)
			"cluster":
				scale = 1.0 - 0.45 * center.distance_to(s._e_pos(e)) / radius
			"stun":
				Talents.hold(e,"shock",0.9)
			"void":
				Talents.hold(e,"void",0.1 if group.code=="YYYG" else 3.0)
			"gas":
				s._apply_poison(e)
		s._damage(e, power * scale)
	s._emit_shot(origin,center,"combo",radius)
	s.shots.back().merge({"code":group.code,"members":group.members,
		"positions":group.get("positions",group.members),"hits":hits,"targets":targets,"end":end,"ttl":0.55},true)
	s.formation_fired.emit(s.shots.back())
	s.combined.emit(group.code)
	return true
