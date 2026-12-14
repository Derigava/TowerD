extends SceneTree
const Sim := preload("res://scripts/sim.gd")
const Events := preload("res://scripts/ui/bonds.gd")
const Geo := preload("res://scripts/m2/placement.gd")
const Groups := preload("res://scripts/m2/combos.gd")
const Art := preload("res://scripts/ui/bond_art.gd")
const CELLS := [Vector2i(4,2),Vector2i(5,2),Vector2i(3,2),Vector2i(5,1),Vector2i(3,1)]
var errors := 0

func check(ok: bool,msg: String) -> void:
	if not ok:
		push_error(msg)
		errors += 1

func _initialize():
	call_deferred("run")

func run():
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	var s: Sim = game.sim
	var hud = game.hud
	hud.set_process(false)
	var fx: Events = hud._bonds
	for id in Sim.TYPES:
		check(Art.FAMILY.has(id),"family "+id)
	for code in Groups.TABLE:
		s.new_game("origin","campaign")
		s.material = 18000
		hud.bind(s)
		for i in code.length():
			check(s.build(CELLS[i],Groups.TYPES[code[i]]),"build "+code)
			check(s.learn_talent(CELLS[i]),"learn "+code)
		hud._process(0.01)
		check(fx.casts.is_empty() and not fx._ready_links.is_empty(),"anticipation "+code)
		var expected := Groups.formation(s,CELLS[0],true)
		s.start_wave()
		s._update_spawns(0.01)
		check(s.try_combo(CELLS[0],s.enemies[0]),"trigger "+code)
		hud._process(0.15)
		check(fx.casts.size()==1 and fx.casts[0].members==expected.members,"exact group "+code)
		check(fx.resonance.size()==code.length() and fx.resonance[CELLS[1]]>fx.resonance[CELLS[0]],"energy starts outside "+code)
		var age: float = fx.casts[0].age
		s.paused = true
		hud._process(0.5)
		check(fx.casts[0].age==age,"frozen "+code)
		s.paused = false
		s.shots.clear()
		hud._process(0.32)
		check(fx.resonance[CELLS[0]]>fx.resonance[CELLS[1]],"charge reached leader "+code)
		s.sell(CELLS[1])
		s.build(CELLS[1],Groups.TYPES[code[1]])
		hud._process(0.01)
		check(not fx.resonance.has(CELLS[1]),"no transfer to replacement "+code)
		hud._process(1.5)
		check(fx.casts.is_empty() and fx.resonance.is_empty(),"expire "+code)
	var trio := [CELLS[0],CELLS[1],CELLS[3]]
	for forced in ["BRG","RGB","GBR"]:
		s.new_game("origin","campaign")
		s.material = 12000
		for letter in forced:
			var i := "BRG".find(letter)
			s.build(trio[i],Groups.TYPES["BRG"[i]])
			s.learn_talent(trio[i])
		s.start_wave()
		s._update_spawns(0.01)
		var first: Vector2i = trio[0]
		s.try_combo(first,s.enemies[0])
		hud._process(0.12)
		check(fx.casts.size()==1 and fx.casts[0].members[0]==first,"build order "+forced)
		s.sell(first)
		hud._process(0.01)
		check(fx.casts.is_empty(),"sold leader "+forced)
	s.new_game("origin","campaign")
	hud._process(0.1)
	check(fx.casts.is_empty() and fx._ready_links.is_empty(),"no ghosts after reset")
	game.queue_free()
	await process_frame
	print("Formation animation, 30 groups. Errors ",errors)
	quit(int(errors>0))
