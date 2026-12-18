extends SceneTree

func _initialize() -> void:
	create_timer(15.0).timeout.connect(func() -> void: quit(1))
	call_deferred("_test")

func _test() -> void:
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	var h = game.hud
	var recorder = h._perf_log
	if FileAccess.file_exists(recorder.PATH):
		printerr("Run in a clean test profile")
		quit(1)
		return
	h._menu_overlay.close()
	game.sim.start_wave()
	assert(recorder.start(h))
	var t := Time.get_ticks_usec()
	recorder.frame(h,t)
	game._battle_step(1.0/60)
	recorder.frame(h,t+1000000)
	recorder.marker(h,"suspend")
	recorder.marker(h,"resume")
	recorder.frame(h,t+100000000)
	recorder.frame(h,t+100001000)
	recorder.stop(h)
	var data := FileAccess.get_file_as_string(recorder.PATH)
	var lines := data.split("\n",false)
	assert(lines.size()==6)
	var slow = JSON.parse_string(lines[1])
	assert(slow.fps==1 and slow.worst.steps==1 and slow.over_100ms==1)
	assert(slow.worst.stages_us.has("towers") and slow.has("roster"))
	assert(JSON.parse_string(lines[4]).max_us==1000)
	assert(not recorder.recording)
	var clip: String = recorder.excerpt(lines[0]+"\n"+(lines[4]+"\n").repeat(80)+lines[1]+"\n"+(lines[4]+"\n").repeat(80))
	assert(clip.contains(lines[1]) and clip.contains("excerpt"))
	DirAccess.remove_absolute(recorder.PATH)
	print("PASS performance log")
	quit()
