extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func shot(label: String) -> void:
	for i in 5:
		await process_frame
	if DisplayServer.get_name() != "headless":
		var img := root.get_texture().get_image()
		img.save_png("user://" + label + ".png")

func run() -> void:
	if OS.get_environment("YGG_TEST_PROFILE") != "isolated" or FileAccess.file_exists("user://checkpoint-v1.json"):
		printerr("Use an empty, isolated data directory")
		quit(1)
		return
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	await shot("title")
	var g = current_scene
	var h = g.hud
	var m = h._menu_overlay
	assert(m.visible and not m.can_continue and not FileAccess.file_exists(g.save_path))
	m.open("maps")
	m.select_map("fork")
	await shot("fork")
	m._start()
	assert(not m.visible and g.sim.mode == "campaign")
	await shot("intro")
	h._onboarding.finish()
	g.sim.build(Vector2i(5,2), "turret")
	assert(g.flush_checkpoint())
	var map_id = g.sim.map_id
	reload_current_scene()
	await scene_changed
	g = current_scene
	h = g.hud
	assert(h._menu_overlay.can_continue and g.sim.map_id == map_id and g.sim.towers.size() == 1)
	h._menu_continue()
	h._menu_new_game("origin", "campaign")
	g.sim.material = 1000
	for x in [2, 4, 6, 8, 10, 12]:
		g.sim.build(Vector2i(x,2),"turret" if x%4 else "laser")
		g.sim.build(Vector2i(x,4),"tentacles")
	g.sim.start_specific(30)
	for i in 230:
		g.sim.step(1.0/60)
	await shot("warden")
	g.sim.cast_roots()
	await shot("shackles")
	print("PASS: fresh boot, map selection, save, reload and battle")
	quit()
