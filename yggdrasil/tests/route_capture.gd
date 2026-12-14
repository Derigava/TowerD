extends SceneTree
# Live replay of a physical strike, a snare and a return across a bend.
const Geo := preload("res://scripts/m2/placement.gd")
func _initialize():
	call_deferred("run")

func run():
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	var hud = game.hud
	hud.set_process(false)
	var s = game.sim
	for scene in ["tentacles","roots","portal","banks","junction"]:
		var id: String = {"banks":"roots","junction":"portal"}.get(scene,scene)
		var corner: bool = scene in ["portal","banks"]
		var where := Vector2(4.21,0.87) if corner else Vector2(3.77,2.52)
		if scene=="banks":
			where = Vector2(4.46,2.51)
		if scene=="junction":
			where = Vector2(8.50,2.50)
		var cell := Geo.key(where)
		s.new_game("fork" if scene=="junction" else ("serpentine" if corner else "origin"),"campaign")
		s.material = 3000
		s.wave = 12
		hud._reset_view()
		hud._painted_fx.reset()
		hud._clear_selection()
		hud._prev_enemy_pos.clear()
		hud._dying.clear()
		hud.refresh()
		await process_frame
		hud._zoom_at(hud._board_viewport().get_center(),1.64 if corner else 2.18)
		hud._pan_by(hud._board_viewport().get_center()-hud._w2s(Vector2(7.50,2.50) if scene=="junction" else (Vector2(3.43,2.35) if corner else Vector2(3.7,2.86))))
		var rect := Rect2i(hud._board_viewport())
		rect.position.y += 4
		rect.size.y -= 8
		if id=="portal":
			print("preview ",s.portal_preview(cell))
			hud._build_type = "portal"
			hud._hover = cell
			hud.queue_redraw()
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("user://junction.png" if scene=="junction" else "user://bend.png")
			hud._build_type = ""
		if scene=="junction":
			continue
		assert(s.build(cell,id))
		if id!="tentacles":
			assert(s.learn_talent(cell))
		s.start_wave()
		hud.set_notice("")
		for i in (114 if corner else 17):
			s.step(1.0/60)
			hud._process(1.0/60)
		for frame in 150:
			for j in 2:
				s.step(1.0/60)
				hud._process(1.0/60)
			hud.refresh()
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image().get_region(rect)
			img.save_jpg("user://%s%04d.jpg" % [scene,frame],0.99)
		print(scene," complete")
	game.queue_free()
	await process_frame
	quit()
