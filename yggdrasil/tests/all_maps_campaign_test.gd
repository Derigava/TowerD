extends SceneTree

const Sim = preload("res://scripts/sim.gd")
## Mixed roster: no single hull type exceeds half the attackers (so the Chaos
## shell reaction cannot hard-counter the bot) and upgrades keep the defence
## developed enough to avoid Проклятие оков.
const TYPES := ["tentacles", "roots", "poison", "tentacles", "roots", "fire", "tentacles", "roots", "cold", "tentacles", "roots", "slow", "tentacles", "roots", "poison", "tentacles", "roots", "fire", "tentacles", "roots", "cold", "tentacles", "roots", "slow", "tentacles", "roots", "poison", "roots", "fire", "roots", "cold", "roots", "slow", "roots"]

var strategy := OS.get_environment("YGG_STRATEGY")
const ROSTERS := {
	# The first phone trace only recorded the count. This is a compact
	# defence using common area towers, not a replay of the player's build.
	"seven": ["tentacles","roots","poison","roots","fire","cold","tentacles"],
	"mass": ["turret"],
	"control": ["roots","tentacles","cold","roots","poison","slow"],
	"direct": ["turret","rocket","laser","electric"],
	"upgrade": ["tentacles","roots","poison","fire"],
	"combo": ["fire","cold","electric","roots","tentacles","roots"],
}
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

func _counts(s) -> Array:
	var attackers := 0
	var developed := 0
	for c in s.towers:
		var id := String(s.towers[c].id)
		if not s.ATTACKERS.has(id):
			continue
		attackers += 1
		var rows: Dictionary = s.upgrade_tracks(c)
		if int(rows.get("damage", {}).get("level", 1)) > 1 or int(rows.get("rate", {}).get("level", 1)) > 1:
			developed += 1
	return [attackers, developed]

func _upgrade_one(s) -> bool:
	var best := Vector2i(-1,-1)
	var cost := INF
	var stat := ""
	for c in s.towers:
		var rows: Dictionary = s.upgrade_tracks(c)
		for key in rows:
			if strategy != "seven" and s.map_id not in ["root_bend", "fork"] and key != "damage":
				continue
			var price := int(rows[key].cost)
			var weight := 1.0 if key == "damage" else (1.3 if key == "rate" else 1.9)
			if int(rows[key].get("level", 1)) <= 1:
				weight *= 0.25
			if price > 0 and price <= s.material and price * weight < cost:
				best = c
				cost = price * weight
				stat = key
	return best.x >= 0 and s.upgrade_stat(best, stat)

func buy(s, road: Array) -> void:
	var target: int = 26 if s.map_id in ["fork", "labyrinth"] else 34
	if strategy == "seven":
		target = ROSTERS.seven.size()
	if strategy == "upgrade" and s.towers.size() >= 4:
		_upgrade_one(s)
	while true:
		var bought := false
		if s.towers.size() < target:
			var roster: Array = ROSTERS.get(strategy,TYPES)
			var kind: String = roster[s.towers.size() % roster.size()]
			if strategy == "combo" and s.towers.size() in [1,2]:
				var lead: Vector2i = s.towers.keys()[0]
				for offset in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
					if s.buildable(lead+offset) and s.build(lead+offset,kind):
						bought = true
						break
				if bought:
					continue
			if strategy == "combo" and s.towers.size() >= 6:
				for cell in s.towers.keys().slice(0,3):
					var req = preload("res://scripts/m2/combos.gd").training(s,s.towers[cell].id)
					for stat in req:
						while s._track_level(cell,stat) < req[stat] and s.upgrade_stat(cell,stat):
							pass
			var counts := _counts(s)
			var next_attackers: int = int(counts[0]) + (1 if s.ATTACKERS.has(kind) else 0)
			var safe: bool = next_attackers < 12 or int(counts[1]) * 3 >= next_attackers
			if (safe or strategy == "mass") and s.material >= Sim.TYPES[kind].cost and s.build(spot(s, kind, road), kind):
				bought = true
		if not bought and _upgrade_one(s):
			bought = true
		if not bought:
			return

func play(id: String) -> bool:
	seed(80371)
	var s := Sim.new()
	var casts := {}
	s.formation_fired.connect(func(shot): casts[shot.code] = casts.get(shot.code,0)+1)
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
		if s.waves_in_flight() or s.phase == "loss":
			print(id, " stopped on wave ", n, " integrity ", s.integrity)
			return false
	print(id, " cleared 50, HP ", s.integrity, " towers ", s.towers.size(), " combos ",casts," remaining ",s.material)
	return s.phase == "win"

func _initialize() -> void:
	print("strategy ",strategy)
	var ok := true
	for id in OS.get_cmdline_user_args():
		ok = play(id) and ok
	quit(int(not ok or OS.get_cmdline_user_args().is_empty()))
