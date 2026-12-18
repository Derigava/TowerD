extends SceneTree
## Use --audio-driver Dummy with a display and a separate XDG_DATA_HOME.
## Synthetic volleys exercise real voices, score, epoch transitions and ducking.
const Sim := preload("res://scripts/sim.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name() == "headless" or OS.get_environment("YGG_TEST_PROFILE") != "isolated":
		quit(2)
		return
	var audio = root.get_node("AudioEngine")
	audio.start_score()
	var record := AudioEffectRecord.new()
	record.format = AudioStreamWAV.FORMAT_16_BITS
	var index := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, record)
	var failed := false
	for speed in [1, 2]:
		var sim := Sim.new()
		sim.new_game("fork", "campaign")
		sim.start_wave()
		sim.speed = speed
		record.set_recording_active(true)
		for i in 80:
			if i % 40 == 0:
				sim.memory.known.append("fire" if i == 0 else "frost")
			sim.shots = []
			if i % (8 / speed) == 0:
				sim.shots = [{"kind":"turret"}, {"kind":"electric"}, {"kind":"fire"}]
			if i % (32 / speed) == 0:
				sim.shots.append({"kind":"combo", "code":"FIY"})
			audio.observe_battle(sim, .05)
			audio.mix_battle(sim, false, .05)
			await create_timer(.05).timeout
		record.set_recording_active(false)
		var clip := record.get_recording()
		var path := "user://mix%d.wav" % speed
		if clip == null or clip.get_length() < 3.5 or clip.save_to_wav(path) != OK:
			failed = true
			push_error(path)
	AudioServer.remove_bus_effect(0, index)
	audio.stop_score()
	await create_timer(.2).timeout
	quit(int(failed))
