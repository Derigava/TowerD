extends SceneTree
## Run with --headless for deterministic routing or --audio-driver Dummy
## without --headless to exercise playback, pausing and the audio mixer too.
const Mix := preload("res://scripts/audio/battle_mix.gd")
const Sim := preload("res://scripts/sim.gd")
const EngineScript := preload("res://scripts/audio/audio_engine.gd")
var checks := 0
var errors := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(label)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var audio := EngineScript.new()
	root.add_child(audio)
	var mix := Mix.new()
	var sim := Sim.new()
	sim.new_game("fork","campaign")
	var bed := EngineScript.EpochBed.new()
	root.add_child(bed)
	bed.setup(audio.BUS_AMBIENCE)
	for key in preload("res://scripts/weather/catalog.gd").EVENTS:
		bed.mix(key, .5, .4)
		check(bed._current >= 0 and bed._players[bed._current].playing, "epoch " + key)
		check(bed.TRACKS[key].loop and bed.TRACKS[key].get_length() > 20, "loop " + key)
		check(bed._players[bed._current].bus == audio.BUS_AMBIENCE, "routing " + key)
	check(bed._gains.x > 0 and bed._gains.y > 0, "epoch overlap")
	bed.mix("", .5, 10)
	check(not bed._players[0].playing and not bed._players[1].playing, "menu fades both epochs")
	bed.queue_free()
	await create_timer(.2).timeout
	var score = EngineScript.ScoreState
	check(score.select(sim,true,false) == "menu","menu")
	check(score.select(sim,false,false) == "prepare","preparation")
	sim.start_wave()
	check(score.select(sim,false,false) == "battle","battle")
	check(score.select(sim,false,true) == "boss","boss")
	sim.wave = 51
	check(score.select(sim,false,true) == "finale","final wave")
	sim.integrity = 3
	check(score.select(sim,false,true) == "critical","danger overrides drums")
	var cues := Mix.SPECIALS.duplicate()
	for id in Mix.REPEAT:
		cues.append("strike_"+id)
	for id in Mix.Combos.TYPES.values():
		cues.append("skill_"+id)
		check(mix.collect([{"kind":"talent", "source":id}], [], 1.0) == ["skill_"+id], "solo "+id)
	for code in Mix.Combos.TABLE:
		cues.append(mix.choir[code])
		var event := {"kind":"combo", "code":code}
		var solo := {"kind":"talent", "source":Mix.Combos.TYPES[code[0]]}
		check(mix.collect([solo,event], [], 1.0) == [mix.choir[code]], "ensemble replaces solo "+code)
		check(mix.collect([event], [], 1.0).is_empty(), "retained ensemble "+code)
	var paths := {}
	for key in cues:
		var stream = audio._sounds.get(key)
		check(stream is AudioStreamWAV and stream.get_length() > 0.2 and not stream.stereo, "mono cue "+key)
		if stream != null:
			paths[stream.get_instance_id()] = true
	check(paths.size() == cues.size() and mix.choir.Cp == "choir_c_p", "different voices and case-safe file names")
	test_shots()
	test_foes()
	test_player(audio)
	if DisplayServer.get_name() != "headless":
		await test_mixer(audio)
	print("Battle audio: %d checks, %d errors" % [checks,errors])
	quit(int(errors != 0))

func test_shots() -> void:
	var m := Mix.new()
	var retained := {"kind":"focus"}
	var a := {"kind":"turret"}
	check(m.collect([retained], [], 0.1) == ["skill_laser"], "chain onset")
	check(m.collect([retained,a], [], 0.3) == ["strike_turret"], "another participant")
	check(m.collect([retained], [], 0.9).is_empty(), "long-lived chain does not retrigger")
	check(m.collect([retained,a.duplicate()], [], 0.9) == ["strike_turret"], "identical new burst")
	var beams := 0
	for frame in 300:
		beams += m.collect([{"kind":"laser"}], [], 1.0/60).size()
	check(beams in [8,9], "five seconds of continuous beam")
	var hits := 0
	for frame in 60:
		var flood := []
		for i in 120:
			flood.append({"kind":"turret" if i%2 else "electric"})
		hits += m.collect(flood, [], 1.0/60).size()
	check(hits > 4 and hits <= 10, "bounded playback under simultaneous fire")

func test_foes() -> void:
	var m := Mix.new()
	var a := {"id":1, "hp":5}
	var b := {"id":2, "hp":3}
	m.collect([], [a,b], 0.01)
	a.hp = 0
	b.hp = -1
	check(m.collect([], [], 0.01) == ["beast"], "one cue for multiple deaths")
	check(m.collect([], [], 0.7).is_empty(), "one-shot death")
	a.hp = 5
	m.collect([], [a], 0.01)
	check(m.collect([], [], 0.1).is_empty(), "escape does not sound like a kill")
	a.merge({"act":"heal", "act_left":0.42})
	check(m.collect([], [a], 0.1) == ["mend"], "enemy action onset")
	check(m.collect([], [a], 1.0).is_empty(), "action is not a loop")
	var w := {"id":3, "hp":100, "warden":"test", "stage":1, "cast_index":0}
	check(m.collect([], [w], 0.1) == ["warden"], "warden enters")
	w.cast_index = 1
	w.stage = 2
	check(m.collect([], [w], 0.1) == ["warden"] and m.stage == 2, "warden stage")
	w.interrupted = true
	check(m.collect([], [w], 0.1) == ["silence"], "interrupted follow-up")
	check(m.collect([], [w], 0.1).is_empty(), "no duplicate interrupt")

func test_player(audio) -> void:
	var sim := Sim.new()
	sim.new_game("origin", "campaign")
	sim.phase = "active"
	sim.shots = [{"kind":"combo","code":"TCx"}]
	sim.paused = true
	audio.observe_battle(sim, 0.01)
	check(audio._cooldowns.choir_tc_x < 0, "no attacks on pause")
	sim.paused = false
	audio.set_bus_mute("SFX",true)
	audio.observe_battle(sim, 0.01)
	audio.set_bus_mute("SFX",false)
	audio.observe_battle(sim, 1.0)
	check(audio._cooldowns.choir_tc_x < 0, "no backlog on unmute")
	sim.shots = [{"kind":"combo","code":"TCx"}]
	sim.speed = 2
	audio.observe_battle(sim, 0.01)
	check(audio._cooldowns.choir_tc_x >= 0 and is_equal_approx(audio._pool.front().pitch_scale, 1.35), "double speed cap")
	check(sim.shots == [{"kind":"combo","code":"TCx"}], "no simulation mutation")
	sim.paused = true
	audio.observe_battle(sim, 0.1)
	if DisplayServer.get_name() != "headless":
		check(audio._pool.front().stream_paused, "pause active voices")
	sim.new_game("origin", "campaign")
	audio.observe_battle(sim, 0.01)
	check(audio._duck == 0 and not audio._pool.front().stream_paused and audio.get_playing_count() == 0, "reset drops old tails")

func test_mixer(audio) -> void:
	audio.play("strike_turret")
	var strike = audio._pool.front()
	audio.play("danger")
	audio._mix_field(0.1)
	check(strike.playing and strike.volume_db < -6.0, "breach ducks active attacks")
	audio._duck = 0.0
	audio._mix_field(0.4)
	check(is_equal_approx(strike.volume_db,-2.0), "field level recovers")
	await create_timer(1.4).timeout
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 1.5
	var bus := AudioServer.get_bus_index("SFX")
	AudioServer.add_bus_effect(bus,capture)
	audio.play("choir_fiy")
	await create_timer(0.68).timeout
	var peak := 0.0
	for frame in capture.get_buffer(capture.get_frames_available()):
		peak = maxf(peak,absf(frame.x))
	check(peak > 0.06 and peak < 1.0, "actual mixer PCM, peak %f" % peak)
	print("SFX bus peak ",peak)
	audio.set_bus_volume_linear("SFX",0.0)
	check(audio.get_playing_count() == 0, "zero volume stops remaining effects")
	AudioServer.remove_bus_effect(bus,0)
	await create_timer(0.15).timeout # let the mixer release pending playback data
