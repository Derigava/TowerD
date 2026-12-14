extends SceneTree
## Yggdrasil 1.1 — visual check in a REAL window (not headless).
## Boots the shipped game scene, builds a host + elemental modifier, selects the
## tower and saves PNG screenshots so the per-stat rows, the threshold note and
## the modifier-only connection controls can be inspected with human eyes.
## Run (windowed):
##   Godot_v4.7.2-stable_win64_console.exe --path . -s tests/visual_1_1_check.gd

const OUT_DIR := "user://visual_1_1"

var _shots: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var sim = game.sim
	var hud = game.hud
	sim.material = 5000
	# host + fire modifier next to it (auto-connect should link them on build)
	var host := Vector2i(6, 2)
	var mod := Vector2i(6, 1)
	sim.build(host, "turret")
	sim.build(mod, "fire")
	hud._select(host)
	await _settle(6)
	await _shot("01_host_selected")

	# raise the damage row a few times so the rows show live levels/prices
	for i in range(3):
		sim.upgrade_stat(host, "damage")
	hud._select(host)
	await _settle(6)
	await _shot("02_host_upgraded")

	# a modifier: connection controls must be visible, attacker controls absent
	hud._select(mod)
	await _settle(6)
	await _shot("03_modifier_selected")

	# a non-attacking role: no deceptive stat rows
	sim.build(Vector2i(9, 2), "portal")
	hud._select(Vector2i(9, 2))
	await _settle(6)
	await _shot("04_portal_selected")

	print("VISUAL_SHOTS: ", ", ".join(_shots))
	print("VISUAL_AUTOCONNECT: host_mods=%d mod_host=%s" % [
		(sim.towers[host]["mods"] as Array).size(), str(sim.towers[mod]["host"])])
	quit(0)

func _settle(frames: int) -> void:
	for i in range(frames):
		await process_frame

func _shot(name: String) -> void:
	await process_frame
	var img: Image = root.get_texture().get_image()
	var path := "%s/%s.png" % [OUT_DIR, name]
	var err := img.save_png(path)
	if err != OK:
		printerr("screenshot failed: ", name, " err=", err)
		return
	_shots.append(ProjectSettings.globalize_path(path))
