extends SceneTree
## M6: capture towers + enemies with real sprites for a visual check.
## Run (windowed): Godot_v4.7.2-stable_win64.exe --path . --script tests/visual_sprites.gd -- --out=docs/_shots

var _out := "docs/_shots"

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--out="):
			_out = String(a).substr(6)
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	await _settle(6)
	var hud = game.hud
	var sim = game.sim
	sim.material = 100000
	# all six factions, several towers
	for x in [0, 2, 4, 6, 8]:
		sim.build(Vector2i(x, 2), "turret")
	sim.build(Vector2i(1, 2), "laser")
	sim.build(Vector2i(3, 2), "tentacles")
	sim.build(Vector2i(5, 2), "fire")
	sim.build(Vector2i(7, 2), "cold")
	sim.build(Vector2i(9, 2), "electric")
	sim.build(Vector2i(11, 2), "slow")
	sim.build(Vector2i(13, 2), "rocket")
	# spawn several enemies of different masses
	sim.start_wave()
	for i in range(120):
		sim.step(1.0 / 60.0)
	await _settle(4)
	await _shot("15_sprites")
	print("VISUAL_SPRITES_SHOTS_OK")
	quit(0)

func _settle(n: int) -> void:
	for i in range(n):
		await process_frame

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, name])
