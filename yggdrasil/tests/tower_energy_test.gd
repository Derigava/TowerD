extends SceneTree

const Growth := preload("res://scripts/ui/tower_growth.gd")
const CELL := Vector2i(4,2)
var errors := 0
var h
var s

func _initialize():
	call_deferred("_run")

func check(ok: bool,msg: String):
	if not ok:
		push_error(msg)
		errors += 1

func render(dt: float) -> Image:
	h._process(dt)
	h.refresh()
	for i in 3:
		h.queue_redraw()
		await RenderingServer.frame_post_draw
	return h._tower_energy.atlas.get_texture().get_image()

func _run():
	if DisplayServer.get_name()=="headless":
		print("Tower energy requires a graphics driver, skipped")
		quit()
		return
	root.size = Vector2i(1152,648)
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	h = game.hud
	h.set_process(false)
	s = game.sim
	s.new_game("origin","campaign")
	h.bind(s)
	root.get_node("AudioEngine").set_bus_mute("Master",true)
	h._reduced_effects = false
	h._settings_store.set_value("effects","shot_effects",true)
	s.material = 50000
	check(s.build(CELL,"fire"),"fire")
	check(s.build(Vector2i(5,2),"cold"),"cold")
	check(s.build(Vector2i(3,2),"electric"),"electric")
	await render(.01)
	var fx = h._tower_energy
	check(fx.count==3,"visible tower slots")
	var rec: Dictionary = fx.states[CELL]
	check(s.upgrade_stat(CELL,"damage"),"upgrade damage")
	await render(.01)
	await render(.27)
	var target := Growth.ranks("fire",s.towers[CELL],false)
	check(rec.blending and rec.ranks.x>0. and rec.ranks.x<target.x,"smooth growth")
	await render(.32)
	check(not rec.blending and rec.ranks==target,"finished growth")
	for c in s.towers:
		check(s.learn_talent(c),"learn talent")
	s.start_wave()
	s._update_spawns(.01)
	check(s.try_combo(CELL,s.enemies[0]),"cast")
	var period: float = s._tower_interval(CELL)
	s._cd[CELL] = period
	await render(.06)
	check(rec.charge==0.,"discharged")
	s._cd[CELL] = period*.25
	var charged := await render(.36)
	check(is_equal_approx(rec.charge,.75),"reload fraction")
	check(rec.link>0. and rec.partner.a>0.,"combo resonance")
	check(charged.get_used_rect().has_area(),"shader output")
	s.paused = true
	var frozen := await render(.46)
	check(charged.get_data()==frozen.get_data(),"pause freezes energy")
	s.paused = false
	s.sell(CELL)
	check(s.build(CELL,"laser"),"replace tower")
	s._ramp[CELL] = {"time":1.25,"id":1}
	await render(.02)
	check(not is_same(fx.states[CELL],rec),"no inherited state")
	await render(.25)
	check(fx.states[CELL].charge>.8,"continuous beam ramp")
	h._reduced_effects = true
	await render(.03)
	check(fx.count==0 and fx.states.is_empty(),"disabled in reduced mode")
	game.queue_free()
	await process_frame
	await process_frame
	print("Tower energy errors: ",errors)
	quit(int(errors>0))
