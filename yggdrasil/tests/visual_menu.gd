extends SceneTree
## M6: capture the menu + settings screens for a visual check.
## Run (windowed): Godot_v4.7.2-stable_win64.exe --path . --script tests/visual_menu.gd -- --out=docs/_shots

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
	hud._open_menu()
	await _settle(4)
	await _shot("10_menu")
	hud._menu_overlay.open("settings")
	await _settle(4)
	await _shot("11_settings")
	hud._menu_overlay.open("maps")
	await _settle(4)
	await _shot("12_maps")
	print("VISUAL_MENU_SHOTS_OK")
	quit(0)

func _settle(n: int) -> void:
	for i in range(n):
		await process_frame

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	var path := "%s/%s.png" % [_out, name]
	img.save_png(path)
