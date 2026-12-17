extends SceneTree
## Controlled comparison. Each subject accompanies the same untrained turret.
## Artificial budget and health are confined to this measurement fixture.
const HOST := Vector2i(6,2)
const SLOT := Vector2i(7,2)

class Trial extends "res://scripts/sim.gd":
	var count := 1

	var excess := 0.0
	var subjects := []


	func net_damage() -> float:
		assert(subjects.size() == count)
		var loss := 0.0
		for enemy in subjects:
			loss += enemy.max_hp-maxf(0.0,enemy.hp)
		return loss

	func wave_config(n: int) -> Dictionary:
		var cfg := super.wave_config(n)
		cfg.count = count
		cfg.interval = 0.32
		cfg.plan = []
		for i in count:
			cfg.plan.append("normal")
		cfg.specials = {}
		cfg.healers = 0
		return cfg

	func _damage(e: Dictionary,a: float) -> void:
		var effective := minf(maxf(e.hp,0),a)
		excess += a-effective
		super._damage(e,a)

func trial(id: String, count: int, stat: String, upgrades: int) -> bool:
	seed(80371)
	var sim := Trial.new()
	sim.count = count
	sim.encountered.connect(sim.subjects.append)
	sim.new_game("origin","campaign")
	sim.wave = 42
	sim.material = 20000
	sim.integrity = 1000
	assert(sim.build(HOST,"turret"))
	var cash := sim.material
	var linked := false
	if id != "":
		if not sim.build(SLOT,id):
			printerr("FAIL: cannot build ",id)
			quit(1)
			return false
		if sim.attach_error(SLOT,HOST) == "":
			linked = sim.attach(SLOT,HOST)
		for i in upgrades:
			if not (sim.upgrade(SLOT) if stat == "" else sim.upgrade_stat(SLOT,stat)):
				return false
	var cost := cash-sim.material
	var start := sim.material
	assert(sim.start_wave())
	for tick in 7200:
		sim.step(1.0/60)
		if not sim.waves_in_flight():
			print("ROW ",JSON.stringify([id,count,stat,upgrades,cost,linked,snappedf(sim.net_damage(),.01),snappedf(sim.excess,.01),tick+1,sim.leaks,sim.material-start]))
			return true
	printerr("FAIL: timeout ",id)
	quit(1)
	return false

func _initialize() -> void:
	for count in [1,12]:
		trial("",count,"",0)
		for id in Trial.TYPES:
			trial(id,count,"",0)
			var sim := Trial.new()
			var tracks: Array = sim._track_ids(id).duplicate()
			if tracks.is_empty():
				tracks.append("")
			for stat in tracks:
				for level in range(1,Trial.MAX_TRACK_LEVEL):
					if not trial(id,count,stat,level):
						break
	quit()
