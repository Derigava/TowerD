extends SceneTree
## -- bench compares wave 50 with and without group shots. Extra health only
## prevents early termination. -- bench aim tests five contested formations.
## -- FIY [roots] plays the full campaign on earned material with optional R.
## Dealt is capped per hit at remaining HP, before redistribution by Chaos.

const Kit = preload("res://scripts/m2/combos.gd")
const Plan = preload("res://tests/campaign_run_test.gd")
var cells = [Vector2i(5,4),Vector2i(6,4),Vector2i(4,4),Vector2i(5,5),Vector2i(6,5)]

class Probe extends "res://scripts/sim.gd":
	var disabled := false
	var casts := {}
	var dealt := 0.0
	func _fire_group(c: Vector2i,e: Dictionary) -> bool:
		if disabled or not super._fire_group(c,e):
			return false
		var code = towers[c].last_combo
		casts[code] = casts.get(code,0)+1
		return true
	func _damage(e: Dictionary,a: float) -> void:
		dealt += minf(maxf(e.hp,0),a)
		super._damage(e,a)

func buy(s,code) -> bool:
	for i in code.length():
		var c = cells[i]
		if not s.towers.has(c) and not s.build(c,Kit.TYPES[code[i]]):
			return false
	for i in code.length():
		var c = cells[i]
		var req := Kit.training(s,Kit.TYPES[code[i]])
		for stat in req:
			while (s._track_level(c,stat) if stat!="" else s.towers[c].level) < req[stat]:
				if not (s.upgrade_stat(c,stat) if stat != "" else s.upgrade(c)):
					return false
	return true

var use_roots := false

func battle(s):
	var started: bool = s.start_wave()
	assert(started)
	for i in 7200:
		if use_roots and s.can_cast_roots() and s.enemies.size() >= 4 and s.enemies[0].progress >= 8:
			s.cast_roots()
		s.step(1.0/60)
		if s.phase != "active" or not s.waves_in_flight():
			return i+1
	assert(false)
	return 0

func _initialize():
	var args = OS.get_cmdline_user_args()
	if args.is_empty():
		args.append("bench")
	if args[0]=="bench":
		if args.has("aim"):
			cells = [Vector2i(4,2),Vector2i(5,1),Vector2i(4,1),Vector2i(5,2),Vector2i(3,1)]
		for code in Kit.TABLE:
			if args.has("aim") and code not in ["TDD","SDP","SD","BRRGB","BRRG"]:
				continue
			var result = [code]
			for off in [true,false]:
				var s = Probe.new()
				s.new_game("origin","campaign")
				s.disabled = off
				s.material = 20000
				s.integrity = 1000
				var built := buy(s,code)
				assert(built)
				assert(Kit.full_price(s,code)==20000-s.material)
				if args.has("aim"):
					while s.upgrade_stat(cells[0],"range"):
						pass
				s.wave = 50
				if off:
					result.append(20000-s.material)
				battle(s)
				result.append(roundi(s.dealt))
				if not off:
					result.append(s.casts)
			print("BENCH ",JSON.stringify(result))
	else:
		if not Kit.TABLE.has(args[0]) or args[0].length() > 4:
			push_error("Unknown formation")
			quit(1)
			return
		var s = Probe.new()
		s.new_game("origin","campaign")
		s.disabled = args.has("off")
		use_roots = args.has("roots")
		var plan = Plan.MIXED_PLAN
		var idx = 0
		var done := false
		var ticks = 0
		cells = [Vector2i(4,2),Vector2i(5,1),Vector2i(4,1),Vector2i(3,1)]
		for w in range(1,51):
			while idx<plan.size():
				var a = plan[idx]
				var c = Vector2i(a[1],a[2])
				if not (s.build(c,a[3]) if a[0]=="build" else s.upgrade_stat(c,a[3])):
					break
				idx += 1
			if idx==plan.size() and not done:
				done = buy(s,args[0])
			if done:
				while s.tower_range(cells[0]) < 2.65 and s.upgrade_stat(cells[0],"range"):
					pass
				while true:
					var price = s.material+1
					var pick = null
					for c in s.towers:
						var cost = s.upgrade_tracks(c).get("damage",{}).get("cost",-1)
						if cost>0 and cost<price and s.ATTACKERS.has(s.towers[c].id):
							pick = c
							price = cost
					if pick==null or not s.upgrade_stat(pick,"damage"):
						break
			ticks += battle(s)
			if w%10==0 or s.phase=="loss":
				print("RUN ",args," ",w," ",s.integrity," ",s.material," ",s.phase," ",s.casts," ",ticks)
			if s.phase=="loss":
				break
	quit()
