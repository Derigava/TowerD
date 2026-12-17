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
	var labels=m.find_children("*","Button",true,false).map(func(b):return b.text)
	for title in ["Сброс","В бесконечный","В кампанию","Шесть ветвей","Обучение","Продолжить игру"]:
		assert(title not in labels)
	m.open("maps")
	m.select_map("fork")
	await shot("fork")
	m._start()
	assert(not m.visible and g.sim.mode == "campaign")
	await shot("intro")
	assert(h._onboarding.visible)
	h._onboarding.finish()
	g.sim.build(Vector2i(5,2), "turret")
	assert(g.flush_checkpoint())
	var map_id = g.sim.map_id
	reload_current_scene()
	await scene_changed
	g = current_scene
	h = g.hud
	assert(h._menu_overlay.can_continue and g.sim.map_id == map_id and g.sim.towers.size() == 1)
	assert(h._menu_overlay.find_children("*","Button",true,false).any(func(b):return b.text=="Продолжить игру"))
	h._menu_continue()
	h._menu_new_game("origin", "campaign")
	assert(not h._onboarding.visible)
	h._open_menu()
	h._menu_overlay.open("settings")
	await shot("settings")
	h._menu_overlay.find_children("*","Button",true,false).filter(func(b):return b.text=="Повторить обучение")[0].pressed.emit()
	assert(h._onboarding.visible)
	h._onboarding.finish()
	assert(h._menu_overlay._screen=="settings")
	h._menu_continue()
	g.sim.material = 1000
	for x in [2, 4, 6, 8, 10, 12]:
		g.sim.build(Vector2i(x,2),"turret" if x%4 else "laser")
		g.sim.build(Vector2i(x,4),"tentacles")
	g.sim.start_specific(30)
	for i in 230:
		g.sim.step(1.0/60)
	await shot("warden")
	await shot("shackles")
	print("PASS: fresh boot, map selection, save, reload and battle")
	quit()
