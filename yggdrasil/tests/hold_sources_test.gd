extends SceneTree
const Sim := preload("res://scripts/sim.gd")
const Skills := preload("res://scripts/m2/talents.gd")
const Groups := preload("res://scripts/m2/combos.gd")
const CELLS := [Vector2i(5,2),Vector2i(5,1),Vector2i(4,2)]
var checks := 0
var errors := 0

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		errors += 1
		push_error(label)

func foe(s: Sim, kind := "normal") -> Dictionary:
	s._spawn_enemy({"plan":[kind],"wave":1},0,{"hp":1000.0,"speed":1.0})
	var e: Dictionary = s.enemies.back()
	e.progress = 5.0
	return e

func skill(id: String) -> Sim:
	var s := Sim.new()
	s.material = 10000
	check(s.build(CELLS[0],id) and s.learn_talent(CELLS[0]),"learn "+id)
	return s

func _initialize() -> void:
	test_sources()
	test_overlap()
	test_healing()
	print("Hold sources: %d checks, %d errors"%[checks,errors])
	quit(int(errors>0))

func test_sources() -> void:
	var kinds := {"roots":"snare","tentacles":"grasp","cold":"ice","slow":"stasis","portal":"echo"}
	for id in kinds:
		var s := skill(id)
		var e := foe(s)
		if id=="portal":
			e.progress = s.portal_endpoints(CELLS[0]).entry-0.03
			s._update_enemies(0.04)
		elif id=="slow":
			Skills.support(s,CELLS[0],s.towers[CELLS[0]])
		else:
			Skills.activate(s,CELLS[0],e)
		check(e.get("holds",{}).get(kinds[id],-1.0)==e.get("frozen",0.0),"source "+id)
	var groups := {"Ta":"snare","YI":"shock","SYI":"shock","Ia":"void"}
	for code in groups:
		var s := Sim.new()
		s.material = 10000
		for i in code.length():
			check(s.build(CELLS[i],Groups.TYPES[code[i]]) and s.learn_talent(CELLS[i]),"build "+code)
		var e := foe(s)
		check(Groups.fire(s,CELLS[0],e) and s.shots.back().code==code,"fire "+code)
		check(e.get("holds",{}).get(groups[code],-1.0)==e.get("frozen",0.0),"combo source "+code)

func test_overlap() -> void:
	var s := Sim.new()
	var e := foe(s)
	Skills.hold(e,"ice",0.9)
	Skills.hold(e,"snare",1.4)
	Skills.hold(e,"ice",0.4)
	check(e.holds.ice==0.9 and e.holds.snare==1.4 and e.frozen==1.4,"shorter refresh cannot shorten another timer")
	s._update_enemies(0.6)
	check(is_equal_approx(e.holds.ice,0.3) and is_equal_approx(e.holds.snare,0.8),"concurrent countdown")
	Skills.hold(e,"ice",0.9)
	s._update_enemies(0.84)
	check(e.holds.keys()==["ice"] and e.progress==5.0,"one source expired, refreshed ice remains")
	s._update_enemies(0.1)
	check(not e.has("holds") and e.frozen==0 and is_equal_approx(e.progress,5.04),"usual partial-tick movement after release")

func test_healing() -> void:
	var s := Sim.new()
	var target := foe(s)
	var healer := foe(s,"healer")
	Sim.Chaos.tick(s.enemies,0.1,s.enemy_position,s._fresh_id)
	check(not target.has("healed") and not healer.has("healed"),"full party")
	target.hp -= 1
	Sim.Chaos.tick(s.enemies,0.1,s.enemy_position,s._fresh_id)
	check(target.hp==target.max_hp and target.healed==0.38 and not healer.has("healed"),"mark actual capped healing")
	Sim.Chaos.tick(s.enemies,0.39,s.enemy_position,s._fresh_id)
	check(not target.has("healed"),"short healing mark expires")
	target.wave=20
	healer.wave=20
	Sim.Wardens.mark(healer)
	target.hp -= 100
	healer.windup = 0.0
	Sim.Wardens.tick(s.enemies,0.1,false)
	check(target.hp==985 and target.healed==0.38 and not healer.has("healed"),"warden marks wounded allies only")
