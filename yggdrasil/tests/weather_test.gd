extends SceneTree
const Sim := preload("res://scripts/sim.gd")
const Memory := preload("res://scripts/m2/chaos_memory.gd")
const Observations := preload("res://scripts/weather/observations.gd")
const Art := preload("res://scripts/ui/weather_art.gd")
var errors := 0
var checks := 0

func check(ok: bool,msg: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(msg)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	observations()
	field_cycle()
	planning()
	behaviour()
	await screen()
	print("Weather: %d checks, %d failures" % [checks,errors])
	quit(int(errors>0))

func observations() -> void:
	var s := Sim.new()
	for i in 6:
		s.memory.record({"burn":1.0})
	check(s.memory.stats.fire==0,"burn alone is not a kill")
	for i in 6:
		s._spawn_enemy({"wave":4,"plan":["normal"]},0,s.wave_cfg(4))
		s.enemies.back().burn = 0.01
		s.enemies.back().hp = 0.01
	s._fx._tick_status(s,0.02)
	s._update_enemies(0.02)
	check(s.memory.stats.fire==6,"final tick from fire")
	s.wave = 5
	s.memory.resolve(s)
	check(s.memory.pending=="fire" and "6 из 12" in s.memory.detail(),"inclusive threshold")
	s.reset()
	var counts := Observations.counters()
	for id in counts: counts[id] = 6
	for id in ["charge","curse","venom","fire","frost","chorus","loop","mines","overlap"]:
		check(Observations.collect(s,counts).has(id),"combat trigger "+id)
	s.material = 50000
	for x in [2,5,8,11]:
		check(s.build(Vector2i(x,2),"roots"),"plant")
	var causes := Observations.collect(s,Observations.counters())
	check(causes.has("roots"),"road union")
	var c := Vector2i(5,2)
	for x in [4,5,6]:
		var mod := Vector2i(x,1)
		check(s.build(mod,"expander") and s.attach(mod,c),"link %d" % x)
	for i in 10: check(s.upgrade_stat(c,"range"),"invest")
	causes = Observations.collect(s,Observations.counters())
	for id in ["focus","links","reach"]: check(causes.has(id),"board trigger "+id)
	s.reset()
	s.material = 1000
	s.build(c,"collector")
	for i in 8: s.upgrade_stat(c,"damage")
	check(Observations.collect(s,s.memory.stats).has("gold"),"economy")

func field_cycle() -> void:
	var s := Sim.new()
	var road := [Vector2i(0,3),Vector2i(1,3),Vector2i(2,3),Vector2i(3,3)]
	check(s.new_game_path(road) and s.route_cells().size()==4,"custom road retained")
	check(s.build(Vector2i(1,2),"roots"),"short road build")
	check(Observations.collect(s,s.memory.stats).has("roots"),"coverage uses active road")
	s.reset()
	check(s.path.size()==15,"custom path does not survive reset")
	s.wave = 4
	s.material = 9999
	for i in 4: check(s.build(Vector2i(3+i,2),"laser"),"laser line")
	check(s.start_wave(),"field start")
	var entry: Dictionary = s.active_waves[0]
	entry.spawned = entry.total
	s._check_wave_end()
	check(s.memory.pending=="beam","completion schedules next wave")
	var plan := s._build_spawn_plan(s.wave_config(5))
	check(s.start_wave() and s.active_waves[0].plan==plan,"base plan unchanged")
	check(s.memory.active=="beam" and not s.memory.notice.is_empty(),"launch notice")
	s.step(0.01)
	check(s.start_wave(),"overlap")
	check(s.memory.active=="beam" and s.memory.notice.is_empty(),"no duplicate notice")
	s.enemies.clear()
	s.active_waves[0].spawned = s.active_waves[0].total
	s._check_wave_end()
	check(s.memory.active.is_empty() and s.active_waves.size()==1,"weather ends with owning wave")

func planning() -> void:
	var s := Sim.new()
	for id in Memory.EVENTS:
		var mem := Memory.new()
		var entry := {"wave":6,"plan":["normal","normal","normal","normal","healer","merge"]}
		var before: Array = entry.plan.duplicate()
		mem.pending = id
		var forecast := mem.forecast(6,entry.plan)
		check(mem.known.is_empty() and mem.pending==id,"forecast is pure "+id)
		mem.prepare(entry)
		check(entry.mutations==forecast.mutations,"forecast matches spawn "+id)
		check(entry.plan==before and entry.mutations.keys()==[1,3],"fixed slots "+id)
		check(mem.known==[id] and mem.active==id and mem.next_allowed==9,"learn "+id)
		check(Art.MOTIF.has(id) and not mem.notice.is_empty(),"visual cue "+id)
		mem.finished([entry])
		check(mem.active==id,"overlap "+id)
		mem.finished([])
		check(mem.active.is_empty(),"clear "+id)
		mem.known.append("beam" if id!="beam" else "fire")
		check(mem.hunt(10).profile==Memory.EVENTS[id].profile,"inherit "+id)
	s.wave = 5
	s.memory.stats.chorus = 4
	s.memory.stats.loop = 4
	s.memory.resolve(s)
	var saved := JSON.stringify(s.checkpoint())
	var restored := Sim.new()
	check(restored.restore(JSON.parse_string(saved)) and restored.memory.detail()==s.memory.detail(),"save exact forecast")
	check(s.memory.pending=="loop","catalog tie order")
	var empty := {"wave":5,"plan":["normal","healer"]}
	s.memory.prepare(empty)
	check(not empty.has("mutations") and s.memory.pending=="loop","no slot defers")
	s.memory.prepare({"wave":5,"plan":["normal","normal"]})
	s.wave = 7
	s.memory.stats.loop = 4
	s.memory.resolve(s)
	check(s.memory.pending=="","rest")
	s.wave = 8
	s.memory.stats.loop = 4
	s.memory.stats.chorus = 3
	s.memory.resolve(s)
	check(s.memory.pending=="chorus","new before repeat")
	s.new_game("origin","campaign")
	check(s.memory.known.is_empty() and not s.checkpoint().has("chaos_memory"),"no cross-run bonuses")
	s.memory.pending = "roots"
	s.start_wave()
	check(not s.active_waves.front().has("mutations"),"campaign stays authored")

func behaviour() -> void:
	for id in Memory.EVENTS:
		var s := Sim.new()
		var entry := {"wave":6,"plan":["normal","normal"],"mutations":{1:id}}
		for i in 2: s._spawn_enemy(entry,i,s.wave_cfg(6))
		var e: Dictionary = s.enemies[1]
		var peer: Dictionary = s.enemies[0]
		e.progress = 3.0
		peer.progress = 2.0
		check(e.hp==peer.hp and e.reward==peer.reward and e.speed_base==peer.speed_base,"base preserved "+id)
		e.burn = 1.0
		e.poison = 1.0
		e.debt = 12
		e.charge = 1
		e.slow = 0.5
		e.in_briar = true
		e.hp *= 0.45
		peer.burn = 1.0
		Memory.react(e,0.02,s.enemies)
		match id:
			"fire":
				check(e.burn==0 and e.rush>0,"extinguish")
				e.burn = 1.0
				Memory.react(e,0.1,s.enemies)
				check(e.burn==1,"one use")
			"roots": check(peer.progress==3.0,"pull")
			"charge": check(peer.rush>0,"electric relay")
			"curse": check(e.debt==0,"shed debt")
			"focus": check(e.progress==2.0 and peer.progress==3.0,"exchange")
			"links": check(peer.burn==0,"cleanse")
			"loop": check(e.portal_used and e.td_count>0,"bypass")
			"frost":
				e.slow = 0
				Memory.react(e,0.02,s.enemies)
				check(e.rush>0,"release")
			"venom","reach": check(e.fn2=="split","split")
			"beam": check(e.fn2=="conductor","share")
			"gold": check(e.fn2=="parasite","tax")
			"mines":
				var hp: float = e.hp
				for i in 2:
					s._fx.mines.append({"pos":s._e_pos(e),"cell":Vector2i.ZERO,"ttl":3.0,"damage":1.0})
					s._fx._tick_mines(s,0.01)
					check(e.hp==hp-i,"only first mine")
			"chorus":
				s.Chaos.tick(s.enemies,4.0,s.enemy_position,s._fresh_id)
				check(s.enemies.size()==2,"no timer hatch")
				s.memory.combo(s.enemies)
				s.Chaos.tick(s.enemies,0.01,s.enemy_position,s._fresh_id)
				s.memory.combo(s.enemies)
				s.Chaos.tick(s.enemies,4.0,s.enemy_position,s._fresh_id)
				check(s.enemies.size()==3,"one hatch")
			"overlap":
				s.memory.launched(s.enemies,2)
				check(e.rush>0,"new wave response")

func screen() -> void:
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	var s: Sim = game.sim
	s.new_game("origin","endless")
	s.wave = 5
	s.memory.pending = "fire"
	s.memory.cause = "Огонь добил 6 из 8"
	var hud = game.hud
	hud.bind(s)
	hud.refresh()
	check("Рождённые" in hud._forecast(false) and "позиции" in hud._forecast_detail,"telegraph")
	var audio = root.get_node("AudioEngine")
	check(audio.has_sound("weather"),"audio import")
	s.start_wave()
	if DisplayServer.get_name()!="headless":
		check(audio.get_playing_count("weather")==1,"one sound")
	else:
		check(audio._cooldowns.weather>=0,"requested weather cue")
	check("6 из 8" in hud._notice,"announcement")
	for i in 150: s.step(1.0/60)
	var mutants: Array = s.enemies.filter(func(e):return e.has("adaptation"))
	check(not mutants.is_empty() and "Углеглот" in hud._enemy_text(mutants.front()),"inspection")
	hud.refresh()
	for i in 6: await process_frame
	if DisplayServer.get_name()!="headless":
		root.get_texture().get_image().save_png("user://weather.png")
	if DisplayServer.get_name()!="headless": await create_timer(1.6).timeout
	game.queue_free()
	await process_frame
