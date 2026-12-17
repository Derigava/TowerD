extends SceneTree
const Store = preload("res://scripts/discoveries.gd")
func _initialize():
	call_deferred("run")

func snap(name):
	if DisplayServer.get_name()=="headless": return
	for i in 5: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/td-"+name+".png")

func run():
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path=""
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	var h=game.hud
	var s=game.sim
	h.set_process(false)
	var path = "user://events-%s.cfg"%Time.get_ticks_usec()
	h.journal=Store.new(path)
	s.new_game("serpentine","campaign")
	h.bind(s)
	assert(h._board_viewport().position.y==h.TOPBAR_H)
	s.material=2000
	for y in s.HEIGHT:
		for x in s.WIDTH:
			if s.towers.size()<12: s.build(Vector2i(x,y),"rocket")
	s.start_wave()
	h._toggle_speed()
	assert(s.speed==2 and not s.paused)
	h._toggle_speed()
	assert(not s.paused and s.speed==1)
	h._toggle_speed()
	h._toggle_pause()
	assert(s.paused and h._btn_speed.text=="×0")
	h._toggle_speed()
	assert(not s.paused and s.speed==2)
	for i in 250: s.step(1.0/60)
	h.refresh()
	assert(s.paused and h._intro.visible and h._intro.id=="chains")
	assert(h._active_modal()==h.MODAL_NONE)
	h._process(1)
	await snap("intro")
	h._process(5)
	assert(not s.paused and s.speed==2 and not h._intro.visible)
	await snap("strip")
	h._process(1.1)
	assert(h._event_caption_left==0)
	assert(h.WeatherArt.inspect_epoch(h,h.WeatherArt.slot(h,0).get_center()) and h._event_caption_left==7)
	await snap("hint")
	h._process(6)
	h._process(1.1)
	assert(h._event_caption_left==0)
	h.journal=Store.new(path)
	h.bind(s)
	h.world_event("chains")
	assert(not s.paused and not h._intro.visible)
	h._process(8)
	assert(h._event_caption_left==0 and "chains" in h.WeatherArt.slots(h))
	h.world_event("chains")
	assert(h._event_caption_left==7 and not h._intro.visible)
	s.enemies.clear()
	s.active_waves[0].spawned=1
	h.refresh()
	assert(not h._btn_wave.disabled and s.early_start_bonus()>0)
	h.world_event("fire")
	assert(s.paused)
	h._process(6)
	assert(not s.paused and s.speed==2)
	h.world_event("rift")
	h._process(1)
	await snap("colossus-intro")
	h._process(5)
	for key in ["glossary","events","vows","branches"]:
		h._menu_overlay.open(key)
		await snap(key)
		h._menu_overlay.back()
		assert(h._menu_overlay._screen==("menu" if key=="glossary" else "glossary"))
	DirAccess.remove_absolute(path)
	game.queue_free()
	await process_frame
	await process_frame
	print("PASS: one row, speeds, first discovery, restore, chapters")
	quit()
