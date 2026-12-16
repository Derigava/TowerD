extends SceneTree
func _initialize():
	call_deferred("run")

func run():
	root.gui_disable_input=true
	var game=load("res://scenes/game.tscn").instantiate()
	game.save_path=""
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	var s=game.sim
	var h=game.hud
	h.set_process(false)
	h.set_process_input(false)
	h.set_process_unhandled_input(false)
	s.new_game("origin","campaign")
	s.material=3000
	s.wave=43
	for i in 14:
		s.build(Vector2i(i+1,2),"rocket")
	for x in 4: s.build(Vector2i(x+4,4),"transmute")
	s.memory.reactions.state.tithe=true
	s.start_wave()
	for i in 380: s.step(1.0/60)
	h.bind(s)
	await snap(h,"chains")
	for i in 2:
		s.start_wave()
		s.step(0.02)
	for i in 150: s.step(1.0/60)
	for e in s.enemies:
		if e.has("shaman"): e.progress=7
		if e.has("thief"): e.loot=5
		if e.has("colossus"): e.progress=2
	for c in s.towers:
		if not s.towers[c].has("bound"):
			s.towers[c].discord=3.0
			break
	await snap(h,"ritual")
	h._reduced_effects=true
	await snap(h,"shaman-reduced")
	h._reduced_effects=false
	s.new_game("origin","campaign")
	s.wave=42
	for i in 3:
		s.start_wave()
		s.step(0.02)
	for i in 90: s.step(1.0/60)
	for e in s.enemies:
		if e.has("colossus"): e.progress=4.4
	h.bind(s)
	await snap(h,"colossus")
	h._reduced_effects=true
	await snap(h,"reduced")
	game.queue_free()
	await process_frame
	quit()

func snap(h,id):
	h._reset_view()
	h.refresh()
	for i in 12:
		h._process(1.0/60)
		h.queue_redraw()
		await RenderingServer.frame_post_draw
	var path=ProjectSettings.globalize_path("res://../docs/chaos-v4/reactive/"+id+".png")
	print(path,root.get_texture().get_image().save_png(path))
