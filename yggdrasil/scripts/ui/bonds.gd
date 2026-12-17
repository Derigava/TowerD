extends RefCounted
const Art := preload("res://scripts/ui/bond_art.gd")
const Groups := preload("res://scripts/m2/combos.gd")
const Geo := preload("res://scripts/m2/placement.gd")
const Chorus := preload("res://scripts/ui/chorus.gd")
const Fx := preload("res://scripts/ui/painted_fx.gd")
var tuning := {}
var recoil := {}
var quiet := false
const DURATION := 1.38
const NONE := Vector2i(-1,-1)

var casts := []
var resonance := {}
var _board := {}
var _next_check := 0.0
var _rev := -1
var _ready_links := []
var _clock := 0.0
var _selected := NONE
var _focus := {}

func _sync(board: Dictionary) -> void:
	if is_same(_board,board):
		return
	_board = board
	_rev = -1
	tuning.clear()
	recoil.clear()
	_ready_links.clear()
	casts.clear()
	resonance.clear()
	_focus.clear()
	_clock = 0

func fired(board: Dictionary, shot: Dictionary) -> void:
	_sync(board)
	# The original cells are frozen at arbitration, even when a new valid group
	# appears during cooldown. Never connect to a tower built on a sold site.
	var refs := {}
	for cell in shot.members:
		refs[cell] = board[cell]
	var cast := shot.duplicate()
	cast.refs = refs
	cast.age = 0.0
	casts.append(cast)
	if casts.size()>24:
		casts.pop_front()
	_next_check = 0

func tick(s,dt: float,selected: Vector2i) -> void:
	_sync(s.towers)
	_clock += dt
	quiet = s.enemies.size()>=14 or casts.size()>=3 or s.shots.size()>24
	recoil.clear()
	_next_check -= dt
	resonance.clear()
	for i in range(casts.size()-1,-1,-1):
		var event: Dictionary = casts[i]
		event.age += dt
		if event.age>=DURATION or not is_same(_board.get(event.members[0]),event.refs[event.members[0]]):
			casts.remove_at(i)
			continue
		for j in event.members.size():
			var cell: Vector2i = event.members[j]
			if not is_same(_board.get(cell),event.refs[cell]):
				continue
			var t: float = event.age
			var score: Array = Chorus.SCORE[event.code]
			var strength := Chorus.power(score,j,t)
			var beat := Chorus.IMPACT if j==0 else Chorus.entry(score,j)+0.065
			recoil[cell] = maxf(recoil.get(cell,0.0),maxf(0,1-absf(t-beat)*8.0)*0.9)
			resonance[cell] = maxf(resonance.get(cell,0.0),strength)
	if _next_check<=0 or _rev!=s.revision or _selected!=selected:
		_next_check = 0.12
		_selected = selected
		_rev = s.revision
		_refresh(s)

	for cell in tuning:
		var prep: Dictionary = tuning[cell]
		prep.power = move_toward(prep.power,prep.goal,dt*2.6)
		if prep.power>0.01 and not resonance.has(cell):
			resonance[cell] = prep.power*0.63

func _refresh(s) -> void:
	_ready_links.clear()
	_focus.clear()
	var seen := {}
	var prev := tuning
	tuning = {}
	var occupied := {}
	var foes := PackedVector2Array()
	for e in s.enemies:
		foes.append(s.enemy_position(e))
	if _board.has(_selected):
		var sel: Dictionary = _board[_selected]
		var lead: Vector2i = sel.get("combo_lead",NONE)
		if sel.get("combo_cd",0)>0 and _board.has(lead) and _board[lead].get("combo_cd",0)>0:
			_focus = {"members":[lead]}
			for cell in _board:
				var t: Dictionary = _board[cell]
				if cell!=lead and t.get("combo_lead",NONE)==lead and t.get("combo_cd",0)>0:
					_focus.members.append(cell)
		else:
			_focus = Groups.preview(s,_selected)
	# During the first approach the head of the route is already visible.
	# Pre-charge in reach of that gate even for first-tick casts.
	if foes.is_empty() and not s.path.is_empty() and s.phase in ["prep","active"]:
		foes.append(Geo.point(s.path[0]))
	for lead in _board:
		var t: Dictionary = _board[lead]
		if t.get("combo_cd",0)>0 or t.get("skill_cd",0)>0 or t.has("salvo"):
			continue
		if not s.special_ready(lead):
			continue
		var group := Groups.formation(s,lead,true)
		if group.is_empty():
			continue
		# This only previews a candidate. Actual membership always comes from
		# formation_fired, including arbitration between overlapping recipes.
		var distance := INF
		var from := Geo.point(lead)
		var cd := float(s._cd.get(lead,0))
		if cd<0.72:
			for p in foes:
				distance = minf(distance,from.distance_to(p))
		var ahead := distance-float(s.tower_range(lead))
		if ahead<1.24 and not group.members.any(func(x): return occupied.has(x)):
			var charge := (0.54 if s.enemies.is_empty() else 1.0)*(1-smoothstep(0.0,1.24,ahead))*(1-smoothstep(0.03,0.72,cd))
			for j in group.members.size():
				var key: Vector2i = group.members[j]
				occupied[key] = true
				var old: Dictionary = prev.get(key,{})
				tuning[key] = {"letter":group.code[j],"code":group.code,"goal":charge*(0.68 if j==0 else 1.0),
					"power":old.get("power",0.0) if is_same(old.get("tower"),_board[key]) else 0.0,"tower":_board[key]}
		if _focus.is_empty() and _selected in group.members:
			_focus = group
		for cell in group.members:
			if cell==lead:
				continue
			var key := [cell,lead] if cell<lead else [lead,cell]
			if not seen.has(key):
				_ready_links.append([cell,lead])
				seen[key] = true

func draw(h, reduced: bool, effects: bool) -> void:
	var u: float = h._cell
	var lift := Vector2.UP*u*0.31
	var time := 0.0 if reduced else _clock
	var focus: Array = _focus.get("members",[])
	var used := {}
	for cell in _board:
		var t: Dictionary = _board[cell]
		var host: Vector2i = t.get("host",NONE)
		if not _board.has(host) or (resonance.has(host) and resonance.has(cell)):
			continue
		var active: bool = _selected==cell or _selected==host or h._attach_src==cell
		var transit := -1.0 if reduced else fposmod(time*0.7+Geo.point(cell).x,1.0)
		Art.thread(h,h._cell_center(cell)+lift,h._cell_center(host)+lift,t.id,u,0.86 if active else 0.48,transit,time,active)
		used[[cell,host]] = true
	if effects and not reduced:
		for shot in h.sim.shots:
			if not shot.has("partners") or shot.source=="laser":
				continue
			var progress := clampf(1.0-shot.ttl/0.48,0,1)
			var a: Vector2 = h._w2s(shot.from)+lift
			for other in shot.partners:
				if _board.has(other):
					Art.thread(h,a,h._cell_center(other)+lift,shot.source,u,sin(progress*PI),progress,time,true)
	for pair in _ready_links:
		if quiet and not tuning.has(pair[0]):
			continue
		if used.has(pair) or used.has([pair[1],pair[0]]) or (pair[0] in focus and pair[1] in focus):
			continue
		if not _board.has(pair[0]) or not _board.has(pair[1]):
			continue
		var a: Vector2 = h._cell_center(pair[0])+lift
		var b: Vector2 = h._cell_center(pair[1])+lift
		var flow := -1.0 if reduced else fposmod(time*0.74,1.0)
		Art.thread(h,a,b,_board[pair[0]].id,u,0.29+float(tuning.get(pair[0],{}).get("power",0.0))*0.44,flow,time,false,1.0,Art.ink(_board[pair[1]].id))
	if focus.size()<2 or not _board.has(focus[0]):
		return
	var lead: Vector2i = focus[0]
	var b: Vector2 = h._cell_center(lead)+lift
	for cell in focus:
		if not _board.has(cell) or resonance.has(cell):
			continue
		var a: Vector2 = h._cell_center(cell)+lift
		var learned: bool = h.sim.special_ready(cell)
		var id: String = _board[cell].id
		var tone := Art.ink(id) if learned else Color("b6a186")
		Art.light(h,a,u*0.36,tone,0.46 if learned else 0.2)
		if cell==lead or used.has([cell,lead]):
			continue
		var pulse := -1.0 if reduced or not learned or not h.sim.special_ready(lead) else fposmod(time*0.68,1.0)
		Art.thread(h,a,b,id,u,0.88 if learned else 0.48,pulse,time,true)

func draw_preparation(h,reduced: bool) -> void:
	if reduced:
		return
	for cell in tuning:
		var prep: Dictionary = tuning[cell]
		if not is_same(_board.get(cell),prep.tower) or recoil.has(cell):
			continue
		var p: Vector2 = h._cell_center(cell)+Fx.pivot(prep.tower.id)*h._cell
		Chorus.gesture(h,prep.letter,p,h._cell,prep.power*0.88,_clock)

func draw_cast(h,ev: Dictionary,reduced: bool) -> void:
	Chorus.draw(h,ev,_board,_clock,reduced,quiet)
