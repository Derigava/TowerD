extends "res://tests/campaign_run_test.gd"

## Run via tools/late_capture.sh. Only the selected four seconds per wave
## reach the video. All combat and spending still run from wave one at 60 Hz.
const ForkPlan := preload("res://tests/all_maps_campaign_test.gd")
const START_SECONDS := {
	"origin": {30: 10, 40: 12, 50: 12},
	"fork": {30: 9, 40: 9, 50: 9},
}
const FPS := 30
const CLIP_FRAMES := 4 * FPS
const SIZE := Vector2i(1152, 648)

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Recording needs a display. Run tools/late_capture.sh.")
		quit(1)
		return
	root.gui_disable_input = true
	root.unresizable = true
	var fork = ForkPlan.new()
	for id in START_SECONDS:
		var game = load("res://scenes/game.tscn").instantiate()
		game.save_path = ""
		root.add_child(game)
		# No audio track. Avoid starting live voices on the dummy mixer.
		root.get_node("AudioEngine").set_bus_mute("Master", true)
		game.set_physics_process(false)
		game.set_process(false)
		game.hud.set_process(false)
		game.hud.set_process_input(false)
		game.hud.set_process_unhandled_input(false)
		var ok := await _play(game, id, fork)
		game.queue_free()
		await process_frame
		if not ok:
			push_error("Incomplete campaign or recording on " + id)
			fork.free()
			quit(1)
			return
	fork.free()
	quit(0)

func _play(game, id: String, fork) -> bool:
	var s = game.sim
	if not s.new_game(id, Sim.MODE_CAMPAIGN):
		return false
	game.hud._reset_view()
	game.hud.refresh()
	await process_frame
	var idx := 0
	var links := []
	var road := []
	if id == "fork":
		for arm in Sim.Maps.routes(id):
			road.append_array(arm)
		# The same weighting of the shared tail as all_maps_campaign_test.
		for i in 5:
			road.append_array(Sim.Maps.resolve(id).merge)
	var spent := 0
	for wave in range(1, Sim.CAMPAIGN_WAVES + 1):
		var before: int = s.material
		if id == "origin":
			var errors := []
			idx = _purchase_phase(s, MIXED_PLAN, idx, true, errors)[0]
			for link in MIXED_LINKS:
				var src := Vector2i(link[0], link[1])
				var dst := Vector2i(link[2], link[3])
				if not links.has(src) and s.towers.has(src) and s.towers.has(dst):
					if not s.attach(src, dst):
						errors.append(s.last_error)
					links.append(src)
			if not errors.is_empty():
				printerr(errors)
				return false
		else:
			fork.buy(s, road)
		spent += before - s.material
		if s.material < 0 or s.next_wave() != wave or not s.start_wave():
			return false
		if not await _play_wave(s, game.hud, wave):
			printerr("Failed on ", id, " wave ", wave, " ", s.last_error)
			return false
		# Give the window time to process events while skipping quiet waves.
		await process_frame
	if id == "origin" and (idx != MIXED_PLAN.size() or links.size() != MIXED_LINKS.size()):
		return false
	print("%s %s HP=%d towers=%d spent=%d balance=%d" % [
		id, s.phase, s.integrity, s.towers.size(), spent, s.material])
	return s.phase == "win"

func _play_wave(s, hud, wave: int) -> bool:
	var start: int = START_SECONDS[s.map_id].get(wave, -1) * FPS
	var clip: FileAccess
	var enemies: Array[int] = []
	var stages := {}
	var update_us: Array[int] = []
	var draw_us: Array[int] = []
	if start >= 0:
		clip = FileAccess.open("user://%s-%d.rgb" % [s.map_id, wave], FileAccess.WRITE)
		if clip == null:
			return false
	for frame in MAX_TICKS_PER_WAVE / 2:
		var recording := start >= 0 and frame >= start and frame < start + CLIP_FRAMES
		var begin := Time.get_ticks_usec() if recording else 0
		for step in 2:
			s.step(DT)
			if not s.waves_in_flight() or s.phase == "loss":
				break
			if s.map_id == "fork" and not s.roots_spent and not s.enemies.is_empty() and s.enemies[0].progress >= s.path.size() * 0.64:
				s.cast_roots()
		if not s.waves_in_flight() or s.phase == "loss":
			break
		if start < 0 or frame >= start + CLIP_FRAMES:
			continue
		# Warm the normal HUD from launch, including notices, impacts and deaths.
		hud._process(2.0 * DT)
		hud.refresh()
		if not recording:
			continue
		var updated := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		var drawn := Time.get_ticks_usec()
		# Stop timing before GPU readback, file I/O and offline video encoding.
		var image := root.get_texture().get_image()
		if image.get_size() != SIZE or s.speed != 1 or s.paused or s.enemies.is_empty() or hud._warden.is_empty():
			return false
		image.convert(Image.FORMAT_RGB8)
		if not clip.store_buffer(image.get_data()):
			return false
		enemies.append(s.enemies.size())
		stages[hud._warden.stage] = true
		update_us.append(updated - begin)
		draw_us.append(drawn - updated)
	if clip:
		clip.close()
		if enemies.size() != CLIP_FRAMES:
			return false
		print("%s wave=%d seconds=%d..%d towers=%d enemies(min/mean/max)=%d/%.1f/%d warden=%s stages=%s update(ms p50/p95)=%s draw(ms p50/p95)=%s" % [
			s.map_id, wave, start / FPS, (start + CLIP_FRAMES) / FPS, s.towers.size(),
			enemies.min(), float(enemies.reduce(func(a, b): return a + b)) / enemies.size(), enemies.max(),
			Sim.Wardens.NAMES[wave], str(stages.keys()), _timing(update_us), _timing(draw_us)])
	return not s.waves_in_flight() and s.enemies.is_empty() and s.phase != "loss"

func _timing(samples: Array[int]) -> String:
	samples.sort()
	return "%.2f/%.2f" % [samples[samples.size() / 2] / 1000.0, samples[ceili(samples.size() * 0.95) - 1] / 1000.0]
