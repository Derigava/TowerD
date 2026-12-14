extends SceneTree

const Sim = preload("res://scripts/sim.gd")

func _initialize() -> void:
	# Fixture is intentionally the M1 on-disk shape (no M2-only fields).
	var raw := '{"format":1,"state":{"version":1,"wave":3,"material":46,"integrity":18,"speed":2,"towers":[{"x":4,"y":2,"id":"tentacles","level":2},{"x":5,"y":2,"id":"poison","level":1,"host_x":4,"host_y":2},{"x":4,"y":1,"id":"expander","level":1,"host_x":4,"host_y":2}]}}'
	var data: Dictionary = JSON.parse_string(raw)
	var sim = Sim.new()
	var loaded: bool = sim.restore(data.state)
	var host := Vector2i(4, 2)
	if not loaded or sim.wave != 3 or sim.material != 46 or sim.integrity != 18 or sim.speed != 2 or sim.towers.get(host, {}).get("level") != 2 or sim.towers.get(host, {}).get("mods", []).size() != 2:
		printerr("FAIL: M1 checkpoint continuity")
		quit(1)
		return
	print("PASS: M1 checkpoint restores wave, economy, speed, level and both links")
	quit(0)
