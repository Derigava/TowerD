extends SceneTree
const Sim = preload("res://scripts/sim.gd")
const Combos = preload("res://scripts/m2/combos.gd")
const CELLS := [Vector2i(5,2),Vector2i(6,2),Vector2i(5,1),Vector2i(6,1),Vector2i(4,1)]
var errors := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		errors += 1

func _initialize() -> void:
	call_deferred("run")

func capture(name: String) -> void:
	for i in 5:
		await process_frame
	if DisplayServer.get_name() != "headless":
		root.get_texture().get_image().save_png("user://" + name + ".png")

func setup(s,code: String) -> void:
	s.material = 10000
	for i in code.length():
		check(s.build(CELLS[i],Combos.TYPES[code[i]]), "build " + code)
	check(Combos.formation(s,CELLS[0],true).is_empty(),"not before upgrades")
	for i in code.length():
		var req := Combos.training(s,Combos.TYPES[code[i]])
		for stat in req:
			for level in range(1,req[stat]):
				check(s.upgrade_stat(CELLS[i],stat) if stat!="" else s.upgrade(CELLS[i]),"unlock "+code)
		if i < code.length()-1 and code.length()==2:
			check(Combos.formation(s,CELLS[0],true).is_empty(),"both must be ready")

func run() -> void:
	for code in Combos.TABLE:
		var s := Sim.new()
		setup(s,code)
		check(s.restore(s.checkpoint()),"restore " + code)
		var group := Combos.formation(s,CELLS[0],true)
		check(group.get("code","") == code,"formation " + code)
		s.start_wave()
		s._update_spawns(0.01)
		var e: Dictionary = s.enemies[0]
		e.hp = 10000
		check(s.try_combo(CELLS[0],e),"fire " + code)
		check(s.shots.back().code == code,"cast " + code)
		if code.begins_with("R"):
			check(e.hp == 10000 and s.volley.running.back().mode=="orbit","deferred launch " + code)
			for tick in 180:
				s.volley.tick(s,1.0/60)
			check(e.hp < 10000 and s.shots.back().kind=="nova","orbital impact " + code)
		else:
			check(e.hp < 10000,"damage " + code)
		for i in code.length():
			check(s.towers[CELLS[i]].combo_cd > 0,"shared recovery")
			check(not s.try_combo(CELLS[i],e), "no reuse")
		for i in 120:
			s.step(1.0/60)
		check(s.sell(CELLS[1]),"sale")
		check(Combos.formation(s,CELLS[0]).get("code","") != code,"remove " + code)
	for leader in ["B","G","R"]:
		var s := Sim.new()
		setup(s,"BRG")
		for i in 10:
			s.upgrade_stat(CELLS["BRG".find(leader)],"range")
		s.start_wave()
		var got := ""
		for i in 240:
			s.step(1.0/60)
			for shot in s.shots:
				if shot.has("code"):
					got = shot.code
			if got != "":
				break
		check(got=="BRG", "first by range: " + leader + " got " + got)
	var g = load("res://scenes/game.tscn").instantiate()
	g.save_path = ""
	root.add_child(g)
	setup(g.sim,"BRG")
	g.hud.set_notice("")
	g.hud._select(CELLS[0])
	g.hud.refresh()
	await capture("group")
	g.hud._open_menu()
	g.hud._menu_overlay.open("combos")
	await capture("empty-book")
	check(g.hud._menu_overlay.visible and g.hud.journal.combos.is_empty(),"no entries before activation")
	g.hud._menu_continue()
	g.sim.new_game("origin","campaign")
	g.hud._clear_selection()
	setup(g.sim,"BRG")
	g.hud.set_notice("")
	for i in 10:
		g.sim.upgrade_stat(CELLS[0],"range")
	g.sim.start_wave()
	for i in 300:
		g.sim.step(1.0/60)
		if g.sim.shots.any(func(shot): return shot.has("code")):
			break
	g.hud.refresh()
	await capture("volley")
	for code in Combos.Crossing.PAIRS:
		g.sim.new_game("origin","campaign")
		g.sim.material = 12000
		for i in 2:
			var cell := Vector2i(5,2+i*2)
			check(g.sim.build(cell,Combos.TYPES[code[i]]) and g.sim.learn_talent(cell),"gate build")
		g.hud._select(CELLS[0])
		g.sim.start_wave()
		g.sim._update_spawns(0.01)
		g.sim.enemies[0].progress = 5.0
		g.sim.enemies[0].hp = 9000
		check(g.sim.try_combo(CELLS[0],g.sim.enemies[0]),"gate trigger "+code)
		g.sim.volley.tick(g.sim,0.35)
		g.hud.refresh()
		await capture("crossing-"+code)
	g.hud._clear_selection()
	g.sim.new_game("origin","campaign")
	g.hud._painted_fx.reset()
	g.sim.build(Vector2i(3,1),"laser")
	g.sim.build(Vector2i(3,4),"rocket")
	g.sim.build(Vector2i(2,2),"turret")
	g.sim.start_wave()
	for i in 160:
		g.sim.step(1.0/60)
		g.hud._tick_painted(1.0/60)
		if g.hud._painted_fx.events.any(func(ev): return ev.stream):
			break
	check(g.hud._painted_fx.events.any(func(ev): return ev.stream),"live laser")
	g.set_physics_process(false)
	g.hud.refresh()
	await capture("laser")
	g.queue_free()
	await process_frame
	await process_frame
	print(Combos.TABLE.size()," formations, errors: ",errors)
	quit(int(errors > 0))
