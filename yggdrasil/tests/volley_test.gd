extends SceneTree
const Sim := preload("res://scripts/sim.gd")
const Fire := preload("res://scripts/ui/road_fire.gd")
const Roles := preload("res://scripts/m2/roles.gd")
const Talents := preload("res://scripts/m2/talents.gd")
const Launcher := Vector2i(5,2)
const Lens := Vector2i(6,2)
var errors := 0

func check(ok: bool,label: String) -> void:
	if not ok:
		push_error(label)
		errors += 1

func _initialize() -> void:
	var road := Fire.new()
	road.prepare([PackedVector2Array([Vector2.ZERO,Vector2(3,0),Vector2(3,3)]),
		PackedVector2Array([Vector2.ZERO,Vector2(3,0),Vector2(3,-3)])])
	var bend := Vector2(3,0)
	road.burn(bend,1.0,0.6)
	var count := road.burning.size()
	road.burn(bend,1.0,0.5)
	check(count>=9 and count==road.burning.size(),"one fire on shared paving")
	for i in road.burning:
		var p: Vector2 = road.beds[i].point
		check((p.x==3 or p.y==0) and p.distance_to(bend)<1 and road.burning[i]<=0.6,"only paved damage area")
	road.prepare(road._source)
	check(road.burning.is_empty(),"extinguished")
	var s := Sim.new()
	s.material = 10000
	for cell in [Launcher,Lens]:
		var id := "rocket" if cell==Launcher else "laser"
		check(s.build(cell,id),"buy "+id)
		for track in Talents.DATA[id][1]:
			for j in range(1,Talents.DATA[id][1][track]):
				check(s.upgrade_stat(cell,track),"learn "+id)
	s.start_wave()
	s._update_spawns(0.01)
	var e: Dictionary = s.enemies[0]
	e.progress = 5
	e.max_hp = 10000.0
	e.hp = 10000.0
	var rack: Dictionary = s.towers[Launcher]
	for j in 240:
		Talents.tick(s,Launcher,rack,1.0/60)
	check(rack.satellites==6,"reserve fills before launch")
	var start := s._center(Launcher)+Talents.orbit(rack,5)
	check(s.try_combo(Launcher,e),"trigger")
	var a: Dictionary = s.volley.running.front()
	check(a.p.is_equal_approx(start) and rack.satellites==5 and rack.salvo==5,"take one visible satellite")
	s.volley.tick(s,0.4)
	check(e.hp==10000 and start.distance_to(a.p)>0.2,"wind-up without ghost blast")
	s.volley.tick(s,0.2)
	check(e.hp<10000 and s.volley.flashes.back().kind=="ray","flying prism strikes")
	var clone := e.duplicate(true)
	clone.id += 10
	clone.progress += 0.4
	s.enemies.append(clone)
	e.hp = 0
	for j in 112:
		s.volley.tick(s,1.0/60)
	check(a.target==clone.id and a.age<a.life,"retarget before dive")
	var hp: float = clone.hp
	for j in 30:
		s.volley.tick(s,1.0/60)
	check(clone.hp<hp and s.volley.running.is_empty() and s.shots.back().kind=="nova","detonation once")
	check(s.volley.flashes.any(func(f): return f.kind=="rocket_boom"),"orbital rocket carries blast")
	s.volley.flashes.clear()
	hp = clone.hp
	Talents.repeat_shot(s,Launcher,rack)
	check(rack.satellites==4 and clone.hp==hp,"solo shot in flight")
	s.volley.tick(s,0.25)
	check(clone.hp<hp,"solo shot lands")
	check(s.volley.flashes.any(func(f): return f.kind=="rocket_boom"),"salvo rocket shows blast")
	clone.curse = 3.0
	clone.doom = 0.45
	clone.debt = 0.0
	s._damage(clone,100)
	check(is_equal_approx(clone.debt,46),"debt accrues")
	hp = clone.hp
	Roles.cash_out(s,clone)
	Roles.cash_out(s,clone)
	check(is_equal_approx(hp-clone.hp,46),"debt paid once")
	clone.poison = 2.0
	Roles.kindle(s,clone)
	hp = clone.hp
	Roles.kindle(s,clone)
	check(clone.hp==hp and clone.burn>0,"no repeated toxic ignition per frame")
	s._clear_wave_state()
	check(s.volley.flashes.is_empty() and s.volley.beams.is_empty(),"wave reset")
	print("volley errors: ",errors)
	quit(int(errors>0))
