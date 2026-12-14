extends SceneTree

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var scene = load("res://scenes/game.tscn")
	if scene == null:
		printerr("FAIL: playable scene does not exist")
		quit(1)
		return
	var game = scene.instantiate()
	game.save_path = game.TEST_SAVE_PATH
	DirAccess.remove_absolute(game.save_path)
	root.add_child(game)
	var cell := Vector2i(-1, -1)
	for y in range(7):
		for x in range(15):
			if cell.x < 0 and game.sim.buildable(Vector2i(x, y)):
				cell = Vector2i(x, y)
	var ok: bool = game.sim.build(cell, "turret")
	ok = game.flush_checkpoint() and ok
	var total: int = game.sim.material
	game.sim.reset()
	ok = game.load_checkpoint() and ok and game.sim.material == total and game.sim.towers.has(cell)
	ok = game.sim.start_wave() and ok
	for i in range(120):
		game._physics_process(1.0 / 60.0)
	ok = not game.sim.enemies.is_empty() and ok
	ok = game.flush_checkpoint() and ok
	ok = game.load_checkpoint() and game.sim.phase == "prep" and ok
	DirAccess.remove_absolute(game.save_path)
	if not ok:
		printerr("FAIL: build, save/restore or fixed-step gameplay failed")
		quit(1)
		return
	print("PASS: scene, build, fixed step, checkpoint and active-wave rollback")
	quit(0)
