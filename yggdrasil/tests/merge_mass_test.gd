extends SceneTree

const Sim := preload("res://scripts/sim.gd")
const Chaos := preload("res://scripts/m2/chaos.gd")
const DT := 1.0/60.0
var checks := 0
var failures := 0


func _initialize() -> void:
	test_spawn_health()
	test_single_wave()
	test_overlap()
	test_fork_and_credit()
	test_status_transfer()
	test_secondary()
	print("Merge mass: %d checks, %d failures" % [checks,failures])
	quit(int(failures>0))


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func test_spawn_health() -> void:
	var s := Sim.new()
	s.new_game("origin",Sim.MODE_CAMPAIGN)
	for n in [6,11,18,30,42,50]:
		var cfg := s.wave_config(n)
		var entry := {"wave":n,"plan":s._build_spawn_plan(cfg)}
		s.enemies.clear()
		for index in cfg.count:
			s._spawn_enemy(entry,index,cfg)
		var count := 0
		var base_health := true
		for e in s.enemies:
			if e.has("warden"):
				check(e.kind=="normal" and e.get("fn2","")=="" and e.hp<=cfg.hp*3.25,"wardens have their own health and cannot merge")
			else:
				base_health = base_health and e.hp==cfg.hp and e.max_hp==cfg.hp
			if e.kind=="merge":
				count += 1
		check(base_health and count==cfg.specials.merge,"wave %d spawns the planned pack at base health"%n)


# The mass fixtures below require exactly four adjacent merges before the first
# split and exactly 18 merges across six waves. Exercise procedural plans above.
class OrderedWave extends "res://scripts/sim.gd":
	func wave_config(n: int) -> Dictionary:
		return WaveGen.wave_config(n,Maps.resolve(map_id),mode)

# Even in a single wave a merged pack is much larger than a split offspring.
func test_single_wave() -> void:
	var s := OrderedWave.new()
	s.new_game("origin",Sim.MODE_CAMPAIGN)
	s.start_specific(42)
	var hp: float = s.wave_config(42).hp
	var pack := {}
	var split := {}
	for i in 360:
		s.step(DT)
		for e in s.enemies:
			if e.kind=="merge" and pack.is_empty():
				pack = e
				for enemy in s.enemies: enemy.frozen=2.5
			if e.kind=="split":
				split = e
		if not split.is_empty():
			break
	check(pack.get("merge_count",1)==4 and is_equal_approx(pack.max_hp,4.0*hp),"four bodies form a single pack")
	s._damage(split,split.hp)
	s.step(DT)
	var child: Dictionary = s.enemies.back()
	check(is_equal_approx(child.max_hp,0.4*hp) and is_equal_approx(pack.max_hp/child.max_hp,10.0),"pack vs offspring explains a tenfold HP gap")
	print("Wave 42: %.1f base HP, %.1f merged, %.1f split" % [hp,pack.max_hp,child.max_hp])


# Real campaign queue, no towers. The first pack gets caught in a test freeze.
# Reconstruct each mass from spawn events, including merges of merged groups.
func test_overlap() -> void:
	var s := OrderedWave.new()
	s.new_game("origin",Sim.MODE_CAMPAIGN)
	var arrivals := {}
	s.encountered.connect(func(e):
		if e.kind=="merge":
			arrivals[e.id] = e.duplicate())
	s.wave = 35
	s.queue_waves(6)
	check(s.start_wave(),"launch waves 35–40")
	for i in 300:
		s.step(DT)
		if arrivals.size()==1:
			for enemy in s.enemies: enemy.frozen=2.5
	var seen := {}
	var largest := 1.0
	for e in s.enemies:
		if e.kind!="merge":
			continue
		var ids := [e.id]
		ids.append_array(e.get("merged_ids",[]))
		var waves := {}
		var hp := 0.0
		var reward := 0
		for id in ids:
			check(arrivals.has(id) and not seen.has(id),"each participant exists exactly once")
			seen[id] = true
			waves[arrivals[id].wave] = true
			hp += arrivals[id].hp
			reward += arrivals[id].reward
		check(e.get("merge_count",1)==ids.size(),"mass counts include the survivor")
		check(is_equal_approx(e.hp,hp) and is_equal_approx(e.max_hp,hp),"all HP trace back to spawns")
		check(e.reward==reward,"no reward lost or created")
		var source_waves: Array = e.get("merge_waves",[e.wave])
		check(source_waves.size()==waves.size() and waves.has_all(source_waves),"all contributing waves retained")
		print("Waves %s: %d bodies, %.1f HP, base reward %d" % [source_waves,ids.size(),hp,reward])
		largest = maxf(largest,e.max_hp/arrivals[e.id].max_hp)
	check(arrivals.size()==18 and seen.size()==arrivals.size(),"all 18 merge creatures accounted for")
	check(largest>10.0,"a large pack still merges under roots")


func _spawn(s: Sim,wave: int,kind: String="merge",fn2: String="") -> Dictionary:
	var plan := [{"kind":kind,"fn2":fn2}]
	s._spawn_enemy({"wave":wave,"plan":plan},0,{"hp":40.0,"reward":3})
	return s.enemies.back()


func test_fork_and_credit() -> void:
	var s := Sim.new()
	s.new_game("fork")
	s.phase = "active"
	var before := s.material
	for n in [6,9]:
		s.active_waves.append({"wave":n,"total":1,"spawned":1,"cfg":s.wave_config(n),"timer":0.0})
	var a := _spawn(s,6)
	var b := _spawn(s,9)
	var other := _spawn(s,6,"healer","merge")
	# Same world point in the common tail, different progress coordinates.
	a.progress = 12.0
	b.progress = 12.1
	other.progress = 8.0
	other._heal_t = 2.0
	b.hp = 7.0
	s.step(DT)
	check(s.enemies.size()==2 and a.hp==47.0 and a.max_hp==80.0,"injuries survive a merge")
	check(a.get("merged_ids",[])==[b.id] and a.get("act","")=="merge","absorption is visible")
	check(s._routes.size()==2 and not s._routes.has(b.id),"only absorbed route released")
	check(s.material==before and s.active_wave_numbers()==[6,9],"no early credit for wave 9")
	s.step(DT)
	check(s.enemies.size()==2 and other.progress<8.1,"progress never jumps between fork arms")
	s._damage(a,a.hp)
	s.step(DT)
	check(s.active_wave_numbers()==[6] and s.material==before+6+Sim.WAVE_STIPEND,"one merged kill and one completed wave")
	s._damage(other,other.hp)
	s.step(DT)
	check(s._routes.is_empty() and s.material==before+9+2*Sim.WAVE_STIPEND,"each wave credited once")


func test_status_transfer() -> void:
	var s := Sim.new()
	var a := _spawn(s,6)
	var b := _spawn(s,6)
	a.poison = 5.0
	a.td_count = 1
	s.Talents.hold(a,"grasp",0.3)
	s.Talents.hold(b,"grasp",0.2)
	s.Talents.hold(b,"ice",0.45)
	b.portal_used = true
	b.td_count = 3
	b.td_progress = 0.0
	b.bounty = 2
	b.bounty_time = 1.0
	b._agit_boost = true
	b._agit_base = 1.0
	b.speed_mult = Chaos.AGITATOR_MULT
	b._agit_t = 0.6
	var statuses := ["venom","sear","fracture","doom","debt","echo_lock","burn","frost","curse","poison","res_mark","charge"]
	for key in statuses:
		b[key] = 2.0
	Chaos.tick(s.enemies,DT,s.enemy_position,s._fresh_id)
	for key in statuses:
		check(a.get(key,0)==(5.0 if key=="poison" else 2.0),"retains strongest "+key)
	check(a.portal_used and a.td_count==3 and a.get("td_progress",-1)==0.0,"portal limits kept, including exit zero")
	check(a.get("bounty",0)==2 and a.get("bounty_time",0)==1.0,"bounty and expiry travel together")
	check(a.frozen==0.45 and a.holds=={"grasp":0.3,"ice":0.45},"individual holds retained")
	check(a.speed_mult==Chaos.AGITATOR_MULT,"haste transferred")
	Chaos.tick(s.enemies,0.7,s.enemy_position,s._fresh_id)
	check(a.speed_mult==1.0 and not a.has("act"),"haste and animation expire")


func test_secondary() -> void:
	var s := Sim.new()
	var a := _spawn(s,6)
	var b := _spawn(s,9,"merge","incubator")
	b.offspring_left = 0
	Chaos.tick(s.enemies,DT,s.enemy_position,s._fresh_id)
	Chaos.tick(s.enemies,DT,s.enemy_position,s._fresh_id)
	check(a.get("fn2","")=="incubator" and s.enemies.size()==1,"a spent reserve cannot restart")

	s.reset()
	a = _spawn(s,6)
	_spawn(s,9,"merge","incubator")
	for i in 6:
		Chaos.tick(s.enemies,1.0,s.enemy_position,s._fresh_id)
	check(s.enemies.size()==1+Chaos.INCUBATOR_OFFSPRING,"offspring do not start another brood")
	check(s.enemies.back().get("merge_waves",[])==[6,9],"later offspring hold both waves")

	s.reset()
	a = _spawn(s,6)
	_spawn(s,9,"split","merge")
	Chaos.tick(s.enemies,DT,s.enemy_position,s._fresh_id)
	var reward := Chaos.settle_death(a,s.enemies,s._fresh_id)
	var children := s.enemies.duplicate()
	for child in children:
		check(child.get("merge_waves",[])==[6,9],"split keeps both waves")
		reward += Chaos.settle_death(child,s.enemies,s._fresh_id)
	check(s.enemies.is_empty() and reward==6,"split cannot renew itself or duplicate the budget")
