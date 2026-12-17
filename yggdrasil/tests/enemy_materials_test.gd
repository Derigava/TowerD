extends SceneTree

const Materials := preload("res://scripts/ui/enemy_materials.gd")
var errors := 0
var hud
var sim

func _initialize() -> void:
	call_deferred("run")

func verify(value: bool,msg: String) -> void:
	if not value:
		push_error(msg)
		errors += 1

func render() -> Image:
	for i in 3:
		hud.queue_redraw()
		await RenderingServer.frame_post_draw
	return hud._enemy_materials.result.get_texture().get_image()

func run() -> void:
	var none := Color(0,0,0,0)
	verify(Materials.channels({})==none,"clean body")
	verify(Materials.channels({"frozen":1.,"holds":{"snare":1.}})==none,"snare is not ice")
	verify(Materials.channels({"frozen":1.,"holds":{"shock":1.}})==Color(0,0,0,1),"shock only")
	verify(Materials.channels({"holds":{"ice":1.},"poison":1.,"burn":1.,"charge":1.})==Color.WHITE,"four channels")
	verify(Materials.channels({"frost":1.}).r<Materials.channels({"frozen":1.}).r,"rime vs ice")
	if DisplayServer.get_name()=="headless":
		quit(int(errors>0))
		return
	root.size = Vector2i(1152,648)
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	hud = game.hud
	sim = game.sim
	hud.set_process(false)
	sim.new_game("origin","campaign")
	sim.start_wave()
	sim.enemies.clear()
	hud._settings_store.set_value("effects","shot_effects",true)
	hud._settings_store.set_value("graphics","show_fps",false)
	hud._reduced_effects = false
	var states := [{"holds":{"ice":1.},"frozen":1.},{"burn":1.4},{"poison":2.},{"charge":1.8},{}]
	for i in states.size():
		sim._spawn_enemy({"plan":["normal"],"wave":1},0,sim.wave_cfg(1))
		var e: Dictionary = sim.enemies.back()
		e.progress = 5.2+i*1.17
		e.merge(states[i],true)
	hud.refresh()
	var center: Vector2 = hud._board_viewport().get_center()
	hud._zoom_at(center,3.)
	hud._pan_by(center-hud._w2s(Vector2(8.,3.24)))
	hud._anim_t = 1.22
	var initial := await render()
	verify(hud._enemy_materials.used==4,"only affected enemies use slots")
	var raw: Image = hud._enemy_materials.source.get_texture().get_image()
	for i in 4:
		var area := Rect2i(i*Materials.TILE,0,Materials.TILE,Materials.TILE)
		var tile := initial.get_region(area)
		verify(tile.get_used_rect().has_area() and tile.get_data()!=raw.get_region(area).get_data(),"effect "+str(i))
	verify(initial.get_data()==(await render()).get_data(),"fixed clock")
	hud._anim_t += .37
	verify(initial.get_data()!=(await render()).get_data(),"animated effects")
	sim.enemies[1].poison = 1.
	sim.enemies[0].holds.clear()
	sim.enemies[0].frozen = 0.
	await render()
	verify(hud._enemy_materials.used==3,"expired status and mixed status")
	# Pack a full atlas and verify that overflow enemies keep their HUD marks.
	sim.enemies.clear()
	hud._prev_enemy_pos.clear()
	for i in 72:
		var kind := "normal" if i%2==0 else "healer"
		sim._spawn_enemy({"plan":[kind],"wave":1},0,sim.wave_cfg(1))
		var e: Dictionary = sim.enemies.back()
		e.progress = 5.1+i*.077
		e.merge(states[i%4],true)
	hud.refresh()
	var dense := await render()
	verify(hud._enemy_materials.used==Materials.SIDE*Materials.SIDE,"bounded atlas")
	verify(hud._health_bars.size()==72,"overflow retained health bars")
	for i in Materials.SIDE*Materials.SIDE:
		var origin := Vector2i(i%Materials.SIDE,floori(float(i)/Materials.SIDE))*Materials.TILE
		verify(dense.get_region(Rect2i(origin,Vector2i.ONE*Materials.TILE)).get_used_rect().has_area(),"empty tile "+str(i))
	hud._reduced_effects = true
	await render()
	verify(hud._enemy_materials.used==0,"reduced mode bypasses atlas")
	print("Enemy material errors: ",errors)
	quit(int(errors>0))
