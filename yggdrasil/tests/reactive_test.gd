extends SceneTree
const Sim=preload("res://scripts/sim.gd")
const DT=1.0/60
var failures:=0

func check(ok: bool,label: String):
	if not ok:
		failures+=1
		push_error(label)

func board():
	var s=Sim.new()
	s.new_game("origin","campaign")
	s.material=50000
	return s

func advance(s,n):
	for i in n: s.step(DT)

func _initialize():
	for style in ["rocket","minimal","late"]:
		var s=board()
		if style=="late": s.start_wave()
		for i in 12:
			var c=Vector2i(i,2)
			check(s.build(c,"rocket"),"place")
			if style=="minimal": check(s.upgrade_stat(c,"range"),"upgrade")
		if style!="late": s.start_wave()
		advance(s,120)
		check(s.shaman_due==0,"grace")
		advance(s,300)
		var locked=s.towers.keys().filter(func(c):return s.towers[c].has("bound"))
		check(locked.size()==8 and s.shaman_due==3,style)
		if locked.is_empty(): continue
		check(not s.sell(locked[0]) and not s.connected_tower(locked[0]),"bound")
		s.enemies.clear()
		if s.active_waves.size(): s.active_waves[0].spawned=s.active_waves[0].total
		s._check_wave_end()
		var copy=Sim.new()
		check(copy.restore(JSON.parse_string(JSON.stringify(s.checkpoint()))) and copy.shaman_due==3 and copy.towers[locked[0]].has("bound"),"save chains")
		for n in 2:
			copy.start_wave()
			copy.step(DT)
		copy._update_spawns(4)
		var shamans=copy.enemies.filter(func(e):return e.has("shaman"))
		check(shamans.size()==1,"overlap shaman")
		if shamans.size():
			copy._settle_kill(shamans[0])
			check(copy.connected_tower(locked[0]),"released")
	for previous in [1,2,5]:
		var repeat=board()
		repeat.memory.responses.chains=previous
		for i in 14:
			check(repeat.build(Vector2i(i,2),"rocket"),"repeat setup")
		repeat.start_wave()
		advance(repeat,300)
		check(repeat.memory.reactions.seals.size()==(10 if previous==1 else 11),"escalating curse")
	dense()
	economy()
	retry_shaman()
	tempo()
	control()
	links()
	print("Reactive failures ",failures)
	quit(int(failures>0))

func economy():
	var s=board()
	for i in 4:
		var c=Vector2i(i,2)
		s.build(c,"transmute")
		s.learn_talent(c)
	var cash=s.material
	s.start_wave()
	advance(s,720)
	check(s.material-cash==6,"synthesis shares cap")
	var r=s.memory.reactions
	check(r.pay(s,3)==0,"exhausted")
	var replay=Sim.new()
	check(replay.restore(JSON.parse_string(JSON.stringify(s.checkpoint()))),"replay")
	replay.start_wave()
	advance(replay,720)
	check(replay.material==s.material,"no duplicate income")
	s.sell(Vector2i(0,2))
	s.build(Vector2i(0,2),"transmute")
	check(r.pay(s,1)==0,"rebuild")
	s.start_wave()
	check(r.pay(s,20)==1 and r.pay(s,2)==0,"overlap budget")
	s=board()
	r=s.memory.reactions
	for i in 3: r.finish(s,{"wave":i+1,"production":6})
	s.start_wave()
	s._update_spawns(4)
	var thieves=s.enemies.filter(func(e):return e.has("thief"))
	check(thieves.size()>0,"thief")
	if thieves.is_empty(): return
	cash=s.material
	r.pay(s,6)
	var e=thieves[0]
	check(s.material==cash+4 and e.loot==2,"intercept")
	s.memory.world.currents.recover(s,e)
	s.memory.world.currents.recover(s,e)
	check(s.material==cash+6 and r.pay(s,1)==0,"return once")

func retry_shaman():
	var s=board()
	var c=Vector2i(5,2)
	s.build(c,"turret")
	s.towers[c].bound=true
	s.shaman_due=1
	s.start_wave()
	s._update_spawns(5)
	var e=s.enemies.filter(func(v):return v.has("shaman")).front()
	e.progress=100
	s.step(DT)
	check(s.shaman_due==2 and s.towers[c].has("bound"),"escaped shaman returns")
	s.start_wave()
	check(s.active_waves.back().has("shaman"),"retry scheduled")
	s=board()
	s.wave=49
	for i in 12: s.build(Vector2i(i,2),"rocket")
	s.start_wave()
	advance(s,310)
	check(s.shaman_due==0,"no unresolved final curse")

func tempo():
	var slow=board()
	for i in 6:
		slow.start_wave()
		slow.memory.reactions.tick(slow,9.0)
	check(not slow.memory.responses.has("rift"),"slow overlap")
	var calm=board()
	calm.start_wave()
	calm.step(DT)
	calm.active_waves[0].spawned=calm.active_waves[0].total
	calm.enemies[0].hp=0.01
	calm.start_wave()
	check(calm.memory.reactions.rapid_launches.is_empty(),"negligible overlap")
	for depth in [2,6]:
		var s=board()
		for i in (14 if depth==2 else 6):
			if s.active_count()>=depth:
				var w=s.active_waves.front()
				w.spawned=w.total
				s.enemies=s.enemies.filter(func(e):return e.wave!=w.wave)
				s._check_wave_end()
				check(s.best_wave==w.wave,"actual clear")
			s.start_wave()
			s.step(DT)
			if i<4: check(not s.memory.responses.has("rift"),"four launches are safe")
			if depth==2 and s.memory.responses.has("rift"): break
		var giants=s.enemies.filter(func(e):return e.has("colossus"))
		check(giants.size()==(0 if depth==2 else 1),"rift depth "+str(depth))
		if giants.size():
			giants[0].progress=100
			s.step(DT)
			check(s.integrity==10,"giant damage")

func control():
	var s=board()
	for i in [4,5]:
		var c=Vector2i(i,2)
		s.build(c,"cold")
		for j in 5: s.upgrade_stat(c,"rate")
	s.build(Vector2i(4,1),"haste")
	s.start_wave()
	s._update_spawns(DT)
	s.active_waves[0].spawned=s.active_waves[0].total
	var e=s.enemies.front()
	e.hp=1e10
	e.max_hp=e.hp
	e.progress=4
	e.speed_base=0.15
	advance(s,180)
	check(e.progress<4.05,"full first hold")
	advance(s,7020)
	print("120s control progress ",e.progress)
	check(e.progress>5,"control escape")
	s=board()
	s.start_wave()
	s.step(DT)
	e=s.enemies.front()
	e.strain=6.0
	advance(s,200)
	check(not e.has("strain"),"resistance recovers")

func links():
	for combo in [true,false]:
		var s=board()
		var c=Vector2i(6,2)
		s.build(c,"turret")
		if combo:
			s.build(Vector2i(5,2),"turret")
			s.learn_talent(c)
			s.learn_talent(Vector2i(5,2))
		else:
			for x in [5,6,7]: s.build(Vector2i(x,1),"haste")
		s.start_wave()
		s._update_spawns(DT)
		var e=s.enemies.front()
		e.hp=1e9
		e.max_hp=e.hp
		e.progress=6
		e.speed_base=0
		s.active_waves[0].spawned=s.active_waves[0].total
		for i in 3000:
			s.step(DT)
			if s.memory.responses.has("discord"): break
		check(not s.memory.responses.has("discord"),"auras and repeated combos alone are safe")
	for style in ["pairs","hub","seven","few"]:
		var s=board()
		if style in ["pairs","few"]:
			for x in range(0,12 if style=="pairs" else 10,2):
				s.build(Vector2i(x,1),"turret")
				s.build(Vector2i(x,2),"expander")
		else:
			s.build(Vector2i(5,1),"turret")
			for c in [Vector2i(4,1),Vector2i(5,0),Vector2i(5,2),Vector2i(6,1)]:
				s.build(c,"expander")
			for c in [Vector2i(4,0),Vector2i(4,2),Vector2i(6,0)]: s.build(c,"expander")
			if style=="hub": s.build(Vector2i(6,2),"expander")
		s.start_wave()
		s._update_spawns(DT)
		s.enemies.front().hp=1e8
		s.enemies.front().speed_base=0
		advance(s,330)
		check(s.memory.reactions.affected.is_empty(),"link grace "+style)
		advance(s,60)
		var exploit=style in ["pairs","hub"]
		check(s.memory.reactions.affected.size()==(3 if style=="pairs" else int(exploit)),"threshold "+style)
		if not exploit: continue
		s.enemies.clear()
		s.active_waves[0].spawned=s.active_waves[0].total
		s._check_wave_end()
		var restored=Sim.new()
		check(restored.restore(JSON.parse_string(JSON.stringify(s.checkpoint()))) and restored.memory.reactions.affected.size()==s.memory.reactions.affected.size(),"restore discord")
		restored.start_wave()
		advance(restored,320)
		check(restored.memory.reactions.affected.is_empty(),"temporary")

func dense():
	var s=Sim.new()
	s.new_game("labyrinth","endless")
	# Keep the formation fixed so other Chaos events do not take the lock.
	s.wave_seed = 80371
	s.material=8000
	s.wave=21
	for y in [0.65,2.14,2.86,4.14,4.86,6.25]:
		for x in 14:
			var c=s.Placement.key(Vector2(1.1+x*0.68,y))
			if s.buildable(c): s.build(c,"fire" if x<8 and y<2.5 else "cold")
	var r=s.memory.reactions
	var count=s.towers.size()
	var linked=s.towers.values().filter(func(t):return t.host.x>=0).size()
	print("peak ",s.towers.values().map(func(t):return t.mods.size()).max())
	check(count>=60 and linked>0,"dense auto connections")
	for i in 14: r.observe_links(s,false)
	check(not s.memory.responses.has("discord"),"ordinary elemental layout")
	s.start_wave()
	advance(s,255)
	print("dense ",count," linked ",linked," bound ",r.seals.size())
	check(r.seals.size()==floori(count*2.0/3),"dense majority")
	for x in range(11,15): s.build(Vector2i(x,0),"cold")
	check(s.towers.size()>count and r.seals.size()==floori(s.towers.size()*2.0/3),"maintain majority")
