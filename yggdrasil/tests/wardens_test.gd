extends SceneTree

const Sim := preload("res://scripts/sim.gd")
var errors := 0

func check(ok: bool, msg: String) -> void:
	if not ok:
		errors += 1
		push_error(msg)

func _initialize() -> void:
	for n in Sim.Wardens.NAMES:
		for cancel in [true, false]:
			var s := Sim.new()
			s.new_game("origin", "campaign")
			check(s.start_specific(n), "start milestone")
			while s.enemies.size() < 2 and s.phase == "active":
				s.step(1.0/60)
			var e: Dictionary = s.enemies[1]
			check(e.has("warden") and e.max_hp > s.enemies[0].max_hp, "warden spawn")
			e.windup = 0.05
			e.hp *= 0.5
			var hp := float(e.hp)
			if cancel:
				check(s.cast_roots(), "manual interrupt")
			s.step(0.06)
			check(e.interrupted == cancel and e.cast_index == 1, "interrupt at cast time")
			if cancel:
				s.integrity = 12
				e.hp = 0
				s.step(0.016)
				check(s.integrity == 14, "warden heals the tree once")
			if not cancel:
				check(e.hp > hp if n == 20 else e.get("surge", 0) > 0, "distinct skills")
			check(s.restore(s.checkpoint()) and s.wave == n and not s.roots_spent, "restart milestone")
	print("Warden checks: %d errors" % errors)
	quit(int(errors != 0))
