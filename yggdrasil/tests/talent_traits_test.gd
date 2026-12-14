extends SceneTree
## Deterministic skill interactions. Checks damage budgets and the recipients
## reported to the renderer, including distinct enemies sharing a fork arm.
const Sim := preload("res://scripts/sim.gd")
const Skills := preload("res://scripts/m2/talents.gd")
const C := Vector2i(5,2)
const HOST := Vector2i(4,2)
const OTHER := Vector2i(6,2)
var errors := 0
var checks := 0

func check(value: bool,label: String) -> void:
	checks += 1
	if not value:
		errors += 1
		push_error(label)

func board(id: String,map_id := "origin"):
	var s := Sim.new()
	s.new_game(map_id,"campaign")
	s.material = 10000
	check(s.build(C,id) and s.learn_talent(C),"build "+id)
	return s

func foe(s,progress: float,kind := "normal") -> Dictionary:
	s._spawn_enemy({"plan":[kind],"wave":1},0,s.wave_cfg(1))
	var e: Dictionary = s.enemies.back()
	e.progress = progress
	e.hp = 500.0
	e.max_hp = 500.0
	return e

func _initialize() -> void:
	test_salvo()
	test_ice_and_spores()
	test_grove()
	test_chrono()
	test_mirrors()
	test_prism()
	print("Talent interactions: %d checks, %d errors" % [checks,errors])
	quit(int(errors>0))

func test_salvo() -> void:
	var s = board("turret")
	var a := foe(s,5.0)
	var b := foe(s,4.5)
	var d: float = s._tower_damage(C)*0.75
	a.hp = 1.0
	Skills.activate(s,C,a)
	Skills.repeat_shot(s,C,s.towers[C])
	check(a.hp==0 and is_equal_approx(b.hp,500.0-(d-1.0)),"one ricochet preserves burst budget")
	s = board("electric")
	a = foe(s,5)
	b = foe(s,4.9)
	var marked := foe(s,4)
	marked.charge = 1.0
	Skills.activate(s,C,a)
	Skills.repeat_shot(s,C,s.towers[C])
	check(marked.hp<500.0 and b.hp==500.0,"charge attracts the jump")

func test_ice_and_spores() -> void:
	var s = board("cold")
	var a := foe(s,5.0)
	var b := foe(s,5.3)
	a.frost = 1.0
	Skills.activate(s,C,a)
	check(a.frost==0 and a.frozen>0 and b.frozen>0,"ice breaks and binds")
	check(b.hp<500 and is_equal_approx(1000-a.hp-b.hp,2.0*s._tower_damage(C)),"splinters share damage")
	s = board("cold")
	for i in 30:
		var v := foe(s,5+i*0.02)
		v.frost = 4.0
	Skills.activate(s,C,s.enemies[0])
	check(s.shots.size()==4,"at most three splinters in a crowd")
	var damage := 0.0
	for v in s.enemies:
		damage += 500.0-v.hp
	check(is_equal_approx(damage,30*2*s._tower_damage(C)),"same damage budget in a crowd")
	s = board("poison")
	a = foe(s,5)
	b = foe(s,6.4)
	var outside := foe(s,6.8)
	var beyond := foe(s,6.9)
	b.poison = 1.0
	Skills.activate(s,C,a)
	check(b.hp==488 and outside.poison>0 and beyond.poison==0,"infection crosses edge only once")
	s = board("transmute")
	a = foe(s,5)
	b = foe(s,4.5)
	a.poison = 1.0
	b.poison = 3.0
	var money: int = s.material
	Skills.support(s,C,s.towers[C])
	check(s.material==money+1 and a.charge==4.0 and b.get("charge",0.0)==0.0,"one synthesis per pulse")

func test_grove() -> void:
	var s = board("tentacles","fork")
	var a := foe(s,7,"healer")
	var b := foe(s,6.4,"healer")
	var other_arm := foe(s,10.5,"split")
	check(a.route_id!=b.route_id and Skills.same_route(s,a,b),"shared path despite different IDs")
	Skills.activate(s,C,a)
	check(b.progress==7 and other_arm.progress==10.5,"pull cannot transfer across a fork")
	s = board("roots")
	a = foe(s,5)
	b = foe(s,6)
	Skills.activate(s,C,a)
	check(a.frozen>b.frozen and b.frozen>0,"stronger roots at trunk")
	check(s.shots[0].to==s._center(C) and s.shots[0].radius==s.tower_range(C),"correct root radius")
	s = board("collector")
	a = foe(s,5)
	a.bounty = 2
	a.bounty_time = 4.0
	Skills.support(s,C,s.towers[C])
	check(a.bounty==2 and a.bounty_time==4.0,"stronger harvest preserved")

func test_chrono() -> void:
	var s = board("slow")
	var a := foe(s,5)
	var b := foe(s,6)
	b.speed_mult = 1.4
	Skills.support(s,C,s.towers[C])
	check(b.frozen==2*a.frozen,"stasis catches rush")
	s = board("haste")
	check(s.build(HOST,"turret") and s.build(OTHER,"laser"),"haste neighbors")
	foe(s,5)
	Skills.support(s,C,s.towers[C])
	check(s.towers[C].get("skill_cd",0)==0,"wait for actual attack")
	s._cd[HOST] = 1.0
	s._ramp[OTHER] = {"time":2.9,"id":1}
	Skills.support(s,C,s.towers[C])
	check(is_equal_approx(s._cd[HOST],0.35) and s._ramp[OTHER].time==s.LASER_RAMP_CAP,"haste and ramp cap")
	check(s.shots.back().partners==[HOST,OTHER],"haste recipients")

func test_mirrors() -> void:
	for id in ["link","expander"]:
		var s = board(id)
		check(s.build(HOST,"turret") and s.towers[C].host==HOST,"attached "+id)
		var a := foe(s,5.0)
		var near := foe(s,4.8)
		var far := foe(s,2.2)
		a.curse = 5.0
		Skills.support(s,C,s.towers[C])
		check(a.hp==500 and far.hp<500,"spare primary "+id)
		if id=="link":
			check(near.curse==3.0 and far.curse==3.0,"bounded reflected curse")
		else:
			check(near.hp==500.0,"lens chooses farthest target")
		check(s.shots.back().partners==[HOST],"host recipient "+id)

func test_prism() -> void:
	var s = board("laser")
	check(s.build(HOST,"laser") and s.build(OTHER,"laser"),"prism neighbors")
	var e := foe(s,3)
	s.lasers.prepare(s,1.0/60)
	Skills.activate(s,HOST,e)
	check(s.shots[0].cell==HOST and s.shots[0].partners==[OTHER,C],"ordered relays into the firing end")
