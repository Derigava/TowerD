extends SceneTree
## Diagnostic replay, not a campaign or acceptance benchmark. Fixed work per
## frame isolates the cost of a single 60 Hz tick from the rendering overhead.
const Store := preload("res://scripts/ui/settings_store.gd")
const STEP := 1.0 / 60.0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name() == "headless" or OS.get_environment("YGG_TEST_PROFILE") != "isolated":
		quit(2)
		return
	var reference := []
	for tier in [2,1,0]:
		Store.new().apply("graphics","effects_level",tier)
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
		seed(80371)
		s.new_game("serpentine","campaign")
		s.material = 100000
		var ids := ["fire","cold","curse","poison","haste","portal","roots","tentacles"]
		for y in 7:
			for x in 15:
				var cell := Vector2i(x,y)
				if s.towers.size() < 16 and x < 7 and s.buildable(cell):
					if s.build(cell,ids[s.towers.size()%ids.size()]):
						for level in 10:
							s.upgrade_stat(cell,"range")
		s.start_specific(49)
		s.paused = false
		for i in 40:
			s._spawn_enemy({"plan":["normal"],"wave":49},0,s.wave_cfg(49))
			var e: Dictionary = s.enemies.back()
			e.progress = 1. + i * .21
			e.merge({"burn":3., "poison":2., "curse":3., "slow":2.},true)
		var frame_times := PackedInt64Array()
		var ticks := PackedInt64Array()
		var count := 0
		var trace := []
		for i in 210:
			var start := Time.get_ticks_usec()
			s.step(STEP)
			var simulation := Time.get_ticks_usec() - start
			h.refresh()
			h._process(STEP)
			await RenderingServer.frame_post_draw
			if i >= 30:
				frame_times.append(Time.get_ticks_usec() - start)
				ticks.append(simulation)
			count = maxi(count,s.enemies.size())
			if i % 30 == 29:
				trace.append([s.enemies.size(),s.integrity,s.material,s.phase])
		frame_times.sort()
		ticks.sort()
		print("tier=%d towers=%d peak=%d median_us=%d p95_us=%d sim_median_us=%d trace=%s" %
			[tier,s.towers.size(),count,frame_times[90],frame_times[170],ticks[90],trace])
		if tier == 2:
			reference = trace
		elif trace != reference:
			push_error("Simulation outcome diverged")
			quit(1)
			return
		game.queue_free()
		await create_timer(.2).timeout
	quit()
