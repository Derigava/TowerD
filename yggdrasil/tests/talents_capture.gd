extends SceneTree
# Deterministic board recording. Captures the actual HUD and simulation.
const Geo = preload("res://scripts/m2/placement.gd")
const Kit = preload("res://scripts/m2/combos.gd")

func _initialize():
	call_deferred("run")

func run():
	var g = load("res://scenes/game.tscn").instantiate()
	g.save_path = ""
	root.add_child(g)
	g.set_physics_process(false)
	g.set_process(false)
	var hud = g.hud
	hud.set_process(false)
	var sim = g.sim
	sim.new_game("origin","campaign")
	sim.material = 3000
	sim.wave = 38
	for spec in [["laser",2.91,2.59],["laser",4.23,2.06],["laser",5.66,2.55],["rocket",4.06,4.47],["turret",2.23,4.32],["electric",6.13,4.38],["cold",7.36,2.36],["fire",8.48,2.65]]:
		var c := Geo.key(Vector2(spec[1],spec[2]))
		assert(sim.build(c,spec[0]))
		var req := Kit.training(sim,spec[0])
		for stat in req:
			for n in range(1,req[stat]):
				assert(sim.upgrade_stat(c,stat))
	hud.refresh()
	hud.set_notice("")
	sim.start_wave()
	await process_frame
	hud._zoom_at(hud._board_viewport().get_center(),1.85)
	hud._pan_by(hud._board_viewport().get_center()-hud._w2s(Vector2(4.65,3.15)))
	var rect := Rect2i(hud._board_viewport())
	rect.position.y += 4
	rect.size.y -= 8
	print(rect)
	for frame in 300:
		for sub in 2:
			sim.step(1.0/60)
			hud._process(1.0/60)
		hud.refresh()
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image().get_region(rect)
		img.save_jpg("user://frame%04d.jpg" % frame,0.98)
	g.queue_free()
	await process_frame
	quit()
