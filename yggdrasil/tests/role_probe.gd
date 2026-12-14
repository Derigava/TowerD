extends SceneTree
## From yggdrasil/, run ../tools/godot.sh --headless --script tests/role_probe.gd
## Append -- RG BB to select formations. Filter stdout by ^ROLE; for CSV rows.
## Loss is a measurement. Only invalid purchases or a broken simulation fail the probe.

const Kit := preload("res://scripts/m2/combos.gd")
const Placement := preload("res://scripts/m2/placement.gd")
const FORMATIONS := ["De","DeF","DeP","DD","RG","BB","YI","TC","GG","RR","TT","Te","Ta","BRG","FIY","GI","BY","SD"]
const FOCUS := ["RG","BB","YI","TC"]
const CENTERS := [7.5,4.75,10.25,6.125,8.875,3.375,11.625,2.0]
const BUDGET := 3700 # Four trained roots + expanders IV cost 3692 in 2.1.
enum { LINE, EARLY, SLOW, BENCH }
const LABELS := ["Кампания, общая прокачка","Кампания, ранняя пара",
	"Кампания, ранняя пара и Замедление","Только волна 50, лимит 3700, все прорывы"]
const HEADER := "Версия;Карта;Сценарий;Состав;Последняя волна;Итог;Целостность;Первый прорыв;Прорывы;Из них стражей;Потрачено;Башни;Открыто способностей;Первое комбо на волне;Активации комбо"

class Probe extends "res://scripts/sim.gd":
	var bench := false
	var moving := false
	var leaks := 0
	var wardens_leaked := 0
	var first_leak := 0
	var first_combo := 0
	var combos := 0

	func _fire_group(c: Vector2i, e: Dictionary) -> bool:
		if not super._fire_group(c,e):
			return false
		combos += 1
		if first_combo == 0:
			first_combo = e.wave
		return true

	# Merges release routes during Chaos.tick, before movement. A leak
	# releases a living body during movement, a kill releases a dead one.
	func _update_enemies(dt: float) -> void:
		moving = true
		super._update_enemies(dt)
		moving = false

	func _release_route(e: Dictionary) -> void:
		if moving and e.hp > 0:
			leaks += 1
			if e.has("warden"):
				wardens_leaked += 1
			if first_leak == 0:
				first_leak = e.wave
			# Count even the last escape on the isolated stress wave.
			# Real campaigns always keep normal integrity and income.
			if bench:
				integrity = MAX_INTEGRITY
		super._release_route(e)

# Purchases are made only between waves, in this order, one paid step at a time.
func train(plan: Array, slot: Array, start: int) -> void:
	var req: Dictionary = Probe.Talents.DATA[slot[1]][1]
	for stat in req:
		for level in range(start,req[stat]+1):
			plan.append([slot[0],stat,level])

func make_plan(code: String, scenario: int) -> Array:
	var opening := []
	var late := []
	var rest := []
	# Each group can auto-link. Four roots fill all 16 zone slots at high rate.
	var count := 4 if code.begins_with("De") else 8
	for i in count:
		var side := -1 if i%2==0 else 1
		var p := Vector2(CENTERS[i],3.5+side*0.625)
		var offsets := [Vector2.ZERO,Vector2(0.6875,0),Vector2(0,side*0.6875)]
		for j in code.length():
			var slot := [Placement.key(p+offsets[j]),Kit.TYPES[code[j]]]
			if code in ["DeP","DeF"] and j==2:
				late.append(slot)
			elif i<4:
				opening.append(slot)
			else:
				rest.append(slot)
	var plan := []
	if scenario in [EARLY,SLOW]:
		# Two pairs first. Rush the first pair's talents, then expand to eight.
		var first := opening.slice(0,4)
		if scenario==SLOW:
			first.insert(2,[Placement.key(Vector2(7.5,4.125)),"slow"])
		for slot in first:
			plan.append([slot[0],"build",slot[1]])
		for slot in first.slice(0,2):
			train(plan,slot,2)
		opening = opening.slice(4) + rest
		rest = []
	for group in [opening,late,rest]:
		for slot in group:
			plan.append([slot[0],"build",slot[1]])
		for stat in ["damage","rate","range"]:
			for level in [2,3]:
				for slot in group:
					if Probe.UPGRADE_THRESHOLDS[slot[1]].has(stat):
						plan.append([slot[0],stat,level])
		for slot in group:
			train(plan,slot,4)
		for slot in group:
			if slot[1]=="expander" and code.begins_with("De"):
				plan.append([slot[0],"damage",4])
	return plan

func buy(s: Probe, plan: Array) -> bool:
	while not plan.is_empty():
		var a: Array = plan[0]
		var build: bool = a[1]=="build"
		var cost: int = s.TYPES[a[2]].cost if build else s._stat_cost(s.towers[a[0]].id,a[1],a[2]-1)
		if s.material<cost:
			return true
		if not (s.build(a[0],a[2]) if build else s.upgrade_stat(a[0],a[1])):
			push_error(str(a," ",s.last_error))
			return false
		plan.pop_front()
	# After the formation is complete, buy inexpensive upgrades with a damage bias.
	while true:
		var pick := []
		var best := INF
		for c in s.towers:
			var id: String = s.towers[c].id
			if id not in s.ATTACKERS:
				continue
			for stat in s.UPGRADE_THRESHOLDS[id]:
				var level := s._track_level(c,stat)
				if level >= s.UPGRADE_THRESHOLDS[id][stat]:
					continue
				var cost := s._stat_cost(id,stat,level)
				var score: float = cost*{"damage":1.0,"rate":1.3,"range":1.8}[stat]
				if score < best and cost<=s.material:
					pick = [c,stat]
					best = score
		if pick.is_empty():
			return true
		if not s.upgrade_stat(pick[0],pick[1]):
			return false
	return true

func report(s: Probe, code: String, scenario: int, wave: int, spent: int) -> void:
	var names := PackedStringArray()
	for letter in code:
		names.append(s.TYPES[Kit.TYPES[letter]].name)
	if code in ["DeP","DeF"]:
		names[2] = "позже " + names[2]
	var result := "Победа" if s.phase=="win" else "Поражение"
	var row := [ProjectSettings.get_setting("application/config/version"),s.map_id,LABELS[scenario],
		" + ".join(names),wave,"Замер" if s.bench else result,"" if s.bench else str(s.integrity),
		s.first_leak if s.leaks else "",s.leaks,s.wardens_leaked,spent,s.towers.size(),
		s.towers.keys().filter(s.special_ready).size(),s.first_combo if s.combos else "",s.combos]
	print("ROLE;",";".join(PackedStringArray(row)))

func play(code: String, scenario: int) -> bool:
	var s := Probe.new()
	s.new_game("origin","campaign")
	s.bench = scenario==BENCH
	if s.bench:
		s.material = BUDGET
		s.wave = s.CAMPAIGN_WAVES
	var plan := make_plan(code,scenario)
	var spent := 0
	for w in range(s.wave,s.CAMPAIGN_WAVES+1):
		var old := s.material
		if not buy(s,plan):
			return false
		spent += old-s.material
		if s.next_wave()!=w or not s.start_wave():
			return false
		for tick in 7200:
			if not s.roots_spent:
				for e in s.enemies:
					if e.progress>=8.0 or (e.has("warden") and e.windup<=0.5):
						s.cast_roots()
						break
			s.step(1.0/60)
			if s.phase=="loss" or not s.waves_in_flight():
				break
		if s.waves_in_flight() and s.phase!="loss":
			return false
		if s.phase in ["win","loss"]:
			if s.bench and (s.phase!="win" or spent>BUDGET):
				return false
			report(s,code,scenario,w,spent)
			return true
	return false

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		args = PackedStringArray(FORMATIONS)
	print("ROLE;",HEADER)
	for code in args:
		var cases := [LINE,EARLY,SLOW,BENCH] if code in FOCUS else [LINE,BENCH]
		for scenario in cases:
			if code not in FORMATIONS or not play(code,scenario):
				push_error("Failed campaign %s / %s" % [code,LABELS[scenario]])
				quit(1)
				return
	quit()
