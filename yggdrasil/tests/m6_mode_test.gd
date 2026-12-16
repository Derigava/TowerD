extends SceneTree
## M6 game modes (sprint §2.2/§2.3): campaign (win after CAMPAIGN_WAVES) vs endless
## (no artificial win, local best-wave record). Verifies mode select, win trigger,
## record tracking, save/restore of mode, and legacy-save default.

const Sim := preload("res://scripts/sim.gd")

var _pass: int = 0
var _fail: int = 0

func _init() -> void:
	_run()
	quit()


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func _run() -> void:
	test_default_mode_is_endless()
	test_new_game_selects_campaign()
	test_campaign_wins_after_goal()
	test_endless_never_wins()
	test_best_wave_tracks_on_loss()
	test_mode_survives_save_restore()
	test_legacy_save_defaults_endless()

	print("m6_mode_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


func test_default_mode_is_endless() -> void:
	var s := Sim.new()
	ok(s.mode == Sim.MODE_ENDLESS, "fresh sim defaults to endless")
	ok(s.best_wave == 0, "fresh best_wave is 0")


func test_new_game_selects_campaign() -> void:
	var s := Sim.new()
	ok(s.new_game("origin", Sim.MODE_CAMPAIGN), "new_game with campaign returns true")
	ok(s.mode == Sim.MODE_CAMPAIGN, "mode is campaign")
	ok(s.new_game("origin", "bogus"), "new_game with unknown mode still succeeds")
	ok(s.mode == Sim.MODE_ENDLESS, "unknown mode falls back to endless")


## Drive the campaign win TRIGGER directly: when the last started wave equals the
## campaign goal and the board clears, _check_wave_end must set phase="win".
func test_campaign_wins_after_goal() -> void:
	var s := Sim.new()
	s.new_game("origin", Sim.MODE_CAMPAIGN)
	s.material = 1000000
	s.build(Vector2i(3, 2), "turret")
	# Force the wave counter to the goal: simulate that wave CAMPAIGN_WAVES was the
	# last one started and it has just resolved with an empty board.
	s._last_started = Sim.CAMPAIGN_WAVES
	s.wave = Sim.CAMPAIGN_WAVES + 1
	# A resolved active wave with no enemies left triggers the win path.
	s.active_waves = [{"wave": Sim.CAMPAIGN_WAVES, "spawned": 1, "total": 1, "timer": 0.0,
		"cfg": {"speed": 1.0, "interval": 1.0, "hp": 100.0, "healers": 0, "count": 1,
		"specials": {}, "reward": 3}, "plan": ["normal"]}]
	s.phase = "active"
	s._check_wave_end()
	ok(s.phase == "win", "campaign sets win after the goal wave resolves (got phase=%s)" % s.phase)
	ok(s.best_wave >= Sim.CAMPAIGN_WAVES, "best_wave recorded the goal wave (got %d)" % s.best_wave)


## Endless must never trigger a win: the same resolved wave with a high number
## leaves the phase untouched when mode is not campaign.
func test_endless_never_wins() -> void:
	var s := Sim.new()
	s.material = 1000000
	s.build(Vector2i(3, 2), "turret")
	s._last_started = Sim.CAMPAIGN_WAVES
	s.wave = Sim.CAMPAIGN_WAVES + 1
	s.active_waves = [{"wave": Sim.CAMPAIGN_WAVES, "spawned": 1, "total": 1, "timer": 0.0,
		"cfg": {"speed": 1.0, "interval": 1.0, "hp": 100.0, "healers": 0, "count": 1,
		"specials": {}, "reward": 3}, "plan": ["normal"]}]
	s.phase = "active"
	s._check_wave_end()
	ok(s.phase != "win", "endless never enters win phase (got phase=%s)" % s.phase)


## Losing wave eight must preserve the last clear.
func test_best_wave_tracks_on_loss() -> void:
	var s := Sim.new()
	s.material = 100
	s.integrity = 1  # a single leak ends the run
	s.build(Vector2i(3, 2), "turret")
	s.best_wave = 7
	s.wave = 8
	s.start_wave()
	var guard := 0
	while guard < 400000 and s.phase != "loss":
		s.step(1.0 / 30.0)
		guard += 1
	ok(s.phase == "loss", "run ends in loss")
	ok(s.best_wave == 7, "best_wave preserved the last cleared wave (got %d)" % s.best_wave)


func test_mode_survives_save_restore() -> void:
	var s := Sim.new()
	s.new_game("origin", Sim.MODE_CAMPAIGN)
	s.material = 5000
	s.build(Vector2i(3, 2), "turret")
	var cp := s.checkpoint()
	var s2 := Sim.new()
	ok(s2.restore(cp), "restore succeeds")
	ok(s2.mode == Sim.MODE_CAMPAIGN, "campaign mode survived round-trip")


func test_legacy_save_defaults_endless() -> void:
	var s := Sim.new()
	s.new_game("origin", Sim.MODE_CAMPAIGN)
	s.material = 5000
	s.build(Vector2i(3, 2), "turret")
	var cp := s.checkpoint()
	cp.erase("mode")
	cp.erase("best_wave")
	var s2 := Sim.new()
	ok(s2.restore(cp), "legacy save (no mode field) restores")
	ok(s2.mode == Sim.MODE_ENDLESS, "legacy save defaults to endless")
