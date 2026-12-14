extends SceneTree

const Geo := preload("res://scripts/m2/placement.gd")
const Combos := preload("res://scripts/m2/combos.gd")

func _initialize():
	call_deferred("run")

func run():
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	var sim = game.sim
	var hud = game.hud
	sim.new_game("serpentine","campaign")
	sim.material = 3500
	for entry in [["laser",6.04,2.84],["portal",6.04,3.5],["turret",8.96,2.3],["rocket",8.96,2.96],["laser",8.30,2.3]]:
		var k := Geo.key(Vector2(entry[1],entry[2]))
		assert(sim.build(k,entry[0]))
		var req := Combos.training(sim,entry[0])
		for stat in req:
			for i in range(1,req[stat]):
				assert(sim.upgrade_stat(k,stat) if stat!="" else sim.upgrade(k))
	hud.refresh()
	hud.set_notice("")
	await process_frame
	hud._zoom_at(hud._board_viewport().get_center(),1.6)
	hud._pan_by(hud._board_viewport().get_center()-hud._w2s(Vector2(7.5,2.93)))
	hud._build_type = "turret"
	for key in ["valid","blocked"]:
		hud._hover = Geo.key(Vector2(6.03 if key=="valid" else 5.93,2.18))
		assert(sim.buildable(hud._hover)==(key=="valid"))
		hud.queue_redraw()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://curb-"+key+".png")
	quit()
