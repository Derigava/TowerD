extends SceneTree
## Same game scene and shot ages for both captures. Requires a graphics driver.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		print("Glade lighting requires a graphics driver, skipped")
		quit()
		return
	root.size = Vector2i(1152,648)
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	var h = game.hud
	var s = game.sim
	h.set_process(false)
	h._settings_store.set_value("graphics","show_fps",false)
	h._settings_store.set_value("effects","shot_effects",true)
	s.new_game("fork")
	s.material = 5000
	for item in [[2,2,"fire"],[4,4,"rocket"],[6,2,"electric"],[10,4,"laser"],[12,2,"fire"]]:
		var cell := Vector2i(item[0],item[1])
		if s.buildable(cell):
			s.build(cell,item[2])
	s.start_wave()
	for i in 240:
		s.step(1.0/60)
	h._anim_t = 3.5
	h._reduced_effects = false
	h.refresh()
	s.shots.clear()
	s._emit_shot(Vector2(6.5,2.5),Vector2(5.5,3.5),"electric")
	h._routes.tick(s,0)
	h._routes.tick(s,.055)
	var fx = h._painted_fx
	fx.reset()
	fx._spawn("rocket",Vector2(4.5,4.5),Vector2(4.5,3.5),1)
	fx.events.back().age = fx.events.back().flight+.065
	fx._spawn("fire",Vector2(2.5,2.5),Vector2(2.5,3.5),0)
	fx.events.back().age = .075
	fx._spawn("laser",Vector2(10.5,4.5),Vector2(9.5,3.5),0)
	var frames := []
	for mode in [false,true]:
		h._light.enabled = mode
		for i in 5:
			h.queue_redraw()
			await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		frames.append(frame)
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--out="):
				frame.save_png(arg.trim_prefix("--out=").path_join("after.png" if mode else "before.png"))
	var box: Rect2 = h._board_viewport()
	var diff := 0
	for y in range(0,648,4):
		for x in range(0,1152,4):
			if frames[0].get_pixel(x,y)!=frames[1].get_pixel(x,y):
				if not box.has_point(Vector2(x,y)):
					printerr("Lighting changed HUD at ",Vector2(x,y))
					quit(1)
					return
				diff += 1
	var light_map: Image = h._light.field.get_texture().get_image()
	var fire: Vector2 = h._cell_center(Vector2i(2,2))-Vector2.DOWN*h._cell*.29
	var pixel := Vector2i((fire-box.position)*h._light.scale)
	if light_map.get_pixelv(pixel).r<.3:
		printerr("Missing fire light")
		quit(1)
		return
	h.queue_redraw()
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().get_data()!=frames[1].get_data():
		printerr("Fixed clock produced different frames")
		quit(1)
		return
	s.paused = true
	h._process(0.)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var stopped := root.get_texture().get_image()
	h._process(.25)
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().get_data()!=stopped.get_data():
		printerr("Stopped clock moved the scene")
		quit(1)
		return
	s.paused = false
	var grass = h._sky.meadow.layer
	grass.self_modulate = Color.TRANSPARENT
	await RenderingServer.frame_post_draw
	var bare := root.get_texture().get_image()
	if bare.get_data()==frames[1].get_data():
		printerr("Missing meadow geometry")
		quit(1)
		return
	grass.self_modulate = Color.WHITE
	# Exercise the ground shader independently from the full-screen grade.
	h._light.enabled = false
	h._sky.meadow.layer.self_modulate = Color.WHITE
	h.queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var calm := root.get_texture().get_image()
	h._world._gust(Vector2(7.,5.),-.31,1.)
	h.queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var shifted := root.get_texture().get_image()
	if calm.get_data()==shifted.get_data():
		printerr("No movement from an impact at a fixed wind phase")
		quit(1)
		return
	h._light.enabled = true
	h._reduced_effects = true
	for i in 2:
		h.queue_redraw()
		await RenderingServer.frame_post_draw
	if h._light.surface.visible or h._light.bars.visible:
		printerr("Reduced mode retained lighting")
		quit(1)
		return
	print("Changed field samples: ",diff)
	quit(0 if diff>2000 else 1)
