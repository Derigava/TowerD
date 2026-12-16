extends SceneTree

const Sim = preload("res://scripts/sim.gd")
const DT := 1.0 / 60.0
var errors := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		errors += 1

func _initialize() -> void:
	var s := Sim.new()
	check(not s.has_method("cast_roots"), "global freeze removed")
	s.auto_waves = true
	for x in [5, 6, 9]:
		s.build(Vector2i(x, 2), "tentacles")
	check(s.start_wave(), "first launch")
	s.step(DT)
	var initial := float(s.enemies[0].progress)
	check(s.start_wave(), "overlap")
	s.step(DT)
	check(s.enemies[0].progress>initial, "movement continues")
	var resumed := Sim.new()
	check(resumed.restore(s.checkpoint()) and not resumed.auto_waves, "manual rollback")
	for i in 2400:
		if not s.waves_in_flight():
			break
		s.step(DT)
	check(s.wave == 3 and not s.waves_in_flight(), "clear both waves")
	s.auto_waves = false
	for i in 900:
		s.step(DT)
	check(s.wave == 3, "manual wait")
	s.auto_waves = true
	for i in ceili(s.prep_timer / DT) + 2:
		s.step(DT)
	check(s.wave == 4, "timed start")
	print("Manual and auto waves: %d errors" % errors)
	quit(int(errors > 0))
