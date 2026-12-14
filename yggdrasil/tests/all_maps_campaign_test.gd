extends SceneTree

const Sim = preload("res://scripts/sim.gd")
const TYPES := ["tentacles","tentacles","slow","tentacles","roots","tentacles","tentacles","roots","tentacles","tentacles","tentacles","roots","slow","tentacles","tentacles","roots","tentacles","tentacles","tentacles","roots","tentacles","tentacles","roots","tentacles","tentacles","roots"]

func spot(s, kind: String, road: Array) -> Vector2i:
	var best := Vector2i(-1,-1)
	var score := -1.0
	for y in Sim.HEIGHT:
		for x in Sim.WIDTH:
			var c := Vector2i(x,y)
			if not s.buildable(c):
				continue
			var value := 0.0
			for p in road:
				if c.distance_to(p) > Sim.TYPES[kind].range:
					continue
				var cover := 0
				for other in s.towers:
					if other.distance_to(p) <= s.tower_range(other) and (kind != "slow" or s.towers[other].id == "slow"):
						cover += 1
				value += 1.0 / (1 + cover)
			if value > score:
				score = value
				best = c
	return best

func buy(s, road: Array) -> void:
	while s.towers.size() < (26 if s.map_id in ["fork","labyrinth"] else 34):
		var kind: String = TYPES[s.towers.size() % TYPES.size()]
		if s.material < Sim.TYPES[kind].cost:
			return
		if not s.build(spot(s, kind, road), kind):
			break
	while true:
		var best := Vector2i(-1,-1)
		var cost := INF
		var stat := ""
		for c in s.towers:
			var rows: Dictionary = s.upgrade_tracks(c)
			for key in rows:
				if s.map_id not in ["root_bend", "fork"] and key != "damage":
					continue
				var price := int(rows[key].cost)
				var weight := 1.0 if key == "damage" else (1.3 if key == "rate" else 1.9)
				if price > 0 and price <= s.material and price * weight < cost:
					best = c
					cost = price * weight
					stat = key
		if best.x < 0 or not s.upgrade_stat(best,stat):
			return

func play(id: String) -> bool:
	var s := Sim.new()
	s.new_game(id,"campaign")
	var road := []
	for arm in Sim.Maps.routes(id):
		road.append_array(arm)
	road.append_array(Sim.Maps.resolve(id).get("merge", []))
	if id == "fork":
		# Prioritize the shared stretch where every tower covers both arms.
		for i in 4:
			road.append_array(Sim.Maps.resolve(id).merge)
	for n in range(1,51):
		buy(s, road)
		if s.next_wave() != n or not s.start_wave():
			return false
		for tick in 7200:
			s.step(1.0/60)
			if not s.waves_in_flight() or s.phase == "loss":
				break
			if not s.roots_spent and s.enemies.size() > 0 and s.enemies[0].progress >= s.path.size()*0.64:
				s.cast_roots()
		if s.waves_in_flight() or s.phase == "loss":
			print(id, " stopped on wave ", n, " integrity ", s.integrity)
			return false
	print(id, " cleared 50, HP ", s.integrity, " towers ", s.towers.size())
	return s.phase == "win"

func _initialize() -> void:
	var ok := true
	for id in OS.get_cmdline_user_args():
		ok = play(id) and ok
	quit(int(not ok or OS.get_cmdline_user_args().is_empty()))
