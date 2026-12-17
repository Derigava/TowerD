extends SceneTree
## Run with a graphics driver. Exercise the production drawing paths on a fixed clock.
class Sample extends "res://scripts/hud.gd":
	func _ready() -> void:
		set_process(false)
		add_child(_intro)
		_intro.hide()
		_combat_atlas.prepare(self)
		_cell = 96
		_painted_fx.clock = .24
		_origin = Vector2.ZERO
		sim = preload("res://scripts/sim.gd").new()
		for kind in ["portal","electric"]:
			var y := 1.0 if kind=="portal" else 2.5
			sim._emit_shot(Vector2(1,y),Vector2(4,y),kind)
		_routes.tick(sim,0)
		_routes.tick(sim,.08)

	func _draw() -> void:
		if not _combat_atlas.baked:
			return
		draw_rect(Rect2(0,0,480,480),Color("172327"))
		_routes.draw(self,false)
		LaserArt.stream(self,Vector2(96,300),Vector2(384,300),55,1)
		var d := {"kind":"fire","tag":"comet","size":Vector2.ONE*55,"center":Vector2(106,400),
			"start":Vector2(0,400),"rot":0.0,"phase":.65,"alpha":.68}
		Projectiles.draw(self,d,_cell,false)
		d.tag = "impact"
		d.center.x = 240
		Impacts.draw(self,d,_cell,false)
		d.kind = "rocket"
		d.tag = "boom"
		d.center.x = 380
		Impacts.draw(self,d,_cell,false)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		print("Combat atlas requires a graphics driver, skipped")
		quit()
		return
	root.size = Vector2i(480,480)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var sample := Sample.new()
	root.add_child(sample)
	await RenderingServer.frame_post_draw
	sample.queue_redraw()
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	for p in [Vector2i(140,96),Vector2i(384,217),Vector2i(240,300),Vector2i(106,400),Vector2i(240,400),Vector2i(380,400)]:
		if frame.get_pixelv(p).get_luminance()<.19:
			printerr("Missing effect at ",p)
			quit(1)
			return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			frame.save_png(arg.trim_prefix("--out="))
	print("Combat atlas render passed")
	quit()
