extends RefCounted
## Connect nearest neighbours first, skipping only redundant links.
## Each tree directs its power toward one crystal in range of the enemy.
const Geo := preload("res://scripts/m2/placement.gd")
const REACH := 2.65
var _links := {}
var _preview_links := {}
var _rev := -1
var _paths := {}
var _ghost := Vector2i(-1,-1)
var _preview := []
var active := {}
var feeds := {}
var power := {}
var _hot := {}

func clear() -> void:
	_rev = -1
	_paths.clear()
	_links.clear()
	_preview_links.clear()
	_preview = []
	active.clear()
	feeds.clear()
	power.clear()
	_hot.clear()

static func gain(size: int) -> float:
	# Every crystal contributes its own power. A diminishing efficiency bonus
	# keeps long lines valuable without compounding exponentially.
	return 1.0+0.65*(size-1.0)/(size+3.0)

static func layout(towers: Dictionary,extra := Vector2i(-1,-1),nodes := {}) -> Dictionary:
	nodes.clear()
	var cells := towers.keys().filter(func(c): return towers[c].id=="laser" and not towers[c].has("bound") and not towers[c].has("discord"))
	if extra.x>=0 and not towers.has(extra):
		cells.append(extra)
	# Break ties by world coordinates, never insertion or save-file order.
	cells.sort_custom(func(a,b): return Geo.point(a)<Geo.point(b))
	var edges := []
	var groups := {}
	for i in cells.size():
		var a: Vector2i = cells[i]
		nodes[a] = []
		groups[a] = [a]
		var p := Geo.point(a)
		for j in range(i+1,cells.size()):
			var q := Geo.point(cells[j])
			if q.x-p.x>REACH:
				break
			var d := p.distance_squared_to(q)
			if d<=REACH*REACH:
				edges.append([d,i,j])
	edges.sort()
	for edge in edges:
		var a: Vector2i = cells[edge[1]]
		var b: Vector2i = cells[edge[2]]
		if is_same(groups[a],groups[b]):
			continue
		nodes[a].append(b)
		nodes[b].append(a)
		var small: Array = groups[b]
		var big: Array = groups[a]
		if small.size()>big.size():
			small = groups[a]
			big = groups[b]
		for c in small:
			big.append(c)
			groups[c] = big
	var paths := {}
	for c in cells:
		if not nodes[c].is_empty():
			paths[c] = groups[c]
	return paths

func refresh(s) -> void:
	if _rev!=s.revision:
		_rev = s.revision
		var fresh := layout(s.towers,Vector2i(-1,-1),_links)
		_ghost = Vector2i(-1,-1)
		# A purchase elsewhere must not cool a focused line.
		for key in _hot.keys():
			if fresh.get(key,[])!=_paths.get(key,[]):
				_hot.erase(key)
		if fresh!=_paths:
			feeds.clear()
			power.clear()
			active.clear()
		_paths = fresh

func line(s,cell: Vector2i,ghost := false) -> Array:
	refresh(s)
	if not ghost:
		return _paths.get(cell,[])
	if cell!=_ghost:
		_ghost = cell
		_preview = layout(s.towers,cell,_preview_links).get(cell,[])
	return _preview

func neighbours(c: Vector2i,ghost: bool) -> Array:
	return (_preview_links if ghost else _links).get(c,[])

func _emitter(s,path: Array,previous: Vector2i) -> Vector2i:
	var best := {}
	var head := Vector2i(-1,-1)
	var distance := INF
	for c in path:
		if s.memory.world.currents.relays.has(c): continue
		var p := Geo.point(c)
		var targets: Array = s._targets_in_range(p,s.tower_range(c),"single",s.target_priority(c))
		if targets.is_empty():
			continue
		var candidate: Dictionary = targets[0]
		var d := p.distance_squared_to(s._e_pos(candidate))
		if not best.is_empty():
			if best.id==candidate.id:
				# Don't flicker between lenses while the same victim stays in reach.
				if head==previous or (c!=previous and d>=distance):
					continue
			elif not s._priority_better(candidate,best,s.TARGET_PRIORITY_NEAREST):
				continue
		best = candidate
		distance = d
		head = c
	return head

func _route(head: Vector2i) -> Dictionary:
	# Walk outwards, then accumulate power from the leaves in reverse order.
	var order := [head]
	var parent := {}
	var depth := {head:0}
	var i := 0
	while i<order.size():
		var c: Vector2i = order[i]
		for other in _links[c]:
			if depth.has(other):
				continue
			depth[other] = depth[c]+1
			parent[other] = c
			order.append(other)
		i += 1
	order.reverse()
	return {"head":head,"order":order,"parent":parent,"depth":depth,"span":depth[order[0]]}

func prepare(s,dt: float) -> void:
	refresh(s)
	feeds.clear()
	power.clear()
	active.clear()
	for key in _paths:
		var path: Array = _paths[key]
		if path[0]!=key:
			continue
		var prev: Dictionary = _hot.get(key,{})
		var head := _emitter(s,path,prev.get("head",Vector2i(-1,-1)))
		if head.x<0:
			_hot.erase(key)
			continue
		var state := prev if prev.get("head")==head else _route(head)
		state.age = dt+float(prev.get("age",0.0))
		state.pulse = maxf(0.0,float(prev.get("pulse",0.0))-dt)
		state.mods = {}
		state.erase("target")
		_hot[key] = state
		active[head] = state
		for source in state.parent:
			feeds[source] = state.parent[source]
			for mod in s.towers[source].mods:
				if s.connected_tower(mod): state.mods[s.towers[mod].id] = true
			s._ramp.erase(source)

func collect(s,head: Vector2i,heat: float,burst := false) -> float:
	# Prism and continuous beam can resolve in the same tick.
	for source in active[head].order:
		power[source] = 0.0
	for source in active[head].order:
		var base: float = s._tower_damage(source)
		var local := base if burst else float(s._beam_power(source,base,heat))
		if not s.memory.world.currents.relays.has(source): power[source] += local
		if source!=head:
			var receiver: Vector2i = feeds[source]
			power[receiver] += power[source]
	return power[head]

func charge(s,c: Vector2i,e: Dictionary,cast: bool) -> void:
	var chain: Dictionary = active[c]
	# A trained relay can release the pulse through an untrained end crystal.
	if not cast and chain.pulse<=0 and e.hp>0:
		for source in chain.order:
			var t: Dictionary = s.towers[source]
			if source!=c and s.special_ready(source) and t.get("skill_cd",0)<=0 and t.get("combo_cd",0)<=0:
				prism(s,c,e,[])
				break
	chain.target = s._e_pos(e)

func prism(s,c: Vector2i,e: Dictionary,partners: Array[Vector2i]) -> void:
	var order: Array = active.get(c,{}).get("order",[])
	var damage: float = s._tower_damage(c)
	if not order.is_empty():
		active[c].pulse = 0.46
		damage = collect(s,c,0.0,true)
		# Spend the prism charge once for the whole line.
		for source in order:
			if s.special_ready(source):
				var t: Dictionary = s.towers[source]
				t.skill_cd = maxf(t.get("skill_cd",0),s.Talents.DATA.laser[2])
		for i in order.size()-1:
			var source: Vector2i = order[i]
			partners.append(source)
			s._emit_shot(Geo.point(source),Geo.point(feeds[source]),"relay")
			s.shots.back().ttl = 0.3
			s.towers[source].flash = 0.32
	s._emit_shot(Geo.point(c),s._e_pos(e),"focus")
	s.shots.back().ttl = 0.38
	var burst := damage*2.2*gain(partners.size()+1)
	power[c] = burst/0.38
	s.shots.back().power = power[c]
	s._damage(e,burst)
