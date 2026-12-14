extends SceneTree
## M3 save hardening regression: drives the real Game controller (scene) through
## malformed-save protection, the app-paused ("background") notification, valid
## checkpoint preservation and fresh-temp behaviour. Uses isolated files only;
## never touches the player's real checkpoint.

const GameScene = preload("res://scenes/game.tscn")

var _fails: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	_fails.append(msg)

func _expect(cond: bool, msg: String) -> void:
	if not cond:
		_fail(msg)

func _cleanup(path: String) -> void:
	for p in [path, path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)

func _write_raw(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()

func _new_game(path: String, name: String):
	var game = GameScene.instantiate()
	game.name = name
	game.save_path = path
	root.add_child(game)
	return game

func _drop(game) -> void:
	root.remove_child(game)
	game.free()

func _first_buildable(game, id: String) -> Vector2i:
	for y in range(7):
		for x in range(15):
			var cell := Vector2i(x, y)
			if game.sim.build_error(cell, id) == "":
				return cell
	return Vector2i(-1, -1)

# ---------------------------------------------------------------------------
func _run() -> void:
	_test_malformed_protection()
	_test_fresh_temp_and_unfinished_temp()
	_test_valid_preservation_and_background()
	_test_background_notification()
	if _fails.is_empty():
		print("PASS: M3 saves — malformed protection, background save, notification rerun, fresh temp, preservation")
		quit(0)
	else:
		for m in _fails:
			printerr("FAIL: " + m)
		quit(1)

# 1. A damaged/unknown file must never load and must not be auto-overwritten.
func _test_malformed_protection() -> void:
	var path := "res://tests/.tmp_m3_save_malformed.json"
	_cleanup(path)
	_write_raw(path, '{"format":99,"state":{"wave":3,"material":1,"integrity":9,"towers":[]}}')
	var original := FileAccess.get_file_as_string(path)
	var game = _new_game(path, "MalformedGame")
	_expect(not game.load_checkpoint(), "unknown format shell must not load")

	# Real player activity (wave + many fixed steps) must not clobber the file.
	game.sim.start_wave()
	for i in range(60):
		game._physics_process(1.0 / 60.0)
	_expect(FileAccess.get_file_as_string(path) == original, "damaged save untouched by autosave without user action")
	_expect(not FileAccess.file_exists(path + ".tmp"), "no temp left behind while blocked")

	# Explicit new game is the user action that may replace it.
	game._reset_match()
	_expect(FileAccess.get_file_as_string(path) != original, "reset may replace the damaged save")
	_expect(game.load_checkpoint(), "reset wrote a loadable checkpoint")

	# A structurally broken shell (valid JSON, missing state) is also rejected.
	_drop(game)
	_cleanup(path)
	_write_raw(path, '{"format":1}')
	var game2 = _new_game(path, "BrokenGame")
	_expect(not game2.load_checkpoint(), "shell without a state dictionary must not load")
	_expect(game2.sim.wave == 1, "sim stays fresh after a rejected shell")
	_drop(game2)
	_cleanup(path)

# 2. Fresh temp: a stale/partial temp is never loaded and never poisons a write.
func _test_fresh_temp_and_unfinished_temp() -> void:
	var path := "res://tests/.tmp_m3_save_temp.json"
	_cleanup(path)
	var game = _new_game(path, "TempGame")

	# Simulate a crash that left only an unfinished temp file.
	_write_raw(path + ".tmp", '{"format":1,"state":{"wave":5,"material":1,"integrity":9,"towers":[]}}')
	_expect(not game.load_checkpoint(), "unfinished temp must never be loaded as a save")
	_expect(game.sim.wave == 1, "sim untouched when only a temp exists")

	# A real write must ignore the stale temp contents and leave no temp behind.
	_expect(game.flush_checkpoint(), "flush succeeds with a stale temp present")
	_expect(not FileAccess.file_exists(path + ".tmp"), "temp removed after atomic rename")
	_expect(game.load_checkpoint(), "fresh canonical save loads")
	_drop(game)
	_cleanup(path)

# 3. A valid checkpoint is preserved and the background write really runs.
func _test_valid_preservation_and_background() -> void:
	var path := "res://tests/.tmp_m3_save_life.json"
	_cleanup(path)
	var game = _new_game(path, "LifeGame")
	var cell := _first_buildable(game, "turret")
	_expect(cell.x >= 0 and game.sim.build(cell, "turret"), "turret built before wave")
	_expect(game.sim.start_wave(), "wave started")

	# Autosave is requested at wave start; the background thread must finish it
	# with no explicit flush_checkpoint() call.
	var settled := false
	for i in range(900):
		game._physics_process(1.0 / 60.0)
		if not game.is_saving() and game.sim.revision == game.saved_revision:
			settled = true
			break
	_expect(settled, "background save completed and matched revision")
	_expect(FileAccess.file_exists(path), "background save produced a file")

	# The valid checkpoint survives and reloads to the start of the wave.
	# M6: an active wave is saved as its baseline (rollback). In endless mode the
	# wave counter advanced past the launched wave, so `wave` names the NEXT wave
	# to launch — the rollback point is "this wave will be started again (early,
	# with a bonus)", never a second start of an already-running wave.
	var reload = _new_game(path, "ReloadGame")
	_expect(reload.load_checkpoint(), "valid checkpoint reloads")
	_expect(reload.sim.towers.has(cell), "tower preserved through background save")
	_expect(reload.sim.phase == "prep", "active wave rolls back to the start of the wave")
	# M6: an active wave rolls back to its baseline — the counter names the NEXT
	# wave to launch and the rollback resumes from there (wave 1 is done).
	_expect(reload.sim.phase == "prep" and not reload.sim.waves_in_flight(), "rollback leaves no wave running")
	_expect(reload.sim.next_wave() >= 1, "rollback always offers a wave to launch")
	_drop(reload)

	# A saved revision must not be rewritten spuriously.
	var rev: int = game.sim.revision
	game._physics_process(1.0 / 60.0)
	_expect(game.saved_revision == rev and not game.is_saving(), "no redundant rewrite when unchanged")
	_drop(game)
	_cleanup(path)

# 4. The backgrounding notification path actually pauses and flushes.
func _test_background_notification() -> void:
	var path := "res://tests/.tmp_m3_save_bg.json"
	_cleanup(path)
	var game = _new_game(path, "BgGame")
	var cell := _first_buildable(game, "turret")
	game.sim.build(cell, "turret")
	game.sim.start_wave()
	var rev: int = game.sim.revision
	# Do not step: autosave has not fired yet, so the notification must persist.
	_expect(not FileAccess.file_exists(path), "nothing written before backgrounding")

	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_expect(game.sim.paused, "backgrounding pauses an active wave")
	_expect(game.saved_revision == rev, "backgrounding flushed the current revision")
	_expect(FileAccess.file_exists(path), "backgrounding wrote a durable checkpoint")

	# The flushed file is valid and reloads to the start of the wave.
	var reload = _new_game(path, "BgReload")
	_expect(reload.load_checkpoint(), "background-saved checkpoint reloads")
	_expect(reload.sim.towers.has(cell), "tower preserved by notification flush")
	_expect(reload.sim.phase == "prep", "notification flush kept start-of-wave rollback")
	_drop(reload)
	_drop(game)
	_cleanup(path)
