extends SceneTree
# Record actual autonomous casts. Each segment starts half a second before the
# trigger and runs for two more seconds. No synthetic triggers or damage.
const Geo := preload("res://scripts/m2/placement.gd")
const Groups := preload("res://scripts/m2/combos.gd")
const SPOTS := [Vector2(4.6,2.68),Vector2(5.8,2.58),Vector2(3.40,2.47),Vector2(4.03,1.60),Vector2(5.30,1.69)]

func _initialize():
	call_deferred("run")

func run():
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	root.gui_disable_input = true
	root.get_node("AudioEngine").set_bus_mute("Master",true)
	game.set_physics_process(false)
	game.set_process(false)
	var hud = game.hud
	hud.set_process(false)
	var s = game.sim
	var series := ["BRRGB","TCx","FIY","GIh","DSm","Pte"]
	var count := 0
	for code in series:
		s.new_game("origin","campaign")
		s.material = 18000
		s.wave = 37
		for i in code.length():
			var spot: Vector2 = SPOTS[i]
			if code=="BRRGB":
				# All four helpers are adjacent, on the far side of the initiator.
				spot = [SPOTS[0],Vector2(5.48,2.73),Vector2(5.65,1.89),Vector2(4.94,1.40),Vector2(3.91,1.79)][i]
			var cell := Geo.key(spot)
			var id: String = Groups.TYPES[code[i]]
			assert(s.build(cell,id))
			assert(s.learn_talent(cell))
		var lead := Geo.key(SPOTS[0])
		for k in 10:
			s.upgrade_stat(lead,"range")
		hud._reset_view()
		hud._painted_fx.reset()
		hud.refresh()
		hud.set_notice("")
		await process_frame
		hud._zoom_at(hud._board_viewport().get_center(),1.83)
		hud._pan_by(hud._board_viewport().get_center()-hud._w2s(Vector2(3.85,2.55)))
		var rect := Rect2i(hud._board_viewport())
		rect.position.y += 4
		rect.size.y -= 8
		var buildup := []
		for i in 18:
			hud._process(1.0/30)
			hud.refresh()
			await RenderingServer.frame_post_draw
			buildup.append(root.get_texture().get_image().get_region(rect))
		s.start_wave()
		var frames := 0
		for tick in 330:
			for j in 2:
				s.step(1.0/60)
				hud._process(1.0/60)
			hud.refresh()
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			if frames==0 and hud._bonds.casts.is_empty():
				buildup.pop_front()
				buildup.append(shot.get_region(rect))
				continue
			if frames==0:
				assert(hud._bonds.casts[0].code==code)
				print(code," -> ",hud._bonds.casts[0].code," tick ",tick)
				for f in buildup:
					f.save_jpg("user://bond%04d.jpg"%count,0.99)
					count += 1
			if frames in [7,17,27]:
				shot.save_png("user://cast-%s-%d.png"%[code,frames])
			shot.get_region(rect).save_jpg("user://bond%04d.jpg"%count,0.99)
			count += 1
			frames += 1
			if frames>=57:
				break
		if frames==0:
			printerr("Missing ",code)
	game.queue_free()
	await process_frame
	quit()
