extends RefCounted
# Name, upgrade requirements, solo recharge, behaviour.
const DATA := {
	"turret":["Беглый огонь",{"damage":4,"rate":4},5.0,"Пять выстрелов. Остаток урона переходит на следующую цель."],
	"electric":["Пульсар",{"damage":4,"rate":4},5.5,"Три разряда. Молния охотнее скачет на заряженных врагов."],
	"rocket":["Спутники",{"damage":5,"range":3},6.0,"Запас из 6–9 ракет. Темп ускоряет заряд. Луч превращает спутник в летающую призму."],
	"laser":["Призма",{"range":4,"damage":4},4.5,"Собирает свет всей цепи в один импульс. Ближайшие лазеры соединяются в пределах 2,65 клетки."],
	"tentacles":["Захват",{"rate":3,"range":4},6.0,"Стягивает врагов с одной дороги к цели и удерживает всю группу."],
	"curse":["Печать",{"damage":4,"rate":3},6.0,"Проклинает группу. До 50 урона при здоровье ниже 30%."],
	"fire":["Огненный след",{"damage":4,"range":3},5.5,"Зажигает два очага на дороге позади цели."],
	"cold":["Ледолом",{"range":3,"rate":4},6.0,"Замораживает группу. Расколотые метки ранят соседей осколками."],
	"roots":["Силок",{"damage":4,"range":3},6.0,"Оплетает врагов. Чем ближе к стволу, тем дольше держат корни."],
	"seeds":["Самосев",{"damage":4,"rate":3},6.0,"Взрыв сажает две новые мины позади цели. Они не дают всходов."],
	"poison":["Заражение",{"damage":4,"range":3},5.5,"Бьёт отравленных и переносит яд за край облака."],
	"slow":["Стазис",{},8.0,"Останавливает врагов в ауре. Ускоренных удерживает вдвое дольше."],
	"haste":["Ускорение",{},7.0,"Сокращает перезарядку на 65% и ускоряет разогрев лучей."],
	"portal":["Отголосок",{},6.0,"После переноса задерживает врага у выхода из петли на 0,9 с."],
	"link":["Отражение",{},6.0,"Передаёт удар и проклятие цели трём соседним врагам."],
	"collector":["Дивиденды",{},8.0,"Метка на 3 с. За гибель отмеченного врага даёт 1 материю."],
	"transmute":["Синтез",{},10.0,"Даёт 1 материю и заряжает ближайшего отравленного врага."],
	"expander":["Фокус",{},6.0,"Повторяет удар по другому врагу на дальнем краю зоны."]
}

static func unlocked(s,c: Vector2i) -> bool:
	var t: Dictionary = s.towers[c]
	var req: Dictionary = DATA[t.id][1]
	if req.is_empty():
		return t.level >= 3
	for stat in req:
		if t.track.get(stat,1) < req[stat]:
			return false
	return true

static func hint(id: String) -> String:
	var parts := PackedStringArray()
	for stat in DATA[id][1]:
		parts.append("%s %d" % [{"damage":"сила","rate":"темп","range":"радиус"}[stat],DATA[id][1][stat]])
	return "уровень III" if parts.is_empty() else " + ".join(parts)

static func pulse(s,c: Vector2i,pos: Vector2,r: float,partners: Array[Vector2i] = []) -> void:
	s._emit_shot(s._center(c),pos,"talent",r)
	s.shots.back().merge({"ttl":0.48,"source":s.towers[c].id,"cell":c,"partners":partners},true)
	s.towers[c].flash = 0.36

static func orbit(t: Dictionary,i: int) -> Vector2:
	var ring := floori(i/3.0)
	var angle: float = float(t.get("spin",0.0))*(1-0.17*ring)+TAU*(i%3)/3.0+1.04*ring
	var r := 0.62+ring*0.24
	return Vector2(cos(angle)*r,sin(angle)*r*0.52-0.47-0.10*ring)*preload("res://scripts/m2/placement.gd").ART_SCALE

static func stock(s,c: Vector2i,t: Dictionary) -> void:
	var level: int = s._track_level(c,"damage")
	t.rack_cap = clampi(6+floori((level-5)/2.0),6,9)
	if not t.has("satellites"):
		t.satellites = 3
		t.rack_time = 0.0

static func tick(s,c: Vector2i,t: Dictionary,dt: float) -> void:
	if t.has("flash"):
		t.flash = maxf(t.flash-dt,0)
	if t.get("skill_rev",-1) != s.revision:
		t.learned = unlocked(s,c)
		t.skill_rev = s.revision
	if not t.learned:
		return
	t.skill_cd = maxf(0,t.get("skill_cd",0.0)-dt)
	if t.id == "rocket":
		t.spin = fmod(t.get("spin",0.0)+dt*3.6,TAU*100.0)
		stock(s,c,t)
		if not t.has("salvo") and t.satellites<t.rack_cap:
			t.rack_time += dt
			var period: float = s._tower_interval(c)*0.39
			if t.rack_time>=period:
				t.rack_time -= period
				t.satellites += 1
	if t.has("salvo"):
		t.delay -= dt
		if t.delay <= 0:
			repeat_shot(s,c,t)
	if t.skill_cd <= 0 and not s.ATTACKERS.has(t.id):
		support(s,c,t)

static func repeat_shot(s,c: Vector2i,t: Dictionary) -> void:
	var a: Vector2 = s._center(c)
	var targets: Array = s._targets_in_range(a,s.tower_range(c),"single",s.target_priority(c))
	if targets.is_empty():
		return
	var e: Dictionary = targets[0]
	var p: Vector2 = s._e_pos(e)
	var dmg: float = s._tower_damage(c)
	t.aim = p
	if t.id == "rocket":
		var start := a + orbit(t,t.salvo-1)
		t.satellites = t.salvo-1
		s._emit_shot(start,p,"satellite")
		s.shots.back().ttl = 0.24
		s.volley.launch(s,c,e,start,dmg*0.82)
	elif t.id == "electric":
		s._emit_shot(a,p,"electric")
		s._damage(e,dmg*0.8)
		var victim := _echo_target(s,s._targets_in_range(p,1.5,"area"),e.id,p,false,true)
		if not victim.is_empty():
			s._emit_shot(p,s._e_pos(victim),"arc")
			s._damage(victim,dmg*0.65)
	else:
		s._emit_shot(a,p,"turret")
		s._damage(e,dmg*0.75)
		# Only the actual surplus is passed on, once, at the same target priority.
		if e.hp < 0:
			var others: Array = s._targets_in_range(a,s.tower_range(c),"single",s.target_priority(c))
			if not others.is_empty():
				s._emit_shot(p,s._e_pos(others[0]),"turret")
				s._damage(others[0],-e.hp)
				e.hp = 0.0
	t.delay = 0.17 if t.id == "rocket" else 0.105
	t.salvo -= 1
	if t.salvo <= 0:
		t.erase("salvo")

# Fork maps assign a route ID per enemy. Compare the actual paths before
# copying a progress value from one enemy to another.
static func same_route(s,a: Dictionary,b: Dictionary) -> bool:
	return s.route_of(a) == s.route_of(b)

# Pick another enemy by world distance. Electric arcs prefer a live charge.
# A stable ID tiebreaker keeps the result independent of spawn array order.
static func _echo_target(s,targets: Array,exclude: int,origin: Vector2,far := false,charged := false) -> Dictionary:
	var best := {}
	var best_score := -INF
	for candidate in targets:
		if candidate.id == exclude or candidate.hp <= 0.0:
			continue
		var score := origin.distance_squared_to(s._e_pos(candidate))
		if not far:
			score = -score
		if charged and candidate.get("charge",0.0)>0:
			score += 4.0 # Larger than the squared jump radius of 1.5 cells.
		if score > best_score or (score == best_score and candidate.id < best.id):
			best = candidate
			best_score = score
	return best

# Movement keeps its original single max-duration clock. Independent source
# clocks let the renderer show concurrent effects without changing gameplay.
static func hold(e: Dictionary, source: String, seconds: float) -> void:
	if source=="ice" and e.has("melt"): return
	e.frozen = maxf(e.get("frozen",0),seconds)
	if not e.has("holds"):
		e.holds = {}
	e.holds[source] = maxf(e.holds.get(source,0.0),seconds)


static func advance_holds(e: Dictionary, dt: float) -> void:
	var clocks: Dictionary = e.holds
	for source in clocks.keys():
		var remaining := float(clocks[source])-dt
		if remaining>0:
			clocks[source] = remaining
		else:
			clocks.erase(source)
	if clocks.is_empty():
		e.erase("holds")


static func activate(s,c: Vector2i,e: Dictionary) -> void:
	var t: Dictionary = s.towers[c]
	var a: Vector2 = s._center(c)
	var p: Vector2 = s._e_pos(e)
	var dmg: float = s._tower_damage(c)
	t.skill_cd = DATA[t.id][2]
	var partners: Array[Vector2i] = []
	if t.id == "roots":
		pulse(s,c,a,s.tower_range(c))
	else:
		pulse(s,c,p,1.45,partners)
	match t.id:
		"turret","electric","rocket":
			if t.id=="rocket":
				stock(s,c,t)
			t.salvo = t.satellites if t.id=="rocket" else (5 if t.id=="turret" else 3)
			t.delay = 0.32 if t.id == "rocket" else 0.08
		"laser":
			s.lasers.prism(s,c,e,partners)
		"fire","seeds":
			for dist in [0.8,1.6]:
				var probe := e.duplicate()
				probe.progress = maxf(0,e.progress-dist)
				var spot: Vector2 = s._e_pos(probe)
				if t.id == "fire":
					s._fx._add_zone(spot,0.85,5.0,2.8,c)
				elif s._fx.mines.size()<s._fx.MAX_MINES:
					s._fx.mines.append({"pos":spot,"cell":c,"ttl":9.0,"combo":true,"damage":16.0})
		"roots":
			var radius: float = s.tower_range(c)
			for v in s._targets_in_range(a,radius,"area"):
				var strength := 1.0-a.distance_to(s._e_pos(v))/radius
				hold(v,"snare",0.9+strength*0.65)
		"poison":
			_infect(s,p)
		_:
			var victims: Array = s._targets_in_range(p,1.45,"area")
			var shards_left := 3 # Bound both the search cost and the projectile count.
			for v in victims:
				match t.id:
					"tentacles":
						if same_route(s,v,e):
							v.progress = move_toward(v.progress,e.progress,0.8)
						hold(v,"grasp",0.55)
					"cold":
						hold(v,"ice",0.9)
						if v.get("frost",0)>0 and v.hp>0:
							# Split the old double hit, keeping the same damage budget.
							var other := _echo_target(s,victims,v.id,s._e_pos(v)) if shards_left>0 else {}
							v.frost = 0
							if other.is_empty():
								s._damage(v,dmg*2)
							else:
								shards_left -= 1
								s._damage(v,dmg*1.5)
								s._damage(other,dmg*0.5)
								s._emit_shot(s._e_pos(v),s._e_pos(other),"cold")
					"curse":
						v.curse = maxf(v.get("curse",0),5.0)
						if v.get("doom",0)<=0:
							v.doom = 1.0
						if v.hp < v.max_hp*0.3:
							s._damage(v,minf(50,v.hp))

# Only enemies infected before the pulse can spread the cloud. At most one
# new infection jumps its boundary, so this cannot cascade through a wave.
static func _infect(s,center: Vector2) -> void:
	var carrier := {}
	var outermost := 0.5 # Only carriers within jump reach of the edge can spread.
	for v in s._targets_in_range(center,1.45,"area"):
		if v.get("poison",0)>0:
			var distance := center.distance_to(s._e_pos(v))
			if distance>outermost:
				carrier = v
				outermost = distance
			s._damage(v,12)
		s._apply_poison(v)
	if carrier.is_empty():
		return
	var source: Vector2 = s._e_pos(carrier)
	for extra in s._targets_in_range(source,0.95,"area"):
		var point: Vector2 = s._e_pos(extra)
		if extra.get("poison",0)<=0 and point.distance_to(center)>1.45:
			s._apply_poison(extra)
			s._emit_shot(source,point,"poison")
			break

static func support(s,c: Vector2i,t: Dictionary) -> void:
	if t.has("bound"): return
	if s.enemies.is_empty() or t.id=="portal":
		return
	var a: Vector2 = s._center(c)
	var r: float = s.tower_range(c)
	var partners: Array[Vector2i] = []
	match t.id:
		"slow","collector":
			var victims: Array = s._targets_in_range(a,r,"area")
			if victims.is_empty():
				return
			for v in victims:
				if t.id=="slow":
					var rushed: bool = v.get("speed_mult",1.0)>1.0 or v.get("surge",0)>0
					hold(v,"stasis",0.9 if rushed else 0.45)
				else:
					v.bounty_time = maxf(3.0,v.get("bounty_time",0))
					v.bounty = maxi(1,v.get("bounty",0))
		"haste":
			var has_neighbors := false
			for other in s.towers:
				if not s.connected_tower(c) or not s.connected_tower(other) or not s.ATTACKERS.has(s.towers[other].id) or s._center(other).distance_to(a)>r:
					continue
				has_neighbors = true
				if s._cd.get(other,0.0)>0.0:
					s._cd[other] *= 0.35
					partners.append(other)
				elif s._ramp.has(other) and s._ramp[other].time < s.LASER_RAMP_CAP:
					s._ramp[other].time = minf(s.LASER_RAMP_CAP,s._ramp[other].time+0.65)
					partners.append(other)
			# Preserve the solo pulse, but don't spend it before the first shot.
			if has_neighbors and partners.is_empty():
				return
		"transmute":
			s.memory.reactions.pay(s,1)
			var poisoned: Array = s._targets_in_range(a,2.5,"area").filter(func(v): return v.get("poison",0)>0)
			var nearest := _echo_target(s,poisoned,-1,a)
			if not nearest.is_empty():
				nearest.charge = maxf(nearest.get("charge",0.0),4.0)
				s._emit_shot(a,s._e_pos(nearest),"arc")
		"link","expander":
			if not s.connected_tower(c) or not s.connected_tower(t.host) or not _mirror(s,t):
				return
			partners.append(t.host)
	t.skill_cd = DATA[t.id][2]
	pulse(s,c,a,maxf(0.8,r),partners)

# Both devices key off the host's actual targeting policy. A lens selects the
# far edge of its reach, while a bond repeats the hit around the primary.
static func _mirror(s,t: Dictionary) -> bool:
	var origin: Vector2 = s._center(t.host)
	var radius: float = s.tower_range(t.host)
	var near: Array = s._targets_in_range(origin,radius,"area")
	if near.size()<2:
		return false
	var primary: Dictionary = s._targets_in_range(origin,radius,"single",s.target_priority(t.host))[0]
	var lens: bool = t.id=="expander"
	var last: Vector2 = origin if lens else s._e_pos(primary)
	var damage := maxf(4,s._tower_damage(t.host))
	for i in range(1,mini(near.size(),2 if lens else 4)):
		var extra := _echo_target(s,near,primary.id,last,lens)
		if extra.is_empty():
			break
		near.erase(extra)
		var point: Vector2 = s._e_pos(extra)
		s._emit_shot(last,point,"arc")
		if not lens and primary.get("curse",0)>0:
			extra.curse = maxf(extra.get("curse",0),minf(primary.curse,3.0))
			if extra.get("doom",0)<=0:
				extra.doom = 1.0
		s._damage(extra,damage)
		last = point
	return true
