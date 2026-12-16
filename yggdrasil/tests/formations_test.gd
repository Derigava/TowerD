extends SceneTree
const Sim = preload("res://scripts/sim.gd")

func _initialize():
	var s = Sim.new()
	var other = Sim.new()
	var initial_seed = s.wave_seed
	s.new_game("origin","endless")
	assert(s.wave_seed!=initial_seed)
	s.wave_seed = 41
	other.wave_seed = 42
	var seen = {}
	var different = 0
	for n in range(1,401):
		var cfg = s.wave_config(n)
		if n<=10 or n%5==0:
			assert(cfg==other.wave_config(n) and not cfg.has("plan"))
			continue
		assert(cfg==s.wave_config(n))
		if cfg.specials!=other.wave_config(n).specials: different+=1
		assert(cfg.plan.size()==cfg.count and cfg.plan.count("healer")==cfg.healers)
		assert(cfg.plan[0]=="normal" and cfg.plan[1]=="normal")
		for k in cfg.specials: assert(cfg.plan.count(k)==cfg.specials[k])
		assert(cfg.phases[0].first==0 and cfg.phases.back().first<cfg.count)
		seen[cfg.formation]=true
	assert(seen.size()==8 and different>100)
	assert(s.wave_config(999999).plan.size()==40)
	assert(s.start_specific(51))
	var w = s.active_waves[0]
	assert(w.plan==s.wave_config(51).plan)
	var saved = JSON.parse_string(JSON.stringify(s.checkpoint()))
	assert(other.restore(saved))
	assert(other.wave_config(51)==s.wave_config(51))
	saved.erase("wave_seed")
	assert(other.restore(saved) and other.wave_seed==0)
	for seed_value in [41,42,43]:
		s.new_game("serpentine","campaign")
		s.wave_seed=seed_value
		for wave in range(5,51,5):
			assert(s.wave_config(wave)==Sim.WaveGen.wave_config(wave,Sim.Maps.resolve("serpentine"),"campaign"))
	var probe = Sim.new()
	probe.new_game("origin","campaign")
	probe.wave_seed=41
	var n=21
	while probe.wave_config(n).get("phases",[]).size()<2: n+=1
	assert(probe.start_specific(n))
	var entry = probe.active_waves[0]
	var last = entry.cfg.phases.back()
	entry.kills=floori((last.first-1)/2.0)
	probe.memory.reactions.on_phase(probe,entry,entry.cfg.phases.size()-1)
	assert(not entry.has("rush"))
	entry.kills=last.first
	probe.memory.reactions.state.lock=1.0
	probe.memory.reactions.on_phase(probe,entry,entry.cfg.phases.size()-1)
	assert(not entry.has("rush"))
	probe.memory.reactions.state.lock=0.0
	while entry.spawned<last.first:
		probe._update_spawns(maxf(0.0,entry.timer))
		probe.enemies.clear()
		entry.kills=ceili(entry.spawned/2.0)
	assert(not entry.has("rush"))
	probe._update_spawns(entry.timer)
	assert(entry.rush==1.2 and probe.memory.responses.rush==1)
	assert(is_equal_approx(probe.enemies.back().speed_base,entry.cfg.speed*last.speed*1.2))
	probe.step(1.0/60)
	assert(probe.start_wave())
	probe._update_spawns(100)
	for active in probe.active_waves: assert(active.total==active.spawned)
	assert(probe.memory.responses.rush==1)
	print("OK: 8 formations, ",different," differing rosters, fixed waves, saves, overlap and rush")
	quit()
