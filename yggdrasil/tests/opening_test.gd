extends SceneTree

const Sim := preload("res://scripts/sim.gd")
const ORDER := [5, 6, 9, 10, 3, 4, 7, 8, 11, 12, 2, 1, 13, 0, 14]

func play(plan: Array, cap: int = 30) -> Array:
	var s := Sim.new()
	s.wave_seed=41
	var history := []
	for wave in range(1, 11):
		# Mixed openings alternate construction with a first damage step.
		# The two single-type controls keep buying untrained copies.
		while s.towers.size() < cap:
			if plan.size()>1 and s.towers.size()>=6:
				var trained := 0
				var candidate := Vector2i(-1,-1)
				for c in s.towers:
					if s.towers[c].track.get("damage",1)>1: trained+=1
					elif candidate.x<0 and s.towers[c].track.has("damage"): candidate=c
				if trained*2<s.towers.size() and candidate.x>=0:
					if not s.upgrade_stat(candidate,"damage"): break
					continue
			var i := s.towers.size()
			var cell := Vector2i(ORDER[i % 15], 2 if i < 15 else 4)
			if not s.build(cell, plan[i % plan.size()]):
				break
		if not s.start_wave():
			return []
		var ticks := 0
		while s.waves_in_flight() and s.phase != "loss":
			s.step(1.0 / 60.0)
			ticks += 1
			if ticks > 6000:
				return []
		history.append(s.integrity)
		if s.phase == "loss":
			break
	return history

func _initialize() -> void:
	var failed := false
	var s := Sim.new()
	for n in [4, 5]:
		var text := Sim.WaveGen.preview(n, {}, Sim.Chaos.NAMES)
		print(text)
		if not text.contains("%.2f с" % s.wave_config(n)["interval"]):
			failed = true
	for plan in [["turret"], ["tentacles"], ["tentacles", "poison"], ["turret", "fire"], ["laser", "cold"], ["rocket", "slow"]]:
		var hp := play(plan)
		print(plan, ": ", hp)
		if hp.is_empty() or hp[0] != Sim.MAX_INTEGRITY:
			failed = true
		elif plan.size() == 1:
			failed = failed or hp.back() == Sim.MAX_INTEGRITY
		else:
			failed = failed or hp.size() != 10 or hp.back() <= 0
	quit(1 if failed else 0)

