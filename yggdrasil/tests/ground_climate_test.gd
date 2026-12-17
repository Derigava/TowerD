extends SceneTree
## Graphics regression for the shared ground map and the actual rendered glade.
var h
var sim
var errors := 0
var output := ""

func _initialize():
	call_deferred("_run")

func check(condition: bool, label: String):
	if not condition:
		errors += 1
		push_error(label)

func frame(dt: float, label := "") -> Image:
	h._world.tick(sim,dt,true,true)
	for i in 3:
		h.queue_redraw()
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if output!="" and label!="":
		img.save_png(output.path_join(label+".png"))
	return img

func state(p: Vector2) -> Color:
	var tex: Image = h._sky.climate.view.get_texture().get_image()
	var uv: Vector2 = (h._w2s(p)-h._sky.layer.position)/h._sky.layer.size
	return tex.get_pixelv(Vector2i(uv*Vector2(tex.get_size())))

func _run():
	if DisplayServer.get_name()=="headless":
		print("Climate test requires a graphics driver, skipped")
		quit()
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			output = arg.trim_prefix("--out=")
	root.size = Vector2i(1152,648)
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	h = game.hud
	sim = game.sim
	h.set_process(false)
	h._settings_store.set_value("graphics","show_fps",false)
	h._settings_store.set_value("effects","shot_effects",true)
	sim.new_game("fork")
	h.bind(sim)
	h._reduced_effects = false
	h._anim_t = 3.5
	h.refresh()
	var original := await frame(.01,"initial")
	var field: Rect2 = h._board_backdrop_rect()
	var pool: Vector2 = (field.position+field.size*Vector2(.926,.929)-h._origin)/h._cell
	var fire := Vector2(5.2,5.25)
	var ice := Vector2(10.3,5.25)
	for p in [ice,pool]:
		sim._emit_shot(p+Vector2.UP,p,"cold")
	sim._emit_shot(fire+Vector2.UP,fire,"fire")
	await frame(.01)
	sim.shots.clear()
	var peak := await frame(.88,"peak")
	check(state(fire).r>.95 and state(ice).g>.95 and state(pool).g>.95,"missing burns or ice")
	check(state(fire+Vector2.RIGHT*.75).r<.01,"ordinary fire spread too far")
	check(state(ice+Vector2.RIGHT*.85).g<.01,"ordinary frost spread too far")
	check(peak.get_data()==(await frame(0)).get_data(),"paused ground changed")
	await frame(3.4,"thaw")
	check(state(ice).g>.1 and state(ice).g<.9,"ice did not recede")
	await frame(2.8,"regrowth")
	check(state(fire).r>.1 and state(fire).r<.9,"burn did not recover")
	var healed := await frame(3.,"recovered")
	check(not h._sky.grade.get_shader_parameter("climate_on"),"stale climate")
	# The tree's aura uses world age independently. Compare the three impact sites.
	for point in [fire,ice,pool]:
		var area := Rect2i(Vector2i(h._w2s(point))-Vector2i(25,25),Vector2i(50,50))
		check(original.get_region(area).get_data()!=peak.get_region(area).get_data(),"no visible response at "+str(point))
		check(original.get_region(area).get_data()==healed.get_region(area).get_data(),"ground not restored at "+str(point))
	h._world._mark(fire,false,0.,false)
	await frame(.8)
	h._world._mark(fire,true,0.,false)
	await frame(.8)
	check(state(fire).g>.95 and state(fire).r<.05,"cold over fire")
	h._world._mark(fire,false,.25,false)
	await frame(.1)
	check(state(fire).g>.95,"fire applied before impact")
	await frame(.7)
	check(state(fire).r>.95 and state(fire).g<.05,"fire over cold")
	await frame(11.)
	sim.memory.known.append("frost")
	h._epoch_t = 0.
	await frame(1.2)
	check(state(pool).g>.1 and state(pool).g<.9,"winter onset")
	await frame(1.3,"winter")
	check(state(pool).g>.98 and state(fire).g>.98,"winter coverage")
	sim.memory.known.clear()
	await frame(1.9)
	check(state(pool).g>.1 and state(pool).g<.9,"winter thaw")
	await frame(2.)
	check(not h._sky.grade.get_shader_parameter("climate_on"),"winter did not finish")
	sim._emit_shot(fire,fire,"nova")
	await frame(.01)
	sim.shots.clear()
	await frame(.9)
	check(state(fire+Vector2.RIGHT*.75).r>.35,"combo lost its wide burn")
	print("Climate errors: ",errors)
	quit(int(errors>0))
