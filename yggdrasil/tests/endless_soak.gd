extends SceneTree
## Long-run technical soak only. Refresh integrity between waves so loss
## cannot silently turn a requested 300-wave run into a short smoke test.
const Sim = preload("res://scripts/sim.gd")

func _initialize() -> void:
	seed(80371)
	var sim := Sim.new()
	sim.new_game("origin",Sim.MODE_ENDLESS)
	for x in [2,5,8,11]:
		if not sim.build(Vector2i(x,2),"turret"):
			quit(1)
			return
	for n in range(1,301):
		sim.integrity = 5000
		if sim.next_wave()!=n or not sim.start_wave():
			printerr("FAIL: start ",n)
			quit(1)
			return
		for tick in 10800:
			sim.step(1.0/60)
			if not sim.waves_in_flight():
				break
		if not sim._e_pos_cache.is_empty() or sim.waves_in_flight() or not sim.enemies.is_empty() or sim.shots.size()>sim.MAX_SHOTS or sim.phase=="loss":
			printerr("FAIL: unfinished wave ",n)
			quit(1)
			return
		if n%25==0:
			print("wave ",n," objects ",Performance.get_monitor(Performance.OBJECT_COUNT)," bytes ",OS.get_static_memory_usage())
	quit(0)
