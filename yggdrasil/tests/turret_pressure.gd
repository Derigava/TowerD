extends SceneTree
## -- serpentine campaign old|41 all|visible|turret|ice. Optional upgrades for the isolated ice50 benchmark.
const Sim = preload("res://scripts/sim.gd")

class Baseline extends "res://scripts/sim.gd":
	func wave_config(n: int) -> Dictionary:
		return WaveGen.wave_config(n,Maps.resolve(map_id),mode)

func _initialize():
	var args = OS.get_cmdline_user_args()
	if (args.size()==5 and (args[3]!="ice50" or args[4] not in ["random","combo","solo"])) or args.size() not in [4,5] or args[3] not in ["all","visible","turret","ice","ice50"]:
		printerr("Usage: -- MAP MODE old|SEED all|visible|turret|ice|ice50 [random|combo|solo]")
		quit(1)
		return
	var s = Baseline.new() if "old" in args else Sim.new()
	if "solo" in args: s=preload("res://tests/solo_sim.gd").new()
	s.new_game(args[0],args[1])
	if args[2]!="old": s.wave_seed=int(args[2])
	var opening = []
	var spam = "turret"
	if args[3] in ["all","visible"]:
		spam = "rocket"
		opening = ["turret","laser","rocket","tentacles","link","curse","fire","cold","electric","slow","portal","haste","roots","seeds","collector","poison","expander","transmute"]
		if args[3]=="visible":
			opening = ["tentacles","poison","fire","slow","roots","cold","laser","portal","curse","collector","seeds","expander","haste","transmute"]
	var scores = {}
	for y in s.HEIGHT:
		for x in s.WIDTH:
			var c = Vector2i(x,y)
			if not s.buildable(c): continue
			var score = 0.0
			for i in s.path.size():
				if Vector2(c).distance_to(Vector2(s.path[i])) <= s.TYPES[spam].range:
					score += 1.0 - 0.2*i/s.path.size()
			if score>0: scores[c]=score
	var cells = scores.keys()
	cells.sort_custom(func(a,b): return scores[a]>scores[b])
	if args[3] in ["ice","ice50"]:
		spam="cold"
		cells.clear()
		var layout = ["ttffffffffcccc","ttlrffffffcccc","cccccccccccccc","cccccccccccccc","cccccccccccccc","cccccccccccccccc"]
		for row in layout.size():
			for i in layout[row].length():
				var c = preload("res://scripts/m2/placement.gd").key(Vector2(1.1+i*0.68,[0.65,2.14,2.86,4.14,4.86,6.25][row]))
				if not s.buildable(c): continue
				cells.append(c)
				opening.append({"t":"turret","f":"fire","c":"cold","l":"laser","r":"rocket"}[layout[row][i].to_lower()])
	if args[3]=="ice50":
		s.wave=50
		s.material=8000
		for id in ["fire","frost","charge"]:
			s.memory.known.append(id)
			s.memory.world.begin(s,id)
	var picker = preload("res://tests/upgrade_picker.gd").new()
	picker.rng.seed=s.wave_seed
	var combos={}
	s.combined.connect(func(code): combos[code]=combos.get(code,0)+1)
	var rockets = 0
	var first = 0
	var last = 0
	for n in range(s.wave,101):
		buy(s,cells,opening,spam)
		if args[3]=="ice50" and args.size()==5:
			for c in s.towers:
				if s.towers[c].id!="fire": continue
				for other in s.towers:
					if s.towers[other].id=="cold" and other not in picker.order and s._link_adjacent(c,other):
						picker.order.append_array([c,other])
						break
			while picker.invest(s,args[4]): pass
			print("purchased=",picker.purchases," initial_reserve=",s.material)
		if not s.start_wave():
			printerr(s.last_error)
			quit(1)
			return
		last=n
		var ticks=0
		while s.waves_in_flight() and s.phase=="active":
			s.step(1.0/60)
			if s.phase=="active" and s.material>=14: buy(s,cells,opening,spam)
			ticks+=1
			if ticks>12000:
				quit(2)
				return
		if n%10==0 or n==42: print(n," hp=",s.integrity," reserve=",s.material," towers=",s.towers.size()," left=",opening.size()," seals=",s.memory.reactions.seals.size()," responses=",s.memory.responses)
		if first==0 and s.integrity<20: first=n
		if args[3]=="ice50" or s.phase in ["win","loss"]: break
	for tower in s.towers.values():
		if tower.id=="rocket": rockets+=1
	print(args," combos=",combos," rockets=",rockets," ",s.phase," last=",last," first_damage=",first," integrity=",s.integrity," towers=",s.towers.size()," reserve=",s.material," rush=",s.memory.responses.get("rush",0))
	quit()

func buy(s,cells,opening,spam):
	while not cells.is_empty():
		var id = spam if opening.is_empty() else opening[0]
		if s.material<s.TYPES[id].cost: return
		var placed = false
		for c in cells:
			if s.build(c,id):
				cells.erase(c)
				placed=true
				break
		if not placed:
			assert(opening.is_empty(),"No legal position for "+id)
			return
		if not opening.is_empty(): opening.pop_front()
