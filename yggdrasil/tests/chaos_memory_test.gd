extends SceneTree
const Sim = preload("res://scripts/sim.gd")
var errors := 0
var checks := 0
func check(ok: bool, label: String):
	checks+=1
	if not ok:
		push_error(label)
		errors+=1

func _initialize():
	var s = Sim.new()
	var total := 0.0
	for n in range(1,7):
		total += s.wave_config(n).hp
		check(s.start_wave(),"start")
		s.step(1.0/60)
		var core: Dictionary = s.enemies.front()
		check(s.enemies.size()==1 and core.get("merge_count",1)==n,"exactly one vanguard")
		check(is_equal_approx(core.max_hp,total*Sim.Confluence.MASS[n]/n),"budget %d"%n)
		check(s.active_waves.size()==n,"sources still in flight")
		if n==5: print("Five waves: ",core.max_hp," base ",total)
	var leader: Dictionary = s.enemies.front()
	for w in s.active_waves: w.spawned=w.total
	s._check_wave_end()
	check(is_equal_approx(leader.hp,total) and leader.shell==0,"losing all escorts breaks shield")
	check(s.active_count()==6,"no early payout")
	leader.hp=0.0
	s.step(1.0/60)
	check(s.active_count()==0,"all six cleared")
	s.reset()
	s.start_wave()
	for i in 65: s.step(1.0/60)
	s.start_wave()
	s.step(1.0/60)
	check(s.enemies.all(func(e):return not e.has("shell")),"spaced starts")
	s.new_game("origin","campaign")
	s.queue_waves(6)
	s.start_wave()
	s.step(1.0/60)
	check(s.enemies.size()==6,"campaign stays authored")
	s.reset()
	s.wave=5
	for i in 6: s.memory.record({"fire_kill":true})
	s.memory.resolve(s)
	check(s.memory.pending=="fire","burn signal")
	var saved:=JSON.stringify(s.checkpoint())
	s.reset()
	check(s.restore(JSON.parse_string(saved)) and s.memory.pending=="fire","persist telegraph")
	s.start_wave()
	check(s.memory.known==["fire"],"learn once")
	var restored:=Sim.new()
	check(restored.restore(s.checkpoint()) and restored.memory.known.is_empty() and restored.memory.pending=="fire","rollback before event")
	s.reset()
	s.wave=8
	s.material=9999
	for i in 4: s.build(Vector2i(3+i,2),"laser")
	s.memory.resolve(s)
	check(s.memory.pending=="beam","chain trigger")
	s.reset()
	s.wave=10
	s.memory.known=["beam","fire"]
	check(s.start_wave(),"hunt")
	for i in 120: s.step(1.0/60)
	check(s.enemies.any(func(e):return e.get("warden","")=="Стеклорез пепла"),"named predator")
	check(s.enemies.any(func(e):return e.get("adaptation","")=="fire"),"inherited escort")
	s.reset()
	check(s.memory.known.is_empty() and s.memory.pending=="","no meta")
	for id in Sim.Memory.EVENTS:
		var entry:={"wave":8,"plan":["normal","normal","normal","merge"]}
		s.memory.pending=id
		s.memory.prepare(entry)
		check(entry.mutations.size()==2 and not entry.mutations.has(3),"preserve specials "+id)
		var enemy:={"id":1,"hp":1,"burn":1,"poison":1,"frozen":1}
		Sim.Memory.imprint(enemy,id)
		Sim.Memory.react(enemy,0.1)
		check(enemy.adaptation==id,"adaptation "+id)
	var fx:=Sim.Effects.new()
	for i in 10:
		for j in 80: check(fx._claim(Vector2i(i,0),{"id":j},false),"first stamp")
	check(not fx._claim(Vector2i.ZERO,{"id":0},false),"800 pairs do not reset the first")
	check(fx._claim(Vector2i.ZERO,{"id":0},true),"independent poison")
	print("Adaptation: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
