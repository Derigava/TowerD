extends SceneTree

const Sim = preload("res://scripts/sim.gd")
const Geo = preload("res://scripts/m2/placement.gd")
const Combos = preload("res://scripts/m2/combos.gd")
const Skills = preload("res://scripts/m2/talents.gd")
var errors := 0

func _initialize():
	call_deferred("run")

func check(ok: bool, text: String):
	if not ok:
		errors += 1
		push_error(text)

func add(s,p: Vector2,id: String) -> Vector2i:
	var c := Geo.key(p)
	check(s.build(c,id),id+" "+str(p)+" "+s.last_error)
	return c

func train(s,c: Vector2i):
	var req := Combos.training(s,s.towers[c].id)
	for stat in req:
		for i in range(1,req[stat]):
			check(s.upgrade_stat(c,stat) if stat!="" else s.upgrade(c),"train "+stat)
	check(s.special_ready(c),"skill unlocked")

func capture(name: String):
	if DisplayServer.get_name()=="headless":
		return
	await process_frame
	RenderingServer.force_draw(false)
	root.get_texture().get_image().save_png("user://"+name+".png")

func run():
	var fx := preload("res://scripts/ui/painted_fx.gd")
	for id in ["turret","rocket"]:
		for i in 32:
			var angle := TAU*i/32.0
			var barrel := fx.barrel_vector(id,angle)
			check(barrel.normalized().dot(Vector2.from_angle(angle))>0.9999,"projected aim")
			check(absf((barrel/Vector2(1,fx.FORESHORTEN)).length()-fx.barrel(id))<0.001,"axle length")
	var s := Sim.new()
	s.new_game("origin","campaign")
	s.material = 10000
	var a := add(s,Vector2(4.07,2.68),"turret")
	var b := add(s,Vector2(4.95,2.61),"poison")
	check(s.towers[b].host==a,"same former tile, real distance")
	check(not s.buildable(Geo.key(Vector2(4.5,2.48))),"overlapping bases")
	check(not s.buildable(Geo.key(Vector2(6.43,3.00))),"road edge")
	check(s.buildable(Geo.key(Vector2(6.43,2.98))),"base touches visible curb without crossing")
	var saved = JSON.parse_string(JSON.stringify(s.checkpoint()))
	check(s.restore(saved) and s.towers[b].host==a,"restore free links")
	check(s._center(a).distance_to(Vector2(4.07,2.68))<0.004,"no snapping")
	while s.upgrade_stat(a,"damage"):
		pass
	check(not s.special_ready(a),"max damage alone cannot activate")
	for id in Skills.DATA:
		s.new_game("origin","campaign")
		s.material = 20000
		var c := add(s,Vector2(5.19,2.5),id)
		if id in ["expander","link"]:
			add(s,Vector2(4.3,2.63),"turret")
		var quote := s.talent_plan(c)
		s.material = quote.cost-1
		check(not s.learn_talent(c) and s.material==quote.cost-1,"no partial charge "+id)
		s.material = quote.cost
		check(s.learn_talent(c) and s.material==0 and s.special_ready(c),"purchase "+id)
		s.start_wave()
		var activated := false
		for i in 1100:
			s.step(1.0/60)
			if s.towers[c].get("flash",0)>0:
				activated = true
				break
		check(activated,"live solo skill "+id)
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	root.get_node("AudioEngine").set_bus_mute("Master",true)
	game.set_physics_process(false)
	s = game.sim
	s.new_game("origin","campaign")
	s.material = 10000
	var hud = game.hud
	hud.refresh()
	var pt: Vector2 = hud._w2s(Vector2(3.09,2.61))
	hud._build_type = "laser"
	hud._handle_tap(pt)
	var laser := Geo.key(Vector2(3.09,2.61))
	check(s.towers.has(laser),"tap exact")
	hud._select(laser)
	hud.refresh()
	check(hud._board.end.x < hud._action_panel.position.x,"inspector leaves the route clear")
	await capture("upgrade")
	hud._btn_learn.pressed.emit()
	check(s.special_ready(laser),"buy talent in HUD")
	hud._clear_selection()
	add(s,Vector2(4.05,1.6),"laser")
	hud._build_type = "laser"
	hud._hover = Geo.key(Vector2(5.44,2.36))
	hud.refresh()
	await capture("laser_preview")
	add(s,Vector2(5.44,2.36),"laser")
	hud._build_type = ""
	hud._select(laser)
	hud.refresh()
	await capture("laser_selected")
	hud._clear_selection()
	var rocket := add(s,Vector2(4.66,4.53),"rocket")
	train(s,rocket)
	var cannon := add(s,Vector2(2.85,4.29),"turret")
	train(s,cannon)
	hud._build_type = ""
	hud.set_notice("")
	hud.refresh()
	s.start_wave()
	var relay := false
	var satellites := false
	var burst := false
	var had_shot := false
	for i in 720:
		s.step(1.0/60)
		hud._tick_aim(1.0/60)
		hud._tick_painted(1.0/60)
		for event in s.shots:
			if event.kind=="relay" and not relay:
				relay = true
				hud.refresh()
				await capture("prism")
			if event.kind=="satellite" and not satellites:
				satellites = true
				hud.refresh()
				await capture("orbit")
		if s.towers[cannon].has("salvo"):
			burst = true
		if s.towers[cannon].has("aim") and cos(hud._bearing[cannon]) < -0.65:
			had_shot = true
		if burst and had_shot and relay and satellites:
			break
	check(relay and satellites and burst and had_shot,"laser chain, orbit, rapid fire and aim")
	game.queue_free()
	await process_frame
	await process_frame
	print("Free placement and 18 talents, errors: ",errors)
	quit(int(errors>0))
