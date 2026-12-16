extends RefCounted
## A local stream per wave keeps previews, retries and overlapping launches independent.
const NAMES = ["Лавина","Эшелоны","Погоня","Караван","Засада","Таран","Сгущение","Выводок"]

static func arrange(cfg: Dictionary, n: int, run_seed: int) -> void:
	if n <= 10 or n % 5 == 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed * 1000003 + n
	var shape := rng.randi_range(0, NAMES.size()-1)
	# Trade a subset of special slots for a focus without changing the bounty budget.
	var kinds: Array = cfg.specials.keys()
	var focus: String = kinds[rng.randi_range(0,kinds.size()-1)]
	if shape == 7: focus = "split"
	if shape == 5: focus = "merge"
	var pack := []
	for k in kinds:
		for j in cfg.specials[k]:
			if k != focus and (k != "merge" or j>0) and rng.randf()<0.38:
				pack.append(focus)
			else:
				pack.append(k)
	if shape == 3:
		cfg.healers = mini(4,cfg.healers+1)
	while pack.size() < cfg.count-cfg.healers-2:
		pack.append("normal")
	for i in range(pack.size()-1,0,-1):
		var j := rng.randi_range(0,i)
		var tmp = pack[i]
		pack[i] = pack[j]
		pack[j] = tmp
	# Keep the opening pair available to vanguard and hunt.
	var plan := ["normal","normal"] + pack
	for i in cfg.healers:
		plan.insert(maxi(2,floori(float(cfg.count)*(i+1)/(cfg.healers+1))),"healer")
	cfg.specials = {}
	for k in plan:
		if k not in ["normal","healer"]:
			cfg.specials[k] = cfg.specials.get(k,0)+1
	cfg.plan = plan
	cfg.formation = NAMES[shape]
	var total: int = cfg.count
	var third := floori(total/3.0)
	var half := floori(total/2.0)
	# Each phase starts at a spawn index, with a gap before it and a local cadence.
	match shape:
		0: cfg.phases = [phase(0,0,0.55,1)]
		1: cfg.phases = [phase(0,0,0.45,1),phase(third,1.1,0.45,1),phase(2*third,1.1,0.45,1)]
		2: cfg.phases = [phase(0,0,0.65,0.8),phase(third,0.9,0.55,1.32)]
		3: cfg.phases = [phase(0,0,0.78,1),phase(half,0.7,0.7,1.08)]
		4: cfg.phases = [phase(0,0,1.15,1),phase(third,1.2,0.38,1.18)]
		5: cfg.phases = [phase(0,0,0.4,0.85),phase(third,0.1,0.72,1.1)]
		6: cfg.phases = [phase(0,0,1.1,1),phase(third,0,0.72,1),phase(2*third,0,0.36,1.15)]
		7: cfg.phases = [phase(0,0,0.65,1),phase(half,0.85,0.55,1)]

static func phase(first: int, gap: float, pace: float, speed: float) -> Dictionary:
	return {"first":first,"gap":gap,"pace":pace,"speed":speed}
