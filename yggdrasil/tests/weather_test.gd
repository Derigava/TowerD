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
	storm()
	counterplay()
	behaviour()
	boundaries()
	await screen()
	print("Weather: %d checks, %d failures" % [checks,errors])
	quit(int(errors>0))

func observations() -> void:
	var s := Sim.new()
	var counts := Observations.counters()
	for id in counts: counts[id] = 6
	for id in ["charge","venom","fire","frost","loop"]:
		check(Observations.collect(s,counts).has(id),"combat trigger "+id)
	s.material = 50000
	for x in [2,5,8,11]: check(s.build(Vector2i(x,2),"roots"),"plant")
	check(Observations.collect(s,counts).has("roots"),"road union")
	s.reset()
	s.material = 1000
	var c := Vector2i(5,2)
	s.build(c,"collector")
	for i in 8: s.upgrade_stat(c,"damage")
	check(Observations.collect(s,counts).has("gold"),"economy")
	s.reset()
	s.wave = 10
	for i in 6:
		s._spawn_enemy({"wave":4,"plan":["normal"]},0,s.wave_cfg(4))
		s.enemies.back().burn = 0.01
		s.enemies.back().hp = 0.01
	s._fx._tick_status(s,0.02)
	s._update_enemies(0.02)
	check(s.memory.sample(4).fire==6,"final fire tick")
	s.memory.resolve(s,4)
	check(s.memory.pending=="","one event insufficient")
	for w in range(5,12): s.memory.resolve(s,w)
	check(s.memory.leading().count==0,"evidence expires")

func field_cycle() -> void:
	var s := Sim.new()
	s.material = 9999
	for i in 4: check(s.build(Vector2i(3+i,2),"laser"),"laser line")
	for w in range(1,10):
		check(s.start_wave(),"field start")
		var entry: Dictionary = s.active_waves[0]
		entry.spawned = entry.total
		s._check_wave_end()
		if w<9: check(s.memory.pending=="","too early")
	check(s.memory.pending=="beam","completion schedules next wave")
	var plan := s._build_spawn_plan(s.wave_config(10))
	check(s.start_wave() and s.active_waves[0].plan==plan,"base plan unchanged")
	check(s.memory.active=="beam" and not s.memory.notice.is_empty(),"launch notice")
	s.step(0.01)
	check(s.start_wave(),"overlap")
	check(s.memory.active=="beam" and s.memory.notice.is_empty(),"no duplicate notice")
	for entry in s.active_waves: entry.spawned = entry.total
	s.enemies.clear()
	s._check_wave_end()
	for c in s.towers.keys(): check(s.sell(c),"sell catalyst")
	check(s.memory.active=="beam" and s.memory.next_allowed==22,"irreversible")
	var restored := Sim.new()
	check(restored.restore(JSON.parse_string(JSON.stringify(s.checkpoint()))),"restore")
	check(restored.memory.active=="beam" and restored.memory.world.road.sites.size()==3,"land survives")
	check(restored.memory.history.size()==7,"save history")
	for w in range(12,22):
		s.wave = w+1
		for i in 6: s.memory.record({"wave":w,"fire_kill":true})
		s.memory.resolve(s,w)
		if w<21: check(s.memory.pending=="","interval")
	check(s.memory.pending=="fire" and "Зеркальная" in s.memory.detail(),"inherited law")
	s.new_game("origin","campaign")
	check(not s.adaptive() and s.memory.known.is_empty(),"no campaign inheritance")

func planning() -> void:
	var s := Sim.new()
	var m = s.memory
	for id in Memory.EVENTS:
		m.pending = id
		var entry := {"plan":["merge","split"],"wave":10}
		var previous: Array = entry.plan.duplicate()
		check(m.forecast(10,entry.plan).weather==id and id not in m.known,"pure forecast "+id)
		m.prepare(s,entry)
		check(m.active==id and entry.plan==previous and Art.MOTIF.has(id),"no carrier required "+id)
	check(m.known.size()==8 and Memory.Catalog.PAIRS.size()==18,"catalog")
	check(s.start_wave(),"integrated run")
	for i in 900: s.step(1.0/60)
	check(s.phase!="loss","stacked epochs advance")
	s.reset()
	s.memory.restore(s,{"known":["fire"],"pending":"roots"})
	check(s.memory.known.is_empty() and s.memory.pending=="","legacy carriers not permanent")

func enemy(s,step: float) -> Dictionary:
	s._spawn_enemy({"wave":3,"plan":["normal"]},0,s.wave_cfg(3))
	var e: Dictionary = s.enemies.back()
	e.progress = step
	return e

func behaviour() -> void:
	var s := Sim.new()
	var w = s.memory.world
	var road = w.road
	road.bind(s)
	s.memory.known = ["fire"]
	var a := enemy(s,3)
	a.burn = 1
	for i in 3: w.death(s,a)
	check(s.enemies.size()==2 and s.enemies.back().born,"ash forms body")
	w.death(s,s.enemies.back())
	check(not road.under(a).has("ash"),"no recursion")
	w.death(s,a)
	a.frost = 1
	w.contact(s,a,road.under(a),s.memory.known)
	check(road.under(a).has("glass"),"cold produces glass")
	s.memory.known.append("beam")
	var b := enemy(s,7)
	var hp: float = b.hp
	var c := Vector2i(3,2)
	check(s.build(c,"laser"),"laser")
	s.Roles.laser(s,c,a,0.05,10,0)
	check(b.hp<hp and not road.under(a).has("glass"),"glass reflects then breaks")
	a.burn = 0
	a.frost = 0
	s.memory.known.append("roots")
	var z: Dictionary = road.under(a,true)
	z.root = 1
	z.visits = 2
	a.erase("last_site")
	var exit: Dictionary = road.at(0,7,true)
	exit.root = 1
	w.contact(s,a,z,s.memory.known)
	check(a.progress==7,"burrow")
	var trace: Dictionary = s.volley.flashes.back()
	check(trace.kind=="burrow" and trace.arm==0 and trace.entry==3 and trace.exit==7,"tunnel trace follows route")
	a.progress = 3
	s.memory.known.append("venom")
	a.poison = 2
	w.death(s,a)
	check(exit.has("gas"),"mycelium")
	a.burn = 1
	hp = a.hp
	w.contact(s,a,z,s.memory.known)
	check(a.hp<hp and not z.has("gas"),"gas explosion")
	road.at(0,4,true).root = 1
	road.tick(0.5,s.memory.known)
	check(road.at(0,4).has("flame"),"spreading fire")
	s.memory.known.append("frost")
	w.death(s,a)
	check(z.has("glass"),"glass winter")
	s.memory.known.append("loop")
	w.echo(a,5)
	w.tick(s,1.7)
	var echo: Dictionary = s.enemies.back()
	check(echo.adaptation=="loop" and echo.frozen>0,"frozen echo")
	b.progress = 4.8
	w.queue_ice(s,[echo,b])
	check(b.has("barrier"),"jam")
	echo.frozen = 0
	w.queue_ice(s,[echo,b])
	check(b.rush>0,"thaw")
	s.memory.known.append_array(["charge","gold"])
	var flux = w.currents
	check(s.build(Vector2i(5,2),"laser"),"second laser")
	a.progress = 3
	b.progress = 6
	b.loot = 5
	var cash: int = s.material
	flux.conduct(s,a)
	check(flux.relays.has(c),"overload")
	flux.tick(s,road,0.8)
	check(flux.relays.is_empty() and s.material==cash+5,"aurora dislodges loot")
	s.start_wave()
	b.thief = true
	flux.income(s,0,5,6)
	check(s.material==cash+9 and flux.coins.size()==1,"physical transfer")
	flux.tick(s,road,0.2)
	check(b.get("loot",0)==2 and flux.coins.is_empty(),"interception")
	w.death(s,b)
	check(s.material==cash+11,"loot recovered")
	flux.income(s,0,0,6)
	flux.clear(s)
	check(s.material==cash+17,"settlement")

func boundaries() -> void:
	var s := Sim.new()
	s.new_game("fork","endless")
	var m = s.memory
	m.pending = "roots"
	check(s.start_wave(),"fork begins")
	var w = m.world
	check(w.road.routes.size()==2,"branches")
	var a := enemy(s,1)
	var arm: int = a.arm
	var other := 1-arm
	var z: Dictionary = w.road.under(a,true)
	z.root = 1
	z.visits = 2
	w.road.at(arm,4,true).root = 1
	w.road.at(other,6,true).root = 1
	w.contact(s,a,z,m.known)
	check(a.progress<=5 and a.arm==arm,"tunnel remains on branch")
	a.progress = 1
	a.erase("last_site")
	z.visits = 2
	w.contact(s,a,z,m.known)
	check(a.progress==1,"one tunnel per enemy")
	w.child(s,a,"fire",1)
	var born: Dictionary = s.enemies.back()
	check(born.arm==a.arm and born.route_id!=a.route_id and s.route_of(born)==s.route_of(a),"child route")
	w.road.ignite(z)
	z.seed = 1
	w.road.tick(12,m.known)
	check(z.has("root"),"regrow after wildfire")
	m.known.append("gold")
	a.loot = 3
	a.progress = s.route_of(a).size()-1
	s._update_enemies(0.1)
	check(w.currents.raids==1,"stolen loot buys reinforcement")
	s._spawn_enemy({"wave":4,"plan":["normal","normal"]},1,s.wave_cfg(4))
	check(w.currents.raids==0 and s.enemies[-2].get("adaptation","")=="gold","reinforcement arrives")
	s.reset()
	for k in 5:
		check(s.start_wave(),"overlap begins")
		s.step(0.01)
	s.wave = 10
	for i in 6: s.memory.record({"wave":1,"fire_kill":true})
	s.enemies.clear()
	for entry in s.active_waves: entry.spawned = entry.total
	s._check_wave_end()
	check(s.memory.leading().count==1 and s.memory.pending=="","one wave cannot vote five times")

func screen() -> void:
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	var s: Sim = game.sim
	s.new_game("origin","endless")
	s.wave = 10
	s.memory.pending = "fire"
	s.memory.cause = "Огонь добил 6 из 8"
	var hud = game.hud
	hud.bind(s)
	hud.refresh()
	check("Пепельный" not in hud._forecast(false) and "стекло" not in hud._forecast_detail,"hidden until onset")
	var audio = root.get_node("AudioEngine")
	check(audio.has_sound("weather"),"audio import")
	s.start_wave()
	if DisplayServer.get_name()!="headless":
		check(audio.get_playing_count("weather")==1,"one sound")
	else:
		check(audio._cooldowns.weather>=0,"requested weather cue")
	check(hud._intro.id=="fire" and s.memory.notice=="Пепельный век" and not hud._notice_panel.visible,"title only")
	check(hud._intro.visible and s.paused,"epoch pauses for golden introduction")
	hud._process(6.0)
	check(not s.paused,"event resumes")
	check("Пепельный" not in hud._forecast(true),"no repeated title")
	hud._epoch_t = 2.0
	for i in 150: s.step(1.0/60)
	s.enemies.front().adaptation = "fire"
	var mutants: Array = s.enemies.filter(func(e):return e.has("adaptation"))
	check(not mutants.is_empty() and "Углеглот" in hud._enemy_text(mutants.front()),"inspection")
	hud.refresh()
	for i in 6: await process_frame
	if DisplayServer.get_name()!="headless":
		root.get_texture().get_image().save_png("user://weather.png")
	hud._process(2.1)
	check(hud._epoch_t==0 and hud._epoch_slots==1,"persistent sign")
	hud._handle_tap(Art.slot(hud,0).get_center())
	check("стекло" not in hud._notice,"no combat tutorial")
	await seasons(s,hud)
	hud.set_notice("")
	s.memory.reactions.event(s,"chains","Проклятие оков")
	hud.refresh()
	check(hud._intro.visible and hud._intro.id=="chains","reaction introduction")
	check(s.memory.reactions.message=="" and not hud._notice_panel.visible,"reaction consumed once")
	hud._process(6.0)
	check(not hud._intro.visible,"introduction expires")
	if DisplayServer.get_name()!="headless": await create_timer(1.6).timeout
	game.queue_free()
	await process_frame

func seasons(s,h) -> void:
	var tones := {}
	for id in Memory.EVENTS:
		s.new_game("fork","endless")
		s.memory.pending = id
		h.bind(s)
		s.start_wave()
		h._epoch_t = 0.0
		for frame in 48: s.step(1.0/60)
		h.refresh()
		check(h._sky.prepare(h) and h._sky.active==id,"sky "+id)
		check(h._sky.layer.show_behind_parent and h._sky.layer.mouse_filter==Control.MOUSE_FILTER_IGNORE,"art never catches touches")
		tones[h._sky.road_light] = true
		for reduced in [false,true]:
			h._reduced_effects = reduced
			h.queue_redraw()
			await process_frame
			await process_frame
		check(h._sky.grade.get_shader_parameter("clock")==0.0,"static weather "+id)
		h._reduced_effects = false
	check(tones.size()==8,"distinct reflected light")
	s.new_game("origin","campaign")
	h.bind(s)
	h._sky.prepare(h)
	check(h._sky.active=="" and h._sky.road_light==Color.WHITE,"restore neutral palette")

func storm() -> void:
	for frost in [false,true]:
		var s := Sim.new()
		s.material=1000
		for x in [2,3,4,5,10]: check(s.build(Vector2i(x,2),"electric"),"storm layout")
		var w=s.memory.world
		s.memory.known=["charge","fire","roots"]
		if frost: s.memory.known.append("frost")
		for id in s.memory.known: w.begin(s,id)
		var e := enemy(s,2)
		e.hp=10000
		e.burn=2.0
		s.Talents.hold(e,"snare",0.3)
		if frost: s.Talents.hold(e,"ice",1.5)
		var z=w.road.under(e,true)
		z.root=1
		var near=w.road.at(0,z.step+1,true)
		near.root=1
		s._fx.attack(s,Vector2i(2,2),[e],1.0/60)
		var flux=w.currents
		check(flux.relays.size()==(4 if frost else 3) and not flux.relays.has(Vector2i(10,2)),"return arc length")
		check(z.has("plasma") and e.burn==0 and near.has("live_root"),"plasma and roots")
		check(z.has("thaw")==frost and e.holds.has("snare"),"ice only")
		var hp=e.hp
		flux.tick(s,w.road,2.5)
		check(e.hp==hp and flux.relays.is_empty(),"electric recovery gives no free damage")

func counterplay() -> void:
	var s=Sim.new()
	var w=s.memory.world
	w.road.bind(s)
	s.memory.known=["fire","frost","roots","loop","venom","gold","beam"]
	var e:=enemy(s,2)
	e.hp=5000
	e.burn=1.8
	w.adapt(s,e,s.memory.known,1.0)
	check(e.has("cinder") and e.burn==0,"fire adaptation")
	e.venom=2
	e.poison=4
	w.adapt(s,e,s.memory.known,0.1)
	var z=w.road.under(e)
	check(e.poison==0 and z.has("gas"),"toxin expelled")
	s._apply_poison(e)
	check(e.poison==0,"filter blocks repeat poison")
	z.ice=1
	s.Talents.hold(e,"ice",1.0)
	w.contact(s,e,z,s.memory.known)
	check(z.has("thaw") and e.frozen==0,"gas thaws ice")
	w.break_guard(s,e,"FI")
	check(e.has("exposed") and not e.has("filter") and not e.has("cinder") and z.has("fissure"),"thermal shock opens road")
	var follow:=enemy(s,2)
	follow.cracked=true
	w.contact(s,follow,z,s.memory.known)
	check(follow.has("exposed"),"next target vulnerable")
	var thief:=enemy(s,4)
	thief.loot=3
	var entry=w.road.under(thief,true)
	entry.root=1
	w.road.at(0,8,true).root=1
	w.echo(thief,5)
	w.contact(s,thief,entry,s.memory.known)
	check(thief.progress==8 and thief.past==8 and thief.has("dig"),"loaded thief takes echo through burrow")
	var cash=s.material
	w.break_guard(s,thief,"YI")
	check(not thief.has("loop_echo_in") and s.material==cash+3,"polar discharge cancels echo and returns loot")
	var v:=enemy(s,6)
	w.echo(v,7)
	v.poison=2
	v.prismatic=true
	var c:=Vector2i(6,2)
	s.lasers.power[c]=10
	s.lasers.active[c]={"age":2.0}
	w.currents.refract(s,w.road,c,v,6)
	check(s.lasers.active[c].age==0 and v.loop_echo_in<=0.2 and w.road.under(v).has("mirror"),"mirror calls echo early")
	w.tick(s,0.25)
	check(v.has("anchored") and s.enemies.back().has("anchored") and w.road.at(0,7).has("gas"),"echo leaves gas and blocks reentry")
	var guard:=enemy(s,1)
	guard.resonance="tentacles"
	for i in 2: check(s.Roles.repeated(s,guard,"tentacles",10)==10,"first hits intact")
	check(s.Roles.repeated(s,guard,"tentacles",10)==2 and s.Roles.repeated(s,guard,"rocket",10)==10,"selective shell")
	w.break_guard(s,guard,"TT")
	check(not guard.has("beats") and s.Roles.repeated(s,guard,"tentacles",10)==10,"combo breaks shell")
