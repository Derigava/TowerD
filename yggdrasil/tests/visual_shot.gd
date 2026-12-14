extends SceneTree
## Yggdrasil — capture the REAL game window into PNG files for human eyes.
## Run (windowed, not headless):
##   Godot_v4.7.2-stable_win64.exe --path . --script tests/visual_shot.gd -- --out=<dir>
## Writes <dir>/00_game.png (fresh boot) plus a few scripted states
## (build palette, tower selected, map select, settings, view/links/recipes panel).
## Passing "-- --smoke" only boots the scene and exits (no screenshots).

var _out := "docs/_shots"
var _names: Array = []

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--out="):
			_out = String(a).substr(6)
	call_deferred("_run")

func _run() -> void:
	if OS.get_cmdline_user_args().has("--smoke"):
		var g0 = load("res://scenes/game.tscn").instantiate()
		g0.save_path = ""
		root.add_child(g0)
		await process_frame
		print("VISUAL_SMOKE_OK")
		quit(0)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	var game = load("res://scenes/game.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	await _settle(8)
	await _shot("00_game")
	var hud = game.hud
	var sim = game.sim
	sim.material = 5000
	# a small board so the panel has something to show
	sim.build(Vector2i(4, 2), "turret")
	sim.build(Vector2i(5, 2), "fire")
	sim.build(Vector2i(9, 5), "roots")
	sim.build(Vector2i(10, 5), "seeds")
	sim.build(Vector2i(9, 6), "collector")
	await _shot("01_built")
	hud._select(Vector2i(4, 2))
	await _settle(4)
	await _shot("02_selected")
	sim.start_wave()
	for i in range(240):
		sim.step(1.0 / 60.0)
	await _settle(4)
	await _shot("03_wave")
	print("VISUAL_SHOTS: ", ", ".join(_names))
	quit(0)

func _settle(n: int) -> void:
	for i in range(n):
		await process_frame

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	var path := "%s/%s.png" % [_out, name]
	if img.save_png(path) != OK:
		printerr("screenshot failed: ", name)
		return
	_names.append(name)
