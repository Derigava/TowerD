extends SceneTree
const Sim := preload("res://scripts/sim.gd")
const Groups := preload("res://scripts/m2/combos.gd")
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
	root.get_node("AudioEngine").set_bus_mute("Master",true)
	game.set_physics_process(false)
	game.set_process(false)
	var s: Sim = game.sim
	var hud = game.hud
	hud.set_process(false)
	hud._reduced_effects = false
	hud._settings_store.set_value("effects","shot_effects",true)
	var fx = hud._combo_energy
	var signatures := {}
	for frame in 3:
		await RenderingServer.frame_post_draw
	for code in Groups.TABLE:
		s.new_game("origin","campaign")
		s.material = 18000
		hud.bind(s)
		for i in code.length():
			check(s.build(CELLS[i],Groups.TYPES[code[i]]),"build "+code)
			check(s.learn_talent(CELLS[i]),"learn "+code)
		hud._process(.01)
		s.start_wave()
		s._update_spawns(.01)
		var e = s.enemies[0]
		e.hp = 10000.
		e.max_hp = 10000.
		e.progress = 3.5
		check(s.try_combo(CELLS[0],e),"trigger "+code)
		for j in 44:
			s.volley.tick(s,1./60.)
		hud._process(.02)
		hud.queue_redraw()
		for j in 3:
			hud.queue_redraw()
			await RenderingServer.frame_post_draw
		check(fx.count>0,"missing "+code)
		var tile = fx.atlas.get_texture().get_image().get_region(Rect2i(0,0,fx.TILE,fx.TILE))
		check(tile.get_used_rect().has_area(),"blank "+code)
		var key = hash(tile.get_data())
		check(not signatures.has(key),"duplicate "+code+" "+str(signatures.get(key)))
		signatures[key] = code
	hud._reduced_effects = true
	hud.queue_redraw()
	await RenderingServer.frame_post_draw
	check(fx.count==0,"reduced effects")
	game.queue_free()
	await process_frame
	await process_frame
	print("Combo energy: ",signatures.size()," distinct tiles, errors: ",errors)
	quit(int(errors>0))
