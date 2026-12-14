extends SceneTree
## M6: capture the asset gallery for a visual check.
## Run (windowed): Godot_v4.7.2-stable_win64.exe --path . --script tests/visual_assets.gd -- --out=docs/_shots

var _out := "docs/_shots"

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--out="):
			_out = String(a).substr(6)
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	var g = load("res://scripts/ui/asset_gallery.gd").new()
	var holder := Control.new()
	holder.size = Vector2(1152, 648)
	root.add_child(holder)
	holder.add_child(g)
	await _settle(6)
	await _shot("14_assets")
	print("VISUAL_ASSETS_SHOTS_OK")
	quit(0)

func _settle(n: int) -> void:
	for i in range(n):
		await process_frame

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, name])
