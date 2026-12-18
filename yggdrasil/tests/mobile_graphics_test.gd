extends SceneTree
## Graphics-only reproduction fixture. The simulation is parked so each tier
## gets identical geometry. Do not compare its FPS to the full battle benchmark.
const Bestiary := preload("res://scripts/ui/bestiary.gd")
const Store := preload("res://scripts/ui/settings_store.gd")
var errors := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		errors += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if OS.get_environment("YGG_TEST_PROFILE") != "isolated":
		quit(2)
		return
	var body := Rect2(0,0,90,70)
	check(Bestiary.footprint("normal",body,"s") < Bestiary.footprint("normal",body,"e"), "front width")
	check(is_equal_approx(Bestiary.footprint("normal",body.grow_individual(0,0,90,70),"e"),
		2.*Bestiary.footprint("normal",body,"e")), "scale")
	var store := Store.new()
	store.apply("graphics","effects_level",1)
	check(Store.new().get_int("graphics","effects_level") == 1, "persisted profile")
	if DisplayServer.get_name() == "headless":
		quit(int(errors>0))
		return
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	var h = game.hud
	var s = game.sim
	h._menu_overlay.close()
	h._onboarding.finish()
	h.set_process(false)
	check(not h._enemy_materials.result, "balanced startup does not allocate full atlases")
	s.new_game("origin","campaign")
	s.material = 5000
	for x in [2,4,6,8,10,12]:
		s.build(Vector2i(x,2),"fire" if x%4 else "cold")
		s.build(Vector2i(x,4),"curse" if x%4 else "poison")
	s.start_specific(49)
	s.enemies.clear()
	for i in 40:
		s._spawn_enemy({"plan":["normal"],"wave":49},0,s.wave_cfg(49))
		var e: Dictionary = s.enemies.back()
		e.progress = .5 + i*.27
		if i < 6:
			e.merge({"holds":{"ice":1.},"frozen":1.},true)
		else:
			e.merge({"burn":1.5,"poison":1.3,"curse":1.,"charge":.8},true)
	for i in 16:
		s._fx.zones.append({"pos":Vector2(4.+.34*i,3.5),"radius":1.55,"ttl":2.,"lifetime":4.,"effect":"fire" if i%2 else "gas"})
	s.volley.running.append({"mode":"orbit","p":Vector2(7,1.4),"angle":-.24,"age":.8,
		"prism":true,"tail":[Vector2(6.5,1.5),Vector2(6.7,1.44),Vector2(7,1.4)]})
	h.refresh()
	for tier in [1,0,2,1,2]:
		h._settings_store.apply("graphics","effects_level",tier)
		h._process(0.)
		h.refresh()
		for i in 6:
			h.queue_redraw()
			await RenderingServer.frame_post_draw
		check((h._enemy_materials.result != null) == (tier == 2), "offscreen buffers")
		if root.size.x > root.content_scale_size.x and root.size.y > root.content_scale_size.y:
			check((root.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT) == (tier == 0), "resolution")
		check(h._light.active == (tier == 2), "light profile %d" % tier)
		check(h._enemy_materials.enabled == (tier == 2), "materials profile %d" % tier)
		check(h._health_bars.size() == 40, "HP counts")
		check(h._reduced_effects == (tier == 0), "reduced profile")
		var start := Time.get_ticks_usec()
		for i in 120:
			h._process(1./60.)
			await RenderingServer.frame_post_draw
		print("profile=", tier, " mean ms=", (Time.get_ticks_usec()-start)/120000.,
			" draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		root.get_texture().get_image().save_png("user://quality%d.png" % tier)
	s.enemies.clear()
	s._fx.zones.clear()
	s._spawn_enemy({"plan":["normal"],"wave":50},0,s.wave_cfg(50))
	var boss: Dictionary = s.enemies.back()
	preload("res://scripts/m2/wardens.gd").mark(boss,50)
	boss.merge({"progress":7.1, "holds":{"ice":1.},"frozen":1.},true)
	h._prev_enemy_pos.clear()
	h._dying.clear()
	h._zoom_at(h._board_viewport().get_center(),2.)
	for tier in [2,1]:
		h._settings_store.apply("graphics","effects_level",tier)
		h.refresh()
		for i in 10:
			h._process(.02)
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://boss%d.png" % tier)
	# North-facing boss, with the prism rocket in the same enlarged view.
	h._prev_enemy_pos[boss.id].dir = "n"
	s.volley.running.back().p = Vector2(6.25,3.62)
	s.volley.running.back().tail = [Vector2(5.8,3.73),Vector2(6.,3.68),Vector2(6.25,3.62)]
	for tier in [1,2]:
		h._settings_store.apply("graphics","effects_level",tier)
		for i in 6:
			h._process(.02)
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://north%d.png" % tier)
	game.queue_free()
	await create_timer(.25).timeout
	await process_frame
	quit(int(errors > 0))
